# Contributing to Flux FTP

Thanks for wanting to help! Bug reports, ideas, translations and pull requests are all welcome.

## Reporting bugs and ideas

Use the [issue forms](https://github.com/pinkmoneyx-bigguys/flux-ftp/issues/new/choose): they ask for what helps the most. English or Russian are both fine.

## Translations

Flux FTP speaks English, Русский, Українська, Deutsch, Español, Français, Português (Brasil), Polski and 简体中文.

- The interface's texts are in [`i18n`](i18n), one Qt `.ts` file per language (Qt Linguist or any text editor opens
  them). `flux_en.ts` only holds the English plural forms.
- The README is translated in [`docs/i18n`](docs/i18n), the installer's words in
  [`src/installer/ui/qml/Strings.js`](src/installer/ui/qml/Strings.js).
- `python scripts/check-translations.py` checks that every text is translated and keeps its placeholders
  (`%1`, `%n`…). The same check runs on every pull request.

To add a language, add its `.ts` file in [`CMakeLists.txt`](CMakeLists.txt) and its code in
[`src/app/backend/languages.cpp`](src/app/backend/languages.cpp), then run `scripts/build.ps1 -Translations`.

## Code

1. Clone with `--recursive`. You need Visual Studio 2022 Build Tools (C++), Qt 6.10.1 for MSVC 2022 and Rust.
2. `scripts/build.ps1` builds the program, `scripts/build.ps1 -Dev` a copy with the test bench.
3. `tools/ftp-test/run.sh` tests the core against servers of its own on this computer: plain, encrypted, old, slow and
   SFTP. It needs Git Bash and Python with `pyftpdlib`, `pyopenssl` and `asyncssh` (name it in `PY`).
4. `tools/bench.sh scenario.js pictures` drives the interface with real mouse and key events and takes pictures.
5. After changing texts, run `scripts/build.ps1 -Translations`; after changing messages in `core`, also
   `python scripts/core-messages.py`.

| Path | What lives there |
|---|---|
| `core` | Rust: FTP, FTPS and SFTP, the transfer queue, the server list |
| `src/app/backend` | C++ models between the core and the interface |
| `src/app/qml` | The interface |
| `src/installer` | The installer: a small self-extracting program and its window |

Losing somebody's file is the worst thing this program could do. A change to transfers needs a test that shows what
happens to the files on both sides when it is interrupted.

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org) (`feat(app): …`, `fix(core): …`).

## Releases

`scripts/release.ps1` builds everything into `dist\`: the installer, the portable archive, checksums and release notes
(from [`CHANGELOG.md`](CHANGELOG.md)). The version is in [`CMakeLists.txt`](CMakeLists.txt) and
[`core/Cargo.toml`](core/Cargo.toml). Publish the files in a GitHub release tagged `v<version>`.
