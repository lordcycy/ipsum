# emit-read-call.t: emit a 12-byte CALL to the subroutine address
# in subaddr.json into the main out.elf (a Read of emit-dispatch.t
# becomes a call to the dispatcher subroutine at runtime) and
# advance pos by 12. The address is below 2^32, so the 8-byte
# immediate is its 4 little-endian bytes followed by four zero
# bytes. Leaves the list empty.
[72, 184]
Store bytes append out.elf
Open subaddr.json
Take first
Bytes
Store bytes append out.elf
[0, 0, 0, 0]
Store bytes append out.elf
[255, 208]
Store bytes append out.elf
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
