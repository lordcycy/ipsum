this fetches the module and hands it to the writer when the fetch worked!
Flatten
Take rest
Take rest
Store pkg-filename.json
Take answer
Take rest
Add Fetch
Reverse
Flatten
Join words with space
Add pkg-fetch-failed
Flatten
Gather
Take answer
Run
Flatten
Add pkg-fetch-ok
If pkg-fetch-failed, packages/pkg-fetch-failed.t
If pkg-fetch-ok, packages/pkg-write-install.t
