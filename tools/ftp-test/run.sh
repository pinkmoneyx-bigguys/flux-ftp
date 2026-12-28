#!/usr/bin/env bash
# Starts the test servers and runs the tests of the core against them.
# PY is a Python with pyftpdlib, pyopenssl, asyncssh and bcrypt. LOGS=20 shows the end of the server logs on failure.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; PY="${PY:-python}"
work="$(mktemp -d)"; pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$work"' EXIT
start() { "$PY" "$@" & pids+=($!); }
for m in plain:2121 tls:2122 legacy:2123 limit:2124 slow:2125 implicit:2126 active:2127; do
  start "$here/server.py" "${m#*:}" "$(cygpath -w "$work/srv-${m%:*}")" "${m%:*}" >"$work/${m%:*}.log" 2>&1
done
start "$here/sftp.py" 2222 "$(cygpath -w "$work/srv-sftp")" >"$work/sftp.log" 2>&1
for _ in $(seq 100); do [ "$(cat "$work"/*.log | grep -c ^ready)" = 8 ] && break; sleep .1; done
if [ "$(cat "$work"/*.log | grep -c ^ready)" != 8 ]; then
  echo "Some test servers did not start; are ports 2121 to 2127 and 2222 free?"; tail -n 3 "$work"/*.log; exit 1
fi
cd "$here/../../core" && FLUXFTP_FTP_TEST="$(cygpath -w "$work")" cargo test --lib "$@"
r=$?
echo "TLS data connections that resumed the session: $(grep -c "reused True" "$work/tls.log"), that did not: $(grep -c "reused False" "$work/tls.log")"
[ $r = 0 ] || [ -z "${LOGS:-}" ] || tail -n "$LOGS" "$work"/*.log
exit $r
