//! Choices made in the settings window. They apply to everything that starts after a change.

use serde::{Deserialize, Serialize};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, LazyLock, Mutex, RwLock};
use std::time::{Duration, Instant};

/// What to do with a file whose name is already taken at the destination.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Action {
    #[default]
    Ask,
    Replace,
    /// Replace when the source is newer.
    Newer,
    /// Replace when the sizes differ.
    Size,
    /// Replace when the sizes differ or the source is newer: only what has changed.
    Changed,
    /// Add what is missing at the end of a file that was cut off.
    Resume,
    /// Keep both.
    Rename,
    Skip,
}

#[derive(Debug, Clone, PartialEq, Default, Deserialize)]
#[serde(default)]
pub struct Proxy {
    /// "", "socks5" or "http"
    pub kind: String,
    pub host: String,
    pub port: u16,
    pub user: String,
    pub password: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Config {
    pub timeout: u64,
    /// Tries after the first one.
    pub retries: u32,
    pub retry_delay: u64,
    /// Bytes per second, 0: no limit.
    pub up_limit: u64,
    pub down_limit: u64,
    /// Files moving at once, over all servers; 0 for a direction: no limit of its own.
    pub transfers: usize,
    pub uploads: usize,
    pub downloads: usize,
    pub on_upload: Action,
    pub on_download: Action,
    /// Send what replaces a file to a temporary name and put it in place once it is whole.
    pub safe_upload: bool,
    pub keep_times: bool,
    /// Active mode for servers that leave it to the default.
    pub active_mode: bool,
    /// Address to announce in active mode, if not the one of this computer.
    pub active_address: String,
    /// First and last port to listen on in active mode, 0: any.
    pub active_ports: (u16, u16),
    pub proxy: Proxy,
    /// Names left out of folders on this computer and on servers.
    pub skip_local: Vec<String>,
    pub skip_remote: Vec<String>,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            timeout: 20,
            retries: 2,
            retry_delay: 5,
            up_limit: 0,
            down_limit: 0,
            transfers: 4,
            uploads: 0,
            downloads: 0,
            on_upload: Action::Ask,
            on_download: Action::Ask,
            safe_upload: true,
            keep_times: true,
            active_mode: false,
            active_address: String::new(),
            active_ports: (0, 0),
            proxy: Proxy::default(),
            skip_local: vec![],
            skip_remote: vec![],
        }
    }
}

static CONFIG: LazyLock<RwLock<Arc<Config>>> = LazyLock::new(Default::default);

pub fn config() -> Arc<Config> {
    CONFIG.read().unwrap().clone()
}
pub fn configure(c: Config) {
    *CONFIG.write().unwrap() = Arc::new(c);
}
pub fn timeout() -> Duration {
    Duration::from_secs(config().timeout.clamp(5, 600))
}

/// `*` and `?` patterns, letter case ignored.
pub fn matches(mask: &str, name: &str) -> bool {
    let (m, n): (Vec<char>, Vec<char>) = (mask.to_lowercase().chars().collect(), name.to_lowercase().chars().collect());
    let (mut i, mut j, mut star) = (0, 0, None);
    while j < n.len() {
        if i < m.len() && m[i] == '*' {
            star = Some((i, j));
            i += 1;
        } else if i < m.len() && (m[i] == '?' || m[i] == n[j]) {
            i += 1;
            j += 1;
        } else if let Some((s, t)) = star {
            i = s + 1;
            j = t + 1;
            star = Some((s, t + 1));
        } else {
            return false;
        }
    }
    m[i..].iter().all(|c| *c == '*')
}
/// A mask ending in `/` is about folders only.
pub fn left_out(masks: &[String], name: &str, folder: bool) -> bool {
    masks.iter().any(|m| match m.strip_suffix('/') {
        Some(m) => folder && matches(m, name),
        None => matches(m, name),
    })
}

/// Shares one speed limit among all connections of a direction.
pub struct Pace(Mutex<Instant>);
pub static UP: LazyLock<Pace> = LazyLock::new(|| Pace(Mutex::new(Instant::now())));
pub static DOWN: LazyLock<Pace> = LazyLock::new(|| Pace(Mutex::new(Instant::now())));

impl Pace {
    /// How much to move in one go under a limit of `rate`.
    pub fn chunk(rate: u64, most: usize) -> usize {
        if rate == 0 { most } else { ((rate / 12) as usize).clamp(2048, most) }
    }
    /// Waits for the turn of `bytes`.
    pub fn wait(&self, bytes: usize, rate: u64, cancel: &AtomicBool) {
        if rate == 0 {
            return;
        }
        let until = {
            let mut next = self.0.lock().unwrap();
            let start = (*next).max(Instant::now());
            *next = start + Duration::from_secs_f64(bytes as f64 / rate as f64);
            start
        };
        while !cancel.load(Ordering::Relaxed) {
            let left = until.saturating_duration_since(Instant::now());
            if left.is_zero() {
                return;
            }
            std::thread::sleep(left.min(Duration::from_millis(100)));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn masks() {
        assert!(matches("*.tmp", "A.TMP") && matches("a?c*", "abc") && matches("*", ""));
        assert!(!matches("*.tmp", "tmp") && !matches("a", "ab"));
        let m = ["node_modules/".to_string(), "*.bak".into()];
        assert!(left_out(&m, "node_modules", true) && !left_out(&m, "node_modules", false) && left_out(&m, "x.bak", false));
    }
}
