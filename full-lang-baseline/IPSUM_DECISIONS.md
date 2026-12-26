# Ipsum — settled decisions and open rulings

Updated Dec 8, 2026. Stage 1 is built and verified (see item 10):
the interpreter in Ipsum itself, running on the seed and on
Python, both behaving the same: 82 Python checks pass, 68/68 seed
compare tests pass, 71 programs run through Stage 1 four ways
with matching output, registry output byte-identical. The seed
is built and verified (see section 6): 9,433 lines of x86-64
assembly, syscalls only. The Dec 6 header below ("no seed, no
code, no build started") is superseded. Building beyond the seed
still starts only on Alethey's word, and the open rulings in
items 2, 8, 9 and 10 still need his ruling.
Earlier version: Dec 6, 2026 ~04:13 UTC, when the noun-and-verb
stack design was rejected by Alethey as too much of a throwback.
Status then: design and discussion only.

## Goal (his words)

Bridge the gap between humans and machines: machines and humans
able to understand one another. Verification is not the goal;
it serves the bridge.

## Settled

- Name: Ipsum, Latin for "itself".
- No variables, no names, no assignment. Nothing stands for a value
  it is not. A value is used directly, as itself.
- The language is directives + questions + transformations, no
  arrows. Start with a list, then direct it ("keep only the red
  ones") or ask it ("which red?"). Both work on the same data.
- First word is the command. Other words are checked against the
  list: found words are acted on, others ignored as filler.
- No fixed filler-word list. A fixed list is dangerous: if "a" were
  ignored and a list contained "A", "keep A" would keep nothing.
  Better to include a few extra items than to miss wanted ones.
- "keep red" is more machine-efficient than "keep only the red
  ones", but both beat Python: no variables, loops, or boilerplate.
- Commands do the looping for the user. "keep", "remove", "find",
  "count", "sort", "show" operate on the whole list; no loop
  variables, no loop syntax to write.
- Reuse: transformations saved in .t files (t for transformation),
  invoked by naming the file. But the language is so simple that
  rewriting ("keep red") is often easier than reuse.
- Four-valued logic, his system, called philautsophy, not
  philosophy. Truth values ordered by knowledge:
  neither < false < true < both. NOT swaps both/neither.
  OR is minimum and AND is maximum in that knowledge order.
  "Both" is more true than "true" (it tells you what it is and
  what it is not). False sits above zero (knowing something is
  false is positive knowledge; only neither is near zero).
  Priest's LP order (false < both < true) rejected as wrong even
  on its own terms, since purity of truth means completeness
  of grasp.
- Self-love is anchored in the language. Love loving love is
  self-constitutive (the act of loving, loving itself, constitutes
  the self; without that action you are not real). At the basis
  it is just action, so the language's foundation is action,
  not things.
- Provenance, settled earlier in the night and not revisited in
  the redesign: every value carries its own history, attached by
  the runtime, asked with `where?`. Cost estimated, not measured:
  1.5 to 3 times slower only on tight loops.
- He likes its modularity and granularity, and wants it to allow
  things not possible with current programming languages.
- A website in Ipsum compiles to a native Linux binary and runs
  on his server. A forum was the example he asked for.
- Rejected: Philautia (`I am x = 5` is the naming confusion he
  objected to). Rejected: writing it in C, and in Rust, because
  both add the metaphor back. Rejected: noun-and-verb stack
  (the Forth family), questions-only, transformations-only
  (with arrows).

## Open rulings (need his word)

1. Scope: ANSWERED Dec 7, 2026 ~06:10 EST. Ipsum handles a whole
   larger project, the fake-drugs registry website, as its first
   real program.
2. Provenance always-on, or a compiler flag? The research file
   disagrees with itself (one line says no off-switch, another
   says flag, default on). Needs his ruling, not a silent choice.
3. First real program after the language works: ANSWERED Dec 7,
   2026 ~05:44 EST. The fake-drugs registry, not the forum.
4. Arithmetic, comparison, repetition, grouping, joining, `if`:
   ANSWERED Dec 7, 2026 ~06:10 EST, his rulings:
   - Arithmetic and comparison keep traditional symbolic form, as
     questions: `1+7=?` returns 8. `8>6=?` returns true.
   - Repetition: `Loop(Add post 1)*N` loops a transformation N
     times. `Loop(Add post 1) until [condition] is
     [True/False/Both/Neither]` loops until the condition equals
     that value.
   - Grouping and joining are done with links. Every noun has an
     "address". The computer joins addresses with qualified links.
     Make a group named Montreal and link every dealer from
     Montreal to it, like a tag or category in WordPress. Link a
     noun to a dealer's "profile" and qualify that link as
     "location".
   - `if`: `If [condition] = [true(default), false, both,
     neither], [transformation, block file.t]`. If the condition
     equals the value (default true), run the transformation or
     the .t file block.
5. Comments, time, state, reuse with input, testing: ANSWERED
   Dec 7, 2026 ~06:36 EST, his rulings:
   - Comments: a line starting with a lowercase letter, ending
     with an exclamation mark. It can span lines; the comment
     ends at the first line ending in `!`. Commands start with
     a capital letter.
   - Time: everything is dated as it is made, with a time link.
     To get today, make any element and call its year, month and
     day, or ymd.
   - A signed-in user or database connection becomes a qualified
     link or a nexus. Yes, this works: link the request to the
     user as "signed in", link the program to the database as
     "connection".
   - Reuse with input: link to the function, qualify the link
     with your input, and it returns with a qualified link that
     contains the output as the qualifier.
   - Testing: `Check` states an expectation and reports pass or
     fail. A test file is an Ipsum program made of checks.
   - Errors: a failed command gives `neither`, handled with If.
     No separate error command.
6. Bootstrap and first test need re-checking against the new
   syntax. The old Stage 0 plan and `5 3 + say` test were
   stack syntax and no longer apply. ANSWERED Dec 7, 2026
   ~07:49 EST: the seed is BUILT and VERIFIED. 7,367 lines of
   x86-64 assembly, syscalls only, no libc, no host language.
   `seed/seed.s`, `seed/build.sh`, `seed/compare.sh`,
   `seed/README.md`, `seed/tests/` (58 test programs). 58/58
   compare tests pass against the Python interpreter, and the
   registry program's output is byte-identical between the seed
   and Python. Verified by M'iel directly, not just the builder's
   report. Known limits: non-terminating decimals print 15 digits
   (last digit can differ from Python, e.g. 10/3); project system
   (Use, Test, Main, Check) excluded by the seed plan, later
   layers in Ipsum; Listen/Serve are now real HTTP (Dec 8, 2026,
   section 8); Join of two lists and Change are stubs, matching Python.
   Join with a separator and Split by a separator DO work now
   (Dec 8, 2026, section 8).
9. Open questions from the seed build (Dec 7, 2026 ~07:49 EST):
   RULED Dec 7, 2026 ~23:51 EST, his decisions:
   - Project system (Use, Test, Main, Check) belongs in later
     layers, built in Ipsum, NOT in the seed. The seed stays
     minimal and stable.
   - The 15-digit limit on non-terminating decimals is acceptable
     until Stage 1. The seed's output can differ from Python in
     the last digit of numbers like 10/3 until then.
   - A failed command returns `neither` AND prints the message.
     The program can catch the failure with
     `If [result] = neither, [fallback]`, and the user still sees
     what went wrong. Both the Python interpreter and the seed
     must do this the same way. IMPLEMENTED and VERIFIED Dec 7,
     2026 ~23:56 EST: Python 47 checks pass; seed compare suite
     44 passed, 0 failed (38 original + 6 new failure-path
     tests); registry output byte-identical. The seed change also
     fixed a segfault on unknown commands (the dispatcher jumped
     to the unknown handler without popping two saved registers).
     One Loop parsing difference remains, noted but not fixed:
     `Loop(Add b)*x` with a non-number count is reported by
     Python but runs zero times silently in the seed. IMPLEMENTED in the seed Dec 7,
     2026 ~23:52 EST: `last_ans` holds the last answer as a value
     pointer; `set_last_answer_neither` makes a "neither" word
     value (history "failed") and stores it; called before the
     print at all 6 seed failure sites (unknown command,
     malformed link, malformed linked, malformed math question,
     malformed Loop, malformed If). The Python interpreter already
     did this. Verified: compare.sh 44/44 (6 new failure-path
     tests added), registry output byte-identical. Two
     pre-existing issues found while verifying: a segfault on
     unknown commands (dispatch jumped to cmd_unknown without
     popping two saved registers; fixed) and a Loop parsing
     difference (`Loop(Add b)*x` is reported by Python but runs
     zero times silently in the seed; NOT fixed, out of scope).
7. Big projects: ANSWERED Dec 7, 2026 ~06:50 EST. Built as a
   project manifest (`project.ipsum`), `Use` for modules,
   `Test` for test files, `Main` for the main program, run with
   `python3 ipsum.py --project <dir>`. A module's links are
   namespaced with the module name, so two modules can use the
   same noun without colliding. The registry is now a project:
   `dealers.t` module, `dealers-test.t` and `search-test.t`,
   `project.ipsum` manifest, `registry.ipsum` main. 7 checks pass
   across 2 test files, 44 built-in checks pass.
8. String work and web serving: STRING WORK ANSWERED Dec 8, 2026.
   Implemented in the Python reference interpreter and in the seed,
   both behaving the same. Python 68 checks pass; seed compare
   suite 58 passed, 0 failed (44 original + 14 new Join/Split
   tests); registry output byte-identical between the two, and
   unchanged from before. Forms chosen:
   - Join words with a separator: `Join words with [separator]`.
     The word `with` marks the new form; without it, Join still
     means joining two lists into one (not built, does nothing).
     The result is one text value: the working list becomes that
     single value, and Show and Say (with no words) print it as
     plain text, no brackets. Joining an empty list gives one empty
     text value.
   - Split text by a separator: `Split [text] by [separator]`.
     The word `by` marks the new form; without it, Split still
     splits the list into parts at a found word. The words before
     `by` only name the text; the text split is the working list's
     text (all items' texts, joined with one space). The result is
     a list of text pieces, empty pieces kept (Python split
     semantics). A separator that is absent gives the whole text as
     one piece. Splitting an empty list gives one empty piece.
   - Separators: `space` is one space, `comma` is comma + space,
     a quoted string is its own contents, any other word is used
     as itself. A missing or empty separator (empty quoted string)
     is a failure: neither AND the message, like any failed command.
   - Open rulings recorded Dec 8, 2026 (the registry did not answer
     these; simplest readings, for his ruling if he disagrees):
     a. Show and bare Say print ANY single text value plainly, not
        only a joined one: `[hello]` then Show prints `hello`, not
        `[hello]`. Find, Which, Linked, What? and Write still print
        the list with brackets.
     b. When `with` or `by` is the last word, with nothing after
        it, the line is read in the old form (`Split by` splits the
        list at the word `by`; `Join with` does nothing), rather
        than failing as a malformed new form. The old form is kept
        whole.
     c. A separator word that is neither `space`, `comma`, nor a
        quoted string is used as itself (e.g. `Join words with -`
        joins with `-`), rather than failing. The word `space` can
        therefore never be a literal separator except as `"space"`.
     d. A Split is capped at 8192 pieces in the seed (the working
        list's own limit); Python has no cap. Real programs never
        come near it.
   - Web serving: ANSWERED Dec 8, 2026. Real HTTP in both
     interpreters (Python reference + seed, syscalls only), both
     behaving the same. Python 73 checks pass (68 + 5 new Match
     checks); seed compare suite 59 passed, 0 failed (58 + 1 new
     Match test); registry output byte-identical, unchanged.
     Design:
     - `Listen [port]` opens a TCP port and listens (SO_REUSEADDR).
       The port is the first whole-number word after Listen.
     - `Accept` waits for one visitor, reads the request (request
       line, headers, body), and makes it the working list:
       `[METHOD, path, key value, ...]` — the method and the path
       first (the path carries no query string), then each
       query/form field as a `key value` item (a field with no
       value is a single word). Headers are read but not exposed.
       GET query strings and POST urlencoded form bodies are both
       parsed (`+` is a space, `%XX` is the byte). A bare Accept
       waits forever.
     - `Write` sends an HTTP response on the accepted connection:
       status line, `Content-Type: text/html; charset=utf-8`,
       `Content-Length`, `Connection: close`, then the body — the
       current list joined into text. It does NOT print to stdout.
       A bare Write sends 200.
     - `Close` closes the connection.
     - `Serve` loops: Accept, answer, Close, again. The answer is
       driven by routing, not hardcoded (see below). Serve prints
       `serving` once per call, like Listen prints `listening`.
     - Routing by links: `Link / to home.t as route` links a path
       to the transformation that answers it, qualified `route`.
       On each request Serve looks up the request path among the
       links qualified `route` and runs the linked .t file (with
       the existing Read command) to build the page. No route, or
       the route file missing, answers 404 with a fixed plain
       page: `<html><head><title>Not found</title></head><body>
       <h1>Not found</h1><p>The page was not found.</p></body>
       </html>`. Serve sets the status (200 matched, 404 not).
       Neither interpreter sends a Date header, so full responses
       match byte-for-byte, not just bodies.
     - `Match [word]`: the runtime-word filter — Find with a word
       that only exists at runtime (in the request). It keeps the
       items that share a word with the item containing [word]
       (the first found word after Match names the field, e.g.
       `Match q` uses the `q ozempic` field). No such field, or a
       field with no value words, gives an empty list (nothing
       matches, not a failure). No word at all is a failure:
       neither AND the message.
     - The registry is live: `registry/serve.ipsum` opens
       dealers.json, links `/` to home.t, `/search` to search.t,
       `/dealer` to dealer.t as `route`, listens on 8080, and
       serves with `Loop(Serve)*1000000`. Home lists all dealers
       with a search form; /search?q=[word] matches with Match
       (all dealers when no query); /dealer?name=[name] shows one
       dealer or a plain "not found" page. Pages are plain HTML
       built with Join. Verified by curl against both servers:
       all 9 page bodies byte-identical between Python and seed,
       headers identical too.
   - Open rulings recorded Dec 8, 2026 (simplest readings, for
     his ruling if he disagrees):
     e. Serve returns when no visitor arrives within one second,
        restoring the working list, so a batch program that calls
        Serve mid-program (like registry.ipsum) still runs to
        completion. A program that IS a server repeats Serve with
        Loop. A true never-returning Serve (or a stop command) is
        a future ruling.
     f. Each visitor starts from the same list: Serve snapshots
        the working list when it starts and restores it per
        request, so no page text or prior request items leak into
        the next request.
     g. Dealer links on the home page are a static list of the 4
        dealers (hardcoded names). Ipsum has no string
        interpolation yet, so per-dealer links cannot be built
        dynamically; the dealer list itself IS dynamic (Join over
        the dealers), only the links are static.
     h. Match is the dynamic-word form of Find. The task said to
        use Find on the dealer list for search; Match is what
        makes that possible when the search word comes from the
        visitor, not the program text.
10. Stage 1 — the interpreter in Ipsum itself: BUILT and VERIFIED
    Dec 8, 2026. `stage1/stage1.ipsum` + `stage1/step.t`, running
    on the seed and on Python. Verification: `stage1/check.sh`
    runs 71 programs four ways (direct Python, direct seed,
    Stage 1 on Python, Stage 1 on seed) with byte-identical
    output — the car example, the arithmetic questions, the
    registry's non-serving part, and all 68 seed tests. Python
    82 checks pass; seed compare suite 68 passed, 0 failed;
    registry output byte-identical.
    Design decisions (recorded Dec 8, 2026):
    - Open reads text files. A file is JSON only when it parses
      as ONE JSON value that is a list or object AND uses up the
      whole file; otherwise it is read as a list of its lines,
      one line per item. A file holding only `"hello"` or only
      `42` is one text line. Implemented identically in Python
      and in the seed (assembly), with tests in both.
    - Two lists: the target's list is held as ONE nested list
      value at the front of Stage 1's working list, then the
      remaining target lines as text items. The new command Run
      ("Run the next line on the target list") swaps the target
      in, runs the line through the host interpreter's line
      runner, and puts the new target back at the front. A Run
      inside a target program runs on the target list, the same
      in both interpreters.
    - The loop driver is `Loop(Read step.t) until count is 1`,
      with `Add stage one done!` first — a sentinel comment line
      so the count reaches 1 exactly when the last real line is
      consumed, and so a dangling multi-line comment is ended.
    - Serve inside Stage 1 is out of scope for this step; the
      registry's serving lines are not run through Stage 1.
    Open rulings recorded Dec 8, 2026 (simplest readings, for
    his ruling if he disagrees):
    a. The dispatch is NOT a pure-Ipsum If-chain over command
       names. That cannot work: there is no way to take the
       first item off a list (commands that remove items select
       by content), no way to run a command named by a value at
       runtime, and no way to join two lists. Run is the one new
       primitive, and the dispatch stays in the host
       interpreter's line runner. The question for him: is Run
       wanted as a command in the language, or should a future
       step build per-command dynamic forms so an If-chain
       dispatch becomes possible?
    b. A file holding only a JSON string or number is read as
       one text line. The old seed behaviour (which differed
       from Python and was documented as doing so) is gone;
       both now read it as text.
    Fixes found while building Stage 1 (Dec 8, 2026), all in
    the seed, matching Python (which already did these right):
    - A JSON number crashed the seed (`json_parse_number` used
      the start position as a text pointer, reading address 0).
      Fixed; no test had parsed a bare JSON number before.
    - A Loop or If line run inside another Loop or If corrupted
      the outer one: the seed kept the parsed Loop state
      (`loop_inner`, `loop_cond`, `if_value`) in shared globals,
      so the inner line overwrote the outer loop's inner line
      and expected value. The outer loop then ran the wrong line
      a thousand times, or stopped early. Fixed: Loop and If
      keep their parsed state on the stack, per call. Three new
      tests (66 nested Loop, 67 If inside a Loop-until, 68 Loop
      as an If transformation) cover it; nested Loop/If had
      never been tested before.
    - Run kept its saved lines and line text in shared globals,
      so a Run inside a Run lost the outer Run's remaining
      lines. Fixed: each Run saves its rest and its line text
      on the heap and on the stack, one copy per Run. Tests 61
      and 63 (a Run inside a target program) now pass through
      Stage 1 as well as directly.

11. Stage 2 — the compiler in Ipsum: DESIGN DONE Dec 8, 2026.
    `stage2/DESIGN.md` records the design. The output is a native
    x86-64 ELF, always exactly 1 MB, padded with zeros, so every
    header field is a compile-time constant and the header is
    never patched. One RWX segment at 0x400000, entry at the
    first code byte. Each target line becomes machine code: a
    short call sequence into a fixed runtime (one routine per
    command), with the target's strings as data. Dispatch uses an
    If-chain over the first word, which works for the compiler
    (it emits code, it does not run the line). The runtime bytes
    are data in the compiler, produced once from a small assembly
    source by a script, so the compiler never invokes an
    assembler at compile time. The compiler runs on the seed and
    on Python, reads the target with Open, writes with
    `Store bytes`.
    Five small capabilities were needed for the compiler, all
    general data operations, decided Dec 8, 2026 (not open
    rulings): `Store bytes [file]` (raw bytes, mode 0755),
    `Take answer` (append the last answer to the list), `Sum`
    (the list becomes its sum), `Bytes` (each number becomes its
    4 little-endian bytes), `Length` (each item becomes its
    length; a nested list counts its items). All five are built
    identically in the Python interpreter and the seed, with
    tests in both: Python 91 checks pass, seed compare suite 75
    passed, 0 failed (68 original + 7 new), registry output
    byte-identical. The seed's Count and arithmetic questions now
    also set the last answer (they did not before), so Take
    answer works after them. Known limits: Sum ignores
    non-integers (Python sums floats, the seed ignores them);
    float last answers use the seed's printed form, which can
    differ from Python's in the last digit (the known float
    limit).

12. Three more small capabilities for the compiler, all general
    data operations, decided Dec 8, 2026 (not open rulings):
    `Take first` (the list becomes [first item], the rest becomes
    the last answer as a list), `Take rest` (the list becomes the
    rest, the first item becomes the last answer), and `Codes`
    (each text item becomes its characters' byte values, as
    numbers, in order). They are how a program takes a list apart
    one item at a time and how a string becomes data. All three
    are built identically in the Python interpreter and the seed,
    with tests in both: Python 95 checks pass, seed compare suite
    78 passed, 0 failed (75 + 3 new), registry output
    byte-identical. Building them exposed and fixed a latent seed
    bug (Dec 8, 2026): `alloc` uses rcx as a scratch register, so
    any caller that keeps a count in rcx across an alloc call
    runs away. Two places did: Split's piece-copy and Run's
    rest-save. Both now save rcx across alloc. The other alloc
    call sites were audited and are safe (they reload rcx, use a
    different register, or reinitialize it). A second bug found
    the same day in the new Codes routine: it saved rax (the text
    length) across int_value, which returns its value in rax, so
    the length overwrote the value pointer. The length now lives
    in r12.

13. Crash fixes from fuzzing, decided Dec 8, 2026 (not open
    rulings; implementation details, picked while fixing what
    the fuzzer found). A visitor-reachable field or path piece
    is capped at 4095 bytes (the seed's buffers are 4096); a
    longer one is cut short, never overflows. A visitor gets
    ten seconds from accept to finish a request, then the
    connection is closed and the server goes on; Python got
    the same ten-second deadline. Each Serve request is
    answered from a fresh heap (the heap is wound back to its
    mark before each visitor), so the server no longer runs
    out of memory after a few hundred pages. A JSON array or
    object keeps at most 1024 items (more are read but not
    kept); JSON nesting is capped at 256 deep (deeper is read
    as plain text); a single JSON string is capped at 1 MB.
    A lone `"` line is one empty word. A JSON object is read
    as its entries, one "key value" word per entry, matching
    Python. The `alloc` register rule (item 12) is settled at
    the `alloc` level instead of at each call site: `alloc`
    saves and restores rcx, so every caller is safe, present
    and future; the Split and Run call-site saves from item 12
    are redundant once `alloc` preserves rcx, and harmless
    either way. Known limit, left as is: a JSON file with very
    many nested arrays (about 2000 small ones) still runs the
    16 MB heap out, because each nested array takes its own
    8 KB items array; the seed stops cleanly with "I ran out
    of memory" (exit 1). Fixing that needs a rework of how
    arrays are stored, not a bounds check. Verified on a
    snapshot copy (`seed-fix/`): compare suite 81 passed, 0
    failed (75 + 6 new tests for the fixes); Python 95 checks
    pass; registry project 7 passed, 0 failed; registry output
    byte-identical between seed and Python; HTTP fuzzer 0
    findings; offline fuzzer 4 findings left, all known and
    out of scope (two hangs that hang both interpreters, two
    clean out-of-memory exits on very many nested arrays).
    The `alloc`-level rcx save is now merged into the live
    `seed/seed.s` (Dec 8, 2026) and verified there: compare
    suite 84 passed, 0 failed; HTTP fuzzer 0 findings; live
    attacks all survive. The Split and Run call-site saves from
    item 12 are redundant on top of it but harmless; they stay.

14. Two file operations for building a file piece by piece,
    decided Dec 8, 2026 (not open rulings): `Store bytes append
    [file]` adds the list's bytes to the end of the file instead
    of replacing it, and `Copy [source] to [destination]` appends
    the source file's bytes to the destination, byte-level, so it
    works for binary files and files too big to hold as a list.
    Both are general file operations the compiler uses to assemble
    its output (header, then runtime, then data, code, padding).
    Built identically in Python and the seed, with tests in both:
    Python 100 checks pass, seed compare suite 86 passed, 0
    failed (84 + 2 new), registry output byte-identical.

15. Stage 2 — Loop-until form and comment skipping in the
    compiler, decided Dec 8, 2026 (not open rulings).
    Implementation choices, picked while building:
    - Loop-until dispatch: emit-loop.t splits the suffix by ")"
      as before, then checks whether the word "until" is among
      the suffix's space-separated words (`If until, ...`) for
      the until form, and whether the first suffix word starts
      with byte 42 (`*`) for the count form. A first-byte check
      for 117 ('u') would NOT work as written: the suffix starts
      with a space after ")", so its first byte is 32. The word
      check is spacing-proof. The *N body moved verbatim into
      emit-loop-star.t; its emitted bytes are unchanged.
    - Until layout is do-while: loop start, inner code, check,
      conditional jump back. The check runs after the inner code,
      so the inner line runs at least once.
    - Count condition: mov rax, CUR_COUNT_ADDR (consts.json
      index 5), mov rax, [rax], cmp rax, N (imm8), jne back.
    - Word condition: the word's text is laid out as data after
      a jump over it (the emit-list.t pattern), word_in_list is
      called on it (rdi text, rsi length, rax 1/0), test rax,
      rax, then je back for target "true" (jump while not
      found) or jne back for "false" (jump while found).
      word_in_list was in the runtime but had no call template:
      added to gen-emitters.py's routines list (the only
      gen-emitters.py change) and re-ran it; all other generated
      .json files came out byte-identical, only
      call-word_in_list.json is new.
    - "count" is recognised by an exact byte chain
      (emit-until-c1.t..c5.t, bytes 99, 111, 117, 110, 116, after
      a length check of 5), not by a sum, so no other word can
      collide with it.
    - Comments in the compiler: step.t reads step-comment.t
      before dispatching. A line starting with a lowercase letter
      (bytes 97-122, checked with 26 Ifs, the emit-dispatch.t
      pattern) is a comment start or a question: last byte '?'
      (63) is a question and compiles normally; '!' (33) is a
      one-line comment and is skipped; anything else starts a
      multi-line comment, skipped, with the state kept in
      comment.json ([1] while open, [0] otherwise) across step.t
      invocations. While open, every line is skipped until one
      ending in '!' clears it. A line ending in '?' inside a
      comment does not end it. The skip decision is carried in
      skipflag.json; compiler.ipsum initialises comment.json to
      [0] before the Loop. The sentinel line is never compiled
      (the loop stops when only it is left), so it is unaffected.
    Verified Dec 8, 2026, each program four ways (direct Python,
    direct seed, Python-compiled, seed-compiled, all matching):
    Loop(Add b) until count is 3 gives [a, [b], [b]] (Add nests
    its word, as in the *N form); Loop(Add red) until red is true
    gives [a, [red]]; Loop(Remove red) until red is false gives
    []; Loop(Add b)*2 still gives [a, [b], [b]] (no regression);
    a target with a one-line comment, a two-line multi-line
    comment, and a lowercase question ("which a?") gives [a]
    then [a, b]; also verified: a comment as the first line, a
    '?' line inside a multi-line comment (still skipped), and a
    dangling multi-line comment at the end (the lines after it
    are skipped). NOTE: verification ran in an isolated copy of
    stage2/ (/tmp/loop-test), because a sibling agent was
    concurrently building the If emitter in the shared stage2/
    and running the compiler there; the shared state files
    (lines.json, pos.json, out.elf, target.ipsum) are shared
    between the two, so a compile run in the shared directory
    while the sibling compiles there can interleave and corrupt
    the result (seen once: a segfaulting binary and a stale
    target's output). The shared target.ipsum was left as the
    sibling's If test, not restored.
    Known limits of the until form (recorded, not open rulings):
    - Already true at entry: the interpreters run the inner line
      zero times, the compiled form runs it once (do-while).
      Verified: [red] + Loop(Add x) until red is true gives
      `red` directly and [red, [x]] compiled.
    - No 1000-iteration cap: a condition that never turns true
      loops forever in the compiled program (the interpreters
      stop after 1000). Only use conditions the inner line can
      make true.
    - A logic word as the condition (true, false, both, neither)
      is treated like any other word, as a list-membership check,
      not as itself the way the interpreters do.
    - Only "true" and "false" are supported as a word
      condition's target (capital "True" counts as true);
      anything else is treated as "false".
    - The until suffix is parsed assuming the normal
      single-spaced form ("until count is 3"); extra spaces
      inside it mis-parse. The condition word must be lowercase
      "count" for the count branch (a capital "Count" falls
      through to the word branch).

16. Per-program server limits, decided Dec 8, 2026 (not open
    rulings): one command, `Set [limit] to [number]`, chosen
    over a family of four commands because the four limits are
    one idea — how much of the server one visitor may use — and
    one command with a limit name says so. The word `to` marks
    the form, as `with` marks Join and `by` marks Split. The
    program sets limits before Serve; Serve enforces whatever
    is set. Defaults stay exactly as they are when the program
    sets nothing, and each run starts at the defaults.

    | Limit | Default | Ceiling | Smallest |
    |---|---|---|---|
    | `request size` (bytes) | 65536 | 65536 | 1 |
    | `connections waiting` (count) | 8 | 128 | 1 |
    | `field size` (bytes) | 4095 | 4095 | 1 |
    | `request time` (seconds) | 10 | 60 | 1 |

    Ceilings, and why: request size cannot exceed the request
    buffer (65536 bytes) and field size cannot exceed its
    buffer (4095 bytes of a 4096-byte buffer) — a bigger limit
    could not be held, so for those two Set can only tighten.
    Connections waiting is capped at 128, the usual
    listen-backlog default: the server holds one visitor at a
    time, so a longer queue only lets more visitors wait.
    Request time is capped at 60 seconds: six times the
    default, enough for the slowest real request, and a
    dribble still stalls the server for at most a minute. No
    limit can be set to zero or unlimited; the protections
    cannot be switched off, so the smallest value for every
    limit is 1. Connections waiting is read when Listen runs:
    set it before Listen, or Listen again. A zero, negative,
    non-number, missing, or above-ceiling value, or an unknown
    limit name, fails with neither plus a message, per the
    error rule, and leaves the current limit unchanged.

## First step, when he says start

AUTHORIZED Dec 7, 2026 ~05:44 EST: "First get started on Ipsum. I want it built on Ipsum so it's nearly unhackable." Scope ruling answered by the same message: Ipsum handles a whole larger project, the fake-drugs registry website, as its first real program (not the forum). Complex logic ruling (same message): commands do the complex logic. Make a registry of all possible things we can do with data, and boil them down to specific commands that do them. That is the design direction for the command registry in COMMANDS.md.

Build order: (1) command registry + reference interpreter, so real Ipsum programs run and the design is validated; (2) the registry program written in Ipsum; (3) the assembly seed (Stage 0) so Ipsum stands alone with no host language.

## Stage 2 (decided items, Dec 8, 2026)

Compiler in Ipsum (stage2/), turns a program into a native
x86-64 Linux ELF, no assembly in between. Verified Dec 8, 2026:
stage2/check.sh 15 passed, 0 failed (each test run four ways:
direct Python, direct seed, executable from the Python
compiler, executable from the seed compiler; outputs, exit
codes, and the two ELFs all byte-identical).

Decided items (not open rulings):
- ELF layout: fixed 1 MB file, one RWX PT_LOAD at 0x400000,
  entry CODE_START. Runtime bytes come from runtime.s (the seed
  with the driver and web code removed), assembled once with
  `as` and turned into byte lists by gen-emitters.py. The
  compiler never invokes an assembler.
- Interleaved layout: each line's code, then a jump over its
  data, then the data. No separate data section. The compiler
  tracks the code position in pos.json.
- List literals compile by calling the runtime's
  parse_list_line on the literal text laid out as data. Questions
  call ask / ask_math on the question text. Directives use
  rt_setup_words plus the specific cmd_*_fn. Loop and If are
  machine-code control flow, not run_loop / run_if.
- The compiler reads target.ipsum and writes out.elf, both
  relative to stage2/ (the seed resolves paths relative to
  prog_dir; absolute paths do not work in the seed).
- No zero padding: the kernel zero-fills up to p_memsz, so a
  shorter file still runs. The old finish.t padding loop is not
  used (it cost the seed its whole heap for nothing).
- Heap raised to 512 MB (seed.s HEAP_SIZE, gen-emitters.py):
  the compiler running under the seed ran out of memory at
  256 MB on a 10-line directive target (cumulative bump
  allocation, never freed). After the raise, seed compare
  86/86 and Python 100/100 still pass.
- If is compiled with a temp-file two-pass: the transformation
  is compiled first into a fresh out.elf at its final address
  (trans_start = pos + check_size), its length measured, the
  bytes saved to ifbody.bin, the main out.elf restored, then
  the check plus a forward conditional jump (rel32 = body
  length) plus the body bytes are emitted. The output file is
  redirected by Copy + truncate (Store bytes with []), so no
  emitter had to change. Nested If (an If inside an If
  transformation) is not supported: the temp files are shared.
  A .t-file transformation is not supported yet (directive
  lines only); the seed tests all use directives. A malformed
  If (no comma) emits code that prints
  "I do not understand the if: <line>" at runtime, matching
  the interpreters.
- If condition kinds: "count" (count check via cur_count,
  consts.json item 5), a logic word (compared to the value by
  first byte + length at compile time; equal runs the body,
  unequal emits nothing), any other word (word_in_list check;
  value "true" jumps when absent, "false" when present). The
  dispatch cannot use "If true" / "If count" to test the
  condition word: a logic word's value is always itself, and
  "count" as a condition means the list length. So "count" is
  found with Find (which is why Find now sets the last answer
  in the seed, see below), and logic words are found by first
  byte + length (true 116/4, false 102/5, both 98/4,
  neither 110/7). Condition words are matched lowercase; a
  capital "Count" falls through to the word branch.
- Loop until uses a do-while layout (check after the inner
  code), so it runs the inner line once even when the
  condition is already true at entry (the interpreters run
  zero times then). No 1000-iteration cap in the compiled
  form. See the subagent's note in this file for the rest of
  the until limits (logic-word condition treated as a
  membership check; only "true"/"false" targets for a word
  condition; single-spaced suffix assumed).
- Comments are skipped by the compiler (step-comment.t):
  a lowercase-start line ending in '?' is a question, ending
  in '!' a one-line comment, otherwise a multi-line comment
  start; comment state is kept in comment.json across lines.
- Seed bugs fixed while building the compiler (both match
  Python now; compare.sh 86/86, Python 100/100):
  (a) json_write_value wrote every number as a quoted JSON
      string, and json_parse_number gave numbers history
      'stored' instead of 'number', so a Stored list of
      numbers came back as strings and Bytes emitted wrong
      bytes. The writer now writes a number Value (history
      "number") bare, and the JSON parser gives numbers
      history "number". (b) cmd_bytes_fn clobbered its own
      item index: rcx held the item index and was reused as
      the byte-position shift count, so after the first item
      rcx was 3, inc made it 4, and the loop exited. The
      index now lives in r12 across the inner loop. Only the
      first item's bytes were emitted before the fix.
      (c) cmd_find_fn did not set the last answer (Python
      does). It now collects the matches into a fresh array,
      builds a list value, and stores it in last_ans, then
      prints. With no found word it just shows [] and leaves
      the last answer alone, like Python. First version of
      this fix passed the size to alloc in rax; alloc takes
      its size in rdi, so it ran out of memory. Fixed to rdi.
- Known limits kept: non-terminating decimals print 15 digits
  (Python prints 16; 10/3 differs in the last digit). The
  arithmetic check test uses 10/2 instead of 10/3 for that
  reason. Web serving (Listen/Serve/Accept/Write/Close) is out
  of scope for a compiled program. The project system (Use,
  Test, Main, Check) is out of scope. Shuffle order differs
  by nature. The compiler prints stray numbers on stdout
  (Count outputs and sub.t's Run); that is compiler noise,
  not the compiled program's output.

## Stage 3: self-hosting (Dec 8, 2026)

- DECIDED: Read inlining uses a stack, not a single save file.
  `readstack.json` holds one saved lines list per entry (newest
  last); push is Gather + Take rest + Take answer, pop is
  Reverse + Take first + Flatten. `What?` must NOT be used for
  the push: the seed's `What?` prints without setting
  last_answer, and Python's sets it to the live list itself
  (self-reference / RecursionError).
- DECIDED: every `.t`-file If transformation is a subroutine
  CALL, not inlined. Inlining caused exponential output blowup
  (~90x90 dispatch chains). All subroutine addresses live in
  ONE registry, `subaddrs.json`, as texts `"name addr"`,
  looked up by a computed Find line Run on the gathered
  registry. The address is recorded BEFORE compiling the
  file's lines, which breaks the cycle. Definitions nest, so
  definition temps are per-depth (`submain<N>.elf`,
  `subtemp<N>.bin`, `subpos<N>.json`, `substart<N>.json`,
  `save-if*<N>.json`), 20 levels.
- DECIDED: `emit-dispatch.t` is a subroutine like every other
  `.t` file (the earlier plan to special-case only it was
  dropped); `Read` of it emits a CALL once its address is
  recorded, identified by length 15, byte[5]=100, byte[6]=105.
- DECIDED: nine new emitters (Take, Bytes, Codes, Length,
  Reverse, Copy, Flatten, Run, Gather) plus `cmd_run_fn` in
  `rt-helpers.s` (minimal `rt_run_one_line`: arithmetic `=?`,
  plain `?`, `Open`, `Find`) and `cmd_copy_fn`/`cmd_run_fn`
  in `gen-emitters.py`. Runtime rebuilt: R 157332,
  CODE_START 0x42670c.
- DECIDED: `Find` does not set last_answer when the word is
  absent (both interpreters and the runtime). Callers must
  reset last_answer to `[]` first (`[0]` + `Take first`), and
  the reset must happen AFTER building a Run list and right
  before the Run (the Run list is saved to `runlist.json`,
  reset, reloaded, then Run), or the stale line text counts
  as found. `emit-if-good.t` got the same reset before its
  `Find count` dispatch (a word If was miscompiled as a count
  If, and `Bytes` on `"true"` wrote 0 bytes while pos still
  advanced, drifting addresses by 4 per occurrence).
- DECIDED: `emit-sum.t` was missing and is now present. Its
  own pos update cannot use `Sum` (that would call itself);
  it adds 12 with an arithmetic question via `Run`, like
  `sub.t` does for subtraction.
- DECIDED: the seed path for Stage 3 is a known limitation,
  not a blocker. The seed interpreter cannot compile the
  compiler in this VM: it runs out of memory after 39 of 140
  subroutines (about 294 KB of the 1,003,873-byte output). It
  interprets line by line and accumulates far more heap values
  than the native compiler does for the same work (roughly
  20 GB needed). The Python path and the native chain are the
  verified bootstrap.
- DECIDED (fixed Dec 8, 2026): the native compiler segfault
  (Blocker 1) was a shared `loopstart.json` clobbered by
  nested Loop compilations. `emit-sub-N.t` now saves and
  restores the Loop state (`loopstart`, `loopn`, `condword`,
  `targetword`) per level alongside the If state.
- DECIDED (fixed Dec 8, 2026): heap exhaustion (Blocker 2).
  `open_json_file` in the seed used one static 1 MB buffer
  (`open_json_buf`) instead of a fresh heap block per `Open`.
  The heap is mapped with `mmap` at run time (6 GB,
  `HEAP_SIZE` 6442450944) instead of living in `.bss`, in
  both `seed.s` and the compiler's `init.json`
  (`gen-emitters.py`, whose hardcoded `HEAP_SIZE` 536870912
  was fixed to match). A multi-GB `.bss` breaks the build
  (RIP-relative relocations are +-2 GB). After rebuilding the
  runtime, re-run `python3 gen-emitters.py` or `init.json`
  goes stale (its hardcoded `.bss` addresses move).
- DECIDED (fixed Dec 8, 2026): the startup code is 218 bytes
  (mmap setup), not 155. `compiler.ipsum` starts `pos.json`
  at 218. The old 155 made every data address 63 bytes too
  low, so the words table pointed into the list literal's
  text and the compiled program segfaulted in
  `rt_setup_words`.
- DECIDED (fixed Dec 8, 2026): the compiled Loop-until is a
  while loop, not do-while (Blocker 3). The old do-while ran
  the inner line once when the condition was already true at
  entry, which broke self-hosting (the words-setup loop over
  an empty rest list emitted a bogus table entry). The inner
  line is now compiled to a temp first, through
  `emit-if-body.t`, so its length is known before the forward
  jump is emitted (the jump's displacement is just the body
  length). The body-compilation level files
  (`emit-if-body-N.t`, generated by `gen-ifbody-levels.py`)
  save and restore the Loop state per depth, so a body
  compiled inside a Loop does not clobber the outer Loop's
  numbers. `compiler.ipsum` initialises `loopstart.json`,
  `loopn.json`, `condword.json`, `targetword.json` so they
  exist before the first save. The compiled form now matches
  the interpreters (zero runs when already true); the old
  do-while limitation is gone.
- DECIDED (verified Dec 8, 2026): Stage 3 closes. Gen1
  (Python path) is 1,003,873 bytes; gen2 (native path) is
  byte-identical to gen1; gen2 compiles the car example to
  `[[car, red, 4], [car, red, 2]]`. See `stage3/README.md`
  for the exact commands.
