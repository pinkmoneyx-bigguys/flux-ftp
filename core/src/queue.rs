//! The transfer queue. It is shared by all tabs, has connections of its own and survives a restart.
//!
//! One action of the person is one batch, however many files it holds. A batch first walks through
//! the chosen folders and compares them with the destination. Folders are merged: only files whose
//! name is taken are touched, each by the chosen action, and nothing else at the destination changes.

use crate::config::{Action, config, left_out};
use crate::error::{Error, Result};
use crate::listing::{Entry, Kind};
use crate::local;
use crate::msg;
use crate::msg::Msg;
use crate::remote::{self, Logger, Remote, Target, join, parent, read_failed, write_failed};
use crate::session::{Emit, Item, Session};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::{HashMap, HashSet, VecDeque, hash_map::RandomState};
use std::fs;
use std::hash::BuildHasher;
use std::io::{Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{Arc, Condvar, Mutex, MutexGuard};
use std::thread;
use std::time::{Duration, Instant, UNIX_EPOCH};

const WORKER_IDLE: Duration = Duration::from_secs(20);
const TICK: Duration = Duration::from_millis(100);
/// The speed is an average over this long: data often goes in bursts.
const SPEED_OVER: Duration = Duration::from_secs(3);
const SAVE_EVERY: Duration = Duration::from_secs(4);
/// While folders are still being read, a question waits this long, so that it covers more files.
const GATHER: Duration = Duration::from_millis(1200);
/// Files of an open batch shown at once.
const SHOWN: usize = 300;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Direction {
    Upload,
    Download,
}

/// The file that already has the name at the destination.
#[derive(Debug, Clone, Serialize, Deserialize)]
struct There {
    size: Option<u64>,
    modified: Option<i64>,
    rough: u8,
    /// A name next to it that is free.
    free: String,
    /// The rights it has on the server, for the file that takes its place.
    #[serde(default)]
    perms: Option<u32>,
    #[serde(default)]
    link: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
enum Stage {
    Running,
    Failed,
    Asking,
    Waiting,
    Done,
    Skipped,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct Job {
    id: u64,
    local: PathBuf,
    remote: String,
    /// Path inside the batch, for people.
    name: String,
    size: Option<u64>,
    modified: Option<i64>,
    /// How rough the source's time is, as in `Entry`.
    #[serde(default)]
    rough: u8,
    there: Option<There>,
    stage: Stage,
    /// Bytes of ours are at the destination, so the rest can be added to them.
    #[serde(default)]
    started: bool,
    /// Goes to a temporary name first.
    #[serde(default)]
    temp: bool,
    /// What makes that name one nobody can guess: a link waiting under it would lead the file elsewhere.
    #[serde(default)]
    tag: String,
    /// Continues the file that was found at the destination.
    #[serde(default)]
    append: bool,
    #[serde(default)]
    tries: u32,
    #[serde(default)]
    error: Option<Msg>,
    /// The folder walk itself failed here: there is no file to send again.
    #[serde(default)]
    scan: bool,
    #[serde(skip)]
    moved: Arc<AtomicU64>,
}

enum Verdict {
    Go { append: bool },
    Rename,
    Skip,
}

impl Job {
    /// The source is newer, or nobody can tell.
    fn newer(&self, there: &There) -> bool {
        let slack = match self.rough.max(there.rough) {
            0 => 2_000,
            1 => 60_000,
            _ => 86_400_000,
        };
        match (self.modified, there.modified) {
            (Some(a), Some(b)) => a > b + slack,
            _ => true,
        }
    }
    fn differs(&self, there: &There) -> bool {
        self.size.is_none() || self.size != there.size
    }
    fn changed(&self) -> bool {
        self.there.as_ref().is_some_and(|t| self.differs(t) || self.newer(t))
    }
    fn judge(&self, action: Action) -> Verdict {
        let Some(t) = &self.there else { return Verdict::Go { append: false } };
        let go = |yes| if yes { Verdict::Go { append: false } } else { Verdict::Skip };
        match action {
            Action::Ask | Action::Skip => Verdict::Skip,
            Action::Replace => go(true),
            Action::Newer => go(self.newer(t)),
            Action::Size => go(self.differs(t)),
            Action::Changed => go(self.changed()),
            Action::Rename => Verdict::Rename,
            Action::Resume => match (self.size, t.size) {
                (Some(a), Some(b)) if b < a => Verdict::Go { append: b > 0 },
                (Some(_), Some(_)) => Verdict::Skip,
                _ => go(true),
            },
        }
    }
    fn part(&self) -> PathBuf {
        let mut s = self.local.as_os_str().to_owned();
        s.push(local::PART);
        s.into()
    }
    /// It takes the place of a file, which has to stay until this one is whole. A link is written through
    /// instead: renaming would put a file where the link was.
    fn takes_a_place(&self) -> bool {
        !self.append && self.there.as_ref().is_some_and(|t| !t.link)
    }
    fn goes_to(&self) -> String {
        match (self.temp, self.tag.as_str()) {
            (false, _) => self.remote.clone(),
            (true, "") => format!("{}{}", self.remote, local::PART),
            (true, tag) => format!("{}.{tag}{}", self.remote, local::PART),
        }
    }
}

#[derive(Serialize, Deserialize)]
struct Batch {
    id: u64,
    site: String,
    site_name: String,
    direction: Direction,
    /// The first of the chosen items and how many there are.
    name: String,
    count: usize,
    dest: String,
    landed: Vec<String>,
    scanning: bool,
    jobs: Vec<Job>,
    /// How files whose name is taken are treated; `None` until the person decides.
    policy: Option<Action>,
    rank: i64,
    hold: bool,
    /// Why it stopped by itself.
    note: Option<Msg>,
    files_total: usize,
    files_done: usize,
    skipped: usize,
    bytes_total: u64,
    /// The program ended while folders were being read, so the list of files is not complete.
    #[serde(default)]
    cut: bool,

    #[serde(skip)]
    waiting: VecDeque<usize>,
    #[serde(skip)]
    asking: Vec<usize>,
    #[serde(skip)]
    asked_at: Option<Instant>,
    #[serde(skip)]
    running: usize,
    #[serde(skip)]
    removed: bool,
    #[serde(skip)]
    open: bool,
    /// Bytes at the destination, and bytes that really went over the wire.
    #[serde(skip)]
    bytes_done: Arc<AtomicU64>,
    #[serde(skip)]
    wire: Arc<AtomicU64>,
    #[serde(skip)]
    cancel: Arc<AtomicBool>,
    #[serde(skip)]
    current: String,
    #[serde(skip)]
    speed: f64,
    #[serde(skip)]
    measured: VecDeque<(Instant, u64)>,
    #[serde(skip)]
    served: u64,
}

impl Batch {
    fn settled(&self) -> bool {
        !self.scanning && self.waiting.is_empty() && self.asking.is_empty() && self.running == 0
    }
    fn moving(&self) -> bool {
        self.running > 0 || (!self.hold && (self.scanning || !self.waiting.is_empty()))
    }
    fn failed(&self) -> impl Iterator<Item = &Job> {
        self.jobs.iter().filter(|j| j.stage == Stage::Failed)
    }

    /// Puts a file where the action sends it.
    fn admit(&mut self, i: usize, action: Action) {
        let job = &mut self.jobs[i];
        match job.judge(action) {
            Verdict::Skip => {
                job.stage = Stage::Skipped;
                self.skipped += 1;
                return;
            }
            Verdict::Go { append } => job.append = append,
            Verdict::Rename => {
                let free = job.there.take().map(|t| t.free).unwrap_or_default();
                let old = own_name(&job.remote, &job.local, self.direction);
                job.name = format!("{}{free}", &job.name[..job.name.len() - old.len().min(job.name.len())]);
                if !job.name.contains('/') {
                    self.landed.iter_mut().filter(|n| **n == old).for_each(|n| *n = free.clone());
                }
                match self.direction {
                    Direction::Upload => job.remote = join(remote::parent(&job.remote), &free),
                    Direction::Download => job.local = job.local.with_file_name(&free),
                }
            }
        }
        job.stage = Stage::Waiting;
        self.files_total += 1;
        self.bytes_total += job.size.unwrap_or(0);
        self.waiting.push_back(i);
    }

    fn question(&self) -> Option<Value> {
        // files that really differ come up first
        let first = self.asking.iter().find(|i| self.jobs[**i].changed()).or(self.asking.first());
        let first = &self.jobs[*first?];
        if self.scanning && self.asked_at.is_some_and(|t| t.elapsed() < GATHER) {
            return None;
        }
        let t = first.there.as_ref()?;
        let changed = self.asking.iter().filter(|i| self.jobs[**i].changed()).count();
        Some(json!({
            "count": self.asking.len(),
            "changed": changed,
            "same": self.asking.len() - changed,
            "fresh": self.files_total,
            "scanning": self.scanning,
            "file": {
                "id": first.id, "name": first.name,
                "size": first.size, "modified": first.modified,
                "thereSize": t.size, "thereModified": t.modified,
                "newer": first.newer(t), "changed": first.changed(),
            },
        }))
    }

    fn view(&self, paused: bool) -> Value {
        let failed = self.failed().count();
        let hold = self.hold || paused;
        let state = if self.settled() {
            if failed > 0 || self.cut { "failed" } else { "done" }
        } else if self.running > 0 {
            "running"
        } else if hold && !self.waiting.is_empty() {
            "paused"
        } else if self.scanning {
            "scanning"
        } else if self.waiting.is_empty() {
            "asking"
        } else {
            "waiting"
        };
        let done = self.bytes_done.load(Relaxed);
        let left = self.bytes_total.saturating_sub(done) as f64;
        let mut v = json!({
            "id": self.id, "site": self.site, "siteName": self.site_name,
            "direction": self.direction, "name": self.name, "count": self.count,
            "dest": self.dest, "landed": self.landed,
            "state": state, "settled": self.settled(), "moving": self.moving() && !(hold && self.running == 0),
            "scanning": self.scanning, "open": self.open,
            "filesTotal": self.files_total, "filesDone": self.files_done, "skipped": self.skipped,
            "bytesTotal": self.bytes_total, "bytesDone": done,
            "speed": self.speed,
            "eta": (self.speed > 1.0 && !self.scanning).then_some(left / self.speed),
            "current": self.current,
            "errorCount": failed,
            "error": self.failed().next().and_then(|j| j.error.clone()),
            "canRetry": self.failed().any(|j| !j.scan),
            "note": if self.cut { Some(msg!("Flux FTP was closed while folders were being read, so some files may be missing here")) } else { self.note.clone() },
            "question": self.question(),
        });
        if self.open {
            let mut rows: Vec<&Job> = self.jobs.iter().collect();
            rows.sort_by_key(|j| j.stage);
            v["files"] = rows
                .iter()
                .take(SHOWN)
                .map(|j| {
                    json!({
                        "id": j.id, "name": j.name, "stage": j.stage, "size": j.size,
                        "done": if j.stage == Stage::Done { j.size.unwrap_or(0) } else { j.moved.load(Relaxed) },
                        "error": j.error, "scan": j.scan,
                        "local": j.local, "remote": j.remote,
                    })
                })
                .collect();
            v["hidden"] = json!(rows.len().saturating_sub(SHOWN));
        }
        v
    }
}

/// The name a job has at its destination.
fn own_name(remote: &str, local: &Path, d: Direction) -> String {
    match d {
        Direction::Upload => remote.rsplit('/').next().unwrap_or(remote).to_string(),
        Direction::Download => local.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default(),
    }
}

#[derive(Default)]
struct Pool {
    workers: usize,
    /// How many connections the server really puts up with.
    cap: usize,
}

struct State {
    batches: Vec<Batch>,
    pools: HashMap<String, Pool>,
    paused: bool,
    ticking: bool,
    next: u64,
    turn: u64,
    saved: Instant,
}

/// What the queue has to know about the rest of the program.
pub struct Links {
    pub target: Box<dyn Fn(&str) -> Result<Target> + Send + Sync>,
    /// Connections a site allows at once.
    pub limit: Box<dyn Fn(&str) -> usize + Send + Sync>,
    /// A tab connected to the site.
    pub session: Box<dyn Fn(&str) -> Option<Arc<Session>> + Send + Sync>,
}

pub struct Queue {
    state: Mutex<State>,
    wake: Condvar,
    links: Links,
    emit: Emit,
    log: Logger,
    file: PathBuf,
    closing: AtomicBool,
}

pub struct Order {
    pub direction: Direction,
    pub items: Vec<Item>,
    pub dest: String,
    /// `None`: as in the settings.
    pub action: Option<Action>,
    pub hold: bool,
    pub site_name: String,
}

struct Turn {
    batch: u64,
    index: usize,
    job: Job,
    direction: Direction,
    cancel: Arc<AtomicBool>,
    bytes: Arc<AtomicU64>,
    wire: Arc<AtomicU64>,
}

impl Queue {
    pub fn new(file: PathBuf, links: Links, emit: Emit, log: Logger) -> Arc<Queue> {
        let mut batches: Vec<Batch> =
            fs::read(&file).ok().and_then(|raw| serde_json::from_slice(&raw).ok()).unwrap_or_default();
        let mut next = 1;
        for b in &mut batches {
            // After a start nothing moves until the person says so.
            b.hold = true;
            b.cut |= std::mem::take(&mut b.scanning);
            next = next.max(b.id + 1);
            let mut bytes = 0;
            for (i, j) in b.jobs.iter_mut().enumerate() {
                next = next.max(j.id + 1);
                match j.stage {
                    Stage::Running | Stage::Waiting => {
                        j.stage = Stage::Waiting;
                        b.waiting.push_back(i);
                    }
                    Stage::Asking => b.asking.push(i),
                    Stage::Done => bytes += j.size.unwrap_or(0),
                    _ => {}
                }
            }
            b.bytes_done.store(bytes, Relaxed);
        }
        Arc::new(Queue {
            state: Mutex::new(State {
                batches,
                pools: HashMap::new(),
                paused: false,
                ticking: false,
                next,
                turn: 0,
                saved: Instant::now(),
            }),
            wake: Condvar::new(),
            links,
            emit,
            log,
            file,
            closing: AtomicBool::new(false),
        })
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }
    fn edit<T>(&self, id: u64, f: impl FnOnce(&mut Batch) -> T) -> Option<T> {
        self.state().batches.iter_mut().find(|b| b.id == id && !b.removed).map(f)
    }

    // ---------- What the person does ----------

    pub fn add(self: &Arc<Self>, session: Arc<Session>, order: Order) -> u64 {
        let c = config();
        let default = if order.direction == Direction::Upload { c.on_upload } else { c.on_download };
        let policy = Some(order.action.unwrap_or(default)).filter(|a| *a != Action::Ask);
        let id = {
            let mut st = self.state();
            let id = st.next;
            st.next += 1;
            st.batches.push(Batch {
                id,
                site: session.site.clone(),
                site_name: order.site_name,
                direction: order.direction,
                name: order.items[0].name.clone(),
                count: order.items.len(),
                dest: order.dest.clone(),
                landed: vec![],
                scanning: true,
                jobs: vec![],
                policy,
                rank: 0,
                hold: order.hold,
                note: None,
                files_total: 0,
                files_done: 0,
                skipped: 0,
                bytes_total: 0,
                cut: false,
                waiting: VecDeque::new(),
                asking: vec![],
                asked_at: None,
                running: 0,
                removed: false,
                open: false,
                bytes_done: Arc::default(),
                wire: Arc::default(),
                cancel: Arc::default(),
                current: String::new(),
                speed: 0.0,
                measured: VecDeque::new(),
                served: 0,
            });
            id
        };
        self.start_ticker();
        let me = self.clone();
        thread::spawn(move || {
            let scan = Scan { queue: &me, session: &session, id };
            match order.direction {
                Direction::Upload => scan.upload(&order.items, &order.dest),
                Direction::Download => scan.download(&order.items, Path::new(&order.dest)),
            }
            me.edit(id, |b| b.scanning = false);
            me.changed();
        });
        id
    }

    /// Decides about files whose name is taken: one of them, or all of the batch, those still to be found included.
    pub fn answer(self: &Arc<Self>, id: u64, action: Action, file: Option<u64>) {
        self.edit(id, |b| {
            if file.is_none() {
                b.policy = Some(action);
            }
            let all = std::mem::take(&mut b.asking);
            for i in all {
                if file.is_none_or(|f| b.jobs[i].id == f) {
                    b.admit(i, action);
                } else {
                    b.asking.push(i);
                }
            }
        });
        self.go();
    }

    pub fn pause(&self, id: u64) {
        self.edit(id, |b| {
            b.hold = true;
            b.cancel.store(true, Relaxed);
        });
        self.changed();
    }
    pub fn resume(self: &Arc<Self>, id: u64) {
        self.edit(id, Self::unhold);
        self.go();
    }
    fn unhold(b: &mut Batch) {
        b.hold = false;
        b.note = None;
        b.cancel = Arc::default();
    }
    pub fn pause_all(self: &Arc<Self>, on: bool) {
        {
            let mut st = self.state();
            st.paused = on;
            for b in &mut st.batches {
                if on {
                    b.cancel.store(true, Relaxed);
                } else {
                    Self::unhold(b);
                }
            }
        }
        self.go();
    }

    pub fn retry(self: &Arc<Self>, id: u64, file: Option<u64>) {
        self.edit(id, |b| {
            for (i, j) in b.jobs.iter_mut().enumerate() {
                if j.stage == Stage::Failed && !j.scan && file.is_none_or(|f| f == j.id) {
                    j.stage = Stage::Waiting;
                    j.error = None;
                    j.tries = 0;
                    b.waiting.push_back(i);
                }
            }
            Self::unhold(b);
        });
        self.go();
    }

    /// Ahead of everything else.
    pub fn first(self: &Arc<Self>, id: u64) {
        let mut st = self.state();
        let top = st.batches.iter().map(|b| b.rank).max().unwrap_or(0) + 1;
        if let Some(b) = st.batches.iter_mut().find(|b| b.id == id) {
            b.rank = top;
        }
        drop(st);
        self.go();
    }

    pub fn show(&self, id: u64, on: bool) {
        self.edit(id, |b| b.open = on);
        self.changed();
    }

    /// Takes a batch, or files that are not moving, off the list.
    pub fn remove(self: &Arc<Self>, id: u64, file: Option<u64>) {
        let Some(file) = file else {
            let mut st = self.state();
            if let Some(b) = st.batches.iter_mut().find(|b| b.id == id) {
                b.removed = true;
                b.hold = true;
                b.cancel.store(true, Relaxed);
            }
            drop(st);
            self.bury();
            return self.changed();
        };
        let gone = self.edit(id, |b| {
            let i = b.jobs.iter().position(|j| j.id == file && j.stage != Stage::Running)?;
            b.waiting.retain(|x| *x != i);
            b.asking.retain(|x| *x != i);
            if matches!(b.jobs[i].stage, Stage::Waiting | Stage::Failed) && !b.jobs[i].scan {
                b.files_total -= 1;
                b.bytes_total = b.bytes_total.saturating_sub(b.jobs[i].size.unwrap_or(0));
                b.bytes_done.fetch_sub(b.jobs[i].moved.swap(0, Relaxed), Relaxed);
            }
            b.jobs[i].stage = Stage::Skipped;
            b.jobs[i].scan = false;
            Some((b.site.clone(), b.direction, vec![b.jobs[i].clone()]))
        });
        if let Some((site, d, jobs)) = gone.flatten() {
            self.sweep(site, d, jobs);
        }
        self.changed();
    }
    pub fn clear(self: &Arc<Self>) {
        self.state().batches.retain(|b| !(b.settled() && b.failed().next().is_none() && !b.cut));
        self.changed();
    }

    /// Lets go of removed batches once nothing of them is moving.
    fn bury(self: &Arc<Self>) {
        let mut gone = vec![];
        self.state().batches.retain_mut(|b| {
            let dead = b.removed && b.running == 0;
            if dead {
                gone.push((b.site.clone(), b.direction, std::mem::take(&mut b.jobs)));
            }
            !dead
        });
        for (site, d, jobs) in gone {
            self.sweep(site, d, jobs);
        }
    }

    /// Clears away unfinished pieces of files that will not be continued. A file that was at the
    /// destination before is never deleted, not even when it was being replaced.
    fn sweep(self: &Arc<Self>, site: String, direction: Direction, jobs: Vec<Job>) {
        let left: Vec<Job> =
            jobs.into_iter().filter(|j| j.started && !j.append && j.stage != Stage::Done).collect();
        if direction == Direction::Download {
            left.iter().for_each(|j| drop(fs::remove_file(j.part())));
            return;
        }
        let mut left: Vec<String> = left.iter().filter(|j| j.temp || j.there.is_none()).map(Job::goes_to).collect();
        if left.is_empty() {
            return;
        }
        let me = self.clone();
        thread::spawn(move || {
            // A server may hold on to a file for a moment after its transfer was cut
            for pause in [0, 400, 1200, 3000] {
                thread::sleep(Duration::from_millis(pause));
                // what has been sent there anew in the meantime is not a leftover
                left.retain(|p| !me.sends_to(&site, p));
                if left.is_empty() {
                    break;
                }
                if let Some(s) = (me.links.session)(&site) {
                    left.retain(|p| s.with(|f| f.delete(p)).is_err());
                } else if let Ok(mut c) = me.dial(&site) {
                    left.retain(|p| c.delete(p).is_err());
                    c.quit();
                }
            }
        });
    }

    fn sends_to(&self, site: &str, path: &str) -> bool {
        self.state().batches.iter().filter(|b| b.site == site && b.direction == Direction::Upload).any(|b| {
            let mut going = b.jobs.iter().filter(|j| matches!(j.stage, Stage::Waiting | Stage::Running));
            going.any(|j| j.remote == path || j.goes_to() == path)
        })
    }

    /// Stops everything and writes the queue down.
    pub fn close(&self) {
        self.closing.store(true, Relaxed);
        self.state().batches.iter().for_each(|b| b.cancel.store(true, Relaxed));
        self.wake.notify_all();
        let until = Instant::now() + Duration::from_millis(1500);
        while Instant::now() < until && self.state().batches.iter().any(|b| b.running > 0) {
            thread::sleep(Duration::from_millis(20));
        }
        self.save(&mut self.state());
    }

    // ---------- Keeping the interface and the disk up to date ----------

    fn save(&self, st: &mut State) {
        st.saved = Instant::now();
        let keep: Vec<Value> = st
            .batches
            .iter()
            .filter(|b| !b.removed && (!b.settled() || b.failed().next().is_some()))
            .map(|b| json!(b))
            .collect();
        if keep.is_empty() {
            let _ = fs::remove_file(&self.file);
            return;
        }
        let tmp = self.file.with_extension("tmp");
        if fs::write(&tmp, json!(keep).to_string()).is_ok() {
            let _ = fs::rename(&tmp, &self.file);
        }
    }
    pub fn publish(&self) {
        let v = {
            let st = self.state();
            json!({
                "paused": st.paused,
                "batches": st.batches.iter().filter(|b| !b.removed).map(|b| b.view(st.paused)).collect::<Vec<_>>(),
            })
        };
        (self.emit)("transfers", v);
    }
    fn changed(&self) {
        self.publish();
        self.save(&mut self.state());
    }
    fn go(self: &Arc<Self>) {
        self.start_ticker();
        self.start_workers();
        self.changed();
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
                        let now = b.wire.load(Relaxed);
                        // after a rest, or at the very start, the time counts from now
                        if b.measured.back().is_none_or(|m| m.0.elapsed() > TICK * 10) {
                            let was = b.measured.back().map_or(0, |m| m.1);
                            b.measured = [(Instant::now(), was)].into();
                        }
                        b.measured.push_back((Instant::now(), now));
                        // while nothing moves, only the latest count is kept to start from
                        let span = if b.running == 0 { Duration::ZERO } else { SPEED_OVER };
                        while b.measured.len() > 1 && b.measured[1].0.elapsed() >= span {
                            b.measured.pop_front();
                        }
                        let (at, was) = b.measured[0];
                        b.speed = now.saturating_sub(was) as f64 / at.elapsed().as_secs_f64().max(0.5);
                    }
                    if st.saved.elapsed() > SAVE_EVERY {
                        me.save(&mut st);
                    }
                    let paused = st.paused;
                    let idle = st.batches.iter().all(|b| b.running == 0 && !b.scanning && (paused || !b.moving()));
                    if idle {
                        st.ticking = false;
                        me.save(&mut st);
                    }
                    idle
                };
                me.publish();
                if idle || me.closing.load(Relaxed) {
                    return;
                }
                thread::sleep(TICK);
            }
        });
    }

    // ---------- Work ----------

    fn dial(&self, site: &str) -> Result<Box<dyn Remote>> {
        remote::connect(&(self.links.target)(site)?, self.log.clone(), &|_| {})
    }

    fn start_workers(self: &Arc<Self>) {
        let most = config().transfers.max(1);
        let mut st = self.state();
        let st = &mut *st;
        if !st.paused && !self.closing.load(Relaxed) {
            let mut need: HashMap<&str, usize> = HashMap::new();
            for b in st.batches.iter().filter(|b| !b.hold) {
                *need.entry(&b.site).or_default() += b.waiting.len() + b.running;
            }
            for (site, n) in need {
                let pool = st.pools.entry(site.to_string()).or_default();
                if pool.workers == 0 {
                    pool.cap = (self.links.limit)(site).clamp(1, 16);
                }
                while pool.workers < pool.cap.min(n).min(most) {
                    pool.workers += 1;
                    let (me, site) = (self.clone(), site.to_string());
                    thread::spawn(move || me.work(&site));
                }
            }
        }
        self.wake.notify_all();
    }

    /// The next file for a connection to `site`: batches moved to the front first, then in turns.
    fn pick(&self, st: &mut State, site: &str) -> Option<Turn> {
        let c = config();
        let busy = |st: &State, d: Option<Direction>| -> usize {
            st.batches.iter().filter(|b| d.is_none_or(|d| b.direction == d)).map(|b| b.running).sum()
        };
        if st.paused || busy(st, None) >= c.transfers.max(1) {
            return None;
        }
        let free = |d, limit| limit == 0 || busy(st, Some(d)) < limit;
        let (up, down) = (free(Direction::Upload, c.uploads), free(Direction::Download, c.downloads));
        let turn = st.turn + 1;
        let b = st
            .batches
            .iter_mut()
            .filter(|b| b.site == site && !b.hold && !b.waiting.is_empty())
            .filter(|b| if b.direction == Direction::Upload { up } else { down })
            .min_by_key(|b| (-b.rank, b.served))?;
        let index = b.waiting.pop_front()?;
        b.served = turn;
        b.running += 1;
        let job = &mut b.jobs[index];
        job.stage = Stage::Running;
        if !job.started {
            job.temp = c.safe_upload && b.direction == Direction::Upload && job.takes_a_place();
            job.tag = if job.temp { format!("{:08x}", RandomState::new().hash_one(job.id) as u32) } else { String::new() };
        }
        b.current = job.name.clone();
        st.turn = turn;
        Some(Turn {
            batch: b.id,
            index,
            job: job.clone(),
            direction: b.direction,
            cancel: b.cancel.clone(),
            bytes: b.bytes_done.clone(),
            wire: b.wire.clone(),
        })
    }

    fn take(&self, site: &str) -> Option<Turn> {
        let mut st = self.state();
        loop {
            if !self.closing.load(Relaxed)
                && let Some(t) = self.pick(&mut st, site)
            {
                return Some(t);
            }
            let (guard, wait) = self.wake.wait_timeout(st, WORKER_IDLE).unwrap_or_else(|e| e.into_inner());
            st = guard;
            let idle = st.paused || st.batches.iter().all(|b| b.site != site || b.hold || b.waiting.is_empty());
            if self.closing.load(Relaxed) || (wait.timed_out() && idle) {
                if let Some(p) = st.pools.get_mut(site) {
                    p.workers -= 1;
                }
                return None;
            }
        }
    }

    /// Puts a file back at the head of the line.
    fn put_back(&self, t: &Turn) {
        let mut st = self.state();
        if let Some(b) = st.batches.iter_mut().find(|b| b.id == t.batch) {
            b.running -= 1;
            b.jobs[t.index].stage = Stage::Waiting;
            b.waiting.push_front(t.index);
        }
    }

    fn work(self: Arc<Self>, site: &str) {
        let mut conn: Option<Box<dyn Remote>> = None;
        let mut dials = 0;
        while let Some(t) = self.take(site) {
            let result = match conn.take().map_or_else(|| self.dial(site), Ok) {
                Ok(mut c) => {
                    dials = 0;
                    let r = self.transfer(c.as_mut(), &t);
                    if r.as_ref().map_or_else(|e| e.keeps_connection(), |_| true) {
                        conn = Some(c);
                    }
                    r
                }
                Err(e) => {
                    {
                        let mut st = self.state();
                        let pool = st.pools.entry(site.to_string()).or_default();
                        if pool.workers > 1 {
                            // Most likely the server's limit of connections: the others will do.
                            pool.workers -= 1;
                            pool.cap = pool.workers;
                            drop(st);
                            self.put_back(&t);
                            self.wake.notify_all();
                            return;
                        }
                    }
                    // The last resort is the connection of an open tab.
                    let tab = (self.links.session)(site).filter(|_| matches!(e, Error::Io(_) | Error::Reply(..) | Error::Login(_)));
                    let r = tab.map(|s| s.with(|c| self.transfer(c, &t)));
                    match r {
                        Some(r) if !matches!(r, Err(Error::Io(_))) => r,
                        _ => {
                            self.put_back(&t);
                            dials += 1;
                            if e.is_transient() && dials <= config().retries {
                                self.rest(&t, Duration::from_secs(config().retry_delay));
                            } else {
                                self.give_up(site, &e);
                                dials = 0;
                            }
                            continue;
                        }
                    }
                }
            };
            self.finish(t, result);
        }
        if let Some(mut c) = conn {
            c.quit();
        }
    }

    fn rest(&self, t: &Turn, time: Duration) {
        let until = Instant::now() + time;
        while Instant::now() < until && !t.cancel.load(Relaxed) {
            thread::sleep(Duration::from_millis(50));
        }
    }

    /// The server cannot be reached: the batches wait, with the reason on them, instead of failing file by file.
    fn give_up(&self, site: &str, e: &Error) {
        for b in self.state().batches.iter_mut().filter(|b| b.site == site && !b.settled()) {
            b.hold = true;
            b.note = Some(e.msg());
        }
        self.changed();
    }

    fn finish(self: &Arc<Self>, t: Turn, result: Result<u64>) {
        let again = {
            let mut st = self.state();
            let Some(b) = st.batches.iter_mut().find(|b| b.id == t.batch) else { return };
            b.running -= 1;
            let job = &mut b.jobs[t.index];
            let mut again = None;
            match result {
                Ok(size) => {
                    job.stage = Stage::Done;
                    b.files_done += 1;
                    // The file may have changed since the folder was read.
                    b.bytes_total = (b.bytes_total + size).saturating_sub(job.size.unwrap_or(0));
                    job.size = Some(size);
                }
                Err(Error::Cancelled) => {
                    job.stage = Stage::Waiting;
                    b.waiting.push_front(t.index);
                }
                Err(e) if e.is_transient() && job.tries < config().retries => {
                    job.tries += 1;
                    job.stage = Stage::Waiting;
                    b.waiting.push_front(t.index);
                    again = Some(Duration::from_millis(500 * job.tries as u64));
                }
                Err(e) => {
                    job.stage = Stage::Failed;
                    job.error = Some(e.msg());
                }
            }
            again
        };
        self.wake.notify_all();
        self.bury();
        if let Some(time) = again {
            self.rest(&t, time);
        }
    }

    /// Moves one file; returns its size.
    fn transfer(&self, conn: &mut dyn Remote, t: &Turn) -> Result<u64> {
        if t.cancel.load(Relaxed) {
            return Err(Error::Cancelled);
        }
        // Where this run starts: what an earlier one has moved counts, the rest of its count is void.
        let start = |offset: u64| {
            let was = t.job.moved.swap(offset, Relaxed);
            t.bytes.fetch_add(offset.wrapping_sub(was), Relaxed);
        };
        let begun = AtomicBool::new(t.job.started);
        let progress = |n: u64| {
            if !begun.swap(true, Relaxed) {
                // Also in a batch that was just removed: its pieces have to be cleared away.
                let mut st = self.state();
                if let Some(b) = st.batches.iter_mut().find(|b| b.id == t.batch) {
                    b.jobs[t.index].started = true;
                }
            }
            t.job.moved.fetch_add(n, Relaxed);
            t.bytes.fetch_add(n, Relaxed);
            t.wire.fetch_add(n, Relaxed);
        };
        match t.direction {
            Direction::Upload => upload(conn, &t.job, &t.cancel, &start, &progress).map_err(|e| {
                if t.job.temp && !begun.load(Relaxed) && e.keeps_connection() {
                    return Error::Other(msg!(
                        "No temporary file could be made next to the old one. If this server only allows writing over it, turn off “Replace files under a temporary name” in the settings. %1",
                        e.msg()
                    ));
                }
                e
            }),
            Direction::Download => download(conn, &t.job, &t.cancel, &start, &progress),
        }
    }
}

