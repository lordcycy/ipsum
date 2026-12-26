#!/usr/bin/env python3
"""Round 3: is the item-count crash in Show, Count, or Open?"""
import os
import subprocess

SEED = "/home/hatch/workspace/ipsum/seed/ipsum"
TMP = "/home/hatch/workspace/ipsum/seed/fuzz/cases/tmp"
os.makedirs(TMP, exist_ok=True)


def run_prog(text, timeout=5):
    p = os.path.join(TMP, "m.ipsum")
    with open(p, "wb") as f:
        f.write(text.encode("latin1") if isinstance(text, str) else text)
    try:
        r = subprocess.run([SEED, p], cwd=TMP, capture_output=True, timeout=timeout)
        return r.returncode
    except subprocess.TimeoutExpired:
        return "HANG"


def run_open(data, extra="Show\nCount\n", timeout=5):
    jf = os.path.join(TMP, "m.json")
    with open(jf, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())
    return run_prog("Open m.json\n" + extra, timeout)


def items(n):
    return ('[' + ','.join('["i","x"]' % () for _ in range(n)) + ']').encode()


print("== item count: which command crashes? ==")
for n in (1800, 1850, 1900):
    print(f"n={n} Open+Count rc={run_open(items(n), 'Count\n')}")
    print(f"n={n} Open+Show rc={run_open(items(n), 'Show\n')}")
    print(f"n={n} Open only rc={run_open(items(n), '')}")
print("== Open-only boundary ==")
for n in (2000, 3000, 4000, 5000):
    print(f"n={n} Open only rc={run_open(items(n), '')}")
print("== list built by Add, then Show ==")
for n in (1800, 1900, 5000):
    prog = "".join("Add i\n" for _ in range(n)) + "Show\n"
    print(f"Add x{n} + Show rc={run_prog(prog)}")
print("== list built by Add, then Count ==")
for n in (1900, 5000, 8192, 9000):
    prog = "".join("Add i\n" for _ in range(n)) + "Count\n"
    print(f"Add x{n} + Count rc={run_prog(prog)}")

print("== string length binary search ==")
lo, hi = 768, 800
while hi - lo > 1:
    mid = (lo + hi) // 2
    data = b'["' + b'a' * (mid * 1024) + b'"]'
    rc = run_open(data, "Show\nCount\n")
    print(f"strlen={mid}KB rc={rc}")
    if rc == 0:
        lo = mid
    else:
        hi = mid
print(f"string crash boundary: OK up to {lo}KB, crashes at {hi}KB")

print("== array depth binary search ==")
lo, hi = 1500, 2000
while hi - lo > 50:
    mid = (lo + hi) // 2
    data = b'[' * mid + b'"x"' + b']' * mid
    rc = run_open(data, "Show\nCount\n")
    print(f"depth={mid} rc={rc}")
    if rc == 0:
        lo = mid
    else:
        hi = mid
print(f"depth crash boundary: OK up to {lo}, crashes at {hi}")
