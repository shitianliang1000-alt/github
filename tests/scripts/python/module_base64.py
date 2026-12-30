# Bytes as text and back: base64 and binascii.
import base64, binascii, random
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
random.seed(1)
E, D = ["b64encode", "urlsafe_b64encode", "b32encode", "b32hexencode", "b16encode", "b85encode", "a85encode", "z85encode", "encodebytes"], ["b64decode", "urlsafe_b64decode", "b32decode", "b32hexdecode", "b16decode", "b85decode", "a85decode", "z85decode", "decodebytes"]
for size in list(range(20)) + [57, 58, 100, 1000]:
    d = random.randbytes(size)
    for e, x in zip(E, D):
        s = getattr(base64, e)(d)
        assert getattr(base64, x)(s) == d, (e, d, s, getattr(base64, x)(s))
        print(e, s)
L = b"ABab01+/-_=!~ \nzy\xff"
for i in range(150):
    s = bytes(random.choice(L) for _ in range(random.randrange(9)))
    print(s, t(base64.b64decode, s), t(base64.b64decode, s, validate=True), t(base64.b64decode, s, b"-_"), t(binascii.a2b_base64, s, strict_mode=True))
    print(t(base64.b32decode, s), t(base64.b32decode, s, True), t(base64.b32decode, s + b"=" * (-len(s) % 8), True, b"I"), t(base64.b16decode, s), t(base64.b16decode, s, True), t(base64.b85decode, s), t(base64.a85decode, s), t(base64.a85decode, s, foldspaces=True), t(base64.a85decode, s, adobe=True), t(base64.z85decode, s))
    print(t(binascii.unhexlify, s), t(base64.a85encode, s, foldspaces=True, wrapcol=random.randrange(9), pad=i % 2 == 0, adobe=i % 3 == 0), t(base64.b85encode, s, True))
for s in ("abcd", "é", 5, bytearray(b"abcd"), memoryview(b"abcd")):
    print([t(getattr(base64, n), s) for n in E + D], t(binascii.hexlify, s), t(binascii.unhexlify, s), t(binascii.b2a_base64, s), t(binascii.a2b_base64, s))
print(binascii.hexlify(b"abcdef", "-"), binascii.hexlify(b"abcdef", b":", 2), binascii.hexlify(b"abcde", "-", -2), t(binascii.hexlify, b"ab", "--"), binascii.b2a_base64(b"a", newline=False), t(base64.b64encode, b"a", b"abc"), binascii.b2a_hex(b"a"), binascii.a2b_hex("61"), binascii.Error.__mro__, binascii.Incomplete.__name__)
import io
o = io.BytesIO(); base64.encode(io.BytesIO(b"x" * 200), o); print(o.getvalue()); p = io.BytesIO(); base64.decode(io.BytesIO(o.getvalue()), p); print(p.getvalue() == b"x" * 200)
