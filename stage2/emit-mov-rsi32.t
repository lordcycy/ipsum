# emit-mov-rsi32.t: emit "mov esi, imm32" (5 bytes).
# The working list on entry is [imm], a small number (a count or
# a length). It writes the 5 bytes to out.elf and leaves the list
# empty. mov esi zero-extends into rsi.
Take rest
[190]
Store bytes append out.elf
[]
Take answer
Bytes
Store bytes append out.elf
[]
