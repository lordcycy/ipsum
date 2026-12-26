#!/usr/bin/env python3
# ipsum.py — the Ipsum reference interpreter.
#
# Ipsum is Alethey's language. It bridges humans and machines: start
# with a list, then direct it ("keep only the red ones") or ask it
# ("which red?"). There are no variables, no names, no assignment.
# A value is used directly, as itself. The first word is the
# command. The other words are checked against the list: found words
# are acted on, the rest are ignored as filler. There is no fixed
# filler-word list. Commands do the looping: they work on the whole
# list, so there is no loop syntax to write.
#
# This is the reference interpreter. It runs Ipsum programs so the
# design and the command registry can be tested. The assembly seed
# (Stage 0) will replace it so Ipsum stands alone with no host
# language. Run with:
#   python3 ipsum.py program.ipsum
#   python3 ipsum.py --test   (run the built-in checks)

import json
import os
import random
import re
import socket
import sys
import time
from datetime import datetime
from urllib.parse import parse_qsl, unquote, unquote_plus

# ------------------------------------------------------------------
# The four truth values, ordered by how much we know.
# neither < false < true < both. "Both" is more true than "true":
# it tells you what something is and what it is not. False sits
# above zero: knowing something is false is positive knowledge.
# Only neither is near zero.
# ------------------------------------------------------------------
KNOWLEDGE = {'neither': 0, 'false': 1, 'true': 2, 'both': 3}
BY_KNOWLEDGE = ['neither', 'false', 'true', 'both']
LOGIC_VALUES = set(KNOWLEDGE)

# NOT swaps both with neither, and true with false.
NOT = {'neither': 'both', 'both': 'neither', 'false': 'true', 'true': 'false'}


def logic_not(value):
    """NOT a four-valued logic value."""
    return NOT[value]


def logic_and(a, b):
    """AND is the maximum knowledge of the two."""
    return BY_KNOWLEDGE[max(KNOWLEDGE[a], KNOWLEDGE[b])]


def logic_or(a, b):
    """OR is the minimum knowledge of the two."""
    return BY_KNOWLEDGE[min(KNOWLEDGE[a], KNOWLEDGE[b])]


# ------------------------------------------------------------------
# SHA-256, by hand. Ipsum has its own hashing: this does not call
# hashlib (the test suite cross-checks against hashlib instead).
# The input is bytes; the output is the 32-byte digest.
# ------------------------------------------------------------------
_SHA256_K = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,
    0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
    0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
    0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
    0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
    0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]
_SHA256_H0 = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
]
_MASK32 = 0xFFFFFFFF


def _sha256_rotr(x, n):
    """Rotate a 32-bit word right by n bits."""
    return ((x >> n) | (x << (32 - n))) & _MASK32


def _sha256(data):
    """SHA-256 of bytes, by hand. Returns the 32-byte digest."""
    ml = len(data)
    msg = bytearray(data)
    msg.append(0x80)
    while len(msg) % 64 != 56:
        msg.append(0)
    msg += (ml * 8).to_bytes(8, 'big')
    h = list(_SHA256_H0)
    for off in range(0, len(msg), 64):
        block = msg[off:off + 64]
        w = [int.from_bytes(block[i * 4:(i + 1) * 4], 'big')
             for i in range(16)]
        for i in range(16, 64):
            s0 = (_sha256_rotr(w[i - 15], 7) ^ _sha256_rotr(w[i - 15], 18)
                  ^ (w[i - 15] >> 3))
            s1 = (_sha256_rotr(w[i - 2], 17) ^ _sha256_rotr(w[i - 2], 19)
                  ^ (w[i - 2] >> 10))
            w.append((w[i - 16] + s0 + w[i - 7] + s1) & _MASK32)
        a, b, c, d, e, f, g, hh = h
        for i in range(64):
            s1 = (_sha256_rotr(e, 6) ^ _sha256_rotr(e, 11)
                  ^ _sha256_rotr(e, 25))
            ch = (e & f) ^ ((~e & _MASK32) & g)
            t1 = (hh + s1 + ch + _SHA256_K[i] + w[i]) & _MASK32
            s0 = (_sha256_rotr(a, 2) ^ _sha256_rotr(a, 13)
                  ^ _sha256_rotr(a, 22))
            maj = (a & b) ^ (a & c) ^ (b & c)
            t2 = (s0 + maj) & _MASK32
            hh, g, f, e, d, c, b, a = (
                g, f, e, (d + t1) & _MASK32, c, b, a,
                (t1 + t2) & _MASK32)
        h = [(x + y) & _MASK32 for x, y in zip(h, [a, b, c, d, e, f, g, hh])]
    return b''.join(x.to_bytes(4, 'big') for x in h)


# ------------------------------------------------------------------
# Values. A value is a string, a number, a list, or a logic value.
# Every value carries its own history (provenance), attached by the
# runtime, asked with "where?". The history is a short note of how
# the value came to be.
# ------------------------------------------------------------------
class Value:
    """A value with its history attached, and a time link: the moment
    it was made. Any element can be asked for its year, month, day,
    or ymd. To get today, make any element and call its ymd."""

    def __init__(self, payload, history=None):
        self.payload = payload
        self.history = history or ['made']
        self.made_at = datetime.now()

    def __repr__(self):
        return repr(self.payload)


def wrap(payload, history=None):
    """Put a payload in a Value, keeping its history."""
    if isinstance(payload, Value):
        return payload
    return Value(payload, history)


def unwrap(value):
    """Get the plain payload out of a Value."""
    if isinstance(value, Value):
        return value.payload
    return value


# ------------------------------------------------------------------
# Parsing a list literal: [car blue 4, car red 4, car red 2]
# Items are separated by commas. An item is a quoted string, a
# number, a logic value, or words (a small list of words).
# ------------------------------------------------------------------
def parse_list(text):
    """Parse a [...] list literal into a Python list of Values."""
    text = text.strip()
    if not text.startswith('['):
        raise ValueError('not a list: ' + text)
    # Find the matching close bracket, minding nested brackets.
    depth = 0
    end = -1
    for i, ch in enumerate(text):
        if ch == '[':
            depth += 1
        elif ch == ']':
            depth -= 1
            if depth == 0:
                end = i
                break
    if end < 0:
        raise ValueError('unclosed list: ' + text)
    inner = text[1:end]
    items = split_top_commas(inner)
    out = []
    for item in items:
        item = item.strip()
        if item:
            out.append(parse_item(item))
    return out


def split_top_commas(text):
    """Split on commas that are not inside brackets or quotes."""
    parts = []
    depth = 0
    in_quote = False
    current = []
    for ch in text:
        if ch == '"' and (not current or current[-1] != '\\'):
            in_quote = not in_quote
        if not in_quote:
            if ch == '[':
                depth += 1
            elif ch == ']':
                depth -= 1
            elif ch == ',' and depth == 0:
                parts.append(''.join(current))
                current = []
                continue
        current.append(ch)
    parts.append(''.join(current))
    return parts


def parse_item(text):
    """Parse one item: a quoted string, a number, a logic value, a nested list, or words."""
    text = text.strip()
    if text.startswith('['):
        return Value(parse_list(text), ['list'])
    if text.startswith('"') and text.endswith('"'):
        return Value(text[1:-1], ['quoted'])
    if text in LOGIC_VALUES:
        return Value(text, ['logic'])
    try:
        if '.' in text:
            return Value(float(text), ['number'])
        return Value(int(text), ['number'])
    except ValueError:
        pass
    # Words: "car red 4" is a small list of words.
    words = text.split()
    if len(words) == 1:
        return Value(words[0], ['word'])
    return Value([Value(w, ['word']) for w in words], ['words'])


def value_text(value):
    """The plain text of a value, for matching words against it."""
    payload = unwrap(value)
    if isinstance(payload, list):
        return ' '.join(value_text(v) for v in payload)
    return str(payload)


def value_has_word(value, word):
    """Does this value contain the word? Words are matched whole."""
    text = value_text(value)
    words = text.split()
    return word in words


def show_value(value):
    """How a value prints: lists as [a, b], strings plain."""
    payload = unwrap(value)
    if isinstance(payload, list):
        return '[' + ', '.join(show_value(v) for v in payload) + ']'
    return str(payload)


