# step-lower.t: this line starts with a lowercase letter. By its
# last byte: '?' (63) is a question, compile it normally; '!'
# (33) is a one-line comment, skip it; anything else starts a
# multi-line comment, skip it and set the flag.
# Default: a multi-line comment start (skip, flag set). The two
# overrides below only clear what the default set, so they are
# safe to fall through to.
[1]
Store comment.json
[1]
Store skipflag.json
Open line.json
Codes
Reverse
Take first
If 63, step-lower-q.t
If 33, step-lower-bang.t
[]
