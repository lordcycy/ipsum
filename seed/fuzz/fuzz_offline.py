#!/usr/bin/env python3
"""Offline fuzzer for the Ipsum seed: malformed .ipsum programs and
malformed JSON files fed through Open. Run from the seed directory.

Usage: python3 fuzz/fuzz_offline.py [--seed N]
Writes a log to fuzz/results/offline-<seed>.log and saves a minimal
reproduction for every crash or hang in fuzz/cases/repro/.
"""
import json
import os
import random
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SEED_DIR = os.path.dirname(HERE)
IPSUM = os.path.join(SEED_DIR, "ipsum")
PY = os.path.join(os.path.dirname(SEED_DIR), "ipsum.py")
CASES = os.path.join(HERE, "cases")
REPRO = os.path.join(CASES, "repro")
RESULTS = os.path.join(HERE, "results")
TIMEOUT = 5

os.makedirs(REPRO, exist_ok=True)
os.makedirs(RESULTS, exist_ok=True)


def run_seed(prog_path, cwd, timeout=TIMEOUT):
    """Run the seed on a program. Returns (rc, stdout, stderr, timed_out)."""
    try:
        p = subprocess.run([IPSUM, prog_path], cwd=cwd, capture_output=True,
                           timeout=timeout)
        return p.returncode, p.stdout, p.stderr, False
    except subprocess.TimeoutExpired as e:
        return None, e.stdout or b"", e.stderr or b"", True


def run_py(prog_path, cwd, timeout=TIMEOUT):
    try:
        p = subprocess.run([sys.executable, PY, prog_path], cwd=cwd,
                           capture_output=True, timeout=timeout)
        return p.returncode, p.stdout, p.stderr, False
    except subprocess.TimeoutExpired as e:
        return None, e.stdout or b"", e.stderr or b"", True


def verdict(rc, timed_out):
    if timed_out:
        return "HANG"
    if rc is None:
        return "HANG"
    if rc < 0:
        return f"CRASH signal {-rc}"
    if rc != 0:
        return f"EXIT {rc}"
    return "ok"


def save_repro(name, data, prog=None):
    path = os.path.join(REPRO, name)
    with open(path, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())
    if prog:
        with open(path + ".prog", "w") as f:
            f.write(prog)
    return path


