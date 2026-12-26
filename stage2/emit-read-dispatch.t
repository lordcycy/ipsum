# emit-read-dispatch.t: the file is emit-dispatch.t. Emit a CALL
# to the dispatcher subroutine into the main out.elf, defining
# the subroutine first when it is not in the registry yet.
# readname.json already holds [emit-dispatch.t]; the lookup sets
# subaddr.json and subfound.json, and emit-read-call.t emits the
# 12-byte CALL and advances pos by 12. Leaves the list empty.
# subaddr.json holds the dispatcher's address when emit-sub.t
# returns: the definition saves it in a per-level file and
# restores it after the inner compilation, so nested definitions
# cannot leave the wrong address behind.
Read emit-sub-lookup.t
Open subfound.json
If 0, emit-sub.t
Read emit-read-call.t
[]
