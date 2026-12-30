# zlib: packs and unpacks bytes, with the same bytes as Python.
import zlib

def tell(f):
    try: print(f())
    except Exception as e: print(type(e).__name__, e)
for d in (b"", b"a", b"hello hello hello hello", b"\0" * 1000, bytes(range(256)) * 8, b"".join(b"%d, %d; " % (i, i * i % 97) for i in range(9000))):
    for level in (-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9):
        c = zlib.compress(d, level)
        print(len(d), level, len(c), zlib.crc32(c) if level else "", zlib.decompress(c) == d)
print(zlib.compress(b""), zlib.compress(b"hello hello hello hello"))
print(zlib.compress(b"abc" * 5, wbits=-15), zlib.compress(b"abc" * 5, wbits=31))
tell(lambda: zlib.decompress(b"")); tell(lambda: zlib.decompress(b"abc")); tell(lambda: zlib.decompress(b"x\x9c\x03\x00")); tell(lambda: zlib.decompress(b"x\x9c\x03\x00\x00\x00\x00\x02")); tell(lambda: zlib.compress("abc")); tell(lambda: zlib.compress(b"a", 10)); tell(lambda: zlib.compressobj(20)); tell(lambda: zlib.decompress(b"x\x9c\xff\xff\xff"))
c = zlib.compressobj(); a = c.compress(b"hello") + c.compress(b" world" * 100) + c.flush(zlib.Z_SYNC_FLUSH) + c.compress(b"x" * 500) + c.flush(); print(a, type(c))
d = zlib.decompressobj(); print(d.decompress(a + b"rest", 10), len(d.unconsumed_tail), d.eof); print(d.decompress(d.unconsumed_tail, 100), len(d.unconsumed_tail)); print(d.flush(), d.unused_data, d.eof, d.unconsumed_tail)
d = zlib.decompressobj(); print(b"".join(d.decompress(a[i:i + 1]) for i in range(len(a))) == b"hello" + b" world" * 100 + b"x" * 500, d.eof)
z = zlib.compressobj(zdict=b"hello world"); a = z.compress(b"hello world hello") + z.flush(); print(a, zlib.decompressobj(zdict=b"hello world").decompress(a)); tell(lambda: zlib.decompress(a))
for s in (0, 1, 2, 3, 4):
    z = zlib.compressobj(9, zlib.DEFLATED, 12, 5, s); a = z.compress(b"aaaaaaaaaabbbbbbbbbbabcabcabc" * 50) + z.flush(); print(s, len(a), a[:20], zlib.decompress(a) == b"aaaaaaaaaabbbbbbbbbbabcabcabc" * 50)
