#!/usr/bin/env bash
# Стенд интерфейса: чистые данные, FTP-серверы, build-dev/FluxFTP.exe со сценарием и снимки.
#   PY=<python с pyftpdlib> tools/bench.sh <сценарий.js> <папка снимков> [серверы, по умолчанию "slow:2225 tls:2222"]
set -u
here="$(cd "$(dirname "$0")" && pwd)"; PY="${PY:-python}"
script="$(cygpath -m "$(realpath "$1")")"; shots="$(mkdir -p "$2"; cygpath -m "$(realpath "$2")")"; servers="${3:-slow:2225 tls:2222}"
work="$(mktemp -d)"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null; sleep .2; rm -rf "$work"' EXIT
"$PY" - "$(cygpath -m "$work")" <<'P'
import os, sys, time, random
w = sys.argv[1]; random.seed(4); now = time.time()
def put(path, size, days):
    p = os.path.join(w, path); os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f: f.write(random.randbytes(min(size, 65536)) * (size // 65536 + 1) if size > 65536 else random.randbytes(size)); f.truncate(size)
    os.utime(p, (now - days * 86400,) * 2)
K, M = 1024, 1024 * 1024
for n, s, d in [("Макет сайта/index.html", 9*K, .1), ("Макет сайта/css/site.css", 14*K, .1), ("Макет сайта/js/app.js", 31*K, .2), ("Макет сайта/img/hero.jpg", 5*M, 1),
                ("Фотографии/море.jpg", 3*M, 40), ("Документы/план.docx", 90*K, 9), ("Релиз 2.4.zip", 7*M, .05), ("обложка.png", 2*M, 3), ("ролик.mp4", 12*M, 6),
                ("прайс-лист.xlsx", 210*K, 12), ("заметки.txt", 3*K, 2), ("подкаст.mp3", 4*M, 20), ("backup.sql", 6*M, 1), ("deploy.ps1", 2*K, 30)]: put("pc/" + n, s, d)
for srv in ("slow", "tls"):
    for n, s, d in [("www/index.html", 8*K, 5), ("www/css/site.css", 12*K, 5), ("www/.htaccess", 400, 200), ("logs/access.log", 3*M, .02), ("logs/error.log", 40*K, .3),
                    ("backup/site-2026-12.tar.gz", 9*M, 2), ("backup/site-2026-11.tar.gz", 8*M, 32), (".profile", 200, 400), ("robots.txt", 120, 90), ("логотип.svg", 6*K, 60),
                    ("каталог.pdf", 5*M, 15), ("обложка.png", 1*M, 33), ("price.csv", 80*K, 1)]: put(f"srv-{srv}/{n}", s, d)
P
for m in $servers; do
  "$PY" "$here/ftp-test/server.py" "${m#*:}" "$(cygpath -w "$work/srv-${m%:*}")" "${m%:*}" >"$work/${m%:*}.log" 2>&1 & pids+=($!)
done
for _ in $(seq 60); do [ "$(cat "$work"/*.log | grep -c ^ready)" = "$(wc -w <<<"$servers")" ] && break; sleep .1; done
export PATH="/c/Qt/6.10.1/msvc2022_64/bin:$PATH" FLUXFTP_DATA="$(cygpath -w "$work/data")" FLUXFTP_SHOTS="$shots" FLUXFTP_SCRIPT="$script" BENCH_PC="$(cygpath -w "$work/pc")" QML_DISABLE_DISK_CACHE=1
timeout "${LIMIT:-60}" "$here/../build-dev/FluxFTP.exe" ${ARG:-} 2>&1; r=$?
echo "код $r"; ls "$work" "$work/srv-slow" | tr '\n' ' '; echo
# пароли, которые сценарий сохранил в диспетчере учётных данных
"$PY" "$here/forget.py" $(grep -oE '"id": *"[^"]+"' "$work/data/sites.json" 2>/dev/null | cut -d'"' -f4)
exit $r
