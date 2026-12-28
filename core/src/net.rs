//! Opening TCP connections, straight or through a proxy.

use crate::config::{Proxy, config, timeout};
use crate::error::{Error, Result};
use crate::msg;
use base64::Engine;
use std::io::{Read, Write};
use std::net::{IpAddr, TcpStream, ToSocketAddrs};

fn direct(host: &str, port: u16) -> Result<TcpStream> {
    let unknown = || Error::Io(msg!("The address “%1” was not found", host));
    let mut last = unknown();
    for addr in (host, port).to_socket_addrs().map_err(|_| unknown())? {
        match TcpStream::connect_timeout(&addr, timeout()) {
            Ok(s) => return Ok(s),
            Err(e) => last = e.into(),
        }
    }
    Err(last)
}

pub fn dial(host: &str, port: u16) -> Result<TcpStream> {
    let proxy = &config().proxy;
    let mut s = match proxy.kind.as_str() {
        "" => direct(host, port)?,
        _ => direct(&proxy.host, proxy.port)
            .map_err(|e| Error::Io(msg!("The proxy server cannot be reached. %1", e.msg())))?,
    };
    s.set_read_timeout(Some(timeout()))?;
    s.set_write_timeout(Some(timeout()))?;
    s.set_nodelay(true)?;
    match proxy.kind.as_str() {
        "socks5" => socks5(&mut s, proxy, host, port)?,
        "http" => http(&mut s, proxy, host, port)?,
        _ => {}
    }
    Ok(s)
}

fn refused(why: impl Into<String>) -> Error {
    Error::Other(msg!("The proxy server refused: %1", why.into()))
}

fn socks5(s: &mut TcpStream, p: &Proxy, host: &str, port: u16) -> Result<()> {
    s.write_all(if p.user.is_empty() { &[5, 1, 0] } else { &[5, 2, 0, 2] })?;
    let mut two = [0u8; 2];
    s.read_exact(&mut two)?;
    match two {
        [5, 0] => {}
        [5, 2] => {
            let (u, w) = (p.user.as_bytes(), p.password.as_bytes());
            if u.len() > 255 || w.len() > 255 {
                return Err(refused("credentials are too long"));
            }
            s.write_all(&[&[1, u.len() as u8], u, &[w.len() as u8], w].concat())?;
            s.read_exact(&mut two)?;
            if two[1] != 0 {
                return Err(refused("authentication failed"));
            }
        }
        _ => return Err(refused("no acceptable authentication method")),
    }
    let mut ask = vec![5, 1, 0];
    match host.parse::<IpAddr>() {
        Ok(IpAddr::V4(a)) => ask.extend([&[1u8][..], &a.octets()].concat()),
        Ok(IpAddr::V6(a)) => ask.extend([&[4u8][..], &a.octets()].concat()),
        Err(_) if host.len() < 256 => ask.extend([&[3, host.len() as u8], host.as_bytes()].concat()),
        Err(_) => return Err(refused("the address is too long")),
    }
    ask.extend(port.to_be_bytes());
    s.write_all(&ask)?;
    let mut head = [0u8; 4];
    s.read_exact(&mut head)?;
    if head[1] != 0 {
        let why = ["", "general failure", "not allowed", "network unreachable", "host unreachable", "connection refused", "timed out"];
        return Err(refused(*why.get(head[1] as usize).unwrap_or(&"unknown error")));
    }
    let rest = match head[3] {
        1 => 4,
        4 => 16,
        _ => {
            let mut n = [0u8];
            s.read_exact(&mut n)?;
            n[0] as usize
        }
    };
    s.read_exact(&mut vec![0u8; rest + 2])?;
    Ok(())
}

fn http(s: &mut TcpStream, p: &Proxy, host: &str, port: u16) -> Result<()> {
    if host.contains(['\r', '\n', ' ']) {
        return Err(refused("bad address"));
    }
    let to = if host.contains(':') { format!("[{host}]:{port}") } else { format!("{host}:{port}") };
    let mut ask = format!("CONNECT {to} HTTP/1.1\r\nHost: {to}\r\n");
    if !p.user.is_empty() {
        let code = base64::engine::general_purpose::STANDARD.encode(format!("{}:{}", p.user, p.password));
        ask += &format!("Proxy-Authorization: Basic {code}\r\n");
    }
    s.write_all((ask + "\r\n").as_bytes())?;
    // One byte at a time: what follows the headers already belongs to the server.
    let (mut head, mut b) = (vec![], [0u8]);
    while !head.ends_with(b"\r\n\r\n") {
        s.read_exact(&mut b)?;
        head.push(b[0]);
        if head.len() > 16 * 1024 {
            return Err(refused("not an HTTP proxy"));
        }
    }
    let head = String::from_utf8_lossy(&head).into_owned();
    let line = head.lines().next().unwrap_or("");
    match line.split(' ').nth(1) {
        Some(code) if code.starts_with('2') => Ok(()),
        _ => Err(refused(line)),
    }
}