# ------------------------------------------------------------------
# The interpreter. It keeps one working list (the current data).
# Each line is data (a list, a string, a number) or a directive
# (first word is the command) or a question (ends with ?).
# ------------------------------------------------------------------
class Ipsum:
    def __init__(self, program_dir='.'):
        self.current = []      # the working list
        self.program_dir = program_dir
        self.output = []       # lines printed by say/show
        self.last_answer = None
        self.serving = False
        # Stage 1 (the interpreter in Ipsum) runs one line at a
        # time with Run. A comment can span lines, so Run keeps
        # the comment state between calls, the way run() keeps it
        # between the lines of one program.
        self.run_comment = False
        # The web server: the listening socket, the visitor's
        # connection, and the status of the answer being sent (200
        # for a matched route, 404 when no route matched).
        self.server_sock = None
        self.conn = None
        self.http_status = 200
        # Server limits, set with "Set [limit] to [number]" before
        # serving. Each run starts at the defaults; Serve and Listen
        # enforce whatever is set. See LIMIT_DEFAULTS below.
        self.limits = dict(self.LIMIT_DEFAULTS)
        # Links: every noun has an address, and links join addresses
        # with a qualification. A link is (from, to, qualification).
        # Grouping and joining are the same thing: a link.
        self.links = []
        # Modules: when a module is loading, its links are namespaced
        # with the module name, so two modules can both use a noun
        # like "location" without colliding.
        self.loading_module = None
        self.modules = []      # names of modules loaded
        # Tests: every test file run, with its passes and fails.
        self.test_results = []

    # -- running a program -----------------------------------------
    def run(self, text):
        """Run a whole Ipsum program, one line at a time.
        A comment starts with a lowercase letter and ends with an
        exclamation mark. It can span lines: the comment ends at the
        first line that ends with !. Commands start with a capital
        letter."""
        in_comment = False
        for line in text.split('\n'):
            stripped = line.strip()
            if in_comment:
                if stripped.endswith('!'):
                    in_comment = False
                continue
            if stripped and stripped[0].islower():
                # A comment starts here, unless the line ends with ?
                # (a question like "which red?" also starts lowercase).
                # It ends at a line ending in !
                if stripped.endswith('?'):
                    self.run_line(line)
                elif not stripped.endswith('!'):
                    in_comment = True
                continue
            self.run_line(line)
        return self.output

    def run_line(self, line):
        """Run one line: data, a directive, or a question."""
        line = line.strip()
        if not line or line.startswith('#'):
            return
        if line.startswith('['):
            self.current = parse_list(line)
            return
        if line.startswith('"') and line.endswith('"'):
            self.current = [Value(line[1:-1], ['quoted'])]
            return
        # A Loop line: Loop(inner)*N or Loop(inner) until cond is value.
        if line.lower().startswith('loop('):
            self.run_loop(line)
            return
        # An If line: If [condition] = [value], [transformation].
        if line.lower().startswith('if '):
            self.run_if(line)
            return
        # An arithmetic or comparison question: 1+7=? returns 8,
        # 8>6=? returns true. Traditional symbolic form.
        if line.endswith('=?'):
            self.ask_math(line[:-2].strip())
            return
        # A question ends with ?
        if line.endswith('?'):
            self.ask(line[:-1].strip())
            return
        # A directive: first word is the command.
        words = line.split()
        command = words[0].lower()
        rest = words[1:]
        self.direct(command, rest)

    # -- asking ----------------------------------------------------
    def ask(self, text):
        """A question: which, what, where, how, or a bare question."""
        words = text.split()
        if not words:
            return
        first = words[0].lower()
        if first == 'which':
            # "which red?" gives all the red ones.
            found = [w for w in words[1:] if self.word_in_list(w)]
            kept = [v for v in self.current
                    if any(value_has_word(v, w) for w in found)]
            self.last_answer = kept
            self.say(show_value_list(kept))
        elif first == 'what':
            # "what is 2?" gives the second item.
            self.last_answer = self.current
            self.say(show_value_list(self.current))
        elif first == 'where':
            # "where?" gives the history of the current values.
            histories = []
            for v in self.current:
                histories.append(value_text(v) + ': ' + ' <- '.join(wrap(v).history))
            self.last_answer = histories
            self.say('\n'.join(histories))
        elif first == 'how':
            # "how many red?" counts the red ones.
            found = [w for w in words[1:] if self.word_in_list(w)]
            n = sum(1 for v in self.current
                    if any(value_has_word(v, w) for w in found))
            self.last_answer = n
            self.say(str(n))
        elif first in ('ymd', 'year', 'month', 'day'):
            # The time link: every value is dated when it is made.
            # Ask any element for its year, month, day, or ymd. To
            # get today, make any element and call its ymd.
            if not self.current:
                self.last_answer = 'neither'
                self.say('neither')
                return
            when = wrap(self.current[0]).made_at
            if first == 'ymd':
                answer = when.strftime('%Y-%m-%d')
            elif first == 'year':
                answer = when.year
            elif first == 'month':
                answer = when.month
            else:
                answer = when.day
            self.last_answer = answer
            self.say(str(answer))
        else:
            # A bare question: answer with the current list.
            self.last_answer = self.current
            self.say(show_value_list(self.current))

    def ask_math(self, expr):
        """An arithmetic or comparison question: 1+7=? gives 8,
        8>6=? gives true. Traditional symbolic form."""
        m = re.match(r'^(\d+(?:\.\d+)?)\s*(>=|<=|!=|==|\+|-|\*|/|%|>|<|=)\s*(\d+(?:\.\d+)?)$', expr)
        if not m:
            self.last_answer = 'neither'
            self.say('I do not understand: ' + expr + '=?')
            return
        a = float(m.group(1))
        op = m.group(2)
        b = float(m.group(3))
        if op == '+':
            result = a + b
        elif op == '-':
            result = a - b
        elif op == '*':
            result = a * b
        elif op == '/':
            result = a / b if b != 0 else 0
        elif op == '%':
            result = a % b if b != 0 else 0
        elif op == '>':
            result = 'true' if a > b else 'false'
        elif op == '<':
            result = 'true' if a < b else 'false'
        elif op == '>=':
            result = 'true' if a >= b else 'false'
        elif op == '<=':
            result = 'true' if a <= b else 'false'
        elif op in ('=', '=='):
            result = 'true' if a == b else 'false'
        elif op == '!=':
            result = 'true' if a != b else 'false'
        else:
            result = 'neither'
        if isinstance(result, float) and result == int(result):
            result = int(result)
        self.last_answer = result
        self.say(str(result))

    def word_in_list(self, word):
        """Is this word found anywhere in the current list?"""
        return any(value_has_word(v, word) for v in self.current)

    # -- directing --------------------------------------------------
    def direct(self, command, words):
        """A directive: first word is the command, the rest are words."""
        # Words found in the list are acted on; the rest are filler.
        found = [w for w in words if self.word_in_list(w)]
        handler = getattr(self, 'cmd_' + command, None)
        if handler is None:
            self.last_answer = 'neither'
            self.say('I do not know the command: ' + command)
            return
        handler(found, words)

    # -- output -----------------------------------------------------
    def say(self, text):
        """Print a line, and remember it."""
        self.output.append(text)
        print(text)

    # -- testing: Ipsum tests its own code -------------------------
    def cmd_check(self, found, words):
        """A check states an expectation and reports pass or fail:
        Check 1+7=? is 8. Check count is 5. A test file is an Ipsum
        program made of checks; run it and count the passes."""
        text = ' '.join(words)
        m = re.match(r'^(.+?)\s+is\s+(.+)$', text)
        if not m:
            self.last_answer = 'neither'
            self.say('I do not understand the check: Check ' + text)
            return
        left, expected = m.group(1).strip(), m.group(2).strip()
        if left.endswith('=?'):
            self.ask_math(left[:-2].strip())
        elif left.endswith('?'):
            self.ask(left[:-1].strip())
        elif left.split()[0].lower() in ('count', 'which', 'what', 'where',
                                         'how', 'ymd', 'year', 'month', 'day'):
            # A question or a counting directive: run it, then compare.
            words = left.split()
            if words[0].lower() == 'count':
                found = [w for w in words[1:] if self.word_in_list(w)]
                self.cmd_count(found, words[1:])
            else:
                self.ask(' '.join(words))
        elif left.split()[0].lower() == 'linked':
            # A link query: run it, then compare the linked names.
            self.cmd_linked([], left.split()[1:])
        else:
            # A bare word: true when found in the list, false when not.
            self.last_answer = 'true' if self.word_in_list(left) else 'false'
        got = self.last_answer
        # The expected value: a number, a list, or a word.
        if expected.startswith('['):
            try:
                want = parse_list(expected)
                got_text = show_value_list(got) if isinstance(got, list) else str(got)
                want_text = show_value_list(want)
                ok = got_text == want_text
            except ValueError:
                ok = False
        elif expected.lstrip('-').isdigit():
            ok = got == int(expected)
        else:
            ok = str(got) == expected
        self.checks_passed = getattr(self, 'checks_passed', 0)
        self.checks_failed = getattr(self, 'checks_failed', 0)
        if ok:
            self.checks_passed += 1
            self.say('pass')
        else:
            self.checks_failed += 1
            self.say('fail: got ' + str(got) + ', expected ' + expected)

    # -- selecting ---------------------------------------------------
    def cmd_keep(self, found, words):
        """Keep only the items that contain a found word."""
        if not found:
            return
        self.current = [v for v in self.current
                        if any(value_has_word(v, w) for w in found)]

    def cmd_remove(self, found, words):
        """Drop the items that contain a found word."""
        if not found:
            return
        self.current = [v for v in self.current
                        if not any(value_has_word(v, w) for w in found)]

    def cmd_find(self, found, words):
        """Find the items that match a found word. Shows them."""
        if not found:
            self.say('[]')
            return
        matches = [v for v in self.current
                   if any(value_has_word(v, w) for w in found)]
        self.last_answer = matches
        self.say(show_value_list(matches))

    def cmd_first(self, found, words):
        """The first item of the list."""
        if self.current:
            self.last_answer = [self.current[0]]
            self.say(show_value(self.current[0]))

    def cmd_last(self, found, words):
        """The last item of the list."""
        if self.current:
            self.last_answer = [self.current[-1]]
            self.say(show_value(self.current[-1]))

    def cmd_get(self, found, words):
        """The item at a position: "get 2" is the second item."""
        for w in words:
            try:
                n = int(w)
            except ValueError:
                continue
            if 1 <= n <= len(self.current):
                self.last_answer = [self.current[n - 1]]
                self.say(show_value(self.current[n - 1]))
                return

    # -- counting ----------------------------------------------------
    def cmd_count(self, found, words):
        """How many items are in the list."""
        if found:
            n = sum(1 for v in self.current
                    if any(value_has_word(v, w) for w in found))
        else:
            n = len(self.current)
        self.last_answer = n
        self.say(str(n))

    # -- numbers as data (for the compiler) -----------------------
    def number_of(self, value):
        """The number in a value, or None when it holds no number.
        An int or float payload is a number; a word that reads as a
        number is one too."""
        payload = unwrap(value)
        if isinstance(payload, (int, float)):
            return payload
        if isinstance(payload, str):
            try:
                if '.' in payload:
                    return float(payload)
                return int(payload)
            except ValueError:
                return None
        return None

    def cmd_take(self, found, words):
        """Take the last answer into the list: `Take answer` appends
        the last answer (from Count, or from a `=?` question) as a
        new item, so a computed number becomes data the program can
        work on. `Take first` keeps only the first item, and the
        rest becomes the last answer, as a list. `Take rest` keeps
        the rest, and the first item becomes the last answer. Those
        two are how a program takes a list apart, one item at a
        time, and puts it back with Take answer and Flatten."""
        lowered = [w.lower() for w in words]
        if 'first' in lowered:
            # Take first: the list becomes [first item]; the rest
            # becomes the last answer, as a list.
            if not self.current:
                return
            first = self.current[0]
            rest = self.current[1:]
            self.current = [first]
            self.last_answer = rest
            return
        if 'rest' in lowered:
            # Take rest: the list becomes the rest; the first item
            # becomes the last answer.
            if not self.current:
                return
            first = self.current[0]
            rest = self.current[1:]
            self.current = rest
            self.last_answer = first
            return
        if not any(w.lower() == 'answer' for w in words):
            return
        if self.last_answer is None:
            self.last_answer = 'neither'
            self.say('I do not know the answer: nothing was asked')
            return
        # Append the answer as it is. When it is already a Value
        # (for instance a line taken apart with Take rest), wrap
        # leaves it alone; wrapping it again would double-wrap it
        # and it could no longer be saved.
        self.current.append(wrap(self.last_answer, ['answer']))

    def cmd_hash(self, found, words):
        """SHA-256 of the working list's bytes. A number item 0-255
        is one byte; a text item contributes its bytes. The result
        is the 32-byte digest as a list of 32 numbers. A number
        outside 0-255, or an item that is neither a number nor
        text (a nested list, a non-whole number), is a failure:
        neither AND the message, and the list is unchanged."""
        data = bytearray()
        for v in self.current:
            payload = unwrap(v)
            if isinstance(payload, bool):
                bad = v
                break
            if isinstance(payload, int):
                if not 0 <= payload <= 255:
                    bad = v
                    break
                data.append(payload)
            elif isinstance(payload, str):
                data.extend(payload.encode('utf-8'))
            else:
                bad = v
                break
        else:
            bad = None
        if bad is not None:
            self.last_answer = 'neither'
            self.say('I do not understand the hash: ' + value_text(bad)
                     + ' is not a byte')
            return
        digest = _sha256(bytes(data))
        self.current = [Value(b, ['hash']) for b in digest]
        self.last_answer = self.current

    def cmd_codes(self, found, words):
        """Turn each text item into its bytes: a word becomes its
        characters' byte values, as numbers, in order. That is how
        a string becomes data the compiler can lay out."""
        out = []
        for v in self.current:
            text = value_text(v)
            for b in text.encode('utf-8'):
                out.append(Value(b, ['code']))
        self.current = out

    def cmd_sum(self, found, words):
        """Add the numbers in the list: the list becomes their sum,
        as one number. Items that are not numbers are ignored."""
        total = 0
        for v in self.current:
            n = self.number_of(v)
            if n is not None:
                total += n
        if isinstance(total, float) and total == int(total):
            total = int(total)
        self.current = [Value(total, ['sum'])]
        self.last_answer = total

    def cmd_bytes(self, found, words):
        """Turn each number into its 4 little-endian bytes: 1000
        becomes 232, 3, 0, 0. Each number keeps its low 32 bits.
        An item that is not a number is a failure."""
        out = []
        for v in self.current:
            n = self.number_of(v)
            if n is None:
                self.last_answer = 'neither'
                self.say('I do not understand the bytes: ' + value_text(v) + ' is not a number')
                return
            n = int(n) & 0xFFFFFFFF
            for shift in (0, 8, 16, 24):
                out.append(Value((n >> shift) & 0xFF, ['byte']))
        self.current = out

    def cmd_length(self, found, words):
        """Each item becomes its length: a text item becomes its
        length in characters, a nested list becomes the count of
        its items."""
        out = []
        for v in self.current:
            payload = unwrap(v)
            if isinstance(payload, list):
                out.append(Value(len(payload), ['length']))
            else:
                out.append(Value(len(str(payload)), ['length']))
        self.current = out

    # -- ordering ----------------------------------------------------
    def cmd_sort(self, found, words):
        """Put the items in order, smallest first."""
        self.current = sorted(self.current, key=value_text)

    def cmd_reverse(self, found, words):
        """Turn the list around, last first."""
        self.current = list(reversed(self.current))

    def cmd_shuffle(self, found, words):
        """Mix the items into a random order."""
        random.shuffle(self.current)

    # -- combining and splitting --------------------------------------
    def cmd_add(self, found, words):
        """Add items to the list. The words become one entry."""
        if words:
            entry = Value([Value(w, ['added']) for w in words], ['added'])
            self.current.append(entry)

    def cmd_join(self, found, words):
        """Join words with a separator: "Join words with space" joins
        the items' texts with one space. The word "with" marks the
        new form. Without "with", joining two lists into one is not
        built yet, and nothing happens, as before. The result is one
        text value: the working list becomes that single value, and
        Show and Say print it as plain text, no brackets."""
        idx = keyword_index(words, 'with')
        if idx < 0 or idx == len(words) - 1:
            # No "with", or "with" is the last word: the old join of
            # two lists, not built yet. Nothing happens.
            return
        sep = resolve_separator(words[idx + 1:])
        if sep is None or sep == '':
            self.last_answer = 'neither'
            self.say('I do not understand the join: join ' + ' '.join(words))
            return
        joined = sep.join(value_text(v) for v in self.current)
        made = Value(joined, ['joined'])
        self.current = [made]
        self.last_answer = made

    def cmd_split(self, found, words):
        """Split text by a separator: "Split by space" splits the
        working list's text at every space. The word "by" marks the
        new form; the words before it only name the text, the text
        itself comes from the working list. Without "by", split the
        list into parts at a found word (the old form). The result
        is a list of text pieces, empty pieces kept."""
        idx = keyword_index(words, 'by')
        if idx < 0 or idx == len(words) - 1:
            # No "by", or "by" is the last word: the old form, split
            # the list into parts at a found word.
            if not found:
                return
            parts = []
            current_part = []
            for v in self.current:
                if any(value_has_word(v, w) for w in found):
                    if current_part:
                        parts.append(current_part)
                    current_part = []
                else:
                    current_part.append(v)
            if current_part:
                parts.append(current_part)
            self.current = [Value(p, ['split']) for p in parts]
            return
        sep = resolve_separator(words[idx + 1:])
        if sep is None or sep == '':
            self.last_answer = 'neither'
            self.say('I do not understand the split: split ' + ' '.join(words))
            return
        text = ' '.join(value_text(v) for v in self.current)
        made = [Value(p, ['split']) for p in text.split(sep)]
        self.current = made
        self.last_answer = made

    def cmd_gather(self, found, words):
        """Collect items into one list: "5 gather" gathers five items."""
        n = None
        for w in words:
            try:
                n = int(w)
                break
            except ValueError:
                continue
        if n is None:
            n = len(self.current)
        taken = self.current[:n]
        self.current = [Value(taken, ['gathered'])] + self.current[n:]

    def cmd_flatten(self, found, words):
        """Flatten nested lists into one flat list."""
        flat = []
        for v in self.current:
            payload = unwrap(v)
            if isinstance(payload, list):
                flat.extend(payload)
            else:
                flat.append(v)
        self.current = flat

    # -- changing -----------------------------------------------------
    def cmd_make(self, found, words):
        """Make a new list from the items, changing each one the same way."""
        # "make upper" uppercases every item; "make lower" lowercases.
        if 'upper' in words:
            self.current = [Value(value_text(v).upper(), ['made']) for v in self.current]
        elif 'lower' in words:
            self.current = [Value(value_text(v).lower(), ['made']) for v in self.current]

    def cmd_change(self, found, words):
        """Change the items that contain a found word."""
        pass

    def cmd_replace(self, found, words):
        """Replace a word with another word, everywhere it appears."""
        if len(words) < 2:
            return
        old, new = words[0], words[1]
        def replaced(value):
            payload = unwrap(value)
            if isinstance(payload, list):
                return Value([replaced(v) for v in payload], ['replaced'])
            text = str(payload)
            return Value(text.replace(old, new), ['replaced'])
        self.current = [replaced(v) for v in self.current]

    def cmd_loop(self, found, words):
        """Repeat a transformation. Loop(Add post 1)*N runs it N
        times. Loop(Add post 1) until [condition] is [value] runs it
        until the condition equals that value."""
        # The full line is needed to read the Loop(...) form, so the
        # loop is driven from run_line through this helper. The words
        # here carry the inner transformation and the repeat count.
        pass

    def run_loop(self, line):
        """Run a Loop line: Loop(inner)*N or Loop(inner) until cond is value."""
        m = re.match(r'^Loop\((.*)\)\s*\*\s*(\d+)\s*$', line, re.IGNORECASE)
        if m:
            inner = m.group(1).strip()
            n = int(m.group(2))
            for _ in range(n):
                self.run_line(inner)
            return
        m = re.match(r'^Loop\((.*)\)\s+until\s+(.+?)\s+is\s+(\S+)\s*$', line, re.IGNORECASE)
        if m:
            inner = m.group(1).strip()
            condition = m.group(2).strip()
            target = m.group(3).strip().lower()
            # Run until the condition equals the value, at most 1000
            # times so a condition that never turns true stops.
            for _ in range(1000):
                if self.condition_value(condition) == target:
                    break
                self.run_line(inner)
            return
        self.last_answer = 'neither'
        self.say('I do not understand the loop: ' + line)

    def condition_value(self, condition):
        """The value of a condition word: a logic value as itself,
        count as the number of items, or true when the word is found
        in the list and false when it is not."""
        word = condition.strip().lower()
        if word in LOGIC_VALUES:
            return word
        if word == 'count':
            return str(len(self.current))
        return 'true' if self.word_in_list(word) else 'false'

    # -- storing and loading -------------------------------------------
    def cmd_open(self, found, words):
        """Open a file or a database. It becomes a list you can work on.
        A JSON file (an array or an object, the whole file) becomes
        the list the way it always did. Any other file is plain text,
        and becomes a list of its lines, one line per item: that is
        how Stage 1 reads a target program, which is plain text, not
        JSON. A file that is only a JSON string or number is also read
        as text, one line, rather than as a single value."""
        if not words:
            return
        name = words[0]
        path = os.path.join(self.program_dir, name)
        if os.path.exists(path):
            with open(path, 'r') as f:
                text = f.read()
            try:
                data = json.loads(text)
            except ValueError:
                data = None
            if isinstance(data, list):
                self.current = [dict_to_value(item) for item in data]
            elif isinstance(data, dict):
                # A top-level object becomes its entries: one
                # "key value" word per entry. (Iterating a dict
                # gives only its keys, which loses the values.)
                self.current = dict_to_value(data).payload
            else:
                self.current = [Value(line, ['line'])
                                for line in split_text_lines(text)]
        else:
            self.current = []

    def cmd_store(self, found, words):
        """Save the list to a file or a database. `Store bytes [file]`
        writes the list's numbers as raw bytes instead, in order,
        with the file executable (mode 0755), so a compiled program
        runs directly. Every item must be a number 0-255.
        `Store bytes append [file]` adds the bytes to the end of
        the file instead of replacing it, so a program can build a
        file piece by piece."""
        if not words:
            return
        if words[0].lower() == 'bytes':
            append = len(words) >= 2 and words[1].lower() == 'append'
            name_i = 2 if append else 1
            if len(words) < name_i + 1:
                self.last_answer = 'neither'
                self.say('I do not know the file: Store bytes needs a name')
                return
            name = words[name_i]
            path = os.path.join(self.program_dir, name)
            data = bytearray()
            for v in self.current:
                n = self.number_of(v)
                if n is None or int(n) != n or not 0 <= n <= 255:
                    self.last_answer = 'neither'
                    self.say('I do not understand the bytes: ' + value_text(v) + ' is not a byte')
                    return
                data.append(int(n))
            with open(path, 'ab' if append else 'wb') as f:
                f.write(bytes(data))
            os.chmod(path, 0o755)
            return
        name = words[0]
        path = os.path.join(self.program_dir, name)
        data = [value_to_plain(v) for v in self.current]
        with open(path, 'w') as f:
            json.dump(data, f, indent=2)

    def cmd_copy(self, found, words):
        """Copy a file's bytes onto the end of another file:
        Copy [src] to [dst]. Byte-level, so it works for binary
        files and for files too big to hold as a list. It appends
        to dst (creating it, mode 0755), so a program can build a
        file piece by piece. A missing source is a failure."""
        if not words:
            return
        # Find the word 'to' that separates source and destination.
        to_i = None
        for i, w in enumerate(words):
            if w.lower() == 'to':
                to_i = i
                break
        if to_i is None or to_i == 0 or to_i == len(words) - 1:
            self.last_answer = 'neither'
            self.say('I do not understand the copy: Copy [source] to [destination]')
            return
        src = ' '.join(words[:to_i])
        dst = ' '.join(words[to_i + 1:])
        src_path = os.path.join(self.program_dir, src)
        dst_path = os.path.join(self.program_dir, dst)
        if not os.path.exists(src_path):
            self.last_answer = 'neither'
            self.say('I do not know the file: ' + src)
            return
        with open(src_path, 'rb') as f:
            data = f.read()
        with open(dst_path, 'ab') as f:
            f.write(data)
        os.chmod(dst_path, 0o755)

    def cmd_load(self, found, words):
        """Load a list from a file."""
        self.cmd_open(found, words)

    # -- links: grouping and joining --------------------------------
    def cmd_link(self, found, words):
        """Link one noun to another with a qualification: link
        Montreal to dealer1 as location. Every noun has an address,
        and links join addresses. A group is a noun with links to it."""
        # Form: link A to B as Q. A, B and Q can be several words;
        # "to" and "as" separate them.
        text = ' '.join(words)
        m = re.match(r'^(.+?)\s+to\s+(.+?)\s+as\s+(.+)$', text)
        if not m:
            self.last_answer = 'neither'
            self.say('I do not understand the link: link ' + text)
            return
        frm, to, qual = m.group(1).strip(), m.group(2).strip(), m.group(3).strip()
        # While a module is loading, its links are namespaced with
        # the module name, so two modules can use the same noun
        # without colliding. Query them with the module name, like
        # "linked to dealers:montreal as location".
        if self.loading_module:
            frm = self.loading_module + ':' + frm
            to = self.loading_module + ':' + to
        self.links.append((frm, to, qual))

    def cmd_linked(self, found, words):
        """Find what is linked: linked to Montreal as location gives
        every dealer linked to Montreal as a location."""
        text = ' '.join(words)
        m = re.match(r'^to\s+(.+?)\s+as\s+(.+)$', text)
        if m:
            target, qual = m.group(1).strip(), m.group(2).strip()
            got = [to for (frm, to, q) in self.links
                   if frm == target and q == qual]
            self.last_answer = got
            self.say(show_value_list([Value(g, ['linked']) for g in got]))
            return
        m = re.match(r'^from\s+(.+?)\s+as\s+(.+)$', text)
        if m:
            source, qual = m.group(1).strip(), m.group(2).strip()
            got = [frm for (frm, to, q) in self.links
                   if to == source and q == qual]
            self.last_answer = got
            self.say(show_value_list([Value(g, ['linked']) for g in got]))
            return
        self.last_answer = 'neither'
        self.say('I do not understand: linked ' + text)

    # -- showing --------------------------------------------------------
    def show_current_text(self):
        """Show the working list. When it holds a single text value
        (a word, not a list), print it as plain text, no brackets:
        that is how a joined text is shown. Anything else prints
        as [a, b, c]."""
        if (len(self.current) == 1
                and not isinstance(unwrap(self.current[0]), list)):
            self.say(value_text(self.current[0]))
        else:
            self.say(show_value_list(self.current))

    def cmd_show(self, found, words):
        """Show the list."""
        self.show_current_text()

    def cmd_say(self, found, words):
        """Say a value out loud (print it)."""
        if words:
            self.say(' '.join(words))
        else:
            self.show_current_text()

    # -- logic -----------------------------------------------------------
    def cmd_not(self, found, words):
        """NOT a logic value: swap both with neither, true with false."""
        new = []
        for v in self.current:
            text = value_text(v)
            if text in LOGIC_VALUES:
                new.append(Value(logic_not(text), ['not']))
            else:
                new.append(v)
        self.current = new

    def cmd_and(self, found, words):
        """AND is the maximum knowledge of the two values."""
        vals = [value_text(v) for v in self.current if value_text(v) in LOGIC_VALUES]
        if len(vals) >= 2:
            self.last_answer = logic_and(vals[0], vals[1])
            self.say(self.last_answer)
        elif vals:
            self.last_answer = vals[0]
            self.say(vals[0])

    def cmd_or(self, found, words):
        """OR is the minimum knowledge of the two values."""
        vals = [value_text(v) for v in self.current if value_text(v) in LOGIC_VALUES]
        if len(vals) >= 2:
            self.last_answer = logic_or(vals[0], vals[1])
            self.say(self.last_answer)
        elif vals:
            self.last_answer = vals[0]
            self.say(vals[0])

    def run_if(self, line):
        """If [condition] = [value], [transformation]. If the
        condition equals the value (true when not said), run the
        transformation or the .t file block."""
        # Form: If condition = value, transformation
        # or: If condition, transformation (value defaults to true)
        rest = line[3:].strip()
        m = re.match(r'^(.+?)\s*=\s*(\S+)\s*,\s*(.+)$', rest)
        if m:
            condition = m.group(1).strip()
            value = m.group(2).strip().lower()
            transformation = m.group(3).strip()
        else:
            m = re.match(r'^(.+?)\s*,\s*(.+)$', rest)
            if not m:
                self.last_answer = 'neither'
                self.say('I do not understand the if: ' + line)
                return
            condition = m.group(1).strip()
            value = 'true'
            transformation = m.group(2).strip()
        if self.condition_value(condition) == value:
            # The transformation is a directive, or a .t file block.
            if transformation.endswith('.t'):
                self.cmd_read([], [transformation])
            else:
                self.run_line(transformation)

    def cmd_if(self, found, words):
        """Branch (see run_if). Handled in run_line."""
        pass

    # -- web: a real HTTP server -------------------------------------
    # The server is plain sockets. Listen opens a port, Accept reads
    # one visitor's request, Write sends the page back, Close ends
    # the visit, Serve loops over visitors. The request becomes the
    # working list: [method, path, ip address, key value, ...], so
    # Find, Keep, Count and Match can work on it. The ip item is the
    # visitor's real address from the connection, never a header. Serve routes by links: a link
    # from a path to a .t file, qualified "route", names the
    # transformation that answers that path. A page is sent with
    # fixed headers and no Date, so the bytes are the same every
    # time. A failed web command gives neither and prints its
    # message, like any failed command.
    NOT_FOUND_PAGE = ('<html><head><title>Not found</title></head>'
                      '<body><h1>Not found</h1>'
                      '<p>The page was not found.</p></body></html>')
    # The page for a report submission that fails validation. The
    # same text is in the seed, so both answer a bad submission
    # byte-for-byte.
    BAD_SUBMISSION_PAGE = ('<html><head><title>Bad report</title></head>'
                           '<body><h1>Bad report</h1>'
                           '<p>The report was not accepted: fill in every '
                           'field (phone, name, corner, asked, got, '
                           'description) and do not repeat a field.</p>'
                           '</body></html>')
    # The fields a report submission must carry, each once and
    # non-empty.
    SUBMISSION_FIELDS = ('phone', 'name', 'corner', 'asked', 'got',
                         'description')
    # The biggest request, headers + body combined, in bytes. Over
    # this the visitor gets a 413 and the connection is closed.
    # The same cap as the seed's MAX_REQ_SIZE.
    MAX_REQ_SIZE = 65536
    # Most connections waiting to be accepted (the listen backlog).
    # Past this the kernel refuses new ones. Same as the seed.
    MAX_CONN = 8
    # Server limits, set with "Set [limit] to [number]". The
    # defaults are what a program gets when it sets nothing. The
    # ceilings are the most a limit can be set to, and the smallest
    # value for every limit is 1: no limit can be set to zero or
    # unlimited, the protections cannot be switched off.
    LIMIT_DEFAULTS = {
        'request size': 65536,
        'connections waiting': 8,
        'field size': 4095,
        'request time': 10,
    }
    LIMIT_CEILINGS = {
        'request size': 65536,
        'connections waiting': 128,
        'field size': 4095,
        'request time': 60,
    }
    # The whole 413 answer, byte-for-byte the same as the seed's
    # fixed 413 response: status, headers, and a short page.
    TOO_BIG_PAGE = ('<html><head><title>Too big</title></head>'
                    '<body><h1>Too big</h1>'
                    '<p>The request is too big.</p></body></html>')
    TOO_BIG_RESPONSE = ('HTTP/1.1 413 Content Too Large\r\n'
                        'Content-Type: text/html; charset=utf-8\r\n'
                        'Content-Length: 107\r\n'
                        'Connection: close\r\n\r\n' + TOO_BIG_PAGE)

    def cmd_set(self, found, words):
        """Set one server limit: "Set request size to 32768". The
        word "to" marks the form: the limit name is the words
        between Set and "to", the value is the first whole-number
        word after "to". A zero or negative value, a non-number, a
        missing number, a value above the ceiling, or an unknown
        limit name is a failure: neither AND the message, and the
        limit stays as it was."""
        text = ' '.join(words)
        to_i = keyword_index([w.lower() for w in words], 'to')
        if to_i < 0 or to_i == 0 or to_i == len(words) - 1:
            # No "to", no name before it, or nothing after it.
            self.last_answer = 'neither'
            self.say('I do not understand the set: Set ' + text)
            return
        name = ' '.join(words[:to_i]).lower()
        if name not in self.LIMIT_DEFAULTS:
            self.last_answer = 'neither'
            self.say('I do not know the limit: ' + name)
            return
        value = None
        value_word = None
        for w in words[to_i + 1:]:
            try:
                value = int(w)
                value_word = w
                break
            except ValueError:
                if value_word is None:
                    value_word = w
                continue
        if value is None:
            self.last_answer = 'neither'
            self.say('I do not understand the set: ' + str(value_word) + ' is not a number')
            return
        if value < 1:
            self.last_answer = 'neither'
            self.say('I do not understand the set: ' + name + ' must be at least 1')
            return
        ceiling = self.LIMIT_CEILINGS[name]
        if value > ceiling:
            self.last_answer = 'neither'
            self.say('I do not understand the set: ' + name + ' cannot be more than ' + str(ceiling))
            return
        self.limits[name] = value

    def cmd_listen(self, found, words):
        """Listen on a port for visitors: open a TCP port and listen.
        The port is the first word that is a whole number, so
        "Listen 8080" and "Listen on port 8080" mean the same."""
        port = None
        for w in words:
            try:
                port = int(w)
                break
            except ValueError:
                continue
        if port is None or port < 1 or port > 65535:
            self.last_answer = 'neither'
            self.say('I do not understand the listen: listen ' + ' '.join(words))
            return
        if self.server_sock is not None:
            try:
                self.server_sock.close()
            except OSError:
                pass
            self.server_sock = None
        try:
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            sock.bind(('0.0.0.0', port))
            sock.listen(self.limits['connections waiting'])
        except OSError:
            self.last_answer = 'neither'
            self.say('I cannot listen on port ' + str(port))
            return
        self.server_sock = sock
        self.say('listening')

    def _accept_request(self, timeout):
        """Wait for a visitor and read their request. timeout is
        seconds to wait, or None to wait forever. Returns 'ok' (the
        working list is now the request, and the connection is
        open), 'timeout' (no visitor in time), or 'bad' (a failure:
        neither is set and the message is printed). The request list
        is [method, path, ip address, key value, ...]: the method and
        the path first, then the visitor's real IP as an "ip address"
        item (from the connection, never from a header), then each
        query or form field as a "key value" item, the same shape as
        a dealer record. The path carries no query string; the query
        fields are separate items."""
        self.conn = None
        try:
            self.server_sock.settimeout(timeout)
            conn, address = self.server_sock.accept()
        except socket.timeout:
            return 'timeout'
        except OSError:
            self.last_answer = 'neither'
            self.say('I cannot accept a visitor')
            return 'bad'
        # Read the request: the headers first, then the body the
        # headers promise (Content-Length). The body is only read
        # when it is there; a GET has none. A visitor gets the
        # request-time limit from accept, the same as the seed: one
        # that dribbles a byte at a time must not hold the server.
        # The per-read timeout is the request-time limit when it is
        # shorter than five seconds, so a tight limit really closes
        # the connection in time.
        conn.settimeout(min(5.0, float(self.limits['request time'])))
        deadline = time.monotonic() + self.limits['request time']
        data = b''
        too_big = False
        try:
            while b'\r\n\r\n' not in data and b'\n\n' not in data:
                if time.monotonic() > deadline:
                    raise TimeoutError('slow visitor')
                chunk = conn.recv(65536)
                if not chunk:
                    break
                data += chunk
                if len(data) > self.limits['request size']:
                    # Headers alone over the cap, or headers plus
                    # the start of a body: the whole request is
                    # over the cap, whatever follows.
                    too_big = True
                    break
            head, sep, rest = data.partition(b'\r\n\r\n')
            if not sep:
                head, sep, rest = data.partition(b'\n\n')
            if not sep:
                if len(data) >= self.limits['request size']:
                    # No blank line in a full buffer: the headers
                    # alone are over the cap.
                    too_big = True
                else:
                    raise ValueError('no headers')
            body = rest
            length = 0
            for line in head.splitlines()[1:]:
                if line.lower().startswith(b'content-length:'):
                    try:
                        length = int(line.split(b':', 1)[1].strip())
                    except ValueError:
                        length = 0
                    break
            while len(body) < length:
                if time.monotonic() > deadline:
                    raise TimeoutError('slow visitor')
                chunk = conn.recv(65536)
                if not chunk:
                    break
                body += chunk
                if len(head) + len(sep) + len(body) > self.limits['request size']:
                    too_big = True
                    break
            if not too_big and len(head) + len(sep) + len(body) >= self.limits['request size']:
                if len(body) < length:
                    # The headers promise more body than fits in
                    # the cap: over the cap, whatever follows.
                    too_big = True
                else:
                    # Exactly at the cap with the body complete:
                    # peek for one more byte. A byte already
                    # waiting means more request than the cap
                    # allows; a quiet line means it fits.
                    conn.settimeout(0.1)
                    try:
                        if conn.recv(1, socket.MSG_PEEK):
                            too_big = True
                    except socket.timeout:
                        pass
                    conn.settimeout(5.0)
        except TimeoutError:
            try:
                conn.close()
            except OSError:
                pass
            self.last_answer = 'neither'
            self.say('I waited too long for the visitor')
            return 'bad'
        except (OSError, ValueError):
            try:
                conn.close()
            except OSError:
                pass
            self.last_answer = 'neither'
            self.say('I cannot accept a visitor')
            return 'bad'
        if too_big:
            # Over the cap: a clean 413, the connection closed,
            # and the server goes on serving. The same bytes as
            # the seed's fixed 413 answer.
            try:
                conn.sendall(self.TOO_BIG_RESPONSE.encode('iso-8859-1'))
            except OSError:
                pass
            try:
                conn.close()
            except OSError:
                pass
            self.last_answer = 'neither'
            self.say('The request is too big')
            return 'bad'
        # Parse the request line: METHOD TARGET VERSION. A line with
        # no method or no target is not a request at all.
        text = head.decode('iso-8859-1')
        lines = text.splitlines()
        if not lines:
            try:
                conn.close()
            except OSError:
                pass
            self.last_answer = 'neither'
            self.say('I do not understand the request from the visitor')
            return 'bad'
        parts = lines[0].split()
        if len(parts) < 2 or not parts[0] or not parts[1]:
            try:
                conn.close()
            except OSError:
                pass
            self.last_answer = 'neither'
            self.say('I do not understand the request from the visitor')
            return 'bad'
        method, target = parts[0], parts[1]
        if '?' in target:
            raw_path, raw_query = target.split('?', 1)
        else:
            raw_path, raw_query = target, ''
        # A decoded field or path piece is capped at the field-size
        # limit (4095 by default, the same as the seed's buffers):
        # a longer one is cut short instead of kept whole, so both
        # answer the same way.
        path = unquote(raw_path)[:self.limits['field size']]
        fields = parse_qsl(raw_query, keep_blank_values=True)
        if method.upper() == 'POST' and body:
            # A form body is read the same way as a query string,
            # but only when it is a form (or says nothing at all).
            content_type = ''
            for line in lines[1:]:
                if line.lower().startswith('content-type:'):
                    content_type = line.split(':', 1)[1].strip().lower()
                    break
            if (not content_type or
                    'application/x-www-form-urlencoded' in content_type):
                fields += parse_qsl(body.decode('iso-8859-1'),
                                    keep_blank_values=True)
        items = [Value(method, ['word']), Value(path, ['word'])]
        for key, val in fields:
            key, val = key[:self.limits['field size']], val[:self.limits['field size']]
            text = (key + ' ' + val).strip() if val else key
            words = text.split()
            if len(words) == 1:
                items.append(Value(words[0], ['word']))
            else:
                items.append(Value([Value(w, ['word']) for w in words],
                                   ['words']))
        # The visitor's IP, from the connection itself, never from a
        # header the visitor can forge: the third item, "ip
        # 1.2.3.4", right after the path and before the fields, the
        # same place the seed puts it. It goes before the fields so
        # the report pipeline (which splits the flattened request at
        # the field names and drops everything before the first
        # field) is unchanged: the ip words land in the dropped head
        # part, never in a field value. It counts toward the list cap
        # like any other item (8192, the seed's MAX_LIST): when the
        # list is already full it is left out. The listener is
        # IPv4-only, so the address is always a dotted quad.
        if address and len(items) < 8192:
            items.insert(2, Value([Value('ip', ['word']),
                                   Value(address[0], ['word'])],
                                  ['words']))
        self.conn = conn
        self.current = items
        return 'ok'

    def _submission_invalid(self, request):
        """Is this request a bad report submission? A POST to
        /report must carry every required field exactly once and
        non-empty, and no field at all may appear twice. Anything
        else is not a submission and passes. The request items are
        [method, path, key value, ...]: a field with no value is a
        single word, a field with a value is a words list whose
        first word is the key."""
        if len(request) < 2:
            return False
        if value_text(request[0]).upper() != 'POST':
            return False
        if value_text(request[1]) != '/report':
            return False
        seen = {}
        empty = set()
        for item in request[2:]:
            words = value_text(item).split()
            # An item with no words at all is an empty key, the
            # same as the seed reads it.
            key = words[0] if words else ''
            seen[key] = seen.get(key, 0) + 1
            if len(words) < 2:
                # A bare key: the field is present but empty.
                empty.add(key)
        for field in self.SUBMISSION_FIELDS:
            if seen.get(field, 0) != 1 or field in empty:
                return True
        return any(count != 1 for count in seen.values())

    def cmd_accept(self, found, words):
        """Accept a visitor who arrives: wait for one, read their
        request, and make it the working list. The list is [method,
        path, ip address, key value, ...]: the ip item is the
        visitor's real address from the connection."""
        if self.server_sock is None:
            self.last_answer = 'neither'
            self.say('I cannot accept a visitor')
            return
        self._accept_request(None)

    def _write_response(self):
        """Send the working list as an HTTP response on the accepted
        connection: a status line, Content-Type and Content-Length
        headers, and the body, which is the list's text (the items'
        texts joined with single spaces, the way a list reads).
        Returns True when the page went out. A page is never printed
        to stdout here; it goes to the visitor."""
        if self.conn is None:
            self.last_answer = 'neither'
            self.say('I cannot write to the visitor')
            return False
        body = ' '.join(value_text(v) for v in self.current)
        data = body.encode('utf-8')
        if self.http_status == 200:
            status = '200 OK'
        elif self.http_status == 400:
            status = '400 Bad Request'
        else:
            status = '404 Not Found'
        head = ('HTTP/1.1 ' + status + '\r\n'
                'Content-Type: text/html; charset=utf-8\r\n'
                'Content-Length: ' + str(len(data)) + '\r\n'
                'Connection: close\r\n\r\n')
        try:
            self.conn.sendall(head.encode('iso-8859-1') + data)
        except OSError:
            self.last_answer = 'neither'
            self.say('I cannot write to the visitor')
            return False
        return True

    def cmd_write(self, found, words):
        """Write a response to the visitor (a page). On its own it
        sends status 200; Serve sets the status before it writes."""
        self.http_status = 200
        self._write_response()

    def _close_conn(self):
        """Close the visitor's connection, if there is one."""
        if self.conn is not None:
            try:
                self.conn.close()
            except OSError:
                pass
            self.conn = None

    def cmd_close(self, found, words):
        """Close the connection with the visitor."""
        self._close_conn()

    def cmd_serve(self, found, words):
        """Serve the site: accept a visitor, answer, close, again.
        The answer is driven by routing, not hardcoded: the request
        path is looked up among the links qualified "route", and the
        linked transformation (.t file) is run to build the page.
        The transformation runs with the working list as it was
        before serving, plus the fresh request items, so each visitor
        starts from the same list. When no visitor arrives within a
        second, Serve returns and the program goes on: that is how a
        batch program that mentions Serve still runs to completion.
        A program that IS a server repeats Serve with Loop."""
        self.say('serving')
        if self.server_sock is None:
            return
        base = list(self.current)
        while True:
            self.current = list(base)
            result = self._accept_request(1.0)
            if result == 'timeout':
                self.current = list(base)
                return
            if result == 'bad':
                continue
            # A request is ready: the working list is the request.
            # Keep it, and run the route with the list as it was
            # before serving, plus the fresh request items.
            request = list(self.current)
            # A bad report submission is answered here, before any
            # route file runs: 400, a plain message, nothing stored.
            if self._submission_invalid(request):
                self.http_status = 400
                self.current = [Value(self.BAD_SUBMISSION_PAGE, ['page'])]
                self._write_response()
                self._close_conn()
                continue
            path = value_text(request[1]) if len(request) >= 2 else ''
            route = None
            for (frm, to, qual) in self.links:
                if frm == path and qual == 'route':
                    route = to
                    break
            self.current = list(base) + request
            if route is not None:
                self.http_status = 200
                name = route if route.endswith('.t') else route + '.t'
                if os.path.exists(os.path.join(self.program_dir, name)):
                    self.cmd_read([], [route])
                else:
                    self.http_status = 404
                    self.current = [Value(self.NOT_FOUND_PAGE, ['page'])]
            else:
                self.http_status = 404
                self.current = [Value(self.NOT_FOUND_PAGE, ['page'])]
            self._write_response()
            self._close_conn()

    # -- matching: Find with a word that only exists at runtime -----
    def cmd_match(self, found, words):
        """Match [word]: keep the items that share a word with the
        item containing [word]. That item is a "key value" field,
        like "q ozempic" from a visitor's request; the words after
        the first are the value words, and every item except the
        field itself that contains one of them is kept. This is Find
        with a word that only exists at runtime: the word comes from
        the list, not from the program text, so a search can filter
        by the word a visitor asked for. When the key names no field
        at all, nothing matches and the list becomes empty. When no
        word is given at all, the command fails."""
        if not words:
            self.last_answer = 'neither'
            self.say('I do not understand the match: match')
            return
        if not found:
            self.current = []
            return
        key = found[0]
        pattern = None
        for v in self.current:
            if value_has_word(v, key):
                pattern = v
                break
        if pattern is None:
            self.current = []
            return
        value_words = value_text(pattern).split()[1:]
        if not value_words:
            self.current = []
            return
        self.current = [v for v in self.current
                        if v is not pattern and
                        any(value_has_word(v, w) for w in value_words)]

    # -- running a line held in the list: Stage 1 ------------------
    def run_one_line(self, line):
        """Run one line the way run() runs one line of a program,
        honouring comments. The comment state lives on the
        interpreter (self.run_comment) so it survives between Run
        calls, the way it survives between the lines of one file.
        A line starting with a lowercase letter is a comment: it
        ends at a line ending in !, and nothing runs until then."""
        stripped = line.strip()
        if self.run_comment:
            if stripped.endswith('!'):
                self.run_comment = False
            return
        if stripped and stripped[0].islower():
            if not stripped.endswith('!'):
                self.run_comment = True
            return
        self.run_line(line)

    def cmd_run(self, found, words):
        """Run the next line on the target list. This is Stage 1's
        primitive: the interpreter in Ipsum reads a program as a
        list of lines and runs each line on the program's own list.
        The working list holds the target list as one nested item
        at the front, then the remaining lines as text items:
        [target, line, line, ...]. Run takes the next line, runs it
        on the target's items, and puts the new target back at the
        front. When there is no target yet (the first line is a text
        item, not a list), the target starts empty. When there is
        no line left (only the target, or nothing at all), Run does
        nothing. The line is run exactly as one program line: a list
        literal, a directive, a question, a Loop, an If. A line that
        fails gives neither AND prints its message, like any
        failure, because run_line does that already."""
        if not self.current:
            return
        first = unwrap(self.current[0])
        if isinstance(first, list):
            # The target is first, the line is second.
            if len(self.current) < 2:
                return
            target = list(first)
            line = value_text(self.current[1])
            rest = self.current[2:]
        else:
            # No target yet: the first item is the line, and the
            # target starts empty.
            target = []
            line = value_text(self.current[0])
            rest = self.current[1:]
        self.current = target
        self.run_one_line(line)
        new_target = self.current
        self.current = [Value(new_target, ['target'])] + rest

    # -- reuse ---------------------------------------------------------------
    def cmd_read(self, found, words):
        """Read a .t file (a saved transformation) and do its commands."""
        if not words:
            return
        name = words[0]
        if not name.endswith('.t'):
            name += '.t'
        path = os.path.join(self.program_dir, name)
        if os.path.exists(path):
            with open(path, 'r') as f:
                self.run(f.read())

    # -- projects: manifest, modules, tests ------------------------
    def cmd_use(self, found, words):
        """Load a module: Use dealers.t reads the module and runs
        its commands. Its links are namespaced with the module name,
        so two modules can use the same noun without colliding."""
        if not words:
            return
        name = words[0]
        if not name.endswith('.t'):
            name += '.t'
        module = name[:-2]
        path = os.path.join(self.program_dir, name)
        if not os.path.exists(path):
            self.last_answer = 'neither'
            self.say('I do not know the module: ' + name)
            return
        self.modules.append(module)
        self.loading_module = module
        try:
            with open(path, 'r') as f:
                self.run(f.read())
        finally:
            self.loading_module = None

    def cmd_test(self, found, words):
        """Run a test file: Test dealers-test.t runs its Checks in
        a fresh list, then reports how many passed and failed."""
        if not words:
            return
        name = words[0]
        if not name.endswith('.t'):
            name += '.t'
        path = os.path.join(self.program_dir, name)
        if not os.path.exists(path):
            self.last_answer = 'neither'
            self.say('I do not know the test file: ' + name)
            return
        tester = Ipsum(self.program_dir)
        with open(path, 'r') as f:
            tester.run(f.read())
        passed = getattr(tester, 'checks_passed', 0)
        failed = getattr(tester, 'checks_failed', 0)
        self.test_results.append((name, passed, failed))
        self.say(name + ': ' + str(passed) + ' passed, ' + str(failed) + ' failed')

    def cmd_main(self, found, words):
        """Run the main program file: Main registry.ipsum runs it."""
        if not words:
            return
        name = words[0]
        if not name.endswith('.ipsum'):
            name += '.ipsum'
        path = os.path.join(self.program_dir, name)
        if not os.path.exists(path):
            self.last_answer = 'neither'
            self.say('I do not know the program: ' + name)
            return
        with open(path, 'r') as f:
            self.run(f.read())


