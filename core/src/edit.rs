//! Files opened from a server: a copy in a temporary folder, watched for changes.

use crate::error::{Error, Result};
use crate::listing::Kind;
use crate::local;
use crate::msg;
use crate::remote::parent;
use crate::session::{Emit, Item, Session};
use serde::Serialize;
use serde_json::json;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Copy {
    pub id: u64,
    pub site: String,
    pub name: String,
    pub remote: String,
    pub local: PathBuf,
    /// Changed since it was last sent back.
    pub changed: bool,
    #[serde(skip)]
    stamp: Stamp,
    /// The file on the server as it was when we took it.
    #[serde(skip)]
    origin: (Option<u64>, Option<i64>),
}
type Stamp = Option<(u64, i64)>;

fn stamp(p: &Path) -> Stamp {
    let m = fs::metadata(p).ok()?;
    Some((m.len(), local::modified_ms(&m)?))
}

pub struct Edits {
    list: Mutex<Vec<Copy>>,
    dir: PathBuf,
    emit: Emit,
}

impl Edits {
    pub fn new(emit: Emit) -> Arc<Edits> {
        let base = std::env::temp_dir().join("Flux FTP");
        let dir = base.join(std::process::id().to_string());
        // empty folders of earlier runs; one with a copy that was never sent back stays
        for old in fs::read_dir(&base).into_iter().flatten().flatten() {
            let _ = fs::remove_dir(old.path());
        }
        let me = Arc::new(Edits { list: Mutex::default(), dir, emit });
        let weak = Arc::downgrade(&me);
        thread::spawn(move || {
            while let Some(me) = weak.upgrade() {
                me.look();
                drop(me);
                thread::sleep(Duration::from_millis(700));
            }
        });
        me
    }

    /// Reports copies that were saved. A file still being written is left for the next look.
    fn look(&self) {
        let mut news = vec![];
        {
            let mut list = self.list.lock().unwrap();
            for c in list.iter_mut() {
                let now = stamp(&c.local);
                if now.is_none() || now == c.stamp {
                    continue;
                }
                thread::sleep(Duration::from_millis(150));
                if stamp(&c.local) == now && fs::File::open(&c.local).is_ok() {
                    c.stamp = now;
                    c.changed = true;
                    news.push(c.clone());
                }
            }
        }
        for c in news {
            (self.emit)("edited", json!(c));
        }
    }

    pub fn all(&self) -> Vec<Copy> {
        self.list.lock().unwrap().clone()
    }

    fn origin(s: &Session, remote: &str) -> Result<(Option<u64>, Option<i64>)> {
        let name = remote.rsplit('/').next().unwrap_or(remote);
        let found = s.list(parent(remote))?.into_iter().find(|e| e.name == name);
        Ok(found.map(|e| (e.size, e.modified)).unwrap_or_default())
    }

    /// Fetches a file to look at or edit. One already open is simply given back.
    pub fn open(&self, s: &Session, item: &Item, id: u64) -> Result<Copy> {
        if let Some(c) = self.all().into_iter().find(|c| c.site == s.site && c.remote == item.path && c.local.exists()) {
            return Ok(c);
        }
        let dir = self.dir.join(id.to_string());
        let failed = |e: std::io::Error| Error::Other(msg!("Could not create the folder. %1", local::describe(&e)));
        fs::create_dir_all(&dir).map_err(failed)?;
        let to = dir.join(local::safe_name(&item.name));
        let origin = Self::origin(s, &item.path)?;
        s.with(|f| {
            let mut out = fs::File::create(&to).map_err(|e| crate::remote::write_failed(&e))?;
            f.download(&item.path, 0, item.size, &mut out, &Arc::default(), &|_| {})
        })?;
        let c = Copy {
            id,
            site: s.site.clone(),
            name: item.name.clone(),
            remote: item.path.clone(),
            stamp: stamp(&to),
            local: to,
            changed: false,
            origin,
        };
        self.list.lock().unwrap().push(c.clone());
        Ok(c)
    }

    /// What to send back. `None`: the file on the server has changed in the meantime.
    pub fn back(&self, s: &Session, id: u64, force: bool) -> Result<Option<(Item, String)>> {
        let gone = || Error::Other(msg!("This file is no longer open"));
        let c = self.all().into_iter().find(|c| c.id == id).ok_or_else(gone)?;
        if !force && Self::origin(s, &c.remote)? != c.origin {
            return Ok(None);
        }
        let m = fs::metadata(&c.local).map_err(|e| crate::remote::read_failed(&e))?;
        let item = Item {
            path: c.local.to_string_lossy().into_owned(),
            name: c.name.clone(),
            kind: Kind::File,
            size: Some(m.len()),
            modified: local::modified_ms(&m),
        };
        Ok(Some((item, parent(&c.remote).to_string())))
    }

    /// Our own version is on the server now.
    pub fn sent(&self, s: &Session, site: &str, remote: &str) {
        let Ok(origin) = Self::origin(s, remote) else { return };
        for c in self.list.lock().unwrap().iter_mut().filter(|c| c.site == site && c.remote == remote) {
            c.origin = origin;
            c.changed = false;
        }
    }

    pub fn close(&self, id: u64) {
        let mut list = self.list.lock().unwrap();
        if let Some(i) = list.iter().position(|c| c.id == id) {
            let c = list.remove(i);
            if let Some(dir) = c.local.parent().filter(|d| d.starts_with(&self.dir)) {
                let _ = fs::remove_dir_all(dir);
            }
        }
    }
    /// At exit: copies with changes that were not sent back stay on the disk.
    pub fn end(&self) {
        let ids: Vec<u64> = self.all().iter().filter(|c| !c.changed).map(|c| c.id).collect();
        ids.into_iter().for_each(|id| self.close(id));
        let _ = fs::remove_dir(&self.dir);
    }
}
