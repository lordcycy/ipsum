the session check: the session token from the request must be a session in sessions.json, and its expiry must be today or later. a valid session leaves one item, anything else leaves none!
Store request-auth.json
Open request-auth.json
Split GET POST
Reverse
Take first
Flatten
Store request-fields.json
If session = false, auth-none.t
If session = true, auth-check.t
