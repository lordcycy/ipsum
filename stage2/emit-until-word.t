# emit-until-word.t: compile the until form when the condition
# is any word but "count", like Loop(Add red) until red is true.
# Layout is a while loop: a jump to the check first, then the
# inner code, then the check, then a jump back while the
# condition has not reached its target. The check runs BEFORE
# the first run of the inner code, so when the word is already
# in the state the target wants at entry the inner line runs
# zero times, exactly like the interpreters. (The old layout
# was do-while: it ran the inner line once even when the
# condition was already met.)
# The inner line is compiled first, to a temp, through
# emit-if-body.t, so its length is known before the forward
# jump is emitted. The forward jump's displacement is just the
# body length. The check lays the word's text out as data (like
# emit-list.t does for a literal: a jump over the data), calls
# the runtime's word_in_list on it (rdi is the text, rsi is its
# length, rax comes back 1 when the word is found, 0 when not),
# tests rax, and jumps back: je when the target is "true" (jump
# back while the word is NOT found), jne when the target is
# "false" (jump back while it IS found).
# Check code layout, 32 bytes before the data: mov rdi, DATA_ADDR
# (10), mov esi, LEN (5), call word_in_list (12), jmp over the
# data (5). Then the word text, then test rax, rax (3), then the
# conditional jump back (6). pos is tracked after every part.
# Only "true" and "false" are supported as the target; anything
# else is treated as "false". A capital "True" counts as true.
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
# The condition word's length.
Open condword.json
Length
Store wordlen.json
# Emit mov rdi, DATA_ADDR (code_len is 32: code + jump).
[32]
Read emit-data-addr.t
# Emit mov esi, LEN.
Open wordlen.json
Read emit-mov-rsi32.t
# Emit call word_in_list (12 bytes).
Open call-word_in_list.json
Store bytes append out.elf
# Emit the jump over the data: E9, then the data length.
[233]
Store bytes append out.elf
Open wordlen.json
Bytes
Store bytes append out.elf
# Emit the data: the condition word's text as bytes.
Open condword.json
Codes
Store bytes append out.elf
# Update pos: pos += 32 + data_len.
Open pos.json
Take rest
Open wordlen.json
Take answer
Sum
Store tmp.json
[32]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Emit test rax, rax (48 85 C0). pos += 3.
[72, 133, 192]
Store bytes append out.elf
Open pos.json
Store tmp.json
[3]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# Decide je (target true) or jne (target false) by the target
# word's first byte: 116 (t) or 84 (T) is true.
[0]
Store istrue.json
Open targetword.json
Codes
Take first
If 116, emit-until-settrue.t
If 84, emit-until-settrue.t
# Exactly one of the two jumps runs: the flag is 0 or 1.
Open istrue.json
If 1, emit-until-je.t
Open istrue.json
If 0, emit-until-jne.t
# pos += 6 (the jump is 6 bytes either way).
Open pos.json
Store tmp.json
[6]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
