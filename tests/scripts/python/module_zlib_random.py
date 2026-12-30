# Bytes made at random, packed in one piece and in parts, with all levels and
# ways, unpacked in parts with limits, and with mistakes in them.
import random
import zlib

def make(r):
    kind = r.randrange(7); n = r.choice([0, 1, 2, 3, 10, 100, 1000, 5000, 20000, 70000])
    n = r.randrange(n + 1)
    if kind == 0: return r.randbytes(n)
    if kind == 1: return bytes(r.choices(b"ab", k=n))
    if kind == 2:
        words = [r.randbytes(r.randrange(1, 9)) for _ in range(r.randrange(1, 300))]
        out = []; size = 0
        while size < n: w = r.choice(words); out.append(w); size += len(w)
        return b"".join(out)
    if kind == 3: return bytes([r.randrange(256)]) * n
    if kind == 4: a = r.randbytes(r.randrange(1, 40000)); return (a * (n // len(a) + 1))[:n]
    if kind == 5: return bytes(int(min(255, abs(r.gauss(0, 20)))) for _ in range(min(n, 60000)))
    out = bytearray()
    while len(out) < n:
        if out and r.random() < 0.7: i = r.randrange(len(out)); out += out[i:i + r.randrange(1, 400)]
        else: out += r.randbytes(r.randrange(1, 30))
    return bytes(out)
for one in range(300, 360):
    r = random.Random(one); d = make(r)
    level = r.randrange(-1, 10); w = r.choice([15, 15, 15, -15, 31, 9, 10, 12, -9, -11, 25])
    line = [one, len(d), level, w]
    if level != 0:
        c = zlib.compress(d, level, wbits=w); line += [len(c), zlib.crc32(c)]
        assert zlib.decompress(c, wbits=w) == d
    # in parts, with other settings
    level = r.randrange(1, 10); m = r.randrange(1, 10); st = r.choice([0, 0, 0, 1, 2, 3, 4])
    z = zlib.compressobj(level, 8, w, m, st); at = 0; parts = []
    while at < len(d):
        n = r.choice([1, 10, 1000, 30000, 100000]); n = r.randrange(1, n + 1)
        parts.append(z.compress(d[at:at + n])); at += n
        if r.random() < 0.1: parts.append(z.flush(r.choice([1, 2, 3])))
        if r.random() < 0.03: z = z.copy()
        if len(parts) > 400: parts.append(z.compress(d[at:])); break
    parts.append(z.flush()); c = b"".join(parts); line += [level, m, st, len(c), zlib.crc32(c), zlib.crc32(repr([len(x) for x in parts]).encode())]
    # unpacked in parts, with limits
    u = zlib.decompressobj(w); out = []; at = 0; log = []; more = c + r.randbytes(r.randrange(5))
    while at < len(more) or u.unconsumed_tail:
        n = r.choice([1, 5, 100, 5000, 100000]); n = r.randrange(1, n + 1); limit = r.choice([0, 0, 1, 7, 100, 3000, 60000])
        x = u.decompress(u.unconsumed_tail + more[at:at + n], limit); at += n
        out.append(x); log.append((len(x), len(u.unconsumed_tail), u.eof, len(u.unused_data)))
        if len(log) > 300: out.append(u.decompress(u.unconsumed_tail + more[at:])); break
    line += [b"".join(out) == d, zlib.crc32(repr(log).encode())]
    # broken
    for _ in range(6):
        b = bytearray(c)
        for _ in range(r.choice([1, 1, 2, 5])):
            if b: i = min(r.randrange(len(b)), r.randrange(len(b))); b[i] = r.randrange(256)
        if r.random() < 0.3: b = b[:r.randrange(len(b) + 1)]
        try: line.append(zlib.crc32(zlib.decompress(b, wbits=w)))
        except zlib.error as e: line.append(str(e))
    print(*line)
