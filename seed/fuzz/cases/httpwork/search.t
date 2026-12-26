the search page: the dealers matching the word asked for, with contact, name, corner, city, country, report count and last-report date, or every dealer when no word was given! the dealers are read fresh on every search, and the match ignores case, so a dealer reported since the server started is found, and a lowercase name finds the dealer! the contact may be a phone number, a Telegram username, or a Signal username!
Read log.t
Store request.json
Remove GET /search ip
If q = true, search-fresh.t
If q = false, Open dealers.json
If q = true, search-lower.t
If count = 0, search-empty.t
If count = 0, Add no dealers found
Join words with "</p><p>"
Add </head><body><header><h1>Search the registry</h1><p>A public register of dealers selling fake drugs.</p></header><main><form action="/search" method="get"><input type="text" name="q" placeholder="Phone, Telegram, Signal, name, corner, city, country"><input type="submit" value="Search"></form><h2>Dealers</h2><p>Each line is contact (a phone number, a Telegram username, or a Signal username), name, corner, city, country, report count, last-report date. To see a dealer's reports, open /dealer?phone= followed by the contact shown.</p><div class="dealers"><p>
Read style.t
Add <html><head><title>Search the registry</title>
Reverse
Add </p></div><p><a href="/report">Report a fake deal</a></p><p><a href="/">Home</a></p></main></body></html>
Join words with space
