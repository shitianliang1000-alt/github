# Digests: hashlib, hmac, and the checksums of binascii.
import hashlib, hmac, random
import binascii
def t(f, *a, **k):
    try: return f(*a, **k)
    except Exception as e: return type(e).__name__, str(e)
random.seed(5)
names = ["md5", "sha1", "sha224", "sha256", "sha384", "sha512", "sha3_224", "sha3_256", "sha3_384", "sha3_512", "blake2b", "blake2s"]
for n in names:
    all = hashlib.new(n)
    print(n, all.name, all.digest_size, all.block_size, all.hexdigest())
    for size in [0, 1, 55, 56, 64, 72, 104, 112, 128, 136, 144, 257, 1000]:
        data = random.randbytes(size)
        h = getattr(hashlib, n)(data)
        parts = hashlib.new(n)
        i = 0
        while i < size:
            j = i + random.randrange(1, 150)
            parts.update(data[i:j]); i = j
        all.update(data)
        assert parts.digest() == h.digest() and parts.hexdigest() == h.hexdigest() and h.copy().digest() == h.digest(), (n, size)
        print(size, h.hexdigest(), all.hexdigest()[:20])
for n in ("shake_128", "shake_256"):
    for size in (0, 1, 100, 135, 136, 137, 167, 168, 169, 1000):
        data = random.randbytes(size)
        h = getattr(hashlib, n)(data)
        print(n, size, h.hexdigest(5), h.hexdigest(400)[-40:], h.digest(0), h.digest_size, h.block_size)
for i in range(18):
    k = random.choice([hashlib.blake2b, hashlib.blake2s])
    big = k is hashlib.blake2b
    d = random.randbytes(random.choice([0, 5, 64, 128, 300]))
    h = k(d, digest_size=random.randint(1, 64 if big else 32), key=random.randbytes(random.choice([0, 3, 32])), salt=random.randbytes(random.choice([0, 8])), person=random.randbytes(random.choice([0, 1, 8])), fanout=random.choice([1, 0, 255]), depth=random.choice([1, 2]), leaf_size=random.choice([0, 4096]), node_offset=random.choice([0, 1, 70000]), node_depth=random.choice([0, 3]), inner_size=random.choice([0, 20]))
    print(h.name, h.digest_size, h.hexdigest())
    if i % 6 == 0: h.update(d); print(h.hexdigest())
print(t(hashlib.md5, "a"), t(hashlib.md5, 5), t(hashlib.new, "xy"), t(hashlib.sha256().update, "a"), t(hashlib.sha256().update, 5))
print(t(hashlib.blake2b, b"", digest_size=65), t(hashlib.blake2b, b"", key=b"a"*65), t(hashlib.blake2b, b"", salt=b"a"*17), t(hashlib.blake2b, "a"), t(hashlib.blake2b, b"", person=b"a"*17), t(hashlib.blake2b, b"", digest_size=0))
print(sorted(hashlib.algorithms_guaranteed), hashlib.blake2b.MAX_KEY_SIZE, hashlib.blake2s.SALT_SIZE, hashlib.sha256(b"a").name, hashlib.sha256(string=b"a").hexdigest(), hashlib.new("SHA256", b"a").name, hashlib.sha256(bytearray(b"a")).hexdigest(), hashlib.sha256(memoryview(b"abc")[1:]).hexdigest())
for n in ("md5", "sha1", "sha256", "sha512"):
    for a in ((b"password", b"salt", 1), (b"password", b"salt", 2), (b"password" * 20, b"salt" * 50, 7, 100), (b"", b"", 3, 5), (b"p", b"s", 1000)):
        print(n, a[2:], hashlib.pbkdf2_hmac(n, *a).hex())
print(t(hashlib.pbkdf2_hmac, "sha256", b"a", b"b", 0), t(hashlib.pbkdf2_hmac, "sha256", "a", b"b", 1), t(hashlib.pbkdf2_hmac, "sha256", b"a", b"b", 1, 0))
for n in ("md5", "sha256", "sha384", "sha3_256", hashlib.sha1):
    for key in (b"", b"k", b"k" * 64, b"k" * 200):
        h = hmac.new(key, b"hello", n); g = h.copy(); g.update(b" world")
        print(h.name, h.digest_size, h.block_size, h.hexdigest(), g.hexdigest(), hmac.digest(key, b"hello", n) == h.digest())
print(t(hmac.new, "a", b"", "md5"), t(hmac.new, b"a", b""), hmac.compare_digest("a", "a"), hmac.compare_digest(b"a", b"b"), hmac.compare_digest(b"a", b"ab"), t(hmac.compare_digest, "é", "a"), t(hmac.new, b"a", "b", "md5"))
import io
print(hashlib.file_digest(io.BytesIO(b"abc" * 1000), "sha256").hexdigest(), hashlib.file_digest(io.BytesIO(b"abc" * 1000), hashlib.md5).hexdigest())
for i in range(12):
    d = random.randbytes(random.randrange(20))
    print(binascii.crc32(d), binascii.crc32(d, 5), binascii.crc_hqx(d, 0), binascii.crc32(d[2:], binascii.crc32(d[:2])) == binascii.crc32(d))
