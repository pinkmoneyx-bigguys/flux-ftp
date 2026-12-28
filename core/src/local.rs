//! Files on this computer.

use crate::listing::{Entry, Kind};
use crate::msg;
use crate::msg::Msg;
use serde_json::{Value, json};
use std::fs;
use std::os::windows::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

/// The name a file has while it is on its way. Never shown in a list.
pub const PART: &str = ".fluxpart";
const HIDDEN: u32 = 0x2;
const SYSTEM: u32 = 0x4;

pub fn modified_ms(m: &fs::Metadata) -> Option<i64> {
    let d = m.modified().ok()?.duration_since(UNIX_EPOCH).ok()?;
    i64::try_from(d.as_millis()).ok()
}

pub fn describe(e: &std::io::Error) -> Msg {
    use std::io::ErrorKind::*;
    if e.raw_os_error() == Some(32) {
        return msg!("Another program is using the file");
    }
    match e.kind() {
        NotFound => msg!("This file or folder no longer exists"),
        PermissionDenied => msg!("Windows denies access"),
        AlreadyExists => msg!("This name is already taken"),
        StorageFull => msg!("The disk is full"),
        _ => {
            let text = e.to_string();
            Msg::raw(text.split(" (os error").next().unwrap_or(&text).trim_end_matches('.'))
        }
    }
}

pub fn list(path: &Path) -> Result<Value, Msg> {
    let path = &tidy(path);
    Ok(json!({ "path": path, "entries": entries(path)? }))
}

/// The one way to write a folder, however it was typed: "C:" alone would be the drive's current folder,
/// and "C:/Sites/" is "C:\\Sites".
fn tidy(path: &Path) -> PathBuf {
    let text = path.to_string_lossy().trim().replace('/', "\\");
    let bytes = text.as_bytes();
    if bytes.len() < 2 || !bytes[0].is_ascii_alphabetic() || bytes[1] != b':' {
        return path.into();
    }
    match text[2..].trim_matches('\\') {
        "" => format!("{}\\", &text[..2]).into(),
        rest => format!("{}\\{rest}", &text[..2]).into(),
    }
}

#[test]
fn folders_are_written_one_way() {
    for (typed, meant) in [("C:", "C:\\"), ("c:/", "c:\\"), ("C:\\a\\", "C:\\a"), ("C:/a/b c", "C:\\a\\b c"), ("\\\\nas\\disk\\", "\\\\nas\\disk\\")] {
        assert_eq!(tidy(Path::new(typed)), PathBuf::from(meant), "{typed}");
    }
}

pub fn entries(path: &Path) -> Result<Vec<Entry>, Msg> {
    let mut entries = vec![];
    for e in fs::read_dir(path).map_err(|e| describe(&e))?.flatten() {
        let Ok(meta) = e.metadata() else { continue };
        let name = e.file_name().to_string_lossy().into_owned();
        if name.ends_with(PART) && !meta.is_dir() {
            continue;
        }
        let link = meta.file_type().is_symlink();
        let dir = meta.is_dir() || (link && e.path().is_dir());
        let attrs = meta.file_attributes();
        // System links such as "Documents and Settings" cannot be opened anyway.
        if link && attrs & SYSTEM != 0 {
            continue;
        }
        let kind = if dir { Kind::Dir } else { Kind::File };
        let mut entry = Entry::new(name, kind, Some(meta.len()), modified_ms(&meta));
        entry.hidden |= attrs & (HIDDEN | SYSTEM) != 0;
        entries.push(entry);
    }
    Ok(entries)
}

#[link(name = "kernel32")]
unsafe extern "system" {
    safe fn GetLogicalDrives() -> u32;
}

/// Drive letters. The drives themselves are left alone: an unreachable network drive would hang for long.
pub fn drives() -> Vec<String> {
    let mask = GetLogicalDrives();
    (0..26)
        .filter(|i| mask & (1 << i) != 0)
        .map(|i| format!("{}:\\", (b'A' + i as u8) as char))
        .collect()
}

/// Turns a name on the server into one Windows accepts.
/// It also keeps a server from writing outside the chosen folder.
pub fn safe_name(name: &str) -> String {
    let mut s: String = name
        .chars()
        .map(|c| if c < ' ' || r#"<>:"/\|?*"#.contains(c) { '_' } else { c })
        .collect();
    let kept = s.trim_end_matches([' ', '.']).len();
    let tail = "_".repeat(s.len() - kept);
    s.replace_range(kept.., &tail);
    let stem = s.split('.').next().unwrap_or("").trim_end().to_ascii_uppercase();
    let numbered = stem.len() == 4
        && (stem.starts_with("COM") || stem.starts_with("LPT"))
        && stem.ends_with(|c: char| c.is_ascii_digit());
    if s.is_empty() || numbered || ["CON", "PRN", "AUX", "NUL"].contains(&stem.as_str()) {
        s.insert(0, '_');
    }
    s
}

fn check_name(name: &str) -> Result<(), Msg> {
    if name.trim().is_empty() {
        return Err(msg!("Enter a name"));
    }
    if safe_name(name) != name {
        return Err(msg!("Windows does not allow some characters in this name"));
    }
    Ok(())
}

pub fn mkdir(dir: &Path, name: &str) -> Result<(), Msg> {
    check_name(name)?;
    fs::create_dir(dir.join(name)).map_err(|e| describe(&e))
}

pub fn rename(dir: &Path, from: &str, to: &str) -> Result<(), Msg> {
    check_name(to)?;
    let target = dir.join(to);
    // fs::rename silently replaces a file. Changing only the letter case is no conflict.
    if target.exists() && from.to_lowercase() != to.to_lowercase() {
        return Err(msg!("This name is already taken"));
    }
    fs::rename(dir.join(from), target).map_err(|e| describe(&e))
}

pub fn touch(dir: &Path, name: &str) -> Result<(), Msg> {
    check_name(name)?;
    fs::File::create_new(dir.join(name)).map(|_| ()).map_err(|e| describe(&e))
}

/// Moves things into another folder, never over something that is already there.
pub fn move_to(paths: &[PathBuf], dest: &Path) -> Result<(), Msg> {
    for p in paths {
        let Some(name) = p.file_name() else { continue };
        let to = dest.join(name);
        if to.exists() {
            return Err(msg!("“%1” is already there", name.to_string_lossy().into_owned()));
        }
        fs::rename(p, to).map_err(|e| describe(&e))?;
    }
    Ok(())
}

/// What is known about paths dropped into the window from Explorer.
pub fn inspect(paths: &[PathBuf]) -> Vec<Value> {
    paths
        .iter()
        .filter_map(|p| {
            let m = fs::metadata(p).ok()?;
            Some(json!({
                "path": p,
                "name": p.file_name()?.to_string_lossy(),
                "kind": if m.is_dir() { Kind::Dir } else { Kind::File },
                "size": m.len(),
                "modified": modified_ms(&m),
            }))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::safe_name;
    #[test]
    fn names_stay_inside_the_folder() {
        assert_eq!(safe_name("..\\..\\evil.exe"), ".._.._evil.exe");
        assert_eq!(safe_name(".."), "__");
        assert_eq!(safe_name("a/b:c"), "a_b_c");
        assert_eq!(safe_name("con.txt"), "_con.txt");
        assert_eq!(safe_name("COM1"), "_COM1");
        assert_eq!(safe_name("отчёт. "), "отчёт__");
        assert_eq!(safe_name("нормально (1).txt"), "нормально (1).txt");
    }
}
