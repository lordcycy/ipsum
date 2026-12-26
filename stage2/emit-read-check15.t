# emit-read-check15.t: the name is 15 long. Check byte 5 is 100
# ('d'), which tells emit-dispatch.t from emit-data-addr.t
# (byte 6 'a') and emit-loop-star.t (byte 5 'l'). readname.json
# holds the name. Leaves the list empty.
Open readname.json
Take first
Codes
Store readnamecodes.json
Take rest
Take rest
Take rest
Take rest
Take rest
Take first
If 100, emit-read-check15b.t
[]
