# WebAuthn in Ipsum

Assertion verification and enrollment (passkey registration) as
pure Ipsum code, on top of the seven crypto commands (SHA-256,
base64url, CBOR, Random, P-256 arithmetic, ECDSA Verify
signature). No new interpreter command was needed, so nothing in
`ipsum.py` or `seed.s` changed for this. The registry wiring
(piece 8) is separate; this flow is reusable and takes rpId and
origin as inputs from the program, never hardcoded.

## The assertion flow (`verify.t`)

The request (`assert-request.json`) holds rpId, origin,
credentialId, clientDataJSON, authenticatorData, and signature,
all base64url text.

1. Decode each input with Decode base64url.
2. Parse clientDataJSON (Open parses the JSON object). Check its
   type is `webauthn.get`, its origin is the given origin, and
   its challenge is a stored single-use challenge. The challenge
   is checked and consumed FIRST, before type and origin, so a
   failed attempt never leaves a reusable challenge.
3. Hash the clientDataJSON bytes with Hash → clientDataHash.
4. authenticatorData: the first 32 bytes are the rpIdHash, which
   must equal Hash of the rpId. Byte 32 is flags; the
   user-present bit (0x01) must be set. Bytes 33-36 are the
   counter, big-endian, which must be greater than the stored
   counter for the credential.
5. The signed data is authenticatorData followed by
   clientDataHash. Hash that → the hash for verification.
6. Verify signature with [hash, DER signature, key-x, key-y]
   from the stored credential. True means genuine.
7. On success: update the stored counter and make a session. On
   any failure: no session, and the challenge is still consumed.

Each step is a `.t` file (`v-*.t`), gated on `status.json`,
which holds `["ok"]` or `["rejected", "<reason>"]`. The main
file is `Read` plus `If ok, <step>.t` lines. Success prints
`accepted`; failure prints `rejected <reason>`. Reasons:
`bad-input, bad-type, bad-origin, bad-challenge, bad-rpid,
bad-flags, bad-counter, bad-signature, bad-credential,
bad-attest, bad-cose, bad-authdata, bad-duplicate`.

## Enrollment (`register.t`)

The request (`enroll-request.json`) holds rpId, origin,
clientDataJSON, and the attestation object (CBOR). The client
data is checked the same way (type `webauthn.create`, origin,
challenge). The attestation object is CBOR-decoded; its fmt,
attStmt, and authData are read out. The authData must carry the
attested-data bit (0x40) as well as user-present, and be long
enough to hold the attested credential data. The COSE key must
be ES256: kty 2, alg -7, crv 1, x and y 32 bytes each.

Supported formats, and nothing else is stored:

- `none`: attStmt must be empty. The key is trusted as the
  format defines.
- `packed` self-attestation only: attStmt alg must be -7, no
  x5c certificate (a certificate chain is rejected — the flow
  cannot verify one), and the attestation signature must verify
  over authenticatorData || Hash(clientDataJSON) with the new
  key, using Verify signature.

If a format cannot be verified, it is rejected and nothing is
stored. A credential id is never stored twice. Success prints
`registered <credentialId>`.

## State and sessions

State lives in files beside the flow, because Serve rewinds the
heap per request and in-memory state does not survive:

- `challenges.json`: an array of base64url challenge strings,
  single-use. `issue-challenge.t` makes a fresh one (Random 32,
  base64url-encoded) and stores it.
- `credentials.json`: an array of `[credentialId, x, y,
  counter]`, with x and y base64url text and counter a number.
- `sessions.json`: an array of `[token, credentialId, expY,
  expM, expD]`. The token is Random 32, base64url-encoded. The
  expiry is today plus seven days as numeric year, month, day
  (numbers, not a string, so there is no zero-padding problem),
  computed by `expiry.t`, with month and year rollover and the
  leap-year rule (divisible by 4, unless by 100, unless also by
  400). There is no session-check helper yet: the registry
  checks expiry by comparing the stored numbers against today.

