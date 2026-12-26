# emit-if-body-directive.t: the transformation is a single
# directive line. Set line.json and words.json to it, then
# dispatch to its emitter. Leaves the list empty.
Open iftransw.json
Join words with space
Store line.json
Open iftransw.json
Store words.json
Read emit-dispatch.t
[]
