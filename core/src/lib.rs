//! The core of Flux FTP. Three C functions are visible outside (see include/flux_ftp.h):
//! a command with JSON arguments goes in, a stream of events comes back.

mod config;
mod edit;
mod error;
mod filezilla;
mod ftp;
mod listing;
mod local;
mod msg;
mod net;
mod queue;
mod remote;
mod session;
mod sftp;
mod sites;

use config::{Action, Config, configure};
use edit::Edits;
use error::Error;
use msg::Msg;
use queue::{Direction, Links, Order, Queue};
use remote::{Asker, Auth, LogLine, Logger, Target};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use session::{Emit, Item, Query, Session, Task};
use sites::{Site, Sites};
use std::collections::HashMap;
use std::ffi::{CStr, CString, c_char, c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock, RwLock, mpsc};
use std::time::Duration;

#[derive(Debug)]
struct Fail {
    kind: &'static str,
    message: Msg,
    fingerprint: Option<String>,
}
type Answer = Result<Value, Fail>;

impl From<Error> for Fail {
    fn from(e: Error) -> Self {
        let message = e.msg();
        let (kind, fingerprint) = match e {
            Error::Identity { ssh, fingerprint, changed } => (
                match (ssh, changed) {
                    (false, false) => "cert",
                    (false, true) => "cert-changed",
                    (true, false) => "hostkey",
                    (true, true) => "hostkey-changed",
                },
                Some(fingerprint),
            ),
            Error::Login(_) => ("login", None),
            Error::Password(_) => ("password", None),
            Error::Insecure { downgrade } => (if downgrade { "downgrade" } else { "insecure" }, None),
            Error::Cancelled => ("cancelled", None),
            _ => ("error", None),
        };
        Fail { kind, message, fingerprint }
    }
}
impl From<Msg> for Fail {
    fn from(message: Msg) -> Self {
        Fail { kind: "error", message, fingerprint: None }
    }
}

struct App {
    sites: Arc<Sites>,
    /// Connected tabs.
    tabs: Arc<Mutex<HashMap<u64, Arc<Session>>>>,
    /// The latest attempt of each tab: a connection that comes late must not push out a newer one.
    attempts: Mutex<HashMap<u64, u64>>,
    queue: Arc<Queue>,
    edits: Arc<Edits>,
    tasks: Mutex<HashMap<u64, Arc<AtomicBool>>>,
    links: Arc<Targets>,
    log: Logger,
    emit: Emit,
    next: AtomicU64,
}

/// Turns entries of the server list into something to connect to.
struct Targets {
    sites: Arc<Sites>,
    ask: Asker,
    ssh: Mutex<HashMap<String, sftp::Slot>>,
}
impl Targets {
    fn get(&self, id: &str) -> error::Result<Target> {
        let s = self.sites.get(id).ok_or_else(|| Error::Other(msg!("This server is no longer in the list")))?;
        let password = match (s.auth, self.sites.password(id)) {
            (Auth::Anonymous, _) => "anonymous@".into(),
            (Auth::Agent, _) => String::new(),
            (Auth::Key, p) => p.unwrap_or_default(),
            (_, Some(p)) => p,
            (_, None) => return Err(Error::Password(msg!("Enter the password"))),
        };
        Ok(Target {
            protocol: s.protocol,
            host: s.host,
            port: s.port,
            user: if s.auth == Auth::Anonymous { "anonymous".into() } else { s.user },
            password,
            auth: s.auth,
            key: s.key,
            security: s.security,
            mode: s.mode,
            encoding: s.encoding,
            offset: s.offset,
            pin: s.pin,
            plain_ok: s.plain_ok,
            was_encrypted: s.encrypted,
            ask: self.ask.clone(),
            ssh: self.ssh.lock().unwrap().entry(id.to_string()).or_default().clone(),
        })
    }
}

fn get<T: DeserializeOwned>(args: Value) -> Result<T, Fail> {
    serde_json::from_value(args).map_err(|e| Fail::from(Msg::raw(e.to_string())))
}

