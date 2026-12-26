# Stage 2: the compiler in Ipsum

The compiler turns an Ipsum program into a native x86-64 Linux
executable, with no assembly in between. The compiler itself is
an Ipsum program: `compiler.ipsum` plus `.t` modules, all in
this directory. It runs on the seed and on Python, like Stage 1.

## How to run it

From this directory (`~/workspace/ipsum/stage2/`):

```
# Put the program to compile in target.ipsum.
# Compile it (either interpreter works):
python3 ../ipsum.py compiler.ipsum
../seed/ipsum compiler.ipsum

# Run the result:
./out.elf
```

The compiler reads `target.ipsum` and writes `out.elf`, both
relative to this directory. (The seed resolves file paths
relative to the program file's directory; absolute paths do not
work in the seed, so use relative names.)

The compiler prints stray numbers on stdout while it works
(Count outputs and a subtraction answer). That is compiler
noise, not the compiled program's output. Only `./out.elf`'s
output is what is verified.

## What it covers

- List literals, quoted strings, questions (`which red?`),
  arithmetic questions (`1+7=?`, `8>6=?`).
- Directives: Keep, Count, Find, Remove, Sort, Add, Show, Say,
  Not, And, Or, Link, Linked, Open, Store, Join, Split, Match.
- Loop, both forms: `Loop(...) *N` and
  `Loop(...) until [condition] is [value]`.
- If: `If [condition] = [value], [transformation]` and
  `If [condition], [transformation]` (value defaults to true).
  A malformed If (no comma) prints
  "I do not understand the if: <line>" at runtime, like the
  interpreters do.
- Comments (one-line and multi-line). A lowercase-start line
  ending in `?` is a question, not a comment.
- The four-valued logic (neither < false < true < both).

Out of scope: web serving (Listen, Serve, Accept, Write, Close)
inside a compiled program; the project system (Use, Test, Main,
Check); `Read` of a `.t` file at runtime (it is inlined at
compile time instead); `Run` (not supported).

## How it works

The emitted file is a real ELF binary: a 64-byte ELF header plus
one 56-byte program header, then machine code, then data, in a
single RWX PT_LOAD segment at virtual address 0x400000. The
file is 1 MB, zero-padded at the end by the build (the compiler
itself does not pad; the kernel zero-fills up to p_memsz).
There is no interpreter and no runtime dependency beyond Linux
syscalls. The program is baked in: it reads no program file at
runtime (but Open and Store inside the compiled program still
work on data files, relative to the directory it runs from).

The runtime is a fixed set of machine-code routines taken from
the seed: the value model, printing, and every `cmd_*_fn`, with
the driver (the line reader, the dispatcher, the web server)
removed. `runtime.s` is regenerated from `../seed/seed.s` by
`extract-runtime.py`; `rt-helpers.s` holds two extra routines
the compiler needs (`rt_setup_words`, `rt_set_one`).
`build.sh` assembles them together, links with `runtime.ld`
(.text + .rodata at 0x400078, .bss at 0x500000), and writes
`runtime.bin` plus `runtime-layout.txt`.
`gen-emitters.py` reads the layout and `nm runtime.elf` and
writes the byte lists the compiler reads: `header.json` (the
120-byte ELF + program header), `init.json` (the 155-byte
startup), `exit.json` (the exit syscall), one
`call-<name>.json` per routine (`mov rax, ADDR; call rax`),
`consts.json` (`CODE_START, MEMSZ, HIST_WORD, HIST_QUOTED,
HIST_LIST, CUR_COUNT`), and `zeros-4k.json`.

The compiler works in one pass over the target's lines
(`compiler.ipsum` loads them, `step.t` takes one line at a
time, `emit-dispatch.t` picks an emitter by the line's first
byte). It tracks the code position in `pos.json`. Each line
becomes machine code plus its data, laid out interleaved: the
code, then a jump over the data, then the data. List literals
are compiled by calling the runtime's `parse_list_line` on the
literal text. Questions call `ask` / `ask_math`. Directives lay
out their rest words as text plus a words table, then call
`rt_setup_words` and the command routine. Loop `*N` is a
counter loop in `r12` with a backward `jnz`. Loop `until` is a
do-while: the inner code, then a check, then a backward jump
while the condition has not reached its value. If is a
two-pass: the transformation is compiled first into a fresh
`out.elf` at its final address, its length measured, the bytes
saved to `ifbody.bin`, the main `out.elf` restored, then the
check plus a forward conditional jump (rel32 = body length)
plus the body bytes are emitted. The output file is redirected
by Copy plus truncate, so no emitter had to change.

## How to verify it

```
./check.sh
```

For each test in `tests/`, it runs the program four ways and
requires byte-for-byte agreement of outputs and exit codes,
and byte-identical ELFs from the two compilers:

1. direct Python interpreter
2. direct seed interpreter
3. executable compiled by the Python compiler
4. executable compiled by the seed compiler

