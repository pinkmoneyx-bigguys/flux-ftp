//! Минимальный FTP/FTPS-клиент: одно управляющее соединение, пассивный режим.

use crate::listing::{self, Entry};
use rustls::client::WebPkiServerVerifier;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, ServerName, UnixTime};
use rustls::{ClientConfig, ClientConnection, DigitallySignedStruct, SignatureScheme, StreamOwned};
use serde::{Deserialize, Serialize};
use std::io::{self, BufRead, BufReader, Read, Write};
use std::net::{IpAddr, Shutdown, SocketAddr, TcpStream, ToSocketAddrs};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

const CONNECT_TIMEOUT: Duration = Duration::from_secs(12);
const IO_TIMEOUT: Duration = Duration::from_secs(30);
/// Сервер может долго дописывать файл на диск, прежде чем подтвердить приём.
const FINISH_TIMEOUT: Duration = Duration::from_secs(120);
const CHUNK: usize = 128 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Security {
    /// TLS, если сервер его поддерживает.
    #[default]
    Auto,
    /// Только с TLS (AUTH TLS).
    Require,
    /// TLS с первого байта, обычно порт 990.
    Implicit,
    /// Без шифрования.
    Plain,
}

#[derive(Debug, Clone)]
pub struct Target {
    pub host: String,
    pub port: u16,
    pub user: String,
    pub password: String,
    pub security: Security,
    /// SHA-256 сертификата, которому пользователь доверился вручную.
    pub pin: Option<String>,
}

#[derive(Debug, Clone)]
pub enum FtpError {
    Io(String),
    Reply(u32, String),
    Login(String),
    Cert { fingerprint: String, changed: bool },
    Cancelled,
    Other(String),
}

pub type Result<T> = std::result::Result<T, FtpError>;

impl std::fmt::Display for FtpError {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        match self {
            FtpError::Io(m) | FtpError::Other(m) => f.write_str(m),
            FtpError::Reply(code, text) => match code {
                550 | 553 => write!(f, "Сервер отказал: {text}"),
                452 | 552 => write!(f, "На сервере закончилось место: {text}"),
                _ => write!(f, "Сервер ответил {code}: {text}"),
            },
            FtpError::Login(t) => write!(f, "Сервер не принял логин или пароль. Его ответ: {t}"),
            FtpError::Cert { .. } => f.write_str("Не удалось проверить сертификат сервера"),
            FtpError::Cancelled => f.write_str("Отменено"),
        }
    }
}

impl From<io::Error> for FtpError {
    fn from(e: io::Error) -> Self {
        use io::ErrorKind::*;
        FtpError::Io(match e.kind() {
            TimedOut | WouldBlock => "Сервер не ответил вовремя".into(),
            ConnectionRefused => "Сервер не принимает подключения на этом порту".into(),
            ConnectionReset | ConnectionAborted | UnexpectedEof | BrokenPipe => {
                "Соединение оборвалось".into()
            }
            HostUnreachable | NetworkUnreachable => "До сервера не достучаться: нет сети".into(),
            _ => e.to_string(),
        })
    }
}

