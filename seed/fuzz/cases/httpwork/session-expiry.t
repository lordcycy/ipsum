the expiry check: the session is good when its expiry day is today or later. the expiry and today as dates, and the expiry must not be before today!
Open session-this.json
Flatten
Take rest
Take rest
Take first
Store exp-y.json
Take answer
Take rest
Flatten
Take first
Store exp-m.json
Take answer
Take rest
Flatten
Store exp-d.json
Open exp-y.json
Store ctx.json
Open exp-m.json
Take rest
Open ctx.json
Take answer
Store ctx.json
Open exp-d.json
Take rest
Open ctx.json
Take answer
Join words with -
Store exp-date.json
[now]
Ymd?
Take answer
Take rest
Store today-date.json
Open exp-date.json
Store ctx.json
Open today-date.json
Take rest
Open ctx.json
Take answer
Is before?
Take answer
Store list.json
[false]
Read has-word.t
Count
If count = 1, session-ok.t
