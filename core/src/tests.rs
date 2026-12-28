//! Проверка на живом сервере: `tools/ftp-test/run.sh`. Без него тесты пропускаются.

use crate::engine::{Direction, Item, Policy, Session, unique};
use crate::ftp::{FtpError, Security, Target};
use crate::listing::Kind;
use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

type Events = Arc<Mutex<Value>>;

fn base() -> Option<PathBuf> {
    std::env::var_os("FLUXFTP_FTP_TEST").map(PathBuf::from)
}
fn target(port: u16, security: Security) -> Target {
    Target {
        host: "127.0.0.1".into(),
        port,
        user: "demo".into(),
        password: "demo".into(),
        security,
        pin: None,
    }
}
fn open(t: Target) -> Result<(Arc<Session>, bool, Events), FtpError> {
    let last: Events = Arc::default();
    let sink = last.clone();
    let emit = Arc::new(move |name: &str, v: Value| {
        if name == "transfers" {
            *sink.lock().unwrap() = v;
        }
    });
    let log = Arc::new(|l: crate::ftp::LogLine| {
        if std::env::var_os("FLUXFTP_TRACE").is_some() {
            eprintln!("{:5} {}", l.dir, l.text);
        }
    });
    let (s, home, enc) = Session::open(t, 3, emit, log)?;
    assert_eq!(home, "/");
    Ok((s, enc, last))
}
fn wait(ev: &Events, id: u64) -> Value {
    let start = Instant::now();
    loop {
        let v = ev.lock().unwrap().clone();
        if let Some(b) = v.as_array().and_then(|a| a.iter().find(|b| b["id"] == id))
            && b["settled"] == true
        {
            return b.clone();
        }
        assert!(start.elapsed() < Duration::from_secs(30), "передача зависла: {v}");
        std::thread::sleep(Duration::from_millis(20));
    }
}
fn item(path: impl AsRef<Path>, kind: Kind, size: Option<u64>) -> Item {
    let p = path.as_ref().to_string_lossy().into_owned();
    let name = p.rsplit(['/', '\\']).next().unwrap().to_string();
    Item { path: p, name, kind, size, modified: Some(1_700_000_000_000) }
}
fn noise(n: usize) -> Vec<u8> {
    let mut x = 0x2545_F491_4F6C_DD1Du64;
    (0..n).map(|_| { x ^= x << 13; x ^= x >> 7; x ^= x << 17; x as u8 }).collect()
}
fn same_tree(a: &Path, b: &Path) {
    let mut names: Vec<_> = fs::read_dir(a).unwrap().map(|e| e.unwrap().file_name()).collect();
    let mut other: Vec<_> = fs::read_dir(b).unwrap().map(|e| e.unwrap().file_name()).collect();
    names.sort();
    other.sort();
    assert_eq!(names, other);
    for n in names {
        let (x, y) = (a.join(&n), b.join(&n));
        if x.is_dir() { same_tree(&x, &y) } else { assert!(fs::read(&x).unwrap() == fs::read(&y).unwrap(), "{x:?}") }
    }
}

/// Туда и обратно: дерево папок, кириллица, пробелы, пустые и большие файлы.
fn round_trip(tag: &str, t: Target, encrypted: bool) {
    let Some(base) = base() else { return };
    let dir = base.join(format!("local-{tag}"));
    let _ = fs::remove_dir_all(&dir);
    let src = dir.join("Мои файлы");
    fs::create_dir_all(src.join("вложенная папка/глубже")).unwrap();
    fs::create_dir_all(src.join("пустая")).unwrap();
    fs::write(src.join("большой.bin"), noise(6_000_000)).unwrap();
    fs::write(src.join("пустой.txt"), b"").unwrap();
    for i in 0..40 {
        fs::write(src.join(format!("вложенная папка/глубже/файл {i}.txt")), noise(i * 700)).unwrap();
    }
    let (s, enc, ev) = open(t).unwrap();
    assert_eq!(enc, encrypted);
    if s.list("/").unwrap().iter().any(|e| e.name == "Мои файлы") {
        s.delete(&[item("/Мои файлы", Kind::Dir, None)]).unwrap();
    }
    let id = s.enqueue(Direction::Upload, vec![item(&src, Kind::Dir, None)], "/".into(), Policy::Replace);
    let b = wait(&ev, id);
    assert_eq!((b["state"].as_str(), b["filesDone"].as_u64()), (Some("done"), Some(42)), "{b}");
    assert_eq!(b["bytesDone"], b["bytesTotal"]);

    let back = dir.join("back");
    fs::create_dir_all(&back).unwrap();
    let id = s.enqueue(Direction::Download, vec![item("/Мои файлы", Kind::Dir, None)], back.to_string_lossy().into(), Policy::Replace);
    let b = wait(&ev, id);
    assert_eq!(b["state"], "done", "{b}");
    same_tree(&src, &back.join("Мои файлы"));

    // Переименование, удаление, папки.
    s.with(|f| f.mkdir("/Мои файлы/новая")).unwrap();
    s.with(|f| f.rename("/Мои файлы/новая", "/Мои файлы/другая")).unwrap();
    assert!(s.list("/Мои файлы").unwrap().iter().any(|e| e.name == "другая" && e.kind == Kind::Dir));
    s.delete(&[item("/Мои файлы", Kind::Dir, None)]).unwrap();
    assert!(!s.list("/").unwrap().iter().any(|e| e.name == "Мои файлы"));
    s.close();
}

