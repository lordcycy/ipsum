# emit-m.t: dispatch the commands that start with M.
# The working list on entry is [first_byte] (77). The second
# byte decides: Match is 97 (a). Numbers have no case, so If
# matches them. Leaves the list empty.
Open codes.json
Take rest
Take first
If 97, emit-match.t
[]
