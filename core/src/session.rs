//! One tab: the connection used for looking around and for small jobs. Transfers have their own.

use crate::config::matches;
use crate::error::{Error, Result};
use crate::listing::{Entry, Kind};
use crate::msg;
use crate::remote::{self, LogLine, Logger, Phase, Remote, Target, join};
use serde::Deserialize;
use serde_json::{Value, json};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::thread;
use std::time::{Duration, Instant};

pub type Emit = Arc<dyn Fn(&str, Value) + Send + Sync>;

const KEEPALIVE: Duration = Duration::from_secs(30);

#[derive(Debug, Clone, Deserialize)]
pub struct Item {
    pub path: String,
    pub name: String,
    pub kind: Kind,
    pub size: Option<u64>,
    pub modified: Option<i64>,
}

/// A long job that reports how far it is and can be stopped.
pub struct Task {
    pub id: u64,
    pub cancel: Arc<AtomicBool>,
    pub emit: Emit,
    state: Mutex<(u64, Instant)>,
}
impl Task {
    pub fn new(id: u64, cancel: Arc<AtomicBool>, emit: Emit) -> Task {
        Task { id, cancel, emit, state: Mutex::new((0, Instant::now())) }
    }
    /// Counts one more item; fails when the person has stopped the job.
    fn step(&self, name: &str) -> Result<()> {
        if self.cancel.load(Ordering::Relaxed) {
            return Err(Error::Cancelled);
        }
        let mut s = self.state.lock().unwrap();
        s.0 += 1;
        if s.1.elapsed() > Duration::from_millis(120) {
            s.1 = Instant::now();
            (self.emit)("task", json!({ "id": self.id, "done": s.0, "name": name }));
        }
        Ok(())
    }
}

#[derive(Debug, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Query {
    /// A mask, or a part of the name.
    pub name: String,
    /// "", "file" or "dir"
    pub kind: String,
    pub min_size: Option<u64>,
    pub max_size: Option<u64>,
    pub after: Option<i64>,
    pub before: Option<i64>,
}
impl Default for Query {
    fn default() -> Self {
        Query { name: String::new(), kind: String::new(), min_size: None, max_size: None, after: None, before: None }
    }
}
impl Query {
    pub fn fits(&self, e: &Entry) -> bool {
        let name = if self.name.contains(['*', '?']) {
            matches(&self.name, &e.name)
        } else {
            e.name.to_lowercase().contains(&self.name.to_lowercase())
        };
        let dir = e.kind == Kind::Dir;
        name && match self.kind.as_str() {
            "file" => !dir,
            "dir" => dir,
            _ => true,
        } && self.min_size.is_none_or(|m| e.size.is_some_and(|s| s >= m))
            && self.max_size.is_none_or(|m| e.size.is_some_and(|s| s <= m))
            && self.after.is_none_or(|m| e.modified.is_some_and(|t| t >= m))
            && self.before.is_none_or(|m| e.modified.is_some_and(|t| t < m))
    }
}

pub struct Session {
    /// Id in the server list.
    pub site: String,
    target: Target,
    conn: Mutex<Option<Box<dyn Remote>>>,
    closed: AtomicBool,
    log: Logger,
}

impl Session {
    /// Connects; returns the session, the starting folder and whether the connection is encrypted.
    pub fn open(site: &str, mut target: Target, emit: Emit, tab: u64, log: Logger) -> Result<(Arc<Session>, String, bool)> {
        let phase = move |p: Phase| emit("phase", json!({ "tab": tab, "phase": p }));
        let mut conn = remote::connect(&target, log.clone(), &phase)?;
        let path = conn.home()?;
        let encrypted = conn.encrypted();
        // A reconnect must not be talked into less than this one had.
        target.was_encrypted |= encrypted;
        let session = Arc::new(Session {
            site: site.to_string(),
            target,
            conn: Mutex::new(Some(conn)),
            closed: AtomicBool::new(false),
            log,
        });
        let weak = Arc::downgrade(&session);
        thread::spawn(move || {
            loop {
                thread::sleep(KEEPALIVE);
                let Some(s) = weak.upgrade().filter(|s| !s.closed.load(Ordering::Relaxed)) else { return };
                if let Ok(mut guard) = s.conn.try_lock()
                    && guard.as_mut().is_some_and(|f| f.noop().is_err_and(|e| !e.keeps_connection()))
                {
                    *guard = None;
                }
            }
        });
        Ok((session, path, encrypted))
    }

    pub fn close(&self) {
        self.closed.store(true, Ordering::Relaxed);
        if let Ok(mut g) = self.conn.try_lock()
            && let Some(mut f) = g.take()
        {
            f.quit();
        }
        (self.log)(LogLine::info(msg!("Disconnected")));
    }

