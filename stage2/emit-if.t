# emit-if.t: compile an If line.
# On entry the working list is the line's words; line.json holds
# the line's text, like "If b = true, Keep b". An If has a comma
# between the condition and the transformation. A line with no
# comma is a bad If, and the program prints an error for it.
# Split at the comma and count the pieces.
Open line.json
Split by ","
If count = 1, emit-if-bad.t
If count = 2, emit-if-good.t
[]