impl FtpError {
    /// Стоит ли переподключиться и попробовать ещё раз.
    pub fn is_transient(&self) -> bool {
        matches!(self, FtpError::Io(_) | FtpError::Reply(421 | 425 | 426, _))
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct LogLine {
    /// `out`, `in` или `info`.
    pub dir: &'static str,
    pub text: String,
}
pub type Logger = Arc<dyn Fn(LogLine) + Send + Sync>;

#[derive(Debug, Clone, Copy, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Phase {
    Tcp,
    Tls,
    Auth,
}

// ---------- TLS ----------

#[derive(Debug)]
struct Verifier {
    inner: Arc<WebPkiServerVerifier>,
    pin: Option<String>,
    rejected: Mutex<Option<String>>,
}

pub fn fingerprint(der: &[u8]) -> String {
    ring::digest::digest(&ring::digest::SHA256, der)
        .as_ref()
        .iter()
        .map(|b| format!("{b:02X}"))
        .collect::<Vec<_>>()
        .join(":")
}

impl ServerCertVerifier for Verifier {
    fn verify_server_cert(
        &self,
        end_entity: &CertificateDer<'_>,
        intermediates: &[CertificateDer<'_>],
        server_name: &ServerName<'_>,
        ocsp: &[u8],
        now: UnixTime,
    ) -> std::result::Result<ServerCertVerified, rustls::Error> {
        let fp = fingerprint(end_entity);
        if self.pin.as_deref() == Some(fp.as_str()) {
            return Ok(ServerCertVerified::assertion());
        }
        self.inner
            .verify_server_cert(end_entity, intermediates, server_name, ocsp, now)
            .inspect_err(|_| *self.rejected.lock().unwrap() = Some(fp))
    }
    fn verify_tls12_signature(
        &self,
        m: &[u8],
        c: &CertificateDer<'_>,
        d: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, rustls::Error> {
        self.inner.verify_tls12_signature(m, c, d)
    }
    fn verify_tls13_signature(
        &self,
        m: &[u8],
        c: &CertificateDer<'_>,
        d: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, rustls::Error> {
        self.inner.verify_tls13_signature(m, c, d)
    }
    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        self.inner.supported_verify_schemes()
    }
}

struct Tls {
    config: Arc<ClientConfig>,
    verifier: Arc<Verifier>,
    name: ServerName<'static>,
}

impl Tls {
    fn new(target: &Target, tls13: bool) -> Result<Self> {
        #[allow(deprecated)] // постквантовый обмен ключами FTP-серверам пока не нужен
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let roots = rustls::RootCertStore { roots: webpki_roots::TLS_SERVER_ROOTS.to_vec() };
        let other = |e: &dyn std::fmt::Display| FtpError::Other(format!("Ошибка TLS: {e}"));
        let inner = WebPkiServerVerifier::builder_with_provider(Arc::new(roots), provider.clone())
            .build()
            .map_err(|e| other(&e))?;
        let verifier = Arc::new(Verifier {
            inner,
            pin: target.pin.clone(),
            rejected: Mutex::new(None),
        });
        // Многие серверы требуют, чтобы канал данных продолжал TLS-сессию управляющего канала.
        // Билеты TLS 1.3 одноразовые и заканчиваются на серии отправок, поэтому сначала 1.2.
        let versions: &[&rustls::SupportedProtocolVersion] =
            if tls13 { &[&rustls::version::TLS13] } else { &[&rustls::version::TLS12] };
        let config = ClientConfig::builder_with_provider(provider)
            .with_protocol_versions(versions)
            .map_err(|e| other(&e))?
            .dangerous()
            .with_custom_certificate_verifier(verifier.clone())
            .with_no_client_auth();
        let name = ServerName::try_from(target.host.clone())
            .map_err(|_| FtpError::Other("Неверный адрес сервера".into()))?;
        Ok(Tls { config: Arc::new(config), verifier, name })
    }

    fn wrap(&self, mut tcp: TcpStream) -> Result<Stream> {
        let mut conn = ClientConnection::new(self.config.clone(), self.name.clone())
            .map_err(|e| FtpError::Other(format!("Ошибка TLS: {e}")))?;
        while conn.is_handshaking() {
            if let Err(e) = conn.complete_io(&mut tcp) {
                if let Some(fingerprint) = self.verifier.rejected.lock().unwrap().take() {
                    return Err(FtpError::Cert {
                        fingerprint,
                        changed: self.verifier.pin.is_some(),
                    });
                }
                return Err(match e.kind() {
                    io::ErrorKind::InvalidData => FtpError::Other(format!("Ошибка TLS: {e}")),
                    _ => e.into(),
                });
            }
        }
        Ok(Stream::Tls(Box::new(StreamOwned::new(conn, tcp))))
    }
}

enum Stream {
    Plain(TcpStream),
    Tls(Box<StreamOwned<ClientConnection, TcpStream>>),
}

impl Stream {
    fn tcp(&self) -> &TcpStream {
        match self {
            Stream::Plain(s) => s,
            Stream::Tls(s) => &s.sock,
        }
    }
    /// Корректно закрывает передачу: сервер должен увидеть конец файла.
    fn finish(mut self) -> io::Result<()> {
        self.flush()?;
        if let Stream::Tls(s) = &mut self {
            s.conn.send_close_notify();
            while s.conn.wants_write() {
                s.conn.write_tls(&mut s.sock)?;
            }
        }
        self.tcp().shutdown(Shutdown::Write)
    }
}
impl Read for Stream {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        match self {
            Stream::Plain(s) => s.read(buf),
            Stream::Tls(s) => match s.read(buf) {
                // Часть серверов рвёт TLS без close_notify. Полноту проверяем по ответу и размеру.
                Err(e) if e.kind() == io::ErrorKind::UnexpectedEof => Ok(0),
                r => r,
            },
        }
    }
}
impl Write for Stream {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        match self {
            Stream::Plain(s) => s.write(buf),
            Stream::Tls(s) => s.write(buf),
        }
    }
    fn flush(&mut self) -> io::Result<()> {
        match self {
            Stream::Plain(s) => s.flush(),
            Stream::Tls(s) => s.flush(),
        }
    }
}

// ---------- Клиент ----------

struct Reply {
    code: u32,
    lines: Vec<String>,
}
impl Reply {
    fn text(&self) -> String {
        let last = self.lines.last().map(String::as_str).unwrap_or("");
        last.get(4..).unwrap_or(last).trim().to_string()
    }
    fn ok(self) -> Result<Reply> {
        if self.code < 400 { Ok(self) } else { Err(FtpError::Reply(self.code, self.text())) }
    }
}

pub struct Ftp {
    ctrl: Option<BufReader<Stream>>,
    peer: SocketAddr,
    tls: Option<Tls>,
    log: Logger,
    utf8: bool,
    cp1251: bool,
    mlsd: bool,
    mfmt: bool,
    epsv: bool,
}

impl Ftp {
    pub fn connect(target: &Target, log: Logger, phase: &dyn Fn(Phase)) -> Result<Ftp> {
        match Self::connect_with(target, log.clone(), phase, false) {
            // Сервер без TLS 1.2 встречается редко, но встречается.
            Err(FtpError::Other(m)) if m.contains("ProtocolVersion") => {
                Self::connect_with(target, log, phase, true)
            }
            r => r,
        }
    }

