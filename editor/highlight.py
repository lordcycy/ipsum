#!/usr/bin/env python3
"""Highlight an Ipsum program as HTML, using the grammar's own rules.

This is the verification tool for the VS Code grammar, not the mode
itself: it applies the same rules (comments, questions, commands,
logic values, strings, numbers, brackets) with plain Python regexes
and renders the result as a small HTML page, so the highlighting
can be checked by inspection without opening an editor.

Usage:  python3 highlight.py <program.ipsum|.t> [out.html]
Prints how many spans of each kind were found.
"""
import html
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from generate import load_registry, cap  # noqa: E402

COMMANDS, QUESTIONS, CONSTANTS = load_registry()

CMD_RE = re.compile(r"^(\s*)(" + "|".join(cap(w) for w in sorted(COMMANDS))
                    + r")\b")
QWORD_RE = re.compile(r"(?i:\b(?:" + "|".join(sorted(QUESTIONS)) + r")\b)")
CONST_RE = re.compile(r"(?i:\b(?:" + "|".join(sorted(CONSTANTS)) + r")\b)")
STRING_RE = re.compile(r'"[^"]*"')
NUMBER_RE = re.compile(r"\b\d{4}-\d{1,2}-\d{1,2}\b|\b\d+(?:\.\d+)?\b")
BRACKET_RE = re.compile(r"[\[\]()]")
OPERATOR_RE = re.compile(r"[-+*/%<>=]+")
ONE_LINE_COMMENT_RE = re.compile(r"^\s*[a-z].*!\s*$")
LOWER_START_RE = re.compile(r"^\s*[a-z]")

# One combined tokenizer for the inside of a line: strings, logic
# values, numbers, brackets, and (inside questions) operators.
INNER_RES = [
    ("string", STRING_RE),
    ("logic", CONST_RE),
    ("number", NUMBER_RE),
    ("bracket", BRACKET_RE),
]
QUESTION_INNER_RES = INNER_RES + [("qword", QWORD_RE),
                                 ("operator", OPERATOR_RE)]


def esc(text):
    return html.escape(text)


def tokenize_inner(text, counts, question=False):
    """Highlight the inside of one line; returns HTML."""
    res = QUESTION_INNER_RES if question else INNER_RES
    out, pos = [], 0
    while pos < len(text):
        best = None
        for kind, rx in res:
            m = rx.search(text, pos)
            if m and (best is None or m.start() < best[0].start()):
                best = (m, kind)
        if best is None:
            out.append(esc(text[pos:]))
            break
        m, kind = best
        if m.start() > pos:
            out.append(esc(text[pos:m.start()]))
        out.append(f'<span class="{kind}">{esc(m.group(0))}</span>')
        counts[kind] += 1
        pos = m.end()
    return "".join(out)


def highlight(source):
    """Highlight a whole program; returns (html_body, counts)."""
    counts = Counter()
    lines, in_comment = [], False
    for raw in source.split("\n"):
        line = raw.rstrip("\n")
        stripped = line.strip()
        if in_comment:
            counts["comment"] += 1
            lines.append(f'<span class="comment">{esc(line)}</span>')
            if stripped.endswith("!"):
                in_comment = False
            continue
        if stripped and LOWER_START_RE.match(line):
            if stripped.endswith("?"):
                counts["question"] += 1
                lines.append(
                    '<span class="question">'
                    + tokenize_inner(line, counts, question=True)
                    + "</span>")
            elif stripped.endswith("!"):
                counts["comment"] += 1
                lines.append(f'<span class="comment">{esc(line)}</span>')
            else:
                # A multi-line comment starts here.
                counts["comment"] += 1
                lines.append(f'<span class="comment">{esc(line)}</span>')
                in_comment = True
            continue
        if stripped.endswith("?"):
            counts["question"] += 1
            lines.append(
                '<span class="question">'
                + tokenize_inner(line, counts, question=True)
                + "</span>")
            continue
        m = CMD_RE.match(line)
        if m:
            counts["command"] += 1
            head = (esc(m.group(1))
                    + f'<span class="command">{esc(m.group(2))}</span>')
            lines.append(head + tokenize_inner(line[m.end():], counts))
            continue
        lines.append(tokenize_inner(line, counts))
    return "\n".join(lines), counts


CSS = """body{font-family:monospace;background:#1e1e1e;color:#d4d4d4;
white-space:pre;padding:1em}
.command{color:#569cd6;font-weight:bold}
.question{color:#dcdcaa}
.qword{color:#569cd6;font-weight:bold}
.comment{color:#6a9955}
.string{color:#ce9178}
.number{color:#b5cea8}
.logic{color:#569cd6}
.bracket{color:#d4d4d4;font-weight:bold}
.operator{color:#d4d4d4}
.legend{color:#888;white-space:normal;font-family:sans-serif}
.legend b{color:#d4d4d4}
"""

LEGEND = ("<p class=legend><b>Legend:</b> "
          '<span class=command>command</span> '
          '<span class=question>question line</span> '
          '<span class=qword>question word</span> '
          '<span class=comment>comment</span> '
          '<span class=string>string</span> '
          '<span class=number>number / date</span> '
          '<span class=logic>logic value</span> '
          '<span class=bracket>bracket</span></p>')


def main(argv):
    if len(argv) < 2:
        print("usage: highlight.py <program> [out.html]")
        return 2
    src = Path(argv[1])
    source = src.read_text(encoding="utf-8")
    body, counts = highlight(source)
    out = Path(argv[2]) if len(argv) > 2 else None
    page = ("<!DOCTYPE html><html><head><meta charset=utf-8><title>"
            + esc(src.name) + "</title><style>" + CSS + "</style></head>"
            "<body>" + LEGEND + "<div>" + body + "</div></body></html>\n")
    if out:
        out.write_text(page, encoding="utf-8")
        print(f"wrote {out}")
    else:
        print(page)
    total = sum(counts.values())
    print(f"{src.name}: {total} spans -- "
          + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
