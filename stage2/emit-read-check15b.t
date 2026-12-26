# emit-read-check15b.t: byte 5 was 100 ('d'). Check byte 6 is
# 105 ('i'), which confirms emit-dispatch.t. Leaves the list
# empty.
Open readnamecodes.json
Take rest
Take rest
Take rest
Take rest
Take rest
Take rest
Take first
If 105, emit-read-setflag.t
[]
