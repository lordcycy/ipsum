# emit-if-body.t: compile the transformation to a temp file and
# measure it. The caller sets ifchecksize.json to the size of the
# check code (including its jump) BEFORE calling this. On entry
# iftransw.json holds the transformation words. It leaves
# iflen.json = [trans_len] and iftransstart.json = [trans_start]
# (for the single-directive path; the CALL path leaves
# iflen.json = [12]). The caller then emits its check and copies
# ifbody.bin after it.
# The transformation may be a single directive (compiled by the
# depth-level file into a temp out.elf, as before) or a .t file.
# A .t-file transformation is NOT inlined: it is defined once as
# a subroutine (emit-if-body-subcall.t) and the body is a 12-byte
# CALL to it. Inlining would copy a dispatch-chain file into
# every If that names it, which grows the output exponentially
# (step-freshline.t names step-lower.t ninety times, and
# step-lower.t names step-lower-bang.t ninety times). The CALL
# keeps the output linear. Bodies nest: each nesting depth has
# its own backup files (mainN.elf, ifposN.json,
# iftransstartN.json), picked by ifdepth.json through
# emit-if-body-levels.t, so an inner body never clobbers an outer
# one. The depth is counted up here and back down at the end.
# Count the nesting depth up.
Open ifdepth.json
Store tmp.json
[1]
Take rest
Open tmp.json
Take answer
Sum
Store ifdepth.json
# Flags: not a .t file, CALL path not taken.
[0]
Store istransfile.json
[0]
Store ifcalldone.json
# Is the transformation one word ending in ".t"?
Open iftransw.json
If count = 1, emit-if-body-check.t
# If it is a .t file, the body is a CALL to its subroutine.
Open istransfile.json
If 1, emit-if-body-subcall.t
# Otherwise compile the single directive with the depth-level file.
Open ifcalldone.json
If 0, emit-if-body-levels.t
# Count the nesting depth back down.
Open ifdepth.json
Store a.json
[1]
Store b.json
Read sub.t
Store ifdepth.json
[]
