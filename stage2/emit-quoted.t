# emit-quoted.t: compile a quoted string line, like "hello".
# The code makes a word value from the inner text (without the
# quotes) and sets the working list to that one value. Layout:
# code (57) + data (the inner bytes). The code is: mov rdi,
# DATA_ADDR (10) + mov esi, INNER_LEN (5) + mov rdx,
# HIST_QUOTED (10) + mov rax, value_new_word (10) + call rax
# (2) + mov rdi, rax (3) + mov rax, rt_set_one (10) + call rax
# (2) + jmp (5) = 57. The data is the line's bytes without the
# first and last byte (the quotes).
# Get the inner bytes (drop the first and last byte).
Open line.json
Codes
Take rest
Reverse
Take rest
Reverse
Store qbytes.json
Count
[]
Take answer
Store qlen.json
# Emit mov rdi, DATA_ADDR (code_len 57).
[57]
Store codelen.json
Read emit-data-addr.t
# Emit mov esi, INNER_LEN.
Open qlen.json
Read emit-mov-rsi32.t
# Emit mov rdx, HIST_QUOTED (consts.json item 3).
Open consts.json
Take rest
Take rest
Take rest
Take first
Read emit-mov-rdx.t
# Emit call value_new_word.
Open call-value_new_word.json
Store bytes append out.elf
# Emit mov rdi, rax (48 89 c7).
[72, 137, 199]
Store bytes append out.elf
# Emit call rt_set_one.
Open call-rt_set_one.json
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
# Update pos: pos += 57 + qlen.
Open pos.json
Take rest
Open qlen.json
Take answer
Sum
Store tmp.json
[57]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
