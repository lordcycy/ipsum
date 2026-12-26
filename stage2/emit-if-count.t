# emit-if-count.t: the condition is "count". The check is 25
# bytes: mov rax, cur_count (10); mov rax, [rax] (3);
# cmp rax, N (6); jne over the body (6). It jumps when the count
# is not N, so the body runs only when count equals N.
[1]
Store ifdone.json
[25]
Store ifchecksize.json
Read emit-if-body.t
# mov rax, CUR_COUNT_ADDR (10). cur_count is consts item 5.
Open consts.json
Take rest
Take rest
Take rest
Take rest
Take rest
Take first
Read emit-mov-rax.t
Open pos.json
Store tmp.json
[10]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# mov rax, [rax] (3).
[72, 139, 0]
Store bytes append out.elf
Open pos.json
Store tmp.json
[3]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# cmp rax, N (6): opcode, then N as 4 bytes.
[72, 61]
Store bytes append out.elf
Open ifval.json
Bytes
Store bytes append out.elf
Open pos.json
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# jne over the body (6).
[15, 133]
Store bytes append out.elf
Open iflen.json
Bytes
Store bytes append out.elf
Open pos.json
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Copy the body after the check.
Copy ifbody.bin to out.elf
Open pos.json
Store tmp.json
Open iflen.json
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
