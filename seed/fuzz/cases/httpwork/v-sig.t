hash the signed data and verify the signature with the stored key!
Open cdhash.json
Gather
Take rest
Open authb.json
Take answer
Flatten
Hash
Store vhash.json
Open vhash.json
Gather
Store ctx.json
Open f-sig.json
Decode base64url
Store sigb.json
Gather
Take rest
Open ctx.json
Take answer
Store ctx.json
Open cred.json
Flatten
Take rest
Take first
Store f-x.json
Take answer
Take rest
Take first
Flatten
Take first
Store f-y.json
Open f-x.json
Decode base64url
Store xb.json
Open f-y.json
Decode base64url
Store yb.json
Open xb.json
Gather
Take rest
Open ctx.json
Take answer
Store ctx.json
Open yb.json
Gather
Take rest
Open ctx.json
Take answer
Verify signature
Store list.json
[true]
Read has-word.t
Count
If count = 0, r-bad-signature.t
Open status.json
