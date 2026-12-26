the enrollment run: build the enrollment request, run the passkey check, and say the passkey is stored or refuse!
Open assert-nothing.json
Add rpId fakedrugdealsregistry.6crl.com
Add origin https://fakedrugdealsregistry.6crl.com
Store enroll-lines.json
Open request-fields.json
Keep clientDataJSON
Flatten
Join words with space
Open enroll-lines.json
Take answer
Store enroll-lines.json
Open request-fields.json
Keep attestationObject
Flatten
Join words with space
Open enroll-lines.json
Take answer
Store enroll-lines.json
Open enroll-lines.json
Store enroll-request.json
Read register.t
Open status.json
Count
If count = 1, enroll-ok.t
If count = 2, auth-refused.t
If count = 0, auth-refused.t
