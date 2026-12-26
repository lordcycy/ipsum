# The Seed Plan — Stage 0: Ipsum stands alone

## What the seed is

A minimal Ipsum interpreter written directly in assembly language
(x86-64, Linux), with no host language, no C library, just the
operating system's own calls. It reads an Ipsum program and runs
it. That is all it does. It is the foundation everything else
stands on.

## Why assembly

C and Rust were rejected: they add the metaphor back. Assembly is
the bottom. It talks directly to the machine, no other language in
between. The seed is the one place where Ipsum touches the machine
directly. After the seed, everything is written in Ipsum.

## What the seed must do

Read a program file, one line at a time, and run it. It keeps one
working list in memory.

A line is one of these, decided by its first character:

- `[` — a list literal. It becomes the working list.
- A capital letter — a directive. The first word is the command.
- A line ending in `?` — a question.
- A line ending in `=?` — an arithmetic or comparison question.
- A lowercase letter — a comment. It ends at a line ending in `!`.
- `Loop(` — a Loop line.
- `If ` — an If line.

The core commands the seed must run:

- Selecting: Keep, Remove, Find, First, Last, Get.
- Counting: Count.
- Ordering: Sort, Reverse.
- Combining: Add.
- Changing: Make (upper, lower), Replace.
- Showing: Show, Say.
- Logic: Not, And, Or, with the four values neither, false, true,
  both, ordered by knowledge. NOT swaps both with neither, and
  true with false. AND is the maximum knowledge, OR the minimum.
- Asking: Which, What, Where, How, Ymd, Year, Month, Day.
- Links: Link, Linked.
- Loop and If.
- Arithmetic: the `=?` questions, `1+7=?` gives 8, `8>6=?`
  gives true.
- Storing: Open, Store, Load.

Every value carries its history and its time link: the moment it
was made, so any element can be asked for its year, month, day,
or ymd.

## What the seed does NOT need

- Web serving: Listen, Accept, Write, Close, Serve. Those come
  later, built in Ipsum on top of the seed.
- String joining with a separator, splitting text. Later.
- The project system: Use, Test, Main. Later, built in Ipsum.
- Check. Later, built in Ipsum.
- Fancy error messages. The seed can say "I do not know" and stop.

The seed is minimal on purpose. It does the core and nothing else.
Everything else is built in Ipsum on top of it.

## How the seed is built

- Written in x86-64 assembly, with the GNU assembler and linker,
  which are already on the server.
- Uses Linux system calls directly: read (to read the program and
  files), write (to print), open and close (for files), exit.
  No C library.
- Data is stored as simple records in memory. The working list is
  an array of values. Each value is a small record: its words, its
  history, its time.
- The parser is simple: read a line, look at the first character
  to decide what kind of line it is, then act.
- Each command is a small assembly routine, one per command.

## How the seed is tested

The same test programs the Python interpreter passes. The seed
must produce the same output for the same program.

- First: `[car red 4, car red 2]`, then `Keep red`, then `Show`.
  The seed must print the red cars.
- Then arithmetic: `1+7=?` must print 8.
- Then the full registry program.
- The test is: run the same .ipsum file through the Python
  interpreter and through the seed, and compare the output. They
  must match.
- The 44 built-in checks become the seed's acceptance test.

## The stages after the seed

- Stage 1: rewrite the interpreter in Ipsum itself. It runs on
  the seed. Now Ipsum is written in Ipsum.
- Stage 2: write a compiler in Ipsum. It turns Ipsum programs
  into machine code directly, no assembly in between.
- Stage 3: self-hosting. The compiler compiles itself. From then
  on, Ipsum builds Ipsum, and the seed is only needed to start
  the chain.

## Target

Linux x86-64, the Hetzner server. That is where the registry
runs. A seed for another machine (his phone is ARM) is a separate
seed, later, if he wants it.

## Size and order

The seed is a few thousand lines of assembly. It is the biggest
single piece of hand-written code in the project, but it is
mechanical: a parser, a list, and one small routine per command.
It is built in pieces, testing each piece as it goes: first
reading and printing, then lists, then one command at a time.
