the client data: decode it, hash it, and read its type, challenge, and origin!
Open f-cd.json
Decode base64url
Store bytes cdbytes.json
Count
If count = 0, r-bad-input.t
If count = 1, r-bad-input.t
Hash
Store cdhash.json
Open cdbytes.json
Read get-type.t
Store f-type.json
Open cdbytes.json
Read get-challenge.t
Store f-chal.json
Open cdbytes.json
Read get-origin.t
Store f-cdorigin.json
Open status.json
