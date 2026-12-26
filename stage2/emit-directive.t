# emit-directive.t: compile a directive or a question line.
# The working list on entry is [first_byte] (from step.t). The
# emitter leaves the list empty when it runs.
# This first version handles Show (no rest words) and the
# unknown command. Other commands are added one by one.
# The words are in words.json. Show is the first word.
Open words.json
Take first
# If the first word is Show, emit call cmd_show_fn (12 bytes).
# No data, so no jump. pos += 12.
If Show, emit-show.t
# If the first word is show (lowercase), same.
If show, emit-show.t
# Otherwise it is a command this compiler does not know yet:
# emit the runtime's "I do not know the command" message.
# (A full unknown-command emitter is added with the rest.)
# For now, leave the list empty so the dispatch falls through.
[]
