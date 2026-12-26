# emit-read.t: compile a Read line by inlining the named file,
# unless it is emit-dispatch.t, which is a subroutine: emit a
# CALL to it instead (defining it first when it is not defined
# yet), so the inlining never recurses through emit-dispatch.t.
# The working list on entry is the line's words (emit-r.t left
# [len], so this opens words.json again), e.g. ["Read",
# "step.t"]. It takes the filename, saves it to readname.json,
# and checks whether it is emit-dispatch.t (length 15, byte 5
# 'd', byte 6 'i'). Leaves the list empty.
Open words.json
Take rest
Take first
Store readname.json
# Is the file emit-dispatch.t? The helpers set isdispatch.json.
[0]
Store isdispatch.json
Open readname.json
Take first
Length
If 15, emit-read-check15.t
# If it is, emit a CALL (defining the subroutine if needed).
Open isdispatch.json
If 1, emit-read-dispatch.t
# Otherwise inline the file.
Open isdispatch.json
If 0, emit-inline.t
[]
