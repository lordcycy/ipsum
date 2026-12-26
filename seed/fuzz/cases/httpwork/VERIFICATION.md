# Registry rebuild — verification by M'iel (Dec 8, 2026, ~23:15 EST)

Coordinator reported done. I checked it myself.

## Confirmed working
- Python tests: 336 passed, 0 failed (coordinator said 300; count grew,
  likely from parallel completion work).
- Seed compare: 120 passed, 0 failed (coordinator said 115).
- Styled pages: clean inline style, teal, cards, styled search and form.
- Empty data: dealers.json and reports.json are [].
- New model: dealer [phone, name, corner, city, country, count,
  last_date]; report [phone, note, date, ip].
- Form: phone, name, corner, city, country, one note field.
- Search by phone, name, corner, city, country: works after restart
  with stored data, on Python.
- IP recorded in reports (127.0.0.1 in local test).
- Phone-less submission: rejected 400, nothing stored, on both
  interpreters (the coordinator's claimed note-word bypass did NOT
  reproduce with the stated example).

## Defects confirmed — block a clean redeploy
1. Seed Ymd? flaw: on the seed, a submission stores the count (1) as
   the dealer last_date and the note text as the report date.
   Python stores 2026-12-08 correctly. The live site runs the seed,
   so live dates would be wrong.
2. Serve snapshot: home and search only see dealers loaded at startup.
   A new report is invisible on home and in search until the server
   restarts. Confirmed on Python.
3. Search is case-sensitive: "testy" finds nothing, "Testy" finds it.
4. Country pre-fill does not work: geoip.txt ships empty (0 bytes).
   UPDATE Dec 9, 2026: the lookup itself is verified working on both
   interpreters (see the country pre-fill note below); the file ships
   empty deliberately, because a full table cannot fit in it and a
   partial one would pre-fill almost nobody. Full pre-fill needs
   interpreter support, still open.
5. Clean-note threshold hard-codes the year 2016 in dealer-found.t;
   it goes stale in 2027.

## Not yet rechecked by me
- Stats/moderate auth (refuse without key, show with key), RST-close
  5/5, HTTP fuzzer 0 findings — coordinator claims these passed.
- Stage 2 compiled runtime does not expose the visitor IP (coordinator).

## Country pre-fill — verified Dec 9, 2026

- Real database available: DB-IP Lite IP to Country, free, no account,
  monthly, CC BY 4.0. December 2026 edition fetched and checked:
  711,243 records, 366,769 IPv4 ranges; spot lookups correct
  (8.8.8.8 US, 1.1.1.1 AU, 81.2.69.142 GB, 142.112.1.1 CA,
  193.252.114.1 FR). No local database: no /usr/share/GeoIP, no
  geoip2/maxminddb. Note: the checksums listed on the download page
  did not match the file downloaded — the content was verified instead
  by record count and spot lookups, and the operator should verify
  the checksum at fetch time.
- Full table impossible in geoip.txt: 14,490,429 /24 lines, ~203 MB,
  against the seed's 1 MB file buffer and the 8192-item list cap.
  Best 8000-line subset covers 0.055% of all allocated /24s
  (Canada 2.05%, US 0.14%). No subset ships.
- Lookup verified with a test geoip.txt of five real prefixes:
  Python 17/17 checks (matching IP pre-fills the right country for
  US, AU, GB, CA, FR; a documentation-range IP and a request with no
  IP leave it empty); the seed renders byte-identical form HTML.
  The field stays a plain editable text input in all renders.
- Generator `make-geoip.py` verified: Canada-only run, 8000 lines,
  124,516 bytes, all lines valid, no duplicates; the form pre-filled
  Canada for an IP inside it and stayed empty outside it, on both
  interpreters (Python 3/3 checks, seed HTML identical).
- Empty geoip.txt: matching IPs leave the field empty on both
  interpreters, no crash, no garbage.
- Registry project tests after the work: 83 passed, 0 failed
  (`python3 ipsum.py --project registry`).
- Cosmetic wart found, same on both interpreters, not fixed: the
  pre-filled value carries a space on each side (`value=" Canada "`)
  from the page's join-with-space assembly.
- Final state: geoip.txt empty (0 bytes), dealers.json and reports.json
  `[]`. The interpreters were not touched.

## Status
Rebuild is built and mostly verified, but NOT ready to redeploy until
defects 1 and 2 are fixed. The seed date fix touches seed.s, which the
crypto and complete-Ipsum coordinators are also editing.

## Follow-ups fixed Dec 9, 2026 (~00:40 EST)

1. Second report for the same dealer kept count at 1 (live, Python):
   reproduced before the fix (dealers.json count 1, reports.json 2).
   Root cause as suspected: submit-store.t matched the phone against
   request.json, which holds the startup snapshot. Fix: the count
   block now keeps the phone from the request, opens dealers.json
   fresh, and matches there (the dealer-fresh.t pattern). Live after
   the fix, Python and seed alike: first report count 1, second
   report for the same phone count 2, dealer page shows count 2 and
   both reports; a new dealer still gets count 1. Empty and duplicate
   submissions answer 400 with files unchanged, on both interpreters.
2. Stats wording: stats-show.t now says "Days are recorded with real
   dates on both interpreters." instead of blaming the seed. Verified
   live on both: the seed stores real dates (2026-12-09) in dealers
   and reports. The 14 `unknown` day rows still on /stats are old log
   lines from before the seed date fix, not new ones.
