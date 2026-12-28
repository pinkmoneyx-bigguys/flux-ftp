//! Text for people. The core never decides on a language: it hands over an English template with
//! `%1`, `%2`… and what to put there, and the interface translates the template.
//! `scripts/core-messages.py` collects the templates for the translators.

use serde::{Deserialize, Serialize};
use std::borrow::Cow;
use std::fmt;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Msg {
    #[serde(rename = "t")]
    pub template: Cow<'static, str>,
    #[serde(rename = "a", default, skip_serializing_if = "Vec::is_empty")]
    pub args: Vec<Arg>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum Arg {
    Text(String),
    Msg(Msg),
}

impl From<&str> for Arg {
    fn from(s: &str) -> Self {
        Arg::Text(s.to_string())
    }
}
impl From<&String> for Arg {
    fn from(s: &String) -> Self {
        Arg::Text(s.clone())
    }
}
impl From<String> for Arg {
    fn from(s: String) -> Self {
        Arg::Text(s)
    }
}
impl From<Msg> for Arg {
    fn from(m: Msg) -> Self {
        Arg::Msg(m)
    }
}

impl Msg {
    /// Someone else's words, shown as they are.
    pub fn raw(text: impl Into<String>) -> Msg {
        Msg { template: "%1".into(), args: vec![Arg::Text(text.into())] }
    }
}

/// English text, for the log and for tests.
impl fmt::Display for Msg {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        let mut rest = self.template.as_ref();
        while let Some(i) = rest.find('%') {
            f.write_str(&rest[..i])?;
            let arg = rest[i + 1..].chars().next().and_then(|c| c.to_digit(10));
            match arg.and_then(|n| self.args.get((n as usize).wrapping_sub(1))) {
                Some(Arg::Text(s)) => f.write_str(s)?,
                Some(Arg::Msg(m)) => m.fmt(f)?,
                None => f.write_str(&rest[i..(i + 2).min(rest.len())])?,
            }
            rest = rest.get(i + 2..).unwrap_or("");
        }
        f.write_str(rest)
    }
}

#[macro_export]
macro_rules! msg {
    ($t:literal $(, $a:expr)* $(,)?) => {
        $crate::msg::Msg { template: std::borrow::Cow::Borrowed($t), args: vec![$($crate::msg::Arg::from($a)),*] }
    };
}

#[cfg(test)]
mod tests {
    #[test]
    fn templates_nest() {
        let inner = msg!("The disk is full");
        assert_eq!(msg!("Could not write “%1”. %2", "a%1.txt", inner).to_string(), "Could not write “a%1.txt”. The disk is full");
        assert_eq!(msg!("100%").to_string(), "100%");
    }
}
