# emit-sum.t: compile a Sum line (no rest words). The words
# setup emits the rt_setup_words call with no words (so the
# command sees an empty word list, never a stale one), then this
# emits the call to cmd_sum_fn (12 bytes). pos += 12.
# The pos update cannot use Sum itself: Sum is compiled through
# this very file, so a Sum here would call this file again. It
# adds 12 with an arithmetic question instead, the way sub.t
# does for subtraction: it builds "pos + 12 =?" and Runs it,
# then stores the answer as the new pos. Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_sum.json
Store bytes append out.elf
# pos += 12, by an arithmetic question (not by Sum).
Open pos.json
Store a.json
[12]
Store b.json
Open a.json
Store q.json
Open q.json
Take rest
["+"]
Take rest
Open q.json
Take answer
Store q.json
Open b.json
Take rest
Open q.json
Take answer
Store q.json
["=?"]
Take rest
Open q.json
Take answer
Store q.json
Open q.json
Join words with space
Run
[]
Take answer
Store pos.json
[]
