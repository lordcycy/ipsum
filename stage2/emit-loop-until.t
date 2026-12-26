# emit-loop-until.t: compile the until form of a Loop line, like
# Loop(Add b) until count is 3. The inner line is compiled once,
# then a check is emitted after it, and the code jumps back to
# the inner code while the condition has not reached its value.
# This is a while layout: a jump to the check comes first, so
# the check runs BEFORE the inner code, and when the condition
# is already true at entry the inner line runs zero times, like
# the interpreters. (An earlier do-while layout ran it once and
# broke self-hosting.) There is no 1000-iteration cap here (the
# interpreters stop after 1000 tries): a condition that never
# turns true loops forever in the compiled program, so only use
# conditions that the inner line can make true.
# The suffix words are [until, cond, is, value] (suffix.json
# holds the text after ")", starting with a space, so the first
# split piece is empty and is dropped). Only the normal
# single-spaced form is handled: "until count is 3".
# The condition word is "count" (compared by its bytes, see the
# emit-until-c1..c5 chain) or any other word (checked with the
# runtime's word_in_list). A logic word as the condition (true,
# false, both, neither) is NOT special-cased here: it is treated
# like any other word, as a list-membership check, which is not
# what the interpreters do (they take a logic word as itself).
# Only "true" and "false" are supported as the target of a word
# condition; anything else is treated as "false".
# Parse the suffix words.
Open suffix.json
Split by space
Take rest
Store suffixwords.json
# The condition is the second word: drop "until", take first.
Take rest
Take first
Store condword.json
# The target value is the fourth word: drop three, take first.
Open suffixwords.json
Take rest
Take rest
Take rest
Take first
Store targetword.json
# Is the condition word "count"? Its bytes are
# 99, 111, 117, 110, 116. First check the length is 5.
[0]
Store countflag.json
Open condword.json
Codes
Store condcodes.json
Count
[]
Take answer
If 5, emit-until-c1.t
# The byte chain above sets countflag.json to [1] only when
# every byte matches. Dispatch on the flag.
Open countflag.json
If 1, emit-until-count.t
If 0, emit-until-word.t
[]