/// Makes `path` an empty file that is as closed to others as the one it is for, before anything is in it.
fn keep_private(conn: &mut dyn Remote, path: &str, perms: u32, cancel: &Arc<AtomicBool>) -> Result<()> {
    conn.upload(path, 0, &mut std::io::empty(), cancel, &|_| ())?;
    // we still have to write into it
    let refused = match conn.chmod(path, perms | 0o200) {
        Err(e) if e.keeps_connection() => e,
        r => return r,
    };
    // Some servers give every file the same rights and let nobody change them. Then there is nothing to lose.
    let name = path.rsplit('/').next().unwrap_or(path);
    let given = conn.list(parent(path))?.into_iter().find(|e| e.name == name).and_then(|e| e.perms);
    if given.is_some_and(|p| p & 0o077 & !perms == 0) { Ok(()) } else { Err(refused) }
}

fn upload(conn: &mut dyn Remote, job: &Job, cancel: &Arc<AtomicBool>, start: &dyn Fn(u64), progress: &dyn Fn(u64)) -> Result<u64> {
    let mut file = fs::File::open(&job.local).map_err(|e| read_failed(&e))?;
    let meta = file.metadata().map_err(|e| read_failed(&e))?;
    let (size, modified) = (meta.len(), local::modified_ms(&meta));
    let same = job.size == Some(size) && job.modified == modified;
    let to = job.goes_to();
    let offset = if job.append || (job.started && same) {
        conn.size(&to)?.filter(|there| *there <= size).unwrap_or(0)
    } else {
        0
    };
    start(offset);
    if job.temp
        && offset == 0
        && let Some(perms) = job.there.as_ref().and_then(|t| t.perms).filter(|p| p & 0o004 == 0)
        && let Err(e) = keep_private(conn, &to, perms, cancel)
    {
        let _ = conn.delete(&to);
        return Err(e);
    }
    if offset == 0 || offset < size {
        file.seek(SeekFrom::Start(offset)).map_err(|e| read_failed(&e))?;
        conn.upload(&to, offset, &mut file, cancel, progress)?;
    }
    if job.temp {
        // A new file has the server's usual rights: a script would no longer run, a private file could be read.
        if let Some(perms) = job.there.as_ref().and_then(|t| t.perms) {
            let _ = conn.chmod(&to, perms);
        }
        conn.replace(&to, &job.remote)?;
    }
    if config().keep_times
        && let Some(ms) = modified
    {
        // The file itself has arrived; its date is no reason to call it a failure.
        let _ = conn.set_modified(&job.remote, ms);
    }
    Ok(size)
}

