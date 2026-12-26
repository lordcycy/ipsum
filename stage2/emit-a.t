# emit-a.t: dispatch the commands that start with A.
# The working list on entry is [first_byte] (65). The second
# byte decides: Add is 100 (d), And is 110 (n). Numbers have
# no case, so If matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 100, emit-add.t
If 110, emit-and.t
[]
