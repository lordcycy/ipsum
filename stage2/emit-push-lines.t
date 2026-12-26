# emit-push-lines.t: push the current lines.json onto the read
# stack in readstack.json. The stack is a list; each entry is one
# saved lines list, as a single nested item, newest last. Gather
# wraps the lines into one nested item (a fresh copy, so the
# stack never aliases the live list); Take rest puts that item
# into the last answer; Take answer appends it as one item to
# the stack. Leaves the list empty. The matching pop is
# emit-pop-lines.t. (What? cannot do this: the seed's What?
# prints the list without setting the last answer, and Python's
# sets it to the live list itself, which Take answer would then
# append to itself.)
Open lines.json
Gather
Take rest
Open readstack.json
Take answer
Store readstack.json
[]
