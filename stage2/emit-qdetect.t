# emit-qdetect.t: tell an arithmetic question from a regular one.
# The working list on entry is [last_byte] (63, the ?). If the
# second-to-last byte is 61 (=), the line ends with =? and is
# arithmetic; otherwise it is a regular question.
Open line.json
Codes
Reverse
Take rest
Take first
If 61, emit-askmath.t
If count = 1, emit-question.t
[]
