# The Fake Drug Deals Registry — design (Alethey, Dec 8, 2026)

## What it is

A public registry of fake drug deals. People register when they
made a fake deal with someone, so others can look a dealer up
before buying from them.

## A dealer

A dealer is a person, identified by:

- The contact they use: a phone number, a Telegram username,
  or a Signal username.
- The name they go by (their alias).
- The place they operate: the street corner, the city, and the
  country.

The contact is the stable key. A dealer can move corners,
but the contact is what links their reports together.

The contact is stored in the field named `phone`, in the stored
format and in the page addresses (`/dealer?phone=...`), and
that name stays on purpose: the field holds a phone number, a
Telegram username, or a Signal username, and nothing else in
the stored format or the addresses changes because of it. The
report form says so plainly: its contact field is labelled
"Contact: phone number, Telegram username, or Signal username",
with a note under it saying to give one of the three.

## A report

One fake deal is one report. A report says:

- Who the dealer is (contact: a phone number, a Telegram
  username, or a Signal username).
- What happened, in the reporter's own words — one field,
  "Tell us what happened" (what was asked for, what was got,
  and the story of the deal, all in the reporter's words).
- When it happened (the date, from the time link).

A dealer can have many reports, one per fake deal. Reports are
newest first.

## Pages

- `/` (home): the search form, a short description of what the
  registry is, and links to report a fake deal and to browse the
  dealers and the cities. No dealer list: the dealers live on
  the dealers page, so the home page stays clean and simple.
- `/dealers`: every dealer — contact, name, corner, city, country,
  report count, last-report date — each linking to its dealer
  page (`/dealer?phone=...`). Read fresh on every visit, so a
  dealer reported since the server started shows at once. When
  no dealer has been reported yet, it says so and links to the
  report form.
- `/cities`: every city with a reported dealer, each city once,
  sorted, each linking to the search for that city
  (`/search?q=<city>`), which already matches by city
  case-insensitively. Cities are grouped by a normalized key
  (lowercase, accents folded, punctuation dropped), so
  `Montreal` and `Montréal` are one city, shown under the
  first spelling seen. When no dealer has been reported yet, it
  says so and links to the report form.
- `/search`: the dealers matching the word asked for, or every
  dealer when no word was given. The search box covers all the
  fields: contact (phone, Telegram username, or Signal
  username), name, corner, city, country. Its placeholder says
  so: "Phone, Telegram, Signal, name, corner, city, country".

## Looking someone up

Search by contact (phone number, Telegram username, or Signal
username), by name, by street corner, by city, or by
country. The search ignores case and ignores punctuation and
accents in the comparison, so a lowercase name finds the
dealer, "la fee" finds a dealer named "Mia (La Fée)", and the
dealer is shown as written. The result shows:

- Who is making fake drug deals there.
- How many reports each dealer has.
- The date of each dealer's last report.
- The details of each report: what happened, and when.

## Recency

A dealer who has not made a fake drug deal in a long time, about
ten years, has got their act together and stopped. The registry
shows the date of each dealer's last report, so a dealer with no
recent reports reads as clean. The clean note compares the
last-report year against ten years back from today, worked out
from the current year, so it stays right as the years pass. Old
reports stay on the record; they are history, not a current
warning.

## Country pre-fill

The report form fills in the country from the visitor's address
when it is known, so the visitor only corrects it if it is wrong.
The visitor can always change it. The lookup reads a small file
of prefixes on the server; a full lookup for every address on
earth belongs in the interpreter, not in the form, so until that
exists the form only pre-fills the addresses the file knows, and
stays empty for the rest. The file ships empty, and no partial
file ships with it: the most it can ever hold is 8000 lines,
which covers a fraction of a percent of all addresses, so a
partial file would fill the field for almost nobody while
looking like a database. The operator can build one for chosen
countries from the free DB-IP Lite database; the deploy step is
in DATA.md.

## Private pages: passkey login

The stats and moderation pages are for Alethey only, and they
open with his passkey, not a password or a shared secret. He
enrolls the passkey once, on `/enroll`, and signs in on
`/login`; a good sign-in makes a session good for seven days,
and the session token rides in the page links (`?session=...`).

The token has to travel in the URL because the server cannot
read headers or cookies, so it is visible in the address bar
while it is used. That is the trade, stated plainly: anyone
who sees the token in those seven days can open the private
pages with it, so Alethey signs in on his own device and does
not share the link. The token is random, single-purpose, and
dies after seven days; a new sign-in makes a new one.

Enrollment is first-come, first-served by design: only the
first passkey can be enrolled through the page. That keeps a
stranger from adding their own passkey after Alethey enrolled
his. If he loses his passkey, the operator clears the stored
credential by hand and he enrolls again. The public pages
never ask for a passkey, and the login and enroll pages are
the only pages on the site with JavaScript.

## What this replaces

The earlier registry was built around DEA-published fake pharmacy
websites (online dealers with a site, a product, a region). That
was the wrong shape. This registry is street-level: individual
dealers, contacts (phone numbers, Telegram and Signal
usernames), street corners, and deal reports from the
public. An earlier street-level draft had the location as
corner only, and split each report into asked, got, and
description fields. This version adds city and country to the
location, and folds the report into a single note field.
