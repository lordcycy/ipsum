the attested credential data: the counter, the credential id, and the cose key!
Open authrest.json
Take rest
Read counter-val.t
Store f-counter.json
Open authrest.json
Take rest
Gather 4
Take rest
Gather 16
Take rest
Take first
Add *
Flatten
Add 256
Flatten
Store mathline.json
Gather
Take answer
Take rest
Flatten
Store ctx.json
Read math-run.t
Take first
Store f-lenlo.json
Take answer
Take rest
Take first
Flatten
Reverse
Take first
Store f-term.json
Take answer
Take rest
Take first
Flatten
Reverse
Store f-tail.json
Open f-lenlo.json
Take rest
Open f-term.json
Take answer
Sum
Store f-credlen.json
Open f-tail.json
Store ctx.json
Open f-credlen.json
Take rest
Open ctx.json
Take answer
Reverse
Take first
Add Gather
Flatten
Reverse
Gather
Take rest
Open f-tail.json
Gather
Take answer
Run
Take first
Flatten
Store ctx.json
Take rest
Store f-cose.json
Open ctx.json
Take first
Flatten
Store f-credid-bytes.json
Encode base64url
Store f-credid.json
Open f-credid.json
Length
If 0, r-bad-cose.t
Open f-cose.json
Decode cbor
Store coseobj.json
Open coseobj.json
Keep 1
Take first
Flatten
Take first
If 1 = false, r-bad-cose.t
Take answer
Take rest
Take first
Flatten
Flatten
Store list.json
[2]
Read has-word.t
Count
If count = 0, r-bad-cose.t
Open coseobj.json
Keep 3
Take first
Flatten
Take first
If 3 = false, r-bad-cose.t
Take answer
Take rest
Take first
Flatten
Flatten
Store list.json
[-7]
Read has-word.t
Count
If count = 0, r-bad-cose.t
Open coseobj.json
Keep -1
Take first
Flatten
Take first
If -1 = false, r-bad-cose.t
Take answer
Take rest
Take first
Flatten
Flatten
Store list.json
[1]
Read has-word.t
Count
If count = 0, r-bad-cose.t
Open coseobj.json
Keep -2
Take first
Flatten
Take first
If -2 = false, r-bad-cose.t
Take answer
Take rest
Take first
Flatten
Flatten
Store xb.json
Count
Take answer
Reverse
Take first
Add =
Flatten
Add 32
Flatten
Store mathline.json
Gather
Take answer
Take rest
Flatten
Store ctx.json
Read math-run.t
Store list.json
[true]
Read has-word.t
Count
If count = 0, r-bad-cose.t
Open xb.json
Encode base64url
Store f-x.json
Open coseobj.json
Keep -3
Take first
Flatten
Take first
If -3 = false, r-bad-cose.t
Take answer
Take rest
Take first
Flatten
Flatten
Store yb.json
Count
Take answer
Reverse
Take first
Add =
Flatten
Add 32
Flatten
Store mathline.json
Gather
Take answer
Take rest
Flatten
Store ctx.json
Read math-run.t
Store list.json
[true]
Read has-word.t
Count
If count = 0, r-bad-cose.t
Open yb.json
Encode base64url
Store f-y.json
Open status.json
