# emit-sub-lookup-mark.t: the lookup already confirmed the
# file in readname.json IS in the registry, so the working list
# holds exactly one matching entry, the text "name addr". Pull
# the address out of it (split it and take the second word)
# into subaddr.json, and record that the file was found.
# Leaves the list empty.
Take first
Split by space
Take rest
Take first
Store subaddr.json
[1]
Store subfound.json
[]