## Files

- `verify.t`, `v-*.t`: the assertion flow.
- `register.t`, `r-*.t`: enrollment (plus `r-bad-*.t` reject
  files, shared with verification).
- `v-type.t`, `r-type.t`: the client-data type checks.
- `math-run.t`: runs a stashed math line (see the trap below).
- `has-word.t`: exact-word membership/equality via Match.
- `counter-val.t`: four big-endian counter bytes as one number.
- `len-check.t`: is a list longer than a given number?
- `get-*.t`: pull one field out of a JSON object.
- `expiry.t`, `exp-*.t`: today plus seven days.
- `issue-challenge.t`: make and store a fresh challenge.
- `test-*.ipsum`: drivers for `run-tests.py`.
- `fixtures/`: the real OpenSSL assertion and enrollments
  (P-256 key d = c9afa9d8...f6721), plus `gen-fixtures.py`.
- `tamper/`: tamper-case requests, built by `make-tamper.py`.
- `gen-seed-tests.py`: builds `seed/tests/126-131` from the
  fixtures (inline vectors, no hand transcription).

## Tests

- `python3 run-tests.py` — 13 end-to-end cases, each run under
  BOTH interpreters in its own fresh temp dir (the flow mutates
  state, so the two interpreters must not share a dir): the
  real assertion accepted (session made, counter 0 to 1,
  challenge consumed); six tamper cases rejected in both
  (flipped signature, wrong origin, wrong challenge, replay,
  old counter, wrong rpId), plus bad flags; both enrollments
  registered; flipped packed signature rejected; challenge
  issuing; expiry boundaries.
- `python3 ../ipsum.py --test` — 13 WebAuthn checks (Python
  side only).
- `seed/tests/126-131` — compare tests with inline vectors:
  real assertion true, tamper false, counter arithmetic,
  client-data parsing, COSE key extraction, expiry arithmetic.

## Traps this flow is built around

- `Add =?` does not add the word `=?`. A line ending in `=?`
  is read as a question before it is read as a directive, so
  the line is never an Add. A math line is stored in
  `mathline.json` (without its question mark) and `math-run.t`
  appends the question mark itself from a list literal.
- `Keep` with a word that is not in the list is a no-op, not
  an empty result. Membership and equality are tested with
  `has-word.t` (Match-based), never with Keep.
- `If` lowercases its condition word, while word matching is
  case-sensitive, so a mixed-case condition never matches.
  All conditions here are lowercase words or numbers.
- `If result = neither` does NOT work. `result` is not
  special; it is just a word-in-list check. Failures are
  caught by testing for the expected value (`true`) with
  has-word.t, so `neither` and `false` both reject.
- Numbers that pass through a dynamic `Add`/`Run` line come
  back as text (the line is text). Records are appended with
  Gather/Take answer, never through Run, so counters and
  expiry years stay numbers in the stored JSON.
- A multi-argument dynamic line must be built with
  Reverse/Add/Reverse: `Add` appends at the end, and a single
  Reverse would reverse the arguments too. (Two-item lines
  like `Remove <token>` are unaffected.)
- A comment line must start lowercase and end with `!`. A
  line starting with a capital letter is executed as a
  command (this bit `exp-feb.t` once).
- The seed's `Get` prints the item but does not set the last
  answer (Python's does). The flow never relies on Get's
  answer; the expiry month length is an If chain instead.
  That divergence is NOT fixed here — `seed.s` belongs to the
  registry rebuild work — it is recorded here for the seed fix.
- OpenSSL signing: `openssl pkeyutl -sign -rawin` DOUBLE-hashes
  with EC keys in OpenSSL 3.0 (the `-rawin` flag is ignored
  for EC), so a signature made that way does not verify
  against the preimage hash. `gen-fixtures.py` signs with
  `openssl dgst -sha256 -sign` and verifies the same way.
