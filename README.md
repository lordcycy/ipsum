# Ipsum

Alethey's own programming language. It bridges humans and machines:
start with a list, then direct it ("keep only the red ones") or ask
it ("which red?"). There are no variables, no names, no assignment.
A value is used directly, as itself. The first word is the command.
The other words are checked against the list: found words are acted
on, the rest are ignored as filler. There is no fixed filler-word
list. Commands do the looping: they work on the whole list, so there
is no loop syntax to write.

## The design, in his words

- Complex logic lives inside the commands. Make a registry of all
  possible things we can do with data, and boil them down to
  specific commands that do them. That registry is COMMANDS.md.
- Truth values are ordered by how much we know (philautsophy, not
  philosophy): neither < false < true < both. NOT swaps both and
  neither. OR is minimum knowledge, AND is maximum knowledge.
  "Both" is more true than "true". False sits above zero.
- Self-love is anchored in the language: at the basis it is just
  action, so the language's foundation is action, not things.
- Every value carries its own history, attached by the runtime,
  asked with `where?`.
- Reuse: transformations saved in .t files, invoked by naming the
  file. Rewriting is often easier than reuse.

## The seed — Stage 0, Ipsum stands alone (Dec 7, 2026)

- `seed/seed.s` — the seed: a minimal Ipsum interpreter in x86-64
  assembly, 9,433 lines, syscalls only, no libc, no host language.
- `seed/build.sh` — assembles and links it into `seed/ipsum`.
- `seed/compare.sh` — runs a program through both the Python
  interpreter and the seed, diffs the output.
- `seed/tests/` — 68 test programs. 68 passed, 0 failed.
- The registry program's output is byte-identical between the
  seed and the Python interpreter. Verified directly.
- Known limits: non-terminating decimals print 15 digits; the
  project system (Use, Test, Main, Check) is a later layer in
  Ipsum, not in the seed; Join/Change are stubs, matching Python.

## String work, live web serving, Stage 1 (Dec 8, 2026)

- String work: `Join words with [separator]` and
  `Split [text] by [separator]`, in both interpreters. Python
  82 checks pass, seed 68 compare tests pass.
- Real web serving: `Listen`, `Accept`, `Write`, `Close`, `Serve`
  are a real HTTP server in both interpreters, with routing by
  links and a new `Match` command for runtime words. The registry
  is live at http://127.0.0.1:8080/ when run from
  `registry/serve.ipsum`: home lists all 4 dealers, search and
  dealer pages work, 404 for unknown paths. Page bodies are
  byte-identical between Python and the seed. Verified live
  with curl by M'iel directly.
- Stage 1: the interpreter rewritten in Ipsum itself, in
  `stage1/` (`stage1.ipsum`, `step.t`, `stage1/check.sh`). It runs
  on the seed and on Python, and its output matches direct
  execution on both. `stage1/check.sh` runs each test four ways
  and passes 71/71. Verified directly. Open rulings for Alethey:
  whether the new `Run` command stays a language command, and
  the scalar-JSON reading.
## Fuzzing (Dec 8, 2026)

- Fuzzed the seed's HTTP, JSON, and program parsers. Full write-up
  in `seed/fuzz/README.md`, reproductions in `seed/fuzz/cases/repro/`.
- CONFIRMED by M'iel directly: a 14 KB POST body to `/` kills the
  server, and a 16 KB GET query value kills it. One curl command,
  no auth, server dead. Slow loris (incomplete requests) stalls
  it too. These are denial of service: the site stays down until
  someone restarts it.
- No injection or data leak found anywhere. No SQL, no shell, no
  eval, and none was demonstrated. The breaks are crashes, not
  leaks or control-flow hijacks, but a segfault from a buffer
  overflow in hand-written assembly is the classic precursor, and
  exploitability was not tested.
- CORRECTION to the fuzzer's report: a JSON object with entries
  does NOT segfault the seed. It returns an empty list where
  Python returns the entries, a correctness bug, not a crash.
  The fuzzer's own repro file opened a nonexistent path, so it
  did not test what it claimed.
