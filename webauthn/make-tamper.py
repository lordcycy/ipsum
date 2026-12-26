#!/usr/bin/env python3
"""Build tamper-case request files from the real fixtures.

Pure Python (base64 + JSON only): tamper cases do not need valid
signatures, because the check they target fires before Verify.
Writes tamper/*.json next to this script.
"""
import base64
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, "fixtures")
OUT = os.path.join(HERE, "tamper")
os.makedirs(OUT, exist_ok=True)


def b64u_dec(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def b64u_enc(b):
    return base64.urlsafe_b64encode(b).decode().rstrip("=")


def load(name):
    with open(os.path.join(FIX, name)) as f:
        return json.load(f)


def save(name, obj):
    with open(os.path.join(OUT, name), "w") as f:
        json.dump(obj, f, indent=2)
    print("wrote", name)


base = load("assert-request.json")

# Wrong signature: flip one bit of the first signature byte.
req = dict(base)
sig = bytearray(b64u_dec(base["signature"]))
sig[0] ^= 1
req["signature"] = b64u_enc(bytes(sig))
save("assert-bad-sig.json", req)

# Wrong origin: clientDataJSON with a different origin (no re-sign;
# the origin check fires before the signature check).
cd = json.loads(b64u_dec(base["clientDataJSON"]))
cd["origin"] = "https://evil.example.com"
req = dict(base)
req["clientDataJSON"] = b64u_enc(json.dumps(cd, separators=(",", ":")).encode())
save("assert-bad-origin.json", req)

# Wrong challenge: a challenge that was never stored.
cd = json.loads(b64u_dec(base["clientDataJSON"]))
cd["challenge"] = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
req = dict(base)
req["clientDataJSON"] = b64u_enc(json.dumps(cd, separators=(",", ":")).encode())
save("assert-bad-challenge.json", req)

# Wrong rpId: authenticatorData whose rpIdHash is for another rpId.
auth = bytearray(b64u_dec(base["authenticatorData"]))
auth[0:32] = hashlib.sha256(b"other.example.com").digest()
req = dict(base)
req["authenticatorData"] = b64u_enc(bytes(auth))
save("assert-bad-rpid.json", req)

# Old counter: the stored counter is 5, the assertion carries 1.
creds = load("credentials.json")
creds[0][3] = 5
save("credentials-counter5.json", creds)

# Packed enrollment with a flipped attestation signature bit. The DER
# signature bytes sit verbatim inside the CBOR blob, so flipping one
# bit there keeps the CBOR structure valid.
enroll = load("enroll-request-packed.json")
att = bytearray(b64u_dec(enroll["attestationObject"]))
# The packed signature is a DER SEQUENCE starting 0x30; find the
# attestation signature by locating the sig bytes from the fixture.
sig_der = open(os.path.join(FIX, "sig-enroll.der"), "rb").read()
idx = att.find(sig_der)
if idx < 0:
    sys.exit("packed signature bytes not found in attestation object")
att[idx] ^= 1
enroll["attestationObject"] = b64u_enc(bytes(att))
save("enroll-bad-packed-sig.json", enroll)

# Wrong flags: user-present bit clear (authenticatorData flags 0x00).
auth = bytearray(b64u_dec(base["authenticatorData"]))
auth[32] = 0x00
req = dict(base)
req["authenticatorData"] = b64u_enc(bytes(auth))
save("assert-bad-flags.json", req)

print("done")