fn download(conn: &mut dyn Remote, job: &Job, cancel: &Arc<AtomicBool>, start: &dyn Fn(u64), progress: &dyn Fn(u64)) -> Result<u64> {
    // Until it is whole the file has another name, and the old one stays in place.
    let to = if job.append { job.local.clone() } else { job.part() };
    let mut offset = 0;
    let mut size = job.size;
    if job.append || job.started {
        size = conn.size(&job.remote)?.or(size);
        let have = fs::metadata(&to).map(|m| m.len()).unwrap_or(0);
        offset = if size == job.size && size.is_some_and(|s| have <= s) { have } else { 0 };
    }
    start(offset);
    let mut file = fs::OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&to)
        .map_err(|e| write_failed(&e))?;
    progress(0);
    file.set_len(offset).and_then(|_| file.seek(SeekFrom::Start(offset))).map_err(|e| write_failed(&e))?;
    let mut whole = offset;
    if offset == 0 || size.is_none_or(|s| offset < s) {
        whole += conn.download(&job.remote, offset, size, &mut file, cancel, progress)?;
    }
    if size.is_some_and(|s| whole < s) {
        return Err(Error::Io(msg!("The file did not arrive whole")));
    }
    if config().keep_times
        && let Some(ms) = job.modified.and_then(|m| u64::try_from(m).ok())
    {
        let _ = file.set_modified(UNIX_EPOCH + Duration::from_millis(ms));
    }
    drop(file);
    if !job.append {
        fs::rename(&to, &job.local).map_err(|e| write_failed(&e))?;
    }
    Ok(whole)
}

