<!-- Language switcher: keep in sync with docs/i18n/README.*.md -->
<p align="center">
  <a href="../../README.md">English</a> ·
  <a href="README.ru.md">Русский</a> ·
  <a href="README.uk.md">Українська</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.es.md">Español</a> ·
  <b>Français</b> ·
  <a href="README.pt-BR.md">Português</a> ·
  <a href="README.pl.md">Polski</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="../../docs/assets/logo.svg" width="96" height="96" alt="Logo de Flux FTP">
</p>

<h1 align="center">Flux FTP</h1>

<p align="center">
  <b>Un client FTP qui fusionne les dossiers au lieu de perdre des fichiers.</b><br>
  FTP, FTPS et SFTP, une file de transferts fiable et une animation qui montre où vont vos fichiers.
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><img src="https://img.shields.io/github/v/release/pinkmoneyx-bigguys/flux-ftp?style=flat-square&color=4f8cff&label=release" alt="Dernière version"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0a0a0a?style=flat-square" alt="Windows 10, 11">
  <img src="https://img.shields.io/badge/FTP%20%C2%B7%20FTPS%20%C2%B7%20SFTP-22c55e?style=flat-square" alt="FTP, FTPS, SFTP">
  <img src="https://img.shields.io/badge/core-Rust-b7410e?style=flat-square&logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/UI-Qt%206.10%20%2B%20QML-41cd52?style=flat-square&logo=qt&logoColor=white" alt="Qt 6.10">
  <img src="https://img.shields.io/badge/languages-9-ff7a59?style=flat-square" alt="9 langues">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue?style=flat-square" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <a href="https://github.com/pinkmoneyx-bigguys/flux-ftp/releases/latest"><b>⬇ Télécharger pour Windows</b></a>
  &nbsp;·&nbsp;
  <a href="#fonctions">Fonctions</a>
  &nbsp;·&nbsp;
  <a href="#questions-fréquentes">Questions fréquentes</a>
  &nbsp;·&nbsp;
  <a href="#compiler-depuis-les-sources">Compiler depuis les sources</a>
</p>

<p align="center">
  <img src="../../docs/assets/hero.png" alt="Flux FTP envoie des fichiers vers un serveur" width="100%">
</p>

---

## Envoyez un dossier, gardez tout le reste

Déposez un dossier sur un serveur qui en contient déjà un du même nom : Flux FTP fusionne les deux. Les nouveaux fichiers sont ajoutés, les fichiers modifiés sont remplacés, et ceux qui n’existent que sur le serveur ne sont jamais touchés.

<p align="center">
  <img src="../../docs/assets/merge.png" alt="La question avant le remplacement : 1 nouveau, 3 modifiés, 4 identiques" width="100%">
</p>

Avant tout remplacement, vous voyez combien de fichiers sont nouveaux, modifiés et identiques, puis vous décidez une fois pour tous ou fichier par fichier. Le nouveau fichier est d’abord envoyé sous un nom temporaire : l’ancien reste en place jusqu’à ce que le nouveau soit arrivé en entier.

## Fonctions

<table>
  <tr>
    <td width="50%" valign="top"><h3>FTP, FTPS et SFTP</h3>Le chiffrement est utilisé dès que le serveur le propose, et un certificat ou une clé de serveur inconnus vous sont d’abord montrés. Connectez-vous avec un mot de passe, un fichier de clé ou les clés d’un agent SSH ou de Pageant.</td>
    <td width="50%" valign="top"><h3>Plusieurs serveurs à la fois</h3>Chaque serveur s’ouvre dans son propre onglet. La liste des serveurs a des dossiers, des couleurs, des notes et des favoris.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Une file qui ne se perd pas</h3>Mettez-la en pause, changez l’ordre, limitez la vitesse ou laissez l’ordinateur s’éteindre à la fin. Les transferts interrompus reprennent là où ils s’étaient arrêtés, même après un redémarrage.</td>
    <td width="50%" valign="top"><h3>Comparer et naviguer ensemble</h3>Voyez ce qui diffère entre les deux côtés par taille ou par date, masquez ce qui est identique et ouvrez les mêmes dossiers des deux côtés en même temps.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Modifier des fichiers sur le serveur</h3>Appuyez sur <kbd>F4</kbd>, modifiez le fichier dans votre éditeur et enregistrez-le. Flux FTP le remarque et propose de l’envoyer.</td>
    <td width="50%" valign="top"><h3>Recherche et filtres</h3>Trouvez des fichiers sur le serveur ou sur l’ordinateur par nom, taille et date. Écartez <code>node_modules</code>, <code>.git</code> ou vos propres masques.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><h3>Une animation qui a un sens</h3>Une onde court entre l’ordinateur et le serveur : sa position indique la progression, sa hauteur la vitesse. Les fichiers volent jusqu’à leur place, et un seul réglage désactive le tout.</td>
    <td width="50%" valign="top"><h3>Neuf langues</h3>English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski et 简体中文, sans redémarrage.</td>
  </tr>
</table>

Et aussi : arborescences de dossiers, droits sur des dossiers entiers, proxys SOCKS5 et HTTP, modes actif et passif, anciens serveurs sans UTF-8 ni MLSD, journal du protocole avec vos propres commandes, thème clair et liens <code>ftp://</code>, <code>ftps://</code> et <code>sftp://</code>.

## Captures d’écran

