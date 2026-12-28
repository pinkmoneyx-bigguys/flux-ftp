<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <b>Русский</b> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.pt-BR.md">Português</a> ·
  <a href="README.pl.md">Polski</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Логотип Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>FTP-клиент, который сливает папки, а не теряет файлы.</b><br>
  FTP, FTPS и SFTP, надёжная очередь передач и анимация, по которой видно, куда летят файлы.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Последняя версия"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 языков">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Скачать для Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#возможности">Возможности</a>
  &nbsp;·&nbsp;
  <a href="#вопросы-и-ответы">Вопросы и ответы</a>
  &nbsp;·&nbsp;
  <a href="#сборка-из-исходников">Сборка из исходников</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP отправляет файлы на сервер" width="100%">
</p>

---

## Отправьте папку — остальное останется на месте

Перетащите папку на сервер, где уже есть папка с таким именем, и Flux FTP объединит их. Новые файлы добавятся, изменённые заменятся, а файлы, которые есть только на сервере, никто не тронет.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="Вопрос перед заменой: 1 новый файл, 3 изменённых, 4 одинаковых" width="100%">
</p>

Перед заменой видно, сколько файлов новых, изменённых и одинаковых. Решить можно один раз для всех или по каждому файлу. Замена сначала загружается под временным именем, поэтому старый файл остаётся на месте, пока новый не придёт целиком.

## Возможности

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS и SFTP</h3>Шифрование включается всегда, когда его поддерживает сервер. Незнакомый сертификат или ключ сервера сначала покажут вам. Войти можно по паролю, файлу ключа или ключам из SSH-агента и Pageant.</td>
    <td width="50%" valign="top"><h3>Несколько серверов сразу</h3>Каждый сервер открывается в своей вкладке. В списке серверов есть папки, цвета, заметки и закладки.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Очередь, которая не теряется</h3>Её можно приостановить, переставить, ограничить по скорости или выключить компьютер, когда всё передано. Прерванные передачи продолжаются с того же места, даже после перезапуска.</td>
    <td width="50%" valign="top"><h3>Сравнение и синхронный просмотр</h3>Видно, чем отличаются стороны по размеру или дате. Одинаковое можно скрыть, а папки открывать сразу с обеих сторон.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Правка файлов на сервере</h3>Нажмите <kbd>F4</kbd>, измените файл в своём редакторе и сохраните. Flux FTP это заметит и предложит загрузить его обратно.</td>
    <td width="50%" valign="top"><h3>Поиск и фильтры</h3>Ищите файлы на сервере или на компьютере по имени, размеру и дате. Исключайте <code>node_modules</code>, <code>.git</code> или свои маски.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Анимация со смыслом</h3>Между компьютером и сервером бежит волна: её положение показывает прогресс, высота — скорость. Файлы прилетают туда, где окажутся. Всё это отключается одним переключателем.</td>
    <td width="50%" valign="top"><h3>Девять языков</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski и 简体中文. Язык меняется без перезапуска.</td>
  </tr>
</table>

Ещё есть деревья папок, права сразу на целые папки, прокси SOCKS5 и HTTP, активный и пассивный режимы, поддержка старых серверов без UTF-8 и MLSD, журнал протокола со своими командами, светлая тема и ссылки <code>ftp://</code>, <code>ftps://</code> и <code>sftp://</code>.

## Снимки экрана

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="Чем отличаются две стороны"><p align="center"><sub>Чем отличаются две стороны</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Новый сервер"><p align="center"><sub>Новый сервер</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="Светлая тема"><p align="center"><sub>Светлая тема</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Настройки"><p align="center"><sub>Настройки</sub></p></td>
  </tr>
</table>

## Как начать

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | Установщик. Ставит программу только для вас, права администратора не нужны; новые версии ставятся прямо из программы: <i>Настройки → О приложении</i>. |
| **`FluxFTP-<version>-portable-win64.zip`** | Переносная версия. Распакуйте куда угодно и запустите `FluxFTP.exe`: серверы и настройки хранятся в её папке `Data`, а пароли — в Windows на этом компьютере. |

Переходите с FileZilla? При первом запуске Flux FTP найдёт её список серверов и предложит перенести его вместе с паролями. Сама FileZilla останется как была.

**Требования:** 64-разрядная Windows 10 (1809 или новее) или Windows 11.

## Горячие клавиши

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Передать выбранное на другую сторону | <kbd>F2</kbd> | Переименовать |
| <kbd>Tab</kbd> | Перейти на другую сторону | <kbd>F3</kbd> | Поиск |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Новая вкладка / закрыть вкладку | <kbd>F4</kbd> | Править |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Новый сервер | <kbd>F5</kbd> | Обновить |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Ввести путь | <kbd>F7</kbd> | Новая папка |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Отфильтровать список | <kbd>Del</kbd> | Удалить |

## Вопросы и ответы

<details>
<summary><b>Где хранятся пароли?</b></summary>
<br>
В диспетчере учётных данных Windows, зашифрованные для вашей учётной записи. В список серверов и журнал они не попадают. Можно сделать и так, чтобы Flux FTP спрашивал пароль каждый раз.
</details>

<details>
<summary><b>Может ли загрузка удалить файлы на сервере?</b></summary>
<br>
Нет. Загрузка добавляет файлы и заменяет те, на замену которых вы согласились. Удаляется только то, что вы сами выбрали и подтвердили.
</details>

<details>
<summary><b>Windows говорит, что установщик «неопознан». Это безопасно?</b></summary>
<br>
SmartScreen предупреждает о новых программах без платной подписи, а у Flux FTP её пока нет. Сверьте SHA-256 файла с <code>SHA256SUMS.txt</code> в выпуске, затем нажмите <i>Подробнее</i> → <i>Выполнить в любом случае</i>.
</details>

<details>
<summary><b>Чего нет по сравнению с FileZilla?</b></summary>
<br>
Нет режима ASCII: файлы всегда передаются байт в байт. Пока нельзя перетащить файл с сервера прямо в Проводник: перетащите его на левую сторону или нажмите <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. Программа работает только в Windows.
</details>

<details>
<summary><b>Как удалить программу?</b></summary>
<br>
Откройте в Windows <i>Параметры → Приложения → Установленные приложения</i> и удалите Flux FTP. Программа спросит, удалить ли заодно серверы, настройки и сохранённые пароли.
</details>

## Сборка из исходников

Нужны Visual Studio 2022 Build Tools (C++), Qt 6.10.1 для MSVC 2022 и Rust (версия закреплена в [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

Готовая программа появится в `deploy\`. Установщик и переносной архив собирает `scripts/release.ps1`. Интерфейс лежит в `src/app`, ядро с протоколами и очередью — в `core`, установщик — в `src/installer`.

## Как помочь

Сообщения об ошибках, идеи и переводы приветствуются: см. [CONTRIBUTING.md](../../CONTRIBUTING.md). О проблемах безопасности сообщайте, пожалуйста, лично, как описано в [SECURITY.md](../../SECURITY.md).

## Благодарности

Flux FTP входит в семейство приложений Flux вместе с [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Программа построена на:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Лицензия

Flux FTP — свободная программа под лицензией [GNU General Public License v3.0 или новее](../../LICENSE).
