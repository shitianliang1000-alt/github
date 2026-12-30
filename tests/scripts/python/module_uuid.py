# uuid and secrets.
import uuid, secrets, os
from uuid import UUID
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
print(t(uuid.UUID, "x"), t(uuid.UUID), t(uuid.UUID, int=-1), t(uuid.UUID, bytes=b"a"), t(uuid.UUID, bytes_le=b"a"), t(uuid.UUID, fields=(1,)), t(uuid.UUID, fields=(1<<33,0,0,0,0,0)), t(uuid.UUID, fields=(1,0,0,256,0,0)), t(uuid.UUID, "{12345678123456781234567812345678}", version=9), t(uuid.UUID, "12345678123456781234567812345678", int=5))
for s in ("{12345678-1234-5678-1234-567812345678}", "urn:uuid:12345678-1234-1678-9234-567812345678", "ffffffffffffffffffffffffffffffff", "0" * 32, "12345678-1234-4678-c234-567812345678"):
    u = UUID(s)
    print(repr(u), u, u.hex, u.int, u.fields, u.time_low, u.time_mid, u.time, u.version, u.variant, u.urn, u.bytes, u.bytes_le, u.is_safe, u.clock_seq, u.clock_seq_low, u.clock_seq_hi_variant, u.node, u == 5, t(lambda: u < 5), hash(u) == hash(u.int), t(setattr, u, "x", 1), u.time_hi_version, int(u) == u.int, UUID(bytes=u.bytes) == u, UUID(bytes_le=u.bytes_le) == u, UUID(fields=u.fields) == u, UUID(int=u.int) == u, {u: 1}[UUID(str(u))])
a, b = UUID(int=1), UUID(int=2)
print(a < b, a > b, a <= b, a >= b, a != b, sorted([b, a]), max(a, b))
print(uuid.uuid3(uuid.NAMESPACE_DNS, "python.org"), uuid.uuid5(uuid.NAMESPACE_DNS, "python.org"), uuid.uuid5(uuid.NAMESPACE_URL, b"a"), uuid.uuid5(uuid.NAMESPACE_URL, "日本"), uuid.NAMESPACE_OID, uuid.NAMESPACE_X500, uuid.RFC_4122)
x = [uuid.uuid4() for _ in range(300)]
print(len(set(x)), {(u.version, u.variant) for u in x})
y = [uuid.uuid1() for _ in range(300)]
print(len(set(y)), {(u.version, u.variant) for u in y}, len({u.node for u in y}), uuid.uuid1(5, 6).node, uuid.uuid1(5, 6).clock_seq)
import datetime
when = datetime.datetime(1582, 10, 15) + datetime.timedelta(microseconds=y[0].time // 10)
print(abs((datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None) - when).total_seconds()) < 5)
print(len(secrets.token_hex()), len(secrets.token_hex(5)), len(secrets.token_bytes(7)), len(secrets.token_urlsafe(16)), type(secrets.token_urlsafe()), secrets.choice([4]), secrets.randbelow(1), secrets.randbits(0), t(secrets.randbelow, 0), 0 <= secrets.randbits(5) < 32, secrets.compare_digest("a", "a"), {secrets.randbelow(3) for _ in range(200)}, {secrets.choice("ab") for _ in range(99)} == {"a", "b"})