/// Walks through the chosen things and turns them into files to move.
struct Scan<'a> {
    queue: &'a Arc<Queue>,
    session: &'a Session,
    id: u64,
}

impl Scan<'_> {
    fn stop(&self) -> bool {
        self.queue.closing.load(Relaxed) || self.queue.edit(self.id, |_| ()).is_none()
    }
    fn fail(&self, name: &str, error: Msg) {
        let e = Entry::new(name.to_string(), Kind::File, None, None);
        self.push(PathBuf::new(), String::new(), name, &e, None, Some(error));
    }
    fn push(&self, local: PathBuf, remote: String, name: &str, e: &Entry, there: Option<There>, error: Option<Msg>) {
        let added = {
            let mut st = self.queue.state();
            let id = st.next;
            st.next += 1;
            st.batches.iter_mut().find(|b| b.id == self.id && !b.removed).map(|b| {
                let i = b.jobs.len();
                b.jobs.push(Job {
                    id,
                    local,
                    remote,
                    name: name.to_string(),
                    size: e.size,
                    modified: e.modified,
                    rough: e.rough,
                    stage: if error.is_some() { Stage::Failed } else { Stage::Asking },
                    there,
                    started: false,
                    temp: false,
                    tag: String::new(),
                    append: false,
                    tries: 0,
                    scan: error.is_some(),
                    error,
                    moved: Arc::default(),
                });
                match (&b.jobs[i], b.policy) {
                    (j, _) if j.scan => {}
                    (j, None) if j.there.is_some() => {
                        b.asking.push(i);
                        b.asked_at.get_or_insert_with(Instant::now);
                    }
                    (_, p) => b.admit(i, p.unwrap_or(Action::Replace)),
                }
            })
        };
        if added.is_some() {
            self.queue.start_workers();
        }
    }
    fn landed(&self, name: &str) {
        self.queue.edit(self.id, |b| b.landed.push(name.to_string()));
    }

    fn upload(&self, items: &[Item], dest: &str) {
        let mut have = match self.session.list(dest) {
            Ok(l) => by_name(l),
            Err(e) => return self.fail(dest, e.msg()),
        };
        for item in items {
            self.landed(&item.name);
            self.upload_one(Path::new(&item.path), dest, &item.name, &item.name, &have);
            have.entry(item.name.clone()).or_insert_with(|| Entry::new(item.name.clone(), Kind::File, None, None));
        }
    }

    fn upload_one(&self, src: &Path, dir: &str, name: &str, shown: &str, have: &HashMap<String, Entry>) {
        if self.stop() {
            return;
        }
        let meta = match fs::metadata(src) {
            Ok(m) => m,
            Err(e) => return self.fail(shown, msg!("Could not read the file. %1", local::describe(&e))),
        };
        let remote = join(dir, name);
        let there = have.get(name);
        if !meta.is_dir() {
            if there.is_some_and(|t| t.kind == Kind::Dir) {
                return self.fail(shown, msg!("The server already has a folder with this name"));
            }
            let there = there.map(|t| taken(t, unique(name, |n| have.contains_key(n))));
            let e = Entry::new(name.to_string(), Kind::File, Some(meta.len()), local::modified_ms(&meta));
            return self.push(src.into(), remote, shown, &e, there, None);
        }
        // A folder that is there already is merged with ours.
        let inside = match there.map(|t| t.kind) {
            Some(Kind::File) => return self.fail(shown, msg!("The server already has a file with this name")),
            Some(_) => self.session.list(&remote).map(by_name),
            None => match self.session.with(|f| f.mkdir(&remote)) {
                Ok(()) => Ok(HashMap::new()),
                // It may have appeared since we looked.
                Err(e) => self.session.list(&remote).map(by_name).map_err(|_| e),
            },
        };
        let inside = match inside {
            Ok(l) => l,
            Err(e) => return self.fail(shown, e.msg()),
        };
        let entries = match fs::read_dir(src) {
            Ok(r) => r.flatten(),
            Err(e) => return self.fail(shown, msg!("Could not open the folder. %1", local::describe(&e))),
        };
        let skip = &config().skip_local;
        for e in entries {
            let name = e.file_name().to_string_lossy().into_owned();
            let kind = e.file_type();
            // Links to folders are passed over: they may lead in circles.
            if kind.as_ref().is_ok_and(|t| t.is_symlink()) && e.path().is_dir() {
                continue;
            }
            if name.ends_with(local::PART) || left_out(skip, &name, kind.is_ok_and(|t| t.is_dir())) {
                continue;
            }
            self.upload_one(&e.path(), &remote, &name, &format!("{shown}/{name}"), &inside);
        }
    }

    fn download(&self, items: &[Item], dest: &Path) {
        let mut used = HashSet::new();
        for item in items {
            let e = Entry::new(item.name.clone(), item.kind, item.size, item.modified);
            if let Some(name) = self.download_one(&item.path, &e, dest, "", &mut used, true) {
                self.landed(&name);
            }
        }
    }

    fn download_one(&self, remote: &str, e: &Entry, dir: &Path, above: &str, used: &mut HashSet<String>, top: bool) -> Option<String> {
        if self.stop() {
            return None;
        }
        // "File" and "file" are two names on the server and one in Windows.
        let name = unique(&local::safe_name(&e.name), |n| used.contains(&n.to_lowercase()));
        used.insert(name.to_lowercase());
        let (local, shown) = (dir.join(&name), format!("{above}{name}"));
        let mut kind = e.kind;
        if kind == Kind::Link {
            let folder = self.session.with(|f| f.is_dir(remote)).unwrap_or(false);
            if folder && !top {
                return None;
            }
            kind = if folder { Kind::Dir } else { Kind::File };
        }
        if kind == Kind::File {
            let there = match fs::metadata(&local) {
                Ok(m) if m.is_dir() => {
                    self.fail(&shown, msg!("This computer already has a folder with this name"));
                    return None;
                }
                Ok(m) => {
                    let t = Entry::new(name.clone(), Kind::File, Some(m.len()), local::modified_ms(&m));
                    Some(taken(&t, unique(&name, |n| used.contains(&n.to_lowercase()) || dir.join(n).exists())))
                }
                Err(_) => None,
            };
            self.push(local, remote.to_string(), &shown, e, there, None);
            return Some(name);
        }
        if let Err(err) = fs::create_dir_all(&local) {
            self.fail(&shown, msg!("Could not create the folder. %1", local::describe(&err)));
            return None;
        }
        match self.session.list(remote) {
            Ok(list) => {
                let skip = &config().skip_remote;
                let mut used = HashSet::new();
                for c in list.iter().filter(|c| !left_out(skip, &c.name, c.kind == Kind::Dir)) {
                    self.download_one(&join(remote, &c.name), c, &local, &format!("{shown}/"), &mut used, false);
                }
            }
            Err(err) => self.fail(&shown, err.msg()),
        }
        Some(name)
    }
}

