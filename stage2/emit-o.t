# emit-o.t: dispatch the commands that start with O.
# The working list on entry is [first_byte] (79). The second
# byte decides: Open is 112 (p), Or is 114 (r). Numbers have
# no case, so If matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 112, emit-open.t
If 114, emit-or.t
[]
