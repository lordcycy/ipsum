# emit-run.t: compile a Run line (no rest words). The words setup
# emits the rt_setup_words call with no words (so the command sees
# an empty word list, never a stale one), then this emits the call
# to cmd_run_fn (12 bytes). cmd_run_fn is the minimal Run from
# rt-helpers.s: it runs the next line (an arithmetic question, an
# Open, or a plain question) on the target list. pos += 12.
# Leaves the list empty.
Read emit-words-setup.t
Open call-cmd_run.json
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