#[derive(Deserialize)]
struct At<P> {
    #[serde(default)]
    tab: u64,
    path: P,
}
#[derive(Deserialize)]
struct Paths {
    paths: Vec<PathBuf>,
}
#[derive(Deserialize)]
struct Named<P> {
    #[serde(default)]
    tab: u64,
    dir: P,
    name: String,
}
#[derive(Deserialize)]
struct Rename<P> {
    #[serde(default)]
    tab: u64,
    dir: P,
    from: String,
    to: String,
}
#[derive(Deserialize)]
struct Id<T> {
    id: T,
    #[serde(default)]
    on: bool,
    #[serde(default)]
    file: Option<u64>,
}
#[derive(Deserialize)]
struct Items {
    tab: u64,
    items: Vec<Item>,
    #[serde(default)]
    task: u64,
    #[serde(default)]
    dest: String,
    #[serde(default)]
    mode: u32,
    #[serde(default)]
    inside: String,
}

impl App {
    fn session(&self, tab: u64) -> Result<Arc<Session>, Fail> {
        let s = self.tabs.lock().unwrap().get(&tab).cloned();
        s.ok_or_else(|| Fail::from(msg!("Not connected to a server")))
    }

    fn attempt(&self, tab: u64) -> u64 {
        let mut a = self.attempts.lock().unwrap();
        let n = a.entry(tab).or_default();
        *n += 1;
        *n
    }

    fn connect(&self, tab: u64, id: &str, password: Option<String>, attempt: u64) -> Answer {
        self.sites.typed(id, password.as_deref());
        let site = self.sites.get(id).ok_or_else(|| msg!("This server is no longer in the list"))?;
        if site.auth == Auth::Ask && password.is_none() {
            self.sites.forget(id);
        }
        let opened = Session::open(id, self.links.get(id)?, self.emit.clone(), tab, self.log.clone());
        let (session, home, encrypted) = opened.inspect_err(|e| {
            // A wrong password is not worth keeping in mind.
            if matches!(e, Error::Login(_) | Error::Password(_)) {
                self.sites.forget(id);
            }
        })?;
        self.sites.change(id, |s| {
            s.encrypted = encrypted;
            s.plain_ok &= !encrypted;
        })?;
        // The folder asked for may be gone by now: then the home folder opens.
        let wanted = Some(site.path.trim().to_string()).filter(|p| p.starts_with('/'));
        let (path, entries) = match wanted.and_then(|p| session.list(&p).ok().map(|l| (p, l))) {
            Some(found) => found,
            None => {
                let list = session.list(&home)?;
                (home, list)
            }
        };
        if self.attempts.lock().unwrap().get(&tab) != Some(&attempt) {
            session.close();
            return Err(Error::Cancelled.into());
        }
        let old = self.tabs.lock().unwrap().insert(tab, session);
        if let Some(old) = old {
            old.close();
        }
        Ok(json!({ "path": path, "entries": entries, "encrypted": encrypted }))
    }

    /// Runs a job that can be stopped with the "stop" command.
    fn task<T>(&self, id: u64, f: impl FnOnce(&Task) -> error::Result<T>) -> Result<T, Fail> {
        let cancel = Arc::new(AtomicBool::new(false));
        self.tasks.lock().unwrap().insert(id, cancel.clone());
        let r = f(&Task::new(id, cancel, self.emit.clone()));
        self.tasks.lock().unwrap().remove(&id);
        Ok(r?)
    }

