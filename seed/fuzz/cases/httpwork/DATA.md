# Registry data — contract for the pages worker

## dealers.json

A JSON array of lists. One dealer per list:

```
[phone, name, corner, city, country, count, last_date]
```

- `phone` — the dealer contact: a phone number, a Telegram
  username, or a Signal username. **This is the stable key**
  that links reports to dealers. The field is named `phone`
  deliberately and the name stays, so nothing else in the
  stored format or the page addresses (`/dealer?phone=...`)
  changes: the field holds any of the three contact kinds.
  Accepted shapes (checked on submission, anything else is
  refused with 400 and nothing is stored): a phone is an
  optional `+`, then digits and dashes, with at least 7 digits;
  a Telegram username is an optional `@`, then a letter, then
  letters, digits, or underscores; a Signal username is a
  letter, then letters, digits, or underscores, optionally
  followed by `.` and digits.
- `name` — the name (alias) the dealer goes by.
- `corner` — the street corner where the dealer operates.
- `city` — the city the corner is in.
- `country` — the country.
- `count` — how many reports the dealer has. A page reading only dealers.json knows each dealer's count without opening reports.json.
- `last_date` — the date of the dealer's most recent report, in the language's date format: `YYYY-MM-DD` (the `Ymd?` format). A dealer whose last report is about ten years old reads as clean under the recency rule.

## reports.json

A JSON array of lists. One report (one fake deal) per list, newest first:

```
[phone, note, date, ip]
```

- `phone` — the dealer contact (a phone number, a Telegram
  username, or a Signal username — the same field, and the same
  accepted shapes, as in dealers.json). **Must match a dealer's
  phone in dealers.json**; this is how a report links to its dealer.
- `note` — what happened, in the reporter's own words ("Tell us what happened"). This one field replaces the old asked, got, and description fields.
- `date` — when it happened, in the language's date format: `YYYY-MM-DD` (the `Ymd?` format).
- `ip` — the visitor's IP address at the time of the report, as the peer address from the connection (never a header). Recorded so moderation can list which address made which report. Empty when the request carried no `ip` item (a non-IPv4 peer).

Reports are newest first: a new report goes at the front of the file.

## blocked.json

A JSON array of IP address strings, one per blocked visitor:

```
["203.0.113.7", "198.51.100.23"]
```

- Checked on the submission path (do-submit.t) before anything is stored: a visitor whose IP is listed gets a clean refusal page and nothing is stored.
- A missing blocked.json means no blocks. The /moderate page writes this file; the submission path only reads it.

## Moderation and access restriction

### /moderate (moderate.t)

- Lists recent reports, newest first, each with its phone, note, date, and the visitor IP that made it, plus a Block link per report; then the blocked addresses, each with an Unblock link.
- Block adds the IP to blocked.json (a JSON array of IP strings, missing file means no blocks); the submission path refuses a blocked IP's later reports and stores nothing. Unblock removes the IP from the list. Blocking an already-blocked IP, or unblocking an IP that is not blocked, changes nothing.
- The block and unblock actions are links on the page (`/moderate?session=...&block=...`, `...&unblock=...`); they run through the same auth check as the page itself, before anything is written, and the page re-renders showing the new state.
- Visits to /moderate are logged like any other page, and /stats shows a /moderate page-view row.
- Scratch files: request-auth.json, moderate-rest.json, moderate-rows.json, moderate-words.json, moderate-ip.json, moderate-session.json, moderate-row.json, moderate-blocked-rest.json, moderate-blocked-ip.json, moderate-blocked-row.json. moderate-nothing.json is read, never written: opening a missing file gives an empty list, which clears the rows.

### Access restriction: /stats and /moderate are for Alethey only

