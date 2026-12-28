<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.pt-BR.md">Português</a> ·
  <b>Polski</b> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Logo Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>Klient FTP, który scala foldery, zamiast gubić pliki.</b><br>
  FTP, FTPS i SFTP, niezawodna kolejka transferów i ruch, który pokazuje, dokąd trafiają pliki.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Najnowsza wersja"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 języków">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Pobierz dla Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#funkcje">Funkcje</a>
  &nbsp;·&nbsp;
  <a href="#pytania-i-odpowiedzi">Pytania i odpowiedzi</a>
  &nbsp;·&nbsp;
  <a href="#budowanie-ze-źródeł">Budowanie ze źródeł</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP wysyła pliki na serwer" width="100%">
</p>

---

## Wyślij folder, zachowaj całą resztę

Upuść folder na serwer, na którym jest już folder o tej samej nazwie, a Flux FTP je scali. Nowe pliki zostaną dodane, zmienione zastąpione, a plików, które są tylko na serwerze, nikt nie ruszy.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="Pytanie przed zastąpieniem: 1 nowy, 3 zmienione, 4 identyczne" width="100%">
</p>

Zanim cokolwiek zostanie zastąpione, widzisz, ile plików jest nowych, zmienionych i identycznych. Decydujesz raz dla wszystkich albo plik po pliku. Nowa wersja jest najpierw wysyłana pod tymczasową nazwą, więc stary plik zostaje na miejscu, dopóki nowy nie dotrze w całości.

## Funkcje

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS i SFTP</h3>Szyfrowanie jest używane zawsze, gdy serwer je oferuje, a nieznany certyfikat lub klucz serwera najpierw zobaczysz. Zalogujesz się hasłem, plikiem klucza albo kluczami z agenta SSH lub Pageant.</td>
    <td width="50%" valign="top"><h3>Kilka serwerów naraz</h3>Każdy serwer otwiera się we własnej karcie. Lista serwerów ma foldery, kolory, notatki i zakładki.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Kolejka, która nie ginie</h3>Możesz ją wstrzymać, zmienić kolejność, ograniczyć prędkość albo wyłączyć komputer po zakończeniu. Przerwane transfery ruszają od miejsca, w którym stanęły, nawet po ponownym uruchomieniu.</td>
    <td width="50%" valign="top"><h3>Porównywanie i wspólne przeglądanie</h3>Zobacz, czym różnią się strony pod względem rozmiaru lub daty, ukryj to, co jednakowe, i otwieraj te same foldery po obu stronach naraz.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Edycja plików na serwerze</h3>Naciśnij <kbd>F4</kbd>, zmień plik we własnym edytorze i zapisz. Flux FTP to zauważy i zaproponuje wysłanie.</td>
    <td width="50%" valign="top"><h3>Wyszukiwanie i filtry</h3>Szukaj plików na serwerze lub na komputerze według nazwy, rozmiaru i daty. Pomijaj <code>node_modules</code>, <code>.git</code> albo własne maski.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Ruch, który ma sens</h3>Między komputerem a serwerem biegnie fala: jej położenie to postęp, a wysokość to prędkość. Pliki lecą tam, gdzie wylądują, a jeden przełącznik wyłącza to wszystko.</td>
    <td width="50%" valign="top"><h3>Dziewięć języków</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski i 简体中文, bez ponownego uruchamiania.</td>
  </tr>
</table>

Są też drzewa folderów, uprawnienia dla całych folderów, serwery proxy SOCKS5 i HTTP, tryb aktywny i pasywny, obsługa starych serwerów bez UTF-8 i MLSD, dziennik protokołu z własnymi poleceniami, jasny motyw oraz odnośniki <code>ftp://</code>, <code>ftps://</code> i <code>sftp://</code>.

## Zrzuty ekranu

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="Czym różnią się obie strony"><p align="center"><sub>Czym różnią się obie strony</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Nowy serwer"><p align="center"><sub>Nowy serwer</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="Jasny motyw"><p align="center"><sub>Jasny motyw</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Ustawienia"><p align="center"><sub>Ustawienia</sub></p></td>
  </tr>
</table>

