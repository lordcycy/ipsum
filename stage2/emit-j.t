# emit-j.t: dispatch the commands that start with J.
# The working list on entry is [first_byte] (74). The second
# byte decides: Join is 111 (o). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 111, emit-join.t
[]
