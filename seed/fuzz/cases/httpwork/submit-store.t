the report submission: store the report newest first, update the dealer with the new count and today's date, then show the dealer page. the report is phone, note, date, ip. the dealer is phone, name, corner, city, country, count, last date. the dealer count is read fresh from the dealers file, so a second report for the same phone counts on top of the first! the note is the last field, so it is taken whole from its own field, never cut at a field-name word inside it!
Open request.json
Match phone
Count
If count = 0, make-dealer.t
Open request.json
Keep note
Flatten
Take rest
Join words with space
Store note-text.json
Open request.json
Flatten
Split phone name corner city country note
Take rest
Take rest
Take answer
Add zzsepzz
Store report-join.json
Open note-text.json
Take rest
Open report-join.json
Take answer
Add zzsepzz
Ymd?
Take answer
Reverse
Gather 5
Take first
Flatten
Reverse
Join words with space
Split by " zzsepzz "
Gather 3
Store report-parts.json
Open request.json
Flatten
Split ip
Take rest
Flatten
Take first
Take rest
Open report-parts.json
Flatten
Take answer
Gather 4
Take rest
Open reports.json
Reverse
Take answer
Reverse
Store reports.json
Open request.json
Keep phone
Take first
Take rest
Open dealers.json
Take answer
Match phone
Flatten
Sum
1+0=?
Take answer
Sum
Ymd?
Take answer
Gather 2
Store dealer-new.json
Open request.json
Flatten
Split phone name corner city country note
Take rest
Take rest
Take answer
Add zzsepzz
Take rest
Take answer
Add zzsepzz
Take rest
Take answer
Add zzsepzz
Take rest
Take answer
Add zzsepzz
Take rest
Take answer
Reverse
Gather 9
Take first
Flatten
Reverse
Join words with space
Split by " zzsepzz "
Gather 5
Take first
Store dealer-text.json
Open dealer-new.json
Take rest
Open dealer-text.json
Take answer
Flatten
Gather 7
Store dealer-new.json
Open request.json
Flatten
Split phone name corner city country note
Add Remove
Take rest
Take rest
Take answer
Take rest
Take rest
Take rest
Take rest
Take rest
Reverse
Gather 2
Take first
Flatten
Reverse
Join words with space
Open dealers.json
Gather
Take answer
Run
Store dealers-new.json
Open dealer-new.json
Take rest
Open dealers-new.json
Flatten
Take answer
Store dealers.json
Open request.json
Split POST
Take rest
Flatten
Store request-only.json
Open dealer-new.json
Take rest
Open request-only.json
Reverse
Take answer
Reverse
Read dealer.t
