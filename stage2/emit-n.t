# emit-n.t: dispatch the commands that start with N.
# The working list on entry is [first_byte] (78). The second
# byte decides: Not is 111 (o). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 111, emit-not.t
[]
