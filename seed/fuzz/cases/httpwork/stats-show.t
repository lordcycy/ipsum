the stats page body: aggregate visits only. total visits, searches made, reports submitted, page views, and visits by day. no per-visitor data is recorded or shown!
Open stats-nothing.json
Store stats-rows.json
Open requests.log
Store stats-lines.json
Open stats-lines.json
Count
Take answer
Reverse
Take first
Add Total visits:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /search
Keep /search
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add Searches made:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add post
Keep post
Reverse
Take rest
Add /report
Keep /report
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add Reports submitted:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-nothing.json
Add </p><h2>Top pages</h2><p>
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /
Keep /
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /search
Keep /search
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /search:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /dealer
Keep /dealer
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /dealer:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /dealers
Keep /dealers
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /dealers:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /cities
Keep /cities
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /cities:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /report
Keep /report
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /report:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /stats
Keep /stats
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /stats:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Add /moderate
Keep /moderate
Reverse
Take rest
Count
Take answer
Reverse
Take first
Add /moderate:
Reverse
Flatten
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-nothing.json
Add </p><h2>Visits by day</h2><p>
Join words with space
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-lines.json
Loop(Read day-row.t) until count is 0
Open stats-rows.json
Join words with "</p><p>"
Add </head><body><header><h1>Fake drugs registry: stats</h1><p>Aggregate visits only. No per-visitor data is recorded.</p></header><main><h2>Summary</h2><p>
Read style.t
Add <html><head><title>Stats: fake drugs registry</title>
Reverse
Add </p><p>Days are recorded with real dates on both interpreters. Counts are aggregate only.</p><p><a href="/">Home</a></p></main></body></html>
Join words with space
