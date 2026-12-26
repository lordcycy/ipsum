# emit-sub-call.t: emit a 12-byte CALL to the subroutine address
# in subaddr.json as an If body (into ifbody.bin), and set
# iflen.json to [12] and ifcalldone.json to [1]. The address is
# below 2^32, so the 8-byte immediate is its 4 little-endian
# bytes followed by four zero bytes. Leaves the list empty.
[]
Store bytes ifbody.bin
[72, 184]
Store bytes append ifbody.bin
Open subaddr.json
Take first
Bytes
Store bytes append ifbody.bin
[0, 0, 0, 0]
Store bytes append ifbody.bin
[255, 208]
Store bytes append ifbody.bin
[12]
Store iflen.json
[1]
Store ifcalldone.json
[]
