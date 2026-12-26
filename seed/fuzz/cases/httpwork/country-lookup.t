the country lookup: the visitor ip in the request, its first three parts, matched against the small geoip file. the file holds one prefix and country per line, like 203.0.113 Canada!
Flatten
Split ip
Take rest
Flatten
Take first
Split by "."
Gather 3
Take first
Flatten
Join words with "."
Add prefix
Reverse
Gather 2
Join words with space
Open geoip.txt
Take answer
Match prefix
Take first
Split by space
Take rest
Join words with space
Store country-value.json
Open country-value.json
