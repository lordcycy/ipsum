the user-present bit and the attested-data bit of the flags must both be set!
Open authrest.json
Take first
Store f-flags.json
Open f-flags.json
Add %
Flatten
Add 2
Flatten
Store mathline.json
Gather
Take rest
Store ctx.json
Read math-run.t
If 0, r-bad-flags.t
Open f-flags.json
Add %
Flatten
Add 128
Flatten
Store mathline.json
Gather
Take rest
Store ctx.json
Read math-run.t
Add >
Flatten
Add 64
Flatten
Store mathline.json
Gather
Take rest
Store ctx.json
Read math-run.t
Store list.json
[true]
Read has-word.t
Count
If count = 0, r-bad-flags.t
Open status.json
