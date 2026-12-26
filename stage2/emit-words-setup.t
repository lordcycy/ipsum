# emit-words-setup.t: the shared setup for a directive emitter.
# On entry the working list is ignored; the line's words are in
# words.json and the code position in pos.json. It emits the
# 32-byte setup code (mov rdi, table_addr; mov esi, nwords; call
# rt_setup_words; jmp over the data), then the rest words' texts,
# then the words table, and updates pos. It leaves the list empty.
# Layout: setup code 32 bytes, then the word texts, then the
# table (one 16-byte entry per word: ptr, len, each 8 bytes).
# text_base = CODE_START + pos + 32.
# table_addr = CODE_START + pos + 32 + total_text_len.
# The table is built in table.json as [ptr, 0, len, 0, ...] so
# that one Bytes pass emits each entry as two 8-byte values.
# nwords is counted silently: Gather nests the rest words into
# one item and Length gives the count (Count would print).
# Take the rest words (all but the first) and save them.
Open words.json
Take rest
Store rest.json
Gather
Length
Store nwords.json
# Total text length: the sum of the rest words' lengths.
Open rest.json
Length
Sum
Store totallen.json
# text_base = CODE_START + pos + 32.
Open consts.json
Take first
Take rest
Open pos.json
Take answer
Sum
Store tmp.json
[32]
Take rest
Open tmp.json
Take answer
Sum
Store textbase.json
# Emit mov rdi, table_addr. The data address is
# CODE_START + pos + codelen with codelen = 32 + total_text_len.
Open totallen.json
Store tmp.json
[32]
Take rest
Open tmp.json
Take answer
Sum
Read emit-data-addr.t
# Emit mov esi, nwords.
Open nwords.json
Read emit-mov-rsi32.t
# Emit call rt_setup_words (12 bytes).
Open call-rt_setup_words.json
Store bytes append out.elf
# Emit the jump over the data: E9, then the data length
# (total_text_len + nwords * 16). nwords * 16 is built by
# doubling four times (there is no multiply command).
[233]
Store bytes append out.elf
Open nwords.json
Store dbl.json
Take rest
Open dbl.json
Take answer
Sum
Store dbl.json
Take rest
Open dbl.json
Take answer
Sum
Store dbl.json
Take rest
Open dbl.json
Take answer
Sum
Store dbl.json
Take rest
Open dbl.json
Take answer
Sum
Store dbl.json
Open totallen.json
Store tmp.json
Open dbl.json
Take rest
Open tmp.json
Take answer
Sum
Store datalen.json
Bytes
Store bytes append out.elf
# Loop over the rest words, emitting each word's text bytes
# and building its table entry. The loop runs until the
# working list (the remaining words) is empty.
[0]
Store offset.json
[]
Store table.json
Open rest.json
Loop(Read emit-words-loop.t) until count is 0
# Emit the table: Bytes turns each number into 4 bytes, and
# the zeros interleaved in table.json make each entry 8 bytes.
Open table.json
Bytes
Store bytes append out.elf
# Update pos: pos += 32 + total_text_len + nwords * 16.
Open pos.json
Store tmp.json
Open datalen.json
Take rest
Open tmp.json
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
