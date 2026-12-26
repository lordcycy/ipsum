#!/bin/bash
# Compare the seed against the Python reference interpreter.
# Runs each .ipsum program through both and diffs the output.
# Usage: ./compare.sh [program.ipsum ...]
# With no arguments, runs every test in tests/.
set -u
SEED_DIR="$(cd "$(dirname "$0")" && pwd)"
PY="$SEED_DIR/../ipsum.py"
SEED="$SEED_DIR/ipsum"
pass=0
fail=0
run_one() {
    prog="$1"
    dir="$(dirname "$prog")"
    # Run Python from the program's directory (so Open finds its files).
    (cd "$dir" && python3 "$PY" "$(basename "$prog")" > /tmp/py.out 2>&1)
    pycode=$?
    (cd "$dir" && "$SEED" "$(basename "$prog")" > /tmp/seed.out 2>&1)
    seedcode=$?
    pyout="$(cat /tmp/py.out)"
    seedout="$(cat /tmp/seed.out)"
    if [ "$pyout" = "$seedout" ] && [ "$pycode" = "$seedcode" ]; then
        pass=$((pass + 1))
        echo "PASS $prog"
    else
        fail=$((fail + 1))
        echo "FAIL $prog"
        echo "--- python (exit $pycode) ---"
        printf '%s\n' "$pyout"
        echo "--- seed (exit $seedcode) ---"
        printf '%s\n' "$seedout"
        echo "--- diff ---"
        diff /tmp/py.out /tmp/seed.out | head -20
    fi
}
# The Fetch/Post tests need a server while they run: start the
# fixture server on 127.0.0.1:18123 before the tests, and kill it
# when the script exits. It serves fixed pages, so every run
# answers the same. (If it cannot start, the Fetch/Post tests fail
# loudly rather than hanging: each fetch has its own timeout.)
FIXTURE_PID=""
python3 "$SEED_DIR/tests/http-server.py" > /tmp/fixture-db.log 2>&1 &
FIXTURE_PID=$!
trap 'kill "$FIXTURE_PID" 2>/dev/null' EXIT
# The package tests (150-153) install and share modules: start
# from the pristine registry every run, so a previous run's share
# does not change what find shows.
cp "$SEED_DIR/tests/pkg-registry/registry.db.pristine" "$SEED_DIR/tests/pkg-registry/registry.db"
cp "$SEED_DIR/tests/pkg-registry/registry.db.idx.pristine" "$SEED_DIR/tests/pkg-registry/registry.db.idx"
for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -s -o /dev/null "http://127.0.0.1:18123/page.txt"; then
        break
    fi
    sleep 1
done
if [ "$#" -gt 0 ]; then
    for p in "$@"; do run_one "$p"; done
else
    for p in "$SEED_DIR"/tests/*.ipsum; do run_one "$p"; done
fi
# The Store bytes and Copy tests leave their output files behind;
# clean them up. The package tests (150-153) install modules and
# share one: remove the installed files, the installed list, and
# the scratch, and leave the registry as the share test left it
# (the next run restores it from the pristine copy above).
rm -f "$SEED_DIR"/tests/bytes-out.bin "$SEED_DIR"/tests/bytes-app.bin "$SEED_DIR"/tests/copy-src.bin "$SEED_DIR"/tests/copy-dst.bin "$SEED_DIR"/tests/t106.db "$SEED_DIR"/tests/t106.db.idx "$SEED_DIR"/tests/t107.db "$SEED_DIR"/tests/t107.db.idx "$SEED_DIR"/tests/t108.db "$SEED_DIR"/tests/t108.db.idx "$SEED_DIR"/tests/t109.db "$SEED_DIR"/tests/t109.db.idx "$SEED_DIR"/tests/t110.db "$SEED_DIR"/tests/t110.db.idx "$SEED_DIR"/tests/t141.db "$SEED_DIR"/tests/t141.db.idx "$SEED_DIR"/tests/t144.db "$SEED_DIR"/tests/t144.db.idx "$SEED_DIR"/tests/t145.db "$SEED_DIR"/tests/t145.db.idx "$SEED_DIR"/tests/t146.db "$SEED_DIR"/tests/t146.db.idx "$SEED_DIR"/tests/t147.db "$SEED_DIR"/tests/t147.db.idx "$SEED_DIR"/tests/t159.db "$SEED_DIR"/tests/t159.db.idx "$SEED_DIR"/tests/empty159.db "$SEED_DIR"/tests/empty159.db.idx "$SEED_DIR"/tests/new159.db "$SEED_DIR"/tests/new159.db.idx
rm -f "$SEED_DIR"/tests/greet.t "$SEED_DIR"/tests/shout.t "$SEED_DIR"/tests/installed.json "$SEED_DIR"/tests/pkg-name.json "$SEED_DIR"/tests/pkg-entry.json "$SEED_DIR"/tests/pkg-filename.json "$SEED_DIR"/tests/pkg-dest.json "$SEED_DIR"/tests/pkg-fetched.json "$SEED_DIR"/tests/pkg-writeline.json "$SEED_DIR"/tests/pkg-rest.json "$SEED_DIR"/tests/pkg-line.json "$SEED_DIR"/tests/pkg-bytes.json "$SEED_DIR"/tests/pkg-names.json "$SEED_DIR"/tests/pkg-reg.json "$SEED_DIR"/tests/pkg-nope.bin "$SEED_DIR"/tests/pkg-registry/modules/tiny.t
cp "$SEED_DIR/tests/pkg-registry/registry.db.pristine" "$SEED_DIR/tests/pkg-registry/registry.db"
cp "$SEED_DIR/tests/pkg-registry/registry.db.idx.pristine" "$SEED_DIR/tests/pkg-registry/registry.db.idx"
# Concurrency: the live serving checks (10 simultaneous visitors,
# 10 simultaneous submissions) against both interpreters. It runs
# on copies of the registry on free ports, never the live data.
python3 "$SEED_DIR/tests/concurrency.py" --server both
conc_code=$?
if [ "$conc_code" -eq 0 ]; then
    pass=$((pass + 1))
    echo "PASS concurrency"
else
    fail=$((fail + 1))
    echo "FAIL concurrency"
fi
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
