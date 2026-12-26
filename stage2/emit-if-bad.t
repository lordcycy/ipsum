# emit-if-bad.t: a bad If line (no comma, so no transformation).
# The program prints "I do not understand the if: <line>" and a
# newline, then carries on. On entry the working list is the
# single piece (the whole line). line.json holds the line text.
# Layout: jmp over the prefix (5); prefix text + null (29);
# mov rsi, prefix_addr (5); call print_cstr (12);
# jmp over the line text (5); line text + null;
# mov rsi, line_addr (5); call print_cstr (12);
# call print_newline (12).
# The prefix is "I do not understand the if: " (28 chars).
Open line.json
Length
Store iflinelen.json
# prefix_addr = CODE_START + pos + 5.
Open consts.json
Take first
Take rest
Open pos.json
Take answer
Sum
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store ifprefixaddr.json
# jmp over the prefix (5): E9 + 29.
[233, 29, 0, 0, 0]
Store bytes append out.elf
# The prefix bytes + null.
[73, 32, 100, 111, 32, 110, 111, 116, 32, 117, 110, 100, 101, 114, 115, 116, 97, 110, 100, 32, 116, 104, 101, 32, 105, 102, 58, 32, 0]
Store bytes append out.elf
Open pos.json
Store tmp.json
[34]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# mov rsi, prefix_addr (5).
Open ifprefixaddr.json
Read emit-mov-rsi32.t
Open pos.json
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# call print_cstr (12).
Open call-print_cstr.json
Store bytes append out.elf
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# line_addr = CODE_START + pos + 5.
Open consts.json
Take first
Take rest
Open pos.json
Take answer
Sum
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store iflineaddr.json
# jmp over the line text (5): E9 + (line_len + 1).
[233]
Store bytes append out.elf
Open iflinelen.json
Store tmp.json
[1]
Take rest
Open tmp.json
Take answer
Sum
Bytes
Store bytes append out.elf
# The line text + null.
Open line.json
Codes
Store bytes append out.elf
[0]
Store bytes append out.elf
Open pos.json
Store tmp.json
Open iflinelen.json
Take rest
Open tmp.json
Take answer
Sum
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# mov rsi, line_addr (5).
Open iflineaddr.json
Read emit-mov-rsi32.t
Open pos.json
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# call print_cstr (12).
Open call-print_cstr.json
Store bytes append out.elf
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# call print_newline (12).
Open call-print_newline.json
Store bytes append out.elf
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