#[test]
fn plain() {
    round_trip("plain", target(2121, Security::Auto), false);
}
#[test]
fn legacy_cp1251() {
    round_trip("legacy", target(2123, Security::Auto), false);
}
#[test]
fn one_connection_only() {
    round_trip("limit", target(2124, Security::Plain), false);
}

fn pinned(port: u16, security: Security) -> Target {
    let mut t = target(port, security);
    match open(t.clone()) {
        Err(FtpError::Cert { fingerprint, changed: false }) => t.pin = Some(fingerprint),
        Err(e) => panic!("ожидали вопрос о сертификате, получили {e}"),
        Ok(_) => panic!("самоподписанный сертификат принят без вопроса"),
    }
    let wrong = Target { pin: Some("00".into()), ..t.clone() };
    assert!(matches!(open(wrong), Err(FtpError::Cert { changed: true, .. })));
    t
}
#[test]
fn explicit_tls() {
    if base().is_some() {
        round_trip("tls", pinned(2122, Security::Require), true);
    }
}
#[test]
fn implicit_tls() {
    if base().is_some() {
        round_trip("implicit", pinned(2126, Security::Implicit), true);
    }
}

#[test]
fn failures_are_clear() {
    if base().is_none() { return }
    let bad = Target { password: "нет".into(), ..target(2121, Security::Auto) };
    assert!(matches!(open(bad), Err(FtpError::Login(_))));
    assert!(matches!(open(target(2121, Security::Require)), Err(FtpError::Other(m)) if m.contains("шифрование")));
    assert!(matches!(open(target(2199, Security::Auto)), Err(FtpError::Io(_))));
    let (s, _, _) = open(target(2121, Security::Auto)).unwrap();
    assert!(matches!(s.list("/нет такой"), Err(FtpError::Reply(550, _))));
    assert!(s.with(|f| f.mkdir("/a\r\nDELE x")).is_err());
}

#[test]
fn policies_and_cancel() {
    let Some(base) = base() else { return };
    let dir = base.join("local-policy");
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(dir.join("in")).unwrap();
    let f = dir.join("политика.txt");
    let (s, _, ev) = open(target(2125, Security::Auto)).unwrap();
    let _ = s.delete(&[item("/политика.txt", Kind::File, None)]);
    let _ = s.delete(&[item("/политика (2).txt", Kind::File, None)]);
    let up = |text: &str, p| {
        fs::write(&f, text).unwrap();
        wait(&ev, s.enqueue(Direction::Upload, vec![item(&f, Kind::File, None)], "/".into(), p))
    };
    let read = |name: &str| fs::read_to_string(base.join("srv-slow").join(name)).unwrap();
    up("один", Policy::Replace);
    assert_eq!(s.conflicts(Direction::Upload, "/", &["политика.txt".into(), "x".into()]).unwrap(), ["политика.txt"]);
    assert_eq!(up("два", Policy::Skip)["filesTotal"], 0);
    assert_eq!(read("политика.txt"), "один");
    assert_eq!(up("три", Policy::Rename)["landed"][0], "политика (2).txt");
    assert_eq!((read("политика.txt"), read("политика (2).txt")), ("один".into(), "три".into()));
    up("четыре", Policy::Replace);
    assert_eq!(read("политика.txt"), "четыре");

    // Отмена посреди медленной загрузки не оставляет обрывков.
    fs::write(base.join("srv-slow/долгий.bin"), noise(20_000_000)).unwrap();
    let id = s.enqueue(Direction::Download, vec![item("/долгий.bin", Kind::File, Some(20_000_000))], dir.join("in").to_string_lossy().into(), Policy::Replace);
    std::thread::sleep(Duration::from_millis(900));
    s.cancel(id);
    let b = wait(&ev, id);
    assert_eq!(b["state"], "cancelled");
    std::thread::sleep(Duration::from_millis(200));
    assert_eq!(fs::read_dir(dir.join("in")).unwrap().count(), 0);
    // После отмены сеанс жив.
    s.list("/").unwrap();
}

#[test]
fn unique_names() {
    assert_eq!(unique("a.txt", |_| false), "a.txt");
    assert_eq!(unique("a.txt", |n| n == "a.txt" || n == "a (2).txt"), "a (3).txt");
    assert_eq!(unique(".env", |n| n == ".env"), ".env (2)");
}
