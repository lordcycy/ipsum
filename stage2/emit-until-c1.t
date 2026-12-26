# emit-until-c1.t: check the first byte of the condition word
# is 99 (c), the first byte of "count". condcodes.json holds the
# word's bytes. If it matches, check the next byte.
Open condcodes.json
Take first
If 99, emit-until-c2.t
[]
