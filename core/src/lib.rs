//! Ядро Flux FTP. Наружу видны три функции C (см. include/flux_ftp.h):
//! вызов команды с JSON-аргументами и поток событий обратно.

mod engine;
mod ftp;
mod listing;
mod local;
mod sites;

use engine::{Direction, Emit, Item, Policy, Session};
use ftp::{FtpError, LogLine, Logger, Target};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sites::{Site, Sites};
use std::ffi::{CStr, CString, c_char, c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock, RwLock, mpsc};
use std::time::Duration;

#[derive(Debug)]
struct Fail {
    kind: &'static str,
    message: String,
    fingerprint: Option<String>,
}
type Answer = Result<Value, Fail>;

impl From<FtpError> for Fail {
    fn from(e: FtpError) -> Self {
        let message = e.to_string();
        let (kind, fingerprint) = match e {
            FtpError::Cert { fingerprint, changed } => {
                (if changed { "cert-changed" } else { "cert" }, Some(fingerprint))
            }
            FtpError::Login(_) => ("login", None),
            FtpError::Cancelled => ("cancelled", None),
            _ => ("error", None),
        };
        Fail { kind, message, fingerprint }
    }
}
impl From<String> for Fail {
    fn from(message: String) -> Self {
        Fail { kind: "error", message, fingerprint: None }
    }
}

struct App {
    sites: Sites,
    session: Mutex<Option<Arc<Session>>>,
    /// Номер последней попытки: запоздавшее подключение не должно вытеснить новое.
    attempt: AtomicU64,
    log: Logger,
    emit: Emit,
}

impl App {
    fn session(&self) -> Result<Arc<Session>, Fail> {
        let s = self.session.lock().unwrap().clone();
        s.ok_or_else(|| Fail::from("Нет подключения к серверу".to_string()))
    }

    fn connect(&self, id: &str, password: Option<String>, attempt: u64) -> Answer {
        let site = self.sites.get(id).ok_or_else(|| "Сервер не найден в списке".to_string())?;
        let anonymous = site.user.is_empty();
        let password = match password.or_else(|| self.sites.password(id)) {
            Some(p) => p,
            None if anonymous => "anonymous@".into(),
            None => {
                return Err(Fail { kind: "password", message: "Введите пароль".into(), fingerprint: None });
            }
        };
        let target = Target {
            host: site.host.clone(),
            port: site.port,
            user: if anonymous { "anonymous".into() } else { site.user.clone() },
            password,
            security: site.security,
            pin: site.pin.clone(),
        };
        let (session, home, encrypted) =
            Session::open(target, site.parallel, self.emit.clone(), self.log.clone())?;
        // Указанной папки может уже не быть — тогда открываем домашнюю.
        let wanted = Some(site.path.trim().to_string()).filter(|p| p.starts_with('/'));
        let (path, entries) = match wanted.and_then(|p| session.list(&p).ok().map(|l| (p, l))) {
            Some(found) => found,
            None => {
                let list = session.list(&home)?;
                (home, list)
            }
        };
        let old = {
            let mut current = self.session.lock().unwrap();
            if self.attempt.load(Ordering::SeqCst) != attempt {
                drop(current);
                session.close();
                return Err(FtpError::Cancelled.into());
            }
            current.replace(session)
        };
        if let Some(old) = old {
            old.close();
        }
        Ok(json!({ "path": path, "entries": entries, "encrypted": encrypted }))
    }

