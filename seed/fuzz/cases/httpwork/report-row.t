the report row: one report as a row with its ip and a block link, and leave the rest of the reports!
Take rest
Store moderate-rest.json
Take answer
Reverse
Take first
Flatten
Store moderate-words.json
Reverse
Take first
Store moderate-ip.json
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
Open moderate-words.json
Add <a href="/moderate?session=
Store moderate-row.json
Open moderate-session.json
Join words with space
Open moderate-row.json
Take answer
Add &block=
Store moderate-row.json
Open moderate-ip.json
Join words with space
Open moderate-row.json
Take answer
Add ">Block</a>
Gather
Take rest
Open moderate-rows.json
Take answer
Store moderate-rows.json
Open moderate-rest.json
