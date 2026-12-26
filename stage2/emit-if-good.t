# emit-if-good.t: compile a well-formed If line.
# On entry the working list is [head, transformation] (the line
# split at the comma by emit-if.t). It parses the head into a
# condition and a value (default "true"), parses the
# transformation words, then dispatches on the condition kind:
# "count" goes to emit-if-count.t, a logic word goes to
# emit-if-logic.t, any other word goes to emit-if-word.t.
# A flag file ifdone.json marks that a handler ran, so only one
# runs. Each handler leaves the list empty. (The flag is set
# below, just before the dispatch, so it does not clobber the
# [head, transformation] list the parse needs.)
# Parse head and transformation.
Take rest
Store iftrans.json
[]
Take answer
Store ifhead.json
# Parse the head words: "If cond" or "If cond = value".
Open ifhead.json
Split by space
Take rest
Store ifheadrest.json
Open ifheadrest.json
Take first
Store ifcond.json
[]
Take answer
Flatten
Store ifvalrest.json
# Default the value to "true"; overwrite it if one is given.
["true"]
Store ifval.json
Open ifvalrest.json
If count = 2, emit-if-has-value.t
# Parse the transformation words, dropping a leading empty word
# from the space after the comma.
Open iftrans.json
Split by space
Store iftranswords.json
Take rest
Store ifrest.json
[]
Take answer
Store iffirst.json
Open iftranswords.json
Store iftransw.json
Open iffirst.json
Length
If 0, emit-if-use-rest.t
# Flag: no handler has run yet.
[0]
Store ifdone.json
# The condition word's first byte and length, for telling a
# logic word (true, false, both, neither) from any other word.
# (An "If true" check cannot do this: "true" is a logic word,
# so its value is always "true" no matter what is in the list.)
Open ifcond.json
Codes
Take first
Store ifcondfirst.json
Open ifcond.json
Length
Store ifcondlen.json
# Dispatch on the condition kind.
# "count" is found by Find. (An "If count" check cannot work:
# "count" as a condition means the list length, not the word.)
# Find does not set last_answer when the word is absent, so a
# stale answer would make a non-"count" word look like "count".
# Reset last_answer to [] first: Take first on a one-item list
# leaves the rest ([]) as the answer, so an absent "count" now
# counts 0 instead of reusing whatever answer came before.
[0]
Take first
Open ifcond.json
Find count
[]
Take answer
Flatten
If count = 1, emit-if-count.t
Open ifcondfirst.json
If 116, emit-if-maybe-true.t
Open ifcondfirst.json
If 102, emit-if-maybe-false.t
Open ifcondfirst.json
If 98, emit-if-maybe-both.t
Open ifcondfirst.json
If 110, emit-if-maybe-neither.t
Open ifdone.json
If 0, emit-if-word.t
[]
