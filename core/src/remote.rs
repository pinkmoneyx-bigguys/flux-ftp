//! What Flux FTP needs from a server, whatever protocol it speaks.

use crate::error::{Error, Result};
use crate::listing::Entry;
use crate::msg;
use serde::{Deserialize, Serialize};
use std::io::{Read, Write};
use std::net::IpAddr;
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Protocol {
    #[default]
    Ftp,
    Sftp,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Security {
    /// TLS when the server has it.
    #[default]
    Auto,
    /// Only with TLS (AUTH TLS).
    Require,
    /// TLS from the first byte, usually on port 990.
    Implicit,
    Plain,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Mode {
    /// As in the settings.
    #[default]
    Auto,
    Passive,
    Active,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Auth {
    #[default]
    Password,
    /// Ask for the password every time.
    Ask,
    Anonymous,
    /// A private key file; the password is its passphrase.
    Key,
    /// Pageant or the OpenSSH agent.
    Agent,
}

/// Questions a server asks while signing in (one-time codes): prompts with "may be shown" flags.
/// `None`: the person closed the window.
pub type Asker = Arc<dyn Fn(&str, &str, &[(String, bool)]) -> Option<Vec<String>> + Send + Sync>;

#[derive(Clone)]
pub struct Target {
    pub protocol: Protocol,
    pub host: String,
    pub port: u16,
    pub user: String,
    pub password: String,
    pub auth: Auth,
    pub key: String,
    pub security: Security,
    pub mode: Mode,
    /// "" for automatic, otherwise a name such as "windows-1251".
    pub encoding: String,
    /// Minutes to add to the server's file times.
    pub offset: i64,
    /// Fingerprint of the certificate or host key that was accepted by hand.
    pub pin: Option<String>,
    /// Sending the password without encryption was allowed.
    pub plain_ok: bool,
    /// The connection to this server was encrypted before.
    pub was_encrypted: bool,
    pub ask: Asker,
    /// SFTP: channels of one SSH connection serve every transfer.
    pub ssh: crate::sftp::Slot,
}

#[derive(Debug, Clone, Serialize)]
pub struct LogLine {
    /// `out`, `in` or `info`.
    pub dir: &'static str,
    /// Text as it was on the wire, or a message.
    pub text: serde_json::Value,
}
impl LogLine {
    pub fn wire(dir: &'static str, text: impl Into<String>) -> Self {
        LogLine { dir, text: serde_json::Value::String(text.into()) }
    }
    pub fn info(m: crate::msg::Msg) -> Self {
        LogLine { dir: "info", text: serde_json::json!(m) }
    }
}
pub type Logger = Arc<dyn Fn(LogLine) + Send + Sync>;

#[derive(Debug, Clone, Copy, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Phase {
    Tcp,
    Tls,
    Auth,
}

pub trait Remote: Send {
    fn encrypted(&self) -> bool;
    fn home(&mut self) -> Result<String>;
    fn list(&mut self, path: &str) -> Result<Vec<Entry>>;
    fn is_dir(&mut self, path: &str) -> Result<bool>;
    /// `None`: no such file, or the server cannot tell.
    fn size(&mut self, path: &str) -> Result<Option<u64>>;
    fn mkdir(&mut self, path: &str) -> Result<()>;
    fn delete(&mut self, path: &str) -> Result<()>;
    fn rmdir(&mut self, path: &str) -> Result<()>;
    fn rename(&mut self, from: &str, to: &str) -> Result<()>;
    /// Renames over a file that may exist.
    fn replace(&mut self, from: &str, to: &str) -> Result<()>;
    fn chmod(&mut self, path: &str, mode: u32) -> Result<()>;
    /// Makes an empty file with these rights. Not every protocol can do both at once.
    fn create(&mut self, path: &str, mode: u32) -> Result<()> {
        self.upload(path, 0, &mut std::io::empty(), &Arc::default(), &|_| ())?;
        self.chmod(path, mode)
    }
    fn set_modified(&mut self, path: &str, ms: i64) -> Result<()>;
    fn command(&mut self, line: &str) -> Result<()>;
    fn noop(&mut self) -> Result<()>;
    fn quit(&mut self);
    /// Fetches the file from `offset` on; returns the number of bytes received.
    fn download(&mut self, path: &str, offset: u64, size: Option<u64>, out: &mut dyn Write, cancel: &Arc<AtomicBool>, progress: &dyn Fn(u64)) -> Result<u64>;
    /// Sends the rest of `input`, starting at `offset` of the file on the server.
    /// Reports 0 bytes once the server has opened the file: from then on it is ours to finish or clear away.
    fn upload(&mut self, path: &str, offset: u64, input: &mut dyn Read, cancel: &Arc<AtomicBool>, progress: &dyn Fn(u64)) -> Result<u64>;
}

pub fn connect(target: &Target, log: Logger, phase: &dyn Fn(Phase)) -> Result<Box<dyn Remote>> {
    Ok(match target.protocol {
        Protocol::Ftp => Box::new(crate::ftp::Ftp::connect(target, log, phase)?),
        Protocol::Sftp => Box::new(crate::sftp::Sftp::connect(target, log, phase)?),
    })
}

/// Joins a path on the server.
pub fn join(dir: &str, name: &str) -> String {
    if dir.ends_with('/') { format!("{dir}{name}") } else { format!("{dir}/{name}") }
}
pub fn parent(path: &str) -> &str {
    match path.trim_end_matches('/').rfind('/') {
        Some(0) | None => "/",
        Some(i) => &path[..i],
    }
}

/// A bare IPv6 address in brackets, as in a URL, becomes a plain one.
pub fn clean_host(host: &str) -> String {
    let h = host.trim();
    let bare = h.trim_start_matches('[').trim_end_matches(']');
    if bare.parse::<IpAddr>().is_ok() { bare.to_string() } else { h.to_string() }
}

/// The encoding picked for a server; `None` for automatic.
pub fn encoding(label: &str) -> Result<Option<&'static encoding_rs::Encoding>> {
    if label.is_empty() || label.eq_ignore_ascii_case("auto") {
        return Ok(None);
    }
    encoding_rs::Encoding::for_label(label.trim().as_bytes())
        .map(Some)
        .ok_or_else(|| Error::Other(msg!("Unknown text encoding: %1", label)))
}

pub fn read_failed(e: &std::io::Error) -> Error {
    Error::Other(msg!("Could not read the file. %1", crate::local::describe(e)))
}
pub fn write_failed(e: &std::io::Error) -> Error {
    Error::Other(msg!("Could not write the file. %1", crate::local::describe(e)))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn paths() {
        assert_eq!(join("/", "a"), "/a");
        assert_eq!(join("/x", "a"), "/x/a");
        assert_eq!((parent("/a/b"), parent("/a"), parent("/")), ("/a", "/", "/"));
        assert_eq!(clean_host(" [::1] "), "::1");
    }
}
