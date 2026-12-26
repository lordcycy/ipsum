#!/usr/bin/env python3
"""Repro: RST-close after a big-body POST promise must not kill the seed.

Sends POST /report with Content-Length: 100000, a few body bytes, then
RST-closes (SO_LINGER 0). Before the SIGPIPE fix the kernel killed the
seed on the first attack, because the server wrote its answer to the
dead socket with no handler. After the fix the server must survive 5
attacks in a row and keep answering home with 200.

Usage: python3 repro-rst-close.py  (run from anywhere; starts and
kills its own server on port 8080)
"""
import socket
import struct
import subprocess
import sys
import time
import urllib.request

import os

SEED = os.environ.get("SEED_BIN", "/home/hatch/workspace/ipsum/seed/ipsum")
REGISTRY = "/home/hatch/workspace/ipsum/registry"
ATTACKS = 5


def home_ok():
    try:
        with urllib.request.urlopen("http://127.0.0.1:8080/", timeout=5) as r:
            return r.status == 200
    except Exception:
        return False


def rst_attack():
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.connect(("127.0.0.1", 8080))
    s.sendall(
        b"POST /report HTTP/1.1\r\n"
        b"Host: 127.0.0.1:8080\r\n"
        b"Content-Type: application/x-www-form-urlencoded\r\n"
        b"Content-Length: 100000\r\n\r\n"
        b"phone=555"
    )
    time.sleep(0.5)
    # RST-close: discard the unread body and the answer in flight.
    s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
    s.close()


def main():
    proc = subprocess.Popen(
        [SEED, "serve.ipsum"], cwd=REGISTRY,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    try:
        for _ in range(50):
            if home_ok():
                break
            time.sleep(0.2)
        else:
            print("FAIL: server did not come up")
            return 1
        print("home 200 before attacks: ok")
        for i in range(1, ATTACKS + 1):
            rst_attack()
            time.sleep(0.5)
            alive = proc.poll() is None
            ok = home_ok()
            print(f"attack {i}: server alive={alive} home 200={ok}")
            if not alive or not ok:
                print(f"FAIL: server died or stopped answering after attack {i}")
                return 1
        print(f"PASS: survived {ATTACKS}/{ATTACKS} RST-close attacks, home still 200")
        return 0
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        # Port 8080 must be free again.
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        try:
            probe.settimeout(2)
            probe.connect(("127.0.0.1", 8080))
            print("FAIL: port 8080 still open after kill")
            return 1
        except OSError:
            print("port 8080 free after kill: ok")
        finally:
            probe.close()


if __name__ == "__main__":
    sys.exit(main())
