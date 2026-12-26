# Stage 2 — the compiler in Ipsum: design

The compiler is an Ipsum program. It reads a target Ipsum program
as text lines and turns it into a native x86-64 Linux executable
(an ELF file) that, when run, behaves exactly as if the seed or the
Python interpreter had run that program. No assembler runs at
compile time. The compiler emits machine code directly, as bytes.

## The output: ELF layout

One fixed layout, the same for every compiled program:

- Bytes 0-63: the ELF header (64 bytes). Machine x86-64,
  little-endian, executable, no interpreter.
- Bytes 64-119: one program header (56 bytes), type PT_LOAD.
- Byte 120 onward: the code and data, in one segment.

The segment loads at virtual address 0x400000, offset 0 in the
file, with read, write, and execute permission (one RWX segment,
the simplest layout Linux accepts). The entry point is 0x400000
+ 120, the first byte of code. There are no sections, no section
header table, no dynamic linking, no libc. The binary depends on
nothing but Linux syscalls.

Inside the segment, in order:

1. The runtime: fixed machine code, the same in every binary.
   It implements the working list, values, printing, and one
   routine per command. Its size is fixed, so its address is
   known when the compiler starts.
2. The line code: one short call sequence per target line, in
   order. Each calls into the runtime with its arguments.
3. The data: the target program's strings (list literals, command
   words, question words), laid out in order, each followed by
   nothing special. The compiler knows each string's address
   because it lays the data out itself and tracks the running
   offset (see "Numbers the compiler needs" below).
4. Zero padding to a fixed total file size (see below).

The binary exits with the exit syscall when the last line's code
has run, exactly as the seed exits when a program file ends.

## How big the file is

The file is always exactly 1 MB (1048576 bytes), padded with
zeros after the data. That is a deliberate choice, and it is what
makes the header possible: every field in the ELF header and the
program header is then a compile-time constant. The file size,
the memory size, the entry point, the load address — none of them
depend on the target program, so the compiler writes the header
as fixed bytes and never has to patch it. A compiled program
smaller than 1 MB costs nothing (disk is cheap, and the loader
maps the file, it does not read the zeros). A target program whose
code and data do not fit in 1 MB is a failure: neither AND the
message, like any failed command. Real programs are far smaller.

## The runtime model: calls into a fixed runtime

The emitted binary is a real compiled program, not an interpreter
with the target baked in as data. Each target line becomes machine
code: a short sequence that loads its arguments (pointers to its
strings, counts) and calls a runtime routine. The dispatch is in
the generated code, not in a loop over line data.

The runtime is a fixed set of machine-code routines, the same in
every binary:

- Print a string (write syscall to stdout).
- Compare two words (case-insensitive, the way the interpreters
  match words).
- The working list: an array of (pointer, length) pairs plus a
  count, kept in a fixed scratch area. Values are strings with
  lengths; a nested list is a value whose text is itself a list
  (the same shape the interpreters use).
- One routine per command: Keep, Count, Find, Remove, Sort, Add,
  Show, Say, Not, And, Or, Link, Linked, Open, Store, Join,
  Split, Match, plus the four-valued logic operations, the
  arithmetic questions, Loop, and If.
- A tiny bump allocator over a fixed scratch area, for results
  Join and Split build at runtime.
- Open and Store read and write files (open, read, write, close
  syscalls), with the same JSON-and-text rules the interpreters
  use. The compiled registry program must be able to open
  dealers.json the same way the seed does.

Where the runtime bytes come from: the runtime is written once
in assembly (a small file, `runtime.s`, checked in next to the
compiler), assembled once with `as`, and converted to a list of
byte numbers stored in a `.t` data file the compiler reads. The
compiler itself never invokes an assembler; at compile time it
only copies those bytes into the output. The conversion from
assembly to numbers is a build step for the compiler, done once
by hand with a script, and the script stays in the repo so the
bytes are reproducible, not magic numbers. This is the honest
boundary: the compiler generates code, it does not assemble it.

## How each target line becomes machine code

The compiler reads the target program one line at a time (Open
gives a list of lines) and, for each line, decides its kind the
same way the seed does: first character `[` is a list literal,
a capital letter starts a directive, a line ending in `?` is a
question, a line ending in `=?` is arithmetic, a lowercase first
letter starts a comment (skipped, ending at a line ending in
`!`), `Loop(` is a Loop line, `If ` is an If line.

