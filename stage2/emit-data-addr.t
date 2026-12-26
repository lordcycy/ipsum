# emit-data-addr.t: emit "mov rdi, DATA_ADDR" for a line's data.
# The working list on entry is [code_len], the length of this
# line's code in bytes. The data sits right after the code, so
# its address is CODE_START + pos + code_len, where pos is the
# code position from pos.json and CODE_START is from consts.json.
# It writes the 10-byte mov to out.elf and leaves the list empty.
Store codelen.json
Open consts.json
Take first
Take rest
Open pos.json
Take answer
Sum
Take rest
Open codelen.json
Take answer
Sum
Read emit-mov-rdi.t
