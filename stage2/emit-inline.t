# emit-inline.t: inline the .t file named in readname.json.
# The compiler has no runtime Read, so a Read line in the target
# is compiled by compiling the named file's lines right here,
# at this point in out.elf. The outer target's remaining lines
# are pushed onto the read stack first (emit-push-lines.t) and
# popped back after (emit-pop-lines.t), so a Read inside the
# inlined file does not lose them: nested Reads stack up and
# unwind in order. Leaves the list empty; step.t reloads
# lines.json after this.
# Push the outer lines onto the read stack.
Read emit-push-lines.t
# Open the .t file by its computed name: build the line
# "Open <filename>" and Run it. Run leaves the file's lines
# as one nested item, so Flatten them, add the sentinel the
# way compiler.ipsum does, and make them the lines to compile.
Open readname.json
Add Open
Flatten
Reverse
Join words with space
Run
Flatten
Add sentinel-done!
Store lines.json
# Compile those lines with the same step loop the compiler
# uses. This runs on the interpreter (Python or seed) at
# compile time; each line's machine code goes to out.elf.
Open lines.json
Loop(Read step.t) until count is 1
# Pop the outer target's remaining lines back into lines.json,
# and leave the list empty so step.t's reload at the end of the
# outer step works cleanly.
Read emit-pop-lines.t
[]
