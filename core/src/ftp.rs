//! A small FTP and FTPS client: one control connection, data connections in passive or active mode.

use crate::config::{DOWN, Pace, UP, config, timeout};
use crate::error::{Error, Result};
use crate::listing::{self, Entry};
use crate::msg;
use crate::msg::Msg;
use crate::net;
use crate::remote::{Auth, LogLine, Logger, Mode, Phase, Remote, Security, Target, encoding, read_failed, write_failed};
use encoding_rs::Encoding;
use rustls::client::WebPkiServerVerifier;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, ServerName, UnixTime};
use rustls::{ClientConfig, ClientConnection, DigitallySignedStruct, SignatureScheme, StreamOwned};
use std::io::{self, BufRead, BufReader, Read, Write};
use std::os::windows::io::AsRawSocket;
use std::net::{IpAddr, Ipv4Addr, Shutdown, SocketAddr, TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

/// A server may take long to write a file down before it confirms.
const FINISH_TIMEOUT: Duration = Duration::from_secs(120);
const CHUNK: usize = 128 * 1024;

// ---------- TLS ----------

#[derive(Debug)]
struct Verifier {
    inner: Arc<WebPkiServerVerifier>,
    pin: Option<String>,
    rejected: Mutex<Option<String>>,
}

fn fingerprint(der: &[u8]) -> String {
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

fn tls_error(e: impl std::fmt::Display) -> Error {
    Error::Other(msg!("TLS error: %1", e.to_string()))
}

impl Tls {
    fn new(target: &Target, tls13: bool) -> Result<Self> {
        #[allow(deprecated)] // FTP servers have no use for post-quantum key exchange yet
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let roots = rustls::RootCertStore { roots: webpki_roots::TLS_SERVER_ROOTS.to_vec() };
        let inner = WebPkiServerVerifier::builder_with_provider(Arc::new(roots), provider.clone())
            .build()
            .map_err(tls_error)?;
        let verifier = Arc::new(Verifier { inner, pin: target.pin.clone(), rejected: Mutex::new(None) });
        // Many servers want the data connection to resume the TLS session of the control one.
        // TLS 1.3 tickets are good for one use and run out in a series of uploads, so 1.2 comes first.
        let versions: &[&rustls::SupportedProtocolVersion] =
            if tls13 { &[&rustls::version::TLS13] } else { &[&rustls::version::TLS12] };
        let config = ClientConfig::builder_with_provider(provider)
            .with_protocol_versions(versions)
            .map_err(tls_error)?
            .dangerous()
            .with_custom_certificate_verifier(verifier.clone())
            .with_no_client_auth();
        let name = ServerName::try_from(target.host.clone())
            .map_err(|_| Error::Other(msg!("The server address is not valid")))?;
        Ok(Tls { config: Arc::new(config), verifier, name })
    }

    fn wrap(&self, mut tcp: Sock) -> Result<Stream> {
        let mut conn = ClientConnection::new(self.config.clone(), self.name.clone()).map_err(tls_error)?;
        while conn.is_handshaking() {
            if let Err(e) = conn.complete_io(&mut tcp) {
                if let Some(fingerprint) = self.verifier.rejected.lock().unwrap().take() {
                    return Err(Error::Identity { ssh: false, fingerprint, changed: self.verifier.pin.is_some() });
                }
                return Err(match e.kind() {
                    io::ErrorKind::InvalidData => tls_error(e),
                    _ => e.into(),
                });
            }
        }
        Ok(Stream::Tls(Box::new(StreamOwned::new(conn, tcp))))
    }
}

/// A socket that never waits longer than allowed and gives up at once when the transfer is stopped.
struct Sock {
    tcp: TcpStream,
    limit: Duration,
    cancel: Option<Arc<AtomicBool>>,
}

#[repr(C)]
struct PollFd {
    socket: std::os::windows::io::RawSocket,
    events: i16,
    seen: i16,
}
#[link(name = "ws2_32")]
unsafe extern "system" {
    fn WSAPoll(fds: *mut PollFd, count: u32, ms: i32) -> i32;
}
const READABLE: i16 = 0x0100;
const WRITABLE: i16 = 0x0010;

impl Sock {
    fn new(tcp: TcpStream) -> io::Result<Sock> {
        tcp.set_nonblocking(true)?;
        Ok(Sock { tcp, limit: timeout(), cancel: None })
    }
    fn when<T>(&self, ready: i16, mut f: impl FnMut(&TcpStream) -> io::Result<T>) -> io::Result<T> {
        let from = Instant::now();
        loop {
            if self.cancel.as_ref().is_some_and(|c| c.load(Ordering::Relaxed)) {
                return Err(io::ErrorKind::ConnectionAborted.into());
            }
            match f(&self.tcp) {
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => {}
                r => return r,
            }
            if from.elapsed() > self.limit {
                return Err(io::ErrorKind::TimedOut.into());
            }
            let mut fd = PollFd { socket: self.tcp.as_raw_socket(), events: ready, seen: 0 };
            // SAFETY: one valid descriptor of a socket that lives longer than the call.
            unsafe { WSAPoll(&mut fd, 1, 100) };
        }
    }
}
impl Read for Sock {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        self.when(READABLE, |mut s| s.read(buf))
    }
}
impl Write for Sock {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        self.when(WRITABLE, |mut s| s.write(buf))
    }
    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

enum Stream {
    Plain(Sock),
    Tls(Box<StreamOwned<ClientConnection, Sock>>),
}

impl Stream {
    fn sock(&mut self) -> &mut Sock {
        match self {
            Stream::Plain(s) => s,
            Stream::Tls(s) => &mut s.sock,
        }
    }
    /// Closes the transfer properly: the server has to see where the file ends.
    fn finish(mut self) -> io::Result<()> {
        self.flush()?;
        if let Stream::Tls(s) = &mut self {
            s.conn.send_close_notify();
            while s.conn.wants_write() {
                s.conn.write_tls(&mut s.sock)?;
            }
        }
        self.sock().tcp.shutdown(Shutdown::Write)
    }
}
impl Read for Stream {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        match self {
            Stream::Plain(s) => s.read(buf),
            Stream::Tls(s) => match s.read(buf) {
                // Some servers cut TLS without close_notify. The reply and the size tell if all arrived.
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

// ---------- Client ----------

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
        if self.code < 400 { Ok(self) } else { Err(Error::Reply(self.code, self.text())) }
    }
}

pub struct Ftp {
    ctrl: Option<BufReader<Stream>>,
    /// The server as it was asked for. Through a proxy this is the only name of it that is known here.
    host: String,
    /// The other end of the control connection: the server, or the proxy.
    peer: SocketAddr,
    proxied: bool,
    tls: Option<Tls>,
    log: Logger,
    utf8: bool,
    /// The encoding chosen for the site, or found out to be needed.
    enc: Option<&'static Encoding>,
    mlsd: bool,
    mfmt: bool,
    epsv: bool,
    active: bool,
    /// Milliseconds between LIST times as we read them and real ones; found on the first listing.
    shift: Option<i64>,
    offset: i64,
    /// Set while a transfer runs: whoever stops it does not wait for the network.
    cancel: Option<Arc<AtomicBool>>,
}

#[link(name = "kernel32")]
unsafe extern "system" {
    safe fn GetACP() -> u32;
}
/// Old servers without UTF-8 mostly use the encoding of the person's own Windows.
fn system_encoding() -> &'static Encoding {
    let label = match GetACP() {
        932 => "shift_jis".to_string(),
        936 => "gbk".to_string(),
        949 => "euc-kr".to_string(),
        950 => "big5".to_string(),
        n => format!("windows-{n}"),
    };
    Encoding::for_label(label.as_bytes()).unwrap_or(encoding_rs::WINDOWS_1252)
}

fn closed() -> Error {
    Error::Io(msg!("The connection was lost"))
}

impl Ftp {
    pub fn connect(target: &Target, log: Logger, phase: &dyn Fn(Phase)) -> Result<Ftp> {
        match Self::connect_with(target, log.clone(), phase, false) {
            // A server without TLS 1.2 is rare, but there are some.
            Err(Error::Other(m)) if m.to_string().contains("ProtocolVersion") => {
                Self::connect_with(target, log, phase, true)
            }
            r => r,
        }
    }

    fn connect_with(target: &Target, log: Logger, phase: &dyn Fn(Phase), tls13: bool) -> Result<Ftp> {
        phase(Phase::Tcp);
        log(LogLine::info(msg!("Connecting to %1", format!("{}:{}", target.host, target.port))));
        let tcp = Sock::new(net::dial(&target.host, target.port)?)?;
        let peer = tcp.tcp.peer_addr()?;
        let proxied = !config().proxy.kind.is_empty();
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
            host: target.host.clone(),
            peer,
            proxied,
            tls,
            log,
            utf8: false,
            enc: encoding(&target.encoding)?,
            mlsd: false,
            mfmt: false,
            epsv: peer.is_ipv6() || proxied,
            // Nobody can connect back through a proxy.
            active: !proxied
                && match target.mode {
                    Mode::Auto => config().active_mode,
                    m => m == Mode::Active,
                },
            shift: None,
            offset: target.offset * 60_000,
            cancel: None,
        };
        // 120 means "ready in N minutes", a 220 follows it.
        while ftp.reply()?.ok()?.code < 200 {}

        if matches!(target.security, Security::Auto | Security::Require) {
            let reply = ftp.ask("AUTH TLS")?;
            if reply.code < 400 {
                phase(Phase::Tls);
                let t = Tls::new(target, tls13)?;
                let reader = ftp.ctrl.take().ok_or_else(closed)?;
                if !reader.buffer().is_empty() {
                    return Err(Error::Other(msg!("The server sent unexpected data before TLS")));
                }
                let Stream::Plain(tcp) = reader.into_inner() else { return Err(closed()) };
                ftp.ctrl = Some(BufReader::new(t.wrap(tcp)?));
                ftp.tls = Some(t);
            } else if target.security == Security::Require {
                return Err(Error::Other(msg!("The server does not support encryption. Its answer: %1", reply.text())));
            } else if target.was_encrypted || (target.auth != Auth::Anonymous && !target.plain_ok) {
                // Whoever sits between us and the server could have refused in its name.
                return Err(Error::Insecure { downgrade: target.was_encrypted });
            }
        }

        phase(Phase::Auth);
        let login = |r: Reply| match r.code {
            0..400 => Ok(r),
            421 => Err(Error::Reply(r.code, r.text())),
            _ => Err(Error::Login(Msg::raw(r.text()))),
        };
        let reply = login(ftp.ask(&format!("USER {}", target.user))?)?;
        if reply.code == 331 {
            login(ftp.ask(&format!("PASS {}", target.password))?)?;
        } else if reply.code == 332 {
            return Err(Error::Login(Msg::raw(reply.text())));
        }
        if ftp.tls.is_some() {
            ftp.ask("PBSZ 0")?;
            ftp.ask("PROT P")?.ok()?;
        }
        let feat = ftp.ask("FEAT")?;
        if feat.code < 400 {
            for line in &feat.lines {
                let f = line.trim().to_ascii_uppercase();
                ftp.utf8 |= f.starts_with("UTF8");
                ftp.mlsd |= f.starts_with("MLST") || f.starts_with("MLSD");
                ftp.mfmt |= f.starts_with("MFMT");
            }
        }
        if ftp.utf8 && ftp.enc.is_none() {
            ftp.ask("OPTS UTF8 ON")?;
        }
        ftp.ask("TYPE I")?.ok()?;
        Ok(ftp)
    }

    fn decode(&mut self, bytes: &[u8]) -> String {
        if let Some(e) = self.enc {
            return e.decode_without_bom_handling(bytes).0.into_owned();
        }
        match std::str::from_utf8(bytes) {
            Ok(s) => s.to_string(),
            Err(_) if self.utf8 => String::from_utf8_lossy(bytes).into_owned(),
            Err(_) => {
                let e = system_encoding();
                self.enc = Some(e);
                e.decode_without_bom_handling(bytes).0.into_owned()
            }
        }
    }

    fn send(&mut self, line: &str) -> Result<()> {
        if line.contains(['\r', '\n', '\0']) {
            return Err(Error::Refused(msg!("The name contains characters that cannot be sent")));
        }
        let shown = if line.starts_with("PASS ") { "PASS ••••••" } else { line };
        (self.log)(LogLine::wire("out", shown));
        let mut bytes = match self.enc {
            Some(e) => e.encode(line).0.into_owned(),
            None => line.as_bytes().to_vec(),
        };
        bytes.extend_from_slice(b"\r\n");
        let s = self.ctrl.as_mut().ok_or_else(closed)?.get_mut();
        s.write_all(&bytes)?;
        s.flush()?;
        Ok(())
    }

    fn reply(&mut self) -> Result<Reply> {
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
            (self.log)(LogLine::wire("in", line.clone()));
            let num = line.get(..3).and_then(|c| c.parse::<u32>().ok());
            let sep = line.as_bytes().get(3).copied();
            lines.push(line);
            match (code, num) {
                (None, Some(n)) if sep == Some(b'-') => code = Some(n),
                (None, Some(n)) => return Ok(Reply { code: n, lines }),
                (None, None) => return Err(Error::Other(msg!("This does not look like an FTP server"))),
                (Some(c), Some(n)) if c == n && sep != Some(b'-') => return Ok(Reply { code: c, lines }),
                _ if lines.len() > 5000 => return Err(Error::Other(msg!("The server's answer is too long"))),
                _ => {}
            }
        }
    }

    fn ask(&mut self, line: &str) -> Result<Reply> {
        self.send(line)?;
        self.reply()
    }
    fn done(&mut self, line: &str) -> Result<()> {
        self.ask(line)?.ok().map(|_| ())
    }

    /// The port the server waits on. Its address is not taken from the reply: behind NAT it is wrong, and
    /// it is not to be trusted.
    fn passive_port(&mut self) -> Result<u16> {
        for _ in 0..2 {
            if self.epsv {
                let r = self.ask("EPSV")?;
                if r.code == 229 {
                    let port = r.text().split('|').nth(3).and_then(|p| p.parse().ok());
                    if let Some(port) = port {
                        return Ok(port);
                    }
                }
                if self.peer.is_ipv6() && !self.proxied {
                    return Err(Error::Reply(r.code, r.text()));
                }
                self.epsv = false;
            } else {
                let r = self.ask("PASV")?;
                if r.code == 227
                    && let Some(port) = parse_pasv(&r.text())
                {
                    return Ok(port);
                }
                if r.code == 421 || r.code == 530 {
                    return r.ok().map(|_| 0);
                }
                self.epsv = true;
            }
        }
        Err(Error::Other(msg!("The server does not support passive mode")))
    }

    /// Opens the data connection and sends the command that uses it. REST comes right before that
    /// command: some servers forget it when PASV stands between them.
    fn open_data(&mut self, rest: u64, line: &str) -> Result<Stream> {
        let start = |f: &mut Self| {
            if rest > 0 {
                f.done(&format!("REST {rest}"))?;
            }
            f.done(line)
        };
        let tcp = if self.active {
            let listener = self.listen()?;
            start(self)?;
            self.accept(&listener)?
        } else {
            let port = self.passive_port()?;
            let tcp = if self.proxied {
                net::dial(&self.host, port)?
            } else {
                TcpStream::connect_timeout(&SocketAddr::new(self.peer.ip(), port), timeout())?
            };
            start(self)?;
            tcp
        };
        let mut tcp = Sock::new(tcp)?;
        tcp.cancel = self.cancel.clone();
        match &self.tls {
            Some(t) => t.wrap(tcp),
            None => Ok(Stream::Plain(tcp)),
        }
    }

    fn listen(&mut self) -> Result<TcpListener> {
        let c = config();
        let own = self.ctrl.as_mut().ok_or_else(closed)?.get_mut().sock().tcp.local_addr()?.ip();
        let (from, to) = c.active_ports;
        let ports = if from == 0 { 0..=0 } else { from..=to.max(from) };
        let listener = ports
            .into_iter()
            .find_map(|p| TcpListener::bind((own, p)).ok())
            .ok_or_else(|| Error::Other(msg!("No free port for active mode")))?;
        let port = listener.local_addr()?.port();
        let shown = c.active_address.trim().parse::<IpAddr>().unwrap_or(own);
        match shown {
            IpAddr::V4(a) => {
                let [a, b, c, d] = Ipv4Addr::octets(&a);
                self.done(&format!("PORT {a},{b},{c},{d},{},{}", port >> 8, port & 255))?;
            }
            IpAddr::V6(a) => self.done(&format!("EPRT |2|{a}|{port}|"))?,
        }
        Ok(listener)
    }

    /// Only the server itself may take the connection.
    fn accept(&self, listener: &TcpListener) -> Result<TcpStream> {
        listener.set_nonblocking(true)?;
        let until = Instant::now() + timeout();
        loop {
            match listener.accept() {
                Ok((s, from)) if from.ip() == self.peer.ip() => {
                    s.set_nonblocking(false)?;
                    return Ok(s);
                }
                Ok(_) => {}
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => {
                    if Instant::now() > until {
                        return Err(Error::Io(msg!("The server could not reach this computer. Active mode often does not work behind a router: try passive mode")));
                    }
                    std::thread::sleep(Duration::from_millis(10));
                }
                Err(e) => return Err(e.into()),
            }
        }
    }

    /// Waits for the last reply of a transfer.
    fn end_data(&mut self) -> Result<()> {
        let set = |f: &mut Self, t| {
            if let Some(c) = &mut f.ctrl {
                c.get_mut().sock().limit = t;
            }
        };
        set(self, FINISH_TIMEOUT.max(timeout()));
        let r = self.reply();
        set(self, timeout());
        r?.ok().map(|_| ())
    }

    fn cwd(&mut self, path: &str) -> Result<()> {
        self.done(&format!("CWD {path}"))
    }

    fn read_lines(&mut self, cmd: &str) -> Result<Vec<String>> {
        let mut data = match self.open_data(0, cmd) {
            // This is how some servers report an empty folder.
            Err(Error::Reply(450 | 550, t)) if t.to_lowercase().contains("no files") => return Ok(vec![]),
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

    /// LIST gives times in the server's own zone. One exact time from MDTM shows how far off it is.
    fn find_shift(&mut self, path: &str, list: &[Entry]) -> Result<()> {
        if self.shift.is_some() {
            return Ok(());
        }
        let Some((e, seen)) = list
            .iter()
            .filter(|e| e.kind == listing::Kind::File && e.rough == 1)
            .find_map(|e| e.modified.map(|m| (e, m)))
        else {
            return Ok(());
        };
        let r = self.ask(&format!("MDTM {}", crate::remote::join(path, &e.name)))?;
        const QUARTER: i64 = 15 * 60_000;
        let off = listing::parse_mdtm(&r.text()).filter(|_| r.code == 213).map(|real| {
            let d = real - seen;
            (d + if d < 0 { -QUARTER / 2 } else { QUARTER / 2 }) / QUARTER * QUARTER
        });
        self.shift = Some(off.filter(|o| o.abs() <= 26 * 3_600_000).unwrap_or(0));
        Ok(())
    }

    /// Runs a transfer that `cancel` can end at any moment.
    fn moving(&mut self, cancel: &Arc<AtomicBool>, f: impl FnOnce(&mut Self) -> Result<u64>) -> Result<u64> {
        let set = |s: &mut Self, c: Option<Arc<AtomicBool>>| {
            if let Some(ctrl) = &mut s.ctrl {
                ctrl.get_mut().sock().cancel = c.clone();
            }
            s.cancel = c;
        };
        set(self, Some(cancel.clone()));
        let r = f(self);
        set(self, None);
        match r {
            Err(_) if cancel.load(Ordering::Relaxed) => {
                self.ctrl = None;
                Err(Error::Cancelled)
            }
            r => r,
        }
    }

    /// A stopped transfer leaves the connection in an unknown state, so it is closed.
    fn check(&mut self, cancel: &AtomicBool) -> Result<()> {
        if cancel.load(Ordering::Relaxed) {
            self.ctrl = None;
            return Err(Error::Cancelled);
        }
        Ok(())
    }
}

impl Remote for Ftp {
    fn encrypted(&self) -> bool {
        self.tls.is_some()
    }

    fn home(&mut self) -> Result<String> {
        let t = self.ask("PWD")?.ok()?.text();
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

    /// Goes into the folder first: not every server understands spaces in LIST paths.
    fn list(&mut self, path: &str) -> Result<Vec<Entry>> {
        self.cwd(path)?;
        let raw = if self.mlsd {
            match self.read_lines("MLSD") {
                Err(Error::Reply(500..=504, _)) => {
                    self.mlsd = false;
                    self.read_lines("LIST")?
                }
                r => r?,
            }
        } else {
            self.read_lines("LIST")?
        };
        let parse = if self.mlsd { listing::parse_mlsd } else { listing::parse_list };
        let mut list: Vec<Entry> = raw.iter().filter_map(|l| parse(l)).collect();
        if !self.mlsd {
            self.find_shift(path, &list)?;
        }
        let by = self.offset + if self.mlsd { 0 } else { self.shift.unwrap_or(0) };
        if by != 0 {
            for m in list.iter_mut().filter_map(|e| e.modified.as_mut()) {
                *m += by;
            }
        }
        Ok(list)
    }

    fn is_dir(&mut self, path: &str) -> Result<bool> {
        match self.cwd(path) {
            Ok(()) => Ok(true),
            Err(e) if e.keeps_connection() => Ok(false),
            Err(e) => Err(e),
        }
    }
    fn size(&mut self, path: &str) -> Result<Option<u64>> {
        let r = self.ask(&format!("SIZE {path}"))?;
        match r.code {
            213 => Ok(r.text().split_whitespace().next().and_then(|n| n.parse().ok())),
            421 => r.ok().map(|_| None),
            _ => Ok(None),
        }
    }
    fn mkdir(&mut self, path: &str) -> Result<()> {
        self.done(&format!("MKD {path}"))
    }
    fn delete(&mut self, path: &str) -> Result<()> {
        self.done(&format!("DELE {path}"))
    }
    fn rmdir(&mut self, path: &str) -> Result<()> {
        // Some servers do not delete the folder they are in.
        self.cwd("/")?;
        self.done(&format!("RMD {path}"))
    }
    fn rename(&mut self, from: &str, to: &str) -> Result<()> {
        self.done(&format!("RNFR {from}"))?;
        self.done(&format!("RNTO {to}"))
    }
    fn replace(&mut self, from: &str, to: &str) -> Result<()> {
        match self.rename(from, to) {
            Err(e) if e.keeps_connection() => {
                self.delete(to)?;
                self.rename(from, to)
            }
            r => r,
        }
    }
    fn chmod(&mut self, path: &str, mode: u32) -> Result<()> {
        self.done(&format!("SITE CHMOD {mode:03o} {path}"))
    }
    fn set_modified(&mut self, path: &str, ms: i64) -> Result<()> {
        if self.mfmt
            && let Some(t) = chrono::DateTime::from_timestamp_millis(ms - self.offset)
        {
            self.ask(&format!("MFMT {} {path}", t.format("%Y%m%d%H%M%S")))?;
        }
        Ok(())
    }
    fn command(&mut self, line: &str) -> Result<()> {
        let verb = line.split_whitespace().next().unwrap_or("").to_ascii_uppercase();
        const OURS: [&str; 16] = [
            "LIST", "NLST", "MLSD", "RETR", "STOR", "STOU", "APPE", "PASV", "EPSV", "PORT", "EPRT", "AUTH", "PROT", "PBSZ", "TYPE", "QUIT",
        ];
        if verb.is_empty() || OURS.contains(&verb.as_str()) {
            return Err(Error::Refused(msg!("Flux FTP sends this command itself")));
        }
        self.done(line)
    }
    fn noop(&mut self) -> Result<()> {
        self.done("NOOP")
    }
    fn quit(&mut self) {
        let _ = self.send("QUIT");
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
        self.moving(cancel, |f| {
            let mut data = f.open_data(offset, &format!("RETR {path}"))?;
            let mut buf = vec![0u8; CHUNK];
            let mut total = 0;
            loop {
                f.check(cancel)?;
                let rate = config().down_limit;
                let n = data.read(&mut buf[..Pace::chunk(rate, CHUNK)])?;
                if n == 0 {
                    break;
                }
                DOWN.wait(n, rate, cancel);
                out.write_all(&buf[..n]).map_err(|e| write_failed(&e))?;
                total += n as u64;
                progress(n as u64);
            }
            drop(data);
            f.end_data()?;
            Ok(total)
        })
    }

    fn upload(
        &mut self,
        path: &str,
        offset: u64,
        input: &mut dyn Read,
        cancel: &Arc<AtomicBool>,
        progress: &dyn Fn(u64),
    ) -> Result<u64> {
        self.moving(cancel, |f| {
            let verb = if offset > 0 { "APPE" } else { "STOR" };
            let mut data = f.open_data(0, &format!("{verb} {path}"))?;
            progress(0);
            let mut buf = vec![0u8; CHUNK];
            let mut total = 0;
            loop {
                f.check(cancel)?;
                let rate = config().up_limit;
                let n = input.read(&mut buf[..Pace::chunk(rate, CHUNK)]).map_err(|e| read_failed(&e))?;
                if n == 0 {
                    break;
                }
                UP.wait(n, rate, cancel);
                if let Err(e) = data.write_all(&buf[..n]) {
                    // The reason is usually in the server's reply: no space, no rights.
                    drop(data);
                    return Err(f.end_data().err().unwrap_or(e.into()));
                }
                total += n as u64;
                progress(n as u64);
            }
            data.finish()?;
            f.end_data()?;
            Ok(total)
        })
    }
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

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn pasv() {
        assert_eq!(parse_pasv("Entering Passive Mode (192,168,1,2,195,80)."), Some(50000));
        assert_eq!(parse_pasv("Entering Passive Mode 10,0,0,1,1,1"), Some(257));
        assert_eq!(parse_pasv("nope"), None);
    }
}
