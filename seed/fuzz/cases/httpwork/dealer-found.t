the dealer page when the dealer was found: contact, name, corner, city, country, report count, last-report date, the clean note, and every report with note and date! the clean note compares the last-report year against ten years back from today, worked out from the current year, so it never goes stale! the contact is a phone number, a Telegram username, or a Signal username!
Join words with space
Store dealer-page.json
Split by space
Reverse
Take first
Split by "-"
Take rest
Take answer
Reverse
Take first
Store year.json
Year?
Take answer
Take rest
0-10=?
Take answer
Sum
Add threshold-tag
Join words with space
Store threshold.json
Open threshold.json
Take rest
Open year.json
Take answer
Sort
Take first
If threshold-tag = true, Add Reads as clean: no, the last report was within the last ten years.
If threshold-tag = false, Add Reads as clean: yes, no report in over ten years.
Take rest
Add park
Take rest
Open dealer-page.json
Take answer
Store dealer-page.json
Open request.json
Keep phone
Take rest
Open reports.json
Take answer
Reverse
Match phone
Reverse
If count = 0, Add No reports recorded for this dealer.
Join words with "</p><p>"
Add park
Take rest
Open dealer-page.json
Take answer
Join words with "</p><p>"
Add </head><body><header><h1>Dealer</h1></header><main><p>Each line is contact (a phone number, a Telegram username, or a Signal username), name, corner, city, country, report count, last-report date. Each report line is contact, note, date.</p><div class="reports"><p>
Read style.t
Add <html><head><title>Dealer</title>
Reverse
Add </p></div><p><a href="/">Home</a></p></main></body></html>
Join words with space
