//! The server list. Passwords are kept apart from it, in the Windows credential store.

use crate::msg;
use crate::msg::Msg;
use crate::remote::{Auth, Mode, Protocol, Security};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::Mutex;

const SERVICE: &str = "Flux FTP";
/// Credential of the proxy server, among those of the sites.
pub const PROXY: &str = "proxy";

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Bookmark {
    pub name: String,
    pub local: String,
    pub remote: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Site {
    pub id: String,
    pub name: String,
    /// Group in the list, "" for none.
    pub folder: String,
    pub color: String,
    pub notes: String,
    pub protocol: Protocol,
    pub host: String,
    pub port: u16,
    pub user: String,
    pub auth: Auth,
    /// Private key file.
    pub key: String,
    pub security: Security,
    pub mode: Mode,
    pub encoding: String,
    /// Minutes to add to the server's file times.
    pub offset: i64,
    /// Folders to open after signing in: on the server and on this computer.
    pub path: String,
    pub local: String,
    /// Walk through both panes together.
    pub sync: bool,
    pub parallel: usize,
    pub bookmarks: Vec<Bookmark>,
    pub pin: Option<String>,
    /// Whether the password is kept.
    pub remembered: bool,
    /// Sending the password without encryption was allowed for this server.
    pub plain_ok: bool,
    /// The connection was encrypted last time.
    pub encrypted: bool,
}

pub struct Sites {
    file: PathBuf,
    list: Mutex<Vec<Site>>,
    /// Passwords that were typed in and are not to be stored; gone with the program.
    typed: Mutex<HashMap<String, String>>,
}

fn secret(id: &str) -> Result<keyring::Entry, Msg> {
    keyring::Entry::new(SERVICE, id).map_err(|e| msg!("Could not reach the Windows credential store: %1", e.to_string()))
}
pub fn load_secret(id: &str) -> Option<String> {
    secret(id).ok()?.get_password().ok()
}
/// An empty or missing password removes the entry.
pub fn save_secret(id: &str, password: Option<&str>) -> Result<(), Msg> {
    match password.filter(|p| !p.is_empty()) {
        Some(p) => secret(id)?.set_password(p).map_err(|e| msg!("Could not save the password: %1", e.to_string())),
        None => {
            let _ = secret(id).map(|s| s.delete_credential());
            Ok(())
        }
    }
}

fn new_id(n: usize) -> String {
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH);
    format!("{:x}", now.map(|d| d.as_nanos()).unwrap_or_default() + n as u128)
}

impl Sites {
    pub fn load(dir: PathBuf) -> Self {
        let file = dir.join("sites.json");
        let mut list: Vec<Site> = match fs::read(&file) {
            Ok(raw) => serde_json::from_slice(&raw).unwrap_or_else(|_| {
                // A damaged file is kept: it may still be mended by hand.
                let _ = fs::rename(&file, dir.join("sites.broken.json"));
                vec![]
            }),
            Err(_) => vec![],
        };
        for s in &mut list {
            // Version 0.1 had no kinds of sign-in: no user name meant an anonymous one.
            if s.user.is_empty() && s.auth == Auth::Password {
                s.auth = Auth::Anonymous;
            }
            s.parallel = s.parallel.clamp(1, 16);
        }
        Sites { file, list: Mutex::new(list), typed: Mutex::default() }
    }

    fn write(&self, list: &[Site]) -> Result<(), Msg> {
        let fail = |e: std::io::Error| msg!("Could not save the server list. %1", crate::local::describe(&e));
        if let Some(dir) = self.file.parent() {
            fs::create_dir_all(dir).map_err(fail)?;
        }
        let tmp = self.file.with_extension("tmp");
        fs::write(&tmp, serde_json::to_vec_pretty(list).unwrap()).map_err(fail)?;
        fs::rename(&tmp, &self.file).map_err(fail)
    }

    pub fn all(&self) -> Vec<Site> {
        self.list.lock().unwrap().clone()
    }
    pub fn get(&self, id: &str) -> Option<Site> {
        self.list.lock().unwrap().iter().find(|s| s.id == id).cloned()
    }

