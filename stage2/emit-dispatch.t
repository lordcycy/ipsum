# emit-dispatch.t: dispatch one line to its emitter, by its kind.
# The working list on entry is the line's words (from words.json);
# line.json holds the line's text. It finds the first byte of the
# first word and picks the emitter. Each emitter leaves the list
# empty when it runs, so later checks do not fire. This is shared
# by step.t (a top-level line) and emit-loop.t (a loop's inner line).
# The first byte of the first word decides the kind.
# Save all the bytes: the S commands need the second byte too.
Open words.json
Take first
Codes
Store codes.json
Take first
# Dispatch. Each emitter leaves the list empty when it runs.
If 91, emit-list.t
If 34, emit-quoted.t
If 73, emit-if.t
If 65, emit-a.t
If 67, emit-c.t
If 70, emit-f.t
If 74, emit-j.t
If 75, emit-k.t
If 76, emit-76.t
If 77, emit-m.t
If 78, emit-n.t
If 79, emit-o.t
If 82, emit-r.t
If 83, emit-s.t
If 84, emit-t.t
If 66, emit-b.t
If 71, emit-g.t
# A line ending with ? is a question (or =? for arithmetic).
# Check the last byte of the line: 63 is ?.
Open line.json
Codes
Reverse
Take first
If 63, emit-qdetect.t
# If none matched, the list still has its one byte (count 1):
# it is a directive or a question.
If count = 1, emit-directive.t
[]
