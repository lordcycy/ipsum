the log path: save the list, lower it, and log only when a known page was asked for. a list with no known page, such as the dealer page rebuilt after a report is stored, logs nothing and is left as it was!
Store log-input.json
Make lower
If / = true, Add /
If / = true, log-append.t
If /search = true, Add /search
If /search = true, log-append.t
If /dealer = true, Add /dealer
If /dealer = true, log-append.t
If /dealers = true, Add /dealers
If /dealers = true, log-append.t
If /cities = true, Add /cities
If /cities = true, log-append.t
If /report = true, Add /report
If /report = true, log-append.t
If /stats = true, Add /stats
If /stats = true, log-append.t
If /moderate = true, Add /moderate
If /moderate = true, log-append.t
Open log-input.json
