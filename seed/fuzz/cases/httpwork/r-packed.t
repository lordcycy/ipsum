packed self-attestation: no certificate, the algorithm must be minus seven, and the signature must verify with the new key!
Open attstmt.json
Store list.json
[x5c]
Read has-word.t
Count
If count = 1, r-bad-attest.t
Open attstmt.json
Keep alg
Take first
Flatten
Take rest
Flatten
Store list.json
[-7]
Read has-word.t
Count
If count = 0, r-bad-attest.t
Open attstmt.json
Keep sig
Take first
Flatten
Take rest
Flatten
Store f-attsig.json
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
Open f-attsig.json
Gather
Take rest
Open ctx.json
Take answer
Store ctx.json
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
If ok, r-store.t
