the day row: count one day of visits, add its row, and leave the rest of the lines!
Take rest
Store stats-rest.json
Take answer
Reverse
Take first
Split by space
Take first
Store stats-date.json
Add Keep
Flatten
Reverse
Gather
Take rest
Open stats-rest.json
Gather
Take answer
Run
Take first
Flatten
Count
Take answer
Add 1
Flatten
Sum
Take rest
Open stats-date.json
Take answer
Join words with ": "
Take rest
Open stats-rows.json
Take answer
Store stats-rows.json
Open stats-date.json
Add Remove
Flatten
Reverse
Gather
Take rest
Open stats-rest.json
Gather
Take answer
Run
Take first
Flatten
Store stats-rest.json
