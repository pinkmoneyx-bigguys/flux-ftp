//! Список серверов. Пароли лежат отдельно — в диспетчере учётных данных Windows.

use crate::ftp::Security;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;
use std::sync::Mutex;

const SERVICE: &str = "Flux FTP";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Site {
    #[serde(default)]
    pub id: String,
    #[serde(default)]
    pub name: String,
    pub host: String,
    pub port: u16,
    /// Пусто — анонимный вход.
    #[serde(default)]
    pub user: String,
    #[serde(default)]
    pub security: Security,
    /// Папка, которую открыть после входа.
    #[serde(default)]
    pub path: String,
    #[serde(default = "three")]
    pub parallel: usize,
    #[serde(default)]
    pub pin: Option<String>,
    /// Сохранён ли пароль.
    #[serde(default)]
    pub remembered: bool,
}
fn three() -> usize {
    3
}

pub struct Sites {
    file: PathBuf,
    list: Mutex<Vec<Site>>,
}

fn secret(id: &str) -> Result<keyring::Entry, String> {
    keyring::Entry::new(SERVICE, id).map_err(|e| format!("Хранилище паролей недоступно: {e}"))
}

impl Sites {
    pub fn load(dir: PathBuf) -> Self {
        let file = dir.join("sites.json");
        let list = match fs::read(&file) {
            Ok(raw) => serde_json::from_slice(&raw).unwrap_or_else(|_| {
                // Не затираем повреждённый файл: вдруг его удастся починить руками.
                let _ = fs::rename(&file, dir.join("sites.broken.json"));
                vec![]
            }),
            Err(_) => vec![],
        };
        Sites { file, list: Mutex::new(list) }
    }

    fn write(&self, list: &[Site]) -> Result<(), String> {
        let fail = |e: std::io::Error| format!("Не удалось сохранить список серверов: {e}");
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

    /// `password`: `Some` — запомнить, `None` — оставить как есть, если пароль ещё нужен.
    pub fn save(&self, mut site: Site, password: Option<String>) -> Result<Site, String> {
        let mut list = self.list.lock().unwrap();
        if site.id.is_empty() {
            let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH);
            site.id = format!("{:x}", now.map(|d| d.as_nanos()).unwrap_or_default());
        }
        if let Some(p) = password.filter(|_| site.remembered) {
            secret(&site.id)?.set_password(&p).map_err(|e| format!("Не удалось сохранить пароль: {e}"))?;
        } else if !site.remembered {
            let _ = secret(&site.id).map(|s| s.delete_credential());
        }
        match list.iter_mut().find(|s| s.id == site.id) {
            Some(old) => {
                // Доверие к сертификату относится к конкретному адресу.
                if old.host != site.host || old.port != site.port {
                    site.pin = None;
                }
                *old = site.clone();
            }
            None => list.push(site.clone()),
        }
        self.write(&list)?;
        Ok(site)
    }

    pub fn trust(&self, id: &str, pin: String) -> Result<(), String> {
        let mut list = self.list.lock().unwrap();
        if let Some(s) = list.iter_mut().find(|s| s.id == id) {
            s.pin = Some(pin);
        }
        self.write(&list)
    }

    pub fn delete(&self, id: &str) -> Result<(), String> {
        let mut list = self.list.lock().unwrap();
        list.retain(|s| s.id != id);
        let _ = secret(id).map(|s| s.delete_credential());
        self.write(&list)
    }

    pub fn password(&self, id: &str) -> Option<String> {
        secret(id).ok()?.get_password().ok()
    }
}
