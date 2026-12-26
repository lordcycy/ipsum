# Ipsum editor support

Syntax highlighting for Ipsum programs, as a VS Code extension
(a TextMate grammar). VS Code was picked because it is the most
widely used code editor; the grammar file itself is plain TextMate
JSON, so other editors that read TextMate grammars can use it too.
One target, finished, not three half-finished modes.

## Install (VS Code)

1. Copy this `editor` folder somewhere, or open it as a folder.
2. Run `code --install-extension` on a packaged `.vsix`, or for a
   quick local install: copy the folder into
   `~/.vscode/extensions/ipsum-0.1.0/` and restart VS Code.
   (Packaging needs `vsce`; the folder as-is is a working
   extension directory.)
3. Open any `.ipsum` or `.t` file. Ipsum files highlight.

Note: `.t` is also a Perl test extension. If you write Perl, remove
`".t"` from the `extensions` list in `package.json` and reload;
`.ipsum` files are unaffected.

## What it highlights

| Thing | How it looks (default dark theme) |
|---|---|
| Commands: the first word of a line, only words in the registry (`Keep`, `Count`, `Fetch`, `Debug`, ...) | blue, bold |
| Questions: any line ending in `?`, including `1+7=?` | pale yellow line; numbers, operators and the question word (`which`, `what`, `where`, `how`, `is`, `ymd`, ...) inside it keep their own colours |
| Logic values: `neither`, `false`, `true`, `both` | blue |
| Comments: a lowercase line ending in `!`, one line or many (ends at the first line ending in `!`) | green |
| Strings: quoted text `"..."` | orange |
| Numbers and dates: `4`, `3.5`, `2026-12-07` | light green |
| Brackets: `[ ] ( )` | bold |

Only the first word of a line can be a command, and only a word in
the registry counts: plain words (`red`, `car`) are never
highlighted as commands, and a lowercase first word is a comment
or a question by the language's own rule, never a command. The
transformation after the comma in an `If` line is not highlighted;
keep it simple, first word only.

Known limit: quoted text inside an HTML text line (for example the
`"/report"` in an `<a href="/report">` built with `Add`) also
takes string scope, because the string rule is just `"..."`. It is
quoted text, so the colour is not wrong, only broader than a real
Ipsum string.

## Keeping it in step with the language

The keyword lists are generated from the registry, not typed by
hand:

```
python3 generate.py   # rebuild syntaxes/ipsum.tmLanguage.json from COMMANDS.md
python3 check.py      # verify the grammar covers every command in COMMANDS.md
```

`check.py` fails (exit 1) if any registry command, question word
or logic value is missing from the grammar, and also reports
whether the registry agrees with the interpreter's own command
handlers. Run both after any change to `COMMANDS.md`.

`highlight.py` renders a program as HTML with the grammar's rules,
for checking by inspection without opening an editor:

```
python3 highlight.py ../stage1/tests/car.ipsum /tmp/car.html
python3 highlight.py ../registry/home.t /tmp/home.html
```

## Files

- `package.json` — the extension manifest (language `ipsum`).
- `language-configuration.json` — brackets only. Ipsum comments
  have no marker character, so there is no line-comment setting
  to offer.
- `syntaxes/ipsum.tmLanguage.json` — the grammar (generated;
  do not edit by hand, run `generate.py`).
- `generate.py` — reads `../COMMANDS.md`, writes the grammar.
- `check.py` — coverage check: grammar vs registry vs interpreter.
- `highlight.py` — HTML rendering of a program, for inspection.
