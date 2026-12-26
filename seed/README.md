# Ipsum Seed (Stage 0)

A minimal Ipsum interpreter, written in x86-64 assembly for Linux.
No host language, no C library, no external libraries. Just the
operating system's own calls (read, write, open, close, exit, and
clock_gettime for the time link).

This is the seed. After it, everything else is written in Ipsum:
Stage 1 rewrites the interpreter in Ipsum itself, running on the
seed. Stage 2 writes a compiler in Ipsum. Stage 3 is self-hosting.

## How to build it

You need the GNU assembler and linker (`as` and `ld`). They are
already on the machine.

```sh
cd ~/workspace/ipsum/seed
./build.sh
```

That makes an executable called `ipsum` in this directory.

## How to run it

Give it an Ipsum program file:

```sh
./ipsum program.ipsum
```

Run the registry program from the registry directory, so it finds
its data file:

```sh
cd ~/workspace/ipsum/registry
../seed/ipsum registry.ipsum
```

## How to test it

`compare.sh` runs a program through both the Python reference
interpreter and the seed, and shows whether the output matches.

```sh
cd ~/workspace/ipsum/seed
./compare.sh tests/01-keep.ipsum
./compare.sh
```

With no arguments it runs every test in `tests/`. At the time of
writing, all 169 test programs pass, and the full registry program
produces exactly the same output as the Python interpreter. Six of
the tests cover failure paths: an unknown command, a malformed
link, a malformed linked query, a malformed math question, a
malformed Loop, and a malformed If. Fourteen cover Join and Split:
join with space, comma, and a quoted separator, join of a single
item and of an empty list, split by space, comma, and a quoted
separator, split where the separator is absent, split of a single
word, a malformed Join and Split, Join shown with Say, a
join-then-split roundtrip, and the old `Split by` form. Three
cover Open on a text file, on an `.ipsum` file, and on a JSON
file of numbers. Three cover the new `Run` command (Run on a
target list, Run with no target, Run skipping a comment line).
Three cover nested Loop and If: a Loop inside a Loop, an If
inside a Loop-until, and a Loop as an If transformation. Six
cover Fetch and Post (tests 97-102): fetch a page, post a body,
a bad URL, an over-cap answer, a slow answer, and a 404. The
Fetch and Post tests need a server while they run: compare.sh
starts `tests/http-server.py`, a tiny fixture server on
127.0.0.1:18123, before the tests and kills it after them. Six
cover dates (tests 120-125): adding days and years across month
and year boundaries and leap years, subtracting days and years,
days between two dates (both orders, and the ten-year span),
before and after (inline and from the list), formatting and
weekday, and invalid dates failing cleanly.

## What it does

The seed reads a program file line by line, keeps one working list,
and runs the core commands. It matches the Python reference
interpreter (`../ipsum.py`) for the same program.

Commands that work: Keep, Remove, Find, First, Last, Get, Count,
Sort, Reverse, Shuffle, Add, Make (upper/lower), Replace, Say, Show,
Which, What, Where, How, Not, And, Or, Join, Change, Gather,
Flatten, Split, Link, Linked, Loop, If, Listen, Serve, Accept,
Close, Write, Fetch, Post, Read, Run, Debug, Open, Store, Load, Set, Ymd, Year, Month, Day, and
the `=?` arithmetic questions. Dates work too: `Add N days|years
to [date]`, `Subtract N days|years from [date]`, `Days between
[date] and [date]`, `Format [date]`, `Weekday [date]`, and the
questions `Is [date] before [date]?` and `Is [date] after
[date]?` (with no dates after the command, the dates come from
the list). A date is written as it is, `YYYY-MM-DD`; the month
and day may be written with one digit and `Format` pads them.
Leap years follow the calendar rule (divisible by 4, unless by
100, unless also by 400: 2024 is, 2025 is not, 2000 was, 1900
was not). Adding years clamps Feb 29 to Feb 28 when the target
year is not a leap year. An invalid date (2026-02-30,
2026-13-01, month 0) fails with neither AND the message, and
the list is unchanged; a result before 0001-01-01 or after
9999-12-31 fails the same way.

- Four truth values, in knowledge order: neither, false, true, both.
  NOT swaps both with neither and true with false. AND is the
  maximum knowledge, OR is the minimum.
- Arithmetic questions: `1+7=?` prints 8, `8>6=?` prints true.
  Supports +, -, *, /, %, >, <, >=, <=, =, !=.
