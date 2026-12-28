<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <b>English</b> ·
  <a href="docs/i18n/README.ru.md">Русский</a> ·
  <a href="docs/i18n/README.uk.md">Українська</a> ·
  <a href="docs/i18n/README.de.md">Deutsch</a> ·
  <a href="docs/i18n/README.es.md">Español</a> ·
  <a href="docs/i18n/README.fr.md">Français</a> ·
  <a href="docs/i18n/README.pt-BR.md">Português</a> ·
  <a href="docs/i18n/README.pl.md">Polski</a> ·
  <a href="docs/i18n/README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/assets/logo.svg" width="96" height="96" alt="Flux FTP logo">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>An FTP client that merges folders instead of losing files.</b><br>
  FTP, FTPS and SFTP, a transfer queue you can trust, and motion that shows where your files are going.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 languages">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Download for Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#features">Features</a>
  &nbsp;·&nbsp;
  <a href="#faq">FAQ</a>
  &nbsp;·&nbsp;
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <img src="docs/assets/hero.png" alt="Flux FTP sending files to a server" width="100%">
</p>

---

## Send a folder, keep everything else

Drop a folder on a server that already has one of the same name, and Flux FTP merges the two. New files are added, changed ones are replaced, and files that exist only on the server are never touched.

<p align="center">
  <img src="docs/assets/merge.png" alt="The question before files are replaced: 1 new, 3 changed, 4 identical" width="100%">
</p>

Before anything is replaced you see how many files are new, changed and identical, and choose once for all of them or file by file. A replacement is uploaded under a temporary name first, so the old file stays in place until the new one has arrived whole.

## Features

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS and SFTP</h3>Encryption is used whenever the server offers it, and a certificate or host key you have not seen before is shown to you first. Sign in with a password, a key file, or keys held by an SSH agent or Pageant.</td>
    <td width="50%" valign="top"><h3>Several servers at once</h3>Every server opens in a tab of its own. The server list has folders, colors, notes and bookmarks.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>A queue that survives</h3>Pause it, reorder it, set speed limits, or let the computer shut down when it is done. Interrupted transfers go on where they stopped, even after a restart.</td>
    <td width="50%" valign="top"><h3>Compare and browse together</h3>See what differs between the two sides by size or date, hide what is the same, and let both sides open the same folders in step.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Edit files on the server</h3>Press <kbd>F4</kbd>, change the file in your own editor and save it. Flux FTP notices and offers to upload it.</td>
    <td width="50%" valign="top"><h3>Search and filters</h3>Find files on the server or on your computer by name, size and date. Leave out <code>node_modules</code>, <code>.git</code> or masks of your own.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Motion with a purpose</h3>A wave runs between the computer and the server: its position is the progress, its height the speed. Files fly to where they land, and one switch turns the motion off.</td>
    <td width="50%" valign="top"><h3>Nine languages</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski and 简体中文, switched without a restart.</td>
  </tr>
</table>

Also here: folder trees, permissions for whole folders, SOCKS5 and HTTP proxies, active and passive mode, old servers that speak neither UTF-8 nor MLSD, a protocol log with your own commands, a light theme, and <code>ftp://</code>, <code>ftps://</code> and <code>sftp://</code> links.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/assets/compare.png" alt="What differs between the two sides"><p align="center"><sub>What differs between the two sides</sub></p></td>
    <td width="50%"><img src="docs/assets/server.png" alt="A new server"><p align="center"><sub>A new server</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/assets/light.png" alt="The light theme"><p align="center"><sub>The light theme</sub></p></td>
    <td width="50%"><img src="docs/assets/languages.png" alt="Settings"><p align="center"><sub>Settings</sub></p></td>
  </tr>
</table>

## Getting started

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | The installer. It installs for you alone and needs no administrator rights; a newer version installs over the old one. |
| **`FluxFTP-<version>-portable-win64.zip`** | The portable build. Unpack it anywhere and run `FluxFTP.exe`: servers and settings stay in its `Data` folder, passwords in Windows on that computer. |

Coming from FileZilla? On the first start Flux FTP finds its server list and offers to take it over, passwords included. FileZilla itself stays as it was.

**Requirements:** 64-bit Windows 10 (1809 or newer) or Windows 11.

## Keyboard shortcuts

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Send the selected files to the other side | <kbd>F2</kbd> | Rename |
| <kbd>Tab</kbd> | Switch sides | <kbd>F3</kbd> | Search |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | New tab / close the tab | <kbd>F4</kbd> | Edit |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | New server | <kbd>F5</kbd> | Refresh |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Type a path | <kbd>F7</kbd> | New folder |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Filter the list | <kbd>Del</kbd> | Delete |

## FAQ

<details>
<summary><b>Where are my passwords?</b></summary>
<br>
In the Windows Credential Manager, encrypted for your Windows account. They are never written to the server list or the log. You can also have Flux FTP ask for a password every time.
</details>

<details>
<summary><b>Can an upload delete files on my server?</b></summary>
<br>
No. An upload adds files and replaces the ones you agreed to replace. Files are deleted only when you select them and confirm.
</details>

<details>
<summary><b>Windows says the installer is “unrecognized”. Is it safe?</b></summary>
<br>
SmartScreen warns about new programs without a paid code-signing certificate, and Flux FTP does not have one yet. Compare the file’s SHA-256 with <code>SHA256SUMS.txt</code> in the release, then choose <i>More info</i> → <i>Run anyway</i>.
</details>

<details>
<summary><b>What is missing compared to FileZilla?</b></summary>
<br>
There is no ASCII mode: files always arrive byte for byte. Files cannot be dragged from a server straight into Explorer yet; drag them to the left side or press <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. There is no automatic update yet, and it runs on Windows only.
</details>

<details>
<summary><b>How do I remove it?</b></summary>
<br>
Open <i>Settings → Apps → Installed apps</i> in Windows and uninstall Flux FTP. It asks whether to delete your servers, settings and saved passwords as well.
</details>

## Build from source

You need Visual Studio 2022 Build Tools (C++), Qt 6.10.1 for MSVC 2022 and Rust (its version is pinned in [`rust-toolchain.toml`](rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

The program is then in `deploy\`. `scripts/release.ps1` makes the installer and the portable archive. The interface is in `src/app`, the core that speaks the protocols and runs the queue is in `core`, the installer in `src/installer`.

## Contributing

Bug reports, ideas and translations are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems privately, as [SECURITY.md](SECURITY.md) describes.

## Credits

Flux FTP belongs to the Flux family of apps, next to [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). It is built on:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## License

Flux FTP is free software under the [GNU General Public License v3.0 or later](LICENSE).
