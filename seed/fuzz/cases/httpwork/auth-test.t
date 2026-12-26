the session check tests: a good session passes, an expired or unknown or missing one refuses!
["TESTTOKEN", "TESTCRED", 2999, 1, 1]
Gather 5
Store sessions.json
Open auth-nothing.json
Add /stats zzloggedzz
Add GET
Add session TESTTOKEN
Read auth.t
Check count is 1
["TESTTOKEN", "TESTCRED", 2000, 1, 1]
Gather 5
Store sessions.json
Open auth-nothing.json
Add /stats zzloggedzz
Add GET
Add session TESTTOKEN
Read auth.t
Check count is 0
["OTHERTOKEN", "TESTCRED", 2999, 1, 1]
Gather 5
Store sessions.json
Open auth-nothing.json
Add /stats zzloggedzz
Add GET
Add session TESTTOKEN
Read auth.t
Check count is 0
Open auth-nothing.json
Add /stats zzloggedzz
Add GET
Read auth.t
Check count is 0
[]
Store sessions.json
Open sessions.json
Check count is 0
