//! Server lists in FileZilla's format (sitemanager.xml), read and written.

use crate::msg;
use crate::msg::Msg;
use crate::remote::{Auth, Mode, Protocol, Security, clean_host};
use crate::sites::{Bookmark, Site};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use roxmltree::{Document, Node};
use std::path::{Path, PathBuf};

const COLORS: [&str; 8] = ["", "red", "green", "blue", "yellow", "cyan", "violet", "orange"];

/// Where FileZilla keeps its list on this computer.
pub fn own_file() -> Option<PathBuf> {
    let p = PathBuf::from(std::env::var_os("APPDATA")?).join("FileZilla").join("sitemanager.xml");
    p.exists().then_some(p)
}

pub struct Found {
    pub sites: Vec<(Site, Option<String>)>,
    /// Passwords behind FileZilla's master password, which only FileZilla can read.
    pub locked: usize,
}

fn text<'a>(n: Node<'a, '_>, tag: &str) -> &'a str {
    n.children().find(|c| c.has_tag_name(tag)).and_then(|c| c.text()).unwrap_or("").trim()
}

pub fn read(xml: &str) -> Result<Found, Msg> {
    let doc = Document::parse(xml).map_err(|_| msg!("This is not a FileZilla server list"))?;
    let servers = doc.descendants().find(|n| n.has_tag_name("Servers"));
    let servers = servers.ok_or_else(|| msg!("This is not a FileZilla server list"))?;
    let mut found = Found { sites: vec![], locked: 0 };
    walk(servers, "", &mut found);
    Ok(found)
}

fn walk(node: Node, folder: &str, found: &mut Found) {
    for n in node.children().filter(Node::is_element) {
        if n.has_tag_name("Folder") {
            let name = own_text(n);
            let path = if folder.is_empty() { name.to_string() } else { format!("{folder}/{name}") };
            walk(n, &path, found);
        } else if n.has_tag_name("Server") && !text(n, "Host").is_empty() {
            server(n, folder, found);
        }
    }
}

/// The text right inside an element: the name of a folder, and of a server in the lists of old versions.
fn own_text<'a>(n: Node<'a, '_>) -> &'a str {
    n.children().filter(Node::is_text).filter_map(|t| t.text()).map(str::trim).find(|t| !t.is_empty()).unwrap_or("")
}

fn server(n: Node, folder: &str, found: &mut Found) {
    let (protocol, security) = match text(n, "Protocol") {
        "1" => (Protocol::Sftp, Security::Auto),
        "3" => (Protocol::Ftp, Security::Implicit),
        "4" => (Protocol::Ftp, Security::Require),
        "6" => (Protocol::Ftp, Security::Plain),
        "0" | "" => (Protocol::Ftp, Security::Auto),
        // Cloud storages and other things we do not speak.
        _ => return,
    };
    let auth = match text(n, "Logontype") {
        "0" => Auth::Anonymous,
        "2" | "3" => Auth::Ask,
        "5" => Auth::Key,
        _ => Auth::Password,
    };
    let pass = n.children().find(|c| c.has_tag_name("Pass"));
    let password = pass.and_then(|p| {
        let raw = p.text()?.trim();
        match p.attribute("encoding") {
            Some("base64") => String::from_utf8(STANDARD.decode(raw).ok()?).ok(),
            Some(_) => {
                found.locked += 1;
                None
            }
            None => Some(raw.to_string()),
        }
    });
    let port = text(n, "Port").parse().ok().filter(|p| *p > 0);
    let bookmarks = n.children().filter(|c| c.has_tag_name("Bookmark")).map(|b| Bookmark {
        name: text(b, "Name").into(),
        local: text(b, "LocalDir").into(),
        remote: server_path(text(b, "RemoteDir")),
    });
    let site = Site {
        name: Some(text(n, "Name")).filter(|t| !t.is_empty()).unwrap_or(own_text(n)).into(),
        folder: folder.into(),
        color: text(n, "Colour").parse::<usize>().ok().and_then(|c| COLORS.get(c)).unwrap_or(&"").to_string(),
        notes: text(n, "Comments").into(),
        protocol,
        host: clean_host(text(n, "Host")),
        port: port.unwrap_or(match (protocol, security) {
            (Protocol::Sftp, _) => 22,
            (_, Security::Implicit) => 990,
            _ => 21,
        }),
        user: if auth == Auth::Anonymous { String::new() } else { text(n, "User").into() },
        auth,
        key: text(n, "Keyfile").into(),
        security,
        mode: match text(n, "PasvMode") {
            "MODE_ACTIVE" => Mode::Active,
            "MODE_PASSIVE" => Mode::Passive,
            _ => Mode::Auto,
        },
        encoding: match text(n, "EncodingType") {
            "UTF-8" => "utf-8".into(),
            "Custom" => text(n, "CustomEncoding").into(),
            _ => String::new(),
        },
        offset: text(n, "TimezoneOffset").parse().unwrap_or(0),
        path: server_path(text(n, "RemoteDir")),
        local: text(n, "LocalDir").into(),
        sync: text(n, "SyncBrowsing") == "1",
        parallel: text(n, "MaximumMultipleConnections").parse().ok().filter(|c| *c > 0).unwrap_or(3),
        bookmarks: bookmarks.collect(),
        ..Default::default()
    };
    found.sites.push((site, password));
}

