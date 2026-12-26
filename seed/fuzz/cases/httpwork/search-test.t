the search tests: check arithmetic and finding work, on the new street-level model!
Check 1+7=? is 8
Check 8>6=? is true
Check 3*4=? is 12
[red, blue, red]
Check count is 3
Check count red is 2
Open dealers.json
Check count is 0
Open dealers.json
Add GET
Add /search
Add q 555-0101
Read search.t
Check found is true
Check 555-0101 is false
[555-0101, Jay, 5th Ave and Main St, Montreal, Canada, 1, 2026-12-08]
Gather 7
Store dealers.json
Open dealers.json
Add GET
Add /search
Add q 555-0101
Read search.t
Check 555-0101 is true
Check Jay is true
Open dealers.json
Add GET
Add /search
Add q Jay
Read search.t
Check 555-0101 is true
Open dealers.json
Add GET
Add /search
Add q 5th
Read search.t
Check 555-0101 is true
Open dealers.json
Add GET
Add /search
Add q Montreal
Read search.t
Check 555-0101 is true
Open dealers.json
Add GET
Add /search
Add q Canada
Read search.t
Check 555-0101 is true
Open dealers.json
Add GET
Add /search
Add q nowhere
Read search.t
Check found is true
Check 555-0101 is false
the search ignores case, so a lowercase name finds the dealer!
Open dealers.json
Add GET
Add /search
Add q jay
Read search.t
Check 555-0101 is true
Check Jay is true
the search ignores punctuation and accents, so "la fee" finds "Mia (La Fée)"!
[555-0111, Mia (La Fée), Main St, Montreal, Canada, 1, 2026-12-09]
Gather 7
Store dealers.json
Open dealers.json
Add GET
Add /search
Add q la fee
Read search.t
Check Mia is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q La Fée
Read search.t
Check Mia is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q fée
Read search.t
Check Mia is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q fee
Read search.t
Check Mia is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q mia
Read search.t
Check Mia is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q la
Read search.t
Check Mia is true
Check 555-0111 is true
a dealer in Montreal is found by searching Montréal, and a dealer in Montréal by searching Montreal!
[]
Store dealers.json
[]
Store reports.json
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0111
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note first dealer montreal
Read report.t
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0222
Add name Dee
Add corner Elm St
Add city Montréal
Add country Canada
Add note second dealer montreal accent
Read report.t
Open dealers.json
Check count is 2
Open dealers.json
Add GET
Add /search
Add q Montréal
Read search.t
Check Jay is true
Check Dee is true
Check 555-0111 is true
Open dealers.json
Add GET
Add /search
Add q Montreal
Read search.t
Check Jay is true
Check Dee is true
Check 555-0111 is true
[]
Store dealers.json
[]
Store reports.json
a dealer with other punctuation is found the same way!
[555-0122, Dr. Jay, Main St., Montreal, Canada, 1, 2026-12-09]
Gather 7
Store dealers.json
Open dealers.json
Add GET
Add /search
Add q jay
Read search.t
Check 555-0122 is true
Open dealers.json
Add GET
Add /search
Add q dr
Read search.t
Check 555-0122 is true
Open dealers.json
Add GET
Add /search
Add q main
Read search.t
Check 555-0122 is true
[]
Store dealers.json
Open dealers.json
Check count is 0
[GET, /report]
Read report.t
Check name="phone" is true
Check name="name" is true
Check name="corner" is true
Check name="city" is true
Check name="country" is true
Check name="note" is true
Check one is true
Check Telegram is true
Check Signal is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note paid cash got nothing
Read report.t
Check missing is true
Open dealers.json
Check count is 0
[GET, /stats]
Read stats.t
Check Alethey is true
Check visits: is false
[GET, /stats, session wrongtoken]
Read stats.t
Check Alethey is true
["TESTTOKEN", "TESTCRED", 2999, 1, 1]
Gather 5
Store sessions.json
[GET, /stats, session TESTTOKEN]
Read stats.t
Check visits: is true
Check Total is true
Check made: is true
Check submitted: is true
Check Alethey is false
[GET, /moderate]
Read moderate.t
Check Alethey is true
[GET, /moderate, session TESTTOKEN]
Read moderate.t
Check reports is true
Check blocked. is true
Check Alethey is false
[]
Store sessions.json
