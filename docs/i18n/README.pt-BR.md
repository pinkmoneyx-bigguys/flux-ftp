<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <b>Português</b> ·
  <a href="README.pl.md">Polski</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Logotipo do Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>Um cliente FTP que mescla pastas em vez de perder arquivos.</b><br>
  FTP, FTPS e SFTP, uma fila de transferências confiável e um movimento que mostra para onde seus arquivos vão.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Versão mais recente"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 idiomas">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Baixar para Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#recursos">Recursos</a>
  &nbsp;·&nbsp;
  <a href="#perguntas-frequentes">Perguntas frequentes</a>
  &nbsp;·&nbsp;
  <a href="#compilar-a-partir-do-código-fonte">Compilar a partir do código-fonte</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP enviando arquivos para um servidor" width="100%">
</p>

---

## Envie uma pasta e mantenha todo o resto

Solte uma pasta em um servidor que já tem outra com o mesmo nome e o Flux FTP mescla as duas. Arquivos novos são adicionados, os alterados são substituídos e os que existem só no servidor nunca são tocados.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="A pergunta antes de substituir: 1 novo, 3 alterados, 4 idênticos" width="100%">
</p>

Antes de substituir qualquer coisa, você vê quantos arquivos são novos, alterados e idênticos e decide uma vez para todos ou arquivo por arquivo. O substituto é enviado primeiro com um nome temporário, então o arquivo antigo continua no lugar até o novo chegar inteiro.

## Recursos

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS e SFTP</h3>A criptografia é usada sempre que o servidor a oferece, e um certificado ou uma chave de servidor desconhecidos são mostrados a você primeiro. Entre com senha, arquivo de chave ou chaves de um agente SSH ou do Pageant.</td>
    <td width="50%" valign="top"><h3>Vários servidores ao mesmo tempo</h3>Cada servidor abre em sua própria aba. A lista de servidores tem pastas, cores, notas e favoritos.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Uma fila que não se perde</h3>Pause, mude a ordem, limite a velocidade ou deixe o computador desligar no final. Transferências interrompidas continuam de onde pararam, mesmo depois de reiniciar.</td>
    <td width="50%" valign="top"><h3>Comparar e navegar juntos</h3>Veja o que difere entre os dois lados por tamanho ou data, oculte o que é igual e abra as mesmas pastas nos dois lados ao mesmo tempo.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Editar arquivos no servidor</h3>Pressione <kbd>F4</kbd>, altere o arquivo no seu editor e salve. O Flux FTP percebe e oferece enviá-lo.</td>
    <td width="50%" valign="top"><h3>Busca e filtros</h3>Encontre arquivos no servidor ou no computador por nome, tamanho e data. Deixe de fora <code>node_modules</code>, <code>.git</code> ou suas próprias máscaras.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Movimento com propósito</h3>Uma onda corre entre o computador e o servidor: a posição é o progresso e a altura, a velocidade. Os arquivos voam até onde vão ficar, e uma única opção desliga tudo isso.</td>
    <td width="50%" valign="top"><h3>Nove idiomas</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski e 简体中文, sem reiniciar.</td>
  </tr>
</table>

Também há árvores de pastas, permissões para pastas inteiras, proxies SOCKS5 e HTTP, modos ativo e passivo, suporte a servidores antigos sem UTF-8 nem MLSD, um registro do protocolo com seus próprios comandos, um tema claro e links <code>ftp://</code>, <code>ftps://</code> e <code>sftp://</code>.

## Capturas de tela

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="O que difere entre os dois lados"><p align="center"><sub>O que difere entre os dois lados</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Um novo servidor"><p align="center"><sub>Um novo servidor</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="O tema claro"><p align="center"><sub>O tema claro</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Configurações"><p align="center"><sub>Configurações</sub></p></td>
  </tr>
</table>

## Primeiros passos

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | O instalador. Instala só para você e não precisa de direitos de administrador; uma versão nova é instalada sobre a antiga. |
| **`FluxFTP-<version>-portable-win64.zip`** | A versão portátil. Extraia onde quiser e abra `FluxFTP.exe`: servidores e configurações ficam na pasta `Data`, e as senhas, no Windows desse computador. |

Vem do FileZilla? Na primeira vez, o Flux FTP encontra a lista de servidores dele e oferece importá-la, com as senhas. O FileZilla continua como estava.

**Requisitos:** Windows 10 (1809 ou mais recente) ou Windows 11, de 64 bits.

## Atalhos de teclado

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Enviar a seleção para o outro lado | <kbd>F2</kbd> | Renomear |
| <kbd>Tab</kbd> | Trocar de lado | <kbd>F3</kbd> | Buscar |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Nova aba / fechar a aba | <kbd>F4</kbd> | Editar |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Novo servidor | <kbd>F5</kbd> | Atualizar |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Digitar um caminho | <kbd>F7</kbd> | Nova pasta |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Filtrar a lista | <kbd>Del</kbd> | Excluir |

## Perguntas frequentes

<details>
<summary><b>Onde ficam minhas senhas?</b></summary>
<br>
No Gerenciador de Credenciais do Windows, criptografadas para a sua conta. Elas nunca são gravadas na lista de servidores nem no registro. O Flux FTP também pode pedir a senha toda vez.
</details>

<details>
<summary><b>Um envio pode apagar arquivos no meu servidor?</b></summary>
<br>
Não. Um envio adiciona arquivos e substitui os que você aceitou substituir. Só é excluído o que você mesmo seleciona e confirma.
</details>

<details>
<summary><b>O Windows diz que o instalador não é reconhecido. É seguro?</b></summary>
<br>
O SmartScreen alerta sobre programas novos sem um certificado de assinatura pago, e o Flux FTP ainda não tem um. Compare o SHA-256 do arquivo com o <code>SHA256SUMS.txt</code> da versão e escolha <i>Mais informações</i> → <i>Executar assim mesmo</i>.
</details>

<details>
<summary><b>O que falta em relação ao FileZilla?</b></summary>
<br>
Não há modo ASCII: os arquivos sempre chegam byte a byte. Ainda não dá para arrastar arquivos do servidor direto para o Explorador; arraste-os para o lado esquerdo ou pressione <kbd>Ctrl</kbd> + <kbd>Enter</kbd>. Ainda não há atualização automática, e o programa só funciona no Windows.
</details>

<details>
<summary><b>Como removo o programa?</b></summary>
<br>
Abra <i>Configurações → Aplicativos → Aplicativos instalados</i> no Windows e desinstale o Flux FTP. Ele pergunta se também deve excluir seus servidores, configurações e senhas salvas.
</details>

## Compilar a partir do código-fonte

Você precisa do Visual Studio 2022 Build Tools (C++), do Qt 6.10.1 para MSVC 2022 e do Rust (a versão está fixada em [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

O programa fica em `deploy\`. O `scripts/release.ps1` cria o instalador e o arquivo portátil. A interface está em `src/app`, o núcleo com os protocolos e a fila em `core` e o instalador em `src/installer`.

## Como contribuir

Relatos de erros, ideias e traduções são bem-vindos: veja [CONTRIBUTING.md](../../CONTRIBUTING.md). Relate problemas de segurança em particular, como explica [SECURITY.md](../../SECURITY.md).

## Créditos

O Flux FTP faz parte da família de aplicativos Flux, ao lado do [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Ele se apoia em:

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Licença

O Flux FTP é software livre sob a [Licença Pública Geral GNU v3.0 ou posterior](../../LICENSE).