`./check.sh <name>` runs one test. The tests are: the car
examples (`car-keep`, `car-count`, `car-which`), arithmetic
questions (`arithmetic`), the registry's non-serving part
(`registry-noserve`, needs `dealers.json` in this directory),
directives (`directives`), questions and quoted strings
(`questions`), Loop `*N` and `until` (`loop-star`,
`loop-until`), If (`if-true`, `if-false` is covered by the
seed suite, `if-count`, `if-word`, `if-loop`, `if-bad`),
and comments (`comments`), and Read inlining (`read-simple`).

Current result (Dec 8, 2026): 16 passed, 0 failed.

Also run the interpreters' own suites after any seed change:

```
cd ../seed && ./compare.sh        # 86 passed, 0 failed
cd .. && python3 ipsum.py --test  # 100 passed, 0 failed
```

## Read inlining

The runtime has no Read, so a `Read foo.t` line in the target
is compiled by inlining: the compiler compiles the named
file's lines right there, into `out.elf`, at that point.

- `emit-r.t` tells Read from Remove by the first word's
  length (Read is 4 letters, Remove is 6), not by the second
  byte: both are 101 (`e`). Other R words (Run is 3, Reverse
  is 7) match neither and emit nothing.
- `emit-read.t` takes the filename from the line's words and
  saves it to `readname.json`.
- `emit-inline.t` does the work: it saves the outer target's
  remaining lines (`lines.json`) to `savelines.json`, opens
  the named file, compiles its lines with the same
  `Loop(Read step.t) until count is 1` loop the compiler
  uses, then puts the outer lines back. That loop runs on the
  interpreter at compile time; only the emitted machine code
  goes into the compiled program.

Opening a file by a computed name uses the Join + Run trick:
build the line text `Open <filename>` (`Open readname.json`,
`Add Open`, `Flatten`, `Reverse`, `Join words with space`)
and `Run` it. `Run` leaves the file's lines as one nested
item, so `Flatten` them before compiling.

Truncation before `Copy` uses `[]` + `Store bytes <file>`
(a plain `Store` would leave `[]` behind and corrupt the
copy); this is the same pattern `emit-if-body.t` uses for
`main.elf`.

Known limit: the `emit-dispatch.t` cycle is NOT handled yet.
A target that Reads a file which transitively Reads
`emit-dispatch.t` will recurse; that is the next step, not
this one. A nested Read (a Read inside an inlined file) is
also not handled yet: the inner inline would overwrite
`savelines.json` and lose the outer lines.

## Rebuilding the runtime

After changing `../seed/seed.s` (or `rt-helpers.s`), rebuild:

```
./build.sh            # regenerates runtime.s, runtime.bin, layout
python3 gen-emitters.py   # regenerates header/init/exit/call-*/consts
```

`CODE_START` and the routine addresses shift when the seed
changes; the compiler reads them from `consts.json` and the
`call-*.json` files, never from hardcoded addresses.
`test-runtime.py` is old scaffolding (hardcoded addresses);
do not rely on it.

## Known limits

- Non-terminating decimals print 15 digits; Python prints 16,
  so `10/3=?` differs in the last digit between Python and the
  seed (and therefore between a compiled program and Python).
  The `arithmetic` test uses `10/2` instead. This is a seed
  limit, not a compiler bug.
- Loop `until` runs its inner line once even when the
  condition is already true at entry (the interpreters run
  zero times then), and has no 1000-iteration cap; only use
  conditions the inner line can make true. A logic word as an
  `until` condition is treated as a list-membership check.
- Nested If (an If inside an If transformation) is not
  supported; the temp files are shared. A `.t`-file
  transformation is not supported (directive lines only).
- The seed heap is 512 MB; a very long program can still run
  it out (the compiler allocates a lot under the seed's bump
  allocator and never frees).
- Shuffle order differs by nature. Store writes non-ASCII
  as-is in the seed while Python escapes `\uXXXX`.
- The compiler's stdout has stray numbers (compiler noise).

## Stage 3: self-hosting

See `stage3/README.md` for the bootstrap chain. Status (Dec 8,
2026): DONE and verified. The Python path produces a native
compiler (`compiler-py.elf`, 1,003,873 bytes); it compiles the
car example correctly, and it compiles the compiler again
(`compiler-gen2.elf`), byte-identical to the first generation,
which also compiles the car example correctly. Three blockers
were fixed along the way: a shared `loopstart.json` clobbered
by nested Loop compilations (now saved/restored per level),
heap exhaustion (static `Open` buffer plus a 6 GB `mmap` heap),
and the compiled Loop-until running once when already true
(now a while loop, matching the interpreters). The seed
interpreter cannot compile the compiler in this VM (out of
memory at 39 of 140 subroutines); that path is a known
limitation, not a blocker, since the Python path and the
native chain are verified.
