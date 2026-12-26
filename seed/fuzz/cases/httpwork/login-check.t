the login check: build the assertion request, run the passkey check, and show the session links or the refusal!
Open assert-nothing.json
Add rpId fakedrugdealsregistry.6crl.com
Add origin https://fakedrugdealsregistry.6crl.com
Store assert-lines.json
Open request-fields.json
Keep credentialId
Flatten
Join words with space
Open assert-lines.json
Take answer
Store assert-lines.json
Open request-fields.json
Keep clientDataJSON
Flatten
Join words with space
Open assert-lines.json
Take answer
Store assert-lines.json
Open request-fields.json
Keep authenticatorData
Flatten
Join words with space
Open assert-lines.json
Take answer
Store assert-lines.json
Open request-fields.json
Keep signature
Flatten
Join words with space
Open assert-lines.json
Take answer
Store assert-lines.json
Open assert-lines.json
Store assert-request.json
Read verify.t
Open status.json
Count
If count = 1, login-ok.t
If count = 2, auth-refused.t
If count = 0, auth-refused.t
