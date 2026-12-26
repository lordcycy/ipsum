# emit-take.t: compile a Take line (Take first, Take rest, Take
# answer). The words setup emits the rt_setup_words call and the
# rest word (first, rest, or answer) as data, then this emits the
# call to cmd_take_fn (12 bytes). pos += 12. Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_take.json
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