- Links: `Link A to B as Q` stores a triple. `Linked to X as Q`
  and `Linked from X as Q` ask for what is linked. Nouns can be
  more than one word.
- Loop: `Loop(Add x)*3` runs a line three times.
  `Loop(Add x) until count is 4` runs until the condition holds,
  at most 1000 times.
- If: `If canada = true, Keep canada` runs the transformation when
  the condition equals the value. `If canada, Keep canada` means
  the value is true. A condition can be a logic value, `count`,
  or a word (true when the word is found in the list).
- Where? shows each value's history. Every value is dated when it
  is made; Ymd?, Year?, Month?, Day? read that date.
- Open, Store, Load read and write JSON files, and Open also
  reads plain text files. Open reads a JSON array of arrays of
  strings (the dealer data) into the working list. A file that
  is not one JSON list or object is read as a list of its lines,
  one line per item, so a plain `.ipsum` program file can be
  opened and run line by line (Stage 1 does this). A file
  holding only a JSON string or number is one text line. Store
  writes the list back as JSON with indent 2, the same format
  Python writes.
- A table store is two files: `[name].db` holds one record per
  line, each line one compact JSON array of fields, and
  `[name].db.idx` is the index, one line per record, `offset
  key`. The key is the record's first field. `Open [name].db`
  reads the store; `Store [name].db` saves the list as records
  plus index; `Find [key] in [name].db` finds one record by
  its key, using the index (it seeks straight to the record,
  never reading the whole store); `Count in [name].db` counts
  the records from the index; `List [name].db` shows the
  store's records; `Remove [key] from [name].db` drops the
  record with that key and rewrites both files. A missing key
  gives `[]`, not a failure. Duplicate keys are allowed; Find
  returns the first. A corrupt store or index is a failure
  (neither AND the message), and the working list is
  unchanged. At most 8192 records, 16 MB per store, 1 MB per
  index; past that, Store fails and writes nothing.
- Read runs a `.t` file (a saved transformation).
- Run runs the next line on the target list (Stage 1's
  primitive). See `../stage1/README.md`.
- Debug steps through a program one line at a time: `Debug
  [file]` prints `Step N: <line>`, runs the line, then shows
  the list, and runs to the end. `Debug [file] with
  [control-file]` steps under the control file: `Step` (a
  blank line counts as Step) runs the next line, `Run` runs
  the rest to the end, `Stop` stops now, and any other line
  runs as an inspection on the current list (`Show`, `First`,
  `Get 2`, `Count`, `Which red?`) while the debugger stays
  paused. When the controls run out, the debugger stops. A
  line that fails stops the debug: the command's own message
  prints, then `Stopped at line N: <line>`. A stepped run
  ends with the same list as a normal run. A missing file
  fails with neither AND `I do not know the program:
  <name>`; a file that is not valid UTF-8 fails with neither
  AND `I do not understand the file: <name>`. Target and
  control files hold at most 64 KB, the `.t` limit.
- Take, Sum, Bytes, Length are numbers as data, for the
  compiler: `Take answer` appends the last answer to the list;
  `Sum` replaces the list with its sum; `Bytes` turns each
  number into its 4 little-endian bytes; `Length` turns each
  item into its length in characters (a nested list counts its
  items). Text is UTF-8, so `Length` counts code points, not
  bytes: "café" is 4. Count and the `=?` questions now also
  set the last answer, so Take answer works after them.
- Take first, Take rest, Codes take a list apart and turn text
  into bytes: `Take first` keeps only the first item (the rest
  becomes the last answer, as a list); `Take rest` keeps the
  rest (the first item becomes the last answer); `Codes` turns
  each text item into its UTF-8 bytes, as numbers, in order.
  "café" gives 99, 97, 102, 195, 169.
- Store bytes: `Store bytes [file]` writes the list's numbers
  as raw bytes, in order, with the file executable (0755). Every
  item must be a number 0-255; any other item is a failure and
  nothing is written. `Store bytes append [file]` adds the bytes
  to the end of the file instead of replacing it.
- Copy: `Copy [source] to [destination]` appends the source
  file's bytes to the destination, byte-level, so it works for
  binary files and files too big to hold as a list. A missing
  source is a failure.
- alloc saves and restores rcx itself, so every caller is safe:
  the heap-end check uses rcx as a scratch, and callers keep a
  count in rcx across an alloc. The call-site saves in Split
  and Run are redundant on top of it but harmless. alloc also
  stops cleanly with a message when the heap is exhausted.
