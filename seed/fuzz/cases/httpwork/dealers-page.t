the dealers page: every dealer as a card, with contact, name, corner, city, country, report count and last-report date, each linking to its dealer page. when no dealer has been reported yet, say so and link to the report form. the dealers are read fresh on every visit, so a dealer reported since the server started shows! the contact may be a phone number, a Telegram username, or a Signal username!
Read log.t
Open dealers.json
Remove GET /dealers ip
Store dealers-page-rest.json
Open dealers-page-nothing.json
Store dealers-page-rows.json
Open dealers-page-rest.json
Loop(Read dealer-row.t) until count is 0
Open dealers-page-rows.json
Count
If count = 0, Add No dealers have been reported yet. <a href="/report">Report a fake deal</a>.
Join words with "</p><p>"
Add </head><body><header><h1>All dealers</h1><p>A public register of dealers selling fake drugs.</p></header><main><p>Each line is contact (a phone number, a Telegram username, or a Signal username), name, corner, city, country, report count, last-report date. Open a dealer to see their reports.</p><div class="dealers"><p>
Read style.t
Add <html><head><title>All dealers</title>
Reverse
Add </p></div><p><a href="/report">Report a fake deal</a></p><p><a href="/">Home</a></p></main></body></html>
Join words with space
