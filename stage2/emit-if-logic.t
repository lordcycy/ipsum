# emit-if-logic.t: the condition is a logic word (true, false,
# both, neither). A logic word is its own value, so the body runs
# only when the condition word equals the value word. Compare
# them by first byte and by length; both must match.
[1]
Store ifdone.json
# First bytes: cond_first - value_first.
Open ifcond.json
Codes
Take first
Store a.json
Open ifval.json
Codes
Take first
Store b.json
Read sub.t
Store ifdiff1.json
# Lengths: cond_len - value_len.
Open ifcond.json
Length
Store a.json
Open ifval.json
Length
Store b.json
Read sub.t
Store ifdiff2.json
# Both diffs must be 0. Check the first, then the second.
Open ifdiff1.json
If 0, emit-if-logic-check2.t
[]
