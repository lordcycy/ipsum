the case-insensitive search: lower the dealers and the word asked for, match on the lowered copies, and show the dealers as they were written!
Make lower
Match q
Loop(Read search-phone.t) until count is 0
Open search-phones.json
Add zz-nomatch-zz
Add Keep
Flatten
Reverse
Gather
Take rest
Open dealers.json
Add zz-nomatch-zz
Gather
Take answer
Run
Take first
Flatten
Remove zz-nomatch-zz
