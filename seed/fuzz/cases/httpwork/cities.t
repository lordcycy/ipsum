the cities page: every city with a reported dealer, each city once, sorted, each linking to the search for that city. when no dealer has been reported yet, say so and link to the report form. the dealers are read fresh on every visit, so a dealer reported since the server started shows!
Read log.t
Open dealers.json
Remove GET /cities ip
Store cities-rest.json
Open cities-nothing.json
Store cities-keys.json
Store cities-list.json
Store cities-rows.json
Open cities-rest.json
Loop(Read city-one.t) until count is 0
Open cities-list.json
Sort
Store cities-list.json
Open cities-list.json
Store cities-rows-rest.json
Open cities-nothing.json
Store cities-rows.json
Open cities-rows-rest.json
Loop(Read city-row.t) until count is 0
Open cities-rows.json
Count
If count = 0, Add No dealers have been reported yet. <a href="/report">Report a fake deal</a>.
Join words with "</p><p>"
Add </head><body><header><h1>Cities</h1><p>A public register of dealers selling fake drugs.</p></header><main><p>Each city links to the dealers reported there.</p><div class="dealers"><p>
Read style.t
Add <html><head><title>Cities</title>
Reverse
Add </p></div><p><a href="/report">Report a fake deal</a></p><p><a href="/">Home</a></p></main></body></html>
Join words with space
