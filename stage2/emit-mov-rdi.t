# emit-mov-rdi.t: emit "mov rdi, imm64" (10 bytes).
# The working list on entry is [imm], the immediate as one number.
# It writes the 10 bytes to out.elf and leaves the list empty.
# The immediate is a data address (under 4 GB), so its high 4
# bytes are zero.
Take rest
[72, 191]
Store bytes append out.elf
[]
Take answer
Bytes
Store bytes append out.elf
[0, 0, 0, 0]
Store bytes append out.elf
[]
