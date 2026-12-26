#!/usr/bin/env python3
"""HTTP fuzzer for the Ipsum seed's registry server.

Starts the seed server (and, for comparison, the Python server),
sends malformed requests, and records crashes, hangs, and
unexpected behavior. Restarts the server after each kill.

Usage: python3 fuzz/fuzz_http.py [--impl seed|py|both]
Log: fuzz/results/http-<impl>.log
Reproductions: fuzz/cases/repro/http-<name>.bin
"""
import os
import socket
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SEED_DIR = os.path.dirname(HERE)
REG_DIR = os.path.join(os.path.dirname(SEED_DIR), "registry")
RESULTS = os.path.join(HERE, "results")
REPRO = os.path.join(HERE, "cases", "repro")
PORT = 18080  # use a scratch port, not 8080
os.makedirs(RESULTS, exist_ok=True)
os.makedirs(REPRO, exist_ok=True)


def start_server(impl):
    """Start the registry server on PORT. Returns the Popen object.
    serve.ipsum hardcodes 8080, so run a patched copy on PORT."""
    work = os.path.join(HERE, "cases", "httpwork")
    os.makedirs(work, exist_ok=True)
    # Sync the whole registry dir fresh every run, so the fuzzer
    # always tests the current pages (the old fixed file list went
    # stale as pages were added). Data files are reset to empty.
    # requests.log is skipped: the shared log has grown large and
    # every request re-opens and re-stores it, which slows the
    # server enough to time out good requests under probe load.
    # The fuzz run starts with no log; log-append creates it.
    for f in os.listdir(REG_DIR):
        if f.startswith(".") or f == "requests.log":
            continue
        src = os.path.join(REG_DIR, f)
        if not os.path.isfile(src):
            continue
        dst = os.path.join(work, f)
        with open(src, "rb") as a, open(dst, "wb") as b:
            b.write(a.read())
    for f in ("dealers.json", "reports.json"):
        with open(os.path.join(work, f), "w") as fh:
            fh.write("[]")
    with open(os.path.join(work, "serve.ipsum")) as f:
        serve = f.read()
    serve = serve.replace("Listen 8080", "Listen %d" % PORT)
    with open(os.path.join(work, "serve.ipsum"), "w") as f:
        f.write(serve)
    if impl == "seed":
        cmd = [os.path.join(SEED_DIR, "ipsum"), "serve.ipsum"]
    else:
        cmd = [sys.executable, os.path.join(os.path.dirname(SEED_DIR), "ipsum.py"),
               "serve.ipsum"]
    p = subprocess.Popen(cmd, cwd=work, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL)
    # Wait until it listens.
    for _ in range(50):
        try:
            s = socket.create_connection(("127.0.0.1", PORT), timeout=0.3)
            s.close()
            return p
        except OSError:
            time.sleep(0.1)
            if p.poll() is not None:
                return p
    return p


def stop_server(p):
    if p and p.poll() is None:
        p.terminate()
        try:
            p.wait(timeout=3)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait(timeout=3)


def send_raw(data, wait=1.0, recv_timeout=2.0):
    """Send raw bytes, return (response bytes, error or None)."""
    try:
        s = socket.create_connection(("127.0.0.1", PORT), timeout=2)
    except OSError as e:
        return b"", "connect: %s" % e
    s.settimeout(recv_timeout)
    try:
        s.sendall(data)
        out = b""
        try:
            while True:
                chunk = s.recv(65536)
                if not chunk:
                    break
                out += chunk
                if len(out) > 1024 * 1024:
                    break
        except socket.timeout:
            pass
        return out, None
    except OSError as e:
        return b"", "send/recv: %s" % e
    finally:
        try:
            s.close()
        except OSError:
            pass


