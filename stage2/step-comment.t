# step-comment.t: decide whether this line is skipped as a
# comment. comment.json holds [1] while inside a multi-line
# comment, [0] otherwise. skipflag.json is set to [1] when this
# line is skipped, [0] when it compiles normally.
# Default: a fresh line, not in a comment, not skipped.
[0]
Store skipflag.json
Open comment.json
Take first
If 1, step-incomment.t
# If we were in a comment, step-incomment.t set skipflag to [1];
# the fresh-line check must not run (it would reset it to [0]).
Open skipflag.json
If 0, step-freshline.t
[]
