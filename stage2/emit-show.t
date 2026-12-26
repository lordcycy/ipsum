# emit-show.t: compile a Show line (no rest words).
# The code is one call to cmd_show_fn (12 bytes). There is no
# data, so no jump over data. pos += 12.
Open call-cmd_show.json
Store bytes append out.elf
# Update pos: pos += 12. (Add would nest the number, so the
# constant is joined with Take answer instead.)
Open pos.json
Store tmp.json
[12]
Take rest
Open tmp.json
Take answer
Sum
Store pos.json
[]
