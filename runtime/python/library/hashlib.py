"""Digests: short numbers that stand for data of any length."""

import _digests

# The number of the digest, the size of its result and that of a block.
_KINDS = {
    "md5": (1, 16, 64), "sha1": (2, 20, 64), "sha224": (3, 28, 64),
    "sha256": (4, 32, 64), "sha384": (5, 48, 128), "sha512": (6, 64, 128),
    "sha3_224": (7, 28, 144), "sha3_256": (7, 32, 136),
    "sha3_384": (7, 48, 104), "sha3_512": (7, 64, 72),
    "shake_128": (8, 16, 168), "shake_256": (8, 32, 136),
}

algorithms_guaranteed = {
    "md5", "sha1", "sha224", "sha256", "sha384", "sha512", "sha3_224",
    "sha3_256", "sha3_384", "sha3_512", "shake_128", "shake_256", "blake2b",
    "blake2s"}
algorithms_available = set(algorithms_guaranteed)


class _Hash:
    __c_name__ = "_hashlib.HASH"
    __slots__ = ("name", "digest_size", "block_size", "_state")

    def __init__(self, name, data):
        number, size, block = _KINDS[name]
        self.name = name
        self.digest_size = size
        self.block_size = block
        self._state = _digests.new(number, size, None)
        if data != b"":
            _digests.more(self._state, data)

    def __repr__(self):
        return ("<" + self.name + " " + type(self).__c_name__ + " object @ " +
                hex(id(self)) + ">")

    def update(self, data, /):
        _digests.more(self._state, data)

    def digest(self):
        return _digests.end(self._state, self.digest_size)

    def hexdigest(self):
        return _digests.end(self._state, self.digest_size).hex()

    def copy(self):
        other = object.__new__(type(self))
        other.name = self.name
        other.digest_size = self.digest_size
        other.block_size = self.block_size
        other._state = _digests.copy(self._state)
        return other


class _Shake(_Hash):
    __c_name__ = "_hashlib.HASHXOF"
    __slots__ = ()

    def __init__(self, name, data):
        _Hash.__init__(self, name, data)
        self.digest_size = 0

    def digest(self, length):
        return _digests.end(self._state, length)

    def hexdigest(self, length):
        return _digests.end(self._state, length).hex()


def md5(string=b"", *, usedforsecurity=True):
    return _Hash("md5", string)


def sha1(string=b"", *, usedforsecurity=True):
    return _Hash("sha1", string)


def sha224(string=b"", *, usedforsecurity=True):
    return _Hash("sha224", string)


def sha256(string=b"", *, usedforsecurity=True):
    return _Hash("sha256", string)


def sha384(string=b"", *, usedforsecurity=True):
    return _Hash("sha384", string)


def sha512(string=b"", *, usedforsecurity=True):
    return _Hash("sha512", string)


def sha3_224(string=b"", *, usedforsecurity=True):
    return _Hash("sha3_224", string)


def sha3_256(string=b"", *, usedforsecurity=True):
    return _Hash("sha3_256", string)


def sha3_384(string=b"", *, usedforsecurity=True):
    return _Hash("sha3_384", string)


def sha3_512(string=b"", *, usedforsecurity=True):
    return _Hash("sha3_512", string)


def shake_128(string=b"", *, usedforsecurity=True):
    return _Shake("shake_128", string)


def shake_256(string=b"", *, usedforsecurity=True):
    return _Shake("shake_256", string)


