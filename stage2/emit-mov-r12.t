# emit-mov-r12.t: emit "mov r12, imm64" (10 bytes).
# The working list on entry is [imm], the immediate as one number.
# It writes the 10 bytes to out.elf and leaves the list empty.
# Used for a Loop counter, which lives in r12 because the runtime
# routines preserve the callee-saved registers.
Take rest
[73, 188]
Store bytes append out.elf
[]
Take answer
Bytes
Store bytes append out.elf
[0, 0, 0, 0]
Store bytes append out.elf
[]
