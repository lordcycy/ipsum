#!/usr/bin/env python3
"""Check "or" between commands picks one at random, in both interpreters.

`Add red or Add blue` must add red on some runs and blue on others:
the choice is per run, and each side has an equal chance. This runs
the same line many times through each interpreter and checks that
both outcomes occur (not only one). It is a separate check script,
not a compare test, because the outputs differ per run by design.
Run: python3 random-or-check.py
"""
import os
import subprocess
import sys
import tempfile
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
SEED = os.path.join(HERE, "..", "ipsum")
PY = os.path.join(HERE, "..", "..", "ipsum.py")
PROG = "[]\nAdd red or Add blue\nShow\n"
PROG3 = "[]\nAdd red or Add blue or Add green\nShow\n"
RUNS = 40

failures = []
for name, cmd, prog, want in (
    ("python 2-way", ["python3", "-u", PY], PROG, {"red", "blue"}),
    ("seed 2-way", [SEED], PROG, {"red", "blue"}),
    ("python 3-way", ["python3", "-u", PY], PROG3,
     {"red", "blue", "green"}),
    ("seed 3-way", [SEED], PROG3, {"red", "blue", "green"}),
):
    counts = Counter()
    with tempfile.TemporaryDirectory() as tmp:
        progfile = os.path.join(tmp, "or.ipsum")
        with open(progfile, "w") as f:
            f.write(prog)
        for _ in range(RUNS):
            out = subprocess.run(
                cmd + [progfile], capture_output=True, text=True, cwd=tmp,
            )
            # The output is one line: [[red]] or [[blue]] or [[green]].
            line = out.stdout.strip()
            for word in want:
                if word in line:
                    counts[word] += 1
                    break
    seen = set(counts)
    ok = seen == want
    print(f"{name}: {dict(counts)} (want all of {sorted(want)}): "
          f"{'ok' if ok else 'FAIL'}")
    if not ok:
        failures.append(name)

if failures:
    print("FAIL: " + ", ".join(failures))
    sys.exit(1)
print("PASS: 'or' between commands picks at random in both interpreters")
