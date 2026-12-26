#!/usr/bin/env python3
"""Live concurrency checks for the Ipsum servers (seed and Python).

Ten simultaneous requests (eight fast, two slow dribblers) must all
be answered, and the fast ones fast; ten simultaneous report
submissions must all land, with no corruption and no lost reports.
Runs against a copy of the registry on a free port, never the live
registry, so it never pollutes the real data. When both servers run,
the same submissions go to both, and one dealer page is compared
byte-for-byte between them.

Usage: python3 concurrency.py [--server seed|py|both] [--quiet]
Exit code 0 when every check passes, 1 otherwise.
"""
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
import urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
IPSUM_DIR = os.path.dirname(os.path.dirname(HERE))
REGISTRY = os.path.join(IPSUM_DIR, 'registry')
SEED_BIN = os.path.join(IPSUM_DIR, 'seed', 'ipsum')
PY_BIN = os.path.join(IPSUM_DIR, 'ipsum.py')

# Ten distinct dealers to submit, the same for both servers so
# their pages can be compared.
SUBMISSIONS = [
    {'phone': '555-000%d' % n, 'name': 'Dealer %d' % n,
     'corner': 'corner %d' % n, 'city': 'Montreal',
     'country': 'Canada', 'note': 'fake ozempic %d' % n}
    for n in range(1, 11)
]


def free_port():
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    probe.bind(('127.0.0.1', 0))
    port = probe.getsockname()[1]
    probe.close()
    return port


def port_free(port):
    # A new server sets SO_REUSEADDR when it listens, so the
    # probe does the same: TIME_WAIT sockets from the closed
    # connections must not count as the port being held.
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        probe.bind(('127.0.0.1', port))
        return True
    except OSError:
        return False
    finally:
        probe.close()


def pids_in_dir(path):
    """Pids whose command line mentions this directory: the server
    and its forked children."""
    found = []
    for name in os.listdir('/proc'):
        if not name.isdigit():
            continue
        try:
            with open('/proc/%s/cmdline' % name, 'rb') as f:
                cmdline = f.read().decode('utf-8', 'replace')
        except OSError:
            continue
        if path in cmdline:
            found.append(int(name))
    return found


def zombie_children(pid):
    """How many children of this pid are zombies (State Z)."""
    count = 0
    for name in os.listdir('/proc'):
        if not name.isdigit():
            continue
        try:
            with open('/proc/%s/stat' % name, 'rb') as f:
                stat = f.read().decode('utf-8', 'replace')
        except OSError:
            continue
        # pid (comm) state ppid ...: the comm may hold spaces.
        rparen = stat.rfind(')')
        if rparen < 0:
            continue
        fields = stat[rparen + 2:].split()
        if len(fields) >= 2 and fields[1] == str(pid) \
                and fields[0] == 'Z':
            count += 1
    return count


def get(port, path, timeout=30):
    req = urllib.request.Request('http://127.0.0.1:%d%s' % (port, path))
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.status, r.read()


