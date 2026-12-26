# emit-if-body-subcall.t: the If transformation is a .t file.
# Look it up in the subroutine registry (readname.json is set
# from iftransw.json first); define it if it is not there yet,
# then write a 12-byte CALL to it as the body. The body is a
# call, not an inlined copy, so a dispatch-chain file is compiled
# once and called from every If that names it, and the output
# stays linear. Leaves the list empty.
# subaddr.json holds this subroutine's address when emit-sub.t
# returns: the definition saves it in a per-level file and
# restores it after the inner compilation, so nested definitions
# cannot leave the wrong address behind.
Open iftransw.json
Store readname.json
Read emit-sub-lookup.t
Open subfound.json
If 0, emit-sub.t
Read emit-sub-call.t
[]
