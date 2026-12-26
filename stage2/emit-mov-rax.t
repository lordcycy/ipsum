# emit-mov-rax.t: emit "mov rax, imm64" (10 bytes).
# The working list on entry is [imm], the immediate as one number.
# It writes the 10 bytes to out.elf and leaves the list empty.
Take rest
[72, 184]
Store bytes append out.elf
[]
Take answer
Bytes
Store bytes append out.elf
[0, 0, 0, 0]
Store bytes append out.elf
[]
