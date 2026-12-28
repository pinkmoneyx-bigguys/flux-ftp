# Flux FTP

FTP/FTPS-клиент для Windows в дизайне Flux Torrent. Интерфейс — Qt 6 / QML (`src/app`), ядро — Rust (`core`), установщик — `src/installer`.

- `scripts\build.ps1 -Deploy -Package` — сборка и `dist\FluxFTP-<версия>-setup.exe`
- `scripts\build.ps1 -Dev` — `build-dev` со сценарным стендом
- `tools/bench.sh сценарий.js папка_снимков` — стенд интерфейса: свои FTP-серверы, невидимое окно, настоящие события мыши и клавиш
- `tools/ftp-test/run.sh` — тесты ядра на шести видах серверов

Для стенда и тестов нужен Python с `pyftpdlib` и `pyopenssl` (переменная `PY`).