    fn run(&self, command: &str, args: Value, attempt: u64) -> Answer {
        match command {
            "configure" => {
                let mut c: Config = get(args)?;
                if !c.proxy.kind.is_empty() {
                    c.proxy.password = sites::load_secret(sites::PROXY).unwrap_or_default();
                }
                configure(c);
                self.queue.publish();
            }
            "proxy_password" => {
                #[derive(Deserialize)]
                struct A {
                    password: String,
                }
                sites::save_secret(sites::PROXY, Some(&get::<A>(args)?.password))?;
            }

            // ---------- This computer ----------
            "drives" => return Ok(json!(local::drives())),
            "local_list" => return Ok(local::list(&get::<At<PathBuf>>(args)?.path)?),
            "local_mkdir" => {
                let a: Named<PathBuf> = get(args)?;
                local::mkdir(&a.dir, &a.name)?;
            }
            "local_touch" => {
                let a: Named<PathBuf> = get(args)?;
                local::touch(&a.dir, &a.name)?;
            }
            "local_rename" => {
                let a: Rename<PathBuf> = get(args)?;
                local::rename(&a.dir, &a.from, &a.to)?;
            }
            "local_move" => {
                #[derive(Deserialize)]
                struct A {
                    paths: Vec<PathBuf>,
                    dest: PathBuf,
                }
                let a: A = get(args)?;
                local::move_to(&a.paths, &a.dest)?;
            }
            "local_delete" => {
                let a: Paths = get(args)?;
                trash::delete_all(&a.paths).map_err(|e| msg!("Could not move to the Recycle Bin: %1", e.to_string()))?;
            }
            "local_inspect" => return Ok(json!(local::inspect(&get::<Paths>(args)?.paths))),

            // ---------- Servers ----------
            "sites" => return Ok(json!(self.sites.all())),
            "site_save" => {
                #[derive(Deserialize)]
                struct A {
                    site: Site,
                    password: Option<String>,
                }
                let mut a: A = get(args)?;
                a.site.host = remote::clean_host(&a.site.host);
                return Ok(json!(self.sites.save(a.site, a.password)?));
            }
            "site_delete" => {
                let id = get::<Id<String>>(args)?.id;
                self.sites.delete(&id)?;
                self.links.ssh.lock().unwrap().remove(&id);
            }
            "sites_arrange" => {
                #[derive(Deserialize)]
                struct A {
                    order: Vec<(String, String)>,
                }
                self.sites.arrange(&get::<A>(args)?.order)?;
            }
            "site_trust" => {
                #[derive(Deserialize)]
                struct A {
                    id: String,
                    fingerprint: String,
                }
                let a: A = get(args)?;
                self.sites.change(&a.id, |s| s.pin = Some(a.fingerprint))?;
            }
            "site_allow_plain" => self.sites.change(&get::<Id<String>>(args)?.id, |s| {
                s.plain_ok = true;
                s.encrypted = false;
            })?,
            "filezilla_find" => return Ok(json!(filezilla::own_file())),
            "filezilla_import" => {
                let found = filezilla::load(&get::<At<PathBuf>>(args)?.path)?;
                let all = found.sites.len();
                let added = self.sites.import(found.sites)?;
                return Ok(json!({ "found": all, "added": added, "locked": found.locked }));
            }
            "filezilla_export" => {
                #[derive(Deserialize)]
                struct A {
                    path: PathBuf,
                    passwords: bool,
                }
                let a: A = get(args)?;
                let xml = filezilla::write(&self.sites.all(), |id| sites::load_secret(id).filter(|_| a.passwords));
                std::fs::write(&a.path, xml).map_err(|e| msg!("Could not write the file. %1", local::describe(&e)))?;
            }

            // ---------- Connections ----------
            "connect" => {
                #[derive(Deserialize)]
                struct A {
                    tab: u64,
                    id: String,
                    password: Option<String>,
                }
                let a: A = get(args)?;
                return self.connect(a.tab, &a.id, a.password, attempt);
            }
            "disconnect" => {
                #[derive(Deserialize)]
                struct A {
                    tab: u64,
                }
                let old = self.tabs.lock().unwrap().remove(&get::<A>(args)?.tab);
                if let Some(s) = old {
                    s.close();
                }
            }
            "answers" => {
                #[derive(Deserialize)]
                struct A {
                    id: u64,
                    answers: Option<Vec<String>>,
                }
                let a: A = get(args)?;
                if let Some(tx) = QUESTIONS.lock().unwrap().as_mut().and_then(|q| q.remove(&a.id)) {
                    let _ = tx.send(a.answers);
                }
            }
            "remote_list" => {
                let a: At<String> = get(args)?;
                let entries = self.session(a.tab)?.list(&a.path)?;
                return Ok(json!({ "entries": entries, "path": a.path }));
            }
            "remote_mkdir" => {
                let a: Named<String> = get(args)?;
                self.session(a.tab)?.with(|f| f.mkdir(&remote::join(&a.dir, &a.name)))?;
            }
            "remote_touch" => {
                let a: Named<String> = get(args)?;
                let s = self.session(a.tab)?;
                if s.list(&a.dir)?.iter().any(|e| e.name == a.name) {
                    return Err(msg!("This name is already taken").into());
                }
                s.with(|f| f.upload(&remote::join(&a.dir, &a.name), 0, &mut std::io::empty(), &Arc::default(), &|_| {}))?;
            }
            "remote_rename" => {
                let a: Rename<String> = get(args)?;
                let s = self.session(a.tab)?;
                // Many servers silently replace a file when another is renamed to its name.
                if s.list(&a.dir)?.iter().any(|e| e.name == a.to) {
                    return Err(msg!("This name is already taken").into());
                }
                s.with(|f| f.rename(&remote::join(&a.dir, &a.from), &remote::join(&a.dir, &a.to)))?;
            }
            "remote_move" => {
                let a: Items = get(args)?;
                self.session(a.tab)?.move_to(&a.items, &a.dest)?;
            }
            "remote_delete" => {
                let a: Items = get(args)?;
                let s = self.session(a.tab)?;
                self.task(a.task, |t| s.delete(&a.items, t))?;
            }
            "remote_chmod" => {
                let a: Items = get(args)?;
                let s = self.session(a.tab)?;
                self.task(a.task, |t| s.chmod(&a.items, a.mode & 0o7777, &a.inside, t))?;
            }
            "remote_command" => {
                let a: At<String> = get(args)?;
                self.session(a.tab)?.with(|f| f.command(&a.path))?;
            }
            "search" => {
                #[derive(Deserialize)]
                struct A {
                    tab: u64,
                    task: u64,
                    remote: bool,
                    path: String,
                    query: Query,
                }
                let a: A = get(args)?;
                if a.remote {
                    let s = self.session(a.tab)?;
                    self.task(a.task, |t| s.search(&a.path, &a.query, t))?;
                } else {
                    self.task(a.task, |t| session::search_local(a.path.as_ref(), &a.query, t))?;
                }
            }
            "stop" => {
                if let Some(c) = self.tasks.lock().unwrap().get(&get::<Id<u64>>(args)?.id) {
                    c.store(true, Ordering::Relaxed);
                }
            }

            // ---------- Files open for editing ----------
            "edit_open" => {
                #[derive(Deserialize)]
                struct A {
                    tab: u64,
                    item: Item,
                }
                let a: A = get(args)?;
                let id = self.next.fetch_add(1, Ordering::Relaxed);
                return Ok(json!(self.edits.open(&*self.session(a.tab)?, &a.item, id)?));
            }
            "edit_list" => return Ok(json!(self.edits.all())),
            "edit_send" => {
                #[derive(Deserialize)]
                struct A {
                    id: u64,
                    #[serde(default)]
                    force: bool,
                }
                let a: A = get(args)?;
                let copy = self.edits.all().into_iter().find(|c| c.id == a.id);
                let copy = copy.ok_or_else(|| msg!("This file is no longer open"))?;
                let session = self.tab_of(&copy.site).ok_or_else(|| msg!("Not connected to a server"))?;
                let Some((item, dest)) = self.edits.back(&session, a.id, a.force)? else {
                    return Err(Fail { kind: "changed", message: msg!("The file on the server has changed since you opened it"), fingerprint: None });
                };
                let order = Order {
                    direction: Direction::Upload,
                    items: vec![item],
                    dest,
                    action: Some(Action::Replace),
                    hold: false,
                    site_name: self.site_name(&copy.site),
                };
                return Ok(json!(self.queue.add(session, order)));
            }
            "edit_sent" => {
                #[derive(Deserialize)]
                struct A {
                    site: String,
                    path: String,
                }
                let a: A = get(args)?;
                if let Some(s) = self.tab_of(&a.site) {
                    self.edits.sent(&s, &a.site, &a.path);
                }
            }
            "edit_close" => self.edits.close(get::<Id<u64>>(args)?.id),

            // ---------- Transfers ----------
            "enqueue" => {
                #[derive(Deserialize)]
                struct A {
                    tab: u64,
                    direction: Direction,
                    items: Vec<Item>,
                    dest: String,
                    action: Option<Action>,
                    #[serde(default)]
                    hold: bool,
                }
                let a: A = get(args)?;
                if a.items.is_empty() {
                    return Err(msg!("Nothing to transfer").into());
                }
                let session = self.session(a.tab)?;
                let site_name = self.site_name(&session.site);
                let order = Order { direction: a.direction, items: a.items, dest: a.dest, action: a.action, hold: a.hold, site_name };
                return Ok(json!(self.queue.add(session, order)));
            }
            "queue" => self.queue.publish(),
            "queue_pause" => self.queue.pause_all(get::<Id<u64>>(args)?.on),
            "queue_clear" => self.queue.clear(),
            "batch_answer" => {
                #[derive(Deserialize)]
                struct A {
                    id: u64,
                    action: Action,
                    file: Option<u64>,
                }
                let a: A = get(args)?;
                self.queue.answer(a.id, a.action, a.file);
            }
            "batch_pause" => self.queue.pause(get::<Id<u64>>(args)?.id),
            "batch_resume" => self.queue.resume(get::<Id<u64>>(args)?.id),
            "batch_first" => self.queue.first(get::<Id<u64>>(args)?.id),
            "batch_retry" => {
                let a: Id<u64> = get(args)?;
                self.queue.retry(a.id, a.file);
            }
            "batch_remove" => {
                let a: Id<u64> = get(args)?;
                self.queue.remove(a.id, a.file);
            }
            "batch_show" => {
                let a: Id<u64> = get(args)?;
                self.queue.show(a.id, a.on);
            }
            other => return Err(Msg::raw(format!("Unknown command: {other}")).into()),
        }
        Ok(Value::Null)
    }

