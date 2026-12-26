# emit-copy.t: compile a Copy line (Copy <src> to <dst>). The words
# setup emits the rt_setup_words call and the rest words (src, to,
# dst) as data, then this emits the call to cmd_copy_fn (12 bytes).
# pos += 12. Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_copy.json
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
