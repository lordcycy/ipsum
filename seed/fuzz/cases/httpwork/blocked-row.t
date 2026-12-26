the blocked row: one blocked address as a row with an unblock link, and leave the rest!
Take rest
Store moderate-blocked-rest.json
Take answer
Reverse
Take first
Store moderate-blocked-ip.json
Open request-auth.json
Split GET POST
Reverse
Take first
Flatten
Keep session
Take first
Flatten
Take rest
Store moderate-session.json
Open moderate-blocked-ip.json
Add <a href="/moderate?session=
Store moderate-blocked-row.json
Open moderate-session.json
Join words with space
Open moderate-blocked-row.json
Take answer
Add &unblock=
Store moderate-blocked-row.json
Open moderate-blocked-ip.json
Join words with space
Open moderate-blocked-row.json
Take answer
Add ">Unblock</a>
Gather
Take rest
Open moderate-rows.json
Take answer
Store moderate-rows.json
Open moderate-blocked-rest.json
