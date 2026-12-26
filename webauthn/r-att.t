the attestation object: decode its cbor and read its format, statement, and authenticator data!
Open f-attest.json
Decode base64url
Count
If count = 0, r-bad-input.t
If count = 1, r-bad-input.t
Decode cbor
Store attobj.json
Open attobj.json
Keep fmt
Take first
Flatten
Take rest
Join words with space
Store f-fmt.json
Open attobj.json
Keep attStmt
Take first
Flatten
Take rest
Flatten
Store attstmt.json
Open attobj.json
Keep authData
Take first
Flatten
Take rest
Flatten
Store authb.json
Open authb.json
Reverse
Add 54
Flatten
Reverse
Read len-check.t
Count
If count = 0, r-bad-authdata.t
Open status.json
