#!/usr/bin/env python3
"""Generate the WebAuthn seed compare tests (126-131) with inline
vectors taken straight from the fixtures, so nothing is transcribed
by hand. Writes seed/tests/120-*.ipsum .. 125-*.ipsum.
"""
import base64
import hashlib
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, "fixtures")
TESTS = os.path.join(HERE, "..", "seed", "tests")


def b64u_dec(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def b64u_enc(b):
    return base64.urlsafe_b64encode(b).decode().rstrip("=")


def load(name):
    with open(os.path.join(FIX, name)) as f:
        return json.load(f)


def write(name, text):
    with open(os.path.join(TESTS, name), "w") as f:
        f.write(text)
    print("wrote", name)


def byteline(b):
    return "[" + ", ".join(str(x) for x in b) + "]"


req = load("assert-request.json")
auth = b64u_dec(req["authenticatorData"])
cd = b64u_dec(req["clientDataJSON"])
cdhash = hashlib.sha256(cd).digest()
vhash = hashlib.sha256(auth + cdhash).digest()
sig = b64u_dec(req["signature"])
creds = load("credentials.json")
x = b64u_dec(creds[0][1])
y = b64u_dec(creds[0][2])

# 120: the real assertion verifies true.
write("126-webauthn-assert-true.ipsum",
      "[%s, %s, %s, %s]\nVerify signature\nShow\n" % (
          byteline(vhash), byteline(sig), byteline(x), byteline(y)))

# 121: tamper cases verify false (a flipped byte inside r, a flipped
# hash byte, and the other square root of y, which is a valid point
# but the wrong key).
sig_bad = bytearray(sig)
sig_bad[10] ^= 1
vhash_bad = bytearray(vhash)
vhash_bad[0] ^= 1
p = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
y_bad = (p - int.from_bytes(y, 'big')).to_bytes(32, 'big')
write("127-webauthn-assert-tamper.ipsum",
      "[%s, %s, %s, %s]\nVerify signature\nShow\n"
      "[%s, %s, %s, %s]\nVerify signature\nShow\n"
      "[%s, %s, %s, %s]\nVerify signature\nShow\n" % (
          byteline(vhash), byteline(bytes(sig_bad)), byteline(x), byteline(y),
          byteline(bytes(vhash_bad)), byteline(sig), byteline(x), byteline(y),
          byteline(vhash), byteline(sig), byteline(x), byteline(y_bad)))

# 122: the counter arithmetic: four byte values as one big-endian number,
# and the greater-than check the flow uses.
write("128-webauthn-counter.ipsum",
      "[1]\n0 * 16777216 =?\nTake answer\n0 * 65536 =?\nTake answer\n"
      "0 * 256 =?\nTake answer\nSum\nShow\n"
      "[0]\n0 * 16777216 =?\nTake answer\n0 * 65536 =?\nTake answer\n"
      "1 * 256 =?\nTake answer\nSum\nShow\n"
      "[0]\n1 * 16777216 =?\nTake answer\n0 * 65536 =?\nTake answer\n"
      "0 * 256 =?\nTake answer\nSum\nShow\n"
      "1 > 0 =?\nShow\n0 > 0 =?\nShow\n")

# 123: the client data: decode it, hash it, and read its fields.
write("129-webauthn-clientdata.ipsum",
      "%s\nStore bytes cd.json\nHash\nShow\n"
      "Open cd.json\nKeep type\nSplit by space\nTake rest\n"
      "Join words with space\nShow\n"
      "Open cd.json\nKeep challenge\nSplit by space\nTake rest\n"
      "Join words with space\nShow\n"
      "Open cd.json\nKeep origin\nSplit by space\nTake rest\n"
      "Join words with space\nShow\n" % byteline(cd))

# 124: the COSE key: decode it and read the x and y coordinates and the
# algorithm. The COSE bytes come from the enrolled credential.
enroll = load("enroll-request-packed.json")
att = b64u_dec(enroll["attestationObject"])
# The authData is the last value of the attestation map, 148 bytes,
# and the COSE key is its last 77 bytes.
cose = att[-77:]
assert cose[0] == 0xa5 and len(cose) == 77, "COSE not found"
write("130-webauthn-cose.ipsum",
      "%s\nDecode cbor\nStore coseobj.json\n"
      "Open coseobj.json\nKeep -2\nTake first\nFlatten\nTake rest\n"
      "Flatten\nFlatten\nEncode base64url\nShow\n"
      "Open coseobj.json\nKeep -3\nTake first\nFlatten\nTake rest\n"
      "Flatten\nFlatten\nEncode base64url\nShow\n"
      "Open coseobj.json\nKeep 3\nTake first\nFlatten\nTake rest\n"
      "Flatten\nFlatten\nShow\n" % byteline(cose))

# 125: the expiry arithmetic: Dec 28 + 7 rolls into January, and the
# leap-year rules (divisible by 4, except centuries, except 400s).
write("131-webauthn-expiry.ipsum",
      "28 + 7 =?\nShow\n35 > 31 =?\nShow\n35 - 31 =?\nShow\n"
      "12 + 1 =?\nShow\n13 > 12 =?\nShow\n2026 + 1 =?\nShow\n"
      "2028 % 4 =?\nShow\n2028 % 100 =?\nShow\n"
      "2100 % 4 =?\nShow\n2100 % 100 =?\nShow\n2100 % 400 =?\nShow\n"
      "2000 % 4 =?\nShow\n2000 % 100 =?\nShow\n2000 % 400 =?\nShow\n")

print("done")
