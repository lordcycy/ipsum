# Ipsum — the command registry

The registry of all the things we can do with data, boiled down to
specific commands. This is the language's core: complex logic is not
written by the user, it lives inside the commands. The user starts
with a list, then directs it or asks it. The first word is the
command. The other words are checked against the list: found words
are acted on, the rest are ignored as filler. There is no fixed
filler-word list. Commands do the looping: they work on the whole
list, so there are no loop variables and no loop syntax to write.

A command that is not in this registry does not exist. To do a new
thing with data, add a command here first, then build it.

## How a command reads its words

Every command takes the words after it and looks for each one in
the list it works on. A word found in the list is acted on. A word
not found is ignored. So "keep only the red ones" and "keep red"
mean the same thing: "keep" is the command, "red" is found in the
list, "only", "the", "ones" are not found and are ignored. It is
better to keep a few extra items than to miss wanted ones.

## Selecting — which items

| Command | What it does |
|---|---|
| keep | Keep only the items that contain a found word. The rest go. |
| remove | Drop the items that contain a found word. The rest stay. |
| find | Find the items that match a found word. Shows them, list unchanged. |
| match | `Match [word]`: Find with a word that only exists at runtime (in the request). Keeps the items that share a word with the item containing [word] — the first found word after Match names the field (e.g. `Match q` uses the `q ozempic` field). No such field, or a field with no value words, gives an empty list (nothing matches, not a failure). No word at all is a failure: neither AND the message. |
| first | The first item of the list. |
| last | The last item of the list. |
| get | The item at a position: "get 2" is the second item. |

## Comments

A comment starts with a lowercase letter and ends with an
exclamation mark. It can span lines: the comment ends at the first
line that ends with `!`. Commands start with a capital letter.

```
this is a comment
that ends here!
Keep red
```

## Counting and asking — questions

| Command | What it does |
|---|---|
| count | How many items are in the list. Answers with a number. |
| which | Ask which items match: "which red?" gives all the red ones. |
| what | Ask what something is: "what is 2?" gives the second item. |
| where | Ask where a value came from: "where?" gives its history. Every value carries its own history, attached by the runtime. |
| how | Ask how: "how many red?" counts the red ones. |

## Time — every value is dated

Every value is dated when it is made, with a time link. Ask any
element for its year, month, day, or ymd. To get today, make any
element and call its ymd.

| Question | Answer |
|---|---|
| `Ymd?` | Today's date, like 2026-12-07. |
| `Year?` | This year, like 2026. |
| `Month?` | This month, like 12. |
| `Day?` | Today, like 7. |

## Dates — adding, subtracting, comparing, formatting

A date is written as it is, `YYYY-MM-DD`, like `2026-12-07`. It
is a value, not arithmetic: `2026-12-07` is a date, not 2026
minus 12 minus 7. The month and day may be written with one
digit (`2026-2-7`); `Format` pads them to two. A date lives in
the list (`[2026-12-07]`) or after the command that uses it.
The commands do the calendar work — month and year boundaries,
leap years — the coder just calls them.

| Command | What it does |
|---|---|
| `Add N days to [date]` | The date N days later. `Add 30 days to 2026-12-07` gives 2027-01-06. |
| `Add N years to [date]` | The date N years later. `Add 10 years to 2016-12-08` gives 2026-12-08. Feb 29 lands on Feb 28 when the target year is not a leap year. |
| `Subtract N days from [date]` | The date N days earlier. `Subtract 5 days from 2026-01-03` gives 2025-12-29. |
| `Subtract N years from [date]` | The date N years earlier. `Subtract 1 year from 2024-02-29` gives 2023-02-28. |
| `Days between [date] and [date]` | How many days from the first date to the second: the second minus the first. `Days between 2026-01-01 and 2026-01-11` is 10; the dates the other way round give -10. |
| `Format [date]` | The date as plain text, `YYYY-MM-DD`: `Format 2026-2-7` gives 2026-02-07. That is how a date is shown and stored. |
| `Weekday [date]` | The day of the week: `Weekday 2026-12-07` gives Monday. |
| `Is [date] before [date]?` | A question: true when the first date is earlier. |
| `Is [date] after [date]?` | A question: true when the first date is later. |

With no date after the command, the date comes from the list:
`[2026-12-07]` then `Add 30 days` gives 2027-01-06; `[2026-01-01, 2026-01-11]`
then `Days between` gives 10; `[2026-01-01, 2026-02-01]` then
`Is before?` gives true, and `Is after?` gives false. The result
replaces the list (one date, or one number for `Days between`),
and is also the last answer, so `Take answer` takes it.

Leap years follow the calendar rule: a year divisible by 4 is a
leap year, unless it is divisible by 100, unless it is also
divisible by 400. So 2024 is a leap year, 2025 is not, 2000 was,
1900 was not. 2024-02-29 plus 1 day is 2024-03-01; 2023-02-28
plus 1 day is 2023-03-01; 1900-02-29 is not a date at all.

An invalid date (`2026-02-30`, `2026-13-01`, month 0) is a
failure: neither AND the message, and the list is unchanged —
never a wrong date. A result before 0001-01-01 or after
9999-12-31 fails the same way.

The registry's ten-year clean rule, in these commands: add ten
years to the last report date, then count the days from that
date to today. Clean when the count is zero or more — the ten
years have passed. With fixed dates, the shape is:

```
[2016-12-08]
Add 10 years
Show
[2026-12-08, 2026-12-08]
Days between
Show
```

The first program gives 2026-12-08; the second gives 0, so a
dealer last reported on 2016-12-08 reads as clean on
2026-12-08. In the live registry today comes from `Ymd?` plus
`Take answer` instead of the second fixed date.

## Arithmetic and comparison — symbolic questions

