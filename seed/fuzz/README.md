# Fuzzing the Ipsum seed

Attack the seed, find what breaks, report honestly. The fuzzer is
Python scripts that drive the seed (and the Python reference
interpreter, for comparison) and the live registry server.

## How to re-run

```sh
cd ~/workspace/ipsum/seed
python3 fuzz/fuzz_offline.py --seed 1234   # malformed programs + JSON
python3 fuzz/fuzz_http.py seed             # malformed HTTP vs the seed
python3 fuzz/fuzz_http.py py               # same cases vs Python
python3 fuzz/minimize.py                   # boundary pinning (offline)
python3 fuzz/cases/repro/repro-slowloris.py  # slow-loris -> later crash
```

Each run writes a log to `fuzz/results/`. Every crash or hang gets
a minimal reproduction saved in `fuzz/cases/repro/` (names start
with `repro-min-`). A crash is a non-zero exit that is not a clean
error message, especially signal 11 (segfault) or 134 (abort).
A hang is a run that hits the 5-second timeout. All runs use a
timeout so a hang cannot block the run. No server is left running;
the HTTP fuzzer uses scratch ports 18080+ and kills what it starts.

## What was run

- Offline: 86 malformed program cases + 77 malformed JSON cases,
  run twice with different random seeds (1234, 777) = 326 runs.
  Same 14 findings both times; random mutations found nothing
  beyond the deterministic cases.
- HTTP: 40 malformed request cases + DoS probes, against the seed
  and against Python. Seed: 2 direct kills in the case list, plus
  the slow-loris and body-threshold findings below. Python: 0.
- Boundary pinning: exact thresholds measured for each crash.

## Findings

### Visitor-reachable (HTTP) — the real risk

**H1. A POST body of ~14 KB or more segfaults the server.**
`POST /` with a 14 KB body kills the seed server (rc=-11). 12 KB
is fine. At 16 KB it is non-deterministic (survived once, died
twice). Repro: `cases/repro/repro-min-body14k-home.bin`.
Any visitor with curl can do this. No authentication needed.

**H2. A GET query value of ~16 KB segfaults the server.**
`GET /?q=` with 16 KB of query kills it. 12 KB is fine.
Repro: `cases/repro/repro-min-query16k.bin`.

**H3. A POST body to /search segfaults between ~48 and 60 KB.**
48 KB died once and survived once; 60 KB died. A 500 KB body and
a 70 KB body both died in the main fuzz run.
Repro: `cases/repro/repro-min-body60k-search.bin`.

**H4. Slow loris stalls the server, then it segfaults later.**
Hold ~9-14 incomplete requests (partial request line, never
finished) and good requests get no response at all while they
are held. Close them and the server recovers — but then it
segfaults during later normal requests. Reproduced 3 times:
died at rapid request #187, #278, #292. A fresh server survives
300 identical rapid requests, so the crash is triggered by the
incomplete-request sequence, not by request volume.
Repro: `cases/repro/repro-slowloris.py`.

**H5. Single-threaded by design (not a crash).**
200 simultaneous idle connections cannot all connect (the listen
backlog fills, connects time out). Python behaves the same way.
One idle connection stalls everything behind it while held.

### Offline — JSON parser (Open)

Only the operator's files reach this parser (the registry loads
`dealers.json` at startup). A visitor cannot trigger these
through the web as built. A bad data file kills the registry at
startup, and any future feature that lets visitors submit data
would expose them.

**J1. Any JSON object with an entry segfaults at Open.**
`{"a": 1}` crashes (rc=-11), even with no Show after it. `{}` is
fine. Every value type crashes: number, string, bool, null,
array, object. The README claims object handling matches Python;
it does not. Repro: `cases/repro/repro-min-object.json`.

**J2. More than 1024 bare strings corrupts memory.**
The 1025th string overwrites the 1st: at exactly 1025 strings
the first item prints as garbage (`(pQ`) and the run exits 0;
at 1100 strings it segfaults. In nested lists the first item
prints as `w1024`, the 1025th string. This is a fixed 1024-slot
string table with no bounds check. Repro:
`cases/repro/repro-min-strings1025.json` (1100 strings).

