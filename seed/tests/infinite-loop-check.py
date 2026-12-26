#!/usr/bin/env python3
"""Check a bare Loop runs forever, in both interpreters.

A bare Loop(inner) has no cap: it must still be running when a
short timeout hits, and it must have performed iterations. This
runs a bare Loop in a subprocess under `timeout`, and checks the
exit code is 124 (killed by the timeout, so still running) and
that the output file holds many lines (iterations happened).
Run: python3 infinite-loop-check.py
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SEED = os.path.join(HERE, "..", "ipsum")
PY = os.path.join(HERE, "..", "..", "ipsum.py")
PROG = "[a]\nLoop(Say hi)\n"
SECONDS = 2
MIN_LINES = 1000

failures = []
for name, cmd in (
    ("python", ["python3", "-u", PY]),
    ("seed", [SEED]),
):
    with tempfile.TemporaryDirectory() as tmp:
        prog = os.path.join(tmp, "inf.ipsum")
        out = os.path.join(tmp, "out.txt")
        with open(prog, "w") as f:
            f.write(PROG)
        with open(out, "w") as outfile:
            proc = subprocess.run(
                ["timeout", str(SECONDS)] + cmd + [prog],
                stdout=outfile, stderr=subprocess.STDOUT, cwd=tmp,
            )
        with open(out) as f:
            lines = sum(1 for _ in f)
        ok = proc.returncode == 124 and lines >= MIN_LINES
        print(f"{name}: exit {proc.returncode} (want 124), "
              f"{lines} lines (want >= {MIN_LINES}): "
              f"{'ok' if ok else 'FAIL'}")
        if not ok:
            failures.append(name)

if failures:
    print("FAIL: " + ", ".join(failures))
    sys.exit(1)
print("PASS: bare Loop runs forever in both interpreters")