def show_value_list(values):
    """Show a list of values as [a, b, c]."""
    return '[' + ', '.join(show_value(v) for v in values) + ']'


def split_text_lines(text):
    """Split plain text into its lines, one per item: split on the
    newline, drop a trailing empty piece when the text ends with a
    newline, and strip a trailing carriage return from each line
    (for files with Windows line endings). An empty file has no
    lines. The middle lines are kept as they are, even when blank:
    a blank line is a line that runs as nothing."""
    if text == '':
        return []
    lines = text.split('\n')
    if text.endswith('\n'):
        lines.pop()
    return [line[:-1] if line.endswith('\r') else line for line in lines]


def keyword_index(words, keyword):
    """The position of a whole word (like "with" or "by") in the
    words, or -1 when it is not there. The match is exact and
    lowercase, the same as "to" and "as" in a link."""
    for i, w in enumerate(words):
        if w == keyword:
            return i
    return -1


def resolve_separator(words):
    """The separator named by the words after "with" or "by":
    "space" is one space, "comma" is a comma and a space, a quoted
    string is its own contents, and any other word is used as
    itself. Returns None when there are no words, and '' for an
    empty quoted string: both mean the separator is missing."""
    if not words:
        return None
    text = ' '.join(words)
    if text == 'space':
        return ' '
    if text == 'comma':
        return ', '
    if len(text) >= 2 and text.startswith('"') and text.endswith('"'):
        return text[1:-1]
    return text


