# emit-k.t: dispatch the commands that start with K.
# The working list on entry is [first_byte] (75). The second
# byte decides: Keep is 101 (e). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 101, emit-keep.t
[]