def program_cases(rng):
    """Yield (name, program text) for malformed .ipsum programs."""
    cases = {}
    cases["long-line"] = "Show\n" + "A" * 100000 + "\n"
    cases["long-word"] = "[" + "x" * 100000 + "]\nShow\n"
    cases["unmatched-open-bracket"] = "[car red 4\nShow\n"
    cases["unmatched-close-bracket"] = "car red 4]\nShow\n"
    cases["many-brackets"] = "[" * 5000 + "]\nShow\n"
    cases["unclosed-quote"] = '"hello\nShow\n'
    cases["quote-only"] = '"\nShow\n'
    cases["null-bytes"] = b"[a\x00b]\nShow\n".decode("latin1")
    cases["invalid-utf8"] = b"[caf\xff\xfe]\nShow\n".decode("latin1")
    cases["many-items"] = "[" + ", ".join("item%d" % i for i in range(20000)) + "]\nCount\n"
    cases["nested-lists"] = "[" * 200 + "x" + "]" * 200 + "\nShow\n"
    cases["nested-lists-1000"] = "[" * 1000 + "x" + "]" * 1000 + "\nShow\n"
    cases["loop-huge"] = "[a]\nLoop(Add b)*1000000000\nCount\n"
    cases["loop-negative"] = "[a]\nLoop(Add b)*-1\nCount\n"
    cases["loop-nonnumber"] = "[a]\nLoop(Add b)*x\nCount\n"
    cases["loop-zero"] = "[a]\nLoop(Add b)*0\nCount\n"
    cases["loop-until-never"] = "[a]\nLoop(Add b) until count is 999999999\nCount\n"
    cases["loop-nested-deep"] = "[a]\nLoop(Loop(Add b)*10)*10\nCount\n"
    cases["if-malformed"] = "[red]\nIf red = \nShow\n"
    cases["if-no-comma"] = "[red]\nIf red = true Add blue\nShow\n"
    cases["if-empty"] = "If\nShow\n"
    cases["math-div-zero"] = "10/0=?\n"
    cases["math-mod-zero"] = "10%0=?\n"
    cases["math-huge"] = "99999999999999999999999999+1=?\n"
    cases["math-negative"] = "-5+3=?\n"
    cases["math-only-op"] = "+=?\n"
    cases["math-empty"] = "=?\n"
    cases["count-huge-word"] = "[" + "w" * 50000 + "]\nCount w\n"
    cases["join-huge"] = "[a, b]\nJoin words with " + "z" * 50000 + "\nShow\n"
    cases["split-many"] = "[" + "x" * 20000 + "]\nSplit by x\nCount\n"
    cases["get-out-of-range"] = "[a, b]\nGet 99\n"
    cases["get-zero"] = "[a, b]\nGet 0\n"
    cases["get-negative"] = "[a, b]\nGet -1\n"
    cases["empty-program"] = ""
    cases["only-comment"] = "this is a comment that never ends\n"
    cases["comment-no-bang"] = "a comment\nKeep red\n"
    cases["crlf"] = "[a, b]\r\nKeep a\r\nShow\r\n"
    cases["no-trailing-newline"] = "[a, b]\nShow"
    cases["tabs"] = "[a\tb]\nShow\n"
    cases["only-brackets"] = "[]\nShow\nCount\n"
    cases["link-malformed"] = "Link a to b\nShow\n"
    cases["link-empty"] = "Link\nShow\n"
    cases["linked-malformed"] = "Linked to\nShow\n"
    cases["unknown-long"] = "Z" * 10000 + " red\n"
    cases["many-lines"] = "".join("Add line%d\n" % i for i in range(50000))
    cases["sort-huge"] = "[" + ", ".join("w%d" % i for i in range(5000)) + "]\nSort\nShow\n"
    # Random mutations of a valid program.
    base = "[car red 4, car red 2]\nKeep red\nShow\nCount\n"
    for i in range(30):
        data = bytearray(base.encode())
        for _ in range(rng.randint(1, 12)):
            pos = rng.randrange(len(data))
            data[pos] = rng.randrange(256)
        cases["randmut-%02d" % i] = bytes(data).decode("latin1")
    # Pure random binary garbage as a program.
    for i in range(10):
        n = rng.choice([10, 100, 1000, 10000])
        cases["randbin-%02d" % i] = bytes(rng.randrange(256) for _ in range(n)).decode("latin1")
    return cases


def json_cases(rng):
    """Yield (name, file bytes) for malformed JSON fed through Open."""
    cases = {}
    cases["truncated-array"] = b'[["a","b"],["c"'
    cases["truncated-object"] = b'{"a": 1, "b": '
    cases["unclosed-bracket"] = b'[[[[['
    cases["unclosed-quote"] = b'[["abc]'
    cases["unclosed-string-eof"] = b'["abc'
    cases["empty"] = b''
    cases["whitespace-only"] = b'   \n\t  '
    cases["trailing-garbage"] = b'[["a"]]\nGARBAGE{{{'
    cases["trailing-comma"] = b'[["a"],]'
    cases["leading-comma"] = b'[,["a"]]'
    cases["single-quotes"] = b"[['a','b']]"
    cases["unquoted-keys"] = b'[{a: 1}]'
    cases["duplicate-keys"] = b'[{"a": 1, "a": 2}]'
    cases["deep-nest"] = b'[' * 5000 + b']' * 5000
    cases["deep-nest-100"] = b'[' * 100 + b'"x"' + b']' * 100
    cases["deep-nest-obj"] = b'{"a":' * 2000 + b'1' + b'}' * 2000
    cases["long-string"] = b'[["' + b'x' * 200000 + b'"]]'
    cases["long-string-2mb"] = b'[["' + b'y' * 2000000 + b'"]]'
    cases["invalid-utf8"] = b'[["caf\xff\xfe"]]'
    cases["null-in-string"] = b'[["a\x00b"]]'
    cases["number-huge"] = b'[1234567890123456789012345678901234567890]'
    cases["number-float"] = b'[1e999, -1e999, 0.1, -0.5]'
    cases["number-bad"] = b'[01, 1., .5, 0x10, NaN, Infinity]'
    cases["bool-null"] = b'[true, false, null]'
    cases["bare-number"] = b'42'
    cases["bare-string"] = b'"hello"'
    cases["bare-true"] = b'true'
    cases["many-items"] = ('[' + ','.join('["item%d","x"]' % i for i in range(5000)) + ']').encode()
    cases["many-items-2000"] = ('[' + ','.join('["item%d","x"]' % i for i in range(2000)) + ']').encode()
    cases["over-1mb"] = b'[' + b'"' + b'a' * (1024 * 1024 + 100) + b'"' + b']'
    cases["just-over-1mb"] = b'[' + b'"' + b'a' * (1024 * 1024) + b'"' + b']'
    cases["object"] = b'{"name": "x", "site": "y", "n": 3}'
    cases["empty-array"] = b'[]'
    cases["empty-object"] = b'{}'
    cases["nested-empty"] = b'[[], {}, [[]], {"a": []}]'
    cases["crlf-json"] = b'[["a","b"],\r\n["c","d"]]\r\n'
    cases["bom"] = b'\xef\xbb\xbf[["a"]]'
    # Random mutations of the real dealers.json.
    with open(os.path.join(os.path.dirname(SEED_DIR), "registry", "dealers.json"), "rb") as f:
        real = f.read()
    for i in range(30):
        data = bytearray(real)
        for _ in range(rng.randint(1, 10)):
            pos = rng.randrange(len(data))
            data[pos] = rng.randrange(256)
        cases["dealers-mut-%02d" % i] = bytes(data)
    for i in range(10):
        n = rng.choice([50, 500, 5000])
        cases["randjson-%02d" % i] = bytes(rng.randrange(256) for _ in range(n))
    return cases