fn by_name(list: Vec<Entry>) -> HashMap<String, Entry> {
    list.into_iter().map(|e| (e.name.clone(), e)).collect()
}
fn taken(e: &Entry, free: String) -> There {
    There { size: e.size, modified: e.modified, rough: e.rough, free, perms: e.perms, link: e.kind == Kind::Link }
}

/// "report.pdf" becomes "report (2).pdf" when the name is taken.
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

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};

    /// A server that notes what is asked of it. `lets`: rights can be changed; `gives`: those of a new file.
    #[derive(Default)]
    struct Fake {
        said: Vec<String>,
        lets: bool,
        gives: u32,
    }
    impl Remote for Fake {
        fn encrypted(&self) -> bool {
            true
        }
        fn home(&mut self) -> Result<String> {
            Ok("/".into())
        }
        fn list(&mut self, path: &str) -> Result<Vec<Entry>> {
            self.said.push(format!("list {path}"));
            let mut e = Entry::new("key.pem.1a2b3c4d.fluxpart".into(), Kind::File, Some(0), None);
            e.perms = Some(self.gives);
            Ok(vec![e])
        }
        fn is_dir(&mut self, _: &str) -> Result<bool> {
            Ok(false)
        }
        fn size(&mut self, _: &str) -> Result<Option<u64>> {
            Ok(None)
        }
        fn mkdir(&mut self, _: &str) -> Result<()> {
            Ok(())
        }
        fn delete(&mut self, path: &str) -> Result<()> {
            self.said.push(format!("delete {path}"));
            Ok(())
        }
        fn rmdir(&mut self, _: &str) -> Result<()> {
            Ok(())
        }
        fn rename(&mut self, _: &str, _: &str) -> Result<()> {
            Ok(())
        }
        fn replace(&mut self, from: &str, to: &str) -> Result<()> {
            self.said.push(format!("replace {from} {to}"));
            Ok(())
        }
        fn chmod(&mut self, path: &str, mode: u32) -> Result<()> {
            self.said.push(format!("chmod {mode:o} {path}"));
            if self.lets { Ok(()) } else { Err(Error::Reply(502, "Not here".into())) }
        }
        fn set_modified(&mut self, _: &str, _: i64) -> Result<()> {
            Ok(())
        }
        fn command(&mut self, _: &str) -> Result<()> {
            Ok(())
        }
        fn noop(&mut self) -> Result<()> {
            Ok(())
        }
        fn quit(&mut self) {}
        fn download(&mut self, _: &str, _: u64, _: Option<u64>, _: &mut dyn Write, _: &Arc<AtomicBool>, _: &dyn Fn(u64)) -> Result<u64> {
            Ok(0)
        }
        fn upload(&mut self, path: &str, _: u64, input: &mut dyn Read, _: &Arc<AtomicBool>, _: &dyn Fn(u64)) -> Result<u64> {
            let mut b = vec![];
            input.read_to_end(&mut b).unwrap();
            self.said.push(format!("put {} {path}", b.len()));
            Ok(b.len() as u64)
        }
    }

    fn send(perms: Option<u32>, lets: bool, gives: u32) -> (bool, Vec<String>) {
        let local = std::env::temp_dir().join(format!("flux-ftp-key-{perms:?}-{lets}-{gives}"));
        fs::write(&local, "secret").unwrap();
        let job: Job = serde_json::from_value(json!({
            "id": 1, "local": local, "remote": "/ssl/key.pem", "name": "key.pem", "size": 6, "modified": null,
            "there": { "size": 3, "modified": null, "rough": 0, "free": "key (2).pem", "perms": perms },
            "stage": "running", "temp": true, "tag": "1a2b3c4d"
        }))
        .unwrap();
        let mut server = Fake { lets, gives, ..Fake::default() };
        let r = upload(&mut server, &job, &Arc::default(), &|_| (), &|_| ());
        fs::remove_file(local).unwrap();
        (r.is_ok(), server.said.iter().map(|s| s.replace("/ssl/key.pem.1a2b3c4d.fluxpart", "PART")).collect())
    }

    #[test]
    fn a_private_file_is_private_before_anything_is_in_it() {
        let (ok, said) = send(Some(0o600), true, 0o644);
        assert!(ok);
        assert_eq!(said, ["put 0 PART", "chmod 600 PART", "put 6 PART", "chmod 600 PART", "replace PART /ssl/key.pem"]);
        // read-only: writable for us until it is written
        assert_eq!(send(Some(0o440), true, 0o644).1[1..4], ["chmod 640 PART", "put 6 PART", "chmod 440 PART"]);
        // others may read the old one: nothing to hide
        assert_eq!(send(Some(0o755), true, 0o644).1, ["put 6 PART", "chmod 755 PART", "replace PART /ssl/key.pem"]);
    }

    #[test]
    fn a_private_file_is_not_sent_where_others_could_read_it() {
        let (ok, said) = send(Some(0o600), false, 0o644);
        assert!(!ok);
        assert_eq!(said, ["put 0 PART", "chmod 600 PART", "list /ssl", "delete PART"]);
        // a server that gives every file the rights the old one has
        let (ok, said) = send(Some(0o600), false, 0o600);
        assert!(ok);
        assert_eq!(said.last().unwrap(), "replace PART /ssl/key.pem");
    }
}
