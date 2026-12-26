# emit-if-body-compile.t: compile the transformation (in
# iftransw.json) into the current out.elf, which the caller has
# already redirected to a fresh temp file at the body's address.
# This only runs for a single directive now: a .t-file
# transformation is a subroutine CALL (emit-if-body-subcall.t),
# handled before the level file is reached, so it never gets
# here. Leaves the list empty.
Read emit-if-body-directive.t
[]