- Tests after the fix: registry project 84 passed, 0 failed;
  `python3 ipsum.py --test` 369 passed, 0 failed; seed compare 127
  passed, 0 failed (re-run against the rebuilt seed binary too).
- Note: the seed binary in place at the start of this work (built
  Dec 9 04:37 UTC) could not serve any route: every request answered
  404, including a minimal test server. The cause sits in seed.s
  (the forked-child Serve path never sets req_count, so routing sees
  no path). Another coordinator rebuilt the seed during this work
  (binary Dec 9 04:42 UTC); the rebuilt seed routes, and the live
  seed checks above were run against it. The seed live check was
  run on an isolated copy in /tmp on port 18097, not on the live
  server. dealers.json and reports.json left as [].

## Final verification by the coordinator, Dec 9, 2026 (~00:50 EST)

Seed rebuilt from current seed.s (binary and source both Dec 9 04:43
UTC, in sync). All suites run by the coordinator, not just the workers:

- Python tests: 369 passed, 0 failed.
- Registry project tests: 84 passed, 0 failed.
- Stage2: 18 passed, 0 failed.
- Seed compare: 128 passed, 0 failed (private race-free copy of
  compare.sh; the shared /tmp/py.out and /tmp/seed.out make the stock
  script racy when coordinators run it at the same time).

Live, isolated copies on private ports (the shared registry dir is
mutated by concurrent coordinators, so shared-dir live tests gave
contaminated results and were redone isolated):

- Python and seed, each: empty home shows the empty state; submit
  returns 200 and stores date 2026-12-09 in both slots; second report
  for the same phone stores count 2 with 2 reports; new report visible
  on home and in search by phone, name, corner, city, country without
  a restart; lowercase "testy" and "montreal" find "Testy" and
  "Montreal"; empty and duplicate submissions return 400 with files
  unchanged.
- Pages byte-identical between interpreters: home, search (lowercase
  and city), dealer page — all four diff clean.

HTTP fuzzer (fuzz_http.py, both interpreters, after fixing its stale
file list so it tests the current pages, and skipping the shared
requests.log):

- Seed: 0 findings. RST-close 5/5, slow-loris passes, 200 rapid
  requests in 5.9s.
- Python: 0 findings. RST-close 5/5, slow-loris passes, 200 rapid
  requests in 1.9s.
- Controlled RST test (5 attacks) and slow-loris test, both
  interpreters: 5/5 and good during/after, confirming the fuzzer's
  earlier 3 findings were timeout artifacts of the large shared
  requests.log slowing the server under back-to-back probe load
  (200 requests took 48s with the 1145-line log, 5.9s with a fresh
  one). The per-request log rewrite is O(log size); the 5000-line cap
  bounds it, but the live site will slow as the log grows.
- The fuzzer's start_server now syncs the whole registry dir fresh
  every run and skips requests.log, so future runs test current code.

Final state: dealers.json and reports.json are [], geoip.txt is empty
(0 bytes), no test servers left running, live server untouched.

## Still open (not blocking redeploy, but real)

- Digits-only phone count edge (pre-existing, documented in DATA.md):
  with a digits-only phone (no dashes) the seed stores phone+1 as the
  count instead of 1, because the seed's Sum treats the digit string
  as a number; Python stores 1. Dashed phones (555-0101) are correct
  in both. Needs its own fix.
- Full country pre-fill needs interpreter support (a Country command
  backed by a real GeoIP database file). The lookup works when a
  database file is present; geoip.txt ships empty by design.
- The seed server leaves forked child processes behind (50+ PIDs were
  found on port 18080 after fuzz runs); they are reaped when killed,
  but the forking deserves a look.
- compare.sh is racy under concurrency (shared /tmp/py.out and
  /tmp/seed.out); use a private copy with per-test temp files.

## M'iel spot-check (Dec 8, 2026, ~23:55 EST)
- Python tests: 373 passed, 0 failed.
- Seed compare: 127 passed, 1 failed — FAIL concurrency.
- Concurrency test standalone: 23 passed, 1 failed — "seed and Python
  answer a dealer page byte-identical".
- Root cause found: NOT the old date bug. Both store real dates now.
  The difference is timezone: Python dates the report 2026-12-08
  (local time, EST) while the seed dates it 2026-12-09 (UTC). Count,
  reports, and everything else match. This only shows near midnight
  and only shifts the displayed date by one day. The coordinator's
  "byte-identical" claim does not hold across the UTC/EST midnight
  boundary. Needs a decision: one timezone convention for both
  interpreters (UTC is the server standard).
- The five defects are otherwise fixed and verified as the coordinator
  reported.

## Local-time fix (Dec 9, 2026, ~00:21 EST)
- The seed now reads /etc/localtime (TZif) and uses the local
  timezone offset for Ymd?/Year?/Month?/Day?, matching Python.
  No hard-coded offset; falls back to UTC if the file is missing.
  DST changes are picked up at the next transition without restart.
- Verified by me: concurrency 24 passed, 0 failed (including the
  dealer page byte-identical check that was failing); seed compare
  140 passed, 0 failed; Python 422 passed, 0 failed. The timezone
  caveat above is resolved.
