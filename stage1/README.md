# Stage 1 — the interpreter in Ipsum itself (Dec 8, 2026)

Stage 1 is an Ipsum program that reads another Ipsum program and
runs it, the same as the seed and the Python interpreter do. Now
Ipsum is written in Ipsum.

## How to run it

Stage 1 opens a file named `target.ipsum` in the working
directory and runs it. To run a program through Stage 1, copy it
to `target.ipsum` next to `stage1.ipsum` and `step.t`, then run
Stage 1 itself:

```sh
cd stage1
cp ../seed/tests/01-keep.ipsum target.ipsum
../seed/ipsum stage1.ipsum        # the assembly seed
python3 ../ipsum.py stage1.ipsum  # the Python reference interpreter
```

`check.sh` does this for you: it copies each test program to
`target.ipsum` in a fresh directory, runs it four ways — direct
through Python, direct through the seed, through Stage 1 on
Python, through Stage 1 on the seed — and requires all four
outputs to match byte for byte.

```sh
cd stage1
./check.sh                        # all stage1 tests + all seed tests
./check.sh ../seed/tests/31-loop-times.ipsum   # one program
```

At the time of writing: 71 programs pass, 0 fail (3 Stage 1
tests + 68 seed tests, four runs each).

## The files

- `stage1.ipsum` — the interpreter. Three lines: open the target
  program, add a sentinel comment line, then loop one step until
  only the target is left.
- `step.t` — one step: `Run`. Read by the loop, once per line.
- `tests/car.ipsum` — the car example: `[car red 4, car red 2]`,
  `Keep red`, `Show`.
- `tests/arithmetic.ipsum` — arithmetic and comparison questions:
  `1+7=?`, `8>6=?`, `7>9=?`, `3*4=?`, `10-4=?`.
- `tests/registry-part.ipsum` — the registry program's
  non-serving part (everything up to, but not including, its
  Listen/Serve lines).
- `check.sh` — the four-way test harness.

## The two design decisions

### 1. Reading the target program's text — Open reads text files

The seed's Open used to read JSON files only. A target program
is plain text, not JSON. So Open now reads any file: when the
file is one JSON value that is a list or an object, and it uses
up the whole file, Open reads it as data (the old behaviour).
Otherwise the file is read as a list of its lines, one line per
item. A file holding only `"hello"` or only `42` is read as one
text line, not as JSON — a JSON string or number on its own is
not a list you can work on. This is implemented identically in
the Python interpreter and in the seed, with tests in both
(seed tests 60, 64, 65; Python checks).

### 2. Two lists — the target is a nested sub-list, Run swaps it in

Ipsum has one working list, but the interpreter needs its own
bookkeeping (the remaining lines) and the target program's
working list. Stage 1 holds the target's list as ONE nested list
value at the front of its own working list, then the remaining
target lines as text items: `[target, line, line, ...]`. The
target is told from a line by kind: a list value has no text,
a word value always has text, even an empty word.

The new command `Run` does the swap: "Run the next line on the
target list." It takes the next line, runs it on the target's
items (through the host interpreter's own line runner, exactly
as Read already runs a .t file), and puts the new target back at
the front. When there is no target yet (the first item is a text
item), the target starts empty. When only the target is left,
Run does nothing. Comment lines are skipped, and the comment
state is kept between Runs, so a comment can span lines.

Why not the If-chain the plan first suggested — read the first
word of a line, and If it equals a command name, run that
command? Because it cannot work in pure Ipsum: there is no way
to take the first item off a list (every command that removes
items selects by content, or reorders the whole list), no way
to run a command named by a value at runtime (command arguments
come from the line's static text), and no way to join two lists.
So the dispatch stays in the host interpreter's line runner,
and Run is the one new primitive that makes the two lists
possible. Recorded as an open ruling for Alethey (see
IPSUM_DECISIONS.md, item 10).

The loop driver is `Loop(Read step.t) until count is 1`, and
before it Stage 1 does `Add stage one done!` — a comment line
appended as the last line, so the count reaches 1 exactly when
the last real line is consumed (a one-line program on its own
also has count 1, so without the sentinel the loop could stop
before running it) and so a dangling multi-line comment is
terminated.

## What it covers

List literals, directives, questions, arithmetic questions
(`=?`), comments (including multi-line ones), Loop, If, and the
core commands: Keep, Count, Find, Remove, Sort, Add, Show, Say,
Not, And, Or, Link, Linked, Open, Store. Plus the four-valued
logic (neither < false < true < both; NOT swaps both/neither and
true/false; AND is max knowledge, OR is min). A target program
that uses nested Loops, nested Ifs, or a Run inside it also
works: the seed's Loop, If, and Run keep their state per call
(now matching the Python interpreter, which always did).

## What it does not cover

- Serve and web serving inside Stage 1: the registry's serving
  lines are out of scope for this step. `tests/registry-part.ipsum`
  is the registry up to, but not including, `Listen 8080`.
- The project system (Use, Test, Main, Check): it belongs in
  later layers, not in the seed, and not in Stage 1.
- A target program that calls Run on itself is defined (it runs
  on the target list, the same in both interpreters), but it is
  Stage 1's own primitive, not a command a normal program uses.

## Limits

- A target program has at most 999 lines (the Loop-until cap).
- A target line is at most 8191 characters.
- A target list has at most 8192 items (the working list's own
  limit).
- A missing `target.ipsum` is a silent no-op: Open on a missing
  file gives an empty list, so Stage 1 runs nothing and prints
  nothing.