- ONE auth check, `auth.t`, is the single swappable point: stats.t and moderate.t both call it (`Read auth.t`) before showing anything, and branch on its answer — one item means the session is good, none means it is not.
- Behind the check is a passkey session, not a secret key. The page reads a `session` query parameter from the request and checks it against `sessions.json`: the token must be a session there, and its expiry (numeric year, month, day) must be today or later. Without a token, or with an unknown or expired one, the page answers with a clean refusal page and shows no data. A visitor who guesses the /stats or /moderate address sees only that refusal.
- The session check (`auth-check.t`) loops the sessions one by one (`session-one.t`, `session-expiry.t`, `session-ok.t`): it takes the token from the request, finds the session with that token, and compares its expiry against today as dates (`Is before?` on the expiry and today, so a session is still good on its expiry day). Scratch files: request-fields.json, session-token.json, session-rest.json, session-this.json, session-token-this.json, session-ok.json, exp-y.json, exp-m.json, exp-d.json, exp-date.json, today-date.json. auth-nothing.json and session-nothing.json are read, never written: opening a missing file gives an empty list.
- The token travels in the URL because the seed's Accept exposes no headers or cookies, so there is no other way to carry it. Consequence: the token is visible in the address bar and in the browser history while it is used. It is a random 32-byte base64url token, good for 7 days from login, and it appears in the block/unblock links on the /moderate page itself, which only Alethey ever sees.
- How a session is made: `/login` serves a fresh single-use challenge plus small JavaScript that calls `navigator.credentials.get()` and POSTs the assertion (credentialId, clientDataJSON, authenticatorData, signature, all base64url) to `/login-verify`, which runs the WebAuthn assertion flow (`verify.t`, see `webauthn/README.md`). On success the signed-in page links `/stats` and `/moderate` carrying the new session token; on failure it shows the refusal page and makes no session. The login and enroll pages are the only registry pages with JavaScript; the rest stay script-free.
- How the passkey gets in: `/enroll` serves a fresh challenge plus JavaScript calling `navigator.credentials.create()`; its POST runs the WebAuthn enrollment flow (`register.t`: `none` and `packed` self-attestation, verified; an unverifiable key is never stored) and stores credentialId + public key + counter in `credentials.json`. Only the FIRST passkey can be enrolled this way: when a credential is already stored, enrollment refuses, so a stranger cannot mint a session after Alethey enrolled. A lost passkey means the operator clears `credentials.json` by hand and Alethey enrolls again.
- The WebAuthn flow `.t` files live in `registry/` beside the state files (a copy of the flow in `webauthn/`, since `Read` resolves against the program dir). State files: `challenges.json` (single-use challenge strings), `credentials.json` (`[credentialId, x, y, counter]`, x and y base64url), `sessions.json` (`[token, credentialId, expY, expM, expD]`, expiry numeric year, month, day). All three ship empty (`[]`).
- The old secret-key mechanism is gone: no `auth-secret.txt`, no `?key=` links, no `moderate-key.json`. The request log records page and time only, never the query, so the session token never lands in requests.log.

## geoip.txt — country pre-fill

A plain-text file, one line per known prefix:

```
203.0.113 Canada
198.51.100 United States
```

- The key is the first three parts of the visitor's IP (the /24), the rest of the line is the country. The form looks the visitor's IP up here and fills the country field with the match; the visitor can still change it before submitting. The file is read fresh on every form render, so replacing it needs no server restart.
- The lookup itself is verified working on both interpreters (Dec 9, 2026): with a test file of five real prefixes, a matching IP pre-filled the right country and a non-matching IP left the field empty — 17/17 checks on Python, byte-identical form HTML from the seed. With the file empty, the field loads empty on both, no crash, no garbage. The field stays a plain editable text input (`<input type="text" name="country" ...>`), never fixed or hidden. One cosmetic wart, the same on both interpreters: the pre-filled value carries a space on each side (`value=" Canada "`) from the page's join-with-space assembly, and an empty field renders `value="  "`; a submitted value keeps those spaces unless the visitor trims them.
- The file ships empty, and no subset ships with it. That is deliberate, not an oversight: a real country database exists and is free, but a full table cannot live in this file, and a partial one would pre-fill almost nobody.

### A real database is available (verified Dec 9, 2026)

