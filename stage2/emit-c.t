# emit-c.t: dispatch the commands that start with C.
# The working list on entry is [first_byte] (67). The second
# byte decides: Count, Copy, and Codes are all 111 (o), so they
# go to emit-c2.t, which tells them apart by the third byte.
# Leaves the list empty.
Open codes.json
Take rest
Take first
If 111, emit-c2.t
[]
