# emit-t.t: dispatch the commands that start with T.
# The working list on entry is [first_byte] (84). The second
# byte decides: Take is 97 (a). Leaves the list empty.
Open codes.json
Take rest
Take first
If 97, emit-take.t
[]