class _Blake(_Hash):
    __slots__ = ()

    def __init__(self, data, digest_size, key, salt, person, fanout, depth,
                 leaf_size, node_offset, node_depth, inner_size, last_node):
        name = type(self).__name__
        size = self.MAX_DIGEST_SIZE
        if not 0 < digest_size <= size:
            raise ValueError("digest_size must be between 1 and " +
                             str(size) + " bytes")
        if len(salt) > self.SALT_SIZE:
            raise ValueError("maximum salt length is " + str(self.SALT_SIZE) +
                             " bytes")
        if len(person) > self.PERSON_SIZE:
            raise ValueError("maximum person length is " +
                             str(self.PERSON_SIZE) + " bytes")
        if not 0 <= fanout <= 255:
            raise ValueError("fanout must be between 0 and 255")
        if not 1 <= depth <= 255:
            raise ValueError("depth must be between 1 and 255")
        if not 0 <= node_depth <= 255:
            raise ValueError("node_depth must be between 0 and 255")
        if not 0 <= inner_size <= size:
            raise ValueError("inner_size must be between 0 and is " +
                             str(size))
        if len(key) > size:
            raise ValueError("maximum key length is " + str(size) + " bytes")
        if last_node:
            raise NotImplementedError("Osumium does not have last_node yet")
        half = self.SALT_SIZE
        place = 8 if size == 64 else 6
        parameters = (bytes([digest_size, len(key), fanout, depth]) +
                      leaf_size.to_bytes(4, "little") +
                      node_offset.to_bytes(place, "little") +
                      bytes([node_depth, inner_size]) +
                      bytes(14 if size == 64 else 0) +
                      bytes(salt).ljust(half, b"\0") +
                      bytes(person).ljust(half, b"\0"))
        self.name = name
        self.digest_size = digest_size
        self.block_size = 2 * size
        self._state = _digests.new(9 if size == 64 else 10, digest_size,
                                   parameters)
        if key:
            _digests.more(self._state, bytes(key).ljust(2 * size, b"\0"))
        _digests.more(self._state, data)

    def __repr__(self):
        return ("<" + type(self).__c_name__ + " object at " + hex(id(self)) +
                ">")


class blake2b(_Blake):
    __c_name__ = "_blake2.blake2b"
    __slots__ = ()
    MAX_DIGEST_SIZE = MAX_KEY_SIZE = 64
    SALT_SIZE = PERSON_SIZE = 16

    def __init__(self, data=b"", /, *, digest_size=64, key=b"", salt=b"",
                 person=b"", fanout=1, depth=1, leaf_size=0, node_offset=0,
                 node_depth=0, inner_size=0, last_node=False,
                 usedforsecurity=True):
        _Blake.__init__(self, data, digest_size, key, salt, person, fanout,
                        depth, leaf_size, node_offset, node_depth, inner_size,
                        last_node)


class blake2s(_Blake):
    __c_name__ = "_blake2.blake2s"
    __slots__ = ()
    MAX_DIGEST_SIZE = MAX_KEY_SIZE = 32
    SALT_SIZE = PERSON_SIZE = 8

    def __init__(self, data=b"", /, *, digest_size=32, key=b"", salt=b"",
                 person=b"", fanout=1, depth=1, leaf_size=0, node_offset=0,
                 node_depth=0, inner_size=0, last_node=False,
                 usedforsecurity=True):
        _Blake.__init__(self, data, digest_size, key, salt, person, fanout,
                        depth, leaf_size, node_offset, node_depth, inner_size,
                        last_node)


def _known(name):
    """The name as it is in _KINDS, or None."""
    found = name.lower().replace("-", "_")
    if found in _KINDS:
        return found
    if found[:5] == "sha2_":
        found = found[5:]
    elif found[:4] == "sha_":
        found = found[4:]
    found = "sha" + found
    return found if found in _KINDS else None


def new(name, data=b"", *, usedforsecurity=True, **kwargs):
    """The digest with this name, which has read the data."""
    if name == "blake2b":
        return blake2b(data, **kwargs)
    if name == "blake2s":
        return blake2s(data, **kwargs)
    found = _known(name)
    if found is None:
        raise ValueError("unsupported hash type " + str(name))
    if found[:5] == "shake":
        return _Shake(found, data)
    return _Hash(found, data)


def pbkdf2_hmac(hash_name, password, salt, iterations, dklen=None):
    """A key made from a password; many rounds make guessing slow."""
    found = _known(hash_name)
    if found is None or found[:5] == "shake":
        raise ValueError("unsupported hash type " + str(hash_name))
    if iterations < 1:
        raise ValueError("iteration value must be greater than 0.")
    number, size, block = _KINDS[found]
    if dklen is None:
        dklen = size
    if dklen < 1:
        raise ValueError("key length must be greater than 0.")
    return _digests.stretch(_digests.new(number, size, None), size, block,
                            password, salt, iterations, dklen)


def file_digest(fileobj, digest, /, *, _bufsize=2**18):
    """The digest of what is in a file that is open for reading bytes."""
    found = new(digest) if isinstance(digest, str) else digest()
    if not (hasattr(fileobj, "read") and hasattr(fileobj, "readable") and
            fileobj.readable()):
        raise ValueError(f"{fileobj!r} is not a file-like object in binary "
                         "reading mode.")
    while True:
        data = fileobj.read(_bufsize)
        if not data:
            return found
        if isinstance(data, str):
            raise ValueError(f"{fileobj!r} is not a file-like object in "
                             "binary reading mode.")
        found.update(data)
