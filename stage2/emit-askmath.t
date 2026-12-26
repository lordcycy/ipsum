# emit-askmath.t: compile an arithmetic question (ends with =?).
# The code calls ask_math with the text minus the trailing =?.
# Layout: code (32) + data (the text without =?). The code is:
# mov rdi, DATA_ADDR (10) + mov esi, TEXT_LEN (5) + call ask_math
# (12) + jmp (5) = 32. The data is the line's bytes without the
# last two bytes (=?), made by reversing, dropping two, reversing.
# Get the line bytes without the trailing =?.
Open line.json
Codes
Reverse
Take rest
Take rest
Reverse
Store qbytes.json
Count
[]
Take answer
Store qlen.json
# Emit mov rdi, DATA_ADDR (code_len 32).
[32]
Store codelen.json
Read emit-data-addr.t
# Emit mov esi, QLEN.
Open qlen.json
Read emit-mov-rsi32.t
# Emit call ask_math.
Open call-ask_math.json
Store bytes append out.elf
# Emit the jump over the data.
[233]
Store bytes append out.elf
Open qlen.json
Bytes
Store bytes append out.elf
# Emit the data.
Open qbytes.json
Store bytes append out.elf
# Update pos: pos += 32 + qlen.
Open pos.json
Take rest
Open qlen.json
Take answer
Sum
Store tmp.json
[32]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
