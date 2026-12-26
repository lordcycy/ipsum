# emit-until-c2.t: check the second byte of the condition word
# is 111 (o), the second byte of "count".
Open condcodes.json
Take rest
Take first
If 111, emit-until-c3.t
[]
