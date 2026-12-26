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
     day, or ymd. The date is the LOCAL date: the seed reads
     /etc/localtime (TZif) and applies the offset, the way the
     Python interpreter dates a value with datetime.now(). Both
     follow the system timezone, including daylight saving, so
     they agree. (Dec 9, 2026: the seed used UTC before this;
     Alethey ruled it takes local time as well.)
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

17. HTTP client — Fetch and Post, decided Dec 8, 2026 (not open
    rulings). The seed could serve but not fetch; now both
    interpreters fetch, behaving the same. Python 155 checks pass
    (143 + 12 new); seed compare suite 105 passed, 0 failed (91
    baseline + 6 new Fetch/Post tests, 97-102, + 8 Hash tests
    landed by another coordinator while this was built); registry
    output byte-identical; stage2/check.sh 18 passed. Live: both
    interpreters Fetch a real page and Post to a local server,
    outputs byte-identical. A public plain-HTTP fetch (example.com)
    was NOT reachable: the sandbox blocks direct TCP to the
    outside, so the network, not the code, stopped it (Python
    says "I cannot reach example.com"; the seed, with no DNS
    resolver, says "I do not know the host: example.com").
    Forms chosen:
    - `Fetch [url]` GETs the URL. `Post [url] with [body]` POSTs.
      The word `with` marks the Post form, as `with` marks Join
      and `by` marks Split. The body is the words after `with`,
      joined with single spaces; a quoted body sends the text
      inside the quotes. No `with`, or `with` last, sends an empty
      body. The body is sent as it is, plain text
      (`Content-Type: text/plain; charset=utf-8`).
    - The URL is `http://host[:port]/path`, port 80 and path `/`
      when not said. Plain HTTP only; an `https://` URL fails
      (TLS comes later).
    - The answer becomes the working list, one line per item,
      exactly like Open on a text file (split on newline, trailing
      empty piece dropped, trailing carriage return dropped).
      Headers are read but not exposed. No JSON parsing on fetch:
      a JSON body comes back as its lines; Store it and Open it
      to get JSON data. Redirects are not followed (a 301/302 is
      a non-200 failure). Chunked responses are read as raw text,
      chunk-size lines included — a known limit.
    - Caps reuse the server limits: the `request size` limit
      (default 65536) caps the whole answer, headers + body; the
      `request time` limit (default 10 s) caps the whole fetch,
      connect plus answer. Set tightens them the same way.
    - Failures give neither AND the message, list unchanged:
      no URL or a URL not starting with `http://`
      ("I do not understand the fetch: Fetch <line>"); an
      `https://` URL ("I do not fetch https: <url>"); unreachable
      host ("I cannot reach <host>"); timeout ("I waited too long
      for the answer"); over the cap ("The answer is too big");
      non-200 ("The answer was not 200: <code>"); no status line
      ("I do not understand the answer"). Post mirrors these
      with "post" in the first two messages.
    - The seed has no DNS resolver (no libc, syscalls only), so
      there only a literal IPv4 address or `localhost` resolves;
      any other name fails with "I do not know the host: <name>".
      Python resolves names with the system resolver. A DNS
      failure in Python is "I cannot reach <host>".
    - The client code lives in new, clearly-marked sections of
      seed.s and ipsum.py and does not touch the server path
      (Listen, Accept, Serve, Write, Close), except that it reads
      the same Set limits.
    - Compare tests need a server while they run: compare.sh
      starts tests/http-server.py (a tiny fixture server on
      127.0.0.1:18123: GET /page.txt, /big.txt, /slow, /missing;
      POST /echo) before the tests and kills it after.
    - Registry project state, Dec 8, 2026: 27 passed, 1 failed.
      The failure is NOT this piece: the pages worker rewrote
      registry/dealer.t at 03:31 during this build, and the new
      dealer.t runs `Match phone` on the bare request list instead
      of loading the dealer data first, so the dealer page takes
      the "not found" branch and `Check clean: is true` fails.
      Both interpreters agree byte-for-byte on that page. The
      registry data files (dealers.json, reports.json) had been
      emptied to `[]` by another coordinator's run at 03:08,
      before this build; they were restored from the fuzzer's
      copies (4 dealers, 7 reports, matching dealers-new.json
      and the test counts), which took the project from 8 passed
      to 27 passed. The dealer.t conflict is the pages worker's
      in-flight work to resolve, not this piece's.

18. SHA-256 (`Hash`), decided Dec 8, 2026 (not open rulings): one
    command, `Hash`, the SHA-256 of the working list's bytes. A
    number item 0-255 is one byte; a text item contributes its
    bytes. The result is the 32-byte digest as a list of 32 numbers
    (0-255), and the last answer too. A number outside 0-255, or an
    item that is neither a number nor text (a nested list, a
    non-whole number), fails with neither plus a message, per the
    error rule, and leaves the list unchanged. A quoted "97" is
    text, so it hashes as the bytes 9, 7; a number 97 hashes as the
    single byte 97. Implemented by hand in both interpreters, with
    the standard constants and padding; the Python side does not
    call hashlib for the implementation (the test suite cross-checks
    against it). The four standard vectors pass byte-identical in
    both: empty, "abc", the 56-byte vector, and a million 'a's (the
    million is fed through Open of a JSON file, since a list holds
    at most 8192 items and Join and Replace cap a text well below
    a million characters).

19. Base64url (`Encode base64url`, `Decode base64url`), decided
    Dec 8, 2026 (not open rulings): two commands, the second piece
    of the crypto work (SHA-256 is item 18). `Encode base64url`
    encodes the working list's bytes as one base64url text value,
    no padding (WebAuthn/RFC 7515 style): a number item 0-255 is
    one byte, a text item contributes its bytes. `Decode base64url`
    decodes a base64url text value into bytes as a list of numbers
    (0-255). The alphabet is A-Z a-z 0-9 `-` `_` (`-` is 62, `_`
    is 63). Both are implemented by hand in both interpreters; the
    Python side does not call the base64 library for the
    implementation (the test suite cross-checks against it).
    - The Decode input is the working list's text: all items'
      texts joined, with nothing between them (a single text item
      is the usual case). Trailing `=` padding is accepted or not;
      missing padding is filled in. A character outside the
      alphabet, or a length that cannot decode (one character left
      over in the last group), fails with neither plus a message,
      per the error rule, and leaves the list unchanged. An Encode
      number outside 0-255, or an item that is neither a number
      nor text (a nested list, a non-whole number), fails the same
      way, with the same byte checks as Hash.
    - Known limit, same precedent as Split (item 8d): a Decode
      whose output would hold more than 8192 bytes fails in the
      seed (the working list's own limit); Python has no cap.
    - Verified Dec 8, 2026: Python 193 checks pass (155 + 38 new
      base64url checks, including library cross-checks on text and
      on all 256 byte values); seed compare suite 108 passed, 0
      failed (105 + 3 new tests: 103 encode vectors, 104 decode
      vectors, 105 round-trips and failures); all vectors
      byte-identical in both: "", "f", "fo", "foo", "foob",
      "fooba", "foobar", [251, 255] <-> "-_8", padded "Zg==",
      round-trips for text and binary, and invalid "Zg!" and "Z"
      failing with neither plus a message.

20. Random bytes (`Random [number]`), decided Dec 8, 2026 (not
    open rulings): one command, the third piece of the crypto work
    (SHA-256 is item 18, base64url is item 19). `Random 32` gives
    32 random bytes as a list of numbers (0-255), for a WebAuthn
    challenge. The number is the first whole-number word after
    Random. Real cryptographic randomness in both interpreters:
    the seed uses the getrandom syscall (x86-64 syscall 318),
    looped until the full count is read (a short read is retried,
    never accepted as enough; EINTR is retried too); Python uses
    os.urandom (never the random module, time, or a counter). The
    result is the list of byte numbers, and the last answer too.
    Zero, negative, non-number, missing, or over 1024 is a
    failure: neither AND the message, and the list is unchanged.
    The cap is 1024 bytes: a challenge needs 32, and nothing in
    this language needs more than a kilobyte of random at once.
    Both agree on what counts as a whole number (an optional sign,
    then digits only); a number with more than four digits past
    the leading zeros fails as over the cap in both, so the seed's
    atoi wrapping on a huge number cannot disagree with Python's
    big integers.
    - Verified Dec 8, 2026: Python 217 checks pass (193 + 24 new
      Random checks); seed compare suite 110 passed, 0 failed
      (108 + 2 new tests: 106 count, 107 failures). Randomness is
      verified by properties, not vectors: `Random 32` gives
      exactly 32 bytes, each 0-255; `Random 1` gives 1 byte;
      `Random 1024` gives 1024 bytes (the cap); two runs differ,
      in one program and across two processes; a 32-byte sample is
      not all one value. The failure messages match byte-for-byte
      in both: `Random 0`, `Random -5`, `Random` with no number,
      `Random 1025`, and `Random five` all give neither plus a
      message and leave the list unchanged.
    - Known limit: the compare harness cannot express a difference
      check (two random runs differ), a range check, or a
      not-all-one-value check, since the seed has no Check command
      and random output cannot match byte-for-byte; those
      properties live in the Python suite. The compare tests check
      what is deterministic in both: the counts (32, 1, 1024) via
      Count, and the failure paths byte-for-byte.

21. CBOR decode (`Decode cbor`), decided Dec 8, 2026 (not open
    rulings): one command, the fourth piece of the crypto work
    (SHA-256 is item 18, base64url is item 19, Random is item
    20). `Decode cbor` decodes the working list's bytes as one
    CBOR value (RFC 7049, the WebAuthn subset). A byte string
    becomes a list of byte numbers, a text string a text value,
    an array a list, a map a list of [key, value] pairs in
    order, true/false the logic values, null neither. The
    result is the decoded value (a list result becomes the
    working list itself), and the last answer too. A non-number
    item, or a number outside 0-255, is a failure, as is any
    input outside the subset, truncated input, or trailing bytes
    after one complete value: neither AND the message, and the
    list is unchanged.
    - Outside the subset, and therefore failures: tags (major
      type 6), floats and other simple values (major type 7
      except 20 false, 21 true, 22 null, including the 0xf8
      next-byte form of those three), indefinite lengths
      (additional info 31), and reserved additional info
      28-30. Undefined (23) is a failure too.
    - Integers are capped at what the interpreters' numbers
      hold: an unsigned value over 2^63-1 fails in both, so a
      64-bit CBOR integer that fits a signed 64-bit number
      decodes, and a bigger one does not. The seed reads it as
      a signed 64-bit number; Python caps at the same bound.
    - Nesting is capped at 256 deep in both (the JSON nesting
      cap precedent, item 13); deeper fails. A claimed length
      is checked against the bytes left before anything is
      allocated for it, so a truncated input claiming a huge
      array or map fails cleanly instead of running the heap
      out. Text strings must be valid UTF-8 in both (the seed
      validates lead-byte ranges, overlong forms, and
      surrogates the way Python's strict decode does).
    - Verified Dec 8, 2026: Python 300 checks pass (250 + 50
      new CBOR checks); seed compare suite 115 passed, 0
      failed (110 + 5 new tests: 108 integers, 109 text/byte
      strings/arrays, 110 the a-e map, 111 the P-256 COSE key,
      112 simple values and failures); all vectors
      byte-identical in both, including the RFC 7049 Appendix A
      vectors (0, 1, 23, 24, -1, -100, "IETF", [1, 2, 3, 4],
      [], [1, 2, 3], the a-e map) and the COSE key map with the
      NIST P-256 generator point (x and y bytes exact).

22. P-256 point arithmetic (`Point double`, `Point add`,
    `Point multiply`), decided Dec 8, 2026 (not open rulings):
    the fifth piece of the crypto work (SHA-256 is item 18,
    base64url is item 19, Random is item 20, CBOR is item 21).
    Representations, fixed so piece 5b (ECDSA Verify) can rely
    on them: a 256-bit value is a list of 32 byte numbers
    (0-255), big-endian; a P-256 point is a flat list of 64 byte
    numbers, x (32 bytes, big-endian) then y (32 bytes,
    big-endian); 64 zero bytes is the point at infinity, on
    input and on output. The curve: p = 2^256 - 2^224 + 2^192 +
    2^96 - 1, a = p - 3, b the NIST b, base point G the NIST
    generator, order n the NIST order. `Point double` takes one
    item, a 64-byte point list. `Point add` takes two items,
    each a 64-byte point list. `Point multiply` takes two items,
    a 32-byte scalar then a 64-byte point. The result is the
    point as a flat list of 64 byte numbers, and the last answer
    too. A point not on the curve, or malformed input (the wrong
    number of items, a wrong length, a byte outside 0-255, a
    non-number item), is a failure: neither AND the message, and
    the list is unchanged. Internal 256-bit modular arithmetic
    (add, subtract, multiply, inverse by Fermat a^(p-2)) plus
    point add, point double, and scalar multiply (double-and-
    add), all by hand in both interpreters; no library
    elliptic-curve code. The seed reduces a 512-bit product by
    folding its 32-bit words with the Solinas identity 2^256 =
    2^224 - 2^192 - 2^96 + 1 (mod p).
    - The scalar multiply is correct, not constant-time: its
      timing varies with the scalar, so it is not hardened
      against timing attacks. Recorded here so 5b does not
      assume otherwise.
    - CORRECTION to the brief: the brief gave b as
      4105836372515214212932612978394720846977268576475504829762
      6147173089397515850530, which is 265 bits (bigger than p)
      and not the NIST b: G is not on the curve with it. The
      true NIST b is 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc
      53b0f63bce3c3e27d2604b =
      4105836372515214212932612978004726840911444101599372555483
      5256314039467401291, and G is on the curve with it. The
      brief's value is a transcription error; the hard
      requirements (G on the curve, 2G the NIST vector, n*G
      infinity) only hold with the true b, so both interpreters
      use the true b.
    - Verified Dec 8, 2026: Python 336 checks pass (300 + 36
      new P-256 checks); seed compare suite 119 passed, 0
      failed (115 + 4 new tests: 113 double, 114 add, 115
      multiply, 116 failures), all byte-identical in both.
      Double of G is the NIST 2G (x 7cf27b188d034f7e8a5238030
      4b51ac3c08969e277f21b35a60b48fc47669978, y 07775510db8ed040
      293d9ac69f7430dbba7dade63ce982299e04b79d227873d1); G + G
      equals 2G; 1*G is G, 2*G is 2G, 0*G and n*G are infinity
      (64 zero bytes). Scalar multiply was verified three ways:
      d*G (d = c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b
      8a622b120f6721) is on the curve, (d+1)*G equals d*G + G,
      and n*G is infinity; and d*G was also checked against
      OpenSSL's own EC arithmetic (openssl ec on a SEC1 key
      holding d), which gives the same public point x 60fed4ba
      255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6, y
      7903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d
      4462299. A point not on the curve (G with y changed by 1)
      fails with neither plus a message in both.

23. ECDSA P-256 signature verification (`Verify signature`),
    decided Dec 8, 2026 (not open rulings): the sixth piece
    of the crypto work (SHA-256 is item 18, base64url is item
    19, Random is item 20, CBOR is item 21, P-256 arithmetic
    is item 22). The working list holds four items in order:
    the hash (32 bytes), the signature (DER bytes, as a list
    of byte numbers), and the public key's x and y (32 bytes
    each). The signature is the DER-encoded ASN.1 SEQUENCE of
    two INTEGERs (r, s), as WebAuthn sends it; r and s are
    parsed inside the command. The result is a logic value:
    true when the signature verifies, false when it does not.
    The list becomes that single value, and it is also the
    last answer. The check is the standard one: r and s in
    [1, n-1], w = s^-1 mod n, u1 = e*w mod n, u2 = r*w mod n,
    P = u1*G + u2*Q; valid when P is not infinity and P.x mod
    n == r, using the point arithmetic from item 22. A
    well-formed signature that does not verify gives false, a
    legitimate answer, not a failure. Malformed input is a
    failure: neither AND the message, and the list is
    unchanged — the wrong item count, a hash not 32 bytes, a
    key coordinate not 32 bytes, bad DER structure, truncated
    DER, or a point not on the curve (the point at infinity is
    not a public key). DER rules, the same in both
    interpreters: the sequence length may be short form or
    the one-byte long form (0x81); each integer is 1..33
    bytes, short-form length only, with no leading zero the
    next byte does not need (a non-minimal integer is
    malformed); a 33-byte integer without a leading zero is
    well-formed DER but at least 2^256, so it is out of range
    and the answer is false. The seed's mod-n arithmetic
    (add, subtract, multiply, inverse by Fermat a^(n-2)) is
    by hand: the 512-bit product is reduced bit by bit (no
    Solinas fold for n), and the inverse reuses the point
    routines' scratch. Like Point, the scalar arithmetic is
    correct, not constant-time.
    - Verified Dec 8, 2026: Python 369 checks pass (336 + 33
      new Verify checks); seed compare suite 127 passed, 0
      failed (124 + 3 new tests: 117 genuine and tamper cases,
      118 failures, 119 DER edge forms), all byte-identical
      in both. The vectors are OpenSSL's own: the key is d =
      c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b12
      0f6721 (the same d as item 22), the message "hello
      ipsum", the hash its SHA-256 b5671a471d64c88ca10907a038
      93d27686d62b2ab97702be841fa43706ad5638, the signature
      OpenSSL's DER signature over it (openssl dgst -sha256
      -sign), checked with OpenSSL's own verify while
      building it. The genuine signature verifies true; the
      same signature over a different hash, with one bit
      flipped in r or in s, or against a different public key
      gives false; r = 0 and s = 0 give false; truncated DER,
      a bad tag, trailing bytes, the wrong item count, a
      31-byte hash, and a 33-byte key coordinate give neither
      plus a message.
    - No signing: verification is the requirement; signing is
      not implemented.

