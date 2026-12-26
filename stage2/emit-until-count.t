# emit-until-count.t: compile the until form when the condition
# is "count", like Loop(Add b) until count is 3. Layout is a
# while loop: a jump to the check first, then the inner code,
# then the check, then a jump back while the count has not
# reached N. The check runs BEFORE the first run of the inner
# code, so when the count is already N at entry the inner line
# runs zero times, exactly like the interpreters. (The old
# layout was do-while: it ran the inner line once even when the
# count was already N, which broke self-hosting, because the
# words-setup loop over an empty rest list emitted a bogus
# table entry.)
# The inner line is compiled first, to a temp, through
# emit-if-body.t, so its length is known before the forward
# jump is emitted. The forward jump's displacement is just the
# body length: it jumps from just after the jump to the check,
# which sits right after the body. The check loads the
# runtime's cur_count (the working list's item count, address
# from consts.json index 5) into rax, then compares it with N:
# mov rax, CUR_COUNT_ADDR (10), then mov rax, [rax]
# (48 8B 00, 3), then cmp rax, N (48 83 F8 imm8, 4, N is a
# small number), then jne back (0F 85 + rel32, 6). rel32 is
# loop_start - (pos + 6), computed with sub.t. pos is tracked
# after every emitted byte.
# The target number N comes from targetword.json.
Open targetword.json
Sum
Store loopn.json
# Compile the inner line to a temp, through emit-if-body.t.
# iftransw.json is the inner line's words; ifchecksize.json is
# [5], the size of the forward jump, so the body starts at
# pos + 5. On return iflen.json is [body_len] and
# iftransstart.json is [loop_start].
Open inner.json
Split by space
Store iftransw.json
[5]
Store ifchecksize.json
Read emit-if-body.t
# Emit the forward jump to the check: E9, then rel32.
# rel32 is the body length (iflen.json). pos += 1.
[233]
Store bytes append out.elf
Open pos.json
Store tmp.json
[1]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Emit rel32 (the body length) as 4 bytes. pos += 4.
Open iflen.json
Bytes
Store bytes append out.elf
Open pos.json
Store tmp.json
[4]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Copy the body bytes after the jump. pos += body_len.
Copy ifbody.bin to out.elf
Open pos.json
Store tmp.json
Open iflen.json
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# The loop start is where the body begins.
Open iftransstart.json
Store loopstart.json
# Emit mov rax, CUR_COUNT_ADDR (10 bytes). pos += 10.
# consts.json is [CODE_START, MEMSZ, HIST_WORD, HIST_QUOTED,
# HIST_LIST, CUR_COUNT]: Take rest five times, Take first.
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
# Emit mov rax, [rax] (48 8B 00). pos += 3.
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
# Emit cmp rax, N (48 83 F8 imm8). pos += 4.
[72, 131, 248]
Store bytes append out.elf
Open loopn.json
Store bytes append out.elf
Open pos.json
Store tmp.json
[4]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Emit jne back to the loop start (0F 85 + rel32). rel32 is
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
