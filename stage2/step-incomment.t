# step-incomment.t: this line falls inside a multi-line comment.
# Skip it. If it ends with '!' (byte 33), the comment ends here.
[1]
Store skipflag.json
Open line.json
Codes
Reverse
Take first
If 33, step-incomment-end.t
[]
