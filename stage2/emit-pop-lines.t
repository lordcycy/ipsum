# emit-pop-lines.t: pop the top saved lines list off the read
# stack in readstack.json and put it back in lines.json. The
# stack is newest-last, so Reverse it, Take first to take the
# newest entry (the rest becomes the last answer, still
# reversed), save the entry to readtop.json, Flatten it back
# into lines, and rebuild the stack from the rest (Flatten,
# Reverse, Store). Leaves the list empty. The matching push is
# emit-push-lines.t. A pop with no matching push would empty
# lines.json; the push and pop are always paired by the caller.
Open readstack.json
Reverse
Take first
Store readtop.json
Flatten
Store lines.json
[]
Take answer
Flatten
Reverse
Store readstack.json
[]
