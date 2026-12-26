# emit-76.t: dispatch the commands that start with L.
# The second byte decides: Loop is 111 (o), Link and Linked
# are 105 (i), Length is 101 (e). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 111, emit-loop.t
If 105, emit-l.t
If 101, emit-length.t
[]
