the enrollment answer: check the passkey attestation from the request, and on success store the passkey!
Read log.t
Store request-enroll.json
Open request-enroll.json
Split GET POST
Reverse
Take first
Flatten
Store request-fields.json
Open request-fields.json
Store list.json
[clientDataJSON]
Read has-word.t
Take first
Count
If count = 1, enroll-gate2.t
If count = 0, clear-refuse.t
