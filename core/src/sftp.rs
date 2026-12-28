//! SFTP over SSH. The protocol library is asynchronous; here every call simply waits for its answer.

use crate::config::{DOWN, Pace, UP, config, timeout};
use crate::error::{Error, Result};
use crate::listing::{Entry, Kind};
use crate::msg;
use crate::msg::Msg;
use crate::net;
use crate::remote::{Auth, LogLine, Logger, Phase, Remote, Target, encoding, read_failed, write_failed};
use encoding_rs::Encoding;
use futures::stream::{FuturesOrdered, StreamExt};
use russh::client::{self, AuthResult, KeyboardInteractiveAuthResponse as Kbd};
use russh::keys::agent::{AgentIdentity, client::AgentClient};
use russh::keys::{HashAlg, PrivateKey, PrivateKeyWithHashAlg, PublicKeyOrCertificate};
use russh::{MethodKind, MethodSet};
use russh_sftp::client::RawSftpSession;
use russh_sftp::client::error::Error as SftpError;
use russh_sftp::protocol::{FileAttributes, FileType, OpenFlags, SftpHandle, SftpString, StatusCode};
use std::io::{Read, Write};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, LazyLock, Mutex, Weak};
use std::time::Duration;

const CHUNK: usize = 32 * 1024;
/// Requests on their way at once: this is what makes a distant server fast.
const WINDOW: usize = 64;

static RUNTIME: LazyLock<tokio::runtime::Runtime> = LazyLock::new(|| {
    tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().expect("tokio runtime")
});

/// The live SSH connection of a site, if any. It closes when its last user is gone.
pub type Slot = Arc<Mutex<Weak<Ssh>>>;

pub struct Ssh {
    handle: client::Handle<Checker>,
    identity: Identity,
}

/// Whom a connection was made to and as whom. After a change of these the old connection is not for reuse.
#[derive(PartialEq)]
struct Identity(String, u16, String, crate::remote::Auth, String, Option<String>);
impl Identity {
    fn of(t: &Target) -> Self {
        Identity(t.host.clone(), t.port, t.user.clone(), t.auth, t.key.clone(), t.pin.clone())
    }
}

struct Checker {
    pin: Option<String>,
    met: Arc<Mutex<Option<String>>>,
}
impl client::Handler for Checker {
    type Error = russh::Error;
    async fn check_server_key(&mut self, key: &PublicKeyOrCertificate) -> std::result::Result<bool, Self::Error> {
        let print = match key {
            PublicKeyOrCertificate::PublicKey { key, .. } => key.fingerprint(HashAlg::Sha256),
            PublicKeyOrCertificate::Certificate(c) => c.public_key().fingerprint(HashAlg::Sha256),
        }
        .to_string();
        let known = self.pin.as_deref() == Some(print.as_str());
        *self.met.lock().unwrap() = Some(print);
        Ok(known)
    }
}

fn ssh_error(e: russh::Error) -> Error {
    match e {
        russh::Error::IO(e) => e.into(),
        russh::Error::Disconnect | russh::Error::HUP | russh::Error::SendError | russh::Error::RecvError => {
            Error::Io(msg!("The connection was lost"))
        }
        russh::Error::ConnectionTimeout | russh::Error::KeepaliveTimeout | russh::Error::InactivityTimeout => {
            Error::Io(msg!("The server did not answer in time"))
        }
        e => Error::Other(msg!("SSH error: %1", e.to_string())),
    }
}

fn sftp_error(e: SftpError) -> Error {
    match e {
        SftpError::Status(s) => match s.status_code {
            StatusCode::NoSuchFile => Error::Refused(msg!("There is no such file or folder on the server")),
            StatusCode::PermissionDenied => Error::Refused(msg!("The server denies access")),
            StatusCode::OpUnsupported => Error::Refused(msg!("The server does not support this")),
            StatusCode::NoConnection | StatusCode::ConnectionLost => Error::Io(msg!("The connection was lost")),
            code => {
                let why = if s.error_message.is_empty() { code.to_string() } else { s.error_message };
                Error::Refused(msg!("The server refused: %1", why))
            }
        },
        SftpError::Timeout => Error::Io(msg!("The server did not answer in time")),
        SftpError::Limited(m) | SftpError::UnexpectedBehavior(m) if m.contains("limit") => Error::Refused(Msg::raw(m)),
        _ => Error::Io(msg!("The connection was lost")),
    }
}

