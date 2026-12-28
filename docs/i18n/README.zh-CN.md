<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.pt-BR.md">Português</a> ·
  <a href="README.pl.md">Polski</a> ·
  <b>简体中文</b>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Flux FTP 标志">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>合并文件夹而不丢文件的 FTP 客户端。</b><br>
  支持 FTP、FTPS 和 SFTP，传输队列可靠，动画让你看清文件去了哪里。
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 种语言">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ 下载 Windows 版</b></a>
  &nbsp;·&nbsp;
  <a href="#功能">功能</a>
  &nbsp;·&nbsp;
  <a href="#常见问题">常见问题</a>
  &nbsp;·&nbsp;
  <a href="#从源代码构建">从源代码构建</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP 正在向服务器发送文件" width="100%">
</p>

---

## 发送文件夹，其余内容原样保留

把文件夹拖到已有同名文件夹的服务器上，Flux FTP 会将两者合并。新文件会添加，改过的文件会替换，只存在于服务器上的文件绝不会被改动。

<p align="center">
  <img src="../../docs/assets/merge.png" alt="替换前的询问：1 个新文件，3 个已更改，4 个相同" width="100%">
</p>

替换之前，你会看到有多少文件是新的、改过的和相同的，可以一次性决定，也可以逐个选择。新文件先以临时名称上传，完整到达之前，旧文件一直留在原处。

## 功能

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP、FTPS 和 SFTP</h3>只要服务器支持就会加密。遇到陌生的证书或主机密钥，会先给你看。可以用密码、密钥文件，或 SSH 代理和 Pageant 中的密钥登录。</td>
    <td width="50%" valign="top"><h3>同时连接多个服务器</h3>每个服务器在自己的标签页中打开。服务器列表支持文件夹、颜色、备注和书签。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>不会丢失的队列</h3>可以暂停、调整顺序、限制速度，或在传完后关机。中断的传输会从停下的地方继续，重启后也一样。</td>
    <td width="50%" valign="top"><h3>对比与同步浏览</h3>按大小或日期查看两侧的差异，隐藏相同的内容，并让两侧同时打开相同的文件夹。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>编辑服务器上的文件</h3>按 <kbd>F4</kbd>，在自己的编辑器中修改并保存。Flux FTP 会发现更改并询问是否上传。</td>
    <td width="50%" valign="top"><h3>搜索和筛选</h3>按名称、大小和日期查找服务器或电脑上的文件。可以排除 <code>node_modules</code>、<code>.git</code> 或自定义的通配符。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>有意义的动画</h3>电脑与服务器之间有一道波：位置表示进度，高度表示速度。文件会飞到它们落脚的地方。一个开关即可全部关闭。</td>
    <td width="50%" valign="top"><h3>九种语言</h3>English、Русский、Українська、Deutsch、Español、Français、Português (Brasil)、Polski 和简体中文，切换无需重启。</td>
  </tr>
</table>

此外还有：文件夹树、整个文件夹的权限设置、SOCKS5 和 HTTP 代理、主动和被动模式、对不支持 UTF-8 和 MLSD 的旧服务器的兼容、可发送自定义命令的协议日志、浅色主题，以及 <code>ftp://</code>、<code>ftps://</code> 和 <code>sftp://</code> 链接。

## 截图

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="两侧有哪些不同"><p align="center"><sub>两侧有哪些不同</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="新建服务器"><p align="center"><sub>新建服务器</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="浅色主题"><p align="center"><sub>浅色主题</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="设置"><p align="center"><sub>设置</sub></p></td>
  </tr>
</table>

## 开始使用

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | 安装程序。只为你自己安装，不需要管理员权限；新版本可在<i>设置 → 关于</i>中直接安装。 |
| **`FluxFTP-<version>-portable-win64.zip`** | 便携版。解压到任意位置，运行 `FluxFTP.exe`：服务器和设置保存在它的 `Data` 文件夹中，密码保存在这台电脑的 Windows 中。 |

从 FileZilla 过来？首次启动时，Flux FTP 会找到它的服务器列表，并询问是否连同密码一起导入。FileZilla 本身保持不变。

**系统要求：** 64 位 Windows 10（1809 或更高版本）或 Windows 11。

## 键盘快捷键

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | 把选中的文件传到另一侧 | <kbd>F2</kbd> | 重命名 |
| <kbd>Tab</kbd> | 切换到另一侧 | <kbd>F3</kbd> | 搜索 |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | 新建标签页 / 关闭标签页 | <kbd>F4</kbd> | 编辑 |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | 新建服务器 | <kbd>F5</kbd> | 刷新 |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | 输入路径 | <kbd>F7</kbd> | 新建文件夹 |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | 筛选列表 | <kbd>Del</kbd> | 删除 |

## 常见问题

<details>
<summary><b>我的密码保存在哪里？</b></summary>
<br>
在 Windows 凭据管理器中，为你的 Windows 账户加密保存。密码绝不会写入服务器列表或日志。也可以让 Flux FTP 每次都询问密码。
</details>

<details>
<summary><b>上传会删除服务器上的文件吗？</b></summary>
<br>
不会。上传只会添加文件，并替换你同意替换的文件。只有你自己选中并确认的内容才会被删除。
</details>

<details>
<summary><b>Windows 说安装程序“无法识别”，安全吗？</b></summary>
<br>
SmartScreen 会对没有付费签名证书的新程序发出警告，而 Flux FTP 目前还没有证书。请把文件的 SHA-256 与发布页中的 <code>SHA256SUMS.txt</code> 对照，然后选择<i>更多信息</i> → <i>仍要运行</i>。
</details>

<details>
<summary><b>与 FileZilla 相比还缺什么？</b></summary>
<br>
没有 ASCII 模式：文件总是逐字节原样传输。暂时不能把服务器上的文件直接拖到资源管理器；请拖到左侧，或按 <kbd>Ctrl</kbd> + <kbd>Enter</kbd>。只能在 Windows 上运行。
</details>

<details>
<summary><b>如何卸载？</b></summary>
<br>
在 Windows 中打开<i>设置 → 应用 → 安装的应用</i>，卸载 Flux FTP。它会询问是否同时删除服务器、设置和已保存的密码。
</details>

## 从源代码构建

需要 Visual Studio 2022 Build Tools（C++）、适用于 MSVC 2022 的 Qt 6.10.1 和 Rust（版本固定在 [`rust-toolchain.toml`](../../rust-toolchain.toml) 中）。

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

构建完成后，程序位于 `deploy\`。`scripts/release.ps1` 会生成安装程序和便携压缩包。界面在 `src/app`，负责协议和队列的核心在 `core`，安装程序在 `src/installer`。

## 参与贡献

欢迎报告错误、提出想法和参与翻译：请看 [CONTRIBUTING.md](../../CONTRIBUTING.md)。安全问题请按 [SECURITY.md](../../SECURITY.md) 中的说明私下报告。

## 致谢

Flux FTP 与 [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent) 同属 Flux 应用家族。它基于：

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## 许可证

Flux FTP 是自由软件，采用 [GNU 通用公共许可证 v3.0 或更高版本](../../LICENSE)。
