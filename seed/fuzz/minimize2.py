#!/usr/bin/env python3
"""Round 2 minimization: pin down exact crash boundaries."""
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


print("== item count boundary, short items [\"i\",\"x\"] ==")
for n in (1500, 1600, 1800, 1900, 2000, 2048, 2049, 3000):
    data = ('[' + ','.join('["i","x"]' % () for _ in range(n)) + ']').encode()
    print(f"items={n} rc={run_open(data)}")
print("== item count, Open only (no Show/Count) ==")
for n in (2000, 5000):
    data = ('[' + ','.join('["i","x"]' % () for _ in range(n)) + ']').encode()
    print(f"items={n} open-only rc={run_open(data, extra='')}")
print("== item count, long item names ==")
for n in (1024, 1025, 1500, 2000):
    data = ('[' + ','.join('["item%d","x"]' % i for i in range(n)) + ']').encode()
    print(f"items={n} longnames rc={run_open(data)}")

print("== array depth boundary ==")
for d in (1000, 1500, 2000, 3000, 4000, 5000):
    data = b'[' * d + b'"x"' + b']' * d
    print(f"depth={d} rc={run_open(data)}")

print("== string length boundary ==")
for kb in (512, 600, 700, 768, 800, 850, 900):
    data = b'["' + b'a' * (kb * 1024) + b'"]'
    print(f"strlen={kb}KB rc={run_open(data)}")
print("== string length, Open only ==")
for kb in (700, 900):
    data = b'["' + b'a' * (kb * 1024) + b'"]'
    print(f"strlen={kb}KB open-only rc={run_open(data, extra='')}")

print("== file size over 1MB, Open only ==")
for extra_kb in (0, 100):
    data = b'["' + b'a' * (1024 * 1024 + extra_kb * 1024) + b'"]'
    print(f"file~{1024+extra_kb}KB open-only rc={run_open(data, extra='')}")

print("== object: which part crashes? ==")
print('{"a": 1} rc=', run_open(b'{"a": 1}'))
print('{"a": "x"} rc=', run_open(b'{"a": "x"}'))
print('{"a": true} rc=', run_open(b'{"a": true}'))
print('{"a": null} rc=', run_open(b'{"a": null}'))
print('{"a": []} rc=', run_open(b'{"a": []}'))
print('{"a": {}} rc=', run_open(b'{"a": {}}'))
print('{"ab": 1} rc=', run_open(b'{"ab": 1}'))
print('{"a": 1, "b": 2} rc=', run_open(b'{"a": 1, "b": 2}'))

print("== quote-only variants ==")
print('lone " rc=', run_prog('"\n'))
print('"a rc=', run_prog('"a\nShow\n'))
print('a" rc=', run_prog('a"\nShow\n'))
print('"a" rc=', run_prog('"a"\nShow\n'))
print('"" rc=', run_prog('""\nShow\n'))
print('"ab rc=', run_prog('"ab\nShow\n'))
