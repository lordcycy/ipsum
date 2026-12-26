#!/usr/bin/env python3
"""Generate the Ipsum VS Code TextMate grammar from COMMANDS.md.

The keyword lists in the grammar come from the command registry, so a
new command added to COMMANDS.md shows up in the grammar the next
time this runs -- it cannot silently go unhighlighted.

Run from this directory:  python3 generate.py
Writes: syntaxes/ipsum.tmLanguage.json
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
IPSUM_DIR = HERE.parent
COMMANDS_MD = IPSUM_DIR / "COMMANDS.md"
GRAMMAR_OUT = HERE / "syntaxes" / "ipsum.tmLanguage.json"

# Words that are values, not commands: highlighted as constants.
LOGIC_VALUES = {"neither", "false", "true", "both"}
# First words of question lines: highlighted inside question lines.
QUESTION_WORDS = {"which", "what", "where", "how", "is",
                  "ymd", "year", "month", "day"}

# Table headers whose rows are NOT commands.
SKIP_TABLES = {"command", "question", "limit", "separator", "page", "failure"}
HEADER_RE = re.compile(r"^\|\s*([^|]+?)\s*\|\s*$")


def load_registry(path=COMMANDS_MD):
    """Read COMMANDS.md and return (commands, question_words, constants).

    Every table row's first cell holds a command form; the first word
    of it is the command. Rows skipped: table headers, the arithmetic
    question rows (they start with a digit), route paths (start with
    /), separator words, and the server-limit rows.
    """
    commands, questions, constants = set(), set(), set()
    current_header = None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line.startswith("|"):
            # A non-table line ends the current table.
            if line:
                current_header = None
            continue
        cells = [c.strip().strip("`").strip() for c in line.strip("|").split("|")]
        first = cells[0] if cells else ""
        if not first:
            continue
        low = first.lower()
        if low in SKIP_TABLES:
            current_header = low
            continue
        if current_header in ("limit", "separator", "page", "failure"):
            continue
        if low in ("any other word", '""', '"..."'):
            continue
        if first.startswith("/") or first[0].isdigit():
            continue
        if " " in first and current_header == "question" and "=?" in first:
            continue
        # First word of the form, without a trailing question mark.
        word = re.split(r"[\s\[]", first)[0].rstrip("?").lower()
        if not word or not word.isalpha():
            continue
        if word in LOGIC_VALUES:
            constants.add(word)
        elif word in QUESTION_WORDS:
            questions.add(word)
        else:
            commands.add(word)
    return commands, questions, constants


def cap(word):
    return word[0].upper() + word[1:]


def build_grammar(commands, questions, constants):
    """Build the TextMate grammar dict from the three word sets."""
    cmd_alt = "|".join(cap(w) for w in sorted(commands))
    q_alt = "|".join(sorted(questions))
    const_alt = "|".join(sorted(constants))
    return {
        "name": "Ipsum",
        "scopeName": "source.ipsum",
        "fileTypes": ["ipsum", "t"],
        "patterns": [
            {"include": "#comment-one-line"},
            {"include": "#question"},
            {"include": "#comment-multi-line"},
            {"include": "#string"},
            {"include": "#command"},
            {"include": "#logic-value"},
            {"include": "#number"},
            {"include": "#bracket"},
        ],
        "repository": {
            # A comment is a lowercase line ending in !. A one-line
            # comment is the whole line; a longer one starts here and
            # runs until a line ending in ! (see comment-multi-line).
            "comment-one-line": {
                "match": r"^\s*[a-z].*!\s*$",
                "name": "comment.line.ipsum",
            },
            # A question is a line ending in ?. Arithmetic questions
            # (1+7=?) are the same rule: the = is an operator inside.
            # The whole line is the question scope; numbers, strings,
            # logic values, operators and the question word inside
            # it get their own scopes.
            "question": {
                "begin": r"^(?=.+\?\s*$)",
                "end": r"\?",
                "name": "entity.name.function.ipsum",
                "endCaptures": {
                    "0": {"name": "punctuation.definition.question.ipsum"},
                },
                "patterns": [
                    {"include": "#string"},
                    {"include": "#logic-value"},
                    {"include": "#number"},
                    {"include": "#question-word"},
                    {"match": r"[-+*/%<>=]+",
                     "name": "keyword.operator.ipsum"},
                ],
            },
            # A multi-line comment starts on a lowercase line that is
            # neither a one-line comment nor a question, and ends at
            # the first line ending in !. While open, everything in
            # it is comment scope -- a ? line inside does not end it.
            "comment-multi-line": {
                "begin": r"^\s*([a-z])",
                "beginCaptures": {"1": {"name": "comment.block.ipsum"}},
                "end": r"!\s*$",
                "name": "comment.block.ipsum",
            },
            "string": {
                "match": r'"[^"]*"',
                "name": "string.quoted.double.ipsum",
            },
            # A command is the first word of a line, capitalised.
            # Only words in the registry are commands: a plain word
            # is never highlighted as one. Lowercase first words are
            # comments or questions by the language's own rule, so
            # they are not commands here either.
            "command": {
                "match": r"^\s*(" + cmd_alt + r")\b",
                "captures": {"1": {"name": "keyword.control.ipsum"}},
            },
            "question-word": {
                "match": r"(?i:\b(?:" + q_alt + r")\b)",
                "name": "keyword.control.ipsum",
            },
            "logic-value": {
                "match": r"(?i:\b(?:" + const_alt + r")\b)",
                "name": "constant.language.ipsum",
            },
            "number": {
                "match": r"\b\d{4}-\d{1,2}-\d{1,2}\b|\b\d+(?:\.\d+)?\b",
                "name": "constant.numeric.ipsum",
            },
            "bracket": {
                "match": r"[\[\]()]",
                "name": "punctuation.section.ipsum",
            },
        },
    }


def main():
    commands, questions, constants = load_registry()
    grammar = build_grammar(commands, questions, constants)
    GRAMMAR_OUT.write_text(
        json.dumps(grammar, indent=2) + "\n", encoding="utf-8")
    print(f"commands: {len(commands)}, question words: {len(questions)}, "
          f"logic values: {len(constants)}")
    print(f"wrote {GRAMMAR_OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
