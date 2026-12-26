does the day plus seven run past the end of the month?
Open exp-d7.json
Take rest
Open f-dim.json
Take answer
Reverse
Take first
Add >
Flatten
Take answer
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
If count = 1, exp-roll.t
If count = 0, exp-noroll.t
