the search page: the dealers matching the word asked for, or
every dealer when no word was given!
If q = true, Match q
If q = false, Remove GET /search
If count = 0, Add no dealers found
Join words with "</p><p>"
Add <html><head><title>Search the registry</title></head><body><h1>Search the registry</h1><form action="/search" method="get"><input type="text" name="q"><input type="submit" value="Search"></form><h2>Dealers</h2><p>
Reverse
Add </p><p><a href="/">Home</a></p></body></html>
Join words with space
