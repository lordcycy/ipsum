# emit-linked.t: compile a Linked line. The words setup emits the
# rt_setup_words call and the word data, then this emits the
# call to cmd_linked_fn (12 bytes). pos += 12. Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_linked.json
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
