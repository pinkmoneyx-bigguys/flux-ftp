<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <b>Українська</b> ·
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
  <b>FTP-клієнт, який об’єднує папки, а не губить файли.</b><br>
  FTP, FTPS і SFTP, надійна черга передавань і анімація, з якої видно, куди летять файли.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Остання версія"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 мов">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Завантажити для Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#можливості">Можливості</a>
  &nbsp;·&nbsp;
  <a href="#запитання-й-відповіді">Запитання й відповіді</a>
  &nbsp;·&nbsp;
  <a href="#збирання-з-вихідного-коду">Збирання з вихідного коду</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP надсилає файли на сервер" width="100%">
</p>

---

## Надішліть папку — решта залишиться на місці

Перетягніть папку на сервер, де вже є папка з такою назвою, і Flux FTP об’єднає їх. Нові файли додадуться, змінені заміняться, а файлів, які є лише на сервері, ніхто не зачепить.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="Запитання перед заміною: 1 новий файл, 3 змінені, 4 однакові" width="100%">
</p>

Перед заміною видно, скільки файлів нових, змінених і однакових. Вирішити можна один раз для всіх або щодо кожного файлу. Заміна спершу завантажується під тимчасовою назвою, тому старий файл залишається на місці, доки новий не надійде повністю.

## Можливості

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS і SFTP</h3>Шифрування вмикається завжди, коли його підтримує сервер. Незнайомий сертифікат або ключ сервера спершу покажуть вам. Увійти можна за паролем, файлом ключа або ключами з SSH-агента чи Pageant.</td>
    <td width="50%" valign="top"><h3>Кілька серверів одразу</h3>Кожен сервер відкривається у власній вкладці. У списку серверів є папки, кольори, нотатки й закладки.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Черга, яка не губиться</h3>Її можна призупинити, переставити, обмежити за швидкістю або вимкнути комп’ютер, коли все передано. Перервані передавання тривають з того самого місця, навіть після перезапуску.</td>
    <td width="50%" valign="top"><h3>Порівняння й синхронний перегляд</h3>Видно, чим відрізняються сторони за розміром або датою. Однакове можна сховати, а папки відкривати одразу з обох боків.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Редагування файлів на сервері</h3>Натисніть <kbd>F4</kbd>, змініть файл у своєму редакторі та збережіть. Flux FTP це помітить і запропонує завантажити його назад.</td>
    <td width="50%" valign="top"><h3>Пошук і фільтри</h3>Шукайте файли на сервері або на комп’ютері за назвою, розміром і датою. Вилучайте <code>node_modules</code>, <code>.git</code> або власні маски.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Анімація зі змістом</h3>Між комп’ютером і сервером біжить хвиля: її положення показує поступ, висота — швидкість. Файли прилітають туди, де опиняться. Усе це вимикається одним перемикачем.</td>
    <td width="50%" valign="top"><h3>Дев’ять мов</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski і 简体中文. Мова змінюється без перезапуску.</td>
  </tr>
</table>

Ще є дерева папок, права одразу на цілі папки, проксі SOCKS5 і HTTP, активний і пасивний режими, підтримка старих серверів без UTF-8 і MLSD, журнал протоколу з власними командами, світла тема та посилання <code>ftp://</code>, <code>ftps://</code> і <code>sftp://</code>.

## Знімки екрана

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="Чим відрізняються дві сторони"><p align="center"><sub>Чим відрізняються дві сторони</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Новий сервер"><p align="center"><sub>Новий сервер</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="Світла тема"><p align="center"><sub>Світла тема</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Налаштування"><p align="center"><sub>Налаштування</sub></p></td>
  </tr>
</table>

## Як почати

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | Інсталятор. Установлює програму лише для вас, права адміністратора не потрібні; нові версії встановлюються просто з програми: <i>Налаштування → Про застосунок</i>. |
| **`FluxFTP-<version>-portable-win64.zip`** | Переносна версія. Розпакуйте будь-куди й запустіть `FluxFTP.exe`: сервери та налаштування зберігаються в її папці `Data`, а паролі — у Windows на цьому комп’ютері. |

Переходите з FileZilla? Під час першого запуску Flux FTP знайде її список серверів і запропонує перенести його разом із паролями. Сама FileZilla залишиться такою, як була.

**Вимоги:** 64-розрядна Windows 10 (1809 або новіша) або Windows 11.

## Гарячі клавіші

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Передати вибране на інший бік | <kbd>F2</kbd> | Перейменувати |
| <kbd>Tab</kbd> | Перейти на інший бік | <kbd>F3</kbd> | Пошук |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Нова вкладка / закрити вкладку | <kbd>F4</kbd> | Редагувати |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Новий сервер | <kbd>F5</kbd> | Оновити |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Ввести шлях | <kbd>F7</kbd> | Нова папка |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Відфільтрувати список | <kbd>Del</kbd> | Видалити |

## Запитання й відповіді

<details>
<summary><b>Де зберігаються паролі?</b></summary>
<br>
У диспетчері облікових даних Windows, зашифровані для вашого облікового запису. До списку серверів і журналу вони не потрапляють. Можна зробити й так, щоб Flux FTP запитував пароль щоразу.
</details>

<details>
<summary><b>Чи може завантаження видалити файли на сервері?</b></summary>
<br>
Ні. Завантаження додає файли й замінює ті, на заміну яких ви погодилися. Видаляється лише те, що ви самі вибрали й підтвердили.
</details>

<details>
<summary><b>Windows каже, що інсталятор «нерозпізнаний». Це безпечно?</b></summary>
<br>
SmartScreen попереджає про нові програми без платного підпису, а у Flux FTP його поки немає. Звірте SHA-256 файлу з <code>SHA256SUMS.txt</code> у випуску, потім натисніть <i>Докладніше</i> → <i>Усе одно запустити</i>.
</details>

<details>
<summary><b>Чого немає порівняно з FileZilla?</b></summary>
<br>
Немає режиму ASCII: файли завжди передаються байт у байт. Поки не можна перетягнути файл із сервера прямо в Провідник: перетягніть його на лівий бік або натисніть <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. Програма працює лише у Windows.
</details>

<details>
<summary><b>Як видалити програму?</b></summary>
<br>
Відкрийте у Windows <i>Параметри → Програми → Інстальовані програми</i> та видаліть Flux FTP. Програма запитає, чи видалити також сервери, налаштування та збережені паролі.
</details>

## Збирання з вихідного коду

Потрібні Visual Studio 2022 Build Tools (C++), Qt 6.10.1 для MSVC 2022 і Rust (версію закріплено в [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

Готова програма з’явиться в `deploy\`. Інсталятор і переносний архів збирає `scripts/release.ps1`. Інтерфейс лежить у `src/app`, ядро з протоколами й чергою — у `core`, інсталятор — у `src/installer`.

## Як допомогти

Повідомлення про помилки, ідеї та переклади вітаються: див. [CONTRIBUTING.md](../../CONTRIBUTING.md). Про проблеми безпеки повідомляйте, будь ласка, приватно, як описано в [SECURITY.md](../../SECURITY.md).

## Подяки

Flux FTP належить до родини застосунків Flux разом із [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Програму побудовано на:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Ліцензія

Flux FTP — вільна програма за ліцензією [GNU General Public License v3.0 або новішою](../../LICENSE).
