//! Reading MLSD and LIST replies.

use chrono::{Datelike, Local, NaiveDate, NaiveDateTime, NaiveTime, TimeZone, Utc};
use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Dir,
    File,
    Link,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Entry {
    pub name: String,
    pub kind: Kind,
    pub size: Option<u64>,
    /// Milliseconds since 1970.
    pub modified: Option<i64>,
    /// How rough the time is: 0 — to the second, 1 — to the minute, 2 — to the day.
    #[serde(default)]
    pub rough: u8,
    pub hidden: bool,
    /// Unix permission bits.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub perms: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub owner: Option<String>,
}

impl Entry {
    pub fn new(name: String, kind: Kind, size: Option<u64>, modified: Option<i64>) -> Self {
        let hidden = name.starts_with('.');
        let size = if kind == Kind::File { size } else { None };
        Entry { name, kind, size, modified, rough: 0, hidden, perms: None, owner: None }
    }
}

fn usable(name: &str) -> bool {
    !name.is_empty() && name != "." && name != ".."
}

pub fn parse_mlsd(line: &str) -> Option<Entry> {
    let (facts, name) = line.split_once(' ')?;
    // Some servers send the whole path instead of the name.
    let name = name.rsplit('/').next().unwrap_or(name);
    if !usable(name) {
        return None;
    }
    let (mut kind, mut size, mut modified, mut perms) = (Kind::File, None, None, None);
    let (mut user, mut group) = (None, None);
    for fact in facts.split(';') {
        let Some((key, value)) = fact.split_once('=') else { continue };
        match key.to_ascii_lowercase().as_str() {
            "type" => {
                let v = value.to_ascii_lowercase();
                if v == "cdir" || v == "pdir" {
                    return None;
                }
                kind = if v == "dir" {
                    Kind::Dir
                } else if v.contains("link") {
                    Kind::Link
                } else {
                    Kind::File
                };
            }
            "size" => size = value.parse().ok(),
            "modify" => modified = parse_mdtm(value),
            "unix.mode" => perms = u32::from_str_radix(value, 8).ok().map(|m| m & 0o7777),
            "unix.owner" | "unix.ownername" => user = Some(value),
            "unix.group" | "unix.groupname" => group = Some(value),
            _ => {}
        }
    }
    let mut e = Entry::new(name.to_string(), kind, size, modified);
    e.perms = perms;
    e.owner = user.map(|u| [u, group.unwrap_or("")].join(" ").trim_end().to_string());
    Some(e)
}

/// `YYYYMMDDHHMMSS[.sss]`, always UTC.
pub fn parse_mdtm(value: &str) -> Option<i64> {
    let dt = NaiveDateTime::parse_from_str(value.get(..14)?, "%Y%m%d%H%M%S").ok()?;
    Some(Utc.from_utc_datetime(&dt).timestamp_millis())
}

static UNIX: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?x)^([-dlbcps])(?P<perms>[-rwxsStTlL]{9})[+@.]?\s*
          (?:\d+\s+)? (?P<owner>(?:\S+\s+){0,3}?) (?P<size>\d+)\s+
          (?:(?P<mon>[[:alpha:]]{3})\s+(?P<day>\d{1,2})\s+(?:(?P<h>\d{1,2}):(?P<m>\d{2})|(?P<year>\d{4}))
             |(?P<iy>\d{4})-(?P<imo>\d{2})-(?P<id>\d{2})\s+(?P<ih>\d{2}):(?P<im>\d{2})(?::\d{2}(?:\.\d+)?)?(?:\s[+-]\d{4})?)
          \s(?P<name>.+)$",
    )
    .unwrap()
});
static DOS: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)^(\d{2})-(\d{2})-(\d{4}|\d{2})\s+(\d{1,2}):(\d{2})\s*(AM|PM)?\s+(<DIR>|<JUNCTION>|\d+)\s+(.+)$",
    )
    .unwrap()
});

pub fn parse_list(line: &str) -> Option<Entry> {
    parse_list_at(line, Local::now().naive_local())
}

fn parse_list_at(line: &str, now: NaiveDateTime) -> Option<Entry> {
    if let Some(c) = UNIX.captures(line) {
        let num = |k: &str| c.name(k).and_then(|m| m.as_str().parse::<u32>().ok());
        let mut rough = 1;
        let date = if let Some(month) = c.name("mon") {
            let day = num("day")?;
            match (month_number(month.as_str()), num("year")) {
                (Some(m), Some(year)) => {
                    rough = 2;
                    date(year as i32, m, day, 0, 0)
                }
                (Some(m), None) => {
                    let (h, min) = (num("h")?, num("m")?);
                    // No year: the latest one that does not put the file in the future.
                    date(now.year(), m, day, h, min)
                        .filter(|d| *d <= now + chrono::Duration::days(1))
                        .or_else(|| date(now.year() - 1, m, day, h, min))
                }
                _ => None,
            }
        } else {
            date(num("iy")? as i32, num("imo")?, num("id")?, num("ih")?, num("im")?)
        };
        let mut name = c["name"].to_string();
        let kind = match &c[1] {
            "d" => Kind::Dir,
            "l" => {
                if let Some(i) = name.find(" -> ") {
                    name.truncate(i);
                }
                Kind::Link
            }
            _ => Kind::File,
        };
        if !usable(&name) {
            return None;
        }
        let mut e = Entry::new(name, kind, c["size"].parse().ok(), local_ms(date));
        e.rough = rough;
        e.perms = Some(mode_bits(&c["perms"]));
        e.owner = Some(c["owner"].split_whitespace().collect::<Vec<_>>().join(" ")).filter(|o| !o.is_empty());
        return Some(e);
    }
    if let Some(c) = DOS.captures(line) {
        let n = |i: usize| c[i].parse::<u32>().unwrap_or(0);
        let mut year = n(3) as i32;
        if year < 100 {
            year += if year < 70 { 2000 } else { 1900 };
        }
        let mut hour = n(4);
        match c.get(6).map(|m| m.as_str().to_ascii_uppercase()).as_deref() {
            Some("PM") if hour < 12 => hour += 12,
            Some("AM") if hour == 12 => hour = 0,
            _ => {}
        }
        let date = date(year, n(1), n(2), hour, n(5));
        let kind = if c[7].starts_with('<') { Kind::Dir } else { Kind::File };
        let name = c[8].to_string();
        if !usable(&name) {
            return None;
        }
        let mut e = Entry::new(name, kind, c[7].parse().ok(), local_ms(date));
        e.rough = 1;
        return Some(e);
    }
    None
}

