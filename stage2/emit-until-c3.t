# emit-until-c3.t: check the third byte of the condition word
# is 117 (u), the third byte of "count".
Open condcodes.json
Take rest
Take rest
Take first
If 117, emit-until-c4.t
[]
