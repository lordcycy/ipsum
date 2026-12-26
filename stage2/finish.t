# finish.t: pad the output file to exactly 1 MB with zeros.
# The file so far is header (120) + runtime (R) + code (pos)
# + exit (9). The padding is 1048576 minus that. The code
# position is in pos.json; the runtime size is a constant the
# generator wrote into consts.json is not needed here because
# the file length is header + runtime + pos + exit, and the
# compiler tracks pos from the start of the code. The total is
# 120 + 156008 + pos + 9. So padding = 1048576 - 120 - 156008
# - pos - 9 = 892439 - pos.
# This version appends zeros in 4096-byte chunks from
# zeros-4k.json, then a final partial chunk.
# (The chunk loop is driven by the main program; this file only
# does one 4096-byte chunk per Read, and the caller loops.)
Open zeros-4k.json
Store bytes append out.elf
[]
