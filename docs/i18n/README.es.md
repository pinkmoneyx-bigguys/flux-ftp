<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <b>Español</b> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.pt-BR.md">Português</a> ·
  <a href="README.pl.md">Polski</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Logotipo de Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>Un cliente FTP que combina carpetas en vez de perder archivos.</b><br>
  FTP, FTPS y SFTP, una cola de transferencias fiable y un movimiento que muestra adónde van tus archivos.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Última versión"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 idiomas">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Descargar para Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#funciones">Funciones</a>
  &nbsp;·&nbsp;
  <a href="#preguntas-frecuentes">Preguntas frecuentes</a>
  &nbsp;·&nbsp;
  <a href="#compilar-desde-el-código-fuente">Compilar desde el código fuente</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP enviando archivos a un servidor" width="100%">
</p>

---

## Envía una carpeta y conserva todo lo demás

Suelta una carpeta en un servidor que ya tiene otra con el mismo nombre y Flux FTP las combina. Los archivos nuevos se añaden, los modificados se reemplazan y los que solo existen en el servidor no se tocan.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="La pregunta antes de reemplazar: 1 nuevo, 3 modificados, 4 idénticos" width="100%">
</p>

Antes de reemplazar nada ves cuántos archivos son nuevos, modificados e idénticos, y decides una vez para todos o archivo por archivo. El reemplazo se sube primero con un nombre temporal, así que el archivo antiguo sigue en su sitio hasta que el nuevo llega completo.

## Funciones

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS y SFTP</h3>El cifrado se usa siempre que el servidor lo ofrece, y un certificado o una clave de servidor desconocidos se te muestran primero. Entra con contraseña, archivo de clave o claves de un agente SSH o Pageant.</td>
    <td width="50%" valign="top"><h3>Varios servidores a la vez</h3>Cada servidor se abre en su propia pestaña. La lista de servidores tiene carpetas, colores, notas y marcadores.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Una cola que no se pierde</h3>Ponla en pausa, cambia el orden, limita la velocidad o deja que el equipo se apague al terminar. Las transferencias interrumpidas siguen donde se quedaron, incluso tras reiniciar.</td>
    <td width="50%" valign="top"><h3>Comparar y navegar a la vez</h3>Mira en qué difieren los dos lados por tamaño o fecha, oculta lo que es igual y abre las mismas carpetas en ambos lados al mismo tiempo.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Editar archivos en el servidor</h3>Pulsa <kbd>F4</kbd>, cambia el archivo en tu editor y guárdalo. Flux FTP se da cuenta y ofrece subirlo.</td>
    <td width="50%" valign="top"><h3>Búsqueda y filtros</h3>Busca archivos en el servidor o en tu equipo por nombre, tamaño y fecha. Excluye <code>node_modules</code>, <code>.git</code> o tus propias máscaras.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Movimiento con sentido</h3>Una onda corre entre el equipo y el servidor: su posición es el progreso y su altura, la velocidad. Los archivos vuelan hasta donde van a quedar, y un interruptor desactiva todo esto.</td>
    <td width="50%" valign="top"><h3>Nueve idiomas</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski y 简体中文, sin reiniciar.</td>
  </tr>
</table>

También hay árboles de carpetas, permisos para carpetas enteras, proxies SOCKS5 y HTTP, modo activo y pasivo, compatibilidad con servidores antiguos sin UTF-8 ni MLSD, un registro del protocolo con tus propios comandos, un tema claro y enlaces <code>ftp://</code>, <code>ftps://</code> y <code>sftp://</code>.

## Capturas de pantalla

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="En qué difieren los dos lados"><p align="center"><sub>En qué difieren los dos lados</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Un servidor nuevo"><p align="center"><sub>Un servidor nuevo</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="El tema claro"><p align="center"><sub>El tema claro</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Ajustes"><p align="center"><sub>Ajustes</sub></p></td>
  </tr>
</table>

## Primeros pasos

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | El instalador. Instala solo para ti y no necesita permisos de administrador; una versión nueva se instala sobre la anterior. |
| **`FluxFTP-<version>-portable-win64.zip`** | La versión portátil. Descomprímela donde quieras y abre `FluxFTP.exe`: los servidores y ajustes se quedan en su carpeta `Data`, y las contraseñas, en Windows en ese equipo. |

¿Vienes de FileZilla? En el primer inicio, Flux FTP encuentra su lista de servidores y ofrece importarla, contraseñas incluidas. FileZilla queda tal como estaba.

**Requisitos:** Windows 10 (1809 o posterior) o Windows 11, de 64 bits.

## Atajos de teclado

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Enviar lo seleccionado al otro lado | <kbd>F2</kbd> | Cambiar nombre |
| <kbd>Tab</kbd> | Cambiar de lado | <kbd>F3</kbd> | Buscar |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Pestaña nueva / cerrar la pestaña | <kbd>F4</kbd> | Editar |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Servidor nuevo | <kbd>F5</kbd> | Actualizar |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Escribir una ruta | <kbd>F7</kbd> | Carpeta nueva |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Filtrar la lista | <kbd>Del</kbd> | Eliminar |

## Preguntas frecuentes

<details>
<summary><b>¿Dónde están mis contraseñas?</b></summary>
<br>
En el Administrador de credenciales de Windows, cifradas para tu cuenta. Nunca se escriben en la lista de servidores ni en el registro. También puedes hacer que Flux FTP pida la contraseña cada vez.
</details>

<details>
<summary><b>¿Puede una subida borrar archivos de mi servidor?</b></summary>
<br>
No. Una subida añade archivos y reemplaza los que aceptaste reemplazar. Solo se elimina lo que tú seleccionas y confirmas.
</details>

<details>
<summary><b>Windows dice que el instalador no se reconoce. ¿Es seguro?</b></summary>
<br>
SmartScreen avisa de los programas nuevos sin un certificado de firma de pago, y Flux FTP aún no lo tiene. Compara el SHA-256 del archivo con <code>SHA256SUMS.txt</code> de la versión y elige <i>Más información</i> → <i>Ejecutar de todas formas</i>.
</details>

<details>
<summary><b>¿Qué le falta frente a FileZilla?</b></summary>
<br>
No hay modo ASCII: los archivos llegan siempre byte por byte. Todavía no se pueden arrastrar archivos del servidor directamente al Explorador; arrástralos al lado izquierdo o pulsa <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. Aún no hay actualización automática y solo funciona en Windows.
</details>

<details>
<summary><b>¿Cómo lo desinstalo?</b></summary>
<br>
Abre <i>Configuración → Aplicaciones → Aplicaciones instaladas</i> en Windows y desinstala Flux FTP. Te preguntará si también quieres borrar tus servidores, ajustes y contraseñas guardadas.
</details>

## Compilar desde el código fuente

Necesitas Visual Studio 2022 Build Tools (C++), Qt 6.10.1 para MSVC 2022 y Rust (su versión está fijada en [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

El programa queda en `deploy\`. `scripts/release.ps1` crea el instalador y el archivo portátil. La interfaz está en `src/app`, el núcleo con los protocolos y la cola en `core` y el instalador en `src/installer`.

## Colaborar

Los informes de errores, las ideas y las traducciones son bienvenidos: consulta [CONTRIBUTING.md](../../CONTRIBUTING.md). Informa de los problemas de seguridad en privado, como explica [SECURITY.md](../../SECURITY.md).

## Créditos

Flux FTP pertenece a la familia de aplicaciones Flux, junto a [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Se apoya en:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Licencia

Flux FTP es software libre bajo la [Licencia Pública General de GNU v3.0 o posterior](../../LICENSE).