    fn tab_of(&self, site: &str) -> Option<Arc<Session>> {
        self.tabs.lock().unwrap().values().find(|s| s.site == site).cloned()
    }
    fn site_name(&self, id: &str) -> String {
        self.sites.get(id).map(|s| if s.name.is_empty() { s.host } else { s.name }).unwrap_or_default()
    }
}

/// Lines reach the window in bundles: with thousands of small files there are too many of them.
fn logger(emit: Emit) -> Logger {
    let (tx, rx) = mpsc::channel::<LogLine>();
    std::thread::spawn(move || {
        while let Ok(first) = rx.recv() {
            std::thread::sleep(Duration::from_millis(80));
            let mut lines = vec![first];
            lines.extend(rx.try_iter());
            let skip = lines.len().saturating_sub(400);
            emit("log", json!(&lines[skip..]));
        }
    });
    Arc::new(move |line| {
        let _ = tx.send(line);
    })
}

type Reply = mpsc::Sender<Option<Vec<String>>>;
/// Questions of SSH servers that wait for an answer.
static QUESTIONS: Mutex<Option<HashMap<u64, Reply>>> = Mutex::new(None);

fn asker(emit: Emit) -> Asker {
    let next = AtomicU64::new(1);
    Arc::new(move |title, text, prompts| {
        let id = next.fetch_add(1, Ordering::Relaxed);
        let (tx, rx) = mpsc::channel();
        QUESTIONS.lock().unwrap().get_or_insert_default().insert(id, tx);
        let prompts: Vec<_> = prompts.iter().map(|(t, shown)| json!({ "text": t, "shown": shown })).collect();
        emit("question", json!({ "id": id, "title": title, "text": text, "prompts": prompts }));
        let answer = rx.recv_timeout(Duration::from_secs(180)).ok().flatten();
        QUESTIONS.lock().unwrap().get_or_insert_default().remove(&id);
        answer
    })
}

