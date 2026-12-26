# emit-f.t: dispatch the commands that start with F.
# The working list on entry is [first_byte] (70). The second
# byte decides: Find is 105 (i). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 105, emit-find.t
If 108, emit-flatten.t
[]
