the day runs past the month: carry the extra days into the next month!
Open exp-d7.json
Take rest
Open f-dim.json
Take answer
Reverse
Take first
Add -
Flatten
Take answer
Flatten
Store mathline.json
Gather
Take rest
Store ctx.json
Read math-run.t
Store f-dp.json
Open exp-in.json
Take rest
Take first
Add +
Flatten
Add 1
Flatten
Store mathline.json
Gather
Take answer
Take rest
Flatten
Store ctx.json
Read math-run.t
Take rest
Store f-mp.json
Open f-mp.json
Add >
Flatten
Add 12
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
If count = 1, exp-year.t
If count = 0, exp-rollassemble.t