24. Concurrency: one child per visitor, one route at a time,
    decided Dec 9, 2026 (not open rulings). No new command:
    the server just handles requests concurrently; the coder
    still only calls Serve. The approach, picked over threads
    (the seed has none, and no libc) and over a single process
    with non-blocking reads (a dribble would still stall the
    one process): fork, one child per accepted connection. The
    parent keeps listening; the child reads the request, runs
    the route, answers, and exits. The fork happens after
    accept but before reading, so a slow loris holding partial
    requests stalls only its own child. A fork that fails is
    answered inline, the old single-threaded way. The parent
    ignores SIGCHLD, so children are reaped automatically and
    no zombies pile up.
    - Shared state: one route runs at a time, under an
      exclusive flock on `.serve.lock` in the program's
      directory, held by the child from before its route file
      runs until the route returns. A per-Store lock cannot
      work: a submission is a read-modify-write across many
      commands (Open reports.json ... Store reports.json), and
      every page writes shared scratch files (request.json,
      requests.log) and reads them back, so the atomic unit is
      one whole route. The lock is released by the kernel when
      the child exits even if the child dies mid-route. If the
      lock file cannot be opened the child carries on without
      it (the route's own Stores would fail in that directory
      too). A route must not call Serve itself: it would wait
      forever on the lock its own server holds.
    - Limits still hold per visitor, not for the server as a
      whole: request size, field size, and the request-time
      deadline are enforced in each child exactly as before.
      Each child answers from its own heap, which leaves with
      it; the parent's heap is untouched by a request, so the
      per-request rewind in the parent loop is now a
      no-op safety net. Single-visitor behaviour is unchanged:
      the same pages, the same bytes.
    - Verified Dec 9, 2026: Python 373 checks pass (369 + 4
      new concurrency checks); seed compare suite 127 passed,
      0 failed, plus the new live concurrency test
      (seed/tests/concurrency.py, run by compare.sh) covering
      both interpreters; stage2/check.sh 18 passed; registry
      project 84 passed, 0 failed; registry output
      byte-identical; RST-close repro 5/5; HTTP fuzzer 0
      findings. Live, on a copy of the registry on a free
      port: 10 simultaneous requests (8 fast, 2 dribbling
      slow ones) are all answered, the fast ones in under a
      second; 10 simultaneous report submissions all land,
      reports.json and dealers.json parse with all 10 reports
      and all 10 new dealers, no corruption, no lost reports;
      no zombie children left behind. The same checks pass
      against the Python server.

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
- Known limits kept: non-terminating decimals now print their
  correctly rounded 17-digit form in exact decimal arithmetic
  (see item 30), byte-identical in both interpreters. Web
  serving (Listen/Serve/Accept/Write/Close) is out of scope for
  a compiled program. The project system (Use, Test, Main,
  Check) is out of scope. Shuffle order differs by nature. The
  compiler prints stray numbers on stdout (Count outputs and
  sub.t's Run); that is compiler noise, not the compiled
  program's output.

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

## The table store (decided items, Dec 9, 2026)

- DECIDED: a table store is two files. `[name].db` holds one
  record per line, each line one compact JSON array of fields,
  e.g. `["alice", 5551234, "main st"]`. `[name].db.idx` is the
  index, one line per record, `offset key` (the offset first,
  so a key may hold spaces). The key is the record's first
  field. A plain word or number stores as a one-field record.
  An empty record has no key and cannot be stored.
- DECIDED: the commands, all plain instructions (COMMANDS.md,
  "The table store"). `Open [name].db` reads the store into the
  working list. `Store [name].db` saves the list as records
  plus index, overwriting both. `Find [key] in [name].db`
  finds one record by its key, using the index. `Count in
  [name].db` counts the records from the index and prints the
  number. `List [name].db` opens the file and shows it.
  `Remove [key] from [name].db` drops the record with that
  key and rewrites the store and the index. The words `in`
  and `from` mark the Find and Remove forms, the way `with`
  marks Join and `by` marks Split. `Load [name].db` gets
  store handling free. `Store bytes` still wins over the
  `.db` form, so a store or its index can be overwritten
  with raw bytes (used by the corrupt-store test).
- DECIDED: Find reads the index first, then seeks straight
  to the record's line; it never reads the whole store.
  Proved (Python `run_tests`, seed compare test
  `110-db-index-proof.ipsum`, and live in both interpreters):
  1000 records stored, every data line but the target's
  overwritten with same-length garbage, `Find dealer500`
  still answers `[[dealer500, 1500]]`. A full scan would
  choke on the garbage: `Open` on the wrecked store fails
  cleanly in both interpreters. Python also counts the bytes
  its Find reads from the `.db` (under a tenth of the file).
- DECIDED: a missing key is a clean empty result (`[]`), not
  a failure. Duplicate keys are allowed; Find returns the
  first record with that key. A missing store is a failure
  ("I do not know the store: [name]"); a missing index is a
  failure ("I do not know the index: [name]"). A corrupt
  store or index is a failure ("I do not understand the
  store/index: [name]"), and the working list is unchanged.
  A malformed Find or Remove (no key) is a failure with
  neither AND the message, as usual.
- DECIDED: the store is hybrid: memory-bound below a limit,
  disk-bound past it, and the switch is transparent. The
  in-memory limit defaults to half the machine's memory
  (MemTotal from `/proc/meminfo`, read at startup), changeable
  with `Set memory to [bytes]`: it cannot be zero or unlimited,
  and it cannot exceed the machine's memory (the ceiling); an
  invalid value fails with neither plus a message and leaves
  the limit unchanged, in both interpreters, byte-identically.
  The entry limit is one entry per kilobyte of the memory
  limit (at least one). The working list and the staging
  buffer are heap-allocated and growable (they start at 8192
  slots and double to the entry limit); the fixed 8192-record
  and 16 MB sizes are gone as limits. The old caps are the
  switchover shape, not a failure point: past the limit the
  store streams instead of failing.
- DECIDED: in disk mode Store streams the records out and
  writes a sorted index (sorted by key, ties by insertion
  order); Find binary-searches the sorted index, then seeks
  and reads one line (a linear scan follows on a miss, so an
  unsorted or hand-written index still answers, and a bad
  index line fails as before); Count streams the index;
  Remove streams a rewrite of both files. Open (and List)
  needs the whole store in memory, so opening a store past
  the limit fails with "The store is too big" and the working
  list is unchanged. A failed Store writes nothing, in both
  modes: every record is validated before either file is
  opened, and both files are opened before either is written.
  Remaining caps: one record (one line) must fit in memory
  to be read or written; offsets and counts are 64-bit; disk
  space is the last limit.
- VERIFIED (Dec 9, 2026): Python `--test` 483, seed compare
  158, stage2 `check.sh` 18, registry 89, all passing.
  Small store (1000 records): Find-only Python 0.15 s,
  seed 0.01 s. Memory mode, 10,000 multi-field records:
  Find at start, middle, and end correct on both
  interpreters, Count 10000, store files byte-identical
  between interpreters (same md5); seed build+store 41 s at
  11.3 MB peak RSS, Python 256 s at 46.9 MB (both dominated
  by parsing the 10,000 Add lines, not by the store).
  Disk mode (forced with `Set memory to 1024`): Find, Count,
  and Remove all correct and byte-identical; memory flat as
  the store grows 10x (seed 11.3 MB at 1k vs 11.4 MB at 10k;
  Python 28.7 MB vs 29.6 MB). A failed Store writes nothing
  on both (file hashes unchanged). One million records were
  NOT reached in this session: the interpreters' input paths
  cap out below it (Add parses ~4-25 ms per record at scale;
  Open reads into a 1 MB static buffer; the JSON parser caps
  arrays at 1024 items), so bulk-loading a million records
  needs a faster input path. The store design itself holds
  ~4M entries at the default limit on this 8 GB machine.
- DECIDED: bulk load. `Load [file] into [store].db` loads records
  from a file straight into a table store, one record per line,
  each line one compact JSON array of fields — exactly the .db
  record format. The word `into` marks the bulk form, the way
  `with` marks Join, `by` marks Split, and `in`/`from` mark
  Find/Remove. The file is streamed line by line, so the 1024-item
  JSON array cap never bites (each line is one array) and the 1 MB
  Open buffer never bites; only the index pairs are held, not the
  records. The working list becomes one item, the number of
  records loaded. A missing input file is a failure ("I do not
  know the file: [name]"); a bad record line is a failure ("I do
  not understand the record") with neither plus the message. A
  failed load writes nothing, in both interpreters: the store is
  written to temp files and renamed into place only when every
  line has parsed. Loading into an existing store overwrites it.
  The store built is a normal hybrid store: same files, same
  sorted index, same Find/Count/Remove. One record (one line)
  must fit in memory.
- VERIFIED (Dec 9, 2026): one million records, both interpreters,
  in an isolated /tmp directory (1,000,000 lines, 40,777,780 bytes,
  shuffled order). Load: seed 14.0 s at 108.4 MB peak RSS, Python
  12.4 s at 281.3 MB peak RSS. The stores are byte-identical
  between interpreters (same md5 for .db and .db.idx). Find answers
  by key at the start, middle, and end on both; Count 1000000 on
  both; Open loads the whole store back on both (seed verify run
  3.6 s at 302.9 MB, Python 12.3 s at 495.8 MB). A failed load
  (bad line in the middle, line 500001) writes nothing on both:
  the store hashes are unchanged and no temp files are left.
  Python `--test` 536, seed compare 168 (new test
  `159-db-bulk-load.ipsum`: good load, missing file, bad record
  line, empty file, overwrite), stage2 `check.sh` 18, registry
  137, all passing.
- DECIDED (fixed Dec 9, 2026): two seed fixes the bulk load
  needed. `db_parse_record` accepted a JSON object line as a
  record (an object parses as a list of "key value" words); only
  an array (history 'stored') counts now, so a `{"a": 1}` line
  fails in the seed the way it already did in Python — this also
  fixed Open of such a store, which the seed had accepted. The
  JSON parser allocated a fixed 8 KB items array per array or
  object parsed and never reclaimed it, so parsing a million
  records ran the 6 GB heap out; the items array now starts at
  room for 8 values and doubles as it fills, keeping the 1024-item
  cap. The bulk loader also winds the heap back to a mark after
  each line's key is read (the Serve pattern), so it holds only
  the index pairs, not a million parsed records.
- DECIDED (fixed Dec 9, 2026): two seed bugs found by the
  live tests. `db_store_file` used the buffer pointers as
  lengths and offsets (an 8 MB `.db` of NULs, index offsets
  in the millions); offsets and lengths are now the
  pointer differences, so the index holds 0-based offsets.
  `db_open_file` saved the next-line start after overwriting
  it with the scratch size, so Open read only the first
  record; the save now comes first. `db_find_record` held
  the line length in `rcx` across the `close` syscall, and
  the syscall clobbers `rcx`, so the parse got a garbage
  length; the length is now saved across the close.

25. Date arithmetic, decided Dec 9, 2026 (not open rulings):
    piece 6 of the full-language work. The language could read
    today's date but could not compute with dates. Now it can,
    as easy commands; the command does the calendar work, the
    coder just calls it. A date is written as it is,
    `YYYY-MM-DD`, like `2026-12-07`: a value, not arithmetic
    (2026-12-07 is not 2026 minus 12 minus 7). The month and
    day may be written with one digit (`2026-2-7`); Format
    pads them to two. A date lives in the list (`[2026-12-07]`)
    or after the command that uses it.
    - Forms chosen: `Add N days to [date]`, `Add N years to
      [date]`, `Subtract N days from [date]`, `Subtract N years
      from [date]`, `Days between [date] and [date]` (the
      second minus the first, so the order gives -10), `Format
      [date]` (canonical `YYYY-MM-DD` text, for showing and
      storing), `Weekday [date]` (Monday..Sunday), and the
      questions `Is [date] before [date]?` / `Is [date] after
      [date]?`. With no date after the command, the date comes
      from the list: `[2026-12-07]` then `Add 30 days`;
      `[2026-01-01, 2026-01-11]` then `Days between`;
      `[2026-01-01, 2026-02-01]` then `Is before?` / `Is
      after?`. The result replaces the list (one date, or one
      number for Days between) and is also the last answer, so
      Take answer takes it. `Add` is a marked form of the
      existing Add command (a whole number plus day(s)/year(s)
      as the first two words), the way `with` marks Join and
      `by` marks Split; plain `Add b c` still adds items.
    - Years: adding years clamps Feb 29 to Feb 28 when the
      target year is not a leap year (`Add 1 year to
      2024-02-29` gives 2025-02-28). Leap years follow the
      calendar rule: divisible by 4, unless by 100, unless
      also by 400 (2024 is, 2025 is not, 2000 was, 1900 was
      not). Dates run 0001-01-01..9999-12-31; a result outside
      fails the same way as an invalid date.
    - Invalid dates (`2026-02-30`, `2026-13-01`, month 0,
      `1900-02-29`) are failures: neither AND the message, and
      the list is unchanged — never a wrong date. A date-shaped
      word that is not a date fails with its own message
      (`I do not understand the date: 2026-02-30 is not a
      date`); a word that is not date-shaped is filler, as
      usual. A count with more than nine digits past the sign
      and leading zeros fails as out of range in both
      interpreters, so the seed's atoi wrapping cannot
      disagree with Python's big integers (the Random
      precedent, item 20).
    - The calendar is by hand in both interpreters (Howard
      Hinnant's civil algorithm, days since 1970-01-01; the
      seed already had civil_from_days, and gained
      days_from_civil as its inverse). Python does not use
      datetime for the implementation; the test suite
      cross-checks the helpers against it. Weekday is
      (ordinal + 3) % 7, Monday = 0, since 1970-01-01 was a
      Thursday.
    - The registry's ten-year clean rule is expressible: add
      ten years to the last report date, then count the days
      from that date to today; clean when the count is zero or
      more. With fixed dates: `[2016-12-08]` then `Add 10
      years` gives 2026-12-08, and `Days between 2026-12-08
      and 2026-12-08` is 0. In the live registry today comes
      from `Ymd?` plus `Take answer` instead of the second
      fixed date. (Days between 2016-12-08 and 2026-12-08 is
      3652, not 3653: the span holds the leap days of 2020 and
      2024 only, since it starts after Feb 29, 2016.)
    - Two seed bugs found while building this, both fixed:
      `date_shape`'s dash check read the byte at index 44 of
      the word (out of bounds) instead of the bytes either
      side of the dash, so inline dates failed or passed by
      luck; `date_fail_msg` printed its message through rsi
      after `set_last_answer_neither` had spent rsi, so
      whole-message failures printed garbage — the pointer is
      now saved across that call (the existing failure sites
      reload rsi after the call, which is why only this one
      was wrong).
    - Verified Dec 9, 2026: Python 409 checks pass (373 + 36
      new date checks); seed compare suite 134 passed, 0
      failed (128 + 6 new tests: 120 add, 121 subtract, 122
      days between, 123 before/after, 124 format/weekday, 125
      invalid dates), all byte-identical in both, including
      the leap-year edges (2024-02-29 + 1 day is 2024-03-01,
      2023-02-28 + 1 day is 2023-03-01, 2000-02-29 is a date,
      1900-02-29 is not). Stage 2 check 18 passed; registry
      project 84 passed, 0 failed; registry output
      byte-identical between the seed and Python; RST-close
      repro 5/5 on both interpreters and HTTP fuzzer 0
      findings on both.
26. WebAuthn assertion verification and enrollment, decided
    Dec 9, 2026: piece 7 of the crypto work, pure Ipsum code
    in `webauthn/` on top of the seven crypto commands (item
    23). No new interpreter command was needed, so nothing in
    `ipsum.py` or `seed.s` changed for it.
    - Assertion (`verify.t`): rpId and origin are inputs from
      the program, never hardcoded. Base64url inputs are
      decoded; clientDataJSON is parsed and checked (type
      `webauthn.get`, origin, stored single-use challenge);
      the challenge is checked and consumed FIRST, before
      type and origin, so a failed attempt never leaves a
      reusable challenge. rpIdHash must equal Hash of the
      rpId; the user-present bit must be set; the counter must
      be greater than the stored counter. The signature is
      verified over authenticatorData || clientDataHash with
      Verify signature and the stored key. On success the
      stored counter is updated and a session is made; on any
      failure there is no session and the challenge is still
      consumed.
    - Enrollment (`register.t`): the attestation object is
      CBOR-decoded; the COSE key must be ES256 (kty 2, alg -7,
      crv 1, x and y 32 bytes each). Supported formats are
      `none` (empty attStmt) and `packed` self-attestation
      only (alg -7, no x5c, signature verified over
      authenticatorData || Hash(clientDataJSON) with the new
      key). Any other format, or any unverifiable key, is
      rejected and nothing is stored. A credential id is never
      stored twice.
    - State lives in files (`challenges.json`,
      `credentials.json`, `sessions.json`), because Serve
      rewinds the heap per request. A session is `[token,
      credentialId, expY, expM, expD]`: token Random 32
      base64url-encoded, expiry today plus seven days as
      numeric year, month, day, with month/year rollover and
      the leap-year rule. Each step is a `.t` file gated on
      `status.json` (`["ok"]` or `["rejected", "<reason>"]`).
    - Three traps found while building it, all documented in
      `webauthn/README.md` and COMMANDS.md: a math line cannot
      be built with `Add =?` (a line ending in `=?` is read
      as a question before it is read as a directive), so a
      math line is stored in `mathline.json` and `math-run.t`
      appends the question mark; `Keep` with an absent word
      is a no-op, so membership is tested with `has-word.t`
      (Match-based); and numbers that pass through a dynamic
      `Add`/`Run` line come back as text, so records are
      appended with Gather/Take answer, never through Run.
      Also found: the seed's `Get` prints the item but does
      not set the last answer (Python's does), so the flow
      never relies on Get's answer; the expiry month length
      is an If chain instead. That divergence is NOT fixed
      here (seed.s belongs to the registry rebuild work); it
      is recorded in the README for the seed fix.
    - Verified Dec 9, 2026, with a real OpenSSL assertion
      (P-256 key d = c9afa9d8...f6721): Python 422 checks pass
      (409 + 13 new WebAuthn checks); seed compare suite 140
      passed, 0 failed, isolated (127 + 6 new tests: 126
      real assertion true, 127 tamper false, 128 counter,
      129 client data, 130 COSE key, 131 expiry); and
      `webauthn/run-tests.py` 13 passed, 0 failed in both
      interpreters — the real assertion accepted, session
      made, counter 0 to 1, challenge consumed; all six
      tamper cases rejected in both (flipped signature,
      wrong origin, wrong challenge, replay, old counter,
      wrong rpId), plus bad flags; both enrollments
      registered, flipped packed signature rejected. The
      registry wiring (piece 8) is separate and untouched.

27. Store performance regression after fork-per-connection,
    decided Dec 9, 2026 (not open rulings). Cause, measured,
    not guessed: the fork and the flock were innocent — a
    404 answers in ~1 ms and a trivial route in ~0.3 ms, and
    no zombies pile up (SIGCHLD is ignored, children are
    reaped at once). The cost was the JSON Store writer:
    `write_str` did one write syscall per call, and the JSON
    writer calls it once per character (plus once per indent
    space, comma, newline and quote). Every served page runs
    log-append, which Opens and Stores the whole requests.log;
    at 1024 entries (28 KB) that Store alone took ~59 ms
    (Store x100 in a batch program, no server at all: 5.9 s;
    Open x100 of the same file: 0.14 s; Python Stores the same
    file in ~3 ms). So each request paid ~55 ms, 200 requests
    took ~10.5 s, and the cost grows with the log (Open caps a
    JSON array at 1024 items, so the log sits at 1025 entries
    and every request pays the full price). The fork change
    only exposed it: before, the log was small, so the same
    Store was cheap.
    - Fix, in seed.s only: `write_str` now buffers through a
      16 MB staging buffer (db_buf, which the JSON Store path
      does not otherwise use) and flushes with one write when
      the buffer fills; `store_json_file` sets the buffer state
      before writing and calls the new `json_out_flush` before
      closing. Flush-on-full keeps a Store larger than the
      buffer correct. Output bytes are unchanged: a Store of
      the 1024-entry log matches the file byte-for-byte, and
      the full compare suite passes. The database Store, the
      HTTP client, the crypto code and the date code are
      untouched.
    - Verified Dec 9, 2026: Store x100 of the 1024-entry log
      5.9 s to 0.07 s. Live on a fresh registry copy (log 1047
      entries): 200 rapid sequential GETs 10.5 s to 0.71 s
      (single request ~2-7 ms); 10 good GETs while 50 loris
      partials are held all answer in ~0.01 s with no
      increasing queue, and the next GET after the loris
      sockets close is instant too. Python 422 checks pass;
      seed compare suite 140 passed, 0 failed (includes the
      concurrency checks: 10 simultaneous submissions all
      land, no corruption, no zombies); stage2/check.sh 18
      passed; registry project 84 passed, 0 failed; registry
      output byte-identical seed vs Python; RST-close repro
      5/5; HTTP fuzzer 0 findings on two runs (200 rapid
      requests inside the fuzzer: 2.0 s and 2.3 s, was 21-25 s).
      All servers killed after the runs; ports free.
28. Passkey sessions for the registry (piece 8, the last piece
    of the crypto work), decided Dec 9, 2026: the secret-key
    check is gone, replaced by WebAuthn passkey sessions
    (item 26). `auth.t` is now the session check: the token
    from the request must be a session in `sessions.json`
    whose expiry is today or later, compared as dates
    (`Is before?` on the expiry and today, so expiry day
    itself still counts). A missing, unknown, or expired
    token refuses with the refusal page and no data; a valid
    one leaves one item, so `stats.t` and `moderate.t` need
    no change. The check loops the sessions one by one
    (`session-one.t`, `session-expiry.t`); the flow `.t`
    files are copied into `registry/` beside the state files,
    since `Read` resolves against the program dir.
    - `/login` serves a fresh single-use challenge plus
      small JavaScript calling `navigator.credentials.get()`;
      it POSTs the assertion as form fields to
      `/login-verify`, which runs `verify.t`; on success the
      signed-in page links `/stats` and `/moderate` carrying
      the session token, on failure the refusal page and no
      session. `/enroll` serves a challenge plus JavaScript
      calling `navigator.credentials.create()`; its POST runs
      `register.t` and stores credentialId + public key +
      counter in `credentials.json`. Only the FIRST passkey
      can be enrolled this way: when a credential is already
      stored, enrollment refuses, so a stranger cannot mint
      a session after Alethey enrolled. A lost passkey means
      the operator clears `credentials.json` by hand and
      Alethey enrolls again.
    - The token travels in the URL (`?session=...`): the
      seed's Accept exposes no headers or cookies, so there
      is no other way to carry it, and the token is visible
      in the address bar and in the browser history. The
      block/unblock links on `/moderate` carry it too, so
      moderation keeps working after login. The login and
      enroll pages are the only registry pages with
      JavaScript; the rest stay script-free.
    - Trap found while building it: branching on the word
      `ok` in `status.json` breaks, because a built page
      does not contain the word `ok` — so a second `If ok =
      false` after a successful page build fires and
      overwrites it with the refusal. The branch is on the
      status list's count instead (1 is ok, 2 is rejected,
      0 is missing), the same pattern `stats.t` already
      uses. Presence of a request field is tested with
      `has-word.t`, never with `If` on a mixed-case name
      (`If` lowercases its condition word, so `credentialId`
      never matches).
    - Verified Dec 9, 2026, live on isolated copies on
      both interpreters (22 checks each, 0 failed): /stats
      and /moderate refuse with no token, an unknown token,
      or an expired token, and show with an expiry-today
      token; a real OpenSSL assertion (fixture P-256 key)
      posted to /login-verify makes a session (expiry today
      + 7 days) and opens both pages; enrollment stores the
      key and a second enrollment refuses; a flipped
      signature refuses and makes no session; a Block link
      carrying the session blocks the address. Registry
      project 89 passed, 0 failed (84 + 5 new session
      checks); Python 422 passed; seed compare 152 passed,
      0 failed; stage2/check.sh 18 passed. Not verified: a
      real-device passkey login (a real phone/browser
      creating a real passkey) — that still needs Alethey's
      phone.

29. Unicode text (UTF-8), decided Dec 9, 2026 (not open
    rulings; piece 7 of the full-language work). No new command
    was needed: the existing commands (Show, Join, Split, Find,
    Keep, Count, Length, Codes, Store, Open) just work on UTF-8.
    The coder writes text as text; the language handles the
    encoding.
    - Text is UTF-8 end to end in both interpreters. Most
      commands already were right, because UTF-8 is
      self-synchronising: a byte sequence can only match at a
      character boundary, so byte-wise Join, Split, Find, Keep,
      Sort, and Codes, and byte-wise storing and showing, were
      already correct. What was wrong, and is now fixed:
      Length counted bytes in the seed ("café" was 5, Python
      said 4) — the seed now counts code points
      (`utf8_char_count`: every byte that is not a continuation
      byte starts a character). Store wrote raw UTF-8 in the
      seed but `\uXXXX` escapes in Python, so stored files
      differed byte-wise — Python now writes raw UTF-8
      (`ensure_ascii=False`), and the files match. A JSON
      `\uXXXX` escape past the basic plane now works in the
      seed: a surrogate pair becomes the one character, and a
      lone surrogate becomes U+FFFD (Python sanitises parsed
      JSON the same way, iteratively so deep nesting still
      parses).
    - Invalid UTF-8 fails cleanly with neither plus a message,
      the list unchanged — the fail-cleanly reading, not
      replacement, picked so both interpreters agree. The seed
      reuses the strict validator CBOR already had
      (`cbor_valid_utf8`, now also named `valid_utf8`: lone
      continuation bytes, truncated sequences, overlong forms,
      and surrogates all fail). It applies everywhere text
      enters: Open (text and JSON), Read (a .t file), the
      program file itself (`I do not understand the program`,
      exit 1), the table store and its index
      (`I do not understand the store/index: <name>`), Fetch
      (`I do not understand the answer: the answer is not
      text`), and Accept, where a bad path or field fails the
      request like a malformed one
      (`I do not understand the request from the visitor`).
      Python matches each one (strict decode, `read_utf8_file`
      helper). A field cut short at the byte cap ends on a
      character boundary (`utf8_trim_tail` in the seed's
      `url_decode`; only a genuine lead byte is trimmed, so
      invalid input still fails). One trap found while doing
      this: `parse_qsl` on bytes gives bytes pairs back, so the
      body parse decodes each half explicitly — passing the
      bytes straight through broke form posts (concurrent
      serving failed until that was fixed).
    - Known limits, left as is: a lone surrogate in a JSON file
      becomes U+FFFD in both, not a failure; a JSON `\u` escape
      with fewer than four hex digits is read part-way by the
      seed while Python rejects the whole file as text; the
      seed cuts a capped field at a byte boundary (Python at a
      character boundary) when it is over 4095 bytes.
    - Verified Dec 9, 2026: Python 435 checks pass (422 + 13
      new UTF-8 checks); seed compare suite 152 passed, 0
      failed (140 + 12 new UTF-8 tests, 132-143); stage2/
      check.sh 18 passed; registry project 89 passed, 0
      failed; registry output byte-identical seed vs Python.
      Live on isolated copies on both interpreters: home,
      search, and dealer pages byte-identical (headers and
      bodies), with French dealer names and notes intact; a
      non-ASCII report stored through the form in both
      (200 each), reports.json byte-identical, the note
      reading back intact on the dealer page. RST-close repro
      5/5; HTTP fuzzer 0 findings on both interpreters. All
      servers killed after the runs; ports free. The
      Store-writer buffering fix (item 27) was not touched.

30. Exact decimal arithmetic (piece 8), decided Dec 9, 2026 (not
    open rulings). This supersedes the Dec 7, 2026 ruling in item
    9 that the 15-digit limit on non-terminating decimals was
    acceptable until Stage 1. Stage 1 is done, so the limit is
    gone.
    - Precision model: exact decimal arithmetic, 17 significant
      digits, round-half-even, one model for all of `ask_math`
      in both interpreters. A literal is rounded to 17
      significant digits when it is read; each operation rounds
      its result to 17 significant digits. A value that comes
      out whole prints as an integer; a terminating decimal
      prints exactly, with no trailing zeros; a value that
      cannot be written exactly prints its correctly rounded
      17-digit form: `10/3=?` is `3.3333333333333333`,
      `1/7=?` is `0.14285714285714286`. Whole-number arithmetic
      is unchanged (`1+7` is 8, `3*4` is 12). Modulo is the
      exact truncated remainder (the dividend's sign).
      Division or modulo by zero gives 0, as before.
      Comparisons are exact on the rounded values, and chained
      comparisons work: `10/3 > 3=?` is true,
      `0.1+0.2 = 0.3=?` is true.
    - Working range: a program line holds at most 8192 bytes,
      so exponents stay within about +/-17000 and a printed
      number within about 16400 characters; very large and very
      small numbers do not crash or print garbage
      (`100000000000000000000/10` is `10000000000000000000`,
      `1/3000000000000000000` is
      `0.00000000000000000033333333333333333`).
    - Implementation: new clearly-marked "Decimals" sections
      in `seed/seed.s` (significand/exponent/sign triples,
      128-bit window, half-even rounding) and in `ipsum.py`
      (`Decimal` with the same 17-digit context, integer-
      coefficient modulo). `ask_math` was rewired in the seed
      to the decimal routines; the old float/int helpers stay
      in place, unused. The seed no longer wraps huge integers
      in `ask_math` (there is no integer fast path); `Sum`
      still ignores non-integers in the seed while Python sums
      floats (item 11, unchanged).
    - Three bugs found and fixed while doing this: the seed's
      decimal printer took its trailing-zero count from the
      last digit's ASCII code instead of the point position
      (`3*4` printed `12` followed by 48 zeros); the magnitude
      comparison used unsigned jumps on signed adjusted
      exponents, so `2.5 > 0.5` read as false; and evaluating
      the right side of a comparison overwrote the left side's
      operands, so `1/3 < 1/2` read as false (the second bug
      had masked the third).
    - Verified Dec 9, 2026: Python 483 checks pass (459 + 24
      new decimal checks); seed compare suite 158 passed, 0
      failed (152 + 2 new decimal tests, 148-149); stage2/
      check.sh 18 passed, 0 failed; stage1/check.sh 157
      passed, 3 failed — the 3 are pre-existing and contain
      no arithmetic (110-db-index-proof, 143-utf8-program,
      79-open-deep); registry project 89 passed, 0 failed.
      Live: a program asking 10/3, 1/3, 1/7, 22/7, 1/6,
      0.1+0.2 and 10/3 > 3 is byte-identical in both
      interpreters. RST-close repro 5/5; HTTP fuzzer 0
      findings on both interpreters. All servers killed after
      the runs; ports free.

31. The debugger (piece 9a, tooling), decided Dec 9, 2026
    (not open rulings). One command, `Debug`, chosen over a
    family of step commands because the debugger is a tool
    the coder calls, not a language the coder learns: the
    controls are plain instructions in a control file, and
    inspection reuses the existing commands (Show, First,
    Get, Count, Which), so nothing new had to be learned
    for inspecting.
    - `Debug [file]` steps through the program: each line
      prints `Step N: <line>`, runs, then shows the list,
      and runs to the end. `Debug [file] with
      [control-file]` steps under the control file: `Step`
      (a blank line counts as Step), `Run` (the rest to the
      end), `Stop` (stop now), any other line an inspection
      on the current list, staying paused. Controls running
      out stops the debug. The control is a file, not typed
      answers at the terminal: the two interpreters then
      agree byte-for-byte with no interactive input, and a
      debug run is repeatable.
    - A failing line stops the debug: the command's own
      message prints, then `Stopped at line N: <line>`
      (N the file line number; the step number counts only
      lines that run). The failure is detected the way the
      language defines failure: the last answer is neither.
      The list stays as it was before the failing line.
    - The debugger does not change the result: a stepped
      run ends with the same list as a normal run, in both
      interpreters. Comment lines are not steps. Target and
      control files hold at most 64 KB (the .t limit). A
      missing file fails with neither AND `I do not know
      the program: <name>`; a non-UTF-8 file with neither
      AND `I do not understand the file: <name>`.
    - Implementation: new clearly-marked "Debugger"
      sections in `seed/seed.s` (a file reader plus the
      step loop, state on the stack so a Debug inside a
      debugged program works) and in `ipsum.py`
      (`cmd_debug`, comment state saved and restored).
      Neither touches the server, HTTP client, crypto,
      database, concurrency, date, Unicode, or decimal code.
    - Verified Dec 9, 2026: Python 494 checks pass (483 + 11
      new debugger checks); seed compare suite 163 passed, 0
      failed (158 + 5 new debugger tests, 150-154: plain step,
      control file, failing line, Stop, missing file);
      stage2/check.sh 18 passed, 0 failed; registry project
      89 passed, 0 failed; registry output byte-identical.
      Live: the car example
      (`[[car, red, 4], [car, red, 2]]`, Keep red) debugged in
      both interpreters ends with the same list as a normal
      run, byte-identical output; a program with a failing
      line stops at line 3 in both with the same message.
      RST-close repro 5/5; HTTP fuzzer 0 findings on both
      interpreters. All servers killed after the runs; ports
      free.
    - Note: two full compare runs during this build failed
      widely (up to 33 failures, including Python printing
      nothing for 01-keep) while sibling coordinators were
      editing the same files; the same suite run after the
      tree went quiet passed 163/163. The failures were
      concurrent-edit noise, not this piece.

32. Editor support (piece 9c, tooling), decided Dec 9, 2026
    (not open rulings). One mode, for VS Code: a TextMate grammar
    (`editor/syntaxes/ipsum.tmLanguage.json`), picked because VS
    Code is the most widely used editor and the grammar file is
    plain TextMate JSON, so other editors that read TextMate
    grammars can use it too. No second mode was built.
    - It highlights what the language has, nothing fancy:
      commands (the capitalised first word of a line, only words
      in the registry), questions (any line ending in `?`,
      including `1+7=?`, with numbers, operators and the question
      word inside keeping their own colours), the four logic
      values (`neither`, `false`, `true`, `both`), comments (a
      lowercase line ending in `!`, one line or many, ending at
      the first line ending in `!`), strings (quoted text),
      numbers and dates, and brackets `[ ] ( )`. Only the first
      word of a line can be a command, and only a registry word
      counts, so a plain word is never highlighted as a command;
      a lowercase first word is a comment or a question by the
      language's own rule, never a command. The transformation
      after the comma in an `If` line is not highlighted.
    - The keyword lists are generated from the registry, not
      typed by hand: `editor/generate.py` reads COMMANDS.md and
      writes the grammar; `editor/check.py` fails if any registry
      command, question word or logic value is missing from the
      grammar, and also reports whether the registry agrees with
      the interpreter's own command handlers. At build time the
      registry holds 63 commands, 9 question words and 4 logic
      values, and the registry and the interpreter agree exactly
      (63 handlers, `Debug` included). `editor/highlight.py`
      renders a program as HTML with the grammar's rules, for
      checking by inspection without opening an editor.
    - Verified Dec 9, 2026: check.py passes (no command missing);
      the car example highlights Keep/Show as commands, 4 and 2
      as numbers, brackets, and the plain words car/red
      unhighlighted; home.t highlights its 5-line comment, 11
      commands and its quoted separator; arithmetic questions
      highlight as question lines with numbers and operators
      inside, and `which red?` as a question line with its
      question word; the logic test highlights true/both as
      logic values and And/Or/Not/Show as commands. No
      interpreter code was touched: Python 494 checks pass,
      seed compare suite 158 passed, 0 failed, stage2/check.sh
      18 passed.
    - Known limit: quoted text inside an HTML text line (the
      `"/report"` in an `<a href="/report">` built with `Add`)
      also takes string scope, because the string rule is just
      `"..."`. It is quoted text, so the colour is not wrong,
      only broader than a real Ipsum string.

33. The package manager (piece 9b, tooling), decided Dec 9, 2026
    (not open rulings). A way to find, install, and share `.t`
    modules, so the coder reuses other people's transformations
    instead of rewriting them. No new primitive: the manager is
    Ipsum code in `packages/`, on top of Open, Fetch, Store,
    Read, and Run. A new primitive was considered and refused:
    writing a fetched module back as plain text looked like it
    needed a `Store text`, but the writer loop does it with
    existing commands (Codes, one line at a time, plus a newline
    byte from `packages/pkg-newline.json`, written with `Store
    bytes append`), so no seed change was needed at all.
    - Forms chosen, plain instructions, no logic for the coder
      to build: `[name]` then `Read packages/find.t` shows the
      entry, or `[]`; with no name it lists them all. `[name]`
      then `Read packages/install.t` fetches the module into the
      project as `name.t`, records it in `installed.json`, and
      says `Installed name`. `Read packages/list.t` shows the
      installed names. `[name, url]` then `Read
      packages/share.t` copies the module into the registry,
      adds its entry, and says `Shared name`.
    - The registry is a folder, `pkg-registry/`, with a table
      store `registry.db` (records `[name, url, filename]`, key
      the name) and a `modules/` folder served over plain HTTP
      at the URLs in the store. A fresh registry starts empty
      (`[]` then `Store pkg-registry/registry.db`); the
      `modules/` folder must exist before a share. The manager
      is vendored per project: copy `packages/` into the
      project; the master copy is `~/workspace/ipsum/packages/`.
    - Installing over an existing module REPLACES it: the file
      is written again from the registry, and the name is
      recorded once in `installed.json`. Sharing a module that
      is already in the registry replaces its entry and its
      file the same way (the old record is removed first).
    - A module that is not in the registry fails cleanly with
      neither plus the message naming it (`I do not know the
      module: <name>`), and writes nothing. A fetch that cannot
      reach its server fails the same way, with the fetch's own
      message, and also writes nothing and records nothing.
    - A module's links do not collide with the project's own
      links: `Use` already namespaces them with the module
      name, and installed modules load through `Use`, so the
      namespacing holds for them too (verified: two modules
      linking the same noun stay separate, and the project's
      own link stays separate).
    - How the dynamic lines work: Fetch, Store, Find-in-a-store
      and the rest take their names from the program line, so a
      name found at runtime is built into a line with Join
      (Add, Reverse, Flatten, Join words with space) and run
      with Run. `Find [key] in [file].db` is the lookup: it
      returns the one record, or `[]` when the key is not
      there. `Find` on its own only shows matches and leaves
      the list unchanged, so it cannot do the lookup; `Match`
      drops the very entry it finds, so it cannot either.
    - Known limits: module names are one lowercase word (`If`
      lowercases its condition word, so a capitalised name
      never matches). A module line longer than about 8192
      bytes is skipped when it is written. A module containing
      the words `pkg-fetch-ok` or `pkg-fetch-failed` can
      confuse the install's success check. If the registry
      store itself is missing, the install fails with the
      store's own message first, and then the not-found
      message as well. Storing an empty list writes `[]` in
      Python and `[\n]` in the seed (a pre-existing `Store`
      difference, found while building this: both read back as
      the same empty list, so behaviour is identical and only
      the scratch bytes differ).
    - Verified Dec 9, 2026: Python 518 checks pass (494 + 24
      new package checks: find, install, missing install,
      reinstall, unreachable fetch, namespaced links, share,
      share-again); seed compare suite 169 passed, 0 failed
      (158 + 4 new package tests 150-153, plus concurrency);
      stage2/check.sh 18 passed; registry project 89 passed,
      0 failed (Python; the old 27 passed, 1 failed dealer.t
      failure is gone), and the registry program's output is
      byte-identical seed vs Python; live install of greet.t
      from the local registry in both interpreters,
      byte-identical files and outputs, then run from a
      project (pkg-test: 7 passed, 0 failed); share
      round-trips in both (share tiny, install tiny, registry
      byte-identical); RST-close repro still 5/5, HTTP fuzzer
      still 0 findings.

34. A bare Loop is infinite, decided Dec 9, 2026 (Alethey's ruling).
    `Loop(inner)` with no `*N` and no `until` runs the inner command
    forever, with no cap. This is for servers: `Loop(Serve)` runs the
    server forever. The counted form `Loop(inner)*N` and the until
    forms are unchanged. Matching order, most specific first:
    `*N`, then `until [condition] is [value]`, then `until
    [condition]` (default True, item 35), then bare `Loop(inner)`.
    A line matching none of these still fails with "I do not
    understand the loop" and neither. The registry's serve.ipsum now
    uses `Loop(Serve)` instead of `Loop(Serve)*1000000` (local file
    only; the live server is redeployed separately).
    - Verified Dec 9, 2026: the infinite form runs without stopping
      in both interpreters (timeout test: still running at 2 seconds,
      hundreds of thousands of iterations, exit 124 in both);
      Python, seed compare, stage2, and registry project tests all
      passing (counts in the verification run).

35. An until condition without a value defaults to is True, decided
    Dec 9, 2026 (Alethey's ruling). `Loop(inner) until [condition]`
    means `Loop(inner) until [condition] is True`: the loop stops
    when the condition's value is True. Alethey's reasoning: a
    condition always carries an implied "is True", because whatever
    the condition's truth value, it needs to be True for the loop to
    stop. The explicit form `until [condition] is [value]` is
    unchanged, and the until 1000-iteration cap still applies to
    both until forms. So `Loop(Add b) until b` stops as soon as b is
    in the list, and `Loop(Add b) until c` (c never added) runs to
    the 1000 cap and stops.
    - Verified Dec 9, 2026: new tests in both interpreters,
      byte-identical (until-default stops after one add, until a
      never-added word runs to the 1000 cap, explicit `until both
      is both` still stops at once); Python, seed compare, stage2,
      and registry project tests all passing (counts in the
      verification run).

36. Chained If, decided Dec 9, 2026 (Alethey's ruling). `If
    [condition1] (= [value1])?, If [condition2] (= [value2])?, ...,
    [command1], [command2], ...` — ALL of the If conditions must be
    true (AND) for the commands to run, in order; if any one
    condition is false, none of the commands run. Segments starting
    with "If" are conditions; the trailing segments that do not
    start with "If" are the commands. Each condition uses the
    existing If semantics: `[condition] = [value]` with true as the
    default when no value is given, and a bare condition means it
    must be True. The value follows `=` or `is` (item 37), and a
    condition may start with `not`. The existing single-If form is
    a special case and keeps working unchanged. A chain with no
    commands, or an empty condition, fails with "I do not
    understand the if" and neither; empty command segments are
    skipped. The command can be a directive, a question, or a .t
    file, as `Read x.t` or as a bare filename `x.t`.
    - Verified Dec 9, 2026: new tests in both interpreters,
      byte-identical (all hold runs the commands in order, one
      fails runs none, bare conditions default to True, a .t file
      as a command, single-If still works); Python, seed compare,
      stage2, and registry project tests all passing (counts in
      the verification run).

37. "and" If, decided Dec 9, 2026 (Alethey's ruling). `If
    [condition1] and [condition2] and [condition3], [command]` — a
    single If whose condition is several conditions joined by the
    word "and". ALL of them must be true for the command to run.
    Example: `If count is 3 and red is true and blue is both,
    Read x.t` runs x.t only if count is 3 AND red is true AND blue
    is both. Each condition uses the existing If semantics, with
    true as the default and a bare condition meaning it must be
    True. The command after the comma can be a directive, a
    question, or a .t file block, same as the existing If. This is
    distinct from the chained-If form (item 36), which Alethey says
    serves for branching: the "and" form combines conditions into
    one test, the chained form nests Ifs. Both forms exist. The
    value in a condition follows `=` or `is`: Alethey's examples
    use "is" (`count is 3`, `red is true`, `blue is both`), so "is"
    works as a value separator in If conditions (single, chained,
    and, or, and gates) and in Loop-until conditions, alongside
    "=". Mixing "and" and "or" in one If is not required; each form
    keeps to a single joining word, and the joiner is the gate word
    that appears first, reading left to right. A gate word as a
    value (as in `If x = and, command`) is read as the value, not
    a joiner.
    - Verified Dec 9, 2026: new tests in both interpreters,
      byte-identical (all hold runs the command, any fails runs
      nothing, bare conditions default each to True, a .t file as
      the command, "is" values); Python, seed compare, stage2, and
      registry project tests all passing (counts in the
      verification run).

38. "or" If, decided Dec 9, 2026 (Alethey's ruling). `If
    [condition1] or [condition2] or [condition3], [command]` — a
    single If whose condition is several conditions joined by the
    word "or". ANY one of them being true is enough for the command
    to run. Each condition uses the existing If semantics, with
    true as the default and a bare condition meaning it must be
    True. The command after the comma can be a directive, a
    question, or a .t file block, same as the existing If. Mixing
    "and" and "or" in one If is not required; the joiner is the
    gate word that appears first, reading left to right.
    - Verified Dec 9, 2026: new tests in both interpreters,
      byte-identical (one holds runs the command, none hold runs
      nothing, bare conditions default each to True, a .t file as
      the command); Python, seed compare, stage2, and registry
      project tests all passing (counts in the verification run).

39. Logic gates as condition combinators, decided Dec 9, 2026
    (Alethey's ruling). Every logic gate can join conditions, in
    If and in Loop-until (everywhere a condition appears): and, or,
    not, nand, nor, xor, xnor. A single condition may also be
    negated with "not": `If not red, command` runs when red is
    false. The gates, in their standard meanings: X and Y is true
    when both sides are true; X or Y when either side is true;
    X nand Y is NOT(and), true unless both sides are true; X nor Y
    is NOT(or), true when neither side is true; X xor Y is (or)
    and NOT(and), true when exactly one side is true; X xnor Y is
    NOT(xor), true when both sides agree. A side "holds" when its
    four-value is true; both and neither do not hold. "not" uses
    the four-valued NOT (it swaps both with neither and true with
    false). For Loop-until, a gate expression is evaluated to a
    four-value and compared to the target (default True); a
    condition with no gate word keeps the old behaviour, so `until
    count is 3` still stops at three. For a Loop-until condition
    with several " is ", the split is at the LAST " is ", matching
    the Python regular expression.
    - RESOLVED, Alethey's ruling Dec 9, 2026: the gate words keep
      the everyday meanings (and = ALL must hold, or = ANY one
      holds), not the compositional max/min formulas. The And/Or
      *commands* (which operate on logic values in the list) still
      use maximum/minimum knowledge. So the gate words and the
      commands differ by design: the words follow everyday meaning,
      the commands follow the four-valued logic.
    - Verified Dec 9, 2026: new tests in both interpreters,
      byte-identical (each gate, nand, nor, xor, xnor, not, in an
      If where the gate is true runs the command and where it is
      false runs nothing; the gates in a Loop-until); Python, seed
      compare, stage2, and registry project tests all passing
      (counts in the verification run).

40. "or" between commands means pick one at random, decided
    Dec 9, 2026 (Alethey's ruling). When two commands are joined
    by "or" on a line, the computer picks one at random and runs
    it, using the Random primitive (getrandom / os.urandom, never
    a predictable source). Example: `Add red or Add blue` adds red
    or adds blue, the computer decides which. The choice is per
    run, and each side has an equal chance. This applies to
    commands joined by "or" generally, not only Add. It is distinct
    from "or" inside an If condition (which is the OR gate, item
    39); the parser tells them apart by context (condition vs
    command). A line is a random choice only when every part
    starts with a capital letter (a command), so `Add or` still
    adds the word "or", and `Say or else` is still one Say command,
    and a question ending in "?" is still one question.
    - Verified Dec 9, 2026: a separate check script (not a compare
      test, because outputs differ per run by design), in both
      interpreters — the same line run many times produces both
      outcomes (2-way) and all three outcomes (3-way); Python,
      seed compare, stage2, and registry project tests all passing
      (counts in the verification run).

41. Design principle: the computer decides, decided Dec 9, 2026
    (Alethey's words, as far as possible). Whenever the outcome is
    not determined by the command — when the code leaves an open
    question, a hole to fill, and it is not determined by the code
    how the hole will be filled — the computer decides how to fill
    it, according to the possibilities the code gives it. The "or"
    between commands is the first instance of this: the code gives
    the possibilities (red or blue), the computer chooses. The
    language is alive because it can make decisions for you. Any
    future hole the code leaves is filled by the computer choosing
    among the possibilities the code gives, not by failing or by
    picking a fixed default. No new mechanism for this is invented
    here; this records the principle only.