    fn connect_with(target: &Target, log: Logger, phase: &dyn Fn(Phase), tls13: bool) -> Result<Ftp> {
        phase(Phase::Tcp);
        log(LogLine { dir: "info", text: format!("Подключаюсь к {}:{}", target.host, target.port) });
        let addrs: Vec<_> = (target.host.as_str(), target.port)
            .to_socket_addrs()
            .map_err(|_| FtpError::Io(format!("Адрес «{}» не найден", target.host)))?
            .collect();
        let mut last = FtpError::Io(format!("Адрес «{}» не найден", target.host));
        let mut tcp = None;
        for addr in addrs {
            match TcpStream::connect_timeout(&addr, CONNECT_TIMEOUT) {
                Ok(s) => {
                    tcp = Some(s);
                    break;
                }
                Err(e) => last = e.into(),
            }
        }
        let tcp = tcp.ok_or(last)?;
        tcp.set_read_timeout(Some(IO_TIMEOUT))?;
        tcp.set_write_timeout(Some(IO_TIMEOUT))?;
        tcp.set_nodelay(true)?;
        let peer = tcp.peer_addr()?;

        let mut tls = None;
        let stream = if target.security == Security::Implicit {
            phase(Phase::Tls);
            let t = Tls::new(target, tls13)?;
            let s = t.wrap(tcp)?;
            tls = Some(t);
            s
        } else {
            Stream::Plain(tcp)
        };
        let mut ftp = Ftp {
            ctrl: Some(BufReader::new(stream)),
            peer,
            tls,
            log,
            utf8: false,
            cp1251: false,
            mlsd: false,
            mfmt: false,
            epsv: peer.is_ipv6(),
        };
        // 120 — «буду готов через N минут», за ним придёт 220.
        while ftp.read_reply()?.ok()?.code < 200 {}

        if matches!(target.security, Security::Auto | Security::Require) {
            let reply = ftp.command("AUTH TLS")?;
            if reply.code < 400 {
                phase(Phase::Tls);
                let t = Tls::new(target, tls13)?;
                let reader = ftp.ctrl.take().ok_or_else(closed)?;
                if !reader.buffer().is_empty() {
                    return Err(FtpError::Other("Сервер прислал лишние данные перед TLS".into()));
                }
                let Stream::Plain(tcp) = reader.into_inner() else { return Err(closed()) };
                ftp.ctrl = Some(BufReader::new(t.wrap(tcp)?));
                ftp.tls = Some(t);
            } else if target.security == Security::Require {
                return Err(FtpError::Other(format!(
                    "Сервер не поддерживает шифрование. Его ответ: {}",
                    reply.text()
                )));
            }
        }

        phase(Phase::Auth);
        let login = |r: Reply| {
            if r.code < 400 {
                Ok(r)
            } else if r.code == 421 {
                Err(FtpError::Reply(r.code, r.text()))
            } else {
                Err(FtpError::Login(r.text()))
            }
        };
        let reply = login(ftp.command(&format!("USER {}", target.user))?)?;
        if reply.code == 331 {
            login(ftp.command(&format!("PASS {}", target.password))?)?;
        } else if reply.code == 332 {
            return Err(FtpError::Login(reply.text()));
        }
        if ftp.tls.is_some() {
            ftp.command("PBSZ 0")?;
            ftp.command("PROT P")?.ok()?;
        }
        let feat = ftp.command("FEAT")?;
        if feat.code < 400 {
            for line in &feat.lines {
                let f = line.trim().to_ascii_uppercase();
                ftp.utf8 |= f.starts_with("UTF8");
                ftp.mlsd |= f.starts_with("MLST") || f.starts_with("MLSD");
                ftp.mfmt |= f.starts_with("MFMT");
            }
        }
        if ftp.utf8 {
            ftp.command("OPTS UTF8 ON")?;
        }
        ftp.command("TYPE I")?.ok()?;
        Ok(ftp)
    }

