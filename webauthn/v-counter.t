the new counter must be greater than the stored counter!
Open authrest.json
Take rest
Read counter-val.t
Store f-newcounter.json
Open cred.json
Flatten
Take rest
Take rest
Take rest
Take first
Store f-storedcounter.json
Open f-newcounter.json
Take rest
Open f-storedcounter.json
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
If count = 0, r-bad-counter.t
Open status.json
