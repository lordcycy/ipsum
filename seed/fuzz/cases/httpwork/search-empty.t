the empty search check: a bare search word shows every dealer, a word with no matches shows none!
Open request.json
Remove GET /search ip
Keep q
Split by space
Count
Take answer
Reverse
Take first
If 1 = false, Take rest
If 1 = true, Open dealers.json