/// `rwxr-x---` as bits.
fn mode_bits(text: &str) -> u32 {
    let mut bits = 0;
    for (i, c) in text.bytes().take(9).enumerate() {
        if c != b'-' && c != b'S' && c != b'T' {
            bits |= 0o400 >> i;
        }
        if matches!(c, b's' | b'S' | b't' | b'T') {
            bits |= 0o4000 >> (i / 3);
        }
    }
    bits
}

fn date(y: i32, m: u32, d: u32, h: u32, min: u32) -> Option<NaiveDateTime> {
    Some(NaiveDate::from_ymd_opt(y, m, d)?.and_time(NaiveTime::from_hms_opt(h, min, 0)?))
}

fn local_ms(d: Option<NaiveDateTime>) -> Option<i64> {
    Local.from_local_datetime(&d?).earliest().map(|d| d.timestamp_millis())
}

fn month_number(s: &str) -> Option<u32> {
    const M: [&str; 12] = [
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec",
    ];
    M.iter().position(|m| s.eq_ignore_ascii_case(m)).map(|i| i as u32 + 1)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ms(y: i32, m: u32, d: u32, h: u32, min: u32) -> Option<i64> {
        local_ms(date(y, m, d, h, min))
    }
    fn now() -> NaiveDateTime {
        date(2026, 3, 10, 12, 0).unwrap()
    }

    #[test]
    fn unix_lines() {
        let e = parse_list_at("-rw-r--r--   1 user  group   1234 Mar  9 08:05 мой файл.txt", now()).unwrap();
        assert_eq!((e.name.as_str(), e.kind, e.size), ("мой файл.txt", Kind::File, Some(1234)));
        assert_eq!((e.perms, e.owner.as_deref(), e.rough), (Some(0o644), Some("user group"), 1));
        assert_eq!(mode_bits("rwsr-xr-t"), 0o5755);
        assert_eq!(e.modified, ms(2026, 3, 9, 8, 5));

        // December seen in March is last year.
        let e = parse_list_at("drwxr-xr-x 2 0 0 4096 Dec 25 10:00 www", now()).unwrap();
        assert_eq!((e.kind, e.size, e.modified), (Kind::Dir, None, ms(2025, 12, 25, 10, 0)));

        let e = parse_list_at("lrwxrwxrwx 1 root root 7 Jan 01 2020 bin -> usr/bin", now()).unwrap();
        assert_eq!((e.name.as_str(), e.kind), ("bin", Kind::Link));

        // No group, an ISO date, a number in the name.
        let e = parse_list_at("-rw-r--r-- 1 owner 55 Jan 02 2021 2020 report", now()).unwrap();
        assert_eq!((e.name.as_str(), e.size), ("2020 report", Some(55)));
        let e = parse_list_at("-rw-r--r-- 1 u g 9 2024-05-06 07:08 a b", now()).unwrap();
        assert_eq!((e.name.as_str(), e.modified), ("a b", ms(2024, 5, 6, 7, 8)));
    }

    #[test]
    fn dos_lines() {
        let e = parse_list_at("02-03-25  01:30PM       <DIR>          Program Files", now()).unwrap();
        assert_eq!((e.name.as_str(), e.kind, e.modified), ("Program Files", Kind::Dir, ms(2025, 2, 3, 13, 30)));
        let e = parse_list_at("12-31-2024  12:01AM            98765 x.zip", now()).unwrap();
        assert_eq!((e.size, e.modified), (Some(98765), ms(2024, 12, 31, 0, 1)));
    }

    #[test]
    fn mlsd_lines() {
        let e = parse_mlsd("type=file;size=10;modify=20240506070809; a;b c.txt").unwrap();
        assert_eq!((e.name.as_str(), e.size, e.modified), ("a;b c.txt", Some(10), Some(1714979289000)));
        assert!(parse_mlsd("type=cdir;modify=20240506070809; .").is_none());
        assert_eq!(parse_mlsd("Type=OS.unix=slink:/x; l").unwrap().kind, Kind::Link);
    }

    #[test]
    fn junk_is_ignored() {
        assert!(parse_list("total 42").is_none());
        assert!(parse_list("drwxr-xr-x 2 0 0 4096 Dec 25 10:00 ..").is_none());
    }
}
