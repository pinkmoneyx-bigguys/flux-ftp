//! Сеанс с сервером: соединение для просмотра папок и пул соединений для передач.
//!
//! Одно действие пользователя — одна партия (`Batch`), сколько бы файлов в ней ни было.

use crate::ftp::{Ftp, FtpError, LogLine, Logger, Phase, Result, Target, join};
use crate::listing::{Entry, Kind};
use crate::local;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::cell::Cell;
use std::collections::{HashMap, HashSet, VecDeque};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard};
use std::thread;
use std::time::{Duration, Instant, UNIX_EPOCH};

pub type Emit = Arc<dyn Fn(&str, Value) + Send + Sync>;

const WORKER_IDLE: Duration = Duration::from_secs(20);
const TICK: Duration = Duration::from_millis(100);
const KEEPALIVE: Duration = Duration::from_secs(30);
const ATTEMPTS: u32 = 3;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Direction {
    Upload,
    Download,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Policy {
    Replace,
    Skip,
    Rename,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Item {
    pub path: String,
    pub name: String,
    pub kind: Kind,
    pub size: Option<u64>,
    pub modified: Option<i64>,
}

#[derive(Debug, Clone)]
struct Job {
    local: PathBuf,
    remote: String,
    name: String,
    size: Option<u64>,
    modified: Option<i64>,
}

struct Failure {
    /// Нет у ошибок обхода папок: повторять там нечего.
    job: Option<Job>,
    name: String,
    message: String,
}

struct Batch {
    id: u64,
    direction: Direction,
    title: String,
    dest: String,
    landed: Vec<String>,
    scanning: bool,
    jobs: VecDeque<Job>,
    running: usize,
    files_total: usize,
    files_done: usize,
    bytes_total: u64,
    bytes_done: Arc<AtomicU64>,
    failed: Vec<Failure>,
    cancel: Arc<AtomicBool>,
    /// Что осталось недоделанным после остановки: «Повторить» продолжит отсюда.
    held: Vec<Job>,
    /// Остановили, пока папки ещё обходили: полного списка нет, продолжать нечего.
    cut: bool,
    current: String,
    speed: f64,
    measured: (Instant, u64),
}

impl Batch {
    fn settled(&self) -> bool {
        !self.scanning && self.jobs.is_empty() && self.running == 0
    }

    fn view(&self) -> Value {
        let state = if self.cancel.load(Ordering::Relaxed) {
            "cancelled"
        } else if self.settled() {
            if self.failed.is_empty() { "done" } else { "failed" }
        } else if self.scanning && self.files_done == 0 && self.running == 0 {
            "scanning"
        } else {
            "running"
        };
        let done = self.bytes_done.load(Ordering::Relaxed);
        let left = self.bytes_total.saturating_sub(done) as f64;
        json!({
            "id": self.id,
            "direction": self.direction,
            "title": self.title,
            "dest": self.dest,
            "landed": self.landed,
            "state": state,
            "settled": self.settled(),
            "scanning": self.scanning,
            "filesTotal": self.files_total,
            "filesDone": self.files_done,
            "bytesTotal": self.bytes_total,
            "bytesDone": done,
            "speed": self.speed,
            "eta": if self.speed > 1.0 && !self.scanning { Some(left / self.speed) } else { None },
            "current": self.current,
            "errorCount": self.failed.len(),
            "canRetry": !self.cut && (!self.held.is_empty() || self.failed.iter().any(|f| f.job.is_some())),
            "errors": self.failed.iter().take(100)
                .map(|f| json!({"name": f.name, "message": f.message})).collect::<Vec<_>>(),
        })
    }
}

struct State {
    batches: Vec<Batch>,
    workers: usize,
    /// Сколько соединений сервер реально выдерживает.
    cap: usize,
    ticking: bool,
    turn: usize,
    next_id: u64,
}

pub struct Session {
    target: Target,
    browse: Mutex<Option<Ftp>>,
    closed: AtomicBool,
    state: Mutex<State>,
    wake: Condvar,
    emit: Emit,
    log: Logger,
}

impl Session {
    /// Подключается и возвращает сеанс, стартовую папку и признак шифрования.
    pub fn open(
        target: Target,
        parallel: usize,
        emit: Emit,
        log: Logger,
    ) -> Result<(Arc<Session>, String, bool)> {
        let phases = emit.clone();
        let phase = move |p: Phase| phases("connect-phase", json!(p));
        let mut ftp = Ftp::connect(&target, log.clone(), &phase)?;
        let path = ftp.pwd()?;
        let encrypted = ftp.encrypted();
        let session = Arc::new(Session {
            target,
            browse: Mutex::new(Some(ftp)),
            closed: AtomicBool::new(false),
            state: Mutex::new(State {
                batches: vec![],
                workers: 0,
                cap: parallel.clamp(1, 8),
                ticking: false,
                turn: 0,
                next_id: 1,
            }),
            wake: Condvar::new(),
            emit,
            log,
        });
        let weak = Arc::downgrade(&session);
        thread::spawn(move || {
            loop {
                thread::sleep(KEEPALIVE);
                let Some(s) = weak.upgrade().filter(|s| !s.is_closed()) else { return };
                if let Ok(mut guard) = s.browse.try_lock()
                    && guard.as_mut().is_some_and(|f| f.noop().is_err())
                {
                    *guard = None;
                }
            }
        });
        Ok((session, path, encrypted))
    }

    fn is_closed(&self) -> bool {
        self.closed.load(Ordering::Relaxed)
    }
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap()
    }
    fn dial(&self) -> Result<Ftp> {
        if self.is_closed() {
            return Err(FtpError::Cancelled);
        }
        Ftp::connect(&self.target, self.log.clone(), &|_| {})
    }

    pub fn close(&self) {
        self.closed.store(true, Ordering::Relaxed);
        for b in &mut self.state().batches {
            b.cancel.store(true, Ordering::Relaxed);
            b.jobs.clear();
        }
        self.wake.notify_all();
        if let Ok(mut g) = self.browse.try_lock()
            && let Some(mut f) = g.take()
        {
            f.quit();
        }
        (self.log)(LogLine { dir: "info", text: "Отключено".into() });
    }

    /// Выполняет действие на соединении просмотра. Оборванное соединение поднимает заново.
    pub fn with<T>(&self, f: impl Fn(&mut Ftp) -> Result<T>) -> Result<T> {
        let mut guard = self.browse.lock().unwrap();
        let mut attempt = 0;
        loop {
            attempt += 1;
            if guard.is_none() {
                *guard = Some(self.dial()?);
            }
            match f(guard.as_mut().unwrap()) {
                Err(e) if !matches!(e, FtpError::Reply(c, _) if c != 421) => {
                    *guard = None;
                    if attempt > 1 || !e.is_transient() || self.is_closed() {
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

    /// Удаляет файлы и папки вместе с содержимым.
    pub fn delete(&self, items: &[Item]) -> Result<()> {
        for item in items {
            self.delete_one(&item.path, item.kind)?;
        }
        Ok(())
    }
    fn delete_one(&self, path: &str, kind: Kind) -> Result<()> {
        if kind != Kind::Dir {
            return self.with(|f| f.delete(path));
        }
        for e in self.list(path)? {
            self.delete_one(&join(path, &e.name), e.kind)?;
        }
        // Некоторые серверы не удаляют папку, в которой находятся.
        self.with(|f| {
            f.cwd("/")?;
            f.rmdir(path)
        })
    }

    /// Какие имена уже заняты в папке назначения.
    pub fn conflicts(&self, dir: Direction, dest: &str, names: &[String]) -> Result<Vec<String>> {
        let taken: Box<dyn Fn(&str) -> bool> = match dir {
            Direction::Upload => {
                let have: HashSet<String> = self.list(dest)?.into_iter().map(|e| e.name).collect();
                Box::new(move |n| have.contains(n))
            }
            Direction::Download => {
                let dest = PathBuf::from(dest);
                Box::new(move |n| dest.join(local::safe_name(n)).exists())
            }
        };
        Ok(names.iter().filter(|n| taken(n)).cloned().collect())
    }

    pub fn enqueue(
        self: &Arc<Self>,
        direction: Direction,
        items: Vec<Item>,
        dest: String,
        policy: Policy,
    ) -> u64 {
        let title = match items.as_slice() {
            [one] => one.name.clone(),
            many => format!("{} и ещё {}", many[0].name, many.len() - 1),
        };
        let cancel = Arc::new(AtomicBool::new(false));
        let id = {
            let mut st = self.state();
            let id = st.next_id;
            st.next_id += 1;
            st.batches.push(Batch {
                id,
                direction,
                title,
                dest: dest.clone(),
                landed: vec![],
                scanning: true,
                jobs: VecDeque::new(),
                running: 0,
                files_total: 0,
                files_done: 0,
                bytes_total: 0,
                bytes_done: Arc::new(AtomicU64::new(0)),
                failed: vec![],
                cancel: cancel.clone(),
                held: vec![],
                cut: false,
                current: String::new(),
                speed: 0.0,
                measured: (Instant::now(), 0),
            });
            id
        };
        self.start_ticker();
        let me = self.clone();
        thread::spawn(move || {
            let scan = Scan { session: &me, id, policy, cancel: &cancel };
            match direction {
                Direction::Upload => scan.upload(&items, &dest),
                Direction::Download => scan.download(&items, Path::new(&dest)),
            }
            me.edit(id, |b| b.scanning = false);
        });
        id
    }

    fn edit<T>(&self, id: u64, f: impl FnOnce(&mut Batch) -> T) -> Option<T> {
        self.state().batches.iter_mut().find(|b| b.id == id).map(f)
    }

    fn push(self: &Arc<Self>, id: u64, job: Job) {
        self.edit(id, |b| {
            b.files_total += 1;
            b.bytes_total += job.size.unwrap_or(0);
            b.jobs.push_back(job);
        });
        self.start_workers();
    }

    pub fn cancel(&self, id: u64) {
        self.edit(id, |b| {
            b.cancel.store(true, Ordering::Relaxed);
            b.cut |= b.scanning;
            b.held.extend(std::mem::take(&mut b.jobs));
        });
        self.publish();
    }

    pub fn retry(self: &Arc<Self>, id: u64) {
        self.edit(id, |b| {
            if !b.settled() || b.cut {
                return;
            }
            b.cancel = Arc::new(AtomicBool::new(false));
            b.jobs.extend(std::mem::take(&mut b.held));
            for f in std::mem::take(&mut b.failed) {
                b.jobs.extend(f.job);
            }
            b.measured = (Instant::now(), b.bytes_done.load(Ordering::Relaxed));
        });
        self.start_ticker();
        self.start_workers();
    }

    pub fn dismiss(&self, id: u64) {
        self.state().batches.retain(|b| b.id != id || !b.settled());
        self.publish();
    }

    fn publish(&self) {
        let views: Vec<_> = self.state().batches.iter().map(Batch::view).collect();
        (self.emit)("transfers", json!(views));
    }

    fn start_ticker(self: &Arc<Self>) {
        if std::mem::replace(&mut self.state().ticking, true) {
            return;
        }
        let me = self.clone();
        thread::spawn(move || {
            loop {
                let idle = {
                    let mut st = me.state();
                    for b in &mut st.batches {
                        let (at, was) = b.measured;
                        let now = b.bytes_done.load(Ordering::Relaxed);
                        let dt = at.elapsed().as_secs_f64();
                        if dt > 0.05 {
                            let v = now.saturating_sub(was) as f64 / dt;
                            b.speed = if b.speed == 0.0 { v } else { b.speed * 0.9 + v * 0.1 };
                            b.measured = (Instant::now(), now);
                        }
                    }
                    let idle = st.batches.iter().all(Batch::settled);
                    if idle {
                        st.ticking = false;
                    }
                    idle
                };
                me.publish();
                if idle {
                    return;
                }
                thread::sleep(TICK);
            }
        });
    }

    fn start_workers(self: &Arc<Self>) {
        let mut st = self.state();
        let waiting: usize = st.batches.iter().map(|b| b.jobs.len()).sum();
        let busy: usize = st.batches.iter().map(|b| b.running).sum();
        while st.workers < st.cap.min(waiting + busy) {
            st.workers += 1;
            let me = self.clone();
            thread::spawn(move || me.work());
        }
        drop(st);
        self.wake.notify_all();
    }

    /// Берёт следующий файл, чередуя партии, чтобы двигались все сразу.
    fn take(&self) -> Option<(u64, Job, Arc<AtomicBool>, Arc<AtomicU64>)> {
        let mut st = self.state();
        loop {
            if self.is_closed() {
                st.workers -= 1;
                return None;
            }
            let n = st.batches.len();
            for i in 0..n {
                let k = (st.turn + i) % n;
                let b = &mut st.batches[k];
                if let Some(job) = b.jobs.pop_front() {
                    b.running += 1;
                    b.current = job.name.clone();
                    let out = (b.id, job, b.cancel.clone(), b.bytes_done.clone());
                    st.turn = k + 1;
                    return Some(out);
                }
            }
            let (guard, timeout) = self.wake.wait_timeout(st, WORKER_IDLE).unwrap();
            st = guard;
            if timeout.timed_out() && st.batches.iter().all(|b| b.jobs.is_empty()) {
                st.workers -= 1;
                return None;
            }
        }
    }

    fn work(self: Arc<Self>) {
        let mut ftp: Option<Ftp> = None;
        while let Some((id, job, cancel, bytes)) = self.take() {
            let mut result = Err(FtpError::Cancelled);
            for attempt in 0..ATTEMPTS {
                if ftp.is_none() {
                    match self.dial() {
                        Ok(f) => ftp = Some(f),
                        Err(e) => {
                            // Скорее всего, упёрлись в лимит соединений: хватит и остальных.
                            let mut st = self.state();
                            if st.workers > 1 {
                                st.workers -= 1;
                                st.cap = st.workers;
                                if let Some(b) = st.batches.iter_mut().find(|b| b.id == id) {
                                    b.running -= 1;
                                    if cancel.load(Ordering::Relaxed) {
                                        b.held.push(job);
                                    } else {
                                        b.jobs.push_front(job);
                                    }
                                }
                                drop(st);
                                self.wake.notify_all();
                                return;
                            }
                            drop(st);
                            // Последняя попытка — через соединение просмотра.
                            result = self.with(|f| transfer(f, &job, self.direction(id), attempt, &cancel, &bytes));
                            if matches!(result, Err(FtpError::Io(_))) {
                                self.fail_rest(id, &e.to_string());
                            }
                            break;
                        }
                    }
                }
                let f = ftp.as_mut().unwrap();
                result = transfer(f, &job, self.direction(id), attempt, &cancel, &bytes);
                match &result {
                    Err(e) => {
                        if !matches!(e, FtpError::Reply(c, _) if *c != 421) {
                            ftp = None;
                        }
                        if !e.is_transient() || cancel.load(Ordering::Relaxed) {
                            break;
                        }
                        thread::sleep(Duration::from_millis(400 * (attempt as u64 + 1)));
                    }
                    Ok(()) => break,
                }
            }
            if cancel.load(Ordering::Relaxed) && result.is_err() {
                self.sweep(id, &job);
            }
            self.edit(id, |b| {
                b.running -= 1;
                match result {
                    Ok(()) => b.files_done += 1,
                    Err(_) if cancel.load(Ordering::Relaxed) => b.held.push(job),
                    Err(e) => {
                        b.failed.push(Failure { name: job.name.clone(), message: e.to_string(), job: Some(job) })
                    }
                }
            });
        }
        if let Some(mut f) = ftp {
            f.quit();
        }
    }

    fn direction(&self, id: u64) -> Direction {
        self.edit(id, |b| b.direction).unwrap_or(Direction::Download)
    }

    /// Связи нет совсем: не ждём тайм-аут на каждом из оставшихся файлов.
    fn fail_rest(&self, id: u64, message: &str) {
        self.edit(id, |b| {
            for job in std::mem::take(&mut b.jobs) {
                b.failed.push(Failure {
                    name: job.name.clone(),
                    message: message.to_string(),
                    job: Some(job),
                });
            }
        });
    }

    /// Убирает недокачанный кусок после отмены.
    fn sweep(&self, id: u64, job: &Job) {
        match self.direction(id) {
            Direction::Download => {
                let _ = fs::remove_file(part_path(&job.local));
            }
            Direction::Upload if !self.is_closed() => {
                let _ = self.with(|f| f.delete(&job.remote));
            }
            Direction::Upload => {}
        }
    }
}

fn part_path(p: &Path) -> PathBuf {
    let mut s = p.as_os_str().to_owned();
    s.push(local::PART);
    s.into()
}

fn transfer(
    ftp: &mut Ftp,
    job: &Job,
    direction: Direction,
    attempt: u32,
    cancel: &AtomicBool,
    bytes: &AtomicU64,
) -> Result<()> {
    if cancel.load(Ordering::Relaxed) {
        return Err(FtpError::Cancelled);
    }
    let counted = Cell::new(0u64);
    let progress = |n: u64| {
        counted.set(counted.get() + n);
        bytes.fetch_add(n, Ordering::Relaxed);
    };
    let result = match direction {
        Direction::Download => download(ftp, job, attempt, cancel, &progress),
        Direction::Upload => upload(ftp, job, cancel, &progress),
    };
    if result.is_err() {
        bytes.fetch_sub(counted.get(), Ordering::Relaxed);
    }
    result
}

fn download(ftp: &mut Ftp, job: &Job, attempt: u32, cancel: &AtomicBool, progress: &dyn Fn(u64)) -> Result<()> {
    let disk = |e: std::io::Error| FtpError::Other(format!("Не удалось записать файл. {}", local::describe(&e)));
    let part = part_path(&job.local);
    // Продолжаем только то, что сами начали в этой же попытке.
    let offset = match (attempt, fs::metadata(&part), job.size) {
        (1.., Ok(m), Some(size)) if m.len() < size => m.len(),
        _ => 0,
    };
    let mut file = fs::OpenOptions::new()
        .create(true)
        .write(true)
        .append(offset > 0)
        .truncate(offset == 0)
        .open(&part)
        .map_err(disk)?;
    progress(offset);
    let got = offset + ftp.download(&job.remote, offset, &mut file, cancel, progress)?;
    if job.size.is_some_and(|s| got < s) {
        return Err(FtpError::Io("Файл пришёл не целиком".into()));
    }
    if let Some(ms) = job.modified.and_then(|m| u64::try_from(m).ok()) {
        let _ = file.set_modified(UNIX_EPOCH + Duration::from_millis(ms));
    }
    drop(file);
    fs::rename(&part, &job.local).map_err(disk)
}

fn upload(ftp: &mut Ftp, job: &Job, cancel: &AtomicBool, progress: &dyn Fn(u64)) -> Result<()> {
    let mut file = fs::File::open(&job.local)
        .map_err(|e| FtpError::Other(format!("Не удалось прочитать файл. {}", local::describe(&e))))?;
    ftp.upload(&job.remote, &mut file, cancel, progress)?;
    if let Some(ms) = job.modified {
        ftp.set_modified(&job.remote, ms)?;
    }
    Ok(())
}

/// Обходит выбранное и раскладывает его на отдельные файлы.
struct Scan<'a> {
    session: &'a Arc<Session>,
    id: u64,
    policy: Policy,
    cancel: &'a AtomicBool,
}

impl Scan<'_> {
    fn stop(&self) -> bool {
        self.cancel.load(Ordering::Relaxed)
    }
    fn fail(&self, name: &str, message: String) {
        if !self.stop() {
            self.session.edit(self.id, |b| {
                b.failed.push(Failure { job: None, name: name.to_string(), message })
            });
        }
    }
    fn push(&self, job: Job) {
        if !self.stop() {
            self.session.push(self.id, job);
        }
    }
    fn landed(&self, name: &str) {
        self.session.edit(self.id, |b| b.landed.push(name.to_string()));
    }

    fn upload(&self, items: &[Item], dest: &str) {
        let mut have: HashMap<String, Kind> = match self.session.list(dest) {
            Ok(l) => l.into_iter().map(|e| (e.name, e.kind)).collect(),
            Err(e) => return self.fail(dest, e.to_string()),
        };
        for item in items {
            let mut name = item.name.clone();
            if self.policy == Policy::Rename {
                name = unique(&name, |n| have.contains_key(n));
            }
            self.landed(&name);
            self.upload_one(Path::new(&item.path), dest, &name, &have);
            have.insert(name, Kind::File);
        }
    }

    fn upload_one(&self, src: &Path, dir: &str, name: &str, have: &HashMap<String, Kind>) {
        if self.stop() {
            return;
        }
        let meta = match fs::metadata(src) {
            Ok(m) => m,
            Err(e) => return self.fail(name, format!("Не удалось прочитать. {}", local::describe(&e))),
        };
        let remote = join(dir, name);
        let there = have.get(name).copied();
        if !meta.is_dir() {
            match there {
                Some(Kind::Dir) => return self.fail(name, "На сервере уже есть папка с таким именем".into()),
                Some(_) if self.policy == Policy::Skip => return,
                _ => {}
            }
            return self.push(Job {
                local: src.into(),
                remote,
                name: name.into(),
                size: Some(meta.len()),
                modified: local::modified_ms(&meta),
            });
        }
        let inside: HashMap<String, Kind> = match there {
            None => {
                if let Err(e) = self.session.with(|f| f.mkdir(&remote)) {
                    return self.fail(name, e.to_string());
                }
                HashMap::new()
            }
            Some(Kind::File) => return self.fail(name, "На сервере уже есть файл с таким именем".into()),
            Some(_) => match self.session.list(&remote) {
                Ok(l) => l.into_iter().map(|e| (e.name, e.kind)).collect(),
                Err(e) => return self.fail(name, e.to_string()),
            },
        };
        let entries = match fs::read_dir(src) {
            Ok(r) => r.flatten(),
            Err(e) => return self.fail(name, format!("Не удалось открыть папку. {}", local::describe(&e))),
        };
        for e in entries {
            // Ссылки на папки пропускаем: они могут вести по кругу.
            let link = e.file_type().is_ok_and(|t| t.is_symlink());
            if link && e.path().is_dir() {
                continue;
            }
            self.upload_one(&e.path(), &remote, &e.file_name().to_string_lossy(), &inside);
        }
    }

    fn download(&self, items: &[Item], dest: &Path) {
        let mut used = HashSet::new();
        for item in items {
            let e = Entry {
                name: item.name.clone(),
                kind: item.kind,
                size: item.size,
                modified: item.modified,
                hidden: false,
            };
            if let Some(name) = self.download_one(&item.path, &e, dest, &mut used, true) {
                self.landed(&name);
            }
        }
    }

    fn download_one(
        &self,
        remote: &str,
        e: &Entry,
        dir: &Path,
        used: &mut HashSet<String>,
        top: bool,
    ) -> Option<String> {
        if self.stop() {
            return None;
        }
        let mut name = local::safe_name(&e.name);
        let rename = top && self.policy == Policy::Rename;
        // «Файл» и «файл» на сервере — разные имена, а в Windows одно и то же.
        name = unique(&name, |n| {
            used.contains(&n.to_lowercase()) || (rename && dir.join(n).exists())
        });
        used.insert(name.to_lowercase());
        let local = dir.join(&name);

        let mut kind = e.kind;
        if kind == Kind::Link {
            if self.session.with(|f| f.cwd(remote)).is_ok() {
                if !top {
                    return None;
                }
                kind = Kind::Dir;
            } else {
                kind = Kind::File;
            }
        }
        if kind == Kind::File {
            if local.is_dir() {
                self.fail(&name, "На ПК уже есть папка с таким именем".into());
                return None;
            }
            if !(self.policy == Policy::Skip && local.exists()) {
                self.push(Job {
                    local,
                    remote: remote.into(),
                    name: name.clone(),
                    size: e.size,
                    modified: e.modified,
                });
            }
            return Some(name);
        }
        if let Err(err) = fs::create_dir_all(&local) {
            self.fail(&name, format!("Не удалось создать папку. {}", local::describe(&err)));
            return None;
        }
        match self.session.list(remote) {
            Ok(list) => {
                let mut used = HashSet::new();
                for c in &list {
                    self.download_one(&join(remote, &c.name), c, &local, &mut used, false);
                }
            }
            Err(err) => self.fail(&name, err.to_string()),
        }
        Some(name)
    }
}

/// «отчёт.pdf» → «отчёт (2).pdf», если имя занято.
pub fn unique(name: &str, taken: impl Fn(&str) -> bool) -> String {
    if !taken(name) {
        return name.to_string();
    }
    let (stem, ext) = match name.rfind('.') {
        Some(i) if i > 0 => name.split_at(i),
        _ => (name, ""),
    };
    (2..).map(|n| format!("{stem} ({n}){ext}")).find(|n| !taken(n)).unwrap()
}