**J3. A single JSON string of ~794 KB or more segfaults.**
OK to 793 KB, crashes at 794 KB. The 1 MB file-size cap itself
works (a 1.1 MB file of whitespace + a tiny array is fine).
Repro: `cases/repro/repro-min-string794k.json`.

**J4. JSON array nesting of ~1968 or deeper segfaults.**
OK to 1937 levels, crashes at 1968. Recursive descent running
out of stack. Repro: `cases/repro/repro-min-depth1968.json`.

**J5. A JSON array of ~2546 or more items segfaults at Open.**
OK to 2531 items, crashes at 2546. The documented limit is 1024
items, but 1025-2531 work. Repro:
`cases/repro/repro-min-items2546.json`.

**J6. Show on a JSON-loaded list crashes past ~15 KB of output.**
1900 nested items crash mid-print (15,108 bytes written, then
segfault); 1875 items (15,011 bytes) are fine. A list built with
Add prints 25 KB fine, so this is specific to JSON-loaded values.
Repro: `cases/repro/repro-min-show1900.json`.

### Offline — program parser

**P1. A lone `"` program line segfaults.**
A program containing just `"` crashes (rc=-11). `""`, `"a`, and
`"a"` are all fine. Repro: `cases/repro/repro-min-quote.ipsum`.

**P2. Loop with a huge count hangs (also hangs Python).**
`Loop(Add b)*1000000000` never finishes in either interpreter.
Loop-until is capped at 1000 iterations; Loop*N has no cap.
Not seed-specific. Repro: `cases/repro/repro-min-loop-huge.ipsum`.

**P3. A 50,000-line program hangs (also hangs Python).**
50,000 `Add` lines never finish in either interpreter. Each Add
scans the whole list to find its words, so the run is quadratic.
Not seed-specific. Repro: `cases/repro/repro-min-manylines.ipsum`.

## What did not break

- HTTP: oversized request lines and headers (100 KB) reset the
  connection and the server survives (the 64 KB cap works for
  headers); malformed methods, versions, paths, percent-encoding,
  chunked encoding, pipelining, binary garbage, null bytes, `..`
  traversal, missing Host — all survived. No response leaked data
  outside the normal pages; traversal paths got 404.
- Offline: truncated arrays, unclosed quotes and brackets (most),
  invalid UTF-8, null bytes, huge numbers, bare JSON values,
  empty files, 100 KB lines, 5000 open brackets, nested lists to
  depth 1000, and 60 random mutations of programs and JSON across
  two seeds — all survived or failed cleanly.
- Python survived all 40 HTTP cases and all DoS probes with
  0 findings. The segfaults are seed-only.

## Honest assessment

The design cuts out the usual web attacks: no SQL, no shell, no
eval, no deserialization. None of the fuzzing found an injection
or a data leak. What it found is memory safety: the seed's
hand-written parsers segfault on inputs a visitor can send with
one curl command (a 14 KB POST body, a 16 KB query string), and
on inputs the operator's own data files can contain (any JSON
object, 1025 strings, a long string, deep nesting, many items).
Every one of those is a denial of service: the server process
dies and the site stays down until someone restarts it.

No code execution was demonstrated. These are segfaults, not
proven control-flow hijacks. But a segfault from a buffer
overflow in hand-written assembly is the classic precursor to
code execution, and exploitability was not tested (no shellcode,
no ROP). It cannot be ruled in or out from this fuzzing.

The most dangerous finding for the registry as built is H1/H2:
one request from any visitor kills the server. The most
concerning for exploitation is J2 (the 1024-string table
overwrite), but it is not reachable through the web as built.

Not tested: TLS, deployment, authentication, the Stage 1
interpreter, the compiler (Stage 2/3, in progress), or a
determined attacker with more time than this fuzzing run.