    fn run(&self, command: &str, args: Value, attempt: u64) -> Answer {
        fn get<T: DeserializeOwned>(args: Value) -> Result<T, Fail> {
            serde_json::from_value(args).map_err(|e| Fail::from(format!("Неверные аргументы: {e}")))
        }
        #[derive(Deserialize)]
        struct Path<P> {
            path: P,
        }
        #[derive(Deserialize)]
        struct Paths {
            paths: Vec<PathBuf>,
        }
        #[derive(Deserialize)]
        struct Named<P> {
            dir: P,
            name: String,
        }
        #[derive(Deserialize)]
        struct Rename<P> {
            dir: P,
            from: String,
            to: String,
        }
        #[derive(Deserialize)]
        struct Id<T> {
            id: T,
        }

        match command {
            // ---------- Этот компьютер ----------
            "drives" => return Ok(json!(local::drives())),
            "local_list" => return Ok(local::list(&get::<Path<PathBuf>>(args)?.path)?),
            "local_mkdir" => {
                let a: Named<PathBuf> = get(args)?;
                local::mkdir(&a.dir, &a.name)?;
            }
            "local_rename" => {
                let a: Rename<PathBuf> = get(args)?;
                local::rename(&a.dir, &a.from, &a.to)?;
            }
            "local_delete" => {
                let a: Paths = get(args)?;
                trash::delete_all(&a.paths)
                    .map_err(|e| format!("Не удалось переместить в корзину: {e}"))?;
            }
            "local_inspect" => return Ok(json!(local::inspect(&get::<Paths>(args)?.paths))),

            // ---------- Серверы ----------
            "sites" => return Ok(json!(self.sites.all())),
            "site_save" => {
                #[derive(Deserialize)]
                struct A {
                    site: Site,
                    password: Option<String>,
                }
                let mut a: A = get(args)?;
                a.site.host = ftp::clean_host(&a.site.host);
                return Ok(json!(self.sites.save(a.site, a.password)?));
            }
            "site_delete" => self.sites.delete(&get::<Id<String>>(args)?.id)?,
            "site_trust" => {
                #[derive(Deserialize)]
                struct A {
                    id: String,
                    fingerprint: String,
                }
                let a: A = get(args)?;
                self.sites.trust(&a.id, a.fingerprint)?;
            }
            "connect" => {
                #[derive(Deserialize)]
                struct A {
                    id: String,
                    password: Option<String>,
                }
                let a: A = get(args)?;
                return self.connect(&a.id, a.password, attempt);
            }
            "disconnect" => {
                let old = self.session.lock().unwrap().take();
                if let Some(s) = old {
                    s.close();
                }
            }
            "remote_list" => {
                let path = get::<Path<String>>(args)?.path;
                let entries = self.session()?.list(&path)?;
                return Ok(json!({ "entries": entries, "path": path }));
            }
            "remote_mkdir" => {
                let a: Named<String> = get(args)?;
                self.session()?.with(|f| f.mkdir(&ftp::join(&a.dir, &a.name)))?;
            }
            "remote_rename" => {
                let a: Rename<String> = get(args)?;
                let s = self.session()?;
                // Многие серверы при переименовании молча затирают существующий файл.
                if s.list(&a.dir)?.iter().any(|e| e.name == a.to) {
                    return Err("Такое имя уже занято".to_string().into());
                }
                s.with(|f| f.rename(&ftp::join(&a.dir, &a.from), &ftp::join(&a.dir, &a.to)))?;
            }
            "remote_delete" => {
                #[derive(Deserialize)]
                struct A {
                    items: Vec<Item>,
                }
                self.session()?.delete(&get::<A>(args)?.items)?;
            }

            // ---------- Передачи ----------
            "conflicts" => {
                #[derive(Deserialize)]
                struct A {
                    direction: Direction,
                    dest: String,
                    names: Vec<String>,
                }
                let a: A = get(args)?;
                return Ok(json!(self.session()?.conflicts(a.direction, &a.dest, &a.names)?));
            }
            "enqueue" => {
                #[derive(Deserialize)]
                struct A {
                    direction: Direction,
                    items: Vec<Item>,
                    dest: String,
                    policy: Policy,
                }
                let a: A = get(args)?;
                if a.items.is_empty() {
                    return Err("Нечего передавать".to_string().into());
                }
                return Ok(json!(self.session()?.enqueue(a.direction, a.items, a.dest, a.policy)));
            }
            "batch_cancel" => self.session()?.cancel(get::<Id<u64>>(args)?.id),
            "batch_retry" => self.session()?.retry(get::<Id<u64>>(args)?.id),
            "batch_dismiss" => self.session()?.dismiss(get::<Id<u64>>(args)?.id),
            other => return Err(format!("Неизвестная команда: {other}").into()),
        }
        Ok(Value::Null)
    }
}

/// Журнал уходит в окно пачками: на тысячах мелких файлов строк слишком много.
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

/// # Safety
/// Указатель — строка C или null.
unsafe fn text(p: *const c_char) -> String {
    if p.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
}

/// # Safety
/// `config_dir` — строка C; `callback` можно вызывать из любого потока до `flux_shutdown`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn flux_init(config_dir: *const c_char, callback: Callback, context: *mut c_void) {
    let dir = PathBuf::from(unsafe { text(config_dir) });
    let _ = catch_unwind(AssertUnwindSafe(|| {
        *SINK.write().unwrap() = Some(Sink { callback, context: context as usize });
        APP.get_or_init(|| {
            let emit: Emit = Arc::new(send);
            Arc::new(App {
                sites: Sites::load(dir),
                session: Mutex::new(None),
                attempt: AtomicU64::new(0),
                log: logger(emit.clone()),
                emit,
            })
        });
    }));
}

/// # Safety
/// `command` и `args` — строки C.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn flux_call(id: u64, command: *const c_char, args: *const c_char) {
    let (command, args) = unsafe { (text(command), text(args)) };
    let Some(app) = APP.get().cloned() else { return };
    // Порядок попыток задаёт поток интерфейса, а не то, какой рабочий поток проснулся первым.
    let attempt = match command.as_str() {
        "connect" | "disconnect" => app.attempt.fetch_add(1, Ordering::SeqCst) + 1,
        _ => 0,
    };
    std::thread::spawn(move || {
        let answer = catch_unwind(AssertUnwindSafe(|| {
            let args = serde_json::from_str(&args).unwrap_or(Value::Null);
            app.run(&command, args, attempt)
        }))
        .unwrap_or_else(|_| Err("Внутренняя ошибка".to_string().into()));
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
        if let Some(s) = APP.get().and_then(|a| a.session.lock().ok().and_then(|mut s| s.take())) {
            s.close();
        }
    });
}

#[cfg(test)]
mod tests;
