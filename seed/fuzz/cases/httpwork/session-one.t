the one-session check: take the first session left, and when its token is the session from the request, check its expiry!
Take rest
Store session-rest.json
Take answer
Reverse
Take first
Store session-this.json
Open session-this.json
Flatten
Take first
Store session-token-this.json
Open session-token.json
Store list.json
Open session-token-this.json
Read has-word.t
Count
If count = 1, session-expiry.t
Open session-rest.json
