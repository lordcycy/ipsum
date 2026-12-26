# emit-l.t: dispatch the commands that start with L.
# Link and Linked share their first bytes, so the first word's
# length decides: Link is 4, Linked is 6. words.json holds the
# line's words. Leaves the list empty.
Open words.json
Take first
Length
If 4, emit-link.t
If 6, emit-linked.t
[]