- **DB-IP Lite, IP to Country**: free, no account, updated monthly, CC BY 4.0. Download the CSV (or the MMDB) from `https://download.db-ip.com/free/dbip-country-lite-YYYY-MM.csv.gz` — put the current year and month in the name. The December 2026 edition was fetched and checked: 711,243 records, 366,769 IPv4 ranges, and spot lookups all correct (8.8.8.8 United States, 1.1.1.1 Australia, 81.2.69.142 United Kingdom, 142.112.1.1 Canada, 193.252.114.1 France). Verify the checksum shown on the download page when you fetch it. The licence needs a link back to DB-IP.com on pages that use the results: `<a href='https://db-ip.com'>IP Geolocation by DB-IP</a>`.
- Alternatives, not verified here: MaxMind GeoLite2 Country (free account and licence key to download) and IP2Location LITE DB1 (free, account needed). Nothing is installed on this machine: no `/usr/share/GeoIP`, no `geoip2` or `maxminddb` Python package.
- Do not use the example lines above as data: 203.0.113 and 198.51.100 are documentation ranges, and the database itself lists them as unassigned.

### Why the full table cannot live in geoip.txt

- Expanding the December 2026 database to one line per /24 is 14,490,429 lines, about 203 MB.
- The seed reads a file into a 1 MB buffer, and the working list holds at most 8192 items, so geoip.txt can never hold more than 8192 lines (about 125–160 KB).
- The best 8000-line subset covers 0.055% of all allocated /24s — 2.05% of Canada's, 0.14% of the United States'. That is not a workable pre-fill; it would fill the field for almost nobody while looking like a database. So no subset ships.
- A full lookup belongs in the interpreters, not in a .t file: a `Country` command backed by the database file (the MMDB or the CSV), which the .t lookup would then call instead of reading geoip.txt. That is interpreter work, out of scope here; the .t lookup is ready for the day a database file is present.

### Deploy-time step: populating geoip.txt (optional, partial)

The operator tool `make-geoip.py` (in this directory, not part of the served site) builds a partial file for the countries named, taking the largest ranges first, capped at 8000 lines:

```
curl -sSfL -o dbip-country-lite-YYYY-MM.csv.gz \
    https://download.db-ip.com/free/dbip-country-lite-YYYY-MM.csv.gz
gunzip dbip-country-lite-YYYY-MM.csv.gz
python3 make-geoip.py dbip-country-lite-YYYY-MM.csv.gz CA US > geoip.txt
```

- It writes full country names for the codes in its table and the two-letter code for any other country; extend the table when adding a country.
- Re-run it monthly when the database updates, and whenever the operator wants different countries covered.
- Verify what it made before deploying: the file must be at most 8000 lines, every line a three-part prefix plus a country, no duplicates. The generator was checked on a Canada-only run: 8000 lines, 124,516 bytes, all valid, and the form pre-filled Canada for an IP inside it and stayed empty for one outside it, on both interpreters.
- Note the lookup keys off the peer IP: behind a proxy that address is the proxy's, not the visitor's, so the honest visitor country would come from the proxy's country header, which Ipsum cannot read today.

## How a submission updates the files

A valid report submission (do-submit.t) stores the new report at the front of reports.json and updates dealers.json: an existing dealer gets count +1 and last_date set to today; a contact with no dealer yet creates `[phone, name, corner, city, country, 1, today]`. The count is computed from dealers.json read fresh at submission time: submit-store.t keeps the phone from the request, opens dealers.json, and matches it there — the same fresh-read pattern the home, search, and dealer pages use — so a second report for the same phone counts on top of the first even though the server only loaded dealers.json once at startup. The saved request still holds that startup snapshot, so matching the phone against it would rebuild the dealer with count 1 every time.

Scratch files written during a submission — the in-flight submission, not registry data: request.json, dealers-request.json, dealer-new.json, dealer-text.json, dealers-new.json, report-parts.json, note-text.json, report-join.json, request-blocked.json, request-form.json, country-value.json, form-page.json, request-only.json.

## Blocked: the submission field list lives in the interpreters

The 400 validation on POST /report (each required field exactly once, non-empty, no field repeated) runs in the interpreters before any .t file, and its field list is hardcoded in both: `SUBMISSION_FIELDS` and `BAD_SUBMISSION_PAGE` in `ipsum.py`, and the `submit_fields` table plus the bad-report string in `seed/seed.s`. Both list the new fields (phone, name, corner, city, country, note) — verified live Dec 9, 2026: a valid new-style submission is answered 200 and stored on both interpreters, and a missing or empty note is answered 400 with nothing stored on both.

