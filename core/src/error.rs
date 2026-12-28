use crate::msg;
use crate::msg::Msg;
use std::io;

#[derive(Debug, Clone)]
pub enum Error {
    /// The connection is gone or never came up.
    Io(Msg),
    /// An FTP server said no.
    Reply(u32, String),
    /// An SFTP server said no.
    Refused(Msg),
    Login(Msg),
    /// A password (or a key's passphrase) has to be typed in first.
    Password(Msg),
    /// The server's certificate or host key is not one we know.
    Identity { ssh: bool, fingerprint: String, changed: bool },
    /// The password would travel unencrypted. `downgrade`: this server used to encrypt.
    Insecure { downgrade: bool },
    Cancelled,
    Other(Msg),
}

pub type Result<T> = std::result::Result<T, Error>;

impl Error {
    pub fn msg(&self) -> Msg {
        match self {
            Error::Io(m) | Error::Other(m) | Error::Refused(m) | Error::Password(m) => m.clone(),
            Error::Reply(code, text) => match code {
                550 | 553 => msg!("The server refused: %1", text),
                452 | 552 => msg!("The server is out of space: %1", text),
                _ => msg!("The server answered %1: %2", code.to_string(), text),
            },
            Error::Login(m) => msg!("The server did not accept the user name or password. Its answer: %1", m.clone()),
            Error::Identity { ssh: false, .. } => msg!("The server's certificate could not be verified"),
            Error::Identity { ssh: true, .. } => msg!("This server's key is not known yet"),
            Error::Insecure { downgrade: false } => msg!("The server does not support encryption"),
            Error::Insecure { downgrade: true } => msg!("The server used to encrypt the connection and now refuses to"),
            Error::Cancelled => msg!("Cancelled"),
        }
    }

    /// Worth reconnecting and trying again.
    pub fn is_transient(&self) -> bool {
        matches!(self, Error::Io(_) | Error::Reply(421 | 425 | 426, _))
    }
    /// The server turned the request down, and the connection is fine.
    pub fn keeps_connection(&self) -> bool {
        matches!(self, Error::Refused(_)) || matches!(self, Error::Reply(c, _) if *c != 421)
    }
}

impl From<io::Error> for Error {
    fn from(e: io::Error) -> Self {
        use io::ErrorKind::*;
        Error::Io(match e.kind() {
            TimedOut | WouldBlock => msg!("The server did not answer in time"),
            ConnectionRefused => msg!("The server does not accept connections on this port"),
            ConnectionReset | ConnectionAborted | UnexpectedEof | BrokenPipe | NotConnected => {
                msg!("The connection was lost")
            }
            HostUnreachable | NetworkUnreachable => msg!("The server cannot be reached: no network"),
            _ => Msg::raw(e.to_string()),
        })
    }
}
