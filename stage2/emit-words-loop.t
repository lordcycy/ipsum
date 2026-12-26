# emit-words-loop.t: one step of the loop over a directive's
# rest words. On entry the working list is the remaining rest
# words. It takes the first word, computes its table entry
# (ptr = text_base + offset, len = the word's length), appends
# [ptr, 0, len, 0] to table.json (the zeros make each entry
# 8 bytes when Bytes runs over the table), appends the word's
# bytes to out.elf, advances offset.json by the word's length,
# and leaves the working list as the remaining rest words, so
# the driver's Loop until count is 0 ends when none are left.
# Take the first word; the rest stays saved for the next step.
Take rest
Store rest.json
[]
Take answer
Store word.json
Length
Store wordlen.json
# ptr = text_base + offset.
Open textbase.json
Store tmp.json
Open offset.json
Take rest
Open tmp.json
Take answer
Sum
# Append ptr, 0, len, 0 to table.json, one number at a time.
Take rest
Open table.json
Take answer
Store table.json
[0]
Take rest
Open table.json
Take answer
Store table.json
Open wordlen.json
Take rest
Open table.json
Take answer
Store table.json
[0]
Take rest
Open table.json
Take answer
Store table.json
# Append the word's bytes to out.elf.
Open word.json
Codes
Store bytes append out.elf
# offset += word length.
Open offset.json
Store tmp.json
Open wordlen.json
Take rest
Open tmp.json
Take answer
Sum
Store offset.json
# Leave the remaining rest words as the working list.
Open rest.json