The same validation checks the contact shape of the `phone` field: its value must be a phone number, a Telegram username, or a Signal username (the shapes listed under dealers.json above). Anything else — empty, only punctuation, spaces, a bare `@`, a value that is none of the three — is refused with 400 the same way as a missing field, and nothing is stored. The check runs in both interpreters (`contact_value_ok` in `ipsum.py`, the same shapes in `seed/seed.s`), before any .t file runs, so a malformed contact never reaches the store. Verified live Dec 9, 2026, on both interpreters: a Telegram username and a Signal username each submit 200, store, are found by searching the username, and open on their dealer page; a phone number still submits as before; an empty or malformed contact answers 400 with the files unchanged.

## Fixed edge: a note containing a field-name word is stored whole

The submission pipeline used to split the flattened request at the field
names (`Split phone name corner city country note` in submit-store.t),
so a note that itself contained one of those words was cut at the first
such word: "called the phone then paid cash" stored as "called the",
and "third dealer quebec city" stored as "third dealer quebec".
Verified live on both interpreters, Dec 9, 2026. The report was still
stored, with the right date and count; only the note lost everything
from the field-name word on.

Fixed Dec 9, 2026, in the submission pipeline (no interpreter change):
the note is the last field, so it is taken whole from its own field
(`Keep note` on the unflattened request, then drop the `note` key
word) and stored in note-text.json; the report-parts assembly takes
the phone from the split as before and the note from note-text.json
(via report-join.json). A note holding any of the field words phone,
name, corner, city, country, or note — or the dealer's own phone
number — now stores intact, on both interpreters.

Two companion fixes in the same change, same cause (a field-name word
inside the note confusing a word match): the dealer page (`dealer-found.t`)
reverses the reports around `Match phone`, so the appended phone field —
not a report whose note holds the word `phone` — is the match pattern,
and the reports come back newest first; and the phone lookup
(`dealer-fresh.t`, and the count block in submit-store.t) takes the
first item holding the word `phone` (`Keep phone`, `Take first`), never
the note field — the same anchoring `blocked.t` already used for the
ip. Without these, a note holding `phone` showed the wrong reports on
the dealer page (plus a stray `phone 555-0101` row), read the dealer
as missing after a submission, and reset the count to 1 on a second
report.

## Known edge: digits-only phone numbers and the count

The dealer count is computed with Sum over the matched dealer entry. Sum treats a digits-only string as a number, so a phone written without dashes (5550101) would be added into the count. Phones are conventionally written dashed (555-0101), which Sum ignores. This predates the rebuild (the old code summed the same way).

## The visitor's IP in the request (decided)

Accept puts the visitor's real IP address in the request list, as the
third item, right after the method and the path and before the fields:

```
[METHOD, path, ip address, key value, ...]
```

- The item is a `key value` item like any field: `ip 192.0.2.1`, readable
  with the existing commands (`Find ip`, `Keep ip`, `Match ip`).
- The IP is the real peer address from the connection, never a header
  the visitor can forge (no `X-Forwarded-For` or similar).
- The listener is IPv4-only, so the address is always a dotted quad.
  A non-IPv4 peer leaves the list without an `ip` item.
- The `ip` item counts toward the list cap like any other item; when
  the list is already full it is left out.
- It sits before the fields on purpose: the report pipeline
  (`do-submit.t`, `make-dealer.t`) splits the flattened request at the
  field names and drops everything before the first field, so the `ip`
  words land in the dropped head part and never in a stored field value.
- The home and search pages drop the `ip` item with their `Remove`
  (`Remove GET / ip`, `Remove GET /search ip`), so it never leaks into
  page HTML and the empty-dealers message still shows when no dealer
  has been reported yet.

## Sample data

None. dealers.json and reports.json ship empty (`[]`). The old example dealers (Jay, Marco, Dee, Old Ray) and their reports were removed with the rebuild; real reports from the public fill the files.

## The dealers page (dealers-page.t, dealer-row.t)