/// FileZilla writes "/www/site" as "1 0 3 www 4 site": kind, prefix, then every part after its length.
fn server_path(text: &str) -> String {
    if text.is_empty() || text.starts_with('/') {
        return text.to_string();
    }
    let mut rest = match text.split_once(' ') {
        Some((_, r)) => r,
        None => return String::new(),
    };
    let mut parts = vec![];
    // The prefix has a length too, 0 on Unix.
    let mut prefix = true;
    while let Some((n, tail)) = rest.split_once(' ').or((!rest.is_empty()).then_some((rest, ""))) {
        let Ok(n) = n.parse::<usize>() else { return String::new() };
        // Lengths count UTF-16 units there; whole characters are what matters here.
        let mut units = 0;
        let end = tail.char_indices().find(|(_, c)| {
            let over = units >= n;
            units += c.len_utf16();
            over
        });
        let cut = if n == 0 { 0 } else { end.map(|(i, _)| i).unwrap_or(tail.len()) };
        if !std::mem::take(&mut prefix) || n > 0 {
            parts.push(&tail[..cut]);
        }
        rest = if cut == 0 { tail } else { tail[cut..].trim_start_matches(' ') };
    }
    format!("/{}", parts.join("/"))
}
fn coded_path(path: &str) -> String {
    let parts = path.split('/').filter(|p| !p.is_empty());
    let parts: String = parts.map(|p| format!(" {} {p}", p.encode_utf16().count())).collect();
    if path.is_empty() { String::new() } else { format!("1 0{parts}") }
}

fn esc(s: &str) -> String {
    let clean = s.chars().filter(|c| *c >= ' ' || matches!(c, '\n' | '\t'));
    clean.collect::<String>().replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;").replace('"', "&quot;")
}

#[derive(Default)]
struct Folder<'a> {
    name: &'a str,
    folders: Vec<Folder<'a>>,
    sites: Vec<&'a Site>,
}

pub fn write(sites: &[Site], password: impl Fn(&str) -> Option<String>) -> String {
    let mut root = Folder::default();
    for s in sites {
        let mut at = &mut root;
        for part in s.folder.split('/').filter(|p| !p.is_empty()) {
            let i = at.folders.iter().position(|f| f.name == part).unwrap_or_else(|| {
                at.folders.push(Folder { name: part, ..Default::default() });
                at.folders.len() - 1
            });
            at = &mut at.folders[i];
        }
        at.sites.push(s);
    }
    let mut out = String::from("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<FileZilla3>\n\t<Servers>\n");
    put(&root, &password, &mut out);
    out + "\t</Servers>\n</FileZilla3>\n"
}

