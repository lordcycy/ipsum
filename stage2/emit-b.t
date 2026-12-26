# emit-b.t: dispatch the commands that start with B.
# The working list on entry is [first_byte] (66). The second
# byte decides: Bytes is 121 (y). Leaves the list empty.
Open codes.json
Take rest
Take first
If 121, emit-bytes.t
[]
