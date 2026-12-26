# step-freshline.t: this line starts outside a comment. A line
# starting with a lowercase letter (bytes 97-122) is a comment
# start or a question; anything else compiles normally.
# Default: not skipped. A lowercase first byte hands the line
# to step-lower.t, which decides by the last byte.
[0]
Store skipflag.json
Open line.json
Codes
Take first
If 97, step-lower.t
If 98, step-lower.t
If 99, step-lower.t
If 100, step-lower.t
If 101, step-lower.t
If 102, step-lower.t
If 103, step-lower.t
If 104, step-lower.t
If 105, step-lower.t
If 106, step-lower.t
If 107, step-lower.t
If 108, step-lower.t
If 109, step-lower.t
If 110, step-lower.t
If 111, step-lower.t
If 112, step-lower.t
If 113, step-lower.t
If 114, step-lower.t
If 115, step-lower.t
If 116, step-lower.t
If 117, step-lower.t
If 118, step-lower.t
If 119, step-lower.t
If 120, step-lower.t
If 121, step-lower.t
If 122, step-lower.t
[]