## Pierwsze kroki

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | Instalator. Instaluje program tylko dla Ciebie i nie wymaga uprawnień administratora; nowsza wersja instaluje się na starej. |
| **`FluxFTP-<version>-portable-win64.zip`** | Wersja przenośna. Rozpakuj ją w dowolnym miejscu i uruchom `FluxFTP.exe`: serwery i ustawienia zostają w folderze `Data`, a hasła w systemie Windows na tym komputerze. |

Przechodzisz z FileZilli? Przy pierwszym uruchomieniu Flux FTP znajdzie jej listę serwerów i zaproponuje przejęcie jej razem z hasłami. Sama FileZilla pozostanie bez zmian.

**Wymagania:** 64-bitowy Windows 10 (1809 lub nowszy) albo Windows 11.

## Skróty klawiszowe

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Prześlij zaznaczone na drugą stronę | <kbd>F2</kbd> | Zmień nazwę |
| <kbd>Tab</kbd> | Przejdź na drugą stronę | <kbd>F3</kbd> | Szukaj |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Nowa karta / zamknij kartę | <kbd>F4</kbd> | Edytuj |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Nowy serwer | <kbd>F5</kbd> | Odśwież |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Wpisz ścieżkę | <kbd>F7</kbd> | Nowy folder |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Filtruj listę | <kbd>Del</kbd> | Usuń |

## Pytania i odpowiedzi

<details>
<summary><b>Gdzie są moje hasła?</b></summary>
<br>
W Menedżerze poświadczeń systemu Windows, zaszyfrowane dla Twojego konta. Nigdy nie trafiają na listę serwerów ani do dziennika. Flux FTP może też pytać o hasło za każdym razem.
</details>

<details>
<summary><b>Czy wysyłanie może usunąć pliki na serwerze?</b></summary>
<br>
Nie. Wysyłanie dodaje pliki i zastępuje te, na których zastąpienie się zgodzisz. Usuwane jest tylko to, co samodzielnie zaznaczysz i potwierdzisz.
</details>

<details>
<summary><b>Windows twierdzi, że instalator jest nierozpoznany. Czy jest bezpieczny?</b></summary>
<br>
SmartScreen ostrzega przed nowymi programami bez płatnego certyfikatu, a Flux FTP jeszcze go nie ma. Porównaj SHA-256 pliku z <code>SHA256SUMS.txt</code> w wydaniu, a potem wybierz <i>Więcej informacji</i> → <i>Uruchom mimo to</i>.
</details>

<details>
<summary><b>Czego brakuje w porównaniu z FileZillą?</b></summary>
<br>
Nie ma trybu ASCII: pliki zawsze docierają bajt po bajcie. Na razie nie można przeciągnąć pliku z serwera prosto do Eksploratora; przeciągnij go na lewą stronę albo naciśnij <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. Nie ma jeszcze automatycznych aktualizacji, a program działa tylko w systemie Windows.
</details>

<details>
<summary><b>Jak usunąć program?</b></summary>
<br>
Otwórz w Windows <i>Ustawienia → Aplikacje → Zainstalowane aplikacje</i> i odinstaluj Flux FTP. Program zapyta, czy usunąć także serwery, ustawienia i zapisane hasła.
</details>

## Budowanie ze źródeł

Potrzebne są Visual Studio 2022 Build Tools (C++), Qt 6.10.1 dla MSVC 2022 i Rust (wersja jest ustalona w [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

Gotowy program znajdzie się w `deploy\`. `scripts/release.ps1` tworzy instalator i archiwum przenośne. Interfejs jest w `src/app`, rdzeń z protokołami i kolejką w `core`, a instalator w `src/installer`.

## Jak pomóc

Zgłoszenia błędów, pomysły i tłumaczenia są mile widziane: zobacz [CONTRIBUTING.md](../../CONTRIBUTING.md). Problemy z bezpieczeństwem zgłaszaj prywatnie, jak opisuje [SECURITY.md](../../SECURITY.md).

## Podziękowania

Flux FTP należy do rodziny aplikacji Flux, obok [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Opiera się na:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Licencja

Flux FTP to wolne oprogramowanie na [Powszechnej Licencji Publicznej GNU v3.0 lub nowszej](../../LICENSE).
