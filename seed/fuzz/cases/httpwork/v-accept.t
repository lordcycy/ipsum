accepted: update the stored counter, make a session, and say so!
Open cred.json
Flatten
Reverse
Take rest
Reverse
Store f-idxy.json
Open f-idxy.json
Take first
Add Remove
Flatten
Reverse
Gather
Take rest
Open credentials.json
Gather
Take answer
Run
Take first
Flatten
Store credentials.json
Open f-idxy.json
Store ctx.json
Open f-newcounter.json
Take rest
Open ctx.json
Take answer
Gather
Take rest
Open credentials.json
Take answer
Store credentials.json
Random 32
Encode base64url
Store f-token.json
[now]
Year?
Take answer
Month?
Take answer
Day?
Take answer
Take rest
Read expiry.t
Store f-exp.json
Open f-token.json
Store ctx.json
Open f-credid.json
Take rest
Open ctx.json
Take answer
Store ctx.json
Open f-exp.json
Gather
Take rest
Open ctx.json
Take answer
Flatten
Gather
Take rest
Open sessions.json
Take answer
Store sessions.json
Say accepted
Open status.json
