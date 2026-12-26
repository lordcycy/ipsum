#!/usr/bin/env python3
"""End-to-end WebAuthn tests: run each driver under BOTH interpreters
in a fresh temp dir and check the verdict, the stdout match, and the
state files (sessions, counter, challenges, credentials).

Usage: python3 run-tests.py [case ...]
With no arguments, runs every case.
"""
import json
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
IPSUM = os.path.dirname(HERE)
PY = os.path.join(IPSUM, "ipsum.py")
SEED = os.path.join(IPSUM, "seed", "ipsum")
ROOT = "/tmp/wa-tests"

FLOW_FILES = [f for f in os.listdir(HERE) if f.endswith(".t")]
STATIC = []


def fresh(case):
    d = os.path.join(ROOT, case)
    if os.path.exists(d):
        shutil.rmtree(d)
    os.makedirs(d)
    for f in FLOW_FILES:
        shutil.copy(os.path.join(HERE, f), os.path.join(d, f))
    for f in STATIC:
        shutil.copy(os.path.join(HERE, f), os.path.join(d, f))
    return d


def put(d, name, src_dir, src_name=None):
    shutil.copy(os.path.join(src_dir, src_name or name), os.path.join(d, name))


def put_json(d, name, obj):
    with open(os.path.join(d, name), "w") as f:
        json.dump(obj, f)


def get_json(d, name):
    with open(os.path.join(d, name)) as f:
        return json.load(f)


def run(d, driver):
    py = subprocess.run([sys.executable, PY, driver], cwd=d,
                        capture_output=True, text=True, timeout=120)
    seed = subprocess.run([SEED, driver], cwd=d,
                          capture_output=True, text=True, timeout=120)
    return py, seed


def check(d, py, seed, verdict, state=None, exact_stdout=True):
    errs = []
    if exact_stdout and py.stdout != seed.stdout:
        errs.append("stdout differs between interpreters")
    if py.returncode != 0 or seed.returncode != 0:
        errs.append(f"exit codes py={py.returncode} seed={seed.returncode}")
    if verdict not in py.stdout:
        errs.append(f"verdict {verdict!r} not in stdout")
    if state:
        r = state(d)
        if r:
            errs.extend(r)
    return errs


def no_session(d):
    if get_json(d, "sessions.json") != []:
        return ["sessions.json is not empty"]
    return []


def challenge_consumed(d, token):
    if token in get_json(d, "challenges.json"):
        return [f"challenge {token} was not consumed"]
    return []


def challenge_present(d, token):
    if token not in get_json(d, "challenges.json"):
        return [f"challenge {token} is not stored"]
    return []


def counter_is(d, n):
    creds = get_json(d, "credentials.json")
    if not creds or creds[0][3] != n:
        return [f"stored counter is not {n}: {creds}"]
    return []


def session_for(d, cred_id):
    sessions = get_json(d, "sessions.json")
    if len(sessions) != 1:
        return [f"expected 1 session, got {sessions}"]
    tok, cid, y, m, dd = sessions[0]
    errs = []
    if cid != cred_id:
        errs.append(f"session credential is {cid}, not {cred_id}")
    if len(tok) != 43:
        errs.append(f"session token is {len(tok)} chars, not 43")
    if not all(isinstance(v, int) for v in (y, m, dd)):
        errs.append(f"session expiry is not numeric: {sessions[0]}")
    return errs


FIX = os.path.join(HERE, "fixtures")
TAMPER = os.path.join(HERE, "tamper")
BASE_CHAL = "Bsdyhxk2pxDRO_H8gcT28yHhaJbhQGDIdIw5W7mc6h4"
ENROLL_CHAL = "XGYl0CTFzxKOLBdF5LNU-cjghvaScPfHClXBmYaHI6M"
CRED_ID = "14Om7MCDtEe6PGxXWpbVng"


def std_assert(d):
    put(d, "assert-request.json", FIX)
    put(d, "challenges.json", FIX)
    put(d, "credentials.json", FIX)
    put_json(d, "sessions.json", [])


def std_enroll(d, which):
    put(d, "enroll-request.json", FIX, f"enroll-request-{which}.json")
    put(d, "challenges.json", FIX, "enroll-challenges.json")
    put_json(d, "credentials.json", [])
    put_json(d, "sessions.json", [])


CASES = {}


def case(name, driver, setup, verdict, state=None):
    CASES[name] = (driver, setup, verdict, state)


case("assert-valid", "test-assert.ipsum", std_assert, "accepted",
     lambda d: counter_is(d, 1) + challenge_consumed(d, BASE_CHAL)
     + session_for(d, CRED_ID))
case("assert-bad-sig", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "assert-request.json", TAMPER, "assert-bad-sig.json")),
     "rejected bad-signature",
     lambda d: no_session(d) + challenge_consumed(d, BASE_CHAL)
     + counter_is(d, 0))
case("assert-bad-origin", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "assert-request.json", TAMPER, "assert-bad-origin.json")),
     "rejected bad-origin",
     lambda d: no_session(d) + challenge_consumed(d, BASE_CHAL))
