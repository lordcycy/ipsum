# emit-until-je.t: emit je back to the loop start (0F 84 +
# rel32). Used when the until target is "true": jump back while
# word_in_list returned 0, that is while the word is not found.
# rel32 is loop_start - (pos + 6), computed with sub.t like
# emit-loop.t does. pos is the position of this jump.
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
[15, 132]
Store bytes append out.elf
Open rel.json
Bytes
Store bytes append out.elf
[]
