#!/usr/bin/env bash
# Test bench of the interface: fresh data, servers, build-dev/FluxFTP.exe with a scenario, and pictures.
#   PY=<python with pyftpdlib and asyncssh> tools/bench.sh <scenario.js> <folder for pictures> [servers, "slow:2225 tls:2322"]
# LANG_CODE=ru picks the language, STYLE=light the look.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; PY="${PY:-python}"
script="$(cygpath -m "$(realpath "$1")")"; shots="$(mkdir -p "$2"; cygpath -m "$(realpath "$2")")"; servers="${3:-slow:2225 tls:2322}"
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
site = [("index.html", 9*K, .1), ("about.html", 6*K, 5), ("css/site.css", 14*K, .1), ("css/print.css", 2*K, 60), ("js/app.js", 31*K, .2), ("js/vendor.js", 88*K, 60), ("img/hero.jpg", 5*M, 1), ("img/logo.svg", 6*K, 60)]
for n, s, d in [("Photos/sea.jpg", 3*M, 40), ("Documents/plan.docx", 90*K, 9), ("Release 2.4.zip", 7*M, .05), ("cover.png", 2*M, 3), ("clip.mp4", 12*M, 6),
                ("prices.xlsx", 210*K, 12), ("notes.txt", 3*K, 2), ("podcast.mp3", 4*M, 20), ("backup.sql", 6*M, 1), ("deploy.ps1", 2*K, 30)] + [("website/" + n, s, d) for n, s, d in site]: put("pc/" + n, s, d)
for srv in ("slow", "tls", "sftp"):
    for n, s, d in [("website/index.html", 8*K, 9), ("website/css/site.css", 12*K, 9), ("website/js/app.js", 30*K, 9), ("website/.htaccess", 400, 200), ("website/uploads/2026/invoice.pdf", 700*K, 3),
                    ("website/uploads/2026/photo.jpg", 2*M, 4), ("logs/access.log", 3*M, .02), ("logs/error.log", 40*K, .3), ("backup/site-2026-12.tar.gz", 9*M, 2), ("backup/site-2026-11.tar.gz", 8*M, 32),
                    (".profile", 200, 400), ("robots.txt", 120, 90), ("logo.svg", 6*K, 60), ("catalog.pdf", 5*M, 15), ("cover.png", 1*M, 33), ("price.csv", 80*K, 1)]: put(f"srv-{srv}/{n}", s, d)
    # the same bytes and dates on both sides: identical files
    for n, s, d in site:
        if d in (5, 60):
            import shutil
            t = os.path.join(w, f"srv-{srv}/website/{n}"); os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(os.path.join(w, "pc/website", n), t)
P
for m in $servers; do
  if [ "${m%:*}" = sftp ]; then "$PY" "$here/ftp-test/sftp.py" "${m#*:}" "$(cygpath -w "$work/srv-sftp")" >"$work/sftp.log" 2>&1 & pids+=($!); continue; fi
  "$PY" "$here/ftp-test/server.py" "${m#*:}" "$(cygpath -w "$work/srv-${m%:*}")" "${m%:*}" >"$work/${m%:*}.log" 2>&1 & pids+=($!)
done
for _ in $(seq 60); do [ "$(cat "$work"/*.log | grep -c ^ready)" = "$(wc -w <<<"$servers")" ] && break; sleep .1; done
export PATH="/c/Qt/6.10.1/msvc2022_64/bin:$PATH" FLUXFTP_DATA="$(cygpath -w "$work/data")" FLUXFTP_SHOTS="$shots" FLUXFTP_SCRIPT="$script" BENCH_PC="$(cygpath -w "$work/pc")" QML_DISABLE_DISK_CACHE=1 BENCH_ROOT="$(cygpath -w "$work")"
mkdir -p "$work/data"; printf '[Appearance]\nLanguage=%s\nStyle=%s\n' "${LANG_CODE:-en}" "${STYLE:-default}" >"$work/data/settings.ini"
timeout "${LIMIT:-60}" "$here/../build-dev/FluxFTP.exe" ${ARG:-} 2>&1; r=$?
echo "exit $r"; ls "$work" "$work/srv-slow" | tr '\n' ' '; echo
# passwords the scenario saved in the credential store
"$PY" "$here/forget.py" $(grep -oE '"id": *"[^"]+"' "$work/data/sites.json" 2>/dev/null | cut -d'"' -f4)
exit $r
