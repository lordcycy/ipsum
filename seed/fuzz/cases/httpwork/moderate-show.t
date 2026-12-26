the moderation page: recent reports with their addresses, the blocked list, and block and unblock actions!
Read block-ip.t
Read unblock-ip.t
Open reports.json
Store moderate-rest.json
Open moderate-nothing.json
Store moderate-rows.json
Open moderate-rest.json
Loop(Read report-row.t) until count is 0
Open moderate-rows.json
Count
If count = 0, moderate-no-reports.t
Add </p><h2>Blocked addresses</h2><p>
Store moderate-rows.json
Open blocked.json
Store moderate-blocked-rest.json
Open moderate-blocked-rest.json
Loop(Read blocked-row.t) until count is 0
Open blocked.json
Count
If count = 0, moderate-no-blocked.t
Open moderate-rows.json
Join words with "</p><p>"
Add </head><body><header><h1>Moderate the registry</h1><p>Recent reports with the address that made each one. Block an address to refuse its later reports.</p></header><main><h2>Recent reports</h2><p>Each line is phone, note, date, address.</p><div class="reports"><p>
Read style.t
Add <html><head><title>Moderate: fake drugs registry</title>
Reverse
Add </p></div><p><a href="/">Home</a></p></main></body></html>
Join words with space