// ---------- C ABI ----------

type Callback = extern "C" fn(*mut c_void, *const c_char, *const c_char);

struct Sink {
    callback: Callback,
    context: usize,
}
static SINK: RwLock<Option<Sink>> = RwLock::new(None);
static APP: OnceLock<Arc<App>> = OnceLock::new();

fn send(name: &str, payload: Value) {
    let (Ok(name), Ok(json)) = (CString::new(name), CString::new(payload.to_string())) else { return };
    if let Ok(guard) = SINK.read()
        && let Some(s) = guard.as_ref()
    {
        (s.callback)(s.context as *mut c_void, name.as_ptr(), json.as_ptr());
    }
}

fn start(dir: PathBuf, emit: Emit) -> Arc<App> {
    let _ = std::fs::create_dir_all(&dir);
    let log = logger(emit.clone());
    let sites = Arc::new(Sites::load(dir.clone()));
    let tabs: Arc<Mutex<HashMap<u64, Arc<Session>>>> = Arc::default();
    let links = Arc::new(Targets { sites: sites.clone(), ask: asker(emit.clone()), ssh: Mutex::default() });
    let queue = Queue::new(
        dir.join("queue.json"),
        Links {
            target: Box::new({
                let links = links.clone();
                move |id| links.get(id)
            }),
            limit: Box::new({
                let sites = sites.clone();
                move |id| sites.get(id).map_or(1, |s| s.parallel)
            }),
            session: Box::new({
                let tabs = tabs.clone();
                move |id| tabs.lock().unwrap().values().find(|s| s.site == id).cloned()
            }),
        },
        emit.clone(),
        log.clone(),
    );
    Arc::new(App {
        sites,
        tabs,
        attempts: Mutex::default(),
        queue,
        edits: Edits::new(emit.clone()),
        tasks: Mutex::default(),
        links,
        log,
        emit,
        next: AtomicU64::new(1),
    })
}

