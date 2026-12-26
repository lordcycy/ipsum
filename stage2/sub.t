# sub.t: compute A - B. a.json holds [A], b.json holds [B].
# It builds the question "A - B =?", runs it, and leaves [A-B]
# as the working list. (Run prints the answer; that is noise
# from the compiler, not part of the compiled program.)
# Start with [A].
Open a.json
Store q.json
# Append "-".
Open q.json
Take rest
["-"]
Take rest
Open q.json
Take answer
Store q.json
# Append B.
Open b.json
Take rest
Open q.json
Take answer
Store q.json
# Append "=?".
["=?"]
Take rest
Open q.json
Take answer
Store q.json
# Join into the question and run it.
Open q.json
Join words with space
Run
[]
Take answer