    fn lock(&self) -> MutexGuard<'_, Option<Box<dyn Remote>>> {
        self.conn.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Does something on this connection. One that was lost is brought up again.
    pub fn with<T>(&self, mut f: impl FnMut(&mut dyn Remote) -> Result<T>) -> Result<T> {
        let mut guard = self.lock();
        let mut attempt = 0;
        loop {
            attempt += 1;
            if guard.is_none() {
                *guard = Some(remote::connect(&self.target, self.log.clone(), &|_| {})?);
            }
            match f(guard.as_mut().unwrap().as_mut()) {
                Err(e) if !e.keeps_connection() => {
                    *guard = None;
                    if attempt > 1 || !e.is_transient() || self.closed.load(Ordering::Relaxed) {
                        return Err(e);
                    }
                }
                r => return r,
            }
        }
    }

    pub fn list(&self, path: &str) -> Result<Vec<Entry>> {
        self.with(|f| f.list(path))
    }

    /// Deletes files, and folders with all that is in them.
    pub fn delete(&self, items: &[Item], task: &Task) -> Result<()> {
        items.iter().try_for_each(|i| self.delete_one(&i.path, &i.name, i.kind, task))
    }
    fn delete_one(&self, path: &str, name: &str, kind: Kind, task: &Task) -> Result<()> {
        task.step(name)?;
        // A link goes by itself; what it points to stays.
        if kind != Kind::Dir {
            return self.with(|f| f.delete(path));
        }
        for e in self.list(path)? {
            self.delete_one(&join(path, &e.name), &e.name, e.kind, task)?;
        }
        self.with(|f| f.rmdir(path))
    }

    /// `inside`: "" for the items alone, otherwise "all", "files" or "dirs" of everything below too.
    pub fn chmod(&self, items: &[Item], mode: u32, inside: &str, task: &Task) -> Result<()> {
        items.iter().try_for_each(|i| self.chmod_one(&i.path, &i.name, i.kind, mode, inside, task))
    }
    fn chmod_one(&self, path: &str, name: &str, kind: Kind, mode: u32, inside: &str, task: &Task) -> Result<()> {
        task.step(name)?;
        let dir = kind == Kind::Dir;
        if inside.is_empty() || inside == "all" || (inside == "dirs") == dir {
            self.with(|f| f.chmod(path, mode))?;
        }
        if dir && !inside.is_empty() {
            for e in self.list(path)?.iter().filter(|e| e.kind != Kind::Link) {
                self.chmod_one(&join(path, &e.name), &e.name, e.kind, mode, inside, task)?;
            }
        }
        Ok(())
    }

    /// Moves things into another folder of the same server, never over something already there.
    pub fn move_to(&self, items: &[Item], dest: &str) -> Result<()> {
        let there = self.list(dest)?;
        if let Some(i) = items.iter().find(|i| there.iter().any(|e| e.name == i.name)) {
            return Err(Error::Refused(msg!("“%1” is already there", &i.name)));
        }
        items.iter().try_for_each(|i| self.with(|f| f.rename(&i.path, &join(dest, &i.name))))
    }

    pub fn search(&self, path: &str, q: &Query, task: &Task) -> Result<()> {
        let mut folders = vec![path.to_string()];
        while let Some(dir) = folders.pop() {
            task.step(&dir)?;
            let list = match self.list(&dir) {
                Ok(l) => l,
                // One closed folder does not end the search.
                Err(e) if e.keeps_connection() && dir != path => continue,
                Err(e) => return Err(e),
            };
            found(task, &dir, list.iter().filter(|e| q.fits(e)).map(|e| (join(&dir, &e.name), e)));
            folders.extend(list.iter().filter(|e| e.kind == Kind::Dir).map(|e| join(&dir, &e.name)));
        }
        Ok(())
    }
}

fn found<'a>(task: &Task, dir: &str, hits: impl Iterator<Item = (String, &'a Entry)>) {
    let hits: Vec<Value> = hits
        .map(|(path, e)| json!({ "path": path, "dir": dir, "name": e.name, "kind": e.kind, "size": e.size, "modified": e.modified }))
        .collect();
    if !hits.is_empty() {
        (task.emit)("found", json!({ "id": task.id, "items": hits }));
    }
}

pub fn search_local(path: &std::path::Path, q: &Query, task: &Task) -> Result<()> {
    let mut folders = vec![path.to_path_buf()];
    while let Some(dir) = folders.pop() {
        task.step(&dir.to_string_lossy())?;
        let list = match crate::local::entries(&dir) {
            Ok(l) => l,
            Err(_) if dir != path => continue,
            Err(e) => return Err(Error::Other(e)),
        };
        let at = |e: &Entry| dir.join(&e.name);
        found(task, &dir.to_string_lossy(), list.iter().filter(|e| q.fits(e)).map(|e| (at(e).to_string_lossy().into_owned(), e)));
        folders.extend(list.iter().filter(|e| e.kind == Kind::Dir).map(at).filter(|p| !p.is_symlink()));
    }
    Ok(())
}