fn put(f: &Folder, password: &impl Fn(&str) -> Option<String>, out: &mut String) {
    for sub in &f.folders {
        *out += &format!("\t\t<Folder expanded=\"1\">{}\n", esc(sub.name));
        put(sub, password, out);
        *out += "\t\t</Folder>\n";
    }
    for s in &f.sites {
        let protocol = match (s.protocol, s.security) {
            (Protocol::Sftp, _) => 1,
            (_, Security::Implicit) => 3,
            (_, Security::Require) => 4,
            (_, Security::Plain) => 6,
            (_, Security::Auto) => 0,
        };
        let logon = match s.auth {
            Auth::Anonymous => 0,
            Auth::Password => 1,
            Auth::Ask | Auth::Agent => 2,
            Auth::Key => 5,
        };
        let mode = match s.mode {
            Mode::Auto => "MODE_DEFAULT",
            Mode::Active => "MODE_ACTIVE",
            Mode::Passive => "MODE_PASSIVE",
        };
        let encoding = match s.encoding.as_str() {
            "" | "auto" => "Auto",
            "utf-8" => "UTF-8",
            _ => "Custom",
        };
        let color = COLORS.iter().position(|c| *c == s.color).unwrap_or(0);
        let pass = password(&s.id).map(|p| format!("<Pass encoding=\"base64\">{}</Pass>", STANDARD.encode(p)));
        *out += &format!(
            "\t\t<Server><Host>{}</Host><Port>{}</Port><Protocol>{protocol}</Protocol><Type>0</Type><User>{}</User>{}<Keyfile>{}</Keyfile>\
             <Logontype>{logon}</Logontype><TimezoneOffset>{}</TimezoneOffset><PasvMode>{mode}</PasvMode>\
             <MaximumMultipleConnections>{}</MaximumMultipleConnections><EncodingType>{encoding}</EncodingType>",
            esc(&s.host), s.port, esc(&s.user), pass.unwrap_or_default(), esc(&s.key), s.offset, s.parallel.min(10),
        );
        if encoding == "Custom" {
            *out += &format!("<CustomEncoding>{}</CustomEncoding>", esc(&s.encoding));
        }
        let name = if s.name.is_empty() { &s.host } else { &s.name };
        *out += &format!(
            "<BypassProxy>0</BypassProxy><Name>{}</Name><Comments>{}</Comments><Colour>{color}</Colour><LocalDir>{}</LocalDir>\
             <RemoteDir>{}</RemoteDir><SyncBrowsing>{}</SyncBrowsing><DirectoryComparison>0</DirectoryComparison>",
            esc(name), esc(&s.notes), esc(&s.local), esc(&coded_path(&s.path)), s.sync as u8,
        );
        for b in &s.bookmarks {
            *out += &format!(
                "<Bookmark><Name>{}</Name><LocalDir>{}</LocalDir><RemoteDir>{}</RemoteDir><SyncBrowsing>0</SyncBrowsing></Bookmark>",
                esc(&b.name), esc(&b.local), esc(&coded_path(&b.remote)),
            );
        }
        *out += "</Server>\n";
    }
}

pub fn load(file: &Path) -> Result<Found, Msg> {
    let raw = std::fs::read(file).map_err(|e| msg!("Could not read the file. %1", crate::local::describe(&e)))?;
    read(&String::from_utf8_lossy(&raw))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn paths_of_filezilla() {
        assert_eq!(server_path("1 0 3 www 9 my folder 4 html"), "/www/my folder/html");
        assert_eq!(server_path("1 0 5 Сайты"), "/Сайты");
        assert_eq!(server_path("1 0"), "/");
        assert_eq!(server_path(""), "");
        assert_eq!(server_path(&coded_path("/a b/Ж/c")), "/a b/Ж/c");
    }

    #[test]
    fn list_of_filezilla() {
        let f = read(r#"<?xml version="1.0"?><FileZilla3 version="3.66"><Servers>
            <Folder expanded="1">Work &amp; co<Folder expanded="0">Deep
              <Server><Host>h.example</Host><Port>2222</Port><Protocol>1</Protocol><User>me</User><Pass encoding="base64">cMOkc3M=</Pass><Logontype>1</Logontype>
              <Colour>4</Colour><Name>Shop</Name><RemoteDir>1 0 3 www</RemoteDir><Bookmark><Name>Logs</Name><RemoteDir>1 0 3 log</RemoteDir></Bookmark></Server></Folder></Folder>
            <Server><Host>open.example</Host><Protocol>0</Protocol><User>anonymous</User><Logontype>0</Logontype></Server>
            <Server><Host>x</Host><Port>990</Port><Protocol>3</Protocol><User>u</User><Pass encoding="crypt">zzz</Pass><Logontype>1</Logontype></Server>
            <Server><Host>s3</Host><Protocol>7</Protocol></Server>
            </Servers></FileZilla3>"#).unwrap();
        assert_eq!((f.sites.len(), f.locked), (3, 1));
        let (s, p) = &f.sites[0];
        assert_eq!((s.name.as_str(), s.folder.as_str(), s.port, s.protocol), ("Shop", "Work & co/Deep", 2222, Protocol::Sftp));
        assert_eq!((s.path.as_str(), s.color.as_str(), p.as_deref()), ("/www", "yellow", Some("päss")));
        assert_eq!(s.bookmarks[0].remote, "/log");
        assert_eq!((f.sites[1].0.auth, f.sites[1].0.port), (Auth::Anonymous, 21));
        assert_eq!(f.sites[2].0.security, Security::Implicit);

        let all: Vec<Site> = f.sites.iter().map(|(s, _)| s.clone()).collect();
        let again = read(&write(&all, |_| Some("p&<".into()))).unwrap();
        let mut back: Vec<Site> = again.sites.iter().map(|(s, _)| s.clone()).collect();
        back.iter_mut().filter(|s| s.name == s.host).for_each(|s| s.name.clear());
        assert_eq!(back, all);
        assert_eq!(again.sites[0].1.as_deref(), Some("p&<"));
        assert!(read("nope").is_err());
    }
}