def post_report(port, sub, timeout=60):
    body = '&'.join('%s=%s' % (k, urllib.request.quote(str(v), safe=''))
                    for k, v in sub.items())
    req = urllib.request.Request(
        'http://127.0.0.1:%d/report' % port,
        data=body.encode('ascii'), method='POST',
        headers={'Content-Type': 'application/x-www-form-urlencoded'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.status, r.read()


def run_server(name, port):
    """Start one server on a copy of the registry. Returns
    (proc, tempdir, logpath)."""
    tmp = tempfile.mkdtemp(prefix='ipsum-conc-%s-' % name)
    for entry in os.listdir(REGISTRY):
        src = os.path.join(REGISTRY, entry)
        dst = os.path.join(tmp, entry)
        if os.path.isdir(src):
            shutil.copytree(src, dst)
        else:
            shutil.copy2(src, dst)
    serve = os.path.join(tmp, 'serve.ipsum')
    with open(serve, 'r') as f:
        text = f.read()
    assert 'Listen 8080' in text, 'serve.ipsum does not listen on 8080'
    with open(serve, 'w') as f:
        f.write(text.replace('Listen 8080', 'Listen %d' % port))
    logpath = os.path.join(tmp, 'server.log')
    log = open(logpath, 'w')
    if name == 'seed':
        cmd = [SEED_BIN, 'serve.ipsum']
    else:
        cmd = [sys.executable, PY_BIN, 'serve.ipsum']
    proc = subprocess.Popen(cmd, cwd=tmp, stdout=log, stderr=subprocess.STDOUT)
    return proc, tmp, logpath


def wait_up(port, proc, timeout=30):
    start = time.monotonic()
    while time.monotonic() - start < timeout:
        if proc.poll() is not None:
            return False
        try:
            status, _ = get(port, '/', timeout=5)
            if status == 200:
                return True
        except Exception:
            pass
        time.sleep(0.5)
    return False


def check_server(name, quiet):
    """Run every check against one server. Returns (passed, failed,
    details) where details holds the dealer page for comparing."""
    passed = []
    failed = []

    def ok(label, condition, extra=''):
        (passed if condition else failed).append(label)
        if not quiet:
            print('  [%s] %s - %s%s' % (name, 'ok' if condition else 'FAIL',
                                        label, (' (' + extra + ')'
                                                if extra and not condition
                                                else '')))

    port = free_port()
    proc, tmp, logpath = run_server(name, port)
    details = {'dealer_page': None, 'home_dealers': None}
    try:
        if not wait_up(port, proc):
            ok('server starts and answers home', False,
               'see ' + logpath)
            return passed, failed, details
        ok('server starts and answers home', True)
        with open(os.path.join(tmp, 'dealers.json')) as f:
            dealers_before = len(json.load(f))
        with open(os.path.join(tmp, 'reports.json')) as f:
            reports_before = len(json.load(f))

        # Ten simultaneous requests: eight fast, two slow
        # dribblers. Every one must be answered; the fast ones
        # must be fast (a loris must not stall them).
        results = {}

        def fast(i):
            start = time.monotonic()
            try:
                status, body = get(port, '/', timeout=30)
                results[i] = (status, len(body), time.monotonic() - start)
            except Exception as e:
                results[i] = ('error', repr(e), time.monotonic() - start)

        def slow(i):
            # A loris: half a request, a two-second pause, then
            # the rest. The 10-second deadline still allows it.
            start = time.monotonic()
            try:
                s = socket.create_connection(('127.0.0.1', port), timeout=30)
                s.sendall(b'GET / HTTP/1.1\r\nHost: x\r\n')
                time.sleep(2)
                s.sendall(b'\r\n')
                data = b''
                while True:
                    chunk = s.recv(4096)
                    if not chunk:
                        break
                    data += chunk
                s.close()
                status = int(data.split(b' ', 2)[1]) \
                    if data.startswith(b'HTTP/') else 0
                results[i] = (status, len(data), time.monotonic() - start)
            except Exception as e:
                results[i] = ('error', repr(e), time.monotonic() - start)

        threads = []
        for i in range(8):
            threads.append(threading.Thread(target=fast, args=(i,)))
        for i in range(8, 10):
            threads.append(threading.Thread(target=slow, args=(i,)))
        for th in threads:
            th.start()
        for th in threads:
            th.join(timeout=60)
        answered = sum(1 for r in results.values()
                       if r[0] == 200 and r[1] > 100)
        ok('10 simultaneous requests are all answered',
           answered == 10, 'answered %d/10: %s' % (answered, results))
        fast_times = [results[i][2] for i in range(8)
                      if isinstance(results[i][2], float)]
        slowest_fast = max(fast_times) if fast_times else 99
        ok('the fast requests stay fast while two dribble',
           slowest_fast < 5, 'slowest fast request %.2fs' % slowest_fast)
        if not quiet:
            print('  [%s] slowest fast request: %.2fs' %
                  (name, slowest_fast))
        ok('no zombie children left behind',
           zombie_children(proc.pid) == 0,
           '%d zombies' % zombie_children(proc.pid))

        # Ten simultaneous report submissions, distinct phones.
        sub_results = {}

        def submit(i, sub):
            try:
                status, body = post_report(port, sub)
                sub_results[i] = (status, sub['phone'] in body.decode(
                    'utf-8', 'replace'))
            except Exception as e:
                sub_results[i] = ('error', repr(e))

        threads = [threading.Thread(target=submit, args=(i, sub))
                   for i, sub in enumerate(SUBMISSIONS)]
        for th in threads:
            th.start()
        for th in threads:
            th.join(timeout=90)
        landed = sum(1 for r in sub_results.values()
                     if r[0] == 200 and r[1])
        ok('10 simultaneous submissions are all answered',
           landed == 10, 'landed %d/10: %s' % (landed, sub_results))
        with open(os.path.join(tmp, 'reports.json')) as f:
            reports = json.load(f)
        with open(os.path.join(tmp, 'dealers.json')) as f:
            dealers = json.load(f)
        phones = [sub['phone'] for sub in SUBMISSIONS]
        ok('all 10 reports land in reports.json',
           len(reports) == reports_before + 10
           and all(any(p in json.dumps(r) for r in reports)
                   for p in phones),
           'reports.json holds %d, was %d'
           % (len(reports), reports_before))
        ok('all 10 new dealers land in dealers.json',
           len(dealers) == dealers_before + 10
           and all(any(p in json.dumps(d) for d in dealers)
                   for p in phones),
           'dealers.json holds %d, was %d'
           % (len(dealers), dealers_before))
        log_ok = True
        try:
            with open(os.path.join(tmp, 'requests.log')) as f:
                log_ok = all(line.strip() for line in f)
        except OSError:
            log_ok = False
        ok('requests.log stays intact', log_ok)
        # One dealer page, kept for the cross-server comparison.
        try:
            status, body = get(port, '/dealer?phone=555-0001')
            details['dealer_page'] = body if status == 200 else None
            status, body = get(port, '/')
            # The home page is one long line: compare the set of
            # dealer phones it lists, not the line (the dealers
            # land in a different order under concurrency).
            details['home_dealers'] = sorted(
                set(re.findall(r'555-\d{4}',
                               body.decode('utf-8', 'replace'))))
        except Exception:
            pass
        ok('a dealer page still answers after the load',
           details['dealer_page'] is not None)
        # The dealer contact: a phone, a Telegram username, or a
        # Signal username is accepted and stored; anything else is
        # refused with 400 and nothing is stored.
        def post_status(sub, timeout=60):
            try:
                status, _ = post_report(port, sub, timeout=timeout)
                return status
            except urllib.error.HTTPError as e:
                return e.code
            except Exception:
                return 0

        with open(os.path.join(tmp, 'reports.json')) as f:
            reports_before = len(json.load(f))
        with open(os.path.join(tmp, 'dealers.json')) as f:
            dealers_before = len(json.load(f))
        good_contacts = ['@dealerx', 'dealery', 'signaluser.42']
        good_ok = True
        for contact in good_contacts:
            sub = {'phone': contact, 'name': 'Contact %s' % contact,
                   'corner': 'corner x', 'city': 'Montreal',
                   'country': 'Canada', 'note': 'fake ozempic'}
            if post_status(sub) != 200:
                good_ok = False
        with open(os.path.join(tmp, 'reports.json')) as f:
            reports = json.load(f)
        with open(os.path.join(tmp, 'dealers.json')) as f:
            dealers = json.load(f)
        ok('a Telegram or Signal contact is accepted and stored',
           good_ok and len(reports) == reports_before + 3
           and len(dealers) == dealers_before + 3
           and all(any(c in json.dumps(d) for d in dealers)
                   for c in good_contacts),
           'reports %d, dealers %d' % (len(reports), len(dealers)))
        bad_contacts = ['!!!', '@', '555 0101', '', '555']
        bad_ok = True
        for contact in bad_contacts:
            sub = {'phone': contact, 'name': 'Bad %s' % contact,
                   'corner': 'corner x', 'city': 'Montreal',
                   'country': 'Canada', 'note': 'fake ozempic'}
            if post_status(sub) != 400:
                bad_ok = False
        with open(os.path.join(tmp, 'reports.json')) as f:
            reports = json.load(f)
        with open(os.path.join(tmp, 'dealers.json')) as f:
            dealers = json.load(f)
        ok('a bad contact is refused with 400 and stores nothing',
           bad_ok and len(reports) == reports_before + 3
           and len(dealers) == dealers_before + 3
           and not any('Bad ' in json.dumps(d) for d in dealers),
           'reports %d, dealers %d' % (len(reports), len(dealers)))
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=10)
        # Any forked children leave with their request (at most
        # the 10-second deadline); wait for them to go.
        start = time.monotonic()
        while pids_in_dir(tmp) and time.monotonic() - start < 15:
            time.sleep(0.5)
        ok('the server leaves no processes behind',
           not pids_in_dir(tmp), 'left: %s' % pids_in_dir(tmp))
        ok('the port is free after the server stops',
           port_free(port))
        shutil.rmtree(tmp, ignore_errors=True)
    return passed, failed, details


def main():
    servers = ['seed', 'py']
    quiet = False
    args = sys.argv[1:]
    if '--quiet' in args:
        quiet = True
        args.remove('--quiet')
    if args and args[0] == '--server':
        want = args[1] if len(args) > 1 else 'both'
        servers = ['seed', 'py'] if want == 'both' else [want]
    all_passed = []
    all_failed = []
    details = {}
    for name in servers:
        if not quiet:
            print('concurrency vs %s:' % name)
        passed, failed, det = check_server(name, quiet)
        all_passed += passed
        all_failed += failed
        details[name] = det
    if 'seed' in details and 'py' in details:
        same = details['seed']['dealer_page'] is not None \
            and details['seed']['dealer_page'] == details['py']['dealer_page']
        (all_passed if same else all_failed).append(
            'seed and Python answer a dealer page byte-identical')
        if not quiet:
            print('  %s - seed and Python answer a dealer page '
                  'byte-identical' % ('ok' if same else 'FAIL'))
        same_home = details['seed']['home_dealers'] is not None \
            and details['seed']['home_dealers'] \
            == details['py']['home_dealers']
        (all_passed if same_home else all_failed).append(
            'seed and Python list the same dealers on home')
        if not quiet:
            print('  %s - seed and Python list the same dealers on '
                  'home' % ('ok' if same_home else 'FAIL'))
    print('%d passed, %d failed' % (len(all_passed), len(all_failed)))
    return 0 if not all_failed else 1


if __name__ == '__main__':
    sys.exit(main())
