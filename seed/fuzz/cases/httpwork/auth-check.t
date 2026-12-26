the session check: the token from the request must be a session in sessions.json, and its expiry must be today or later!
Open request-fields.json
Keep session
Take first
Split by space
Take rest
Store session-token.json
Open sessions.json
Store session-rest.json
Open session-nothing.json
Store session-ok.json
Open session-rest.json
Loop(Read session-one.t) until count is 0
Open session-ok.json
