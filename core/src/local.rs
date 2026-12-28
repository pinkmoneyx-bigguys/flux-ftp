//! Файлы на этом компьютере.

use crate::listing::{Entry, Kind};
use serde_json::{Value, json};
use std::fs;
use std::os::windows::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

/// Так называется файл, пока он скачивается. В списке его не показываем.
pub const PART: &str = ".fluxpart";
const HIDDEN: u32 = 0x2;
const SYSTEM: u32 = 0x4;

pub fn modified_ms(m: &fs::Metadata) -> Option<i64> {
    let d = m.modified().ok()?.duration_since(UNIX_EPOCH).ok()?;
    i64::try_from(d.as_millis()).ok()
}

pub fn describe(e: &std::io::Error) -> String {
    use std::io::ErrorKind::*;
    if e.raw_os_error() == Some(32) {
        return "Файл занят другой программой".into();
    }
    match e.kind() {
        NotFound => "Такой папки или файла больше нет".into(),
        PermissionDenied => "Windows не даёт доступ".into(),
        AlreadyExists => "Такое имя уже занято".into(),
        StorageFull => "На диске закончилось место".into(),
        _ => {
            let text = e.to_string();
            text.split(" (os error").next().unwrap_or(&text).trim_end_matches('.').to_string()
        }
    }
}

pub fn list(path: &Path) -> Result<Value, String> {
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
        // Служебные ссылки вроде «Documents and Settings» всё равно не открываются.
        if link && attrs & SYSTEM != 0 {
            continue;
        }
        entries.push(Entry {
            kind: if dir { Kind::Dir } else { Kind::File },
            size: (!dir).then_some(meta.len()),
            modified: modified_ms(&meta),
            hidden: attrs & (HIDDEN | SYSTEM) != 0 || name.starts_with('.'),
            name,
        });
    }
    Ok(json!({ "path": path, "entries": entries }))
}

#[link(name = "kernel32")]
unsafe extern "system" {
    safe fn GetLogicalDrives() -> u32;
}

/// Буквы дисков. Сами диски не трогаем: недоступный сетевой диск завис бы надолго.
pub fn drives() -> Vec<String> {
    let mask = GetLogicalDrives();
    (0..26)
        .filter(|i| mask & (1 << i) != 0)
        .map(|i| format!("{}:\\", (b'A' + i as u8) as char))
        .collect()
}

/// Делает из имени на сервере допустимое имя файла Windows.
/// Заодно не даёт серверу вывести запись за пределы выбранной папки.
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

fn check_name(name: &str) -> Result<(), String> {
    if name.trim().is_empty() {
        return Err("Введите имя".into());
    }
    if safe_name(name) != name {
        return Err("В имени есть символы, которые Windows не разрешает".into());
    }
    Ok(())
}

pub fn mkdir(dir: &Path, name: &str) -> Result<(), String> {
    check_name(name)?;
    fs::create_dir(dir.join(name)).map_err(|e| describe(&e))
}

pub fn rename(dir: &Path, from: &str, to: &str) -> Result<(), String> {
    check_name(to)?;
    let target = dir.join(to);
    // fs::rename молча заменяет файл. Смена одного регистра букв — не конфликт.
    if target.exists() && from.to_lowercase() != to.to_lowercase() {
        return Err("Такое имя уже занято".into());
    }
    fs::rename(dir.join(from), target).map_err(|e| describe(&e))
}

/// Сведения о путях, которые бросили в окно из Проводника.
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
