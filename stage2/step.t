# step.t: compile one target line. Run once per line by the
# compiler's loop. The working list on entry is the remaining
# lines, sentinel last. On exit it is the remaining lines again,
# one shorter, so the loop ends when only the sentinel is left.
#
# It takes the first line, saves the rest, and compiles the
# line. The line's kind is found from its first byte: 91 ([)
# is a list, 34 (") is a quoted string, 76 (L) is Loop, 73 (I)
# is If. Anything else is a directive or a question. Each
# emitter, when it runs, leaves the working list empty, so the
# later checks do not fire and the fallthrough only runs when
# no emitter matched.

# Take the first line. The rest stays as the working list.
Take rest
Store lines.json
# Isolate the line: clear the list, then put the line in alone.
[]
Take answer
# Save the line's text for the emitters (list literals and
# questions need the whole text, not just the words).
Store line.json
# If the line is empty there is nothing to compile.
Count
# (The count is the last answer. The emitters below handle an
# empty line by doing nothing; the reload at the end still runs.)
# Split the line into words and save them for the emitter.
Split by space
Store words.json
# Comments emit nothing: step-comment.t sets skipflag.json to
# [1] for a comment line (and tracks a multi-line comment in
# comment.json). A question line is not a comment and dispatches
# normally.
Read step-comment.t
Open skipflag.json
If 0, emit-dispatch.t
# Reload the remaining lines for the next step.
Open lines.json
