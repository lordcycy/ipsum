# emit-list.t: compile a list literal line, like [a, b, c].
# The line's text is laid out as data right after the code, and
# the code calls parse_list_line on it. The layout is: code,
# then a jump over the data, then the data. The code is 32 bytes:
# mov rdi (10) + mov esi (5) + call (12) + jmp (5). The jump
# must come BEFORE the data, so execution skips over the data
# to the next line's code. The emitter leaves the list empty.
# Get the line text and its length.
Open line.json
Length
Store len.json
# Emit mov rdi, DATA_ADDR (code_len is 32: code + jump).
[32]
Read emit-data-addr.t
# Emit mov esi, TEXT_LEN.
Open len.json
Read emit-mov-rsi32.t
# Emit call parse_list_line.
Open call-parse_list_line.json
Store bytes append out.elf
# Emit the jump over the data: E9 then the data length.
[233]
Store bytes append out.elf
Open len.json
Bytes
Store bytes append out.elf
# Emit the data: the line text as bytes.
Open line.json
Codes
Store bytes append out.elf
# Update pos: pos += 32 + data_len.
# (Add appends its words as one nested entry, not a plain
# number, so a constant is added by saving the total, setting
# the list to the constant, and joining them with Take answer.)
Open pos.json
Take rest
Open len.json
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
