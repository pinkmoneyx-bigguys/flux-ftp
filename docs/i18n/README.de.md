<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <b>Deutsch</b> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.pt-BR.md">Português</a> ·
  <a href="README.pl.md">Polski</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Logo von Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>Ein FTP-Client, der Ordner zusammenführt, statt Dateien zu verlieren.</b><br>
  FTP, FTPS und SFTP, eine verlässliche Warteschlange und Bewegung, die zeigt, wohin Ihre Dateien gehen.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Neueste Version"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 Sprachen">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Für Windows herunterladen</b></a>
  &nbsp;·&nbsp;
  <a href="#funktionen">Funktionen</a>
  &nbsp;·&nbsp;
  <a href="#häufige-fragen">Häufige Fragen</a>
  &nbsp;·&nbsp;
  <a href="#aus-dem-quellcode-bauen">Aus dem Quellcode bauen</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP sendet Dateien an einen Server" width="100%">
</p>

---

## Ordner senden, alles andere behalten

Ziehen Sie einen Ordner auf einen Server, der schon einen gleichnamigen hat, und Flux FTP führt beide zusammen. Neue Dateien kommen hinzu, geänderte werden ersetzt, und Dateien, die es nur auf dem Server gibt, bleiben unberührt.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="Die Frage vor dem Ersetzen: 1 neu, 3 geändert, 4 identisch" width="100%">
</p>

Bevor etwas ersetzt wird, sehen Sie, wie viele Dateien neu, geändert und identisch sind, und entscheiden einmal für alle oder Datei für Datei. Ein Ersatz wird zuerst unter einem vorläufigen Namen hochgeladen, sodass die alte Datei bleibt, bis die neue vollständig angekommen ist.

## Funktionen

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS und SFTP</h3>Verschlüsselt wird immer, wenn der Server es anbietet. Ein unbekanntes Zertifikat oder ein unbekannter Serverschlüssel wird Ihnen zuerst gezeigt. Anmelden können Sie sich mit Passwort, Schlüsseldatei oder Schlüsseln aus einem SSH-Agenten oder Pageant.</td>
    <td width="50%" valign="top"><h3>Mehrere Server zugleich</h3>Jeder Server öffnet sich in einem eigenen Tab. Die Serverliste kennt Ordner, Farben, Notizen und Lesezeichen.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Eine Warteschlange, die bleibt</h3>Halten Sie sie an, ordnen Sie sie um, begrenzen Sie das Tempo oder lassen Sie den Computer am Ende herunterfahren. Unterbrochene Übertragungen gehen dort weiter, wo sie aufgehört haben, auch nach einem Neustart.</td>
    <td width="50%" valign="top"><h3>Vergleichen und gemeinsam blättern</h3>Sehen Sie, was sich nach Größe oder Datum unterscheidet, blenden Sie Gleiches aus und öffnen Sie dieselben Ordner auf beiden Seiten zugleich.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Dateien auf dem Server bearbeiten</h3>Drücken Sie <kbd>F4</kbd>, ändern Sie die Datei in Ihrem Editor und speichern Sie. Flux FTP bemerkt das und bietet an, sie hochzuladen.</td>
    <td width="50%" valign="top"><h3>Suche und Filter</h3>Finden Sie Dateien auf dem Server oder dem Computer nach Name, Größe und Datum. Lassen Sie <code>node_modules</code>, <code>.git</code> oder eigene Masken aus.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Bewegung mit Sinn</h3>Zwischen Computer und Server läuft eine Welle: Ihre Position ist der Fortschritt, ihre Höhe das Tempo. Dateien fliegen dorthin, wo sie landen. Ein Schalter stellt das alles ab.</td>
    <td width="50%" valign="top"><h3>Neun Sprachen</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski und 简体中文, umschaltbar ohne Neustart.</td>
  </tr>
</table>

Außerdem: Ordnerbäume, Rechte für ganze Ordner, SOCKS5- und HTTP-Proxys, aktiver und passiver Modus, alte Server ohne UTF-8 und MLSD, ein Protokoll mit eigenen Befehlen, ein helles Design und Links mit <code>ftp://</code>, <code>ftps://</code> und <code>sftp://</code>.

## Bildschirmfotos

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="Worin sich die beiden Seiten unterscheiden"><p align="center"><sub>Worin sich die beiden Seiten unterscheiden</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Ein neuer Server"><p align="center"><sub>Ein neuer Server</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="Das helle Design"><p align="center"><sub>Das helle Design</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Einstellungen"><p align="center"><sub>Einstellungen</sub></p></td>
  </tr>