    pub fn encrypted(&self) -> bool {
        self.tls.is_some()
    }

    fn decode(&mut self, bytes: &[u8]) -> String {
        match std::str::from_utf8(bytes) {
            Ok(s) => s.to_string(),
            Err(_) if self.utf8 => String::from_utf8_lossy(bytes).into_owned(),
            Err(_) => {
                // Старый сервер без UTF-8: имена почти наверняка в Windows-1251.
                self.cp1251 = true;
                encoding_rs::WINDOWS_1251.decode_without_bom_handling(bytes).0.into_owned()
            }
        }
    }

    fn send(&mut self, line: &str) -> Result<()> {
        if line.contains(['\r', '\n', '\0']) {
            return Err(FtpError::Other("Имя содержит недопустимые символы".into()));
        }
        let shown = if line.starts_with("PASS ") { "PASS ••••••" } else { line };
        (self.log)(LogLine { dir: "out", text: shown.to_string() });
        let mut bytes = if self.cp1251 {
            encoding_rs::WINDOWS_1251.encode(line).0.into_owned()
        } else {
            line.as_bytes().to_vec()
        };
        bytes.extend_from_slice(b"\r\n");
        let s = self.ctrl.as_mut().ok_or_else(closed)?.get_mut();
        s.write_all(&bytes)?;
        s.flush()?;
        Ok(())
    }

    fn read_reply(&mut self) -> Result<Reply> {
        let mut lines: Vec<String> = vec![];
        let mut code = None;
        loop {
            let mut raw = vec![];
            let reader = self.ctrl.as_mut().ok_or_else(closed)?;
            if reader.by_ref().take(64 * 1024).read_until(b'\n', &mut raw)? == 0 {
                self.ctrl = None;
                return Err(closed());
            }
            while matches!(raw.last(), Some(b'\r' | b'\n')) {
                raw.pop();
            }
            let line = self.decode(&raw);
            (self.log)(LogLine { dir: "in", text: line.clone() });
            let num = line.get(..3).and_then(|c| c.parse::<u32>().ok());
            let sep = line.as_bytes().get(3).copied();
            lines.push(line);
            match (code, num) {
                (None, Some(n)) if sep == Some(b'-') => code = Some(n),
                (None, Some(n)) => return Ok(Reply { code: n, lines }),
                (None, None) => return Err(FtpError::Other("Это не похоже на FTP-сервер".into())),
                (Some(c), Some(n)) if c == n && sep != Some(b'-') => {
                    return Ok(Reply { code: c, lines });
                }
                _ if lines.len() > 5000 => return Err(FtpError::Other("Слишком длинный ответ".into())),
                _ => {}
            }
        }
    }

    fn command(&mut self, line: &str) -> Result<Reply> {
        self.send(line)?;
        self.read_reply()
    }

