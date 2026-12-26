# emit-if-body-check.t: the transformation is one word. Check
# whether it ends in ".t": its last byte must be 116 (t) and its
# second-to-last byte 46 (.). On entry the working list is the
# transformation words, [word]. If the last byte is 116, the
# second check runs. Leaves the list empty.
Take first
Codes
Store iftranscodes.json
Reverse
Take first
If 116, emit-if-body-check2.t
[]
