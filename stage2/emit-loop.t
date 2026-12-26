# emit-loop.t: compile a Loop line, like Loop(Add post 1)*3 or
# Loop(Add b) until count is 3. It parses the line into the inner
# line and the suffix, then dispatches on the suffix form: "*N"
# is the count form (emit-loop-star.t), "until cond is value" is
# the until form (emit-loop-until.t).
# Parse the Loop line (line.json holds the text).
# Split by "(" to drop the "Loop" head.
Open line.json
Split by "("
Take rest
# Split by ")" to separate the inner line from the suffix.
# Take rest keeps the suffix; the inner line is the last answer.
Split by ")"
Take rest
Store suffix.json
[]
Take answer
Store inner.json
# Dispatch on the suffix form. The suffix is "*N" for the count
# form, or "until cond is value" for the until form. The word
# "until" among the suffix's space-separated words marks the
# until form. A leading * (byte 42) on the first suffix word
# marks the count form. (A first-byte check alone would not do:
# the suffix starts with a space after ")", so its first byte
# is 32, not 117; the word check is spacing-proof.)
Open suffix.json
Split by space
Store suffixpieces.json
If until, emit-loop-until.t
Open suffixpieces.json
Take first
Codes
Take first
If 42, emit-loop-star.t
[]