/// # Safety
/// The pointer is a C string or null.
unsafe fn text(p: *const c_char) -> String {
    if p.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
}

/// # Safety
/// `config_dir` is a C string; `callback` may be called from any thread until `flux_shutdown`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn flux_init(config_dir: *const c_char, callback: Callback, context: *mut c_void) {
    let dir = PathBuf::from(unsafe { text(config_dir) });
    let _ = catch_unwind(AssertUnwindSafe(|| {
        *SINK.write().unwrap() = Some(Sink { callback, context: context as usize });
        APP.get_or_init(|| start(dir, Arc::new(send)));
    }));
}

/// # Safety
/// `command` and `args` are C strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn flux_call(id: u64, command: *const c_char, args: *const c_char) {
    let (command, args) = unsafe { (text(command), text(args)) };
    let Some(app) = APP.get().cloned() else { return };
    let args: Value = serde_json::from_str(&args).unwrap_or(Value::Null);
    // The interface thread sets the order of attempts, not whichever worker happens to wake up first.
    let attempt = match command.as_str() {
        "connect" | "disconnect" => app.attempt(args["tab"].as_u64().unwrap_or(0)),
        _ => 0,
    };
    // Settings have to be in force before the next command.
    if command == "configure" {
        let _ = app.run(&command, args, 0);
        return send("reply", json!({ "id": id, "ok": null }));
    }
    std::thread::spawn(move || {
        let answer = catch_unwind(AssertUnwindSafe(|| app.run(&command, args, attempt)))
            .unwrap_or_else(|_| Err(msg!("Internal error").into()));
        send(
            "reply",
            match answer {
                Ok(v) => json!({ "id": id, "ok": v }),
                Err(e) => json!({ "id": id, "error": {
                    "kind": e.kind, "message": e.message, "fingerprint": e.fingerprint } }),
            },
        );
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn flux_shutdown() {
    let _ = catch_unwind(|| {
        if let Ok(mut s) = SINK.write() {
            *s = None;
        }
        if let Some(app) = APP.get() {
            app.queue.close();
            app.edits.end();
            let tabs: Vec<_> = app.tabs.lock().unwrap().drain().map(|(_, s)| s).collect();
            tabs.iter().for_each(|s| s.close());
        }
    });
}

#[cfg(test)]
mod tests;
