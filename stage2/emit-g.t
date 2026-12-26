# emit-g.t: dispatch the commands that start with G.
# The working list on entry is [first_byte] (71). The second
# byte decides: Gather is 97 (a). Leaves the list empty.
Open codes.json
Take rest
Take first
If 97, emit-gather.t
[]