    fn data_address(&mut self) -> Result<SocketAddr> {
        for _ in 0..2 {
            if self.epsv {
                let r = self.command("EPSV")?;
                if r.code == 229 {
                    let port = r.text().split('|').nth(3).and_then(|p| p.parse().ok());
                    if let Some(port) = port {
                        return Ok(SocketAddr::new(self.peer.ip(), port));
                    }
                }
                if self.peer.is_ipv6() {
                    return Err(FtpError::Reply(r.code, r.text()));
                }
                self.epsv = false;
            } else {
                let r = self.command("PASV")?;
                if r.code == 227
                    && let Some(port) = parse_pasv(&r.text())
                {
                    // Адрес из ответа не используем: за NAT он неверный, да и доверять ему нельзя.
                    return Ok(SocketAddr::new(self.peer.ip(), port));
                }
                if r.code == 421 || r.code == 530 {
                    return r.ok().map(|_| self.peer);
                }
                self.epsv = true;
            }
        }
        Err(FtpError::Other("Сервер не поддерживает пассивный режим".into()))
    }

    /// Открывает канал данных и отправляет команду, которая им пользуется.
    fn open_data(&mut self, line: &str) -> Result<Stream> {
        let addr = self.data_address()?;
        let tcp = TcpStream::connect_timeout(&addr, CONNECT_TIMEOUT)?;
        tcp.set_read_timeout(Some(IO_TIMEOUT))?;
        tcp.set_write_timeout(Some(IO_TIMEOUT))?;
        self.command(line)?.ok()?;
        match &self.tls {
            Some(t) => t.wrap(tcp),
            None => Ok(Stream::Plain(tcp)),
        }
    }

    /// Ждёт финальный ответ после передачи.
    fn end_data(&mut self) -> Result<()> {
        let set = |f: &Self, t| {
            if let Some(c) = &f.ctrl {
                let _ = c.get_ref().tcp().set_read_timeout(Some(t));
            }
        };
        set(self, FINISH_TIMEOUT);
        let r = self.read_reply();
        set(self, IO_TIMEOUT);
        r?.ok().map(|_| ())
    }

    pub fn pwd(&mut self) -> Result<String> {
        let r = self.command("PWD")?.ok()?;
        let t = r.text();
        let path = t.split_once('"').and_then(|(_, rest)| {
            let mut out = String::new();
            let mut it = rest.chars().peekable();
            while let Some(c) = it.next() {
                match c {
                    '"' if it.peek() == Some(&'"') => {
                        it.next();
                        out.push('"');
                    }
                    '"' => return Some(out),
                    c => out.push(c),
                }
            }
            None
        });
        Ok(path.filter(|p| p.starts_with('/')).unwrap_or_else(|| "/".into()))
    }

    pub fn cwd(&mut self, path: &str) -> Result<()> {
        self.command(&format!("CWD {path}"))?.ok().map(|_| ())
    }

    /// Содержимое папки. Сначала переходим в неё: пути с пробелами в LIST понимают не все.
    pub fn list(&mut self, path: &str) -> Result<Vec<Entry>> {
        self.cwd(path)?;
        let raw = if self.mlsd {
            match self.read_lines("MLSD") {
                Err(FtpError::Reply(500..=504, _)) => {
                    self.mlsd = false;
                    self.read_lines("LIST")?
                }
                r => r?,
            }
        } else {
            self.read_lines("LIST")?
        };
        let parse = if self.mlsd { listing::parse_mlsd } else { listing::parse_list };
        Ok(raw.iter().filter_map(|l| parse(l)).collect())
    }

    fn read_lines(&mut self, cmd: &str) -> Result<Vec<String>> {
        let mut data = match self.open_data(cmd) {
            // Так некоторые серверы сообщают о пустой папке.
            Err(FtpError::Reply(450 | 550, t)) if t.to_lowercase().contains("no files") => {
                return Ok(vec![]);
            }
            r => r?,
        };
        let mut buf = vec![];
        data.read_to_end(&mut buf)?;
        drop(data);
        self.end_data()?;
        Ok(buf
            .split(|b| *b == b'\n')
            .map(|l| l.strip_suffix(b"\r").unwrap_or(l))
            .filter(|l| !l.is_empty())
            .map(|l| self.decode(l))
            .collect())
    }

    pub fn mkdir(&mut self, path: &str) -> Result<()> {
        self.command(&format!("MKD {path}"))?.ok().map(|_| ())
    }
    pub fn delete(&mut self, path: &str) -> Result<()> {
        self.command(&format!("DELE {path}"))?.ok().map(|_| ())
    }
    pub fn rmdir(&mut self, path: &str) -> Result<()> {
        self.command(&format!("RMD {path}"))?.ok().map(|_| ())
    }
    pub fn rename(&mut self, from: &str, to: &str) -> Result<()> {
        self.command(&format!("RNFR {from}"))?.ok()?;
        self.command(&format!("RNTO {to}"))?.ok().map(|_| ())
    }
    pub fn noop(&mut self) -> Result<()> {
        self.command("NOOP")?.ok().map(|_| ())
    }
    pub fn quit(&mut self) {
        let _ = self.send("QUIT");
    }

