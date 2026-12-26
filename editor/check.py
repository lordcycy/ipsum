#!/usr/bin/env python3
"""Check the Ipsum grammar covers every word in COMMANDS.md.

Compares the grammar's keyword lists against the registry (as read
by generate.py): commands, question words, logic values. A command
missing from the grammar is a failure: run generate.py to rebuild
the grammar from the registry. Also compiles every regex in the
grammar, and cross-checks the registry commands against the
interpreter's own command handlers (informational: the two must
agree, and any difference is reported).

Run from this directory:  python3 check.py
Exit 0 when nothing is missing, 1 otherwise.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from generate import load_registry  # noqa: E402

GRAMMAR = HERE / "syntaxes" / "ipsum.tmLanguage.json"
IPSUM_PY = HERE.parent / "ipsum.py"


def words_from_match(pattern):
    """Pull the alternation words out of a (...|...|...) match regex."""
    groups = re.findall(r"(?:\(\?:)?([A-Za-z]+(?:\|[A-Za-z]+)+)\)", pattern)
    if not groups:
        return set()
    longest = max(groups, key=len)
    return {w for w in longest.split("|") if w}


def iter_regexes(node, out):
    if isinstance(node, dict):
        for key in ("match", "begin", "end"):
            if key in node:
                out.append((key, node[key]))
        for value in node.values():
            iter_regexes(value, out)
    elif isinstance(node, list):
        for value in node:
            iter_regexes(value, out)


def main():
    commands, questions, constants = load_registry()
    grammar = json.loads(GRAMMAR.read_text(encoding="utf-8"))
    repo = grammar["repository"]

    in_grammar_cmds = {w.lower() for w in words_from_match(
        repo["command"]["match"])}
    in_grammar_q = {w.lower() for w in words_from_match(
        repo["question-word"]["match"])}
    in_grammar_const = {w.lower() for w in words_from_match(
        repo["logic-value"]["match"])}

    problems = []

    def compare(name, registry, in_grammar):
        missing = sorted(registry - in_grammar)
        extra = sorted(in_grammar - registry)
        print(f"{name}: registry {len(registry)}, grammar {len(in_grammar)}")
        if missing:
            problems.append(f"{name} missing from grammar: {missing}")
            print(f"  MISSING: {missing}")
        else:
            print("  missing: none")
        if extra:
            print(f"  extra in grammar (not in registry): {extra}")
        return missing

    compare("commands", commands, in_grammar_cmds)
    compare("question words", questions, in_grammar_q)
    compare("logic values", constants, in_grammar_const)

    # Every regex in the grammar must compile.
    regexes = []
    iter_regexes(grammar, regexes)
    bad = []
    for key, pattern in regexes:
        try:
            re.compile(pattern)
        except re.error as exc:
            bad.append((key, pattern, exc))
    print(f"regexes: {len(regexes)} compiled, {len(bad)} bad")
    for key, pattern, exc in bad:
        problems.append(f"regex {key} {pattern!r} does not compile: {exc}")

    # Cross-check: the interpreter's command handlers vs the registry.
    impl = set(re.findall(r"def cmd_([a-z]+)\(", IPSUM_PY.read_text()))
    print(f"interpreter handlers: {len(impl)}")
    only_registry = sorted(commands - impl)
    only_impl = sorted(impl - commands)
    if only_registry:
        print(f"  in registry but no interpreter handler: {only_registry}")
    if only_impl:
        print(f"  interpreter handler but not in registry: {only_impl}")
    if not only_registry and not only_impl:
        print("  registry and interpreter agree exactly")

    if problems:
        print("FAIL")
        for problem in problems:
            print(" -", problem)
        return 1
    print("OK: no command missing")
    return 0


if __name__ == "__main__":
    sys.exit(main())
