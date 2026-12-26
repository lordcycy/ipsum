# emit-s.t: dispatch the commands that start with S.
# The working list on entry is [first_byte] (83). The second
# byte decides which S command it is: Show is 104 (h), Say is
# 97 (a), Sort is 111 (o), Store is 116 (t), Split is 112 (p),
# Sum is 117 (u). Numbers have no case, so If matches them.
# This version handles Show only; the rest are added with
# their emitters.
Open codes.json
Take rest
Take first
If 104, emit-show.t
If 97, emit-say.t
If 111, emit-sort.t
If 116, emit-store.t
If 112, emit-split.t
If 117, emit-sum.t
[]