    pub fn set_modified(&mut self, path: &str, ms: i64) -> Result<()> {
        if self.mfmt
            && let Some(t) = chrono::DateTime::from_timestamp_millis(ms)
        {
            self.command(&format!("MFMT {} {path}", t.format("%Y%m%d%H%M%S")))?;
        }
        Ok(())
    }

    /// Скачивает файл начиная с `offset`. Возвращает число полученных байт.
    pub fn download(
        &mut self,
        path: &str,
        offset: u64,
        out: &mut dyn Write,
        cancel: &AtomicBool,
        progress: &dyn Fn(u64),
    ) -> Result<u64> {
        if offset > 0 {
            self.command(&format!("REST {offset}"))?.ok()?;
        }
        let mut data = self.open_data(&format!("RETR {path}"))?;
        let mut buf = vec![0u8; CHUNK];
        let mut total = 0;
        loop {
            self.check(cancel)?;
            let n = data.read(&mut buf)?;
            if n == 0 {
                break;
            }
            out.write_all(&buf[..n]).map_err(|e| FtpError::Other(format!("Не удалось записать файл. {}", crate::local::describe(&e))))?;
            total += n as u64;
            progress(n as u64);
        }
        drop(data);
        self.end_data()?;
        Ok(total)
    }

    pub fn upload(
        &mut self,
        path: &str,
        input: &mut dyn Read,
        cancel: &AtomicBool,
        progress: &dyn Fn(u64),
    ) -> Result<u64> {
        let mut data = self.open_data(&format!("STOR {path}"))?;
        let mut buf = vec![0u8; CHUNK];
        let mut total = 0;
        loop {
            self.check(cancel)?;
            let n = input
                .read(&mut buf)
                .map_err(|e| FtpError::Other(format!("Не удалось прочитать файл. {}", crate::local::describe(&e))))?;
            if n == 0 {
                break;
            }
            if let Err(e) = data.write_all(&buf[..n]) {
                // Причина обычно в ответе сервера: нет места, нет прав.
                drop(data);
                return Err(self.end_data().err().unwrap_or(e.into()));
            }
            total += n as u64;
            progress(n as u64);
        }
        data.finish()?;
        self.end_data()?;
        Ok(total)
    }

    /// После отмены соединение в неопределённом состоянии, поэтому закрываем его целиком.
    fn check(&mut self, cancel: &AtomicBool) -> Result<()> {
        if cancel.load(Ordering::Relaxed) {
            self.ctrl = None;
            return Err(FtpError::Cancelled);
        }
        Ok(())
    }
}

fn closed() -> FtpError {
    FtpError::Io("Соединение оборвалось".into())
}

fn parse_pasv(text: &str) -> Option<u16> {
    let nums: Vec<u16> = text
        .split(|c: char| !c.is_ascii_digit() && c != ',')
        .filter(|s| s.matches(',').count() == 5)
        .flat_map(|s| s.split(',').map(|n| n.parse().unwrap_or(999)))
        .collect();
    match nums[..] {
        [_, _, _, _, hi, lo] if hi < 256 && lo < 256 => Some(hi * 256 + lo),
        _ => None,
    }
}

/// Склеивает путь на сервере.
pub fn join(dir: &str, name: &str) -> String {
    if dir.ends_with('/') { format!("{dir}{name}") } else { format!("{dir}/{name}") }
}

/// Голый IPv6 в скобках, как в URL, превращаем в обычный адрес.
pub fn clean_host(host: &str) -> String {
    let h = host.trim();
    let bare = h.trim_start_matches('[').trim_end_matches(']');
    if bare.parse::<IpAddr>().is_ok() { bare.to_string() } else { h.to_string() }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn pasv() {
        assert_eq!(parse_pasv("Entering Passive Mode (192,168,1,2,195,80)."), Some(50000));
        assert_eq!(parse_pasv("Entering Passive Mode 10,0,0,1,1,1"), Some(257));
        assert_eq!(parse_pasv("nope"), None);
    }
    #[test]
    fn paths() {
        assert_eq!(join("/", "a"), "/a");
        assert_eq!(join("/x", "a"), "/x/a");
        assert_eq!(clean_host(" [::1] "), "::1");
    }
}
