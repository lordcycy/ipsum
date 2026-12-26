this shares a module the coder wrote into the local registry!
Gather
Store pkg-entry.json
Take first
Flatten
Take first
Store pkg-name.json
Read packages/pkg-mkreplace.t
"NAME.t"
Gather
Take answer
Run
Take first
Flatten
Store pkg-filename.json
Read packages/pkg-mkreplace.t
"pkg-registry/modules/NAME.t"
Gather
Take answer
Run
Take first
Flatten
Store pkg-dest.json
Open pkg-dest.json
Add Store bytes
Reverse
Flatten
Join words with space
Run
Open pkg-filename.json
"Copy"
Join words with space
Open pkg-filename.json
Take answer
Reverse
Add to
Flatten
Join words with space
Open pkg-dest.json
Take answer
Reverse
Join words with space
Run
Take answer
If to, packages/pkg-finish-share.t
