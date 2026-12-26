#!/usr/bin/env python3
"""Build the WebAuthn test fixtures with OpenSSL as the independent
reference: the P-256 key, the signatures, and the SHA-256 hashes all
come from OpenSSL, never from Ipsum's own code. The fixtures live in
fixtures/ (pristine state); run-tests.sh copies them over the working
files before each case, so every case starts from the same state.

The key is the known test key d =
c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721
(the same d the Point/Verify suites use).

Usage: python3 gen-fixtures.py
Writes fixtures/assert-request.json, fixtures/challenges.json,
fixtures/credentials.json, fixtures/sessions.json,
fixtures/enroll-request-none.json, fixtures/enroll-request-packed.json,
fixtures/enroll-challenges.json, and prints the inline vectors for
the seed compare tests.
"""

import base64
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, 'fixtures')
os.makedirs(FIX, exist_ok=True)

D_HEX = 'c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721'
RPID = 'fakedrugdealsregistry.6crl.com'
ORIGIN = 'https://fakedrugdealsregistry.6crl.com'


def b64url(data):
    return base64.urlsafe_b64encode(data).decode().rstrip('=')


def run(args, data=None):
    r = subprocess.run(args, input=data, capture_output=True)
    if r.returncode != 0:
        print('openssl failed:', ' '.join(args), file=sys.stderr)
        print(r.stderr.decode(), file=sys.stderr)
        sys.exit(1)
    return r.stdout


def sha256_openssl(data):
    return run(['openssl', 'dgst', '-sha256', '-binary'], data)


