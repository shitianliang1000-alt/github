import struct, queue, random
from struct import pack, unpack, calcsize

def t(f, *a, **k):
    try:
        return f(*a, **k)
    except Exception as e:
        return type(e).__name__, str(e)

print(pack(">I", 1), pack("<hhl", 1, 2, 3), pack("bhi", 1, 2, 3), calcsize("bhilq"), calcsize("<bhilq"), pack("5s", b"abc"),
      pack("5p", b"abcdefg"), pack("?", 5), pack("!d", 1.5), pack("f", 0.1), pack("e", 0.1), pack("2h 1x h", 1, 2, 3))
print(unpack("<e", b"\0\x3c"), unpack("f", pack("f", 0.1)), unpack("5p", b"\3abcd"), unpack("2c", b"ab"), unpack("<qQ", b"\xff" * 16),
      struct.unpack_from("<H", b"abcdef", 2), list(struct.iter_unpack("<H", b"abcd")))
s = struct.Struct(">Hb")
b = bytearray(6)
s.pack_into(b, 1, 513, 5)
print(s.size, s.format, s.pack(1, -1), s.unpack(b"\1\2\3"), b)
for f, a in [("b", (128,)), ("B", (-1,)), ("H", (65536,)), ("<l", (2 ** 31,)), ("q", (2 ** 63,)), ("i", ("a",)), ("f", ("a",)), ("f", (1e40,)),
             ("e", (65520.0,)), ("s", ("a",)), ("c", (b"ab",)), ("ii", (1,)), ("z", ()), ("5", ()), ("<P", (1,)), ("b", (True,)), ("0i", ())]:
    print(f, a, t(pack, f, *a))
print(t(unpack, "i", b"abc"), t(unpack, "i", "abcd"), t(struct.unpack_from, "i", b"abcdef", 4), t(struct.pack_into, "i", bytearray(3), 0, 1),
      t(struct.iter_unpack, "i", b"abc"))
random.seed(2)
for i in range(60):
    x = random.random() * 10 ** random.randrange(-46, 39)
    d = random.randbytes(8)
    print(x, t(pack, ">f", x), t(pack, ">e", x), pack("<d", x), unpack("<f", d[:4]), unpack(">e", d[:2]), unpack("<d", d), unpack(">hHbBbB", d))

q = queue.Queue(maxsize=2)
q.put(1)
q.put(2)
print(q.qsize(), q.full(), t(q.put_nowait, 3), q.get(), q.get(), t(q.get_nowait), t(q.get, True, 0.01), q.empty())
p = queue.PriorityQueue()
for x in [(3, "c"), (1, "a"), (2, "b")]:
    p.put(x)
l = queue.LifoQueue()
for x in "abc":
    l.put(x)
print([p.get() for _ in range(3)], [l.get() for _ in range(3)])
