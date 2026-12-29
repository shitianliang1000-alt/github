"""Numbers with 128 bits that are made only once in the world (RFC 4122)."""

RESERVED_NCS = "reserved for NCS compatibility"
RFC_4122 = "specified in RFC 4122"
RESERVED_MICROSOFT = "reserved for Microsoft compatibility"
RESERVED_FUTURE = "reserved for future definition"


def __getattr__(name):
    if name == "SafeUUID":
        return _safe()
    raise AttributeError("module 'uuid' has no attribute " + repr(name))


def _safe():
    from enum import Enum

    class SafeUUID(Enum):
        safe = 0
        unsafe = -1
        unknown = None

    SafeUUID.__module__ = "uuid"
    SafeUUID.__qualname__ = "SafeUUID"
    global _safe
    _safe = lambda: SafeUUID
    return SafeUUID


class UUID:
    """A number with 128 bits; its text has five parts of digits."""

    __slots__ = ("int", "_is_safe", "__weakref__")

    def __init__(self, hex=None, bytes=None, bytes_le=None, fields=None,
                 int=None, version=None, *, is_safe=None):
        if [hex, bytes, bytes_le, fields, int].count(None) != 4:
            raise TypeError("one of the hex, bytes, bytes_le, fields, or int "
                            "arguments must be given")
        if int is not None:
            pass
        elif hex is not None:
            hex = hex.replace("urn:", "").replace("uuid:", "")
            hex = hex.strip("{}").replace("-", "")
            if len(hex) != 32:
                raise ValueError("badly formed hexadecimal UUID string")
            int = _int(hex, 16)
        elif bytes_le is not None:
            if len(bytes_le) != 16:
                raise ValueError("bytes_le is not a 16-char string")
            int = _int.from_bytes(bytes_le[3::-1] + bytes_le[5:3:-1] +
                                  bytes_le[7:5:-1] + bytes_le[8:], "big")
        elif bytes is not None:
            if len(bytes) != 16:
                raise ValueError("bytes is not a 16-char string")
            int = _int.from_bytes(bytes, "big")
        elif fields is not None:
            if len(fields) != 6:
                raise ValueError("fields is not a 6-tuple")
            sizes = (32, 16, 16, 8, 8, 48)
            int = 0
            for i, x in enumerate(fields):
                if not 0 <= x < 1 << sizes[i]:
                    raise ValueError("field " + str(i + 1) + " out of range "
                                     "(need a" + ("n " if sizes[i] == 8 else
                                                  " ") + str(sizes[i]) +
                                     "-bit value)")
                int = int << sizes[i] | x
        if not 0 <= int < 1 << 128:
            raise ValueError("int is out of range (need a 128-bit value)")
        if version is not None:
            if not 1 <= version <= 8:
                raise ValueError("illegal version number")
            int &= ~(0xC000 << 48)
            int |= 0x8000 << 48
            int &= ~(0xF000 << 64)
            int |= version << 76
        object.__setattr__(self, "int", int)
        object.__setattr__(self, "_is_safe", is_safe)

    def __setattr__(self, name, value):
        raise TypeError("UUID objects are immutable")

    def __eq__(self, other):
        if isinstance(other, UUID):
            return self.int == other.int
        return NotImplemented

    def __lt__(self, other):
        if isinstance(other, UUID):
            return self.int < other.int
        return NotImplemented

    def __gt__(self, other):
        if isinstance(other, UUID):
            return self.int > other.int
        return NotImplemented

    def __le__(self, other):
        if isinstance(other, UUID):
            return self.int <= other.int
        return NotImplemented

    def __ge__(self, other):
        if isinstance(other, UUID):
            return self.int >= other.int
        return NotImplemented

    def __hash__(self):
        return hash(self.int)

    def __int__(self):
        return self.int

    def __repr__(self):
        return type(self).__name__ + "(" + repr(str(self)) + ")"

    def __str__(self):
        x = self.hex
        return (x[:8] + "-" + x[8:12] + "-" + x[12:16] + "-" + x[16:20] +
                "-" + x[20:])

    @property
    def is_safe(self):
        return _safe().unknown if self._is_safe is None else self._is_safe

    @property
    def hex(self):
        return hex(self.int)[2:].rjust(32, "0")

    @property
    def bytes(self):
        return self.int.to_bytes(16, "big")

    @property
    def bytes_le(self):
        x = self.bytes
        return x[3::-1] + x[5:3:-1] + x[7:5:-1] + x[8:]

    @property
    def fields(self):
        return (self.time_low, self.time_mid, self.time_hi_version,
                self.clock_seq_hi_variant, self.clock_seq_low, self.node)

    @property
    def time_low(self):
        return self.int >> 96

    @property
    def time_mid(self):
        return self.int >> 80 & 0xFFFF

    @property
    def time_hi_version(self):
        return self.int >> 64 & 0xFFFF

    @property
    def clock_seq_hi_variant(self):
        return self.int >> 56 & 0xFF

    @property
    def clock_seq_low(self):
        return self.int >> 48 & 0xFF

    @property
    def time(self):
        return ((self.time_hi_version & 0x0FFF) << 48 | self.time_mid << 32 |
                self.time_low)

    @property
    def clock_seq(self):
        return (self.clock_seq_hi_variant & 0x3F) << 8 | self.clock_seq_low

    @property
    def node(self):
        return self.int & 0xFFFFFFFFFFFF

    @property
    def urn(self):
        return "urn:uuid:" + str(self)

    @property
    def variant(self):
        x = self.int >> 61 & 7
        if x < 4:
            return RESERVED_NCS
        if x < 6:
            return RFC_4122
        return RESERVED_MICROSOFT if x == 6 else RESERVED_FUTURE

    @property
    def version(self):
        if self.variant == RFC_4122:
            return self.int >> 76 & 0xF


_int = int
_last_time = 0
_node = None


def getnode():
    """A number for this computer: a random one, which stays the same while
    the program runs."""
    global _node
    if _node is None:
        from os import urandom
        _node = _int.from_bytes(urandom(6), "big") | 1 << 40
    return _node


def uuid1(node=None, clock_seq=None):
    """From the time and a number for this computer."""
    global _last_time
    from time import time_ns
    # 100 nanoseconds since 1582-10-15.
    now = time_ns() // 100 + 0x01B21DD213814000
    if now <= _last_time:
        now = _last_time + 1
    _last_time = now
    if clock_seq is None:
        from os import urandom
        clock_seq = _int.from_bytes(urandom(2), "big") & 0x3FFF
    if node is None:
        node = getnode()
    return UUID(fields=(now & 0xFFFFFFFF, now >> 32 & 0xFFFF,
                        now >> 48 & 0x0FFF, clock_seq >> 8 & 0x3F,
                        clock_seq & 0xFF, node), version=1)


def uuid3(namespace, name):
    """From a name (MD5)."""
    from hashlib import md5
    if isinstance(name, str):
        name = name.encode()
    return UUID(bytes=md5(namespace.bytes + name).digest(), version=3)


def uuid4():
    """A random one."""
    from os import urandom
    return UUID(bytes=urandom(16), version=4)


def uuid5(namespace, name):
    """From a name (SHA-1)."""
    from hashlib import sha1
    if isinstance(name, str):
        name = name.encode()
    return UUID(bytes=sha1(namespace.bytes + name).digest()[:16], version=5)


NAMESPACE_DNS = UUID("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_URL = UUID("6ba7b811-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_OID = UUID("6ba7b812-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_X500 = UUID("6ba7b814-9dad-11d1-80b4-00c04fd430c8")
