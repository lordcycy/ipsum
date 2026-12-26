the report page: a form to report a fake deal, and the submission that stores it. a get shows the form. a post with every required field stores the report and shows the dealer. a post with a field missing shows the form again, saying what is missing. the request is saved first, then lowered, so the method reads as post or get!
Read log.t
Store request.json
Make lower
If phone = false, Add missing phone
If name = false, Add missing name
If corner = false, Add missing corner
If city = false, Add missing city
If country = false, Add missing country
If note = false, Add missing note
If get = true, Remove missing
If post = true, submit-gate.t
If get = true, form.t
If missing = true, form.t