case("assert-bad-challenge", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "assert-request.json", TAMPER, "assert-bad-challenge.json")),
     "rejected bad-challenge",
     lambda d: no_session(d) + challenge_present(d, BASE_CHAL))
case("assert-replay", "test-replay.ipsum", std_assert, "rejected bad-challenge",
     lambda d: counter_is(d, 1) + challenge_consumed(d, BASE_CHAL)
     + session_for(d, CRED_ID))
case("assert-old-counter", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "credentials.json", TAMPER, "credentials-counter5.json")),
     "rejected bad-counter",
     lambda d: no_session(d) + challenge_consumed(d, BASE_CHAL)
     + counter_is(d, 5))
case("assert-bad-rpid", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "assert-request.json", TAMPER, "assert-bad-rpid.json")),
     "rejected bad-rpid",
     lambda d: no_session(d) + challenge_consumed(d, BASE_CHAL))
case("assert-bad-flags", "test-assert.ipsum",
     lambda d: (std_assert(d),
                put(d, "assert-request.json", TAMPER, "assert-bad-flags.json")),
     "rejected bad-flags",
     lambda d: no_session(d) + challenge_consumed(d, BASE_CHAL))
case("enroll-none", "test-enroll-none.ipsum",
     lambda d: std_enroll(d, "none"), f"registered {CRED_ID}",
     lambda d: counter_is(d, 0) + challenge_consumed(d, ENROLL_CHAL))
case("enroll-packed", "test-enroll-packed.ipsum",
     lambda d: std_enroll(d, "packed"), f"registered {CRED_ID}",
     lambda d: counter_is(d, 0) + challenge_consumed(d, ENROLL_CHAL))
case("enroll-bad-packed-sig", "test-enroll-packed.ipsum",
     lambda d: (std_enroll(d, "packed"),
                put(d, "enroll-request.json", TAMPER, "enroll-bad-packed-sig.json")),
     "rejected bad-signature",
     lambda d: (get_json(d, "credentials.json") != []
                and ["credential was stored"] or [])
     + challenge_consumed(d, ENROLL_CHAL))
case("issue-challenge", "test-issue.ipsum",
     lambda d: put_json(d, "challenges.json", []), "challenge ",
     lambda d: ([] if len(get_json(d, "challenges.json")) == 1
                else ["challenges.json does not hold 1 token"]))
case("expiry", "test-expiry.ipsum",
     lambda d: None, "[2027, 1, 4]",
     lambda d: [])


def main():
    names = sys.argv[1:] or sorted(CASES)
    passed = failed = 0
    for name in names:
        driver, setup, verdict, state = CASES[name]
        # Each interpreter gets its own fresh dir: the flow mutates
        # state (challenge consumed, counter updated, session made),
        # so running the seed on the Python run's leftovers would
        # fail for the wrong reason.
        dpy = fresh(name + "-py")
        dseed = fresh(name + "-seed")
        setup(dpy)
        setup(dseed)
        shutil.copy(os.path.join(HERE, driver), os.path.join(dpy, driver))
        shutil.copy(os.path.join(HERE, driver), os.path.join(dseed, driver))
        try:
            py = subprocess.run([sys.executable, PY, driver], cwd=dpy,
                                capture_output=True, text=True, timeout=120)
            seed = subprocess.run([SEED, driver], cwd=dseed,
                                  capture_output=True, text=True, timeout=120)
        except subprocess.TimeoutExpired:
            print(f"FAIL {name}: interpreter timed out")
            failed += 1
            continue
        errs = check(dpy, py, seed, verdict, state,
                     exact_stdout=(name != "issue-challenge"))
        if name == "issue-challenge":
            # The token is random, so stdout differs by design; check
            # each run's printed token is the one it stored.
            for d, out in ((dpy, py.stdout), (dseed, seed.stdout)):
                tok = get_json(d, "challenges.json")[0]
                if f"challenge {tok}" not in out:
                    errs.append(f"printed token does not match stored token in {d}")
        # The state checks must hold in the seed's dir too.
        if state:
            errs.extend(state(dseed))
        if name == "expiry":
            want = ["[2027, 1, 4]", "[2027, 3, 1]", "[2027, 3, 7]",
                    "[2026, 2, 7]", "[2027, 1, 1]", "[2028, 2, 29]",
                    "[2100, 3, 1]", "[2000, 2, 29]"]
            for w in want:
                if w not in py.stdout:
                    errs.append(f"expiry {w} not in stdout")
        if name == "assert-replay" and "accepted" not in py.stdout:
            errs.append("first attempt was not accepted")
        if errs:
            failed += 1
            print(f"FAIL {name}: {'; '.join(errs)}")
            print("--- python stdout ---")
            print(py.stdout)
            print("--- seed stdout ---")
            print(seed.stdout)
            if py.stderr:
                print("--- python stderr ---")
                print(py.stderr)
            if seed.stderr:
                print("--- seed stderr ---")
                print(seed.stderr)
        else:
            passed += 1
            print(f"PASS {name}")
    print(f"{passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
