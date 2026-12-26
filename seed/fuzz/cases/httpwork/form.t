the report form page: the form itself, with any missing fields listed above it, and the country already filled in from the visitor's address when it is known. the visitor can still change it before submitting. the request items are dropped first, so they never leak into the page!
Store request-form.json
Read country.t
Store country-value.json
Open request-form.json
Remove get post /report ip
Keep missing
Join words with "</p><p>"
Add </head><body><header><h1>Report a fake deal</h1></header><main><p>
Read style.t
Add <html><head><title>Report a fake deal</title>
Reverse
Add </p><form action="/report" method="post"><label>Contact: phone number, Telegram username, or Signal username <input type="text" name="phone" required></label><p>Give one contact: a phone number, a Telegram username, or a Signal username.</p><label>Name <input type="text" name="name" required></label><label>Corner <input type="text" name="corner" required></label><label>City <input type="text" name="city" required></label><label>Country <input type="text" name="country" value="
Store form-page.json
Open country-value.json
Join words with space
Open form-page.json
Take answer
Add " required></label><label>Tell us what happened <input type="text" name="note" required></label><input type="submit" value="Report"></form><p><a href="/">Home</a></p></main></body></html>
Join words with space