# --- the key: SEC1 DER private key for d, then OpenSSL's own
# public key out of it (04 || x || y). ---
def der_len(n):
    if n < 128:
        return bytes([n])
    body = n.to_bytes((n.bit_length() + 7) // 8, 'big')
    return bytes([0x80 | len(body)]) + body


def der_tlv(tag, body):
    return bytes([tag]) + der_len(len(body)) + body


d_bytes = bytes.fromhex(D_HEX)
# ECPrivateKey ::= SEQUENCE { INTEGER 1, OCTET STRING d,
#   [0] OID P-256, [1] BIT STRING pub (absent: OpenSSL derives it) }
oid_p256 = bytes.fromhex('06082a8648ce3d030107')
priv_der = der_tlv(0x30, der_tlv(0x02, b'\x01')
                   + der_tlv(0x04, d_bytes)
                   + der_tlv(0xa0, oid_p256))
with open(os.path.join(FIX, 'priv.der'), 'wb') as f:
    f.write(priv_der)
pub_der = run(['openssl', 'ec', '-in', os.path.join(FIX, 'priv.der'),
               '-inform', 'DER', '-pubout', '-outform', 'DER'])
# SubjectPublicKeyInfo ends with 65 bytes: 04 || x (32) || y (32).
pub_point = pub_der[-65:]
assert pub_point[0] == 0x04, pub_der.hex()
qx, qy = pub_point[1:33], pub_point[33:65]
print('public x:', qx.hex())
print('public y:', qy.hex())

# --- the assertion: a real one, signed by OpenSSL. ---
challenge = os.urandom(32)
challenge_b64 = b64url(challenge)
cred_id = os.urandom(16)
cred_id_b64 = b64url(cred_id)
client_data = json.dumps(
    {'type': 'webauthn.get', 'challenge': challenge_b64,
     'origin': ORIGIN}, separators=(',', ':')).encode()
cd_hash = sha256_openssl(client_data)
rpid_hash = sha256_openssl(RPID.encode())
auth_data = rpid_hash + bytes([0x01]) + (1).to_bytes(4, 'big')
signed_data = auth_data + cd_hash
with open(os.path.join(FIX, 'pub.der'), 'wb') as f:
    f.write(pub_der)
sig_der = run(['openssl', 'dgst', '-sha256', '-sign',
               os.path.join(FIX, 'priv.der'), '-keyform', 'DER'],
              signed_data)
# OpenSSL checks its own signature the standard way: ECDSA over
# SHA-256 of the signed data. (pkeyutl -rawin does NOT sign a raw
# digest with EC keys in OpenSSL 3.0: it hashes the input first,
# so signing the digest that way double-hashes. dgst -sign is the
# correct call: it hashes authData || clientDataHash once.)
with open(os.path.join(FIX, 'sig.der'), 'wb') as f:
    f.write(sig_der)
out = run(['openssl', 'dgst', '-sha256', '-verify',
           os.path.join(FIX, 'pub.der'), '-keyform', 'DER',
           '-signature', os.path.join(FIX, 'sig.der')], signed_data)
print('openssl verify:', out.decode().strip())
assert b'Verified OK' in out

request = {
    'rpId': RPID,
    'origin': ORIGIN,
    'credentialId': cred_id_b64,
    'clientDataJSON': b64url(client_data),
    'authenticatorData': b64url(auth_data),
    'signature': b64url(sig_der),
}
with open(os.path.join(FIX, 'assert-request.json'), 'w') as f:
    json.dump(request, f, indent=2)
with open(os.path.join(FIX, 'challenges.json'), 'w') as f:
    json.dump([challenge_b64], f, indent=2)
with open(os.path.join(FIX, 'credentials.json'), 'w') as f:
    json.dump([[cred_id_b64, b64url(qx), b64url(qy), 0]], f, indent=2)
with open(os.path.join(FIX, 'sessions.json'), 'w') as f:
    json.dump([], f, indent=2)
print('challenge:', challenge_b64)
print('credentialId:', cred_id_b64)
print('signature DER:', sig_der.hex())


# --- the enrollment: attestation objects, CBOR by hand. ---
def cbor_uint(n):
    if n < 24:
        return bytes([n])
    if n < 256:
        return bytes([0x18, n])
    if n < 65536:
        return b'\x19' + n.to_bytes(2, 'big')
    return b'\x1a' + n.to_bytes(4, 'big')


def cbor_int(n):
    if n >= 0:
        return cbor_uint(n)
    m = -1 - n
    if m < 24:
        return bytes([0x20 | m])
    if m < 256:
        return bytes([0x38, m])
    if m < 65536:
        return b'\x39' + m.to_bytes(2, 'big')
    return b'\x3a' + m.to_bytes(4, 'big')


def cbor_text(text):
    raw = text.encode()
    return (bytes([0x60 | len(raw)]) if len(raw) < 24 else
            b'\x78' + bytes([len(raw)])) + raw


def cbor_map(pairs):
    out = bytes([0xa0 | len(pairs)])
    for k, v in pairs:
        out += cbor_int(k) if isinstance(k, int) else cbor_text(k)
        out += v
    return out


def cbor_bytes_proper(data):
    n = len(data)
    if n < 24:
        return bytes([0x40 | n]) + data
    if n < 256:
        return bytes([0x58, n]) + data
    return b'\x59' + n.to_bytes(2, 'big') + data


# The COSE public key: {1: 2, 3: -7, -1: 1, -2: x, -3: y}.
cose = cbor_map([(1, cbor_int(2)), (3, cbor_int(-7)), (-1, cbor_int(1)),
                 (-2, cbor_bytes_proper(qx)), (-3, cbor_bytes_proper(qy))])
aaguid = bytes(16)
auth_enroll = (rpid_hash + bytes([0x41]) + (0).to_bytes(4, 'big')
               + aaguid + len(cred_id).to_bytes(2, 'big')
               + cred_id + cose)
enroll_challenge = os.urandom(32)
enroll_challenge_b64 = b64url(enroll_challenge)


def enroll_request(fmt, att_stmt):
    cd = json.dumps(
        {'type': 'webauthn.create', 'challenge': enroll_challenge_b64,
         'origin': ORIGIN}, separators=(',', ':')).encode()
    att_obj = cbor_map([('fmt', cbor_text(fmt)),
                        ('attStmt', att_stmt),
                        ('authData', cbor_bytes_proper(auth_enroll))])
    return {'rpId': RPID, 'origin': ORIGIN,
            'clientDataJSON': b64url(cd),
            'attestationObject': b64url(att_obj)}, cd


# "none": an empty attestation statement, no signature to check.
req_none, cd_none = enroll_request('none', cbor_map([]))
with open(os.path.join(FIX, 'enroll-request-none.json'), 'w') as f:
    json.dump(req_none, f, indent=2)
# "packed": self-attestation, signed over authData || Hash(cd).
cd_hash_none = sha256_openssl(cd_none)
signed_enroll = auth_enroll + cd_hash_none
sig_enroll = run(['openssl', 'dgst', '-sha256', '-sign',
                  os.path.join(FIX, 'priv.der'), '-keyform', 'DER'],
                 signed_enroll)
with open(os.path.join(FIX, 'sig-enroll.der'), 'wb') as f:
    f.write(sig_enroll)
out = run(['openssl', 'dgst', '-sha256', '-verify',
           os.path.join(FIX, 'pub.der'), '-keyform', 'DER',
           '-signature', os.path.join(FIX, 'sig-enroll.der')],
          signed_enroll)
print('openssl verify (packed):', out.decode().strip())
assert b'Verified OK' in out
att_stmt_packed = cbor_map([('alg', cbor_int(-7)),
                           ('sig', cbor_bytes_proper(sig_enroll))])
req_packed, _ = enroll_request('packed', att_stmt_packed)
with open(os.path.join(FIX, 'enroll-request-packed.json'), 'w') as f:
    json.dump(req_packed, f, indent=2)
with open(os.path.join(FIX, 'enroll-challenges.json'), 'w') as f:
    json.dump([enroll_challenge_b64], f, indent=2)
print('enroll challenge:', enroll_challenge_b64)
print('enroll attestation none bytes:',
      b64url(cbor_map([('fmt', cbor_text('none')),
                       ('attStmt', cbor_map([])),
                       ('authData', cbor_bytes_proper(auth_enroll))]))[:60]
      + '...')
print('packed sig DER:', sig_enroll.hex())

# --- inline vectors for the seed compare tests. ---
print('--- inline vectors (for seed/tests) ---')
print('CDHASH', list(cd_hash))
print('RPIDHASH', list(rpid_hash))
print('AUTH', list(auth_data))
print('SIG', list(sig_der))
print('X', list(qx))
print('Y', list(qy))
print('ATTOBJ-NONE', list(cbor_map(
    [('fmt', cbor_text('none')), ('attStmt', cbor_map([])),
     ('authData', cbor_bytes_proper(auth_enroll))])))
print('COSE', list(cose))
print('AUTH-ENROLL', list(auth_enroll))
print('PACKEDSIG', list(sig_enroll))
print('CDHASH-ENROLL', list(cd_hash_none))