    /// `password`: `None` leaves the stored one alone as long as it is still wanted.
    pub fn save(&self, mut site: Site, password: Option<String>) -> Result<Site, Msg> {
        let mut list = self.list.lock().unwrap();
        if site.id.is_empty() {
            site.id = new_id(list.len());
        }
        site.parallel = site.parallel.clamp(1, 16);
        let stored = site.remembered && matches!(site.auth, Auth::Password | Auth::Key);
        if !stored {
            save_secret(&site.id, None)?;
        }
        if let Some(p) = password {
            if stored {
                save_secret(&site.id, Some(&p))?;
            }
            self.typed.lock().unwrap().insert(site.id.clone(), p);
        }
        match list.iter_mut().find(|s| s.id == site.id) {
            Some(old) => {
                // What was accepted by hand was accepted for that very address.
                if (&old.host, old.port, old.protocol) != (&site.host, site.port, site.protocol) {
                    site.pin = None;
                    site.plain_ok = false;
                    site.encrypted = false;
                }
                *old = site.clone();
            }
            None => list.push(site.clone()),
        }
        self.write(&list)?;
        Ok(site)
    }

    pub fn change(&self, id: &str, f: impl FnOnce(&mut Site)) -> Result<(), Msg> {
        let mut list = self.list.lock().unwrap();
        if let Some(s) = list.iter_mut().find(|s| s.id == id) {
            let was = s.clone();
            f(s);
            if *s == was {
                return Ok(());
            }
        }
        self.write(&list)
    }

    /// Puts the list into the given order and folders.
    pub fn arrange(&self, order: &[(String, String)]) -> Result<(), Msg> {
        let mut list = self.list.lock().unwrap();
        for s in list.iter_mut() {
            if let Some((_, folder)) = order.iter().find(|(id, _)| *id == s.id) {
                s.folder = folder.clone();
            }
        }
        list.sort_by_key(|s| order.iter().position(|(id, _)| *id == s.id).unwrap_or(usize::MAX));
        self.write(&list)
    }

    pub fn delete(&self, id: &str) -> Result<(), Msg> {
        let mut list = self.list.lock().unwrap();
        list.retain(|s| s.id != id);
        save_secret(id, None)?;
        self.typed.lock().unwrap().remove(id);
        self.write(&list)
    }

    /// Adds servers from somewhere else, leaving out those already in the list; returns how many came in.
    pub fn import(&self, found: Vec<(Site, Option<String>)>) -> Result<usize, Msg> {
        let mut list = self.list.lock().unwrap();
        let mut added = 0;
        for (mut site, password) in found {
            let same = |s: &Site| {
                (&s.host, s.port, &s.user, s.protocol, &s.name, &s.folder)
                    == (&site.host, site.port, &site.user, site.protocol, &site.name, &site.folder)
            };
            if list.iter().any(same) {
                continue;
            }
            site.id = new_id(list.len());
            site.remembered = password.is_some();
            if password.is_some() {
                save_secret(&site.id, password.as_deref())?;
            }
            list.push(site);
            added += 1;
        }
        self.write(&list)?;
        Ok(added)
    }

    pub fn typed(&self, id: &str, password: Option<&str>) {
        if let Some(p) = password {
            self.typed.lock().unwrap().insert(id.to_string(), p.to_string());
        }
    }
    pub fn password(&self, id: &str) -> Option<String> {
        let typed = self.typed.lock().unwrap().get(id).cloned();
        typed.or_else(|| load_secret(id))
    }
    pub fn forget(&self, id: &str) {
        self.typed.lock().unwrap().remove(id);
    }
}

#[test]
fn servers_of_version_0_1_are_kept() {
    let dir = std::env::temp_dir().join(format!("fluxftp-sites-{}", std::process::id()));
    fs::create_dir_all(&dir).unwrap();
    let one = r#"{"id":"a1","name":"Shop","host":"ftp.example.com","port":2121,"user":"me","security":"require","path":"/www","parallel":3,"pin":"AB:CD","remembered":true}"#;
    let two = r#"{"id":"b2","name":"","host":"example.org","port":21,"user":"","security":"auto","path":"","parallel":0,"pin":null,"remembered":false}"#;
    fs::write(dir.join("sites.json"), format!("[{one},{two}]")).unwrap();
    let sites = Sites::load(dir.clone());
    let list = sites.list.lock().unwrap();
    assert_eq!((list[0].id.as_str(), list[0].port, list[0].path.as_str(), list[0].remembered), ("a1", 2121, "/www", true));
    assert_eq!((list[0].security, list[0].auth, list[0].pin.as_deref()), (Security::Require, Auth::Password, Some("AB:CD")));
    assert_eq!((list[1].auth, list[1].parallel), (Auth::Anonymous, 1));
    fs::remove_dir_all(dir).unwrap();
}
