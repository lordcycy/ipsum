the log append: write one line, date method and page, to requests.log, mark the request so it is not logged again, and save the marked list. the line holds the page and the time only: no visitor address, no query values, no cookies. the log is capped at 5000 lines: when a line would make 5001, the oldest line goes!
If post = true, Add post
If post = false, Add get
Add unknown
Reverse
Take rest
Reverse
Ymd?
Take answer
Reverse
Gather 3
Take first
Flatten
Join words with space
Take rest
Open requests.log
Take answer
Count
If count = 5001, Take rest
Store requests.log
Open log-input.json
Keep / /search /dealer /dealers /cities /report /stats /moderate
Add zzloggedzz
Join words with space
Take rest
Open log-input.json
Remove / /search /dealer /dealers /cities /report /stats /moderate
Reverse
Take answer
Reverse
Store log-input.json
