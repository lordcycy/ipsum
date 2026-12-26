# emit-sub-lookup.t: look up the file in readname.json in the
# subroutine registry subaddrs.json, a list of texts "name addr".
# Find does NOT set last_answer when the word is absent (it
# prints [] and leaves the old answer), so last_answer must be
# reset to [] right before the Find runs, or an absent name
# would reuse the stale answer (the "Find <name>" line text
# itself, left there by building the Run list) and count as
# found. The Run list is saved to runlist.json first, then
# last_answer is reset with [0] Take first (Take first on a
# one-item list leaves the rest, [], as the answer), then the
# Run list is reloaded and Run. The name is dynamic (it comes
# from readname.json), so the Find line is built and Run: Run
# handles Find (see rt_run_one_line), and Find sets last_answer
# to the matching entries. When exactly one entry matches, the
# mark file pulls the address out of it and records that the
# file was found. Before the Run, subfound.json is set to [0],
# so after it the caller reads subfound.json: [1] means defined
# (subaddr.json holds the address), [0] means not defined yet.
# Leaves the list empty.
[0]
Store subfound.json
Open subaddrs.json
Gather
Store subreg.json
Open readname.json
Take first
Add Find
Flatten
Reverse
Join words with space
Take rest
Open subreg.json
Take answer
Store runlist.json
[0]
Take first
Open runlist.json
Run
[]
Take answer
Flatten
Count
If count = 1, emit-sub-lookup-mark.t
[]
