the login gate: the authenticator data must be there too!
Open request-fields.json
Store list.json
[authenticatorData]
Read has-word.t
Take first
Count
If count = 1, login-gate4.t
If count = 0, clear-refuse.t
