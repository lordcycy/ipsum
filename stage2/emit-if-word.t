# emit-if-word.t: the condition is a word. The check is
# 41 + word_len bytes: jmp over the word (5); the word text;
# mov rdi, word_addr (10); mov esi, word_len (5);
# call word_in_list (12); test rax, rax (3); je or jne over the
# body (6). It jumps when the word is absent (value "true") or
# present (value "false"), so the body runs only when the
# condition equals the value.
[1]
Store ifdone.json
# The condition word length.
Open ifcond.json
Length
Store ifcondlen.json
# check_size = 41 + word_len.
[41]
Take rest
Open ifcondlen.json
Take answer
Sum
Store ifchecksize.json
Read emit-if-body.t
# DATA_ADDR for the word: CODE_START + pos + 5 (past the jmp).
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
Store ifdataaddr.json
# jmp over the word data (5): E9 + word_len.
[233]
Store bytes append out.elf
Open ifcondlen.json
Bytes
Store bytes append out.elf
Open pos.json
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# The word bytes.
Open ifcond.json
Codes
Store bytes append out.elf
Open pos.json
Store tmp.json
Open ifcondlen.json
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# mov rdi, DATA_ADDR (10).
Open ifdataaddr.json
Read emit-mov-rdi.t
Open pos.json
Store tmp.json
[10]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# mov esi, word_len (5).
Open ifcondlen.json
Read emit-mov-rsi32.t
Open pos.json
Store tmp.json
[5]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# call word_in_list (12).
Open call-word_in_list.json
Store bytes append out.elf
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
# test rax, rax (3).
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
# Jump over the body (6): jne when the value is "false"
# (first byte 102), je otherwise (value "true", first byte 116,
# or anything else, which defaults to je).
Open ifval.json
Codes
Take first
If 102, emit-if-emit-jne.t
If count = 1, emit-if-emit-je.t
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