- Not tested: TLS, deployment, auth, Stage 1, Stage 2/3.
- Next: fix the crashes (bounds checks on request bodies and
  query values, incomplete-request handling) before the registry
  goes public. FIXED and VERIFIED Dec 8, 2026 ~07:24 EST by
  M'iel directly: the patch is merged into the live seed,
  compare.sh passes 84/84 (78 + 6 new fix tests), Python 95/95,
  HTTP fuzzer 0 findings, live 14 KB POST, 100 KB POST, and
  16 KB query all return 200 with the server alive afterwards,
  registry output still byte-identical. The fixes: request fields
  capped at 4095 bytes, a 10-second total deadline per request,
  heap rewound per visitor, JSON objects now parse correctly,
  string table and nesting depth capped, lone quote guarded.
  One known limit remains: very many nested JSON arrays still
  run the heap out, but the seed now stops cleanly with
  "I ran out of memory" instead of crashing.
  Listen/Serve/Accept/Write/Close are real HTTP now (Dec 8,
  2026): the registry serves live pages, verified byte-identical
  between the seed and Python.

## What is built (Dec 7, 2026)

- `COMMANDS.md` — the command registry: every data operation,
  boiled down to a specific command. Now includes arithmetic and
  comparison as symbolic questions (`1+7=?` is 8, `8>6=?` is
  true), `Loop` for repetition, links for grouping and joining,
  and `If` with his four-valued form.
- `ipsum.py` — the reference interpreter. Runs Ipsum programs so
  the design and the registry can be tested. 82 checks pass,
  covering keep/which/count/remove/sort, NOT/AND/OR, knowledge
  ordering, `where?`, arithmetic and comparison, Loop, links,
  If, comments, the time link (Ymd/Year), Check, and projects
  (Use, Test, module namespacing), plus Join/Split, Match, the
  web commands, Open on text files, and Run.
- `registry/registry.ipsum` — the first real program: the public
  register of fake drugs' dealers, in Ipsum. Opens the dealer
  list, adds entries, finds, counts, keeps by region, uses the
  dealers module's links, asks arithmetic, and branches with If.
- `registry/project.ipsum` — the project manifest: Use dealers.t,
  Test dealers-test.t and search-test.t, Main registry.ipsum.
  Run with `python3 ipsum.py --project registry`.
- `registry/dealers.t` — the dealers module: links each dealer to
  their place as location.
- `registry/dealers-test.t`, `registry/search-test.t` — the test
  files. 7 checks pass across both.
- `registry/dealers.json` — the dealer data (4 entries from the
  DEA's published fake pharmacy list).
- `stage1/stage1.ipsum` — Stage 1, the interpreter in Ipsum
  itself (Dec 8, 2026). It opens `target.ipsum` and runs it,
  line by line, with the new `Run` command swapping the target
  list in and out. `stage1/check.sh` runs 71 programs four ways
  (direct Python, direct seed, Stage 1 on Python, Stage 1 on
  the seed) with matching output: the car example, the
  arithmetic questions, the registry's non-serving part, and
  all 68 seed tests. See `stage1/README.md`.

## Run it

```
python3 ipsum.py --test
python3 ipsum.py registry/registry.ipsum
```

Run a program through Stage 1 (copy it to `target.ipsum` first,
or let `check.sh` do it):

```
cd stage1
cp ../seed/tests/01-keep.ipsum target.ipsum
../seed/ipsum stage1.ipsum
./check.sh
```

## Run the live registry site

The registry serves real pages on port 8080: home `/` (all
dealers, with a search form), `/search?q=[word]`, and
`/dealer?name=[name]`. From the registry directory:

```
cd registry
python3 ../ipsum.py serve.ipsum     # Python reference interpreter
../seed/ipsum serve.ipsum           # the assembly seed
```

Then visit http://127.0.0.1:8080/ in a browser, or
`curl http://127.0.0.1:8080/search?q=ozempic`. Stop it with
Ctrl-C. Both servers answer byte-identical pages (no Date header,
so even the headers match).

## What is next

1. DONE Dec 8, 2026: the web commands (listen, accept, write,
   close, serve) are real HTTP in both interpreters, with routing
   by links. The registry answers visitors (see "Run the live
   registry site" above).
2. DONE Dec 8, 2026: the interpreter rewritten in Ipsum itself
   (Stage 1). The assembly seed (Stage 0) stands alone with no
   host language, and Stage 1 runs on it. Next: a compiler
   (Stage 2), then self-hosting (Stage 3).
3. The registry's own site: home, search, and dealer pages are
   live locally. Still to come: submission form, moderation, on
   fakemedsregistry.com.

## On "nearly unhackable"

Ipsum helps security because a program is only data plus fixed
commands: there is no arbitrary code to inject, no eval, no
variables to overwrite, no names to confuse. The attack surface is
the command set itself, which is small and fixed. That is a real
advantage, not a guarantee: the server, the database, and the
commands themselves still have to be written carefully, and the
whole thing still needs to be tested the way anything does.