</table>

## Erste Schritte

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | Das Installationsprogramm. Es installiert nur für Sie und braucht keine Administratorrechte; eine neuere Version wird über die alte installiert. |
| **`FluxFTP-<version>-portable-win64.zip`** | Die portable Version. Entpacken Sie sie an einen beliebigen Ort und starten Sie `FluxFTP.exe`: Server und Einstellungen bleiben im Ordner `Data`, Passwörter in Windows auf diesem Computer. |

Sie kommen von FileZilla? Beim ersten Start findet Flux FTP dessen Serverliste und bietet an, sie samt Passwörtern zu übernehmen. FileZilla selbst bleibt, wie es war.

**Voraussetzungen:** Windows 10 (1809 oder neuer) oder Windows 11, 64 Bit.

## Tastenkürzel

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Auswahl auf die andere Seite übertragen | <kbd>F2</kbd> | Umbenennen |
| <kbd>Tab</kbd> | Seite wechseln | <kbd>F3</kbd> | Suchen |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Neuer Tab / Tab schließen | <kbd>F4</kbd> | Bearbeiten |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Neuer Server | <kbd>F5</kbd> | Aktualisieren |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Pfad eingeben | <kbd>F7</kbd> | Neuer Ordner |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Liste filtern | <kbd>Del</kbd> | Löschen |

## Häufige Fragen

<details>
<summary><b>Wo liegen meine Passwörter?</b></summary>
<br>
In der Windows-Anmeldeinformationsverwaltung, verschlüsselt für Ihr Windows-Konto. In die Serverliste oder das Protokoll gelangen sie nie. Flux FTP kann das Passwort auch jedes Mal erfragen.
</details>

<details>
<summary><b>Kann ein Upload Dateien auf meinem Server löschen?</b></summary>
<br>
Nein. Ein Upload fügt Dateien hinzu und ersetzt die, deren Ersetzen Sie zugestimmt haben. Gelöscht wird nur, was Sie selbst auswählen und bestätigen.
</details>

<details>
<summary><b>Windows nennt das Installationsprogramm „unbekannt“. Ist es sicher?</b></summary>
<br>
SmartScreen warnt vor neuen Programmen ohne kostenpflichtige Signatur, und Flux FTP hat noch keine. Vergleichen Sie die SHA-256 der Datei mit <code>SHA256SUMS.txt</code> in der Veröffentlichung und wählen Sie dann <i>Weitere Informationen</i> → <i>Trotzdem ausführen</i>.
</details>

<details>
<summary><b>Was fehlt gegenüber FileZilla?</b></summary>
<br>
Es gibt keinen ASCII-Modus: Dateien kommen immer Byte für Byte an. Noch lassen sich Dateien nicht vom Server direkt in den Explorer ziehen; ziehen Sie sie auf die linke Seite oder drücken Sie <kbd>Strg</kbd> + <kbd>Enter</kbd>. Automatische Updates gibt es noch nicht, und das Programm läuft nur unter Windows.
</details>

<details>
<summary><b>Wie entferne ich es?</b></summary>
<br>
Öffnen Sie in Windows <i>Einstellungen → Apps → Installierte Apps</i> und deinstallieren Sie Flux FTP. Dabei werden Sie gefragt, ob auch Server, Einstellungen und gespeicherte Passwörter gelöscht werden sollen.
</details>

## Aus dem Quellcode bauen

Sie brauchen die Visual Studio 2022 Build Tools (C++), Qt 6.10.1 für MSVC 2022 und Rust (die Version steht in [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

Das Programm liegt danach in `deploy\`. `scripts/release.ps1` erstellt das Installationsprogramm und das portable Archiv. Die Oberfläche liegt in `src/app`, der Kern mit Protokollen und Warteschlange in `core`, das Installationsprogramm in `src/installer`.

## Mitmachen

Fehlermeldungen, Ideen und Übersetzungen sind willkommen: siehe [CONTRIBUTING.md](../../CONTRIBUTING.md). Sicherheitsprobleme melden Sie bitte vertraulich, wie in [SECURITY.md](../../SECURITY.md) beschrieben.

## Dank

Flux FTP gehört zur App-Familie Flux, neben [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Es baut auf:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Lizenz

Flux FTP ist freie Software unter der [GNU General Public License v3.0 oder neuer](../../LICENSE).