<table>
  <tr>
    <td width="50%"><img src="../../docs/assets/compare.png" alt="Ce qui diffère entre les deux côtés"><p align="center"><sub>Ce qui diffère entre les deux côtés</sub></p></td>
    <td width="50%"><img src="../../docs/assets/server.png" alt="Un nouveau serveur"><p align="center"><sub>Un nouveau serveur</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="../../docs/assets/light.png" alt="Le thème clair"><p align="center"><sub>Le thème clair</sub></p></td>
    <td width="50%"><img src="../../docs/assets/languages.png" alt="Réglages"><p align="center"><sub>Réglages</sub></p></td>
  </tr>
</table>

## Bien démarrer

| | |
|---|---|
| **`FluxFTP-<version>-setup.exe`** | Le programme d’installation. Il installe Flux FTP pour vous seul, sans droits d’administrateur ; une version plus récente s’installe par-dessus l’ancienne. |
| **`FluxFTP-<version>-portable-win64.zip`** | La version portable. Décompressez-la où vous voulez et lancez `FluxFTP.exe` : les serveurs et les réglages restent dans son dossier `Data`, les mots de passe dans Windows sur cet ordinateur. |

Vous venez de FileZilla ? Au premier lancement, Flux FTP trouve sa liste de serveurs et propose de la reprendre, mots de passe compris. FileZilla reste tel quel.

**Configuration requise :** Windows 10 (1809 ou plus récent) ou Windows 11, 64 bits.

## Raccourcis clavier

| | | | |
|---|---|---|---|
| <kbd>Ctrl</kbd> <kbd>Enter</kbd> | Envoyer la sélection de l’autre côté | <kbd>F2</kbd> | Renommer |
| <kbd>Tab</kbd> | Changer de côté | <kbd>F3</kbd> | Rechercher |
| <kbd>Ctrl</kbd> <kbd>T</kbd> / <kbd>W</kbd> | Nouvel onglet / fermer l’onglet | <kbd>F4</kbd> | Modifier |
| <kbd>Ctrl</kbd> <kbd>N</kbd> | Nouveau serveur | <kbd>F5</kbd> | Actualiser |
| <kbd>Ctrl</kbd> <kbd>L</kbd> | Saisir un chemin | <kbd>F7</kbd> | Nouveau dossier |
| <kbd>Ctrl</kbd> <kbd>F</kbd> | Filtrer la liste | <kbd>Del</kbd> | Supprimer |

## Questions fréquentes

<details>
<summary><b>Où sont mes mots de passe ?</b></summary>
<br>
Dans le Gestionnaire d’identification de Windows, chiffrés pour votre compte. Ils ne sont jamais écrits dans la liste des serveurs ni dans le journal. Flux FTP peut aussi demander le mot de passe à chaque fois.
</details>

<details>
<summary><b>Un envoi peut-il supprimer des fichiers sur mon serveur ?</b></summary>
<br>
Non. Un envoi ajoute des fichiers et remplace ceux que vous avez accepté de remplacer. Seul ce que vous sélectionnez et confirmez est supprimé.
</details>

<details>
<summary><b>Windows dit que le programme d’installation n’est pas reconnu. Est-il sûr ?</b></summary>
<br>
SmartScreen met en garde contre les nouveaux programmes sans certificat de signature payant, et Flux FTP n’en a pas encore. Comparez le SHA-256 du fichier avec <code>SHA256SUMS.txt</code> de la version, puis choisissez <i>Informations complémentaires</i> → <i>Exécuter quand même</i>.
</details>

<details>
<summary><b>Que manque-t-il par rapport à FileZilla ?</b></summary>
<br>
Il n’y a pas de mode ASCII : les fichiers arrivent toujours octet pour octet. On ne peut pas encore glisser des fichiers du serveur directement dans l’Explorateur ; glissez-les du côté gauche ou appuyez sur <kbd>Ctrl</kbd> + <kbd>Entrée</kbd>. Il n’y a pas encore de mise à jour automatique, et le programme ne fonctionne que sous Windows.
</details>

<details>
<summary><b>Comment le désinstaller ?</b></summary>
<br>
Dans Windows, ouvrez <i>Paramètres → Applications → Applications installées</i> et désinstallez Flux FTP. Il vous sera demandé s’il faut aussi supprimer vos serveurs, vos réglages et vos mots de passe enregistrés.
</details>

## Compiler depuis les sources

Il faut Visual Studio 2022 Build Tools (C++), Qt 6.10.1 pour MSVC 2022 et Rust (sa version est fixée dans [`rust-toolchain.toml`](../../rust-toolchain.toml)).

```powershell
git clone --recursive https://github.com/pinkmoneyx-bigguys/flux-ftp.git
cd flux-ftp
powershell -ExecutionPolicy Bypass -File scripts/build.ps1 -Deploy
```

Le programme se trouve ensuite dans `deploy\`. `scripts/release.ps1` crée le programme d’installation et l’archive portable. L’interface est dans `src/app`, le cœur avec les protocoles et la file dans `core`, le programme d’installation dans `src/installer`.

## Contribuer

Rapports de bugs, idées et traductions sont les bienvenus : voir [CONTRIBUTING.md](../../CONTRIBUTING.md). Signalez les problèmes de sécurité en privé, comme l’explique [SECURITY.md](../../SECURITY.md).

## Remerciements

Flux FTP fait partie de la famille d’applications Flux, aux côtés de [Flux Torrent](https://github.com/pinkmoneyx-bigguys/flux-torrent). Il repose sur :

[Qt](https://www.qt.io) · [rustls](https://github.com/rustls/rustls) · [russh](https://github.com/Eugeny/russh) · [QWindowKit](https://github.com/stdware/qwindowkit) · [Corrosion](https://github.com/corrosion-rs/corrosion) · [Geist](https://vercel.com/font) · [Lucide](https://lucide.dev)

## Licence

Flux FTP est un logiciel libre sous [licence publique générale GNU v3.0 ou ultérieure](../../LICENSE).