- Join and Split work, in both forms. `Join words with space`
  joins the items' texts into one text value, which Show and Say
  print as plain text, no brackets. `Split by space` splits the
  working list's text into pieces, empty pieces kept. Separators:
  `space` is one space, `comma` is comma and space, a quoted
  string is its own contents, any other word is used as itself.
  The old forms still work: `Join` without `with` does nothing
  (joining two lists is not built), `Split` without `by` splits
  the list at a found word.
- Text is UTF-8, end to end, in both interpreters. Storing,
  showing, joining, splitting, finding, and keeping non-ASCII
  text just works: the coder writes text as text, and the
  language handles the encoding. No new command was needed.
  `Length` counts characters (code points), `Codes` gives the
  UTF-8 bytes. Store writes non-ASCII characters as they are,
  raw UTF-8, in both interpreters, so a stored file reads back
  the same in either one. A JSON `\uXXXX` escape decodes to
  its character; a surrogate pair (`\uD83D\uDE00`) becomes the
  one character past the basic plane, and a lone surrogate
  becomes the replacement character (U+FFFD). A file, a program,
  a `.t` file, a table store, a fetched page, or a visitor's
  form field whose bytes are not valid UTF-8 (a lone
  continuation byte, a truncated sequence, an overlong form,
  a surrogate) fails cleanly with `neither` AND a message
  (`I do not understand the file: <name>` for a file,
  `I do not understand the program` for the program itself,
  `I do not understand the answer: the answer is not text`
  for a fetch, `I do not understand the request from the
  visitor` for a form field), and the list is unchanged. A
  field cut short at the byte cap ends on a character boundary.
  The page a server sends declares UTF-8
  (`Content-Type: text/html; charset=utf-8`) and carries the
  bytes intact.
- Comments: a line starting with a lowercase letter, ending with
  an exclamation mark. Commands start with a capital letter.
- An unknown command prints `I do not know the command: X` and
  the program goes on. It never crashes on an unknown command.
