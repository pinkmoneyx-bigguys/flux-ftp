//! Tests against live servers, through the same commands the window uses.
//! `tools/ftp-test/run.sh` starts the servers; without them these tests are skipped.

use super::*;
use std::fs;
use std::path::Path;
use std::sync::{RwLockReadGuard, RwLockWriteGuard};
use std::thread::sleep;
use std::time::Instant;

fn base() -> Option<PathBuf> {
    std::env::var_os("FLUXFTP_FTP_TEST").map(PathBuf::from)
}
/// Settings are shared by the whole process: tests that change them run alone.
static SETTINGS: RwLock<()> = RwLock::new(());
fn usual() -> RwLockReadGuard<'static, ()> {
    SETTINGS.read().unwrap_or_else(|e| e.into_inner())
}
struct Own(#[allow(dead_code)] RwLockWriteGuard<'static, ()>);
fn own(c: Value) -> Own {
    let g = SETTINGS.write().unwrap_or_else(|e| e.into_inner());
    configure(serde_json::from_value(c).unwrap());
    Own(g)
}
impl Drop for Own {
    fn drop(&mut self) {
        configure(Config::default());
    }
}
fn ms(ms: u64) {
    sleep(Duration::from_millis(ms));
}

struct Client {
    app: Arc<App>,
    dir: PathBuf,
    events: Arc<Mutex<Vec<(String, Value)>>>,
}
impl Client {
    fn new(tag: &str) -> Option<Client> {
        let dir = base()?.join(format!("app-{tag}"));
        let _ = fs::remove_dir_all(&dir);
        Some(Self::at(dir))
    }
    fn at(dir: PathBuf) -> Client {
        let events: Arc<Mutex<Vec<(String, Value)>>> = Arc::default();
        let sink = events.clone();
        let app = start(
            dir.join("config"),
            Arc::new(move |name, v| {
                if std::env::var_os("FLUXFTP_TRACE").is_some() && name == "log" {
                    v.as_array().unwrap().iter().for_each(|l| eprintln!("{:5} {}", l["dir"], l["text"]));
                }
                let mut s = sink.lock().unwrap();
                // Only the latest state of the queue matters, and it comes ten times a second.
                if name == "transfers" {
                    s.retain(|(n, _)| n != name);
                }
                s.push((name.to_string(), v));
            }),
        );
        Client { app, dir, events }
    }
    fn call(&self, c: &str, a: Value) -> Answer {
        let n = if c == "connect" { self.app.attempt(a["tab"].as_u64().unwrap()) } else { 0 };
        self.app.run(c, a, n)
    }
    fn ok(&self, c: &str, a: Value) -> Value {
        self.call(c, a).unwrap_or_else(|e| panic!("{c}: {} {}", e.kind, e.message))
    }
    fn err(&self, c: &str, a: Value) -> Fail {
        match self.call(c, a) {
            Ok(v) => panic!("{c} was to fail and gave {v}"),
            Err(e) => e,
        }
    }
    /// Adds a server; `more` overrides its fields.
    fn site(&self, port: u16, more: Value) -> String {
        let mut s = json!({ "host": "127.0.0.1", "port": port, "user": "demo", "parallel": 3, "plainOk": true });
        s.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
        self.ok("site_save", json!({ "site": s, "password": "demo" }))["id"].as_str().unwrap().to_string()
    }
    /// Adds a server whose identity has to be accepted first, and accepts it.
    fn trusted(&self, port: u16, more: Value) -> String {
        let id = self.site(port, more);
        let e = self.err("connect", json!({ "tab": 1, "id": id }));
        assert!(matches!(e.kind, "cert" | "hostkey"), "{e:?}");
        self.ok("site_trust", json!({ "id": id, "fingerprint": "00" }));
        let e = self.err("connect", json!({ "tab": 1, "id": id }));
        assert!(matches!(e.kind, "cert-changed" | "hostkey-changed"), "{e:?}");
        self.ok("site_trust", json!({ "id": id, "fingerprint": e.fingerprint }));
        id
    }
    fn open(&self, id: &str) -> Value {
        self.ok("connect", json!({ "tab": 1, "id": id }))
    }
    fn names(&self, path: &str) -> Vec<String> {
        let l = self.ok("remote_list", json!({ "tab": 1, "path": path }));
        let mut n: Vec<_> = l["entries"].as_array().unwrap().iter().map(|e| e["name"].as_str().unwrap().to_string()).collect();
        n.sort();
        n
    }
    fn entry(&self, path: &str, name: &str) -> Value {
        let l = self.ok("remote_list", json!({ "tab": 1, "path": path }));
        l["entries"].as_array().unwrap().iter().find(|e| e["name"] == name).cloned().unwrap_or(Value::Null)
    }
    fn delete(&self, path: &str, kind: &str) {
        self.ok("remote_delete", json!({ "tab": 1, "items": [item(path, kind)] }));
    }
    fn send(&self, direction: &str, items: Vec<Value>, dest: impl AsRef<Path>, action: Value) -> u64 {
        let dest = dest.as_ref().to_string_lossy().into_owned();
        let a = json!({ "tab": 1, "direction": direction, "items": items, "dest": dest, "action": action });
        self.ok("enqueue", a).as_u64().unwrap()
    }
    fn batch(&self, id: u64) -> Value {
        self.app.queue.publish();
        let ev = self.events.lock().unwrap();
        let t = ev.iter().rev().find(|(n, _)| n == "transfers").map(|(_, v)| v.clone()).unwrap();
        t["batches"].as_array().unwrap().iter().find(|b| b["id"] == id).cloned().unwrap_or(Value::Null)
    }
    fn until(&self, id: u64, what: &str, f: impl Fn(&Value) -> bool) -> Value {
        let from = Instant::now();
        loop {
            let b = self.batch(id);
            if f(&b) {
                return b;
            }
            assert!(from.elapsed() < Duration::from_secs(40), "waiting for {what}: {b}");
            ms(20);
        }
    }
    fn wait(&self, id: u64) -> Value {
        self.until(id, "the end", |b| b["settled"] == true)
    }
    /// Sends, waits, and makes sure that all went well.
    fn done(&self, direction: &str, items: Vec<Value>, dest: impl AsRef<Path>, action: &str) -> Value {
        let b = self.wait(self.send(direction, items, dest, json!(action)));
        assert_eq!(b["state"], "done", "{b}");
        assert_eq!(b["bytesDone"], b["bytesTotal"], "{b}");
        b
    }
}
impl Drop for Client {
    fn drop(&mut self) {
        self.app.queue.close();
    }
}

fn item(path: impl AsRef<Path>, kind: &str) -> Value {
    let p = path.as_ref().to_string_lossy().into_owned();
    json!({ "name": p.rsplit(['/', '\\']).next().unwrap(), "kind": kind, "path": p, "size": null, "modified": 1_700_000_000_000i64 })
}
fn noise(n: usize) -> Vec<u8> {
    let mut x = 0x2545_F491_4F6C_DD1Du64 ^ n as u64;
    let step = |_| {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        x as u8
    };
    (0..n).map(step).collect()
}
fn put(root: &Path, files: &[(&str, &str)]) {
    for (name, text) in files {
        let p = root.join(name);
        fs::create_dir_all(p.parent().unwrap()).unwrap();
        fs::write(p, text).unwrap();
    }
}
fn text(p: impl AsRef<Path>) -> String {
    fs::read_to_string(p).unwrap_or_else(|_| "GONE".into())
}
/// Sets the time of a file `days` back.
fn age(p: &Path, days: u64) {
    let t = std::time::SystemTime::now() - Duration::from_secs(days * 86_400);
    fs::File::options().write(true).open(p).unwrap().set_modified(t).unwrap();
}
fn same_tree(a: &Path, b: &Path) {
    let names = |p: &Path| {
        let mut n: Vec<_> = fs::read_dir(p).unwrap().map(|e| e.unwrap().file_name()).collect();
        n.sort();
        n
    };
    assert_eq!(names(a), names(b));
    for n in names(a) {
        let (x, y) = (a.join(&n), b.join(&n));
        if x.is_dir() { same_tree(&x, &y) } else { assert!(fs::read(&x).unwrap() == fs::read(&y).unwrap(), "{x:?}") }
    }
}

/// There and back: a tree of folders, Cyrillic, spaces, empty and large files.
fn round_trip(c: &Client, id: &str, encrypted: bool, times: bool) {
    let src = c.dir.join("Мои файлы");
    fs::create_dir_all(src.join("вложенная папка/глубже")).unwrap();
    fs::create_dir_all(src.join("пустая")).unwrap();
    fs::write(src.join("большой.bin"), noise(6_000_000)).unwrap();
    fs::write(src.join("пустой.txt"), b"").unwrap();
    for i in 0..40 {
        fs::write(src.join(format!("вложенная папка/глубже/файл {i}.txt")), noise(i * 700)).unwrap();
    }
    age(&src.join("большой.bin"), 400);
    let o = c.open(id);
    assert_eq!((o["encrypted"].as_bool(), o["path"].as_str()), (Some(encrypted), Some("/")));
    let b = c.done("upload", vec![item(&src, "dir")], "/", "replace");
    assert_eq!(b["filesDone"], 42, "{b}");
    if times {
        let real = local::modified_ms(&fs::metadata(src.join("большой.bin")).unwrap()).unwrap();
        let seen = c.entry("/Мои файлы", "большой.bin")["modified"].as_i64().unwrap();
        assert!((real - seen).abs() <= 1000, "{real} {seen}");
    }
    let back = c.dir.join("back");
    fs::create_dir_all(&back).unwrap();
    c.done("download", vec![item("/Мои файлы", "dir")], &back, "replace");
    same_tree(&src, &back.join("Мои файлы"));

    // Once more with nothing changed: everything is passed over.
    let b = c.done("upload", vec![item(&src, "dir")], "/", "size");
    assert_eq!((b["filesTotal"].as_u64(), b["skipped"].as_u64()), (Some(0), Some(42)), "{b}");

    c.ok("remote_mkdir", json!({ "tab": 1, "dir": "/Мои файлы", "name": "новая" }));
    c.ok("remote_rename", json!({ "tab": 1, "dir": "/Мои файлы", "from": "новая", "to": "другая" }));
    c.ok("remote_touch", json!({ "tab": 1, "dir": "/Мои файлы", "name": "чистый.txt" }));
    let taken = c.err("remote_rename", json!({ "tab": 1, "dir": "/Мои файлы", "from": "чистый.txt", "to": "пустой.txt" }));
    assert!(taken.message.to_string().contains("already taken"));
    c.ok("remote_move", json!({ "tab": 1, "items": [item("/Мои файлы/чистый.txt", "file")], "dest": "/Мои файлы/другая" }));
    assert_eq!(c.names("/Мои файлы/другая"), ["чистый.txt"]);
    c.ok("search", json!({ "tab": 1, "task": 9, "remote": true, "path": "/", "query": { "name": "файл 1?.txt" } }));
    let hits: usize = c.events.lock().unwrap().iter().filter(|(n, _)| n == "found").map(|(_, v)| v["items"].as_array().unwrap().len()).sum();
    assert_eq!(hits, 10);
    c.delete("/Мои файлы", "dir");
    assert!(!c.names("/").contains(&"Мои файлы".to_string()));
}

#[test]
fn plain() {
    let (_s, Some(c)) = (usual(), Client::new("plain")) else { return };
    round_trip(&c, &c.site(2121, json!({})), false, true);
}
#[test]
fn legacy_cp1251() {
    let (_s, Some(c)) = (usual(), Client::new("legacy")) else { return };
    round_trip(&c, &c.site(2123, json!({ "encoding": "windows-1251" })), false, false);
}
#[test]
fn one_connection_only() {
    let (_s, Some(c)) = (usual(), Client::new("limit")) else { return };
    round_trip(&c, &c.site(2124, json!({ "security": "plain" })), false, true);
}
#[test]
fn explicit_tls() {
    let (_s, Some(c)) = (usual(), Client::new("tls")) else { return };
    round_trip(&c, &c.trusted(2122, json!({ "security": "require" })), true, true);
}
#[test]
fn implicit_tls() {
    let (_s, Some(c)) = (usual(), Client::new("implicit")) else { return };
    round_trip(&c, &c.trusted(2126, json!({ "security": "implicit" })), true, true);
}
#[test]
fn active_mode() {
    let (_s, Some(c)) = (usual(), Client::new("active")) else { return };
    round_trip(&c, &c.site(2127, json!({ "mode": "active" })), false, true);
}
#[test]
fn sftp() {
    let (_s, Some(c)) = (usual(), Client::new("sftp")) else { return };
    let id = c.trusted(2222, json!({ "protocol": "sftp" }));
    round_trip(&c, &id, true, true);
    // Transfers are channels of the connection that is already there.
    let n = || text(base().unwrap().join("sftp.log")).matches("connection").count();
    let before = n();
    put(&c.dir, &[("x/1", "1"), ("x/2", "2"), ("x/3", "3")]);
    c.done("upload", vec![item(c.dir.join("x"), "dir")], "/", "replace");
    assert!(n() <= before + 1, "{} new connections", n() - before);
}

/// A connection that is already there must not outlive the trust it was made with.
#[test]
fn a_changed_server_is_met_anew() {
    let (_s, Some(c)) = (usual(), Client::new("sftp-anew")) else { return };
    let id = c.trusted(2222, json!({ "protocol": "sftp" }));
    c.open(&id);
    c.ok("site_trust", json!({ "id": id, "fingerprint": "00" }));
    assert_eq!(c.err("connect", json!({ "tab": 2, "id": id })).kind, "hostkey-changed");
}

/// A SOCKS5 proxy that is the only one to know where "files.example" is, and lets nothing else through.
fn socks() -> u16 {
    use std::io::{Read, Write, copy};
    use std::net::{TcpListener, TcpStream};
    let l = TcpListener::bind("127.0.0.1:0").unwrap();
    let port = l.local_addr().unwrap().port();
    let serve = |mut a: TcpStream| -> std::io::Result<()> {
        let mut b = [0u8; 256];
        a.read_exact(&mut b[..3])?;
        a.write_all(&[5, 0])?;
        a.read_exact(&mut b[..5])?;
        if b[3] != 3 {
            return a.write_all(&[5, 2, 0, 1, 0, 0, 0, 0, 0, 0]);
        }
        let n = b[4] as usize;
        a.read_exact(&mut b[..n + 2])?;
        if &b[..n] != b"files.example" {
            return a.write_all(&[5, 2, 0, 1, 0, 0, 0, 0, 0, 0]);
        }
        let mut s = TcpStream::connect(("127.0.0.1", u16::from_be_bytes([b[n], b[n + 1]])))?;
        a.write_all(&[5, 0, 0, 1, 0, 0, 0, 0, 0, 0])?;
        let (mut a2, mut s2) = (a.try_clone()?, s.try_clone()?);
        std::thread::spawn(move || {
            let _ = copy(&mut a2, &mut s2);
            let _ = s2.shutdown(std::net::Shutdown::Write);
        });
        copy(&mut s, &mut a)?;
        a.shutdown(std::net::Shutdown::Write)
    };
    std::thread::spawn(move || l.incoming().flatten().for_each(|a| drop(std::thread::spawn(move || serve(a)))));
    port
}
#[test]
fn through_a_proxy() {
    if base().is_none() {
        return;
    }
    // Active mode is asked for and must be left aside: nobody can connect back through a proxy.
    let proxy = json!({ "kind": "socks5", "host": "127.0.0.1", "port": socks(), "user": "" });
    let _s = own(json!({ "activeMode": true, "proxy": proxy }));
    let c = Client::new("proxy").unwrap();
    round_trip(&c, &c.site(2121, json!({ "host": "files.example" })), false, true);
    let c = Client::new("proxy-sftp").unwrap();
    round_trip(&c, &c.trusted(2222, json!({ "host": "files.example", "protocol": "sftp" })), true, true);
}

#[test]
fn sftp_sign_in() {
    let (_s, Some(c)) = (usual(), Client::new("sftp-auth")) else { return };
    let print = {
        let id = c.trusted(2222, json!({ "protocol": "sftp" }));
        c.ok("sites", Value::Null).as_array().unwrap().iter().find(|s| s["id"] == id).unwrap()["pin"].clone()
    };
    let with = |more: Value, password: &str| {
        let mut s = json!({ "host": "127.0.0.1", "port": 2222, "protocol": "sftp", "pin": print });
        s.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
        let id = c.ok("site_save", json!({ "site": s, "password": password }))["id"].clone();
        c.call("connect", json!({ "tab": 1, "id": id }))
    };
    assert_eq!(with(json!({ "user": "demo" }), "wrong").unwrap_err().kind, "login");
    let key = |n: &str| json!({ "user": "key", "auth": "key", "key": base().unwrap().join(n) });
    for (file, pass) in [("id_ed", ""), ("id_rsa", ""), ("id.ppk", ""), ("id_ed_locked", "secret"), ("id_locked.ppk", "secret")] {
        with(key(file), pass).unwrap_or_else(|e| panic!("{file}: {e:?}"));
    }
    for (file, pass) in [("id_ed_locked", ""), ("id_ed_locked", "no"), ("id_locked.ppk", ""), ("id_locked.ppk", "no")] {
        assert_eq!(with(key(file), pass).unwrap_err().kind, "password", "{file} {pass}");
    }
    // The one-time code is asked of the person; the password before it is not.
    let (app, events) = (c.app.clone(), c.events.clone());
    let person = std::thread::spawn(move || {
        for _ in 0..200 {
            ms(50);
            let q = events.lock().unwrap().iter().find(|(n, _)| n == "question").map(|(_, v)| v.clone());
            if let Some(q) = q {
                app.run("answers", json!({ "id": q["id"], "answers": ["123456"] }), 0).unwrap();
                return q;
            }
        }
        panic!("no question");
    });
    with(json!({ "user": "code" }), "demo").unwrap();
    let q = person.join().unwrap();
    assert_eq!((q["prompts"][0]["text"].as_str(), q["prompts"][0]["shown"].as_bool()), (Some("Code: "), Some(true)));
}

#[test]
fn failures_are_clear() {
    let (_s, Some(c)) = (usual(), Client::new("failures")) else { return };
    let kind = |port, more: Value| {
        let id = c.site(port, more);
        let e = c.err("connect", json!({ "tab": 1, "id": id }));
        (e.kind, e.message.to_string())
    };
    assert_eq!(kind(2121, json!({ "user": "nobody" })).0, "login");
    let (k, m) = kind(2121, json!({ "security": "require" }));
    assert!(k == "error" && m.contains("encryption"), "{m}");
    let (k, m) = kind(2199, json!({}));
    assert!(k == "error" && m.contains("does not accept connections"), "{m}");
    c.open(&c.site(2121, json!({})));
    c.err("remote_list", json!({ "tab": 1, "path": "/no such" }));
    c.err("remote_mkdir", json!({ "tab": 1, "dir": "/", "name": "a\r\nDELE x" }));
    c.err("remote_command", json!({ "tab": 1, "path": "PASV" }));
    c.ok("remote_command", json!({ "tab": 1, "path": "SYST" }));
}

/// The password never goes out in the clear without a yes, and a server that used to encrypt is suspicious.
#[test]
fn no_silent_loss_of_encryption() {
    let (_s, Some(c)) = (usual(), Client::new("downgrade")) else { return };
    let id = c.site(2121, json!({ "plainOk": false }));
    let sent = || c.events.lock().unwrap().iter().filter(|(n, _)| n == "log").any(|(_, v)| v.to_string().contains("PASS"));
    assert_eq!(c.err("connect", json!({ "tab": 1, "id": id })).kind, "insecure");
    ms(200);
    assert!(!sent());
    c.app.sites.change(&id, |s| s.encrypted = true).unwrap();
    assert_eq!(c.err("connect", json!({ "tab": 1, "id": id })).kind, "downgrade");
    ms(200);
    assert!(!sent());
    c.ok("site_allow_plain", json!({ "id": id }));
    c.open(&id);
    // Anonymous sign-in has nothing to give away.
    c.open(&c.site(2121, json!({ "plainOk": false, "auth": "anonymous", "user": "" })));
}

/// A folder over an existing one: only files of the same names change, everything else stays.
#[test]
fn folders_are_merged() {
    let (_s, Some(c)) = (usual(), Client::new("merge")) else { return };
    let (site, srv) = (c.dir.join("site"), base().unwrap().join("srv-slow/site"));
    put(&site, &[("index.html", "new!"), ("css/a.css", "new!"), ("css/same.css", "same"), ("fresh.txt", "new!")]);
    let theirs = [("index.html", "old"), ("keep.txt", "keep"), ("css/a.css", "old"), ("css/same.css", "same"), ("css/b.css", "keep"), ("img/x.png", "keep")];
    put(&srv, &theirs);
    // The same file has the same time there.
    let t = fs::metadata(srv.join("css/same.css")).unwrap().modified().unwrap();
    fs::File::options().write(true).open(site.join("css/same.css")).unwrap().set_modified(t).unwrap();
    c.open(&c.site(2125, json!({})));

    // New files go at once; the taken names wait for one answer.
    let id = c.send("upload", vec![item(&site, "dir")], "/", Value::Null);
    let b = c.until(id, "the question", |b| b["state"] == "asking" && b["question"]["scanning"] == false);
    let q = &b["question"];
    assert_eq!((q["count"].as_u64(), q["changed"].as_u64(), q["same"].as_u64()), (Some(3), Some(2), Some(1)), "{b}");
    assert_eq!((text(srv.join("fresh.txt")), text(srv.join("index.html"))), ("new!".into(), "old".into()));
    c.ok("batch_answer", json!({ "id": id, "action": "changed" }));
    let b = c.wait(id);
    assert_eq!((b["state"].as_str(), b["filesDone"].as_u64(), b["skipped"].as_u64()), (Some("done"), Some(3), Some(1)), "{b}");
    let read = |n: &str| text(srv.join(n));
    assert_eq!([read("index.html"), read("css/a.css"), read("fresh.txt")], ["new!", "new!", "new!"]);
    assert_eq!([read("keep.txt"), read("css/b.css"), read("img/x.png")], ["keep", "keep", "keep"]);

    // And the other way round.
    let here = c.dir.join("in");
    put(&here, &[("site/index.html", "mine"), ("site/own.txt", "mine")]);
    c.done("download", vec![item("/site", "dir")], &here, "replace");
    assert_eq!([text(here.join("site/index.html")), text(here.join("site/own.txt")), text(here.join("site/img/x.png"))], ["new!", "mine", "keep"]);
}

#[test]
fn every_file_can_be_decided_on_its_own() {
    let (_s, Some(c)) = (usual(), Client::new("each")) else { return };
    let srv = base().unwrap().join("srv-slow/each");
    let src = c.dir.join("each");
    put(&src, &[("1", "new"), ("2", "new"), ("3", "new"), ("4.txt", "new")]);
    put(&srv, &[("1", "oldest"), ("2", "oldest"), ("3", "oldest"), ("4.txt", "oldest")]);
    c.open(&c.site(2125, json!({})));
    let id = c.send("upload", vec![item(&src, "dir")], "/", Value::Null);
    for (left, action) in [(4, "replace"), (3, "skip"), (2, "replace"), (1, "rename")] {
        let b = c.until(id, "a question", |b| b["question"]["count"] == left && b["question"]["scanning"] == false);
        c.ok("batch_answer", json!({ "id": id, "action": action, "file": b["question"]["file"]["id"] }));
    }
    assert_eq!(c.wait(id)["state"], "done");
    let now = |n: &str| text(srv.join(n));
    let mut three = [now("1"), now("2"), now("3")];
    three.sort();
    assert_eq!((now("4.txt"), now("4 (2).txt")), ("oldest".into(), "new".into()), "{:?}", fs::read_dir(&srv).unwrap().collect::<Vec<_>>());
    assert_eq!(three, ["new", "new", "oldest"]);
}

#[test]
fn newer_size_and_single_names() {
    let (_s, Some(c)) = (usual(), Client::new("newer")) else { return };
    let srv = base().unwrap().join("srv-plain/newer");
    let src = c.dir.join("newer");
    let fill = || {
        put(&src, &[("old", "123"), ("new", "123"), ("size", "1")]);
        put(&srv, &[("old", "abc"), ("new", "abc"), ("size", "abc")]);
        age(&src.join("old"), 10);
        age(&src.join("size"), 10);
        age(&srv.join("new"), 5);
    };
    c.open(&c.site(2121, json!({})));
    for (action, expected) in [("newer", ["abc", "123", "abc"]), ("size", ["abc", "abc", "1"]), ("changed", ["abc", "123", "1"]), ("skip", ["abc"; 3]), ("replace", ["123", "123", "1"])] {
        fill();
        c.done("upload", vec![item(&src, "dir")], "/", action);
        assert_eq!([text(srv.join("old")), text(srv.join("new")), text(srv.join("size"))], expected, "{action}");
    }
    let b = c.done("upload", vec![item(src.join("old"), "file")], "/newer", "rename");
    assert_eq!(b["landed"][0], "old (2)");
}

/// Stopping an upload must not take the server's own files away, and it can go on later.
#[test]
fn stopping_an_upload_keeps_the_old_files() {
    let (_s, Some(c)) = (usual(), Client::new("stop")) else { return };
    let src = c.dir.join("stop");
    let srv = base().unwrap().join("srv-slow/stop");
    fs::create_dir_all(&src).unwrap();
    fs::create_dir_all(&srv).unwrap();
    for i in 0..5 {
        fs::write(src.join(format!("f{i}.bin")), noise(3_000_000 + i)).unwrap();
        fs::write(srv.join(format!("f{i}.bin")), b"old").unwrap();
    }
    fs::write(src.join("fresh.bin"), noise(3_000_000)).unwrap();
    c.open(&c.site(2125, json!({})));
    let id = c.send("upload", vec![item(&src, "dir")], "/", json!("replace"));
    c.until(id, "bytes", |b| b["bytesDone"].as_u64() > Some(600_000));
    c.ok("batch_pause", json!({ "id": id }));
    let b = c.until(id, "the pause", |b| b["state"] == "paused");
    // Each file is still the old one or already the new one, never a part of it.
    for i in 0..5 {
        let there = fs::read(srv.join(format!("f{i}.bin"))).unwrap();
        assert!(there == b"old" || there == fs::read(src.join(format!("f{i}.bin"))).unwrap(), "f{i}: {} bytes", there.len());
    }
    let was = b["bytesDone"].as_u64().unwrap();
    assert!(was > 0);
    c.ok("batch_resume", json!({ "id": id }));
    let b = c.wait(id);
    assert_eq!((b["state"].as_str(), b["filesDone"].as_u64()), (Some("done"), Some(6)), "{b}");
    same_tree(&src, &srv);

    // Taking it off the list clears away unfinished new files, and only those.
    for i in 0..5 {
        fs::write(srv.join(format!("f{i}.bin")), b"old").unwrap();
    }
    fs::remove_file(srv.join("fresh.bin")).unwrap();
    // large enough to be caught on its way
    fs::write(src.join("fresh.bin"), vec![7; 60_000_000]).unwrap();
    let id = c.send("upload", vec![item(&src, "dir")], "/", json!("replace"));
    let size = || fs::metadata(srv.join("fresh.bin")).map(|m| m.len()).ok();
    // Windows tells the size of an open file only once it is closed, so its being there has to do.
    let b = c.until(id, "a piece of the new file", |_| size().is_some());
    assert!(b["filesDone"].as_u64() < Some(6), "it arrived before it could be stopped");
    c.ok("batch_remove", json!({ "id": id }));
    ms(900);
    assert_eq!(c.batch(id), Value::Null);
    let left = (0..5).filter(|i| srv.join(format!("f{i}.bin")).exists()).count();
    assert_eq!(left, 5, "files left on the server");
    // the piece is cleared in the background
    let from = Instant::now();
    while size().is_some() {
        assert!(from.elapsed() < Duration::from_secs(15), "a piece was left behind: {:?}", size());
        ms(50);
    }
}

#[test]
fn downloads_go_on_where_they_stopped() {
    let (_s, Some(c)) = (usual(), Client::new("resume")) else { return };
    let srv = base().unwrap().join("srv-slow");
    let here = c.dir.join("in");
    fs::create_dir_all(&here).unwrap();
    let data = noise(5_000_000);
    fs::write(srv.join("долгий.bin"), &data).unwrap();
    fs::write(here.join("долгий.bin"), b"mine").unwrap();
    c.open(&c.site(2125, json!({})));
    let mut it = item("/долгий.bin", "file");
    it["size"] = json!(data.len());
    let id = c.send("download", vec![it.clone()], &here, json!("replace"));
    c.until(id, "bytes", |b| b["bytesDone"].as_u64() > Some(1_000_000));
    c.ok("batch_pause", json!({ "id": id }));
    c.until(id, "the pause", |b| b["state"] == "paused");
    assert_eq!(text(here.join("долгий.bin")), "mine");
    let part = here.join(format!("долгий.bin{}", local::PART));
    let have = fs::metadata(&part).unwrap().len();
    assert!(have >= 1_000_000);

    // The program ends and starts again.
    c.app.queue.close();
    let c = Client::at(c.dir.clone());
    let b = c.batch(id);
    assert_eq!(b["state"], "paused", "{b}");
    c.app.sites.typed(b["site"].as_str().unwrap(), Some("demo"));
    c.ok("batch_resume", json!({ "id": id }));
    let b = c.until(id, "a start", |b| b["bytesDone"].as_u64() >= Some(have));
    assert!(b["bytesDone"].as_u64() >= Some(have), "{b}");
    assert_eq!(c.wait(id)["state"], "done");
    assert!(fs::read(here.join("долгий.bin")).unwrap() == data);
    assert!(!part.exists());

    // Off the list: no piece stays, the finished file does.
    let site = b["site"].as_str().unwrap();
    c.open(site);
    let id = c.send("download", vec![it], &here, json!("replace"));
    c.until(id, "bytes", |b| b["bytesDone"].as_u64() > Some(300_000));
    c.ok("batch_remove", json!({ "id": id }));
    ms(600);
    assert_eq!(fs::read_dir(&here).unwrap().count(), 1);
    assert!(fs::read(here.join("долгий.bin")).unwrap() == data);
}

/// "Resume" for a file that was cut off by something else.
#[test]
fn cut_files_are_completed() {
    let (_s, Some(c)) = (usual(), Client::new("append")) else { return };
    let data = noise(900_000);
    let id = c.trusted(2222, json!({ "protocol": "sftp" }));
    for (site, srv) in [(c.site(2121, json!({})), "srv-plain"), (id, "srv-sftp")] {
        let srv = base().unwrap().join(srv);
        fs::write(srv.join("cut.bin"), &data[..400_000]).unwrap();
        fs::write(c.dir.join("cut.bin"), &data).unwrap();
        c.open(&site);
        let b = c.done("upload", vec![item(c.dir.join("cut.bin"), "file")], "/", "resume");
        assert_eq!(b["bytesTotal"], 900_000);
        assert!(fs::read(srv.join("cut.bin")).unwrap() == data);
        fs::write(c.dir.join("cut.bin"), &data[..123_457]).unwrap();
        let mut it = item("/cut.bin", "file");
        it["size"] = json!(data.len());
        c.done("download", vec![it], &c.dir, "resume");
        assert!(fs::read(c.dir.join("cut.bin")).unwrap() == data);
    }
}

#[test]
fn limits_filters_and_safe_upload() {
    let Some(c) = Client::new("settings") else { return };
    let srv = base().unwrap().join("srv-plain/set");
    let src = c.dir.join("set");
    put(&src, &[("a.txt", "a"), ("b.bak", "b"), ("node_modules/x", "x"), ("sub/c.txt", "c")]);
    put(&srv, &[("a.txt", "old")]);
    {
        let _own = own(json!({ "skipLocal": ["*.bak", "node_modules/"], "safeUpload": true }));
        c.open(&c.site(2121, json!({})));
        c.done("upload", vec![item(&src, "dir")], "/", "replace");
        assert_eq!(c.names("/set"), ["a.txt", "sub"]);
        assert_eq!(text(srv.join("a.txt")), "a");
    }
    let _own = own(json!({ "upLimit": 400_000 }));
    fs::write(c.dir.join("paced.bin"), noise(800_000)).unwrap();
    let from = Instant::now();
    c.done("upload", vec![item(c.dir.join("paced.bin"), "file")], "/", "replace");
    let took = from.elapsed().as_secs_f64();
    assert!((1.6..3.5).contains(&took), "{took}");
}

#[test]
fn files_open_for_editing() {
    let (_s, Some(c)) = (usual(), Client::new("edit")) else { return };
    let srv = base().unwrap().join("srv-plain");
    fs::write(srv.join("edit.txt"), "one").unwrap();
    c.open(&c.site(2121, json!({})));
    let e = c.ok("edit_open", json!({ "tab": 1, "item": item("/edit.txt", "file") }));
    let copy = PathBuf::from(e["local"].as_str().unwrap());
    assert_eq!(text(&copy), "one");
    ms(50);
    fs::write(&copy, "two!").unwrap();
    let from = Instant::now();
    while !c.events.lock().unwrap().iter().any(|(n, _)| n == "edited") {
        assert!(from.elapsed() < Duration::from_secs(5));
        ms(50);
    }
    let id = c.ok("edit_send", json!({ "id": e["id"] })).as_u64().unwrap();
    assert_eq!(c.wait(id)["state"], "done");
    assert_eq!(text(srv.join("edit.txt")), "two!");
    c.ok("edit_sent", json!({ "site": e["site"], "path": "/edit.txt" }));
    // Someone else changes it on the server: ours does not go over it unasked.
    fs::write(srv.join("edit.txt"), "theirs").unwrap();
    assert_eq!(c.err("edit_send", json!({ "id": e["id"] })).kind, "changed");
    c.ok("edit_close", json!({ "id": e["id"] }));
    assert!(!copy.exists());
}

#[test]
fn unreachable_server_pauses_the_queue() {
    let Some(c) = Client::new("lost") else { return };
    let _own = own(json!({ "retries": 1, "retryDelay": 0 }));
    let id = c.site(2121, json!({}));
    c.open(&id);
    put(&c.dir, &[("lost/a", "a"), ("lost/b", "b")]);
    let batch = {
        let a = json!({ "tab": 1, "direction": "upload", "items": [item(c.dir.join("lost"), "dir")], "dest": "/", "action": "replace", "hold": true });
        c.ok("enqueue", a).as_u64().unwrap()
    };
    let b = c.until(batch, "files", |b| b["filesTotal"] == 2 && b["scanning"] == false);
    assert_eq!(b["state"], "paused");
    c.app.sites.change(&id, |s| s.port = 2199).unwrap();
    c.ok("disconnect", json!({ "tab": 1 }));
    c.ok("batch_resume", json!({ "id": batch }));
    let b = c.until(batch, "a reason", |b| !b["note"].is_null());
    assert_eq!((b["state"].as_str(), b["errorCount"].as_u64()), (Some("paused"), Some(0)), "{b}");
    c.app.sites.change(&id, |s| s.port = 2121).unwrap();
    c.ok("batch_resume", json!({ "id": batch }));
    assert_eq!(c.wait(batch)["state"], "done");
}

#[test]
fn a_replaced_file_keeps_its_rights() {
    let (_s, Some(c)) = (usual(), Client::new("keep-rights")) else { return };
    put(&base().unwrap().join("srv-sftp/keep"), &[("run.sh", "old")]);
    let id = c.trusted(2222, json!({ "protocol": "sftp" }));
    c.open(&id);
    let had = c.entry("/keep", "run.sh")["perms"].as_u64().expect("its rights");
    fs::write(c.dir.join("run.sh"), "new one").unwrap();
    fs::write(c.dir.join("fresh.sh"), "fresh").unwrap();
    c.done("upload", vec![item(c.dir.join("run.sh"), "file"), item(c.dir.join("fresh.sh"), "file")], "/keep", "replace");
    // The log comes in batches, a moment after the files are done.
    let from = Instant::now();
    let log = loop {
        let log: Vec<String> = c.events.lock().unwrap().iter().filter(|(n, _)| n == "log")
            .flat_map(|(_, v)| v.as_array().unwrap().clone()).filter_map(|l| l["text"].as_str().map(String::from)).collect();
        if log.iter().any(|l| l.ends_with(" /keep/run.sh")) && log.iter().any(|l| l == "put /keep/fresh.sh") {
            break log;
        }
        assert!(from.elapsed() < Duration::from_secs(5), "{log:#?}");
        ms(20);
    };
    let at = |what: String| log.iter().position(|l| *l == what).unwrap_or_else(|| panic!("no {what:?} in {log:#?}"));
    let part = log.iter().find_map(|l| l.strip_prefix("put /keep/run.sh.")).unwrap();
    assert_eq!(part.len(), 8 + local::PART.len(), "{part}");
    let part = format!("/keep/run.sh.{part}");
    assert!(at(format!("put {part}")) < at(format!("chmod {had:03o} {part}")));
    assert!(at(format!("chmod {had:03o} {part}")) < at(format!("mv {part} /keep/run.sh")));
    // Nothing is there to protect for a new file.
    at("put /keep/fresh.sh".into());

    // What others may not read is created that way, and never over something that is there.
    let mut r = remote::connect(&c.app.links.get(&id).unwrap(), Arc::new(|_| ()), &|_| ()).unwrap();
    r.create("/keep/secret", 0o600).unwrap();
    assert!(r.create("/keep/secret", 0o600).is_err(), "it was there already");
    ["/keep/secret", "/keep/fresh.sh"].map(|p| r.delete(p).unwrap());
    r.quit();
}

#[test]
fn rights() {
    let (_s, Some(c)) = (usual(), Client::new("rights")) else { return };
    let id = c.trusted(2222, json!({ "protocol": "sftp" }));
    put(&base().unwrap().join("srv-sftp/rights"), &[("a", "a"), ("d/b", "b")]);
    c.open(&id);
    // Windows keeps only the write bit.
    c.ok("remote_chmod", json!({ "tab": 1, "items": [item("/rights", "dir")], "mode": 0o444, "inside": "files" }));
    assert_eq!(c.entry("/rights/d", "b")["perms"].as_u64().unwrap() & 0o222, 0);
    c.ok("remote_chmod", json!({ "tab": 1, "items": [item("/rights", "dir")], "mode": 0o644, "inside": "files" }));
    assert_eq!(c.entry("/rights/d", "b")["perms"].as_u64().unwrap() & 0o200, 0o200);
}

#[test]
fn servers_come_from_filezilla_and_go_back() {
    let dir = std::env::temp_dir().join(format!("flux-ftp-import-{}", std::process::id()));
    let c = Client::at(dir.clone());
    let file = dir.join("in.xml");
    fs::write(&file, "<FileZilla3><Servers><Folder>Work<Server><Host>h</Host><Protocol>1</Protocol><User>u</User><Logontype>2</Logontype><Name>N</Name></Server></Folder></Servers></FileZilla3>").unwrap();
    let r = c.ok("filezilla_import", json!({ "path": file }));
    assert_eq!((r["found"].as_u64(), r["added"].as_u64()), (Some(1), Some(1)));
    assert_eq!(c.ok("filezilla_import", json!({ "path": file }))["added"], 0);
    let s = &c.ok("sites", Value::Null)[0];
    assert_eq!((s["folder"].as_str(), s["port"].as_u64(), s["auth"].as_str()), (Some("Work"), Some(22), Some("ask")));
    c.ok("filezilla_export", json!({ "path": dir.join("out.xml"), "passwords": false }));
    assert!(text(dir.join("out.xml")).contains("<Name>N</Name>"));
    c.app.queue.close();
    fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn unique_names() {
    assert_eq!(queue::unique("a.txt", |_| false), "a.txt");
    assert_eq!(queue::unique("a.txt", |n| n == "a.txt" || n == "a (2).txt"), "a (3).txt");
    assert_eq!(queue::unique(".env", |n| n == ".env"), ".env (2)");
}
