# emit-sub.t: define the file in readname.json as a subroutine,
# once; the registry records its address. Count the definition
# depth up, dispatch to the level file for this depth (which does
# the work with its own temp files, so a definition nested inside
# this one does not clobber it), then count the depth back down.
# Leaves the list empty.
Open subdepth.json
Store tmp.json
[1]
Take rest
Open tmp.json
Take answer
Sum
Store subdepth.json
Read emit-sub-levels.t
Open subdepth.json
Store a.json
[1]
Store b.json
Read sub.t
Store subdepth.json
[]
