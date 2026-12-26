the city from one dealer: take its city, and keep it when no dealer from that city is listed yet. the key is the city lowercased with its spaces dashed, compared on plain forms, so Montreal, Montréal, and MONTREAL are one city: the match folds accents to their base and drops punctuation, and the first spelling seen is the one shown!
Take rest
Store cities-rest.json
Take answer
Reverse
Take first
Flatten
Take rest
Take rest
Take rest
Take first
Store city-this.json
Open city-this.json
Make lower
Split by space
Join words with "-"
Store city-key.json
Open city-key.json
Add zz-key
Flatten
Reverse
Join words with space
Take rest
Open cities-keys.json
Take answer
Match zz-key
Count
If count = 0, city-add.t
Open cities-rest.json
