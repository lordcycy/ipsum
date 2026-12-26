#!/bin/bash
# Stage 1 check: for each test program, run it four ways and compare
# the outputs. They must all match:
#   1. directly through the Python reference interpreter,
#   2. directly through the seed,
#   3. through Stage 1 on the Python interpreter,
#   4. through Stage 1 on the seed.
# Each test runs in a fresh work directory holding the interpreter
# (stage1.ipsum and step.t), the target program as target.ipsum,
# the program's own files, and the registry data (dealers.json),
# so a program that opens a file finds it in every run.
# Usage: ./check.sh [program.ipsum ...]
# With no arguments, runs every test in stage1/tests/ and seed/tests/.
set -u
STAGE1_DIR="$(cd "$(dirname "$0")" && pwd)"
IPSUM_DIR="$(dirname "$STAGE1_DIR")"
PY="$IPSUM_DIR/ipsum.py"
SEED="$IPSUM_DIR/seed/ipsum"
pass=0
fail=0
failed_list=""
run_one() {
    prog="$1"
    dir="$(dirname "$prog")"
    work="$(mktemp -d /tmp/stage1-check.XXXXXX)"
    # The work directory: the interpreter, the target program, the
    # program's own files, and the registry data.
    cp "$STAGE1_DIR/stage1.ipsum" "$STAGE1_DIR/step.t" "$work/"
    cp "$prog" "$work/target.ipsum"
    cp "$dir"/* "$work/" 2>/dev/null || true
    cp "$prog" "$work/target.ipsum"
    cp "$IPSUM_DIR/registry/dealers.json" "$work/" 2>/dev/null || true
    # 1 and 2: the program itself, direct.
    (cd "$work" && python3 "$PY" target.ipsum > direct-py.out 2>&1)
    (cd "$work" && "$SEED" target.ipsum > direct-seed.out 2>&1)
    # 3 and 4: the same program through Stage 1.
    (cd "$work" && python3 "$PY" stage1.ipsum > stage1-py.out 2>&1)
    (cd "$work" && "$SEED" stage1.ipsum > stage1-seed.out 2>&1)
    if cmp -s "$work/direct-py.out" "$work/direct-seed.out" \
        && cmp -s "$work/direct-py.out" "$work/stage1-py.out" \
        && cmp -s "$work/direct-py.out" "$work/stage1-seed.out"; then
        pass=$((pass + 1))
        echo "PASS $prog"
    else
        fail=$((fail + 1))
        echo "FAIL $prog"
        failed_list="$failed_list $prog"
        for f in direct-py direct-seed stage1-py stage1-seed; do
            echo "--- $f ---"
            cat "$work/$f.out"
        done
        echo "--- diff direct-py vs stage1-seed ---"
        diff "$work/direct-py.out" "$work/stage1-seed.out" | head -20
        echo "--- diff direct-py vs stage1-py ---"
        diff "$work/direct-py.out" "$work/stage1-py.out" | head -20
    fi
    rm -rf "$work"
}
if [ "$#" -gt 0 ]; then
    for p in "$@"; do run_one "$p"; done
else
    for p in "$STAGE1_DIR"/tests/*.ipsum "$IPSUM_DIR"/seed/tests/*.ipsum; do
        run_one "$p"
    done
fi
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