Dispatch on the command word uses an If-chain, which works for
the compiler (unlike Stage 1's dispatch problem): the compiler
does not need to RUN the command, it needs to EMIT code for it.
It splits the line into words, puts the first word in the list,
and a chain of Ifs selects the emitter: `If keep, Read
emit-keep.t`, `If count, Read emit-count.t`, and so on. Each
emitter is a `.t` file that appends the right bytes to the output
byte list. An unknown first word emits nothing and the compiler
goes on (the compiled program prints `I do not know the command`
at runtime, the same as the interpreters do).

- A list literal `[...]`: the strings become data. The emitted
  code sets the working list to those strings (a call to the
  runtime's set-list routine with a pointer to the data and a
  count). Numbers and logic values in the literal become their
  text, the same as the interpreters store them.
- A directive `Keep red`: the words become data, and the emitted
  code calls the runtime's Keep routine with the found words.
  Found words are decided at compile time: the compiler checks
  each word against the literal list it is compiling from (the
  target program's data is known while compiling), the same rule
  the interpreters use at runtime. Filler words are ignored.
- A question `Which red?`: the emitted code calls the runtime's
  Which routine, which answers and prints, the same as the
  interpreters.
- An arithmetic question `1+7=?`: the numbers and the operator
  are in the line. The emitted code calls the runtime's
  arithmetic routine, which computes and prints the answer.
  Division by zero gives 0, the same as the interpreters.
- A comment: nothing is emitted.
- A Loop line: the inner line is compiled the same way, and the
  emitted code wraps it in the runtime's loop (a count, or a
  condition checked each time, at most 1000 iterations, the same
  cap the interpreters use). A Loop inside a Loop works because
  the runtime keeps each loop's state on the stack, the same fix
  the seed got in Stage 1.
- An If line: the condition is compiled to a call that reads the
  value, and the transformation is compiled as its own code; the
  runtime runs it only when the condition equals the value
  (default true), the same as the interpreters.

## The working list inside the compiler

The compiler, like Stage 1, has one working list and needs more
than one thing in it. It holds:

- The output byte list, as ONE nested list value at the front:
  the bytes emitted so far, as numbers 0-255.
- The remaining target lines, as text items.
- The current line's words, as text items, while its emitter runs.

Emitters append to the output byte list through the nested value
(the same trick Stage 1 uses for the target list). The output
list is written at the end with the binary-write command below.

## Numbers the compiler needs

The compiler must compute with numbers and use them as data.
Five small capabilities are needed, all of them general data
operations, not compiler-only hacks. Each is a decided addition
to the command registry (recorded in COMMANDS.md when built):

1. `Store bytes [file]`: write the working list's numbers as raw
   bytes to a file, in order, with the file executable (mode
   0755), so the output runs directly. The list must hold only
   numbers 0-255; any other item is a failure (neither AND the
   message). A missing filename is a failure. This is the one
   capability without which no binary can be written at all.
   Form: `Store bytes out` — the word `bytes` marks the binary
   form, the same marker-word pattern as `Join words with` and
   `Split by`. Plain `Store` keeps writing JSON, unchanged.
2. `Take answer`: append the last answer to the working list as
   a new item. Count and the `=?` questions set the last answer
   but do not put it in the list; the compiler needs counts and
   computed numbers as data, so it takes them. Form: `Take
   answer` with no other words needed.
3. `Sum`: replace the list's numbers with their sum, as one
   number. The compiler tracks running offsets as a list of
   lengths and sums them to get an address. Non-number items are
   ignored (the filler rule: ignore what does not apply).
4. `Bytes`: replace each number item with its 4 little-endian
   bytes, as four number items. 1000 becomes 232, 3, 0, 0. This
   is how an address or a length becomes bytes in the output.
   Numbers are 32-bit; a larger number keeps its low 32 bits.
5. `Length`: replace each text item with its length in
   characters, as a number. The compiler needs string lengths to
   lay out data and to emit length immediates. A nested list
   item becomes the count of its items.

With these, the compiler does all its address arithmetic: the
running data offset is a list of lengths, summed; a length is
taken from Count, turned into bytes, and appended to the output.
No other arithmetic on runtime values is needed.

## What the compiler does NOT need

- The project system (Use, Test, Main, Check). It belongs in
  later layers, not in the seed, and not in the compiler.
- Web serving inside a compiled program (Listen, Serve, Accept,
  Write, Close). A compiled program that serves is future work;
  the registry's serving lines are out of scope for the compiler.
  The compiler must still handle those lines without crashing:
  an unimplemented command in a compiled program prints
  `I do not know the command` at runtime, the same as the
  interpreters do for a command they do not know.
- A shortest-form decimal printer. The 15-digit limit stays:
  compiled programs print non-terminating decimals the same way
  the seed does.
- Shuffle with a matching order. Shuffling is random by nature;
  the compiled program shuffles, the exact order differs run to
  run, the same as the seed differs from Python.

## Known limits

- The output file is always exactly 1 MB, padded with zeros.
  A target program whose code and data do not fit is a failure.
- A target program has at most 999 lines (the Loop-until cap
  the interpreters already use) and each line at most 8191
  characters.
- The runtime is fixed bytes. If a runtime routine has a bug,
  every compiled program has it; the runtime is tested the same
  way the seed is, by comparing compiled output against the
  interpreters.
- The compiler runs on the seed and on Python, the same as Stage
  1 does. It reads the target with Open (text files) and writes
  the executable with `Store bytes`.

## How the compiler is verified

- Compile the car example, the arithmetic questions, the
  registry program's non-serving part, and several seed
  compare-test programs. Run each produced executable and compare
  its output byte-for-byte against the seed and Python running
  the same program directly. They must match.
- The compiler's own test harness (stage2/check.sh) runs the
  same programs three ways — direct Python, direct seed,
  compiled executable — and requires all three outputs to match.
