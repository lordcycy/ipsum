the assertion inputs: read the request and split out its fields, and decode the authenticator data to bytes!
["ok"]
Store status.json
Open assert-request.json
Read get-rpid.t
Store f-rpid.json
Open assert-request.json
Read get-origin.t
Store f-origin.json
Open assert-request.json
Read get-credid.t
Store f-credid.json
Open assert-request.json
Read get-cd.t
Store f-cd.json
Open assert-request.json
Read get-auth.t
Store f-auth.json
Open assert-request.json
Read get-sig.t
Store f-sig.json
Open f-auth.json
Decode base64url
Store authb.json
Count
If count = 0, r-bad-input.t
If count = 1, r-bad-input.t
Open status.json