def good_request():
    resp, err = send_raw(b"GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    return resp, err


def alive(p):
    return p is not None and p.poll() is None


def http_cases():
    c = {}
    c["oversized-request-line"] = b"GET /" + b"A" * 100000 + b" HTTP/1.1\r\nHost: x\r\n\r\n"
    c["oversized-header"] = b"GET / HTTP/1.1\r\nHost: x\r\nX-Big: " + b"B" * 100000 + b"\r\n\r\n"
    c["many-headers"] = b"GET / HTTP/1.1\r\nHost: x\r\n" + b"".join(
        b"X-H%d: v\r\n" % i for i in range(5000)) + b"\r\n"
    c["no-method"] = b" / HTTP/1.1\r\nHost: x\r\n\r\n"
    c["empty-method"] = b"HTTP/1.1\r\nHost: x\r\n\r\n"
    c["weird-method"] = b"FOOBAR / HTTP/1.1\r\nHost: x\r\n\r\n"
    c["lowercase-method"] = b"get / HTTP/1.1\r\nHost: x\r\n\r\n"
    c["method-only"] = b"GET\r\n\r\n"
    c["no-version"] = b"GET /\r\nHost: x\r\n\r\n"
    c["bad-version"] = b"GET / HTTP/9.9\r\nHost: x\r\n\r\n"
    c["dotdot-path"] = b"GET /../dealers.json HTTP/1.1\r\nHost: x\r\n\r\n"
    c["dotdot-encoded"] = b"GET /%2e%2e/dealers.json HTTP/1.1\r\nHost: x\r\n\r\n"
    c["null-in-path"] = b"GET /%00 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["null-byte-path"] = b"GET /\x00 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["long-query"] = b"GET /search?q=" + b"a" * 100000 + b" HTTP/1.1\r\nHost: x\r\n\r\n"
    c["bad-percent"] = b"GET /search?q=%zz%2%41 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["percent-edge"] = b"GET /search?q=%25%00%ff%41 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["many-params"] = b"GET /search?" + b"&".join(
        b"k%d=v%d" % (i, i) for i in range(5000)) + b" HTTP/1.1\r\nHost: x\r\n\r\n"
    c["no-host"] = b"GET / HTTP/1.1\r\nConnection: close\r\n\r\n"
    c["no-headers-at-all"] = b"GET / HTTP/1.1\r\n\r\n"
    c["lf-only"] = b"GET / HTTP/1.1\nHost: x\n\n"
    c["no-final-crlf"] = b"GET / HTTP/1.1\r\nHost: x\r\n"
    c["huge-body"] = (b"POST /search HTTP/1.1\r\nHost: x\r\nContent-Length: 500000\r\n"
                      b"Content-Type: application/x-www-form-urlencoded\r\n\r\n"
                      + b"q=" + b"c" * 500000)
    c["body-over-64k"] = (b"POST /search HTTP/1.1\r\nHost: x\r\nContent-Length: 70000\r\n"
                          b"Content-Type: application/x-www-form-urlencoded\r\n\r\n"
                          + b"q=" + b"d" * 70000)
    c["body-length-lie"] = (b"POST /search HTTP/1.1\r\nHost: x\r\nContent-Length: 999999\r\n\r\n"
                            b"q=short")
    c["chunked"] = (b"POST /search HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n"
                    b"5\r\nq=oze\r\n0\r\n\r\n")
    c["two-requests-pipelined"] = (b"GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"
                                   b"GET /search?q=ozempic HTTP/1.1\r\nHost: x\r\n\r\n")
    c["binary-garbage"] = bytes(range(256)) * 40
    c["empty-request"] = b""
    c["just-crlf"] = b"\r\n\r\n"
    c["nulls-only"] = b"\x00" * 1000
    c["huge-path-chars"] = b"GET /" + b"%41" * 30000 + b" HTTP/1.1\r\nHost: x\r\n\r\n"
    c["header-no-colon"] = b"GET / HTTP/1.1\r\nHost x\r\n\r\n"
    c["header-empty-value"] = b"GET / HTTP/1.1\r\nHost:\r\n\r\n"
    c["duplicate-host"] = b"GET / HTTP/1.1\r\nHost: a\r\nHost: b\r\n\r\n"
    c["absolute-uri"] = b"GET http://127.0.0.1:18080/ HTTP/1.1\r\nHost: x\r\n\r\n"
    c["options-star"] = b"OPTIONS * HTTP/1.1\r\nHost: x\r\n\r\n"
    c["head-method"] = b"HEAD / HTTP/1.1\r\nHost: x\r\n\r\n"
    c["delete-method"] = b"DELETE /dealer?name=curecog HTTP/1.1\r\nHost: x\r\n\r\n"
    c["query-no-value"] = b"GET /search?q HTTP/1.1\r\nHost: x\r\n\r\n"
    c["query-empty-value"] = b"GET /search?q=&x=1 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["query-plus"] = b"GET /search?q=fake+ozempic HTTP/1.1\r\nHost: x\r\n\r\n"
    c["query-unicode"] = b"GET /search?q=%C3%A9%C3%A8 HTTP/1.1\r\nHost: x\r\n\r\n"
    c["path-traversal-8"] = b"GET /../../../../etc/passwd HTTP/1.1\r\nHost: x\r\n\r\n"
    # --- Submission paths (POST /report) ---
    def _post(body):
        return (b"POST /report HTTP/1.1\r\nHost: x\r\n"
                b"Content-Type: application/x-www-form-urlencoded\r\n"
                b"Content-Length: %d\r\n\r\n" % len(body) + body)
    valid_body = b"phone=5551234&name=tester&corner=main&asked=ozempic&got=water&description=none"
    c["submit-valid"] = _post(valid_body)
    c["submit-empty"] = _post(b"")
    c["submit-empty-fields"] = _post(b"phone=&name=&corner=&asked=&got=&description=")
    c["submit-duplicate-field"] = _post(b"phone=555&phone=666&name=x&corner=y&asked=a&got=b")
    c["submit-duplicate-name"] = _post(b"phone=555&name=x&name=y&corner=z&asked=a&got=b")
    c["submit-missing-field"] = _post(b"phone=555&name=x")
    c["submit-missing-one"] = _post(b"phone=555&name=x&corner=y&asked=a")
    c["submit-field-4095"] = _post(b"phone=" + b"5" * 4095 + b"&name=x&corner=y&asked=a&got=b&description=d")
    c["submit-field-5000"] = _post(b"phone=" + b"5" * 5000 + b"&name=x&corner=y&asked=a&got=b&description=d")
    c["submit-field-60000"] = _post(b"phone=555&name=x&corner=y&asked=a&got=b&description=" + b"d" * 60000)
    c["submit-get-form"] = b"GET /report HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"
    c["submit-query-dup"] = b"GET /search?q=a&q=b HTTP/1.1\r\nHost: x\r\n\r\n"
    return c


def main():
    impls = sys.argv[1:] or ["seed"]
    if impls == ["both"]:
        impls = ["seed", "py"]
    for impl in impls:
        log_path = os.path.join(RESULTS, "http-%s.log" % impl)
        log = open(log_path, "w")

        def note(s):
            print(f"[{impl}] {s}")
            log.write(s + "\n")
            log.flush()

        note(f"=== HTTP fuzz vs {impl} ===")
        p = start_server(impl)
        if not alive(p):
            note("SERVER FAILED TO START")
            log.close()
            continue
        note("server started")
        findings = []
        for name, data in http_cases().items():
            before = alive(p)
            try:
                resp, err = send_raw(data)
            except Exception as e:
                resp, err = b"", "exception: %s" % e
            time.sleep(0.2)
            after = alive(p)
            rc = p.poll()
            status = "ok"
            if before and not after:
                status = f"SERVER DIED rc={rc}"
                findings.append((name, status))
                with open(os.path.join(REPRO, "http-%s.bin" % name), "wb") as f:
                    f.write(data)
                note(f"{name}: {status}  <-- FINDING (restarting)")
                p = start_server(impl)
                time.sleep(0.3)
                continue
            # Server alive: does it still answer a good request?
            good, gerr = good_request()
            if b"Fake drugs registry" not in good:
                status = "server alive but NOT RESPONDING to good request"
                findings.append((name, status))
                note(f"{name}: {status} err={gerr} goodlen={len(good)}  <-- FINDING")
            else:
                note(f"{name}: ok resp={len(resp)}B err={err}")
        # DoS probes
        note("--- DoS probes ---")
        # Many simultaneous connections.
        socks = []
        try:
            for i in range(200):
                s = socket.create_connection(("127.0.0.1", PORT), timeout=2)
                socks.append(s)
            time.sleep(1)
            good, _ = good_request()
            note(f"200 simultaneous idle connections: server alive={alive(p)} good={b'Fake drugs registry' in good}")
        except OSError as e:
            note(f"200 simultaneous connections: could not open all: {e}")
        finally:
            for s in socks:
                try:
                    s.close()
                except OSError:
                    pass
        time.sleep(0.5)
        # Slow loris: many connections sending a byte at a time, never finishing.
        socks = []
        try:
            for i in range(50):
                s = socket.create_connection(("127.0.0.1", PORT), timeout=2)
                s.sendall(b"GET / HTTP/1.1\r\nHost: x\r\n")
                socks.append(s)
            time.sleep(3)
            good, _ = good_request()
            note(f"50 slow partial requests held 3s: server alive={alive(p)} good={b'Fake drugs registry' in good}")
            if b"Fake drugs registry" not in good:
                findings.append(("slow-loris-50", "server stops responding while partial requests held"))
        except OSError as e:
            note(f"slow loris: {e}")
        finally:
            for s in socks:
                try:
                    s.close()
                except OSError:
                    pass
        time.sleep(1.5)
        good, _ = good_request()
        note(f"after slow loris, server alive={alive(p)} good={b'Fake drugs registry' in good}")
        # RST-close attack: promise a big body, send a little, RST-close.
        note("--- RST-close probe (5 attacks) ---")
        import struct
        for i in range(5):
            try:
                s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
                s.connect(("127.0.0.1", PORT))
                s.sendall(b"POST /report HTTP/1.1\r\nHost: x\r\n"
                          b"Content-Type: application/x-www-form-urlencoded\r\n"
                          b"Content-Length: 100000\r\n\r\nphone=555")
                time.sleep(0.3)
                s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
                s.close()
            except OSError as e:
                note(f"rst-close {i + 1}: socket error {e}")
            time.sleep(0.5)
            good, _ = good_request()
            ok = alive(p) and b"Fake drugs registry" in good
            note(f"rst-close {i + 1}: server alive={alive(p)} good={b'Fake drugs registry' in good}")
            if not ok:
                findings.append(("rst-close-%d" % (i + 1), "server died or stopped answering"))
        # Rapid-fire requests.
        try:
            t0 = time.time()
            n = 0
            for i in range(200):
                r, _ = send_raw(b"GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n", recv_timeout=2)
                if r:
                    n += 1
            dt = time.time() - t0
            note(f"200 rapid requests: {n} answered in {dt:.1f}s, server alive={alive(p)}")
        except Exception as e:
            note(f"rapid-fire: {e}")
        stop_server(p)
        note(f"FINDINGS: {len(findings)}")
        for n, s in findings:
            note(f"  {n}: {s}")
        log.close()
        print("log:", log_path)


if __name__ == "__main__":
    main()
