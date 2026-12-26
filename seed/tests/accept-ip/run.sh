#!/bin/bash
# Compare the seed against the Python reference interpreter on a live
# request: each serves one visitor, and the request list they Show
# must match byte-for-byte, including the visitor's real IP as the
# third item ("ip 127.0.0.1"). Usage: ./run.sh
# (A plain .ipsum test cannot do this: compare.sh runs programs with
# no visitor, and a bare Accept would wait forever.)
set -u
SEED_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PY="$SEED_DIR/../ipsum.py"
SEED="$SEED_DIR/ipsum"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
port() {
    python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'
}
run_one() {
    interp="$1"
    out="$2"
    p="$(port)"
    sed "s/18192/$p/" "$SEED_DIR/tests/accept-ip/accept-ip.ipsum" > "$TMP/prog.ipsum"
    if [ "$interp" = "python" ]; then
        (cd "$TMP" && timeout 10 python3 "$PY" prog.ipsum > "$out" 2>&1 &)
    else
        (cd "$TMP" && timeout 10 "$SEED" prog.ipsum > "$out" 2>&1 &)
    fi
    sleep 1
    curl -s "http://127.0.0.1:$p/search?q=ozempic" > /dev/null
    sleep 1
}
run_one python "$TMP/py.out"
run_one seed "$TMP/seed.out"
if [ "$(cat "$TMP/py.out")" = "$(cat "$TMP/seed.out")" ] \
   && grep -q 'ip, 127.0.0.1' "$TMP/py.out" \
   && grep -q 'ip, 127.0.0.1' "$TMP/seed.out"; then
    echo "PASS accept-ip"
    cat "$TMP/py.out"
    exit 0
else
    echo "FAIL accept-ip"
    echo "--- python ---"
    cat "$TMP/py.out"
    echo "--- seed ---"
    cat "$TMP/seed.out"
    echo "--- diff ---"
    diff "$TMP/py.out" "$TMP/seed.out"
    exit 1
fi
