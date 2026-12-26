# emit-loop-star.t: compile the *N form of a Loop line, like
# Loop(Add post 1)*3. The inner line is compiled once, wrapped in
# a machine-code counter loop that runs it N times. The counter
# lives in r12 (the runtime routines preserve it). Layout:
# mov r12, N (10), then the inner code, then dec r12 (3) and
# jnz back (6). The jump back is a signed 32-bit displacement
# from the end of the jump to the loop start.
# This is the old emit-loop.t body, moved here unchanged so
# emit-loop.t can dispatch between the *N form and the until form.
# Parse the suffix (suffix.json holds the text after ")").
# The suffix is "*N" for the count form. Split by "*" to get N.
Open suffix.json
Split by "*"
Take rest
Take first
Sum
Store loopn.json
# Emit mov r12, N (10 bytes). pos += 10.
Open loopn.json
Read emit-mov-r12.t
Open pos.json
Store tmp.json
[10]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Record the loop start (the code position of the inner code).
Open pos.json
Store loopstart.json
# Compile the inner line: set line.json and words.json to it,
# then dispatch to its emitter.
Open inner.json
Store line.json
Split by space
Store words.json
Read emit-dispatch.t
# Emit dec r12 (49 FF CC). pos += 3.
[73, 255, 204]
Store bytes append out.elf
Open pos.json
Store tmp.json
[3]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Emit jnz back to the loop start (0F 85 + rel32). rel32 is
# loop_start - (pos + 6). Compute the target (pos + 6) first.
Open pos.json
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store b.json
Open loopstart.json
Store a.json
Read sub.t
Store rel.json
# Emit the jump opcode and the displacement.
[15, 133]
Store bytes append out.elf
Open rel.json
Bytes
Store bytes append out.elf
# pos += 6.
Open pos.json
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