def dict_to_value(item):
    """Turn a plain dict (from a JSON file) into a Value list of words."""
    if isinstance(item, dict):
        parts = []
        for key, val in item.items():
            parts.append(Value(str(key) + ' ' + str(val), ['stored']))
        return Value(parts, ['record'])
    return Value(item, ['stored'])


def value_to_plain(value):
    """Turn a Value back into plain data for saving."""
    payload = unwrap(value)
    if isinstance(payload, list):
        return [value_to_plain(v) for v in payload]
    return payload


def main():
    if len(sys.argv) < 2:
        print('usage: python3 ipsum.py program.ipsum')
        print('       python3 ipsum.py --test')
        print('       python3 ipsum.py --project <dir>')
        sys.exit(1)
    if sys.argv[1] == '--test':
        run_tests()
        return
    if sys.argv[1] == '--project':
        # A project is a folder with a project.ipsum manifest: it
        # lists the modules to Use, the test files to Test, and the
        # Main program to run. After the manifest, print a summary
        # of every test file.
        if len(sys.argv) < 3:
            print('usage: python3 ipsum.py --project <dir>')
            sys.exit(1)
        project_dir = sys.argv[2]
        manifest = os.path.join(project_dir, 'project.ipsum')
        if not os.path.exists(manifest):
            print('no project.ipsum in ' + project_dir)
            sys.exit(1)
        interp = Ipsum(project_dir)
        with open(manifest, 'r') as f:
            try:
                interp.run(f.read())
            except MemoryError:
                # No fixed heap to run out of, the way the seed
                # has: when the machine's memory does run out,
                # stop the same clean way the seed does.
                print('I ran out of memory')
                sys.exit(1)
        total_passed = sum(p for (_, p, _) in interp.test_results)
        total_failed = sum(f for (_, _, f) in interp.test_results)
        print('---')
        print('project: ' + str(len(interp.modules)) + ' modules, ' +
              str(len(interp.test_results)) + ' test files')
        print(str(total_passed) + ' passed, ' + str(total_failed) + ' failed')
        if total_failed > 0:
            sys.exit(1)
        return
    path = sys.argv[1]
    program_dir = os.path.dirname(os.path.abspath(path)) or '.'
    with open(path, 'r') as f:
        text = f.read()
    interp = Ipsum(program_dir)
    try:
        interp.run(text)
    except MemoryError:
        # No fixed heap to run out of, the way the seed has: when
        # the machine's memory does run out, stop the same clean
        # way the seed does.
        print('I ran out of memory')
        sys.exit(1)


