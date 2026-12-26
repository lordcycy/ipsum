# emit-c2.t: dispatch the C commands whose second byte is 111 (o).
# Count, Copy, and Codes share it, so the third byte decides:
# Copy is 112 (p), Count is 117 (u), Codes is 100 (d).
# Leaves the list empty.
Open codes.json
Take rest
Take rest
Take first
If 112, emit-copy.t
If 117, emit-count.t
If 100, emit-codes.t
[]