The dealers page lists every dealer, one per row, each row a
link to that dealer's page (`/dealer?phone=...`). The rows are
built one dealer at a time (dealer-row.t, driven by a loop until
none are left), the same row pattern as the moderation page's
report rows: the dealer words, the phone, and the anchor parts
are gathered into one row item, and the rows are joined with
`</p><p>`. The link carries spaces around the phone
(`<a href="/dealer?phone= 555-0101 ">`) from the join-with-space
assembly, the same as the moderation page's block links; the
dealer page matches the phone by word, so the spaces do not
matter. Scratch files: dealers-page-rest.json,
dealers-page-rows.json, dealers-page-row.json,
dealers-page-words.json, dealers-page-phone.json.
dealers-page-nothing.json is read, never written: opening a
missing file gives an empty list, which empties the rows.

## The cities page (cities.t, city-one.t, city-add.t, city-row.t)

The cities page lists every city with a reported dealer, each
city once, sorted. Each city is a link to the search for that
city (`/search?q=<city>`), which reuses the case-insensitive
search. The cities are collected one dealer at a time
(city-one.t): the city is the fourth field of the dealer record,
taken by peeling the first three fields off. Dedupe is by a
normalized key, not by exact spelling: the city is lowercased
(`Make lower`) and dashed (spaces become `-`, so `Quebec City`
becomes the one-word key `quebec-city`), and the key is matched
against the keys already collected with the `Match zz-key`
pattern from has-word.t — a whole-word match on a one-word key,
compared on plain forms, so `Quebec City` and `New York City`
stay two cities instead of merging on their shared word
`City`, while `Montreal`, `Montréal`, and `MONTREAL` are one
city: the comparison folds accented letters to their base
(é è ê ë → e, à á â ä → a, ù ú û ü → u, ì í î ï → i,
ò ó ô ö → o, ç → c, ñ → n, ÿ → y, æ → ae) and drops every
other non-letter non-digit, so the effective dedup key is the
plain form. The display name is the first spelling seen (the
city as written in the first dealer record for that key); the
stored city values in dealers.json are never changed. A new
city is added to the cities and its key to the keys
(city-add.t); the collected cities are then sorted (`Sort`)
and built into rows one at a time (city-row.t), the same row
pattern as the dealers page. One edge, accepted: a city
already written with dashes (`Quebec-City`) and the same city
written with a space (`Quebec City`) share a key and list
once. The city link goes to `/search?q=<city>`, and the search
already normalizes, so searching the display spelling finds
dealers under either spelling: searching `Montreal` finds a
dealer in `Montréal`, and searching `Montréal` finds a dealer
in `Montreal`. Scratch files: cities-rest.json, cities-keys.json,
cities-list.json, cities-rows.json, cities-rows-rest.json,
city-this.json, city-key.json, city-row-city.json,
city-row.json. cities-nothing.json and home-nothing.json are
read, never written: opening a missing file gives an empty
list.

