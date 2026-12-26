# emit-if-body-check2.t: the last byte was 116 (t). Check the
# second-to-last byte is 46 (.). iftranscodes.json holds the
# word's bytes. If it is, the transformation ends in ".t".
# Leaves the list empty.
Open iftranscodes.json
Reverse
Take rest
Take first
If 46, emit-if-body-setflag.t
[]
