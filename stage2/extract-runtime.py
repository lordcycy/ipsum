#!/usr/bin/env python3
# extract-runtime.py: build runtime.s from the seed interpreter.
# The runtime is the seed with the driver removed: no program file
# reading, no line runner, no dispatch on text, no Loop/If runner,
# no Read, no Run, no web server. What stays is the value model,
# the printing, the helpers, every command routine, the questions,
# the JSON and file work. The extra routines the compiler needs
# live in rt-helpers.s, not here, so re-running this never wipes
# them out.
#
# Run from the stage2 directory. It reads ../seed/seed.s and
# writes runtime.s here.
import re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SEED = HERE.parent / "seed" / "seed.s"
OUT = HERE / "runtime.s"

REMOVE_DRIVER = [
    "_start", "set_prog_dir", "run_program", "run_one_line",
    "run_line", "dispatch_directive", "cmd_unknown",
    "dispatch_table", "run_loop", "run_if", "cmd_run_fn",
    "cmd_read_fn", "read_t_file", "cmd_debug_fn",
]
# The Fetch/Post client stays (cmd_fetch_fn, cmd_post_fn are
# command routines), so its helpers stay too: cli_connect calls
# htons, cli_send_request calls write_all, insert_peer_ip calls
# make_words_value. Dropping them broke the link (Dec 8, 2026:
# the web-server removal predates the client, which still needs
# these three).
REMOVE_WEB = [
    "do_listen", "cmd_listen_fn",
    "cmd_accept_fn", "cmd_write_fn", "cmd_close_fn",
    "cmd_serve_fn", "restore_snapshot", "serve_list_setup",
    "hex_val", "url_decode", "parse_fields",
    "find_header_ci", "req_headers_complete", "req_body_needed",
    "parse_request", "accept_request", "find_route",
    "route_file_exists", "resp_put", "resp_put_cstr",
    "resp_put_num", "send_response",
    # read_request is web-server code too: only cmd_serve_fn and
    # accept_request call it, and both are removed above. Leaving
    # it in broke the link: it defines .Lrr_done, and the
    # compiler's line runner in rt-helpers.s defines .Lrr_done
    # as well. (Dec 9, 2026: found while rebuilding the runtime
    # for the local-time fix.)
    "read_request",
]

lines = SEED.read_text().splitlines(keepends=True)
labels = []
for i, l in enumerate(lines, 1):
    m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*):", l)
    if m:
        labels.append((m.group(1), i))

def span(name):
    names = [n for n, _ in labels]
    idx = names.index(name)
    start = labels[idx][1]
    end = (labels[idx + 1][1] - 1) if idx + 1 < len(labels) else len(lines)
    return start, end

drop = set()
for name in REMOVE_DRIVER + REMOVE_WEB:
    if name not in [n for n, _ in labels]:
        print(f"warning: label {name} not found, skipped", file=sys.stderr)
        continue
    s, e = span(name)
    drop.update(range(s, e + 1))
# Drop the _start header comment block just above _start.
s, _ = span("_start")
j = s - 1
while j >= 1 and lines[j - 1].lstrip().startswith("#"):
    drop.add(j)
    j -= 1
# Drop the .globl _start line (there is no entry point here).
for i, l in enumerate(lines, 1):
    if l.strip() == ".globl _start":
        drop.add(i)

out = [l for i, l in enumerate(lines, 1) if i not in drop]
header = """# runtime.s: the Ipsum runtime for compiled programs.
# This is the seed interpreter with the driver removed: no program
# file reading, no line runner, no dispatch on text, no Loop/If
# runner, no Read, no Run, no web server. What stays is the value
# model, the printing, the helpers, every command routine, the
# questions, the JSON and file work. A compiled program is a short
# machine-code sequence per target line that loads its arguments
# and calls these routines directly. The compiler emits the startup
# code itself (heap, file handles, program directory), so this
# file has no entry point at all: it is a blob of code and data,
# linked to a fixed address, and copied into the output.
#
# Regenerated from seed.s by extract-runtime.py. Do not edit by
# hand: re-run the extraction after seed.s changes. The extra
# routines the compiler needs live in rt-helpers.s, not here.
#
"""
OUT.write_text(header + "".join(out))
print(f"removed {len(drop)} lines; runtime.s now {len(out)} lines")
