# emit-gather.t: compile a Gather line (no rest words). The words
# setup emits the rt_setup_words call with no words (so the command
# sees an empty word list, never a stale one), then this emits the
# call to cmd_gather_fn (12 bytes). pos += 12. Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_gather.json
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