def main():
    seed = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[1] == "--seed" else 1234
    rng = random.Random(seed)
    log_path = os.path.join(RESULTS, "offline-%d.log" % seed)
    log = open(log_path, "w")
    tmp = os.path.join(CASES, "tmp")
    os.makedirs(tmp, exist_ok=True)

    def note(s):
        print(s)
        log.write(s + "\n")
        log.flush()

    findings = []

    # --- Part 1: malformed programs ---
    note("=== Part 1: malformed .ipsum programs ===")
    prog_cases = program_cases(rng)
    for name, text in prog_cases.items():
        prog = os.path.join(tmp, "prog.ipsum")
        with open(prog, "wb") as f:
            f.write(text.encode("latin1"))
        rc, out, err, to = run_seed(prog, tmp)
        v = verdict(rc, to)
        py_rc, py_out, py_err, py_to = run_py(prog, tmp)
        py_v = verdict(py_rc, py_to)
        flag = ""
        if v != "ok":
            flag = "  <-- FINDING"
            findings.append(("program", name, v, text))
            save_repro("prog-" + name + ".ipsum", text)
        elif out != py_out and name not in ("sort-huge",):
            # Output differs from Python; note but only flag if wild.
            flag = "  (differs from Python)"
        note(f"prog {name}: seed={v} py={py_v}{flag}")

    # --- Part 2: malformed JSON through Open ---
    note("=== Part 2: malformed JSON through Open ===")
    jcases = json_cases(rng)
    for name, data in jcases.items():
        jf = os.path.join(tmp, "bad.json")
        with open(jf, "wb") as f:
            f.write(data)
        prog = os.path.join(tmp, "open.ipsum")
        with open(prog, "w") as f:
            f.write("Open bad.json\nShow\nCount\n")
        rc, out, err, to = run_seed(prog, tmp)
        v = verdict(rc, to)
        py_rc, py_out, py_err, py_to = run_py(prog, tmp)
        py_v = verdict(py_rc, py_to)
        flag = ""
        if v != "ok":
            flag = "  <-- FINDING"
            findings.append(("json", name, v, data))
            save_repro("json-" + name + ".json", data, "Open bad.json\nShow\nCount\n")
        note(f"json {name}: seed={v} py={py_v}{flag}")

    note("")
    note(f"TOTAL: {len(prog_cases)} program cases, {len(jcases)} JSON cases")
    note(f"FINDINGS: {len(findings)}")
    for kind, name, v, _ in findings:
        note(f"  {kind} {name}: {v}")
    log.close()
    print("log:", log_path)


if __name__ == "__main__":
    main()
