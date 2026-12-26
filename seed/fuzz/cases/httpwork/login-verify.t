the login answer: check the passkey assertion from the request, and on success show the session links!
Read log.t
Store request-login.json
Open request-login.json
Split GET POST
Reverse
Take first
Flatten
Store request-fields.json
Open request-fields.json
Store list.json
[credentialId]
Read has-word.t
Take first
Count
If count = 1, login-gate2.t
If count = 0, clear-refuse.t