/// Waits for `f`, but not forever.
async fn within<T>(f: impl Future<Output = std::result::Result<T, russh::Error>>) -> Result<T> {
    match tokio::time::timeout(timeout(), f).await {
        Ok(r) => r.map_err(ssh_error),
        Err(_) => Err(Error::Io(msg!("The server did not answer in time"))),
    }
}

/// Ends `f` as soon as the transfer is stopped, even when the network is silent.
async fn or_stop<T>(cancel: &AtomicBool, f: impl Future<Output = Result<T>>) -> Result<T> {
    let stopped = async {
        while !cancel.load(Ordering::Relaxed) {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    };
    tokio::select! {
        r = f => r,
        _ = stopped => Err(Error::Cancelled),
    }
}

impl Ssh {
    fn open(target: &Target, phase: &dyn Fn(Phase)) -> Result<Ssh> {
        phase(Phase::Tcp);
        let tcp = net::dial(&target.host, target.port)?;
        tcp.set_nonblocking(true)?;
        phase(Phase::Tls);
        let mut settings = client::Config::default();
        settings.keepalive_interval = Some(Duration::from_secs(30));
        settings.window_size = 8 * 1024 * 1024;
        settings.nodelay = true;
        let met = Arc::new(Mutex::new(None));
        let checker = Checker { pin: target.pin.clone(), met: met.clone() };
        RUNTIME.block_on(async {
            let stream = tokio::net::TcpStream::from_std(tcp)?;
            let mut handle = match within(client::connect_stream(Arc::new(settings), stream, checker)).await {
                Ok(h) => h,
                Err(e) => {
                    let print = met.lock().unwrap().take();
                    return Err(match print {
                        Some(fingerprint) if target.pin.as_deref() != Some(&fingerprint) => {
                            Error::Identity { ssh: true, fingerprint, changed: target.pin.is_some() }
                        }
                        _ => e,
                    });
                }
            };
            phase(Phase::Auth);
            login(&mut handle, target).await?;
            Ok(Ssh { handle, identity: Identity::of(target) })
        })
    }
}

fn load_key(target: &Target) -> Result<PrivateKey> {
    let path = target.key.trim().trim_matches('"');
    let text = std::fs::read_to_string(path)
        .map_err(|e| Error::Other(msg!("Could not read the key file. %1", crate::local::describe(&e))))?;
    let pass = Some(target.password.as_str()).filter(|p| !p.is_empty());
    let need = || Error::Password(msg!("Enter the passphrase of the key"));
    if text.starts_with("PuTTY-User-Key-File") {
        let locked = !text.lines().any(|l| l.trim() == "Encryption: none");
        if locked && pass.is_none() {
            return Err(need());
        }
        return PrivateKey::from_ppk(&text, pass.filter(|_| locked).map(str::to_string)).map_err(|e| match locked {
            true => Error::Password(msg!("The passphrase does not fit the key")),
            false => Error::Other(msg!("This key file cannot be used: %1", e.to_string())),
        });
    }
    russh::keys::decode_secret_key(&text, pass).map_err(|e| match (e, pass) {
        (russh::keys::Error::KeyIsEncrypted, _) => need(),
        (_, Some(_)) => Error::Password(msg!("The passphrase does not fit the key")),
        (e, None) => Error::Other(msg!("This key file cannot be used: %1", e.to_string())),
    })
}

async fn login(h: &mut client::Handle<Checker>, target: &Target) -> Result<()> {
    let user = target.user.as_str();
    let mut left = match target.auth {
        Auth::Anonymous => match within(h.authenticate_none(user)).await? {
            AuthResult::Success => return Ok(()),
            AuthResult::Failure { remaining_methods, .. } => remaining_methods,
        },
        Auth::Password | Auth::Ask => match within(h.authenticate_password(user, &target.password)).await? {
            AuthResult::Success => return Ok(()),
            AuthResult::Failure { remaining_methods, .. } => remaining_methods,
        },
        Auth::Key => {
            let key = Arc::new(load_key(target)?);
            let hash = within(h.best_supported_rsa_hash()).await?.flatten();
            match within(h.authenticate_publickey(user, PrivateKeyWithHashAlg::new(key, hash))).await? {
                AuthResult::Success => return Ok(()),
                AuthResult::Failure { remaining_methods, partial_success: true } => remaining_methods,
                _ => return Err(Error::Login(msg!("the key was not accepted"))),
            }
        }
        Auth::Agent => match agent(h, user).await? {
            None => return Ok(()),
            Some(m) => m,
        },
    };
    if left.contains(&MethodKind::KeyboardInteractive) {
        match questions(h, target).await? {
            None => return Ok(()),
            Some(m) => left = m,
        }
    }
    let names: Vec<&str> = left.iter().map(|m| m.into()).collect();
    Err(Error::Login(msg!("access denied (%1)", names.join(", "))))
}

/// `None`: signed in. Otherwise what else the server would take.
async fn agent(h: &mut client::Handle<Checker>, user: &str) -> Result<Option<MethodSet>> {
    let missing = || Error::Other(msg!("No SSH agent is running. Start Pageant or the OpenSSH agent and add your key to it"));
    let mut agent = match AgentClient::connect_named_pipe(r"\\.\pipe\openssh-ssh-agent").await {
        Ok(a) => a.dynamic(),
        Err(_) => AgentClient::connect_pageant().await.map_err(|_| missing())?.dynamic(),
    };
    let keys = agent.request_identities().await.map_err(|_| missing())?;
    let hash = within(h.best_supported_rsa_hash()).await?.flatten();
    for id in keys {
        let AgentIdentity::PublicKey { key, .. } = id else { continue };
        match h.authenticate_publickey_with(user, key, hash, &mut agent).await {
            Ok(AuthResult::Success) => return Ok(None),
            Ok(AuthResult::Failure { remaining_methods, partial_success: true }) => return Ok(Some(remaining_methods)),
            _ => {}
        }
        if h.is_closed() {
            return Err(Error::Io(msg!("The connection was lost")));
        }
    }
    Err(Error::Login(msg!("the server accepted none of the agent's keys")))
}

/// The server asks questions; the first hidden one is the password, the rest go to the person.
async fn questions(h: &mut client::Handle<Checker>, target: &Target) -> Result<Option<MethodSet>> {
    let mut password = Some(target.password.clone()).filter(|p| !p.is_empty() && target.auth != Auth::Key);
    let mut step = within(h.authenticate_keyboard_interactive_start(target.user.as_str(), None)).await?;
    loop {
        match step {
            Kbd::Success => return Ok(None),
            Kbd::Failure { remaining_methods, .. } => return Ok(Some(remaining_methods)),
            Kbd::InfoRequest { name, instructions, prompts } => {
                let answers = if prompts.is_empty() {
                    vec![]
                } else if prompts.len() == 1 && !prompts[0].echo && password.is_some() {
                    vec![password.take().unwrap_or_default()]
                } else {
                    let list: Vec<_> = prompts.into_iter().map(|p| (p.prompt, p.echo)).collect();
                    let ask = target.ask.clone();
                    tokio::task::spawn_blocking(move || ask(&name, &instructions, &list))
                        .await
                        .ok()
                        .flatten()
                        .ok_or(Error::Cancelled)?
                };
                step = within(h.authenticate_keyboard_interactive_respond(answers)).await?;
            }
        }
    }
}

pub struct Sftp {
    _ssh: Arc<Ssh>,
    raw: RawSftpSession,
    posix_rename: bool,
    enc: Option<&'static Encoding>,
    log: Logger,
    offset: i64,
}

impl Sftp {
    pub fn connect(target: &Target, log: Logger, phase: &dyn Fn(Phase)) -> Result<Sftp> {
        let ssh = {
            // Whoever comes second waits here and shares the connection of the first.
            let mut slot = target.ssh.lock().unwrap();
            match slot.upgrade().filter(|s| !s.handle.is_closed() && s.identity == Identity::of(target)) {
                Some(s) => s,
                None => {
                    log(LogLine::info(msg!("Connecting to %1", format!("{}:{}", target.host, target.port))));
                    let s = Arc::new(Ssh::open(target, phase)?);
                    *slot = Arc::downgrade(&s);
                    s
                }
            }
        };
        let (raw, posix_rename) = RUNTIME.block_on(async {
            let channel = within(ssh.handle.channel_open_session()).await?;
            within(channel.request_subsystem(true, "sftp"))
                .await
                .map_err(|_| Error::Other(msg!("The server does not offer SFTP")))?;
            let raw = RawSftpSession::new_with_config(
                channel.into_stream(),
                russh_sftp::client::Config { request_timeout_secs: timeout().as_secs(), ..Default::default() },
            );
            let v = raw.init().await.map_err(sftp_error)?;
            let posix = v.extensions.get("posix-rename@openssh.com").is_some_and(|v| v == "1");
            Ok::<_, Error>((raw, posix))
        })?;
        Ok(Sftp { _ssh: ssh, raw, posix_rename, enc: encoding(&target.encoding)?, log, offset: target.offset * 60_000 })
    }

    fn name(&self, path: &str) -> SftpString {
        match self.enc {
            Some(e) => e.encode(path).0.into_owned().into(),
            None => path.to_string().into(),
        }
    }
    fn text(&self, s: &SftpString) -> String {
        match self.enc {
            Some(e) => e.decode_without_bom_handling(s.as_bytes()).0.into_owned(),
            None => s.to_string_lossy().into_owned(),
        }
    }
    fn say(&self, line: String) {
        (self.log)(LogLine::wire("out", line));
    }
    /// Runs one request and notes a refusal in the log.
    fn run<T>(&self, f: impl Future<Output = std::result::Result<T, SftpError>>) -> Result<T> {
        RUNTIME.block_on(f).map_err(|e| self.note(sftp_error(e)))
    }
    fn note(&self, e: Error) -> Error {
        (self.log)(LogLine { dir: "error", text: serde_json::json!(e.msg()) });
        e
    }

    async fn fetch(&self, h: &SftpHandle, offset: u64, out: &mut dyn Write, cancel: &AtomicBool, progress: &dyn Fn(u64)) -> Result<u64> {
        let end = self.raw.fstat(h.clone()).await.map_err(sftp_error)?.attrs.size;
        let last = end.unwrap_or(u64::MAX);
        let mut queue = FuturesOrdered::new();
        let (mut next, mut total) = (offset, 0u64);
        let mut write = |data: &[u8], rate| {
            DOWN.wait(data.len(), rate, cancel);
            out.write_all(data).map_err(|e| write_failed(&e))?;
            progress(data.len() as u64);
            Ok::<_, Error>(data.len() as u64)
        };
        loop {
            if cancel.load(Ordering::Relaxed) {
                return Err(Error::Cancelled);
            }
            let rate = config().down_limit;
            let window = if end.is_none() { 1 } else if rate > 0 { 4 } else { WINDOW };
            while queue.len() < window && next < last {
                let (at, len) = (next, (Pace::chunk(rate, CHUNK) as u64).min(last - next));
                queue.push_back(async move { (at, len, self.raw.read(h.clone(), at, len as u32).await) });
                next += len;
            }
            let Some((at, len, answer)) = queue.next().await else { return Ok(total) };
            let mut got = match answer {
                Ok(d) => write(&d.data, rate)?,
                Err(SftpError::Status(s)) if s.status_code == StatusCode::Eof => return Ok(total),
                Err(e) => return Err(sftp_error(e)),
            };
            // A short answer: the missing piece comes before anything else.
            while got > 0 && got < len {
                match self.raw.read(h.clone(), at + got, (len - got) as u32).await {
                    Ok(d) if !d.data.is_empty() => got += write(&d.data, rate)?,
                    Ok(_) => return Ok(total + got),
                    Err(SftpError::Status(s)) if s.status_code == StatusCode::Eof => return Ok(total + got),
                    Err(e) => return Err(sftp_error(e)),
                }
            }
            total += got;
        }
    }

    async fn put(&self, h: &SftpHandle, offset: u64, input: &mut dyn Read, cancel: &AtomicBool, progress: &dyn Fn(u64)) -> Result<u64> {
        let mut queue = FuturesOrdered::new();
        let mut buf = vec![0u8; CHUNK];
        let (mut at, mut total, mut over) = (offset, 0u64, false);
        loop {
            if cancel.load(Ordering::Relaxed) {
                return Err(Error::Cancelled);
            }
            let rate = config().up_limit;
            while !over && queue.len() < if rate > 0 { 2 } else { WINDOW } {
                let n = input.read(&mut buf[..Pace::chunk(rate, CHUNK)]).map_err(|e| read_failed(&e))?;
                if n == 0 {
                    over = true;
                    break;
                }
                UP.wait(n, rate, cancel);
                let pending = self.raw.write_nowait(h, at, &buf[..n]).map_err(sftp_error)?;
                queue.push_back(async move { pending.await.map(|_| n as u64) });
                at += n as u64;
            }
            let Some(answer) = queue.next().await else { return Ok(total) };
            let n = answer.map_err(sftp_error)?;
            total += n;
            progress(n);
        }
    }
}

fn kind_of(a: &FileAttributes) -> Kind {
    match a.file_type() {
        FileType::Dir => Kind::Dir,
        FileType::Symlink => Kind::Link,
        _ => Kind::File,
    }
}

impl Remote for Sftp {
    fn encrypted(&self) -> bool {
        true
    }
    fn home(&mut self) -> Result<String> {
        let n = self.run(self.raw.realpath(".".to_string()))?;
        let path = n.files.first().map(|f| self.text(&f.filename)).unwrap_or_default();
        Ok(if path.starts_with('/') { path } else { "/".into() })
    }
    fn list(&mut self, path: &str) -> Result<Vec<Entry>> {
        self.say(format!("ls {path}"));
        let name = self.name(path);
        let files = self.run(async {
            let h = self.raw.opendir(name).await?.handle;
            let mut all = vec![];
            let end = loop {
                match self.raw.readdir(h.clone()).await {
                    Ok(n) => all.extend(n.files),
                    Err(SftpError::Status(s)) if s.status_code == StatusCode::Eof => break Ok(all),
                    Err(e) => break Err(e),
                }
            };
            let _ = self.raw.close(h).await;
            end
        })?;
        let mut out = vec![];
        for f in files {
            let name = self.text(&f.filename);
            if name.is_empty() || name == "." || name == ".." || name.contains('/') {
                continue;
            }
            let a = &f.attrs;
            let mut e = Entry::new(name, kind_of(a), a.size, a.mtime.map(|t| t as i64 * 1000 + self.offset));
            e.perms = a.permissions.map(|p| p & 0o7777);
            // "-rw-r--r-- 1 user group 12 …" has names where the attributes only have numbers
            let words: Vec<&str> = f.longname.split_whitespace().collect();
            e.owner = match words[..] {
                [m, links, u, g, size, ..] if m.len() >= 10 && links.parse::<u32>().is_ok() && size.parse() == Ok(a.size.unwrap_or(0)) => Some(format!("{u} {g}")),
                _ => a.uid.zip(a.gid).map(|(u, g)| format!("{u} {g}")),
            };
            out.push(e);
        }
        Ok(out)
    }
    fn is_dir(&mut self, path: &str) -> Result<bool> {
        match RUNTIME.block_on(self.raw.stat(self.name(path))).map_err(sftp_error) {
            Ok(a) => Ok(kind_of(&a.attrs) == Kind::Dir),
            Err(e) if e.keeps_connection() => Ok(false),
            Err(e) => Err(e),
        }
    }
    fn size(&mut self, path: &str) -> Result<Option<u64>> {
        match RUNTIME.block_on(self.raw.stat(self.name(path))).map_err(sftp_error) {
            Ok(a) => Ok(a.attrs.size),
            Err(e) if e.keeps_connection() => Ok(None),
            Err(e) => Err(e),
        }
    }
    fn mkdir(&mut self, path: &str) -> Result<()> {
        self.say(format!("mkdir {path}"));
        self.run(self.raw.mkdir(self.name(path), FileAttributes::empty())).map(|_| ())
    }
    fn delete(&mut self, path: &str) -> Result<()> {
        self.say(format!("rm {path}"));
        self.run(self.raw.remove(self.name(path))).map(|_| ())
    }
    fn rmdir(&mut self, path: &str) -> Result<()> {
        self.say(format!("rmdir {path}"));
        self.run(self.raw.rmdir(self.name(path))).map(|_| ())
    }
    fn rename(&mut self, from: &str, to: &str) -> Result<()> {
        self.say(format!("mv {from} {to}"));
        self.run(self.raw.rename(self.name(from), self.name(to))).map(|_| ())
    }
    fn replace(&mut self, from: &str, to: &str) -> Result<()> {
        if self.posix_rename {
            self.say(format!("mv {from} {to}"));
            return self.run(self.raw.posix_rename(self.name(from), self.name(to))).map(|_| ());
        }
        match RUNTIME.block_on(self.raw.remove(self.name(to))).map_err(sftp_error) {
            Err(e) if !e.keeps_connection() => Err(e),
            _ => self.rename(from, to),
        }
    }
    fn chmod(&mut self, path: &str, mode: u32) -> Result<()> {
        self.say(format!("chmod {mode:03o} {path}"));
        let a = FileAttributes { permissions: Some(mode), ..FileAttributes::empty() };
        self.run(self.raw.setstat(self.name(path), a)).map(|_| ())
    }
    fn create(&mut self, path: &str, mode: u32) -> Result<()> {
        self.say(format!("create {mode:03o} {path}"));
        let a = FileAttributes { permissions: Some(mode), ..FileAttributes::empty() };
        // never one that is there already, nor through a link
        let h = self.run(self.raw.open(self.name(path), OpenFlags::WRITE | OpenFlags::CREATE | OpenFlags::EXCLUDE, a))?.handle;
        self.run(self.raw.close(h))?;
        // the server may have taken some rights away, or not looked at them
        self.chmod(path, mode)
    }
    fn set_modified(&mut self, path: &str, ms: i64) -> Result<()> {
        let t = u32::try_from((ms - self.offset) / 1000).ok();
        let a = FileAttributes { mtime: t, atime: t, ..FileAttributes::empty() };
        match RUNTIME.block_on(self.raw.setstat(self.name(path), a)).map_err(sftp_error) {
            Err(e) if !e.keeps_connection() => Err(e),
            _ => Ok(()),
        }
    }
    fn command(&mut self, _line: &str) -> Result<()> {
        Err(Error::Refused(msg!("Commands of your own work only with FTP servers")))
    }
    fn noop(&mut self) -> Result<()> {
        RUNTIME.block_on(self.raw.realpath(".".to_string())).map(|_| ()).map_err(sftp_error)
    }
    fn quit(&mut self) {
        let _ = self.raw.close_session();
    }

    fn download(
        &mut self,
        path: &str,
        offset: u64,
        _size: Option<u64>,
        out: &mut dyn Write,
        cancel: &Arc<AtomicBool>,
        progress: &dyn Fn(u64),
    ) -> Result<u64> {
        self.say(format!("get {path}"));
        let r = RUNTIME.block_on(async {
            let h = self.raw.open(self.name(path), OpenFlags::READ, FileAttributes::empty()).await.map_err(sftp_error)?.handle;
            let r = or_stop(cancel, self.fetch(&h, offset, out, cancel, progress)).await;
            let _ = self.raw.close(h).await;
            r
        });
        r.map_err(|e| self.note(e))
    }

    fn upload(
        &mut self,
        path: &str,
        offset: u64,
        input: &mut dyn Read,
        cancel: &Arc<AtomicBool>,
        progress: &dyn Fn(u64),
    ) -> Result<u64> {
        self.say(format!("put {path}"));
        let mut flags = OpenFlags::WRITE | OpenFlags::CREATE;
        if offset == 0 {
            flags |= OpenFlags::TRUNCATE;
        }
        let r = RUNTIME.block_on(async {
            let h = self.raw.open(self.name(path), flags, FileAttributes::empty()).await.map_err(sftp_error)?.handle;
            progress(0);
            let r = or_stop(cancel, self.put(&h, offset, input, cancel, progress)).await;
            let end = self.raw.close(h).await.map_err(sftp_error);
            r.and_then(|n| end.map(|_| n))
        });
        r.map_err(|e| self.note(e))
    }
}