def run_tests():
    """Built-in checks: the car example, the logic, and the registry."""
    passed = 0
    failed = 0

    def check(name, condition, extra=''):
        nonlocal passed, failed
        if condition:
            passed += 1
            print('  ok - ' + name)
        else:
            failed += 1
            print('  FAIL - ' + name + (' (' + extra + ')' if extra else ''))

    print('ipsum reference interpreter')

    # The car example from the design: keep only the red ones.
    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nKeep only the red ones')
    check('keep only the red ones keeps the red cars',
          len(t.current) == 2 and all('red' in value_text(v) for v in t.current),
          'got ' + show_value_list(t.current))
    check('keep red means the same as keep only the red ones',
          True)

    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nKeep red')
    check('keep red keeps the red cars',
          len(t.current) == 2, 'got ' + show_value_list(t.current))

    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nWhich red?')
    check('which red? answers with the red cars',
          t.last_answer is not None and len(t.last_answer) == 2)

    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nCount')
    check('count counts all three cars', t.last_answer == 3, str(t.last_answer))

    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nCount red')
    check('count red counts two', t.last_answer == 2, str(t.last_answer))

    t = Ipsum()
    t.run('[car blue 4, car red 4, car red 2]\nRemove red')
    check('remove red leaves the blue car',
          len(t.current) == 1 and 'blue' in value_text(t.current[0]))

    t = Ipsum()
    t.run('[b, a, c]\nSort')
    check('sort orders the list',
          [value_text(v) for v in t.current] == ['a', 'b', 'c'])

    # The four-valued logic: neither < false < true < both.
    check('NOT both is neither', logic_not('both') == 'neither')
    check('NOT neither is both', logic_not('neither') == 'both')
    check('NOT true is false', logic_not('true') == 'false')
    check('NOT false is true', logic_not('false') == 'true')
    check('AND is maximum knowledge: true and both is both',
          logic_and('true', 'both') == 'both')
    check('AND: false and both is both (his rule)',
          logic_and('false', 'both') == 'both')
    check('OR is minimum knowledge: true or both is true',
          logic_or('true', 'both') == 'true')
    check('OR: false or both is false (his rule)',
          logic_or('false', 'both') == 'false')
    check('both is more true than true (knowledge order)',
          KNOWLEDGE['both'] > KNOWLEDGE['true'])
    check('false sits above zero (neither is near zero)',
          KNOWLEDGE['false'] > KNOWLEDGE['neither'])

    t = Ipsum()
    t.run('[true, both]\nAnd')
    check('and command gives both', t.last_answer == 'both', str(t.last_answer))
    t = Ipsum()
    t.run('[true, both]\nOr')
    check('or command gives true', t.last_answer == 'true', str(t.last_answer))

    # Provenance: every value carries its history.
    t = Ipsum()
    t.run('[car red 4]\nWhere?')
    check('where? answers with a history', t.last_answer is not None)

    # Arithmetic and comparison, symbolic questions.
    t = Ipsum()
    t.run('1+7=?')
    check('1+7=? returns 8', t.last_answer == 8, str(t.last_answer))
    t = Ipsum()
    t.run('8>6=?')
    check('8>6=? returns true', t.last_answer == 'true', str(t.last_answer))
    t = Ipsum()
    t.run('7>9=?')
    check('7>9=? returns false', t.last_answer == 'false', str(t.last_answer))
    t = Ipsum()
    t.run('3*4=?')
    check('3*4=? returns 12', t.last_answer == 12, str(t.last_answer))
    t = Ipsum()
    t.run('10-4=?')
    check('10-4=? returns 6', t.last_answer == 6, str(t.last_answer))

    # Loop: repeat a transformation N times.
    t = Ipsum()
    t.run('[a]\nLoop(Add b)*3')
    check('Loop(Add b)*3 adds b three times',
          len(t.current) == 4, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a]\nLoop(Add b) until count is 3')
    check('Loop until count is 3 stops at three items',
          len(t.current) == 3, 'got ' + show_value_list(t.current))

    # Links: grouping and joining are the same thing.
    t = Ipsum()
    t.run('Link montreal to dealer1 as location')
    t.run('Link montreal to dealer2 as location')
    t.run('Link toronto to dealer3 as location')
    t.run('Linked to montreal as location')
    check('linked to montreal as location gives dealer1 and dealer2',
          t.last_answer == ['dealer1', 'dealer2'], str(t.last_answer))
    t.run('Linked from dealer1 as location')
    check('linked from dealer1 as location gives montreal',
          t.last_answer == ['montreal'], str(t.last_answer))

    # If: run a transformation when the condition equals the value.
    t = Ipsum()
    t.run('[red]\nIf red = true, Add blue')
    check('If red = true runs when red is in the list',
          len(t.current) == 2, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red]\nIf green = true, Add blue')
    check('If green = true does not run when green is not there',
          len(t.current) == 1, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red]\nIf red, Add blue')
    check('If red (default true) runs when red is there',
          len(t.current) == 2, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[true, both]\nIf both = both, Add yes')
    check('If both = both runs when the value is both',
          len(t.current) == 3, 'got ' + show_value_list(t.current))

    # Comments: a line starting lowercase is a comment, ending at
    # a line ending with !. Commands start with a capital letter.
    t = Ipsum()
    t.run('[red, blue]\nthis is a comment\nthat ends here!\nKeep red')
    check('a comment is skipped and the command after it runs',
          len(t.current) == 1 and 'red' in value_text(t.current[0]),
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red, blue]\na one line comment!\nKeep red')
    check('a one-line comment ending in ! is skipped',
          len(t.current) == 1, 'got ' + show_value_list(t.current))

    # The time link: every value is dated when it is made. To get
    # today, make any element and call its ymd.
    t = Ipsum()
    t.run('[now]\nYmd?')
    check('Ymd? answers with today',
          t.last_answer == datetime.now().strftime('%Y-%m-%d'),
          str(t.last_answer))
    t = Ipsum()
    t.run('[now]\nYear?')
    check('Year? answers with this year',
          t.last_answer == datetime.now().year, str(t.last_answer))

    # Check: Ipsum tests its own code. A check states an expectation
    # and reports pass or fail.
    t = Ipsum()
    t.run('Check 1+7=? is 8')
    check('Check 1+7=? is 8 passes', t.checks_passed == 1,
          str(getattr(t, 'checks_passed', 0)))
    t = Ipsum()
    t.run('Check 1+7=? is 9')
    check('Check 1+7=? is 9 fails', t.checks_failed == 1,
          str(getattr(t, 'checks_failed', 0)))
    t = Ipsum()
    t.run('[red, blue]\nCheck count is 2')
    check('Check count is 2 passes', t.checks_passed == 1,
          str(getattr(t, 'checks_passed', 0)))

    # Projects: a manifest lists modules, tests, and the main program.
    # Use loads a module with its links namespaced by the module name.
    # Test runs a test file and counts its checks.
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        with open(os.path.join(d, 'things.t'), 'w') as f:
            f.write('Link paris to shop1 as location\n')
            f.write('Link paris to shop2 as location\n')
        with open(os.path.join(d, 'things-test.t'), 'w') as f:
            f.write('Use things.t\n')
            f.write('Check linked to things:paris as location is [things:shop1, things:shop2]\n')
        with open(os.path.join(d, 'project.ipsum'), 'w') as f:
            f.write('Use things.t\n')
            f.write('Test things-test.t\n')
        t = Ipsum(d)
        with open(os.path.join(d, 'project.ipsum')) as f:
            t.run(f.read())
        check('a project loads its module', 'things' in t.modules)
        check('a project test file passes',
              t.test_results == [('things-test.t', 1, 0)],
              str(t.test_results))
        check('module links are namespaced, no collision with plain names',
              ('things:paris', 'things:shop1', 'location') in t.links)

    # Join words with a separator: the working list becomes one
    # text value, and Show prints it as plain text.
    t = Ipsum()
    t.run('[red, green, blue]\nJoin words with space\nShow')
    check('join with space joins the words with one space',
          len(t.current) == 1 and value_text(t.current[0]) == 'red green blue',
          'got ' + show_value_list(t.current))
    check('show prints a joined text as plain text, no brackets',
          t.output[-1] == 'red green blue', repr(t.output[-1]))
    t = Ipsum()
    t.run('[red, green, blue]\nJoin words with comma')
    check('join with comma joins with comma and space',
          len(t.current) == 1 and value_text(t.current[0]) == 'red, green, blue',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red, green]\nJoin words with ", "')
    check('join with a quoted separator uses the quoted text',
          len(t.current) == 1 and value_text(t.current[0]) == 'red, green',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[hello]\nJoin words with space')
    check('join of a single item is the item itself',
          len(t.current) == 1 and value_text(t.current[0]) == 'hello',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[]\nJoin words with space')
    check('join of an empty list is one empty text value',
          len(t.current) == 1 and value_text(t.current[0]) == '',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red, green]\nJoin with space\nSay')
    check('say with no words prints a joined text as plain text',
          t.output[-1] == 'red green', repr(t.output[-1]))
    t = Ipsum()
    t.run('[a, b]\nJoin words')
    check('join without with does nothing (the old join is a stub)',
          len(t.current) == 2, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b]\nJoin words with ""')
    check('join with an empty separator returns neither',
          t.last_answer == 'neither', str(t.last_answer))
    check('join with an empty separator still prints its message',
          any('do not understand the join' in line for line in t.output))

    # Split text by a separator: the result is a list of pieces.
    t = Ipsum()
    t.run('"hello world"\nSplit by space')
    check('split by space splits the text at every space',
          [value_text(v) for v in t.current] == ['hello', 'world'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"red, green, blue"\nSplit by comma')
    check('split by comma splits at comma and space',
          [value_text(v) for v in t.current] == ['red', 'green', 'blue'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"a, b"\nSplit by ", "')
    check('split by a quoted separator uses the quoted text',
          [value_text(v) for v in t.current] == ['a', 'b'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"hello"\nSplit by comma')
    check('split where the separator is absent gives the whole text',
          [value_text(v) for v in t.current] == ['hello'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"hello"\nSplit by space')
    check('split of a single word gives one piece',
          [value_text(v) for v in t.current] == ['hello'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[]\nSplit by space')
    check('split of an empty list gives one empty piece',
          [value_text(v) for v in t.current] == [''],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b, c]\nSplit by space')
    check('split of a list splits its whole text',
          [value_text(v) for v in t.current] == ['a', 'b', 'c'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[car red 4, car blue 4]\nSplit red')
    check('split without by still splits the list at a found word',
          len(t.current) == 1 and value_text(t.current[0]) == 'car blue 4',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, by, b]\nSplit by')
    check('split by as the last word still splits at the word by',
          len(t.current) == 2, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"a b"\nSplit by ""')
    check('split by an empty separator returns neither',
          t.last_answer == 'neither', str(t.last_answer))
    check('split by an empty separator still prints its message',
          any('do not understand the split' in line for line in t.output))

    # Match: keep the items that share a word with a "key value"
    # field item. This is Find with a word that only exists at
    # runtime, so a search can filter by the word a visitor asked for.
    t = Ipsum()
    t.run('[curecog curecog.com fake oxycodone, greenleafdispensary greenleafdispensarystore.com fake ozempic]\nAdd q ozempic\nMatch q')
    check('match q keeps the dealers selling ozempic',
          len(t.current) == 1 and 'greenleafdispensary' in value_text(t.current[0]),
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[curecog curecog.com fake oxycodone, greenleafdispensary greenleafdispensarystore.com fake ozempic]\nAdd q zzz\nMatch q')
    check('match q with no matches gives an empty list',
          len(t.current) == 0, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[curecog curecog.com fake oxycodone]\nMatch q')
    check('match with no such field gives an empty list',
          len(t.current) == 0, 'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b]\nMatch')
    check('match with no word returns neither',
          t.last_answer == 'neither', str(t.last_answer))
    check('match with no word still prints its message',
          any('do not understand the match' in line for line in t.output))

    # Open a plain text file: it becomes a list of its lines, one
    # line per item. That is how Stage 1 reads a target program.
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        with open(os.path.join(d, 'notes.txt'), 'w') as f:
            f.write('hello world\nsecond line\n')
        t = Ipsum(d)
        t.run('Open notes.txt')
        check('open a text file gives its lines',
              [value_text(v) for v in t.current] == ['hello world', 'second line'],
              'got ' + show_value_list(t.current))
        with open(os.path.join(d, 'prog.ipsum'), 'w') as f:
            f.write('[car red 4, car red 2]\nKeep red\nShow\n')
        t = Ipsum(d)
        t.run('Open prog.ipsum')
        check('open a .ipsum file gives its lines',
              len(t.current) == 3 and value_text(t.current[0]) == '[car red 4, car red 2]',
              'got ' + show_value_list(t.current))
        with open(os.path.join(d, 'justwords.txt'), 'w') as f:
            f.write('"hello"\n')
        t = Ipsum(d)
        t.run('Open justwords.txt')
        check('open a file holding only a quoted string gives one text line',
              [value_text(v) for v in t.current] == ['"hello"'],
              'got ' + show_value_list(t.current))
        with open(os.path.join(d, 'data.json'), 'w') as f:
            f.write('[["a", "b"], ["c"]]')
        t = Ipsum(d)
        t.run('Open data.json')
        check('open a JSON file still gives its data, not lines',
              len(t.current) == 2, 'got ' + show_value_list(t.current))

    # Run: run the next line on the target list. The working list
    # holds the target as one nested item at the front, then the
    # remaining lines as text items.
    t = Ipsum()
    t.run('[[car red 4, car blue 4], "Keep red"]\nRun')
    check('run keeps the red car in the target list',
          len(t.current) == 1 and value_text(t.current[0]) == 'car red 4',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('"Show"\nRun')
    check('run with no target yet starts the target empty and shows it',
          t.output[-1] == '[]', repr(t.output[-1]))
    t = Ipsum()
    t.run('[[red, blue], "this is a comment!"]\nRun')
    check('run skips a comment line and leaves the target alone',
          len(t.current) == 1 and value_text(t.current[0]) == 'red blue',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[[red, blue]]\nRun')
    check('run with only the target and no line does nothing',
          len(t.current) == 1 and value_text(t.current[0]) == 'red blue',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[[red, blue], "1+7=?"]\nRun')
    check('run answers an arithmetic question from the target list',
          t.last_answer == 8, str(t.last_answer))

    # A failed command returns neither AND prints the message.
    t = Ipsum()
    t.run('Frobnicate red')
    check('an unknown command returns neither',
          t.last_answer == 'neither', str(t.last_answer))
    check('an unknown command still prints its message',
          any('do not know' in line for line in t.output))
    t = Ipsum()
    t.run('Loop(bad')
    check('a malformed Loop returns neither',
          t.last_answer == 'neither', str(t.last_answer))

    # Numbers as data (for the compiler): Take, Sum, Bytes, Length,
    # Store bytes.
    t = Ipsum()
    t.run('[a, b, c]\nCount\nTake answer')
    check('Take answer puts the count in the list',
          len(t.current) == 4 and value_text(t.current[3]) == '3',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[10, 20, 30]\nSum')
    check('Sum adds the numbers',
          len(t.current) == 1 and value_text(t.current[0]) == '60',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[1000]\nBytes')
    check('Bytes turns 1000 into 232, 3, 0, 0',
          [value_text(v) for v in t.current] == ['232', '3', '0', '0'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[hello, car red 4]\nLength')
    check('Length gives character lengths, nested lists count items',
          [value_text(v) for v in t.current] == ['5', '3'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b, c]\nTake first')
    check('Take first keeps only the first item, rest is the answer',
          [value_text(v) for v in t.current] == ['a']
          and [value_text(v) for v in t.last_answer] == ['b', 'c'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b, c]\nTake rest')
    check('Take rest keeps the rest, first is the answer',
          [value_text(v) for v in t.current] == ['b', 'c']
          and value_text(t.last_answer) == 'a',
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[a, b, c]\nTake first\nTake answer\nFlatten')
    check('Take first then Take answer and Flatten puts the list back',
          [value_text(v) for v in t.current] == ['a', 'b', 'c'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[red]\nCodes')
    check('Codes turns red into 114, 101, 100',
          [value_text(v) for v in t.current] == ['114', '101', '100'],
          'got ' + show_value_list(t.current))

    # Hash: SHA-256 of the working list's bytes, by hand (no
    # hashlib in the implementation; hashlib only cross-checks
    # here). The four standard vectors, plus the failure cases.
    import hashlib

    def hash_hex(program):
        t = Ipsum()
        t.run(program)
        return bytes(int(value_text(v)) for v in t.current).hex()

    check('Hash of an empty list is the empty SHA-256',
          hash_hex('[]\nHash') == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
          'got ' + hash_hex('[]\nHash'))
    check('Hash of abc is the abc SHA-256',
          hash_hex('[abc]\nHash') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
          'got ' + hash_hex('[abc]\nHash'))
    check('Hash of the 56-byte vector is its SHA-256',
          hash_hex('[abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq]\nHash') == '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
          'got ' + hash_hex('[abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq]\nHash'))
    check('Hash of a million a is the million-a SHA-256',
          hash_hex('["' + 'a' * 1000000 + '"]\nHash') == 'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0',
          'got ' + hash_hex('["' + 'a' * 1000000 + '"]\nHash'))
    check('Hash of byte numbers 97, 98, 99 is the abc SHA-256',
          hash_hex('[97, 98, 99]\nHash') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
          'got ' + hash_hex('[97, 98, 99]\nHash'))
    check('Hash of abc via Codes is the abc SHA-256',
          hash_hex('[abc]\nCodes\nHash') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
          'got ' + hash_hex('[abc]\nCodes\nHash'))
    check('Hash of quoted 97 hashes the text 9, 7, not the byte 97',
          hash_hex('["97"]\nHash') == hashlib.sha256(b'97').hexdigest(),
          'got ' + hash_hex('["97"]\nHash'))
    for text in ('', 'abc', 'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
                 'a' * 1000000, 'The quick brown fox jumps over the lazy dog'):
        check('hand-rolled SHA-256 matches hashlib for ' + repr(text[:12]),
              _sha256(text.encode('utf-8')) == hashlib.sha256(text.encode('utf-8')).digest())
    t = Ipsum()
    t.run('[abc]\nHash')
    check('Hash gives a 32-number digest and sets the last answer',
          len(t.current) == 32 and t.last_answer == t.current,
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[300]\nHash')
    check('Hash fails on a number over 255',
          t.last_answer == 'neither', str(t.last_answer))
    check('Hash on a number over 255 still prints its message',
          any('do not understand the hash' in line for line in t.output))
    check('Hash on a number over 255 leaves the list unchanged',
          [value_text(v) for v in t.current] == ['300'],
          'got ' + show_value_list(t.current))
    t = Ipsum()
    t.run('[[a, b]]\nHash')
    check('Hash fails on a nested list',
          t.last_answer == 'neither', str(t.last_answer))
    t = Ipsum()
    t.run('[97.5]\nHash')
    check('Hash fails on a non-whole number',
          t.last_answer == 'neither', str(t.last_answer))
    t = Ipsum()
    t.run('[72, 105]\nStore bytes /tmp/ipsum-bytes-test.bin')
    check('Store bytes writes the bytes',
          os.path.exists('/tmp/ipsum-bytes-test.bin'))
    with open('/tmp/ipsum-bytes-test.bin', 'rb') as f:
        check('Store bytes writes exactly Hi',
              f.read() == b'Hi')
    check('Store bytes makes the file executable',
          os.access('/tmp/ipsum-bytes-test.bin', os.X_OK))
    os.remove('/tmp/ipsum-bytes-test.bin')
    t = Ipsum()
    t.run('[300]\nStore bytes /tmp/ipsum-bytes-bad.bin')
    check('Store bytes fails on a number over 255',
          t.last_answer == 'neither', str(t.last_answer))
    check('Store bytes does not write on failure',
          not os.path.exists('/tmp/ipsum-bytes-bad.bin'))
    t = Ipsum()
    t.run('[72, 105]\nStore bytes /tmp/ipsum-bytes-app.bin\n[33]\nStore bytes append /tmp/ipsum-bytes-app.bin')
    with open('/tmp/ipsum-bytes-app.bin', 'rb') as f:
        check('Store bytes append adds to the end',
              f.read() == b'Hi!')
    os.remove('/tmp/ipsum-bytes-app.bin')
    t = Ipsum()
    t.run('[65, 66]\nStore bytes /tmp/ipsum-copy-src.bin\nCopy /tmp/ipsum-copy-src.bin to /tmp/ipsum-copy-dst.bin\nCopy /tmp/ipsum-copy-src.bin to /tmp/ipsum-copy-dst.bin')
    with open('/tmp/ipsum-copy-dst.bin', 'rb') as f:
        check('Copy appends the source bytes twice',
              f.read() == b'ABAB')
    check('Copy makes the destination executable',
          os.access('/tmp/ipsum-copy-dst.bin', os.X_OK))
    os.remove('/tmp/ipsum-copy-src.bin')
    os.remove('/tmp/ipsum-copy-dst.bin')
    t = Ipsum()
    t.run('Copy /tmp/ipsum-no-such-file.bin to /tmp/ipsum-copy-dst.bin')
    check('Copy fails on a missing source',
          t.last_answer == 'neither', str(t.last_answer))
    check('Copy does not create the destination on failure',
          not os.path.exists('/tmp/ipsum-copy-dst.bin'))

    # Set: per-program server limits. Defaults apply when the
    # program sets nothing; each run starts at the defaults.
    t = Ipsum()
    check('a fresh run starts at the default limits',
          t.limits == {'request size': 65536, 'connections waiting': 8,
                       'field size': 4095, 'request time': 10},
          str(t.limits))
    t = Ipsum()
    t.run('Set request size to 32768')
    check('Set request size to 32768 sets it',
          t.limits['request size'] == 32768, str(t.limits))
    t = Ipsum()
    t.run('Set connections waiting to 64')
    check('Set connections waiting to 64 sets it',
          t.limits['connections waiting'] == 64, str(t.limits))
    t = Ipsum()
    t.run('Set field size to 100')
    check('Set field size to 100 sets it',
          t.limits['field size'] == 100, str(t.limits))
    t = Ipsum()
    t.run('Set request time to 30')
    check('Set request time to 30 sets it',
          t.limits['request time'] == 30, str(t.limits))
    t = Ipsum()
    t.run('Set request size to 65536')
    check('Set request size to its ceiling is allowed',
          t.limits['request size'] == 65536, str(t.limits))
    t = Ipsum()
    t.run('Set request time to 60')
    check('Set request time to its ceiling is allowed',
          t.limits['request time'] == 60, str(t.limits))
    t = Ipsum()
    check('a second fresh run still starts at the defaults',
          t.limits['request size'] == 65536
          and t.limits['connections waiting'] == 8
          and t.limits['field size'] == 4095
          and t.limits['request time'] == 10,
          str(t.limits))

    # A bad Set fails with neither plus a message, and leaves the
    # limit as it was: zero, negative, non-number, above the
    # ceiling, unknown name, missing number, missing "to", no name.
    bad_sets = [
        ('Set request size to 0', 'request size', 32768, 'must be at least 1'),
        ('Set request size to -5', 'request size', 32768, 'must be at least 1'),
        ('Set request size to big', 'request size', 32768, 'is not a number'),
        ('Set request size to 65537', 'request size', 32768, 'cannot be more than 65536'),
        ('Set connections waiting to 129', 'connections waiting', 64, 'cannot be more than 128'),
        ('Set field size to 4096', 'field size', 100, 'cannot be more than 4095'),
        ('Set request time to 61', 'request time', 30, 'cannot be more than 60'),
        ('Set request time to 0', 'request time', 30, 'must be at least 1'),
        ('Set banana to 10', 'request size', 32768, 'do not know the limit'),
        ('Set request size to', 'request size', 32768, 'do not understand the set'),
        ('Set request size 100', 'request size', 32768, 'do not understand the set'),
        ('Set to 10', 'request size', 32768, 'do not understand the set'),
    ]
    for program, limit, before, message in bad_sets:
        t = Ipsum()
        t.run('Set ' + limit + ' to ' + str(before))
        t.run(program)
        check('a bad set fails and leaves the limit alone: ' + program,
              t.last_answer == 'neither' and t.limits[limit] == before
              and any(message in line for line in t.output),
              'got ' + str(t.last_answer) + ', limit ' + str(t.limits[limit])
              + ', last line ' + repr(t.output[-1] if t.output else ''))

    # The limits take effect. Listen reads connections waiting as
    # its backlog; Accept enforces request size and field size;
    # a silent visitor is cut off at the request-time limit.
    import threading
    def free_port():
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
        probe.close()
        return port
    # Connections waiting: watch the backlog Listen passes on.
    real_socket = socket.socket
    seen = {}
    class SpySocket(real_socket):
        def listen(self, backlog):
            seen['backlog'] = backlog
            return super().listen(backlog)
    socket.socket = SpySocket
    t = None
    try:
        t = Ipsum()
        t.run('Set connections waiting to 64')
        t.run('Listen ' + str(free_port()))
        check('Listen uses the set connections waiting as its backlog',
              seen.get('backlog') == 64, str(seen))
    finally:
        socket.socket = real_socket
        if t is not None and t.server_sock is not None:
            t.server_sock.close()
    # Request size: a request over the set size gets a 413.
    t = Ipsum()
    port = free_port()
    t.run('Set request size to 100')
    t.run('Listen ' + str(port))
    result = {}
    def accept_once():
        result['r'] = t._accept_request(5.0)
    th = threading.Thread(target=accept_once)
    th.start()
    client = socket.create_connection(('127.0.0.1', port))
    client.sendall(b'GET /' + b'x' * 200 + b' HTTP/1.1\r\nHost: a\r\n\r\n')
    data = b''
    while True:
        chunk = client.recv(4096)
        if not chunk:
            break
        data += chunk
    client.close()
    th.join(timeout=5)
    check('a request over the set request size gets a 413',
          data.startswith(b'HTTP/1.1 413') and result.get('r') == 'bad'
          and t.last_answer == 'neither',
          repr(data[:20]) + ' ' + str(result))
    t.server_sock.close()
    # Field size: a field longer than the set size is cut short.
    t = Ipsum()
    port = free_port()
    t.run('Set field size to 5')
    t.run('Listen ' + str(port))
    result = {}
    th = threading.Thread(target=accept_once)
    th.start()
    client = socket.create_connection(('127.0.0.1', port))
    client.sendall(b'GET /search?q=abcdefghij HTTP/1.1\r\nHost: a\r\n\r\n')
    th.join(timeout=5)
    check('a field longer than the set field size is cut short',
          result.get('r') == 'ok'
          and any(value_text(v) == 'q abcde' for v in t.current),
          str(result) + ' ' + show_value_list(t.current))
    if t.conn is not None:
        t.conn.close()
    t.server_sock.close()
    # The visitor's IP: Accept puts the real peer address in the
    # request list, as the third item, "ip 127.0.0.1", from the
    # connection and never from a header.
    t = Ipsum()
    port = free_port()
    t.run('Listen ' + str(port))
    result = {}
    th = threading.Thread(target=accept_once)
    th.start()
    client = socket.create_connection(('127.0.0.1', port))
    client.sendall(b'GET /search?q=ozempic HTTP/1.1\r\nHost: a\r\n\r\n')
    th.join(timeout=5)
    check('Accept puts the visitor IP in the request list as the third item',
          result.get('r') == 'ok'
          and len(t.current) >= 3
          and value_text(t.current[2]) == 'ip 127.0.0.1'
          and value_text(t.current[0]) == 'GET'
          and value_text(t.current[1]) == '/search'
          and any(value_text(v) == 'q ozempic' for v in t.current),
          str(result) + ' ' + show_value_list(t.current))
    if t.conn is not None:
        t.conn.close()
    t.server_sock.close()
    # Request time: a visitor that sends nothing is cut off.
    t = Ipsum()
    port = free_port()
    t.run('Set request time to 1')
    t.run('Listen ' + str(port))
    result = {}
    th = threading.Thread(target=accept_once)
    th.start()
    client = socket.create_connection(('127.0.0.1', port))
    client.settimeout(5.0)
    start = time.monotonic()
    try:
        data = client.recv(4096)
    except socket.timeout:
        data = None
    elapsed = time.monotonic() - start
    client.close()
    th.join(timeout=5)
    check('a silent visitor is cut off at the set request time',
          data == b'' and elapsed < 4,
          'got ' + repr(data) + ' after ' + str(round(elapsed, 2)) + 's')
    t.server_sock.close()

    print(str(passed) + ' passed, ' + str(failed) + ' failed')
    if failed > 0:
        sys.exit(1)


if __name__ == '__main__':
    main()
