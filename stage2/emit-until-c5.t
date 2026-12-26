# emit-until-c5.t: check the fifth byte of the condition word
# is 116 (t), the last byte of "count". All five bytes matched,
# so the condition word is "count": set the flag.
Open condcodes.json
Take rest
Take rest
Take rest
Take rest
Take first
If 116, emit-until-cmatch.t
[]