Arithmetic and comparison keep their traditional symbolic form,
asked as a question ending in `=?`. The answer is a number for
arithmetic, a truth value for comparison.

Precision (Dec 9, 2026): exact decimal arithmetic, 17
significant digits, round-half-even. A literal is rounded to 17
significant digits when it is read; each operation rounds its
result to 17 significant digits. A value that comes out whole
prints as an integer; a terminating decimal prints exactly, with
no trailing zeros; a value that cannot be written exactly prints
its correctly rounded 17-digit form. Both interpreters answer
byte-for-byte the same. Modulo is the exact truncated remainder
(the dividend's sign). Division or modulo by zero gives 0.
Comparisons work on arithmetic results too: `10/3 > 3=?` is
true, `0.1+0.2 = 0.3=?` is true. A program line holds at most
8192 bytes, so exponents stay within about +/-17000.

| Question | Answer |
|---|---|
| `1+7=?` | 8 |
| `8>6=?` | true |
| `3*4=?` | 12 |
| `10-4=?` | 6 |
| `10/2=?` | 5 |
| `7>9=?` | false |
| `10/3=?` | 3.3333333333333333 |
| `1/7=?` | 0.14285714285714286 |
| `1/2=?` | 0.5 |
| `0.1+0.2=?` | 0.3 |
| `10.5%3.2=?` | 0.9 |
| `10/3 > 3=?` | true |

## Repetition — Loop

| Command | What it does |
|---|---|
| Loop | Repeat a transformation: `Loop(Add post 1)*N` runs it N times. `Loop(Add post 1) until [condition] is [True/False/Both/Neither]` runs it until the condition equals that value. `Loop(Add post 1) until [condition]` means until the condition is True (the value defaults to True). A bare `Loop(Add post 1)` runs it forever, with no cap — for servers, `Loop(Serve)` runs the server forever. The until condition can join conditions with a gate word (and, or, nand, nor, xor, xnor) or start with `not`, the same gates as in If. |

## Links — grouping and joining

Every noun has an "address". The computer joins addresses with
qualified links. Grouping and joining are the same thing: a link.

| Command | What it does |
|---|---|
| link | Link one noun to another with a qualification: `link Montreal to dealer1 as location` joins the dealer to the Montreal group as its location. Like a tag or category in WordPress. |
| linked | Find what is linked: `linked to Montreal as location` gives every dealer linked to Montreal as a location. |

A group is just a noun with links to it. Make a group named
Montreal, link every dealer from Montreal to it as "location", and
the group is the dealers from Montreal. Joining is the same: link
a dealer to their evidence as "evidence", and the dealer is joined
to their evidence.

## Ordering

| Command | What it does |
|---|---|
| sort | Put the items in order, smallest first. |
| reverse | Turn the list around, last first. |
| shuffle | Mix the items into a random order. |

## Combining and splitting

| Command | What it does |
|---|---|
| add | Add items to the list. |
| join | Join two lists into one. Join words with a separator: `Join words with space` joins the items' texts into one text value. |
| split | Split the list into parts at a found word. Split text by a separator: `Split by space` splits the working list's text into pieces. |
| gather | Collect items into one list: "5 gather" gathers five items. |
| flatten | Flatten nested lists into one flat list. |

### Joining words with a separator

`Join words with [separator]` joins the texts of all the items in
the working list into one text value, with the separator between
them. The words before `with` are filler: `Join with space` means
the same thing. The word `with` is what marks this form: without
it, `Join` means joining two lists into one, which is not built
yet and does nothing.

The result is one text value. The working list becomes that single
value, and `Show` and `Say` (with no words) print it as plain text,
no brackets: that is how a page is built from parts. Find, Which,
Linked, What? and Write still print the list with brackets.

### Splitting text by a separator

`Split [text] by [separator]` splits the working list's text at
every occurrence of the separator. The words before `by` only name
the text; the text itself comes from the working list (all the
items' texts, joined with one space). The word `by` is what marks
this form: without it, `Split` means splitting the list into parts
at a found word. The result is a list of text pieces, empty pieces
kept: splitting `"a,,b"` by `","` gives `"a"`, `""`, `"b"`.
Splitting a text that does not contain the separator gives the
whole text as one piece. Splitting an empty list gives one empty
piece.

### Separators

| Separator | What it is |
|---|---|
| `space` | One space: `" "`. |
| `comma` | A comma and a space: `", "`. |
| `"..."` | A quoted string: the text inside the quotes, exactly. |
| any other word | The word itself, as it is. |

Joining an empty list gives one empty text value. A separator that
is missing or empty (an empty quoted string `""`) is a failure:
the command gives `neither` and prints what went wrong, like any
failed command. When `with` or `by` is the last word, with nothing
after it, the line is read in the old form: `Split by` splits the
list at the word `by`, and `Join with` does nothing.

## Changing

| Command | What it does |
|---|---|
| make | Make a new list from the items, changing each one the same way. |
| change | Change the items that contain a found word. |
| replace | Replace a word with another word, everywhere it appears. |

## Storing and loading

| Command | What it does |
|---|---|
| open | Open a file or a database. It becomes a list you can work on. A JSON file (one list or object, using up the whole file) becomes its data; any other file becomes a list of its lines, one line per item. A file holding only a JSON string or number is one text line. A table store (`name.db`) becomes its records, each record a list of its fields. |
| store | Save the list to a file or a database. `Store bytes [file]` writes the list's numbers as raw bytes instead, in order, with the file executable (mode 0755), so a compiled program runs directly. Every item must be a number 0-255. `Store bytes append [file]` adds the bytes to the end of the file instead of replacing it, so a file can be built piece by piece. `Store [file].db` saves the list as a table store, records plus index. |
| copy | Copy a file's bytes onto the end of another file: `Copy [source] to [destination]`. Byte-level, so it works for binary files and files too big to hold as a list. It appends to the destination (creating it, mode 0755). A missing source is a failure. |
| load | Load a list from a file. `Load [file] into [store].db` loads records from a file straight into a store, one record per line. |
| find | Find the items that match a found word. Shows them, list unchanged. `Find [key] in [file].db` finds one record by its key, using the index — the working list becomes that one record, or `[]` when the key is not there. |
| count | How many items are in the list. `Count in [file].db` counts the records in a store, from the index. |
| list | `List [file]` opens the file and shows it: for a table store, its records. |
| remove | Drop the items that contain a found word. `Remove [key] from [file].db` drops the record with that key from the store, and the working list becomes the records that are left. A missing key changes nothing. |

### The table store

A table holds records; each record is a list of fields. The key
is the first field. A store is two files: `name.db` holds the
records, one per line, each line one JSON array of fields
(`["alice", "555-1234", "main st"]`); `name.db.idx` holds the
index, one line per record, `offset key` (the offset first, so a
key may hold spaces). A plain word or number in the list stores
as a one-field record. An empty record has no key and cannot be
stored: that is a failure.

```
[alice 555-1234 main st, bob 555-9876 elm st]
Store dealers.db
Find alice in dealers.db
Count in dealers.db
List dealers.db
Remove bob from dealers.db
```

`Find [key] in [file].db` reads the index first, then seeks
straight to the record's line: it never reads the whole store.
A missing key is a clean empty result (`[]`), not a failure. A
missing store is a failure ("I do not know the store"), and a
missing index is a failure ("I do not know the index"). A store
or index that does not parse is a failure ("I do not understand
the store" / "I do not understand the index"), and the working
list is unchanged.

`Load [file] into [store].db` loads records from a file straight
into a store, one record per line, each line one compact JSON
array of fields — exactly the `.db` record format — without
going through Add one by one. The word `into` marks the bulk
form, the way `with` marks Join, `by` marks Split, and `in` /
`from` mark Find / Remove. The file is streamed line by line,
so a store of a million records or more can be built; only the
index pairs are held, not the records. The working list becomes
one item, the number of records loaded. A missing input file is
a failure ("I do not know the file: [name]"); a bad record line
is a failure ("I do not understand the record"). A failed load
writes nothing: the store files are unchanged, or absent when
there was no store. Loading into an existing store overwrites
it. One record (one line) must fit in memory.

The store is hybrid: small stores live in memory, large stores
stream from disk, and the switch is transparent — the same
commands work either way. The in-memory limit defaults to half
the machine's memory (read from the system at startup), and it
is changeable with `Set memory to [bytes]` (see Server limits
below): it cannot be zero or unlimited, and it cannot exceed
the machine's memory. Past the limit the store switches to disk
mode: `Store` streams the records out and writes a sorted
index, `Find` binary-searches the index and reads one line,
`Count` streams the index, and `Remove` rewrites the files by
streaming. `Open` (and `List`, which opens and shows) needs the
whole store in memory, so opening a store past the limit is a
failure ("The store is too big") and the working list is
unchanged. The entry limit is one entry per kilobyte of the
memory limit (at least one). The index is sorted by key, so
Find is a binary search; duplicate keys are allowed and Find
returns the first record with that key. A failed Store writes
nothing. One record (one line) must fit in memory to be read or
written; past that, the limits are disk space and 64-bit
offsets.

## Numbers as data

The compiler needs computed numbers as data: counts, lengths,
addresses, byte values. Four commands, all general data
operations:

| Command | What it does |
|---|---|
| take | `Take answer` appends the last answer (from Count, or from a `=?` question) to the list as a new item, so a computed number becomes data. With no last answer yet it is a failure: neither AND the message. Without the word `answer` nothing happens. `Take first` keeps only the first item, and the rest becomes the last answer, as a list. `Take rest` keeps the rest, and the first item becomes the last answer. Those two are how a program takes a list apart, one item at a time, and puts it back with Take answer and Flatten. |
| sum | Add the numbers in the list: the list becomes their sum, as one number. Items that are not numbers are ignored. |
| bytes | Turn each number into its 4 little-endian bytes: 1000 becomes 232, 3, 0, 0. Each number keeps its low 32 bits. An item that is not a number is a failure: neither AND the message, and the list is unchanged. |
| length | Each item becomes its length: a text item becomes its length in characters, a nested list becomes the count of its items. |
| codes | Turn each text item into its bytes: a word becomes its characters' byte values, as numbers, in order. That is how a string becomes data the compiler can lay out. |

### Text is UTF-8

No new command was needed: the existing commands (Show, Join,
Split, Find, Keep, Count, Length, Codes, Store, Open) just work
on UTF-8. The coder writes text as text; the language handles
the encoding. Storing non-ASCII text in a file and reading it
back, showing it, joining it with a separator, splitting it by
a separator, finding and keeping items by a non-ASCII word, and
serving it in a web page (which declares UTF-8) all work in
both interpreters, byte-for-byte the same.

`Length` counts characters (code points), not bytes: "café"
is 4, not 5. `Codes` gives the UTF-8 bytes of a character:
"café" gives 99, 97, 102, 195, 169, and "€" gives 226, 130,
172. A JSON `\uXXXX` escape decodes to its character; a
surrogate pair becomes the one character past the basic plane,
and a lone surrogate becomes the replacement character.

Text that is not valid UTF-8 (a lone continuation byte, a
truncated sequence, an overlong form, a surrogate) fails
cleanly with neither plus a message, and the list is
unchanged: `I do not understand the file: <name>` for a file,
`I do not understand the program` for the program itself,
`I do not understand the answer: the answer is not text` for
a fetched page, `I do not understand the request from the
visitor` for a visitor's form field.

## Cryptography

Hashing, for signatures and content addressing. Seven commands
so far; the WebAuthn flow follows.

| Command | What it does |
|---|---|
| hash | SHA-256 of the working list's bytes: `Hash`. A number item 0-255 is one byte; a text item contributes its bytes. The result is the 32-byte digest as a list of 32 numbers, and the last answer too. A number outside 0-255, or an item that is neither a number nor text (a nested list, a non-whole number), is a failure: neither AND the message, and the list is unchanged. A quoted `"97"` is text, so it hashes as the bytes 9, 7; a number 97 hashes as the single byte 97. Implemented by hand in both interpreters (no host hashing library); the standard vectors pass byte-identical in both. |
| encode | Base64url of the working list's bytes: `Encode base64url`. A number item 0-255 is one byte; a text item contributes its bytes. The result is one base64url text value, no padding (WebAuthn/RFC 7515 style), and the last answer too. The alphabet is A-Z a-z 0-9 `-` `_` (`-` is 62, `_` is 63). A number outside 0-255, or an item that is neither a number nor text (a nested list, a non-whole number), is a failure: neither AND the message, and the list is unchanged. Implemented by hand in both interpreters (no host base64 library); the standard vectors pass byte-identical in both. |
| decode | Base64url back to bytes: `Decode base64url`. The input is the working list's text (all items' texts joined, with nothing between them). The result is the list of byte numbers (0-255), and the last answer too. Input with or without trailing `=` padding is accepted; missing padding is filled in. A character outside the alphabet, or a length that cannot decode (one character left over in the last group), is a failure: neither AND the message, and the list is unchanged. |
| decode | CBOR to data: `Decode cbor`. The working list's bytes decode as one CBOR value (RFC 7049, the WebAuthn subset). A byte string becomes a list of byte numbers, a text string a text value, an array a list, a map a list of `[key, value]` pairs in order, true/false the logic values, null neither. The result is the decoded value (a list result becomes the working list itself), and the last answer too. Integers cap at 2^63-1; tags, floats, other simple values, indefinite lengths, and reserved additional info are failures, as are truncated input and trailing bytes after one complete value. A non-number item, or a number outside 0-255, is a failure: neither AND the message, and the list is unchanged. Implemented by hand in both interpreters (no host CBOR library); the RFC 7049 Appendix A vectors pass byte-identical in both, including a P-256 COSE public key map. |
| random | Random bytes: `Random 32` gives 32 random bytes as a list of numbers (0-255), for a WebAuthn challenge. The number is the first whole-number word after Random. Real cryptographic randomness in both interpreters: the seed uses the getrandom syscall, looped until the full count is read (a short read is retried, never accepted as enough); Python uses os.urandom (never the random module, time, or a counter). The result is the list of byte numbers, and the last answer too. Zero, negative, non-number, missing, or over 1024 is a failure: neither AND the message, and the list is unchanged. The cap is 1024 bytes: a challenge needs 32, and nothing in this language needs more than a kilobyte of random at once. |
| point | P-256 point arithmetic: `Point double`, `Point add`, `Point multiply`. A point is a flat list of 64 byte numbers, x (32 bytes, big-endian) then y (32 bytes, big-endian); 64 zero bytes is the point at infinity, on input and on output. `Point double` takes one item, a 64-byte point list, and gives the doubled point. `Point add` takes two items, each a 64-byte point list, and gives their sum. `Point multiply` takes two items, a 32-byte scalar then a 64-byte point, and gives the scalar multiple (double-and-add). The result is the point as a flat list of 64 byte numbers, and the last answer too. A point not on the curve, or malformed input (the wrong number of items, a wrong length, a byte outside 0-255, a non-number item), is a failure: neither AND the message, and the list is unchanged. The scalar multiply is correct, not constant-time: its timing varies with the scalar, so it is not hardened against timing attacks. Implemented by hand in both interpreters (no library elliptic-curve code); the NIST vectors pass byte-identical in both. |
| verify | ECDSA P-256 signature verification: `Verify signature`. The working list holds four items in order: the hash (32 bytes), the signature (DER bytes, as a list of byte numbers), and the public key's x and y (32 bytes each). The signature is the DER-encoded ASN.1 SEQUENCE of two INTEGERs (r, s), as WebAuthn sends it; r and s are parsed inside the command. The result is a logic value: true when the signature verifies, false when it does not. The list becomes that single value, and it is also the last answer. The check is the standard one: r and s in [1, n-1], w = s^-1 mod n, u1 = e*w mod n, u2 = r*w mod n, P = u1*G + u2*Q; valid when P is not infinity and P.x mod n == r. A well-formed signature that does not verify gives false, a legitimate answer, not a failure. Malformed input is a failure: neither AND the message, and the list is unchanged — the wrong item count, a hash not 32 bytes, a key coordinate not 32 bytes, bad DER structure, truncated DER, or a point not on the curve (the point at infinity is not a public key). The sequence length may be short form or the one-byte long form (0x81); each integer is 1..33 bytes with no leading zero the next byte does not need. Implemented by hand in both interpreters (no library elliptic-curve code); the OpenSSL vectors pass byte-identical in both. |

## WebAuthn — assertion verification and enrollment

No new command was needed: the whole flow is Ipsum code (`.t`
files) in `webauthn/`, on top of the seven crypto commands above.
The registry (piece 8) wires it into pages; the flow itself takes
rpId and origin as inputs from the program, never hardcoded.

Assertion (`verify.t`, step files `v-*.t`): the request holds
rpId, origin, credentialId, clientDataJSON, authenticatorData,
and signature, all base64url text. Decode each; parse
clientDataJSON (Open parses the JSON object); check its type is
`webauthn.get`, its origin is the given origin, and its
challenge is a stored single-use challenge. The challenge is
checked and consumed FIRST, before type and origin, so a failed
attempt never leaves a reusable challenge. Hash the clientDataJSON
bytes for the clientDataHash. authenticatorData: the first 32
bytes are the rpIdHash, which must equal Hash of the rpId; byte
32 is flags, whose user-present bit (0x01) must be set; bytes
33-36 are the counter, big-endian, which must be greater than
the stored counter for the credential. The signed data is
authenticatorData followed by clientDataHash; hash that, and
Verify signature with [hash, DER signature, key-x, key-y] from
the stored credential. On success: update the stored counter and
make a session. On any failure: no session, and the challenge is
still consumed.

Enrollment (`register.t`, step files `r-*.t`): the request holds
rpId, origin, clientDataJSON, and the attestation object (CBOR).
Parse the client data (type `webauthn.create`, origin, challenge
as above), decode the attestation object, and read its fmt,
attStmt, and authData. The authData must carry the attested-data
bit (0x40) as well as user-present, and be long enough to hold
the attested credential data. The COSE key must be ES256: kty 2,
alg -7, crv 1, x and y 32 bytes each. Two attestation formats
are supported, and nothing else is stored: `none` (attStmt must
be empty; the key is trusted as the format defines) and `packed`
self-attestation only (attStmt alg must be -7, no x5c
certificate, and the attestation signature must verify over
authenticatorData || Hash(clientDataJSON) with the new key, using
Verify signature). A credential id is never stored twice.

State lives in files beside the flow (`challenges.json` for the
single-use challenges, `credentials.json` for
`[credentialId, x, y, counter]`, `sessions.json` for the
sessions), because Serve rewinds the heap per request and
in-memory state does not survive. A session is
`[token, credentialId, expY, expM, expD]`: the token is Random
32, base64url-encoded; the expiry is today plus seven days as
numeric year, month, day (numbers, not a string, so no
zero-padding problem), with month and year rollover and the
leap-year rule (divisible by 4, unless by 100, unless also by
400). `issue-challenge.t` makes a fresh challenge (Random 32,
base64url) and stores it. `expiry.t` computes today plus seven
days from a `[year, month, day]` list.

Each step is a `.t` file gated on a status file: `status.json`
holds `["ok"]` or `["rejected", "<reason>"]`, and the main file
is `Read` plus `If ok, <step>.t` lines. Success prints
`accepted` (assertion) or `registered <credentialId>`
(enrollment); failure prints `rejected <reason>`. Reasons:
`bad-input, bad-type, bad-origin, bad-challenge, bad-rpid,
bad-flags, bad-counter, bad-signature, bad-credential,
bad-attest, bad-cose, bad-authdata, bad-duplicate`.

Three traps the flow is built around: a math line cannot be
built with `Add =?`, because a line ending in `=?` is read as
a question before it is read as a directive, so a math line is
stored in `mathline.json` and `math-run.t` appends the question
mark itself; `Keep` with a word that is not in the list is a
no-op, not an empty result, so membership is tested with
`has-word.t` (Match-based), never with Keep; and `If` lowercases
its condition word while word matching is case-sensitive, so a
mixed-case condition never matches.

## Showing

| Command | What it does |
|---|---|
| show | Show the list. |
| say | Say a value out loud (print it). |

## Logic — the four values (philautsophy)

Truth values are ordered by how much we know: neither < false <
true < both. "Both" is more true than "true": it tells you what
something is and what it is not. False sits above zero: knowing
something is false is positive knowledge. Only neither is near
zero.

| Command | What it does |
|---|---|
| not | Swap both with neither, true with false. In a condition, `not` before a condition negates it: `If not red, command` runs when red is false. |
| and | Maximum knowledge: the most known of the two. In a condition, `and` joins conditions and every one must be true: `If count is 3 and red is true and blue is both, Read x.t` runs x.t only when all three hold. |
| or | Minimum knowledge: the least known of the two. In a condition, `or` joins conditions and any one being true is enough: `If red or blue, command` runs when either holds. Between whole commands, `or` means pick one at random: `Add red or Add blue` adds red or adds blue, the computer decides, each side an equal chance. |
| nand | In a condition only: `X nand Y` is NOT(and): true unless both sides are true. `If red nand blue, command` runs when red and blue are not both true. |
| nor | In a condition only: `X nor Y` is NOT(or): true when neither side is true. `If blue nor green, command` runs when neither blue nor green holds. |
| xor | In a condition only: `X xor Y` is (or) and NOT(and): true when exactly one side is true. |
| xnor | In a condition only: `X xnor Y` is NOT(xor): true when both sides agree. |
| if | Branch: `If [condition] = [true(default), false, both, neither], [transformation, block file.t]`. If the condition equals the value (true when not said), run the transformation or the .t file block. The value follows `=` or `is`, and `not` negates a condition. Chained: `If [c1], If [c2], ..., [cmd1], [cmd2], ...` — every condition must hold for the commands to run, in order. Gates: `If [c1] and [c2], [command]` and `If [c1] or [c2], [command]` join conditions with one gate word (and, or, nand, nor, xor, xnor); the joiner is the gate word that appears first, reading left to right. A gate word as a value (as in `If x = and, command`) is read as the value, not a joiner. The command can be a directive, a question, or a .t file, as `Read x.t` or as a bare filename `x.t`. |
| neither | The value: nothing known. |
| false | The value: known false. |
| true | The value: known true. |
| both | The value: known true and known false. |

Conditions also join in Loop-until, with the same gates: `Loop(Add a) until a or b` stops as soon as a or b is added; `Loop(Add a) until a and b` stops only when both are there; `Loop(Add a) until not a` stops when a is not there. A gate word as a value is read as the value, not a joiner, and a condition with no gate word keeps the old behaviour (so `until count is 3` still stops at three).

When the outcome is not determined by the command — when the code leaves an open question, a hole to fill, and it is not determined by the code how the hole will be filled — the computer decides how to fill it, according to the possibilities the code gives it. `or` between commands is the first instance: the code gives the possibilities (red or blue), the computer chooses. The language is alive because it can make decisions for you.

## Web — serving a site

Real HTTP, in both interpreters. A program that is a server opens
its data, links its routes, listens, and serves in a loop:

```
Open dealers.json
Link / to home.t as route
Link /search to search.t as route
Link /dealer to dealer.t as route
Listen 8080
Loop(Serve)
```

| Command | What it does |
|---|---|
| listen | `Listen [port]`: open a TCP port and listen for visitors. The port is the first whole-number word after Listen (e.g. `Listen 8080`). Prints `listening`. |
| accept | Accept one visitor, read their request, and make it the working list: `[METHOD, path, ip address, key value, ...]`. The method and the path come first (the path carries no query string), then the visitor's real IP as an `ip address` item (e.g. `ip 192.0.2.1`), then each query/form field as a `key value` item (a field with no value is a single word). The IP is the real peer address from the connection, never a header the visitor can forge. The listener is IPv4-only, so the address is always a dotted quad; a non-IPv4 peer leaves the list without an `ip` item. The `ip` item counts toward the list cap like any other item. Headers are read but not exposed as items. GET query strings and POST urlencoded form bodies are both parsed (`+` is a space, `%XX` is the byte). A bare Accept waits forever for a visitor. |
| write | Send an HTTP response back on the accepted connection: status line, `Content-Type: text/html; charset=utf-8`, `Content-Length`, `Connection: close`, then the body — the current list joined into text. It does NOT print the page to stdout; it sends it to the visitor. A bare Write sends 200. |
| close | Close the connection with the visitor. |
| serve | Serve the site: Accept, answer, Close, again. The answer is driven by routing, not hardcoded. Prints `serving` once per call. Serve returns when no visitor arrives within one second, restoring the working list — so a batch program that calls Serve mid-program still runs to completion. A program that IS a server repeats Serve with Loop. |
| set | `Set [limit] to [number]`: set one server limit before serving; see Server limits below. |

### Server limits — Set [limit] to [number]

A program sets its own server limits before it serves; Serve
enforces whatever is set. The limits are per program: each run
starts at the defaults. For request size and field size the
ceiling is the default, so Set can only tighten them;
connections waiting and request time can be raised up to their
ceilings.

```
Set request size to 32768
Listen 8080
Loop(Serve)
```

| Limit | What it is | Default | Ceiling | Smallest |
|---|---|---|---|---|
| `request size` | Biggest request, headers + body, in bytes. Over it the visitor gets a 413. | 65536 | 65536 | 1 |
| `connections waiting` | Most connections waiting to be accepted (the listen backlog). Past it the kernel refuses new ones. Read when Listen runs: set it before Listen, or Listen again. | 8 | 128 | 1 |
| `field size` | Most bytes of one decoded field or path piece. A longer one is cut short. | 4095 | 4095 | 1 |
| `request time` | Most seconds a visitor gets from accept to finish a request, then the connection is closed. | 10 | 60 | 1 |
| `memory` | Most bytes of a table store held in memory. Past it the store switches to disk mode (streaming, disk index, memory flat) instead of failing. | half the machine's memory | the machine's memory | 1 |

The `memory` limit is the table store's in-memory limit, not a
server limit: it applies whenever a store is opened, stored, or
searched, serving or not. Its default is half the machine's
memory (MemTotal from `/proc/meminfo`), and its ceiling is the
machine's whole memory. The entry limit follows it: one entry
per kilobyte of the memory limit (at least one), so on a 2 GB
machine the default holds about a 1 GB file and a million
entries in memory, and on an 8 GB machine about a 4 GB file
and four million entries.

The word `to` marks the form, as `with` marks Join and `by`
marks Split: the limit name is the words between Set and `to`,
the value is the first whole-number word after `to`. A value of
zero or less, a non-number, a missing number, a value above the
ceiling, or an unknown limit name is a failure: neither AND the
message, and the limit stays as it was. No limit can be set to
zero or unlimited: the protections cannot be switched off. The
ceilings are the buffers themselves for request size (the
65536-byte request buffer) and field size (the 4096-byte field
buffers); a bigger limit could not be held. Connections waiting
is capped at 128, the usual listen-backlog default: the server
holds one visitor at a time, so a longer queue only lets more
visitors wait. Request time is capped at 60 seconds: six times
the default, enough for the slowest real request, and a dribble
still stalls the server for at most a minute.

### Routing by links

Link a path to the transformation that answers it, qualified
`route`:

```
Link / to home.t as route
Link /search to search.t as route
```

On each request, Serve looks up the request path among the links
qualified `route` and runs the linked `.t` file (with the existing
Read command) to build the page. The route runs with the working
list as the data plus the fresh request, so it can read the
request's fields (e.g. `Match q` reads the search word). Each
visitor starts from the same list: Serve snapshots the working
list when it starts and restores it per request. No route, or the
route file missing, answers 404 with a fixed plain page:
`<html><head><title>Not found</title></head><body><h1>Not found</h1><p>The page was not found.</p></body></html>`.
Serve sets the status (200 matched, 404 not). Neither interpreter
sends a Date header, so full responses match byte-for-byte.

### Serving several visitors at once

Serve answers each visitor in its own child process (fork):
the parent keeps listening, the child reads the request, runs
the route, answers, and leaves. The fork happens after accept
but before reading, so a visitor that dribbles its request a
byte at a time stalls only its own child, never the server or
the other visitors. A child that cannot be forked is answered
inline, the old way. Children are reaped automatically, so
none linger as zombies. There are no threads: the seed has
none, and the Python interpreter mirrors it with the same fork.

One route runs at a time: the child takes an exclusive lock
(`.serve.lock` in the program's directory) before running its
route file and lets it go when the route is done. A submission
is a read-modify-write across many commands (Open reports.json
... Store reports.json), and every page writes shared scratch
files (request.json, requests.log) and reads them back, so the
unit that must be atomic is one whole route, not one Store. A
lock on one Store would still lose reports and corrupt the
scratch. The lock is inside Serve: the coder just calls Serve,
and never thinks about threads, locks, or processes. No new
command: serving just handles several visitors at once.

The per-visitor limits still hold per visitor, not for the
server as a whole: request size, field size, and the
request-time deadline are enforced in each child the same as
before, and each child answers from its own heap, which leaves
with it when the child does. A route must not call Serve
itself: it would wait forever on the lock its own server holds.

### The registry site

`registry/serve.ipsum` serves the fake-drugs registry on port
8080. Pages are plain HTML built with Join (headings, a list,
links; no CSS framework, no JavaScript):

| Page | What it shows |
|---|---|
| `/` | All dealers (name, site, what they sell, where they operate) with a search form. |
| `/search?q=[word]` | Dealers matching the word (Match on the dealer list), or all dealers when no query is given. |
| `/dealer?name=[name]` | One dealer's full entry, or a plain "not found" page when the name is not in the list. |

Dealer links on the home page are a static list of the 4 dealers
(hardcoded names): Ipsum has no string interpolation yet, so
per-dealer links cannot be built dynamically. The dealer list
itself IS dynamic (Join over the dealers); only the links are
static.

## Web — fetching a page

The seed can serve but could not fetch. Fetching is plain HTTP
only; HTTPS comes later with TLS. A fetch is one command that
does the complex work; the coder just calls it.

| Command | What it does |
|---|---|
| fetch | `Fetch [url]`: GET the URL. The answer's body becomes the working list, one line per item, exactly like Open on a text file. |
| post | `Post [url] with [body]`: POST to the URL with a body. The answer becomes the working list the same way as Fetch. |

The URL is `http://host[:port]/path`: the port is 80 when not
said, the path is `/` when not said. The URL must start with
`http://`; an `https://` URL is a failure (TLS is not built yet).

The body of a Post is the words after `with`, joined with single
spaces: `Post http://127.0.0.1:8000/echo with hello there` sends
`hello there`. The word `with` marks the form, as `with` marks
Join and `by` marks Split. A quoted body sends the text inside
the quotes: `Post ... with "hello there"` sends `hello there`.
No `with`, or `with` as the last word, sends an empty body. The
body is sent as it is, plain text (`Content-Type: text/plain;
charset=utf-8`).

The answer becomes a list of its lines, the way Open reads a
text file: split on the newline, a trailing empty piece dropped,
a carriage return at the end of a line dropped, one line per
item. The headers are read but not exposed as items. No JSON
parsing is done on a fetch: a JSON body comes back as its lines,
and a program that wants its data Stores it and Opens it, the
way a file is read. Redirects are not followed: a 301 or 302 is
a non-200 answer and fails like any other.

### Client limits and failures

The same limits as serving apply, read from the same Set limits:

| Limit | What it caps | Default |
|---|---|---|
| `request size` | The whole answer, headers + body, in bytes. Over it the fetch fails. | 65536 |
| `request time` | The whole fetch, connect plus answer, in seconds. Past it the fetch fails. | 10 |

A failed Fetch or Post gives `neither` AND prints its message,
like any failed command, and the working list is unchanged:

| Failure | Message |
|---|---|
| No URL, or a URL not starting with `http://` | `I do not understand the fetch: Fetch <line>` (or `the post: Post <line>`) |
| An `https://` URL | `I do not fetch https: <url>` (or `I do not post https: <url>`) |
| The host cannot be reached (connection refused, send fails) | `I cannot reach <host>` |
| The host name cannot be resolved (seed only: it has no DNS resolver, so only a literal IPv4 address or `localhost` works there) | `I do not know the host: <name>` |
| The answer does not arrive in time | `I waited too long for the answer` |
| The answer is over the cap | `The answer is too big` |
| The status is not 200 | `The answer was not 200: <code>` |
| The answer has no status line at all | `I do not understand the answer` |

A response with chunked transfer encoding is read as raw text,
chunk-size lines included: most simple servers and APIs send a
Content-Length instead. That is a known limit, not a failure.

## Reuse

| Command | What it does |
|---|---|
| read | Read a .t file (a saved transformation) and do its commands. The current list is the input, and the result is the new current list. |
| run | Run the next line on the target list (Stage 1's primitive). The working list holds the target list as one nested item at the front, then the remaining lines: `[target, line, line, ...]`. Run takes the next line, runs it on the target's items, and puts the new target back at the front. With no target yet the target starts empty; with only the target left Run does nothing. Comment lines are skipped, and the comment state is kept between Runs. |

To call a `.t` file with input, link to the function and qualify
the link with your input. It returns with a qualified link that
contains the output as the qualifier.

## Testing — Ipsum tests its own code

| Command | What it does |
|---|---|
| Check | State an expectation and report pass or fail: `Check 1+7=? is 8` passes. `Check count is 5` passes when the list has five items. A test file is an Ipsum program made of checks. |

## Debugging — stepping through a program

The debugger is a tool the coder calls, not a language the
coder learns. One command, `Debug`, runs a program one line
at a time and shows the working list after each line, so the
coder can see what each command did. The debugger does not
change the program's result: a program run under the debugger
ends with the same list as a normal run.

| Command | What it does |
|---|---|
| Debug | `Debug [file]` steps through the program in [file]: for each line it prints `Step N: <line>`, runs the line, then shows the list. It runs to the end. |
| Debug | `Debug [file] with [control-file]` steps under the control file's orders, one per line: `Step` (a blank line counts as Step) runs the next line; `Run` runs the rest of the program to the end; `Stop` stops now; any other line runs as an inspection on the current list (`Show`, `First`, `Get 2`, `Count`, `Which red?`) and the debugger stays paused on the same line. When the control lines run out, the debugger stops. |

A line that fails stops the debug there: the command's own
failure message prints, then `Stopped at line N: <line>`,
where N is the line's number in the file. The list stays as
it was before the failing line. Comment lines are not steps
(they are skipped, the way a normal run skips them), and the
step number counts only the lines that run. Inspection uses
the existing commands — no new inspection command was needed:
`Show` shows the list, `First` and `Get 2` show one item.
A missing program or control file is a failure: neither AND
`I do not know the program: <name>`. A file that is not valid
UTF-8 is a failure: neither AND `I do not understand the
file: <name>`. A target or control file holds at most 64 KB,
the same limit as a `.t` file.

```
[[car, red, 4], [car, red, 2]]
Keep red
Show
```

Debugged, that prints `Step 1: [[car, red, 4], [car, red, 2]]`
and the list, then `Step 2: Keep red` and the list with both
red cars, then `Step 3: Show` and the list again.

## Errors — neither is the error value

A command that fails gives `neither`, the no-knowledge value.
Handle it with If: `If [result] = neither, [fallback]`. No
separate error command is needed; the four values already cover
it.

## State — a signed-in user or a database connection

A signed-in user or a database connection is a qualified link, or
a nexus: a central noun that links to everything it holds. Link
the request to the user as "signed in". Link the program to the
database as "connection". The user is a nexus linking to their
session, their role, and their data. The same mechanism as
grouping, at a larger scale.

## Projects — the manifest, modules, tests

A big project is a folder with a `project.ipsum` manifest. It lists
the modules to load, the test files to run, and the main program.

```
the registry project: its modules, its tests, its main program!
Use dealers.t
Test dealers-test.t
Test search-test.t
Main registry.ipsum
```

Run it with `python3 ipsum.py --project registry`. After the
manifest, it prints a summary: how many modules, how many test
files, how many passed and failed.

| Command | What it does |
|---|---|
| Use | Load a module: `Use dealers.t` reads the module and runs its commands. Its links are namespaced with the module name, so two modules can use the same noun without colliding. Query them with the module name, like `Linked to dealers:montreal as location`. |
| Test | Run a test file: `Test dealers-test.t` runs its Checks in a fresh list, then reports how many passed and failed. |
| Main | Run the main program file: `Main registry.ipsum` runs it. |

A project is a nexus. It links to its modules, each a `.t` file
for one area, and each module is itself a nexus linking to its own
functions and data. State hangs off the project nexus the same way:
the database is a link qualified "connection", the signed-in user
is a link qualified "signed in", config is a link qualified
"config". The same mechanism at every scale.

A dealer entry is a list: name, site, what they sell, where they
operate, evidence. The registry itself is a list of entries.

- Add a dealer: open the registry, add the entry, store it.
- Search: open the registry, find the word, show the matches.
- List all: open the registry, show all.
- Remove a dealer: open the registry, remove the entry, store it.
- Serve the site: listen, accept a visitor, find what they asked
  for, write the page, close.

## Packages — finding, installing, and sharing .t modules

A module is a `.t` file with a name. The package manager finds
modules by name in a local registry, installs one into the
current project (so `Use` can load it), lists what is installed,
and shares a module the coder wrote back into the registry. The
manager is Ipsum code in `packages/`, on top of Open, Fetch,
Store, Read, and Run: no new primitive. Copy `packages/` into
your project, and keep a `pkg-registry/` folder beside it.

| Call | What it does |
|---|---|
| `[name]` then `Read packages/find.t` | Show the module's registry entry, or `[]` when it is not there. With no name, show every entry. |
| `[name]` then `Read packages/install.t` | Fetch the module into the project as `name.t`, record it in `installed.json`, and say `Installed name`. |
| `Read packages/list.t` | Show the installed module names, or `[]` when none are installed. |
| `[name, url]` then `Read packages/share.t` | Copy the module into the registry and add its entry, and say `Shared name`. |

The registry is a folder, `pkg-registry/`, with two parts:

- `registry.db`: a table store. Each record is `[name, url,
  filename]`: the module's name, the `http://` URL to fetch it
  from, and the file it is installed as. The key is the name.
- `modules/`: the module files, served over plain HTTP at the
  URLs in the store.

A fresh registry starts empty: `[]` then `Store
pkg-registry/registry.db` writes an empty store. The `modules/`
folder must exist before a share.

Installing a module that is not in the registry fails cleanly
with neither plus the message naming it (`I do not know the
module: <name>`), and writes nothing. A fetch that cannot reach
its server fails the same way, with the fetch's own message, and
also writes nothing. Installing over an existing module REPLACES
it: the file is written again from the registry, and the name is
recorded once in `installed.json`. Sharing a module that is
already in the registry replaces its entry and its file the same
way.

A module's links are namespaced with the module name when it
loads with `Use` (see Projects), so an installed module's links
never collide with the project's own links or with another
module's: query them as `Linked to <module>:<noun> as
<qualification>`.

Module names are one lowercase word: the name is matched
whole-word, and `If` lowercases its condition word, so a
capitalised name never matches. A module line longer than about
8192 bytes is skipped when it is written (the writer works one
line at a time). A module containing the words `pkg-fetch-ok` or
`pkg-fetch-failed` can confuse the install's success check.
