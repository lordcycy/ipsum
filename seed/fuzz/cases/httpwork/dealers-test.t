the dealers tests: the new street-level model. a dealer is phone, name, corner, city, country, count, last date. a report is phone, note, date, ip. the files ship empty!
Open dealers.json
Check count is 0
Open reports.json
Check count is 0
[555-0101, Jay, 5th Ave and Main St, Montreal, Canada, 3, 2026-12-08]
Check count is 7
Check count 555-0101 is 1
Check Jay is true
Check Montreal is true
Check Canada is true
Check 2026-12-08 is true
[555-0101, asked for pills got chalk, 2026-12-08, 127.0.0.1]
Check count is 4
Check chalk is true
Check 127.0.0.1 is true
Open dealers.json
Add GET
Add /
Read home.t
Check href="/dealers">Browse is true
Check href="/cities">Browse is true
Check href="/report">Report is true
Check placeholder="Phone, is true
Check Telegram, is true
Check 555-0101 is false
Open dealers.json
Add GET
Add /dealers
Read dealers-page.t
Check reported is true
Check 555-0101 is false
Open dealers.json
Add GET
Add /cities
Read cities.t
Check reported is true
Check Montreal is false
[GET, /dealer, phone 555-9999]
Read dealer.t
Check reported. is true
Check not is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note asked for pills got chalk
Read report.t
Open dealers.json
Check count is 1
Check count 555-0101 is 1
Check Jay is true
Check Montreal is true
Check Canada is true
Flatten
Check count is 7
Open reports.json
Check count is 1
Check chalk is true
Check 127.0.0.1 is true
Flatten
Check count is 4
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.2
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note second deal also fake
Read report.t
Check 2 is true
Check no, is true
Check yes, is false
Open dealers.json
Check count is 1
Open reports.json
Check count is 2
Check second is true
Open dealers.json
Add GET
Add /
Read home.t
Check 555-0101 is false
Check href="/dealers">Browse is true
[127.0.0.1]
Store blocked.json
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0202
Add name Blocked
Add corner Main St
Add city Montreal
Add country Canada
Add note should not store
Read report.t
Check blocked is true
Open dealers.json
Check count is 1
Open reports.json
Check count is 2
[]
Store blocked.json
[]
Store dealers.json
[]
Store reports.json
Open dealers.json
Check count is 0
Open reports.json
Check count is 0
the dealers page lists every dealer with a link to its dealer page, and the cities page lists each city once, sorted, even when two cities share a word!
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note asked for pills got chalk
Read report.t
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0202
Add name Dee
Add corner Elm St
Add city Montreal
Add country Canada
Add note second dealer same city
Read report.t
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0303
Add name Marco
Add corner King St
Add city Quebec City
Add country Canada
Add note third dealer quebec city
Read report.t
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0404
Add name Ray
Add corner Harbor Rd
Add city New York City
Add country United States
Add note fourth dealer new york city
Read report.t
Open dealers.json
Check count is 4
Open dealers.json
Add GET
Add /dealers
Read dealers-page.t
Check 555-0101 is true
Check 555-0202 is true
Check 555-0303 is true
Check 555-0404 is true
Check Jay is true
Check href="/dealer?phone= is true
Open dealers.json
Add GET
Add /cities
Read cities.t
Check Montreal is true
Check Quebec is true
Check York is true
Check href="/search?q= is true
Open cities-list.json
Check count is 3
Take first
Check Montreal is true
Montreal and Montréal are one city, and so is MONTREAL: the dedup key is normalized!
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
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0333
Add name Ray
Add corner King St
Add city MONTREAL
Add country Canada
Add note third dealer montreal caps
Read report.t
Open dealers.json
Check count is 3
Open dealers.json
Add GET
Add /cities
Read cities.t
Check Montreal is true
Open cities-list.json
Check count is 1
Take first
Check Montreal is true
[]
Store dealers.json
[]
Store reports.json
Open dealers.json
Check count is 0
Open reports.json
Check count is 0
[555-0104, Old Ray, Harbor Rd and Pine St, Quebec City, Canada, 1, 2014-03-15]
Gather 7
Store dealers.json
[555-0104, old deal chalk not pills, 2014-03-15, 127.0.0.1]
Gather 4
Store reports.json
Open dealers.json
Add GET
Add /dealer
Add phone 555-0104
Read dealer.t
Check clean: is true
Check yes, is true
Check no, is false
Check 2014-03-15 is true
Check chalk is true
[]
Store dealers.json
[]
Store reports.json
Open dealers.json
Check count is 0
Open reports.json
Check count is 0
the note keeps every word, even a field-name word inside it: the note is the last field, so all of it is stored!
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note called the phone then paid cash
Read report.t
Open reports.json
Check count is 1
Check phone is true
Check cash is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note he said his name was jay
Read report.t
Open reports.json
Check count is 2
Check name is true
Check jay is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note met at the corner of main street
Read report.t
Open reports.json
Check count is 3
Check corner is true
Check street is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note dealer works quebec city daily
Read report.t
Open reports.json
Check count is 4
Check city is true
Check daily is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note said he was from another country entirely
Read report.t
Open reports.json
Check count is 5
Check country is true
Check entirely is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone 555-0101
Add name Jay
Add corner Main St
Add city Montreal
Add country Canada
Add note take note of this deal
Read report.t
Open reports.json
Check count is 6
Check note is true
Check deal is true
Open dealers.json
Check count is 1
Flatten
Check count is 7
Check 6 is true
Open dealers.json
Add GET
Add /dealer
Add phone 555-0101
Read dealer.t
Check cash is true
Check entirely is true
Check deal is true
Check contact is true
a dealer is reached by a Telegram username or a Signal username, not only a phone number!
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone @mia_telegram
Add name Mia
Add corner Main St
Add city Montreal
Add country Canada
Add note paid for pills got chalk
Read report.t
Open dealers.json
Check count is 2
Check @mia_telegram is true
Open reports.json
Check count is 7
Open dealers.json
Add GET
Add /search
Add q mia_telegram
Read search.t
Check Mia is true
Check @mia_telegram is true
Open dealers.json
Add GET
Add /dealer
Add phone @mia_telegram
Read dealer.t
Check Mia is true
Check chalk is true
Check contact is true
Open dealers.json
Add POST
Add /report
Add ip 127.0.0.1
Add phone signaluser.123
Add name Sig
Add corner Elm St
Add city Montreal
Add country Canada
Add note paid for pills got sugar
Read report.t
Open dealers.json
Check count is 3
Check signaluser.123 is true
Open dealers.json
Add GET
Add /search
Add q signaluser.123
Read search.t
Check Sig is true
Check signaluser.123 is true
Open dealers.json
Add GET
Add /dealer
Add phone signaluser.123
Read dealer.t
Check Sig is true
Check sugar is true
Open dealers.json
Add GET
Add /dealers
Read dealers-page.t
Check @mia_telegram is true
Check signaluser.123 is true
Check contact is true
Open dealers.json
Add GET
Add /cities
Read cities.t
Check Montreal is true
[]
Store dealers.json
[]
Store reports.json
Open dealers.json
Check count is 0
Open reports.json
Check count is 0