- A failed command returns `neither` AND prints its message
  (Alethey's ruling, Dec 7, 2026). The last answer becomes the
  neither logic value, so the program can catch the failure
  (`If result = neither`), and the user still sees what went
  wrong. Every failure site does this: unknown command, malformed
  link, malformed linked query, malformed math question,
  malformed Loop, malformed If. The last answer is kept in
  `last_ans`, set by `set_last_answer_neither`, which makes a
  "neither" word value (history "failed") and stores it.

## What it does not do (by design)

The seed plan leaves these for later layers, built in Ipsum on top
of the seed:

- The project system: Use, Test, Main, and Check. A program that
  uses them prints `I do not know the command` for those lines.
- Change is a stub, the same as in the Python reference
  interpreter. It does nothing. Joining two lists into one (Join
  without `with`) is also still a stub.

## Web serving — the server works

Listen, Accept, Write, Close, and Serve are real HTTP now, not
stubs. `Listen [port]` opens a TCP port (SO_REUSEADDR) and prints
`listening`. `Accept` waits for one visitor, reads the request,
and makes it the working list: `[METHOD, path, ip address, key value, ...]`
(method and path first, then the visitor's real IP as an `ip address`
item, then each query/form field as a `key value` item). The IP is the
real peer address from the connection, never a header the visitor can
forge. The listener is IPv4-only, so the address is always a dotted
quad; a non-IPv4 peer leaves the list without an `ip` item. `Write` sends the response (status line,
Content-Type, Content-Length, Connection: close, then the body —
the current list joined into text) and does NOT print to stdout.
`Close` closes the connection. `Serve` loops Accept, answer,
Close, again, printing `serving` once per call; the answer is
driven by routing, not hardcoded.

Routing by links: `Link / to home.t as route` links a path to the
transformation that answers it. On each request Serve looks up
the path among the links qualified `route` and runs the linked
`.t` file to build the page. No route, or a missing route file,
answers 404 with a fixed plain page. Neither interpreter sends a
Date header, so full responses match Python's byte-for-byte.

Run the registry site from the registry directory:

```
../seed/ipsum serve.ipsum
```

Then visit http://127.0.0.1:8080/ (home), /search?q=ozempic,
/dealer?name=curecog. Stop it with Ctrl-C.

Limits: Serve returns when no visitor arrives within one second
(a batch program that calls Serve mid-program still runs to
completion; a real server repeats Serve with Loop). A program
sets its own server limits before it serves, with
`Set [limit] to [number]`; Serve enforces whatever is set, and
each run starts at the defaults when the program sets nothing.
The word `to` marks the form: the limit name is the words
between Set and `to`, the value is the first whole-number word
after `to`.

| Limit | What it is | Default | Ceiling | Smallest |
|---|---|---|---|---|
| `request size` | Biggest request, headers + body, in bytes. Over it the visitor gets a 413. | 65536 | 65536 | 1 |
| `connections waiting` | Most connections waiting to be accepted (the listen backlog). Past it the kernel refuses new ones. Read when Listen runs: set it before Listen, or Listen again. | 8 | 128 | 1 |
| `field size` | Most bytes of one decoded field or path piece. A longer one is cut short. | 4095 | 4095 | 1 |
| `request time` | Most seconds a visitor gets from accept to finish a request, then the connection is closed. | 10 | 60 | 1 |

For request size and field size the ceiling is the default, so
Set can only tighten them; connections waiting and request time
can be raised up to their ceilings. No limit can be set to zero
or unlimited: the protections cannot be switched off. A value of
zero or less, a non-number, a missing number, a value above the
ceiling, or an unknown limit name is a failure: neither AND the
message, and the limit stays as it was.

Over the request-size limit the visitor gets a fixed 413 answer
("The request is too big"), the connection is closed, and the
server goes on serving. A request that exactly fills the 64 KB
buffer is answered only when no further byte is already waiting
(a 100 ms peek); a byte waiting means it is over the cap. A page
is capped at 256 KB (bigger gives neither AND the message). A
route file must exist or it is a 404. A bare Write sends 200. A
visitor that dribbles a byte at a time is cut off ("I waited too
long for the visitor") and the server goes on serving. Each
request is answered from a fresh heap: values made while
answering one visitor are wound back when the next visitor
arrives, so the server does not run out of memory after a few
hundred pages (it used to die at about request 302). Links made
while answering a request do not survive to the next one; links
made before Serve do. The heap is 6 GB, mapped anonymous and
demand-paged; when it does run out, alloc stops cleanly with "I
ran out of memory" (exit 1) instead of crashing, and Python
stops the same way on MemoryError. The Python interpreter
mirrors the 413 answer byte-for-byte and the same 8-connection
backlog.

### Serving several visitors at once

Serve answers each visitor in its own child process (fork):
the parent keeps listening, the child reads the request, runs
the route, answers, and leaves. The fork happens after accept
but before reading, so a visitor that dribbles its request a
byte at a time stalls only its own child, never the server or
the other visitors. There are no threads: the seed has none,
and no libc. A fork that fails is answered inline, the old
single-threaded way. The parent ignores SIGCHLD, so a child
that exits is reaped by the kernel at once and no zombies pile
up. A bare Accept does not fork: it is one visitor, handled in
the process that called it.

One route runs at a time: the child takes an exclusive flock on
`.serve.lock` in the program's directory before running its
route file and lets it go when the route is done. A submission
is a read-modify-write across many commands (Open reports.json
... Store reports.json), and every page writes shared scratch
files (request.json, requests.log) and reads them back, so the
unit that must be atomic is one whole route, not one Store. The
lock is released by the kernel when the child exits even if the
child dies mid-route. If the lock file cannot be opened the
child carries on without it (the route's own Stores would fail
in that directory too). A route must not call Serve itself: it
would wait forever on the lock its own server holds.

The per-visitor limits still hold per visitor, not for the
server as a whole: request size, field size, and the
request-time deadline are enforced in each child exactly as
before, and each child answers from its own heap, which leaves
with it when the child does. Single-visitor behaviour is
unchanged: the same pages, the same bytes. No new command:
serving just handles several visitors at once.

The live checks live in `tests/concurrency.py` (run by
`compare.sh`): ten simultaneous requests (eight fast, two slow
dribblers) are all answered and the fast ones fast, ten
simultaneous report submissions all land with no corruption
and no lost reports, no zombie children are left behind, and
the seed and Python answer a dealer page byte-identical. It
runs on copies of the registry on free ports, never the live
data.

## Web fetching — the client works

Fetch and Post are plain HTTP only; HTTPS comes later with TLS.
`Fetch [url]` GETs the URL, `Post [url] with [body]` POSTs to it
with a body. The answer's body becomes the working list, one line
per item, exactly like Open on a text file. The URL is
`http://host[:port]/path`: the port is 80 and the path is `/`
when not said. The word `with` marks the Post form, as `with`
marks Join and `by` marks Split: the body is the words after
`with`, joined with single spaces, and a quoted body sends the
text inside the quotes. No `with`, or `with` last, sends an empty
body. The body is sent as it is, plain text (`Content-Type:
text/plain; charset=utf-8`). The headers are read but not exposed
as items. No JSON parsing is done on a fetch: a JSON body comes
back as its lines, and a program that wants its data Stores it
and Opens it. Redirects are not followed: a 301 or 302 is a
non-200 answer and fails like any other.

The caps reuse the server limits: the `request size` limit
(default 65536) caps the whole answer, headers + body, and the
`request time` limit (default 10 seconds) caps the whole fetch,
connect plus answer. Set tightens them the same way.

A failed Fetch or Post gives `neither` AND prints its message,
and the working list is unchanged: no URL or a URL not starting
with `http://` ("I do not understand the fetch: Fetch <line>");
an `https://` URL ("I do not fetch https: <url>"); a host that
cannot be reached ("I cannot reach <host>"); an answer that does
not arrive in time ("I waited too long for the answer"); an
answer over the cap ("The answer is too big"); a status that is
not 200 ("The answer was not 200: <code>"); an answer with no
status line at all ("I do not understand the answer"). Post
mirrors these with "post" in the first two messages.

The seed has no DNS resolver (no libc, syscalls only), so there
only a literal IPv4 address or `localhost` resolves; any other
name fails with "I do not know the host: <name>". Python resolves
names with the system resolver, and a DNS failure there is "I
cannot reach <host>". A response with chunked transfer encoding
is read as raw text, chunk-size lines included: most simple
servers and APIs send a Content-Length instead. The client code
lives in its own marked section of the seed and does not touch
the server path (Listen, Accept, Serve, Write, Close), except
that it reads the same Set limits.

## Package manager — find, install, and share `.t` modules

A module is a `.t` file with a name. The package manager finds
modules by name in a local registry, installs one into the
current project (so `Use` can load it), lists what is installed,
and shares a module the coder wrote back into the registry. It
is Ipsum code in `packages/`, on top of Open, Fetch, Store, Read,
and Run: no new primitive, no seed change. Copy `packages/`
into your project, and keep a `pkg-registry/` folder beside it.

| Call | What it does |
|---|---|
| `[name]` then `Read packages/find.t` | Show the module's registry entry, or `[]` when it is not there. With no name, show every entry. |
| `[name]` then `Read packages/install.t` | Fetch the module into the project as `name.t`, record it in `installed.json`, and say `Installed name`. |
| `Read packages/list.t` | Show the installed module names, or `[]` when none are installed. |
| `[name, url]` then `Read packages/share.t` | Copy the module into the registry and add its entry, and say `Shared name`. |

The registry is a folder, `pkg-registry/`, with two parts: a
table store `registry.db` (each record is `[name, url,
filename]`, the key is the name) and a `modules/` folder served
over plain HTTP at the URLs in the store. A fresh registry starts
empty (`[]` then `Store pkg-registry/registry.db`); the
`modules/` folder must exist before a share.

Installing a module that is not in the registry fails cleanly
with `neither` plus the message naming it (`I do not know the
module: <name>`), and writes nothing. A fetch that cannot reach
its server fails the same way, with the fetch's own message, and
also writes nothing. Installing over an existing module REPLACES
it: the file is written again from the registry, and the name is
recorded once in `installed.json`. Sharing a module that is
already in the registry replaces its entry and its file the same
way.

A module's links are namespaced with the module name when it
loads with `Use`, so an installed module's links never collide
with the project's own links or with another module's: query
them as `Linked to <module>:<noun> as <qualification>`. Module
names are one lowercase word. Four compare tests cover the
manager (tests 150-153): find, install, install of a missing
module, and share.

## Known limits

- Numbers: every arithmetic or comparison question works in
  exact decimal arithmetic, 17 significant digits,
  round-half-even (Dec 9, 2026). A literal is rounded to 17
  significant digits when it is read; each operation rounds its
  result to 17 significant digits. A value that comes out whole
  prints as an integer; a terminating decimal prints exactly,
  with no trailing zeros; a value that cannot be written exactly
  prints its correctly rounded 17-digit form, so `10/3=?` gives
  `3.3333333333333333` and `1/7=?` gives `0.14285714285714286`,
  byte-for-byte the same in the seed and in Python. Modulo is
  the exact truncated remainder (the dividend's sign).
  Division or modulo by zero gives 0, as before. Chained
  comparisons work: `10/3 > 3=?` is true. A program line holds
  at most 8192 bytes, so exponents stay within about +/-17000
  and a printed number within about 16400 characters.
- A `.t` file read by Read is limited to 64 KB. A JSON file read
  by Open is limited to 1 MB. A JSON array is limited to 1024
  items. These are far above what the registry needs.
- A top-level JSON string or number (Open on a file holding just
  `"hello"` or just `42`) is read as one text line, in both
  interpreters. Before Stage 1 the seed behaved differently
  from Python here; both now read it as text. The registry data
  is always an array, so this does not matter there.
- A Split is capped at 8192 pieces (the working list's own
  limit); Python has no cap. Real programs never come near it.
- Join and Split read each item's text through an 8192-byte
  scratch buffer, so an item whose text is longer than that is
  cut short in the joined or split result. The same limit already
  applied to every other use of an item's text.
- Shuffle uses a simple clock-seeded random order, so the exact
  order differs from Python's. Shuffling is random by nature.
- Store writes non-ASCII characters as they are, raw UTF-8, in
  both interpreters (Python used to escape them as `\uXXXX`).
- A table store holds at most 8192 records, 16 MB of records,
  and 1 MB of index. A key is capped at the 8192-byte scratch
  limit, the way every other use of an item's text is capped.

## Open questions

These are things the plan and the command registry do not answer.
Each one uses the simplest reading, noted here.

1. Should the seed include the project system (Use, Test, Main)
   and Check, or are they strictly later layers in Ipsum? The
   plan says later layers. The seed prints `I do not know the
   command` for them.
2. Should a failed command give `neither`, or print a message?
   ANSWERED Dec 7, 2026: both. A failed command returns
   `neither` AND prints its message. Implemented in the seed:
   every failure site calls `set_last_answer_neither` before
   printing.
3. Is the float printing limit (15 digits, last digit can differ
   from Python) acceptable for the seed, or should a shortest
   round-trip printer be built before Stage 1? ANSWERED Dec 9,
   2026: neither — both interpreters now do exact decimal
   arithmetic, 17 significant digits, round-half-even (see the
   Numbers limit above). The 15-digit limit is gone.
4. When Open reads a JSON object (not an array), each entry
   becomes one "key value" word and the whole object becomes a
   list with history 'record', matching the Python reference.
   The registry data has no objects, so this is untested against
   real data.

## Fixes and differences found while wiring the failure sites

- A crash on unknown commands, found Dec 7, 2026 while testing
  the failure paths: `dispatch_directive` tail-jumped to
  `cmd_unknown` without popping the two registers it had saved,
  so `cmd_unknown`'s return jumped to a saved register value
  instead of the caller and the seed segfaulted after printing
  the message. Fixed by popping `r12` and `rbx` in the unknown
  path, exactly like the found path already did. No test had
  exercised an unknown command before, so it went unnoticed.
- A Loop parsing difference, found the same day and NOT fixed
  (out of scope for the failure-site work): `Loop(Add b)*x`,
  where the repeat count is not a number, is reported by Python
  ("I do not understand the loop") but runs zero times silently
  in the seed, because `atoi_word` returns 0 for a non-number
  and `run_loop` only checks for a negative count. A negative
  count (`Loop(Add b)*-1`) is reported by both.
- A crash on a JSON number, found Dec 8, 2026 while building
  Stage 1: `json_parse_number` passed the start position (an
  index) where a text pointer was needed, so `value_new_word`
  read address 0 and the seed segfaulted. Any JSON number parse
  crashed; no test had parsed a bare JSON number before, so it
  went unnoticed. Fixed by adding the text base to the position.
- Nested Loop and If corrupted the outer one, found Dec 8, 2026
  while building Stage 1: the seed kept a Loop's parsed state
  (`loop_inner`, `loop_cond`, `if_value`) in shared globals, so
  a Loop or If line run inside another Loop or If overwrote the
  outer loop's inner line and expected value, and the outer loop
  then ran the wrong line a thousand times or stopped early.
  Python never had this bug (its state is local to each call).
  Fixed by keeping each Loop's and If's parsed state on the
  stack, per call. Three new tests (66, 67, 68) cover nesting.
  Run had the same shape of bug (its saved lines and line text
  lived in shared globals, so a Run inside a Run lost the outer
  Run's remaining lines); fixed by saving each Run's rest and
  line text on the heap and on the stack, one copy per Run.
