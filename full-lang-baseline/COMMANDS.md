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

## Arithmetic and comparison — symbolic questions

Arithmetic and comparison keep their traditional symbolic form,
asked as a question ending in `=?`. The answer is a number for
arithmetic, a truth value for comparison.

| Question | Answer |
|---|---|
| `1+7=?` | 8 |
| `8>6=?` | true |
| `3*4=?` | 12 |
| `10-4=?` | 6 |
| `10/2=?` | 5 |
| `7>9=?` | false |

## Repetition — Loop

| Command | What it does |
|---|---|
| Loop | Repeat a transformation: `Loop(Add post 1)*N` runs it N times. `Loop(Add post 1) until [condition] is [True/False/Both/Neither]` runs it until the condition equals that value. |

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
| open | Open a file or a database. It becomes a list you can work on. A JSON file (one list or object, using up the whole file) becomes its data; any other file becomes a list of its lines, one line per item. A file holding only a JSON string or number is one text line. |
| store | Save the list to a file or a database. `Store bytes [file]` writes the list's numbers as raw bytes instead, in order, with the file executable (mode 0755), so a compiled program runs directly. Every item must be a number 0-255. `Store bytes append [file]` adds the bytes to the end of the file instead of replacing it, so a file can be built piece by piece. |
| copy | Copy a file's bytes onto the end of another file: `Copy [source] to [destination]`. Byte-level, so it works for binary files and files too big to hold as a list. It appends to the destination (creating it, mode 0755). A missing source is a failure. |
| load | Load a list from a file. |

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
| not | Swap both with neither, true with false. |
| and | Maximum knowledge: the most known of the two. |
| or | Minimum knowledge: the least known of the two. |
| if | Branch: `If [condition] = [true(default), false, both, neither], [transformation, block file.t]`. If the condition equals the value (true when not said), run the transformation or the .t file block. |
| neither | The value: nothing known. |
| false | The value: known false. |
| true | The value: known true. |
| both | The value: known true and known false. |

## Web — serving a site

Real HTTP, in both interpreters. A program that is a server opens
its data, links its routes, listens, and serves in a loop:

```
Open dealers.json
Link / to home.t as route
Link /search to search.t as route
Link /dealer to dealer.t as route
Listen 8080
Loop(Serve)*1000000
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
Loop(Serve)*1000000
```

| Limit | What it is | Default | Ceiling | Smallest |
|---|---|---|---|---|
| `request size` | Biggest request, headers + body, in bytes. Over it the visitor gets a 413. | 65536 | 65536 | 1 |
| `connections waiting` | Most connections waiting to be accepted (the listen backlog). Past it the kernel refuses new ones. Read when Listen runs: set it before Listen, or Listen again. | 8 | 128 | 1 |
| `field size` | Most bytes of one decoded field or path piece. A longer one is cut short. | 4095 | 4095 | 1 |
| `request time` | Most seconds a visitor gets from accept to finish a request, then the connection is closed. | 10 | 60 | 1 |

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