The dealer page is built from reports.json, matched by the phone
in the request. It shows every matching report, the report count,
and a clean note when the dealer's last report is about ten years
old. The clean note must be computed from the dealer's last_date,
not keyed to any one dealer. The threshold year is the current
year minus ten, worked out from `Year?` plus arithmetic in
dealer-found.t (`Year?`, then `0-10=?` and `Sum`), never a
hard-coded year, so the note stays right as the years pass.
Scratch files: year.json (the dealer's last-report year),
threshold.json (the threshold year with its tag).

## Fresh reads: no snapshot

The server loads dealers.json once at startup (serve.ipsum), but
the home, search, dealer, dealers, and cities pages do not trust
that snapshot: each one re-reads dealers.json fresh on every
request, so a dealer reported since the server started shows at
once, with no restart. Home opens dealers.json after logging;
search and dealer keep the request field they need (q, phone),
open dealers.json, and put the field back (search-fresh.t,
dealer-fresh.t); the dealers page opens dealers.json after
logging and builds its rows from the fresh read
(dealer-row.t); the cities page does the same and collects its
cities from the fresh read (city-one.t). Search re-reads
dealers.json a second time when it pulls the matching dealers back
in their original case (see below). The submission path does the
same before it computes the new count (submit-store.t keeps the
phone from the request, opens dealers.json, and matches it there),
so a second report for the same phone adds to the count already
stored instead of rebuilding it from the startup snapshot.

## Case-insensitive search

Search ignores case: a lowercase name finds the dealer, and the
dealers are shown as they were written. The match also ignores
punctuation and accents in the comparison only (`Match`/`Find`
compare on plain forms: accents folded to their base, other
non-letters and non-digits dropped), so "la fee" finds a dealer
named "Mia (La Fée)", "fee" finds "fée" and vice versa, and a
name with a comma or a period is found by the word without it.
Stored values are never changed, so the dealer is shown as
written and the phone pull-back still works. The match runs on
lowercased copies (`Make lower` on the dealers and the word asked
for), then the matching dealers' phones are collected one by one
(search-phone.t, driven by a loop until none are left) and the
original-case records are pulled back by phone from a fresh open
of dealers.json (search-lower.t). The pull builds a `Keep` line
from the phones at runtime and runs it (`Run`), with a
`zz-nomatch-zz` word in the line and in the list so a search that
matched nothing keeps nothing instead of everything. Scratch
files: search-phones.json (the collected phones, emptied at the
start of every search so a past search leaves no phones behind),
search-rest.json (the matched dealers still to collect).
search-nothing.json is read, never written: opening a missing file
gives an empty list, which empties the phone list.

## Request log and stats

- `requests.log` — one line per served request: `DATE METHOD PATH`
  (for example `2026-12-09 get /search`). Page and time only: no
  visitor address, no query values, no cookies. Written by `log.t`,
  a shared transformation each page calls first (`Read log.t`); the
  page list is restored afterward, so pages build as before. The log
  is a JSON array of strings, like the other registry files. It is
  capped at 5000 lines: when a line would make 5001, the oldest
  line is dropped. `log.t` hands the work to `log-path.t`, which
  logs only when a known page was asked for, and to
  `log-append.t`, which writes the line and marks the request (a
  `zzloggedzz` word on the path item, which every page already
  drops) so a request served through two pages is logged once.
  A dealer page rebuilt after a report is stored carries no
  known page in its list, so the path gate leaves it unlogged.
  The known pages are /, /search, /dealer, /dealers, /cities,
  /report, /stats, /moderate: log-path.t adds the page word
  (`Add /dealers`, `Add /cities`) before log-append.t, which is
  what puts the page (rather than the visitor IP) in the log
  line, and log-append.t's Keep/Remove lists carry the new pages
  so the request is marked the same way as the old ones.
  Scratch file: `log-input.json` (the saved page list).
- `/stats` (`stats.t`) reads the log and shows aggregate counts
  only: total visits, searches made, reports submitted, page views
  per page (including /dealers and /cities), and visits by day (one
  row per day in the log; the per-day loop lives in `day-row.t`). Scratch files:
  `stats-lines.json`, `stats-rows.json`, `stats-rest.json`,
  `stats-date.json`.
- The seed interpreter once could not capture the date as data
  (`Ymd?` printed only), so under the seed a log line read
  `unknown METHOD PATH` and its visits gathered under an `unknown`
  day on /stats. That is fixed: the seed (built Dec 9, 2026)
  records real dates like the Python interpreter, and /stats says
  so instead of blaming the seed. Old log lines marked `unknown`
  from before the fix still gather under an `unknown` day. The
  seed's `How many?` and `Which?` questions also answer wrong
  (they match the wrong words), so `stats.t` counts with `Keep`
  plus `Count` instead, which both interpreters agree on.
- Requests answered without a route (404) and invalid submissions
  (400) never reach a page, so they are not logged.

## Known limitation: the date in the seed interpreter (fixed)

`Ymd?` once printed today's date but never set the last answer in
the seed interpreter, so a submission run under the seed stored the
note in the report's date slot (and the count in the dealer's
last_date slot) instead of today. `Year?`, `Month?`, and `Day?`
had the same flaw. The seed fix has landed (seed built Dec 9,
2026): `Ymd?` sets the last answer to the date text, and
`Year?`, `Month?`, and `Day?` set it to the number, the same as
the Python interpreter. The dealer clean-note threshold (current
year minus ten, via `Year?`) and the submission date both rely on
this, and the registry compare programs pass byte-identical
between the two interpreters. The live-submission date is still
defect 1 in VERIFICATION.md until it is checked live on the seed.
