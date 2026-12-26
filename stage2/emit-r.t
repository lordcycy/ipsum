# emit-r.t: dispatch the commands that start with R.
# The working list on entry is [first_byte] (82). Read and
# Remove both have 101 (e) as the second byte, so the second
# byte cannot tell them apart. The first word's LENGTH can:
# Run is 3 letters, Read is 4, Remove is 6, Reverse is 7.
# Each emitter leaves the list empty when it runs.
Open words.json
Take first
Length
If 3, emit-run.t
If 4, emit-read.t
If 6, emit-remove.t
If 7, emit-reverse.t
[]
