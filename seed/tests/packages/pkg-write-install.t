this writes the fetched lines into the module file and records it!
Reverse
Take rest
Reverse
Store pkg-fetched.json
Open pkg-filename.json
Add Store bytes append
Reverse
Flatten
Join words with space
Store pkg-writeline.json
Open pkg-filename.json
Add Store bytes
Reverse
Flatten
Join words with space
Run
Open pkg-fetched.json
Add pkg-done
Loop(Read packages/pkg-write.t) until count is 1
Open installed.json
Store pkg-names.json
Open pkg-name.json
Add Remove
Reverse
Flatten
Join words with space
Open pkg-names.json
Gather
Take answer
Run
Take first
Flatten
Store pkg-names.json
Open pkg-name.json
Gather
Take rest
Open pkg-names.json
Take answer
Store installed.json
Open pkg-name.json
Add Installed
Reverse
Flatten
Join words with space
Say
