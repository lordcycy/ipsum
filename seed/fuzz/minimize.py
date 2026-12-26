#!/usr/bin/env python3
"""Minimize the offline findings: find the smallest input that segfaults."""
import os
import subprocess

SEED = "/home/hatch/workspace/ipsum/seed/ipsum"
PY = "/home/hatch/workspace/ipsum/ipsum.py"
TMP = "/home/hatch/workspace/ipsum/seed/fuzz/cases/tmp"
os.makedirs(TMP, exist_ok=True)


def run_seed_prog(text, timeout=5):
    p = os.path.join(TMP, "m.ipsum")
    with open(p, "wb") as f:
        f.write(text.encode("latin1") if isinstance(text, str) else text)
    try:
        r = subprocess.run([SEED, p], cwd=TMP, capture_output=True, timeout=timeout)
        return r.returncode
    except subprocess.TimeoutExpired:
        return "HANG"


def run_seed_open(data, extra="Show\nCount\n", timeout=5):
    jf = os.path.join(TMP, "m.json")
    with open(jf, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())
    return run_seed_prog("Open m.json\n" + extra, timeout)


def show(name, rc):
    print(f"{name}: rc={rc}")


print("== quote-only variants ==")
show('lone quote', run_seed_prog('"\nShow\n'))
show('lone quote no Show', run_seed_prog('"\n'))
show('quote pair empty', run_seed_prog('""\nShow\n'))
show('quote word', run_seed_prog('"hi"\nShow\n'))

print("== JSON object variants ==")
show('{"a": 1}', run_seed_open(b'{"a": 1}'))
show('{"a": 1} Open only', run_seed_open(b'{"a": 1}', extra=""))
show('{"a": "x"}', run_seed_open(b'{"a": "x"}'))
show('{}', run_seed_open(b'{}'))
show('{} Open only', run_seed_open(b'{}', extra=""))
show('[{"a": 1}]', run_seed_open(b'[{"a": 1}]'))
show('[{"a": 1}] Open only', run_seed_open(b'[{"a": 1}]', extra=""))

print("== duplicate keys ==")
show('[{"a": 1, "a": 2}]', run_seed_open(b'[{"a": 1, "a": 2}]'))
show('[{"a": 1, "b": 2}]', run_seed_open(b'[{"a": 1, "b": 2}]'))
show('{"a": 1, "a": 2}', run_seed_open(b'{"a": 1, "a": 2}'))

print("== truncated object ==")
show('{"a": 1, "b": ', run_seed_open(b'{"a": 1, "b": '))
show('{"a": 1,', run_seed_open(b'{"a": 1,'))
show('{"a":', run_seed_open(b'{"a":'))
show('{"a"', run_seed_open(b'{"a"'))
show('{"', run_seed_open(b'{"'))
show('{', run_seed_open(b'{'))

print("== nested empty ==")
show('[[], {}, [[]], {"a": []}]', run_seed_open(b'[[], {}, [[]], {"a": []}]'))
show('[[]]', run_seed_open(b'[[]]'))
show('[{}]', run_seed_open(b'[{}]'))
show('[[[]]]', run_seed_open(b'[[[]]]'))
show('{"a": []}', run_seed_open(b'{"a": []}'))

print("== item count boundary (array of [\"i\",\"x\"]) ==")
for n in (100, 500, 1000, 1023, 1024, 1025, 1100, 1500):
    data = ('[' + ','.join('["i%d","x"]' % i for i in range(n)) + ']').encode()
    show(f"items={n}", run_seed_open(data))

print("== nesting depth boundary ==")
for d in (10, 50, 100, 200, 500, 1000):
    data = b'[' * d + b'"x"' + b']' * d
    show(f"depth={d}", run_seed_open(data))
for d in (10, 50, 100, 200, 500):
    data = b'{"a":' * d + b'1' + b'}' * d
    show(f"objdepth={d}", run_seed_open(data))

print("== file size boundary (single string) ==")
for kb in (100, 500, 900, 1000, 1020, 1023, 1024, 1030, 1100):
    data = b'["' + b'a' * (kb * 1024) + b'"]'
    show(f"strlen={kb}KB", run_seed_open(data))

print("== long string under 1MB total ==")
show('200KB string', run_seed_open(b'[["' + b'x' * 200000 + b'"]]'))
show('900KB string', run_seed_open(b'[["' + b'x' * 900000 + b'"]]'))
