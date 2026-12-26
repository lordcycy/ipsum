the country for the visitor, from the ip in the saved request, looked up in the small geoip file. the saved request keeps the ip as its own item; the lowered list has it flattened into one text, so the lookup reads the saved one. no match, or no ip, leaves the country empty!
Open request.json
If ip = false, country-empty.t
If ip = true, country-lookup.t
