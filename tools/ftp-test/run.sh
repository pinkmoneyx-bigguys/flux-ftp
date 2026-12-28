#!/usr/bin/env bash
# Поднимает тестовые серверы и гоняет тесты ядра. PY — python с pyftpdlib и pyopenssl.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; PY="${PY:-python}"
work="$(mktemp -d)"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$work"' EXIT
i=0
for m in plain:2121 tls:2122 legacy:2123 limit:2124 slow:2125 implicit:2126; do
  "$PY" "$here/server.py" "${m#*:}" "$(cygpath -w "$work/srv-${m%:*}")" "${m%:*}" >"$work/${m%:*}.log" 2>&1 & pids+=($!)
done
for _ in $(seq 60); do [ "$(cat "$work"/*.log | grep -c ^ready)" = 6 ] && break; sleep .1; done
cd "$here/../../core" && FLUXFTP_FTP_TEST="$(cygpath -w "$work")" cargo test --lib "$@"
r=$?; echo "TLS-каналов данных с продолжением сессии: $(grep -c "reused True" "$work/tls.log"), без него: $(grep -c "reused False" "$work/tls.log")"; [ $r = 0 ] || tail -n 15 "$work"/*.log
exit $r
