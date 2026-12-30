"""Bytes as letters, digits and signs that go through any text."""

import binascii
import _digests

__all__ = [
    "encode", "decode", "encodebytes", "decodebytes",
    "b64encode", "b64decode", "b32encode", "b32decode",
    "b32hexencode", "b32hexdecode", "b16encode", "b16decode",
    "b85encode", "b85decode", "a85encode", "a85decode", "z85encode",
    "z85decode", "standard_b64encode", "standard_b64decode",
    "urlsafe_b64encode", "urlsafe_b64decode",
]


def _taken(s):
    if isinstance(s, str):
        if not s.isascii():
            raise ValueError("string argument should contain only ASCII "
                             "characters")
        return s.encode()
    if isinstance(s, (bytes, bytearray)):
        return s
    if isinstance(s, memoryview):
        return s.tobytes()
    raise TypeError("argument should be a bytes-like object or ASCII string, "
                    "not '" + type(s).__name__ + "'")


def _checked(s):
    if isinstance(s, (bytes, bytearray)):
        return s
    if isinstance(s, memoryview):
        return s.tobytes()
    raise TypeError("memoryview: a bytes-like object is required, not '" +
                    type(s).__name__ + "'")


def _plain(s):
    if isinstance(s, (bytes, bytearray, memoryview)):
        return s
    raise TypeError("expected bytes-like object, not " + type(s).__name__)


def b64encode(s, altchars=None):
    found = _digests.to_64(s)
    if altchars is not None:
        assert len(altchars) == 2, repr(altchars)
        return found.translate(bytes.maketrans(b"+/", altchars))
    return found


def b64decode(s, altchars=None, validate=False):
    s = _taken(s)
    if altchars is not None:
        altchars = _taken(altchars)
        assert len(altchars) == 2, repr(altchars)
        s = s.translate(bytes.maketrans(altchars, b"+/"))
    return binascii.a2b_base64(s, strict_mode=validate)


def standard_b64encode(s):
    return b64encode(s)


def standard_b64decode(s):
    return b64decode(s)


def urlsafe_b64encode(s):
    return _digests.to_64(s).translate(bytes.maketrans(b"+/", b"-_"))


def urlsafe_b64decode(s):
    s = _taken(s).translate(bytes.maketrans(b"-_", b"+/"))
    return binascii.a2b_base64(s)


def encodebytes(s):
    """Lines of at most 76 signs."""
    s = _plain(s)
    return b"".join([_digests.to_64(s[i:i + 57]) + b"\n"
                     for i in range(0, len(s), 57)])


def decodebytes(s):
    return binascii.a2b_base64(_plain(s))


def encode(input, output):
    while True:
        s = input.read(57)
        while 0 < len(s) < 57:
            more = input.read(57 - len(s))
            if not more:
                break
            s += more
        if not s:
            break
        output.write(_digests.to_64(s) + b"\n")


def decode(input, output):
    while True:
        line = input.readline()
        if not line:
            break
        output.write(binascii.a2b_base64(line))


_LETTERS_32 = b"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
_LETTERS_32_HEX = b"0123456789ABCDEFGHIJKLMNOPQRSTUV"


def _encode_32(letters, s):
    s = bytes(_checked(s))
    left = -len(s) % 5
    s += bytes(left)
    found = bytearray()
    for i in range(0, len(s), 5):
        n = int.from_bytes(s[i:i + 5], "big")
        for shift in (35, 30, 25, 20, 15, 10, 5, 0):
            found.append(letters[n >> shift & 31])
    many = (0, 1, 3, 4, 6)[left]
    if many:
        found[-many:] = b"=" * many
    return bytes(found)


def _decode_32(letters, s, casefold, map01):
    s = _taken(s)
    if len(s) % 8:
        raise binascii.Error("Incorrect padding")
    if map01 is not None:
        map01 = _taken(map01)
        assert len(map01) == 1, repr(map01)
        s = s.translate(bytes.maketrans(b"01", b"O" + map01))
    if casefold:
        s = s.upper()
    size = len(s)
    s = s.rstrip(b"=")
    pads = size - len(s)
    values = {c: i for i, c in enumerate(letters)}
    found = bytearray()
    n = 0
    for i in range(0, len(s), 8):
        part = s[i:i + 8]
        n = 0
        for c in part:
            if c not in values:
                raise binascii.Error("Non-base32 digit found")
            n = n << 5 | values[c]
        if len(part) == 8:
            found += n.to_bytes(5, "big")
        else:
            n <<= 5 * (8 - len(part))
    if size % 8 or pads not in (0, 1, 3, 4, 6):
        raise binascii.Error("Incorrect padding")
    if pads and s:
        found += n.to_bytes(5, "big")[:{1: 4, 3: 3, 4: 2, 6: 1}[pads]]
    return bytes(found)


def b32encode(s):
    return _encode_32(_LETTERS_32, s)


def b32decode(s, casefold=False, map01=None):
    return _decode_32(_LETTERS_32, s, casefold, map01)


def b32hexencode(s):
    return _encode_32(_LETTERS_32_HEX, s)


def b32hexdecode(s, casefold=False):
    return _decode_32(_LETTERS_32_HEX, s, casefold, None)


def b16encode(s):
    return binascii.hexlify(s).upper()


def b16decode(s, casefold=False):
    s = _taken(s)
    if casefold:
        s = s.upper()
    if any(c not in b"0123456789ABCDEF" for c in s):
        raise binascii.Error("Non-base16 digit found")
    return binascii.unhexlify(s)


_LETTERS_85 = (b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
               b"!#$%&()*+-;<=>?@^_`{|}~")
_LETTERS_Z85 = (b"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
                b".-:+=^!/*?&<>()[]{}@%$#")


def _words_of(s):
    """Numbers of four bytes, and how many bytes were missing."""
    missing = -len(s) % 4
    s = bytes(s) + bytes(missing)
    return [int.from_bytes(s[i:i + 4], "big")
            for i in range(0, len(s), 4)], missing


def _five(letters, n):
    found = bytearray(5)
    for i in (4, 3, 2, 1, 0):
        n, x = divmod(n, 85)
        found[i] = letters[x]
    return bytes(found)


def b85encode(b, pad=False):
    words, missing = _words_of(_checked(b))
    parts = [_five(_LETTERS_85, n) for n in words]
    if missing and not pad:
        parts[-1] = parts[-1][:-missing]
    return b"".join(parts)


def b85decode(b):
    b = _taken(b)
    values = {c: i for i, c in enumerate(_LETTERS_85)}
    missing = -len(b) % 5
    b = bytes(b) + b"~" * missing
    found = []
    for i in range(0, len(b), 5):
        n = 0
        for j, c in enumerate(b[i:i + 5]):
            if c not in values:
                raise ValueError("bad base85 character at position " +
                                 str(i + j)) from None
            n = n * 85 + values[c]
        if n > 0xFFFFFFFF:
            raise ValueError("base85 overflow in hunk starting at byte " +
                             str(i)) from None
        found.append(n.to_bytes(4, "big"))
    found = b"".join(found)
    return found[:-missing] if missing else found


def z85encode(s):
    return b85encode(s).translate(bytes.maketrans(_LETTERS_85, _LETTERS_Z85))


def z85decode(s):
    s = _taken(s)
    other = bytes.maketrans(_LETTERS_Z85 + b";_`|~",
                            _LETTERS_85 + b"\0" * 5)
    try:
        return b85decode(s.translate(other))
    except ValueError as e:
        raise ValueError(e.args[0].replace("base85", "z85")) from None


def a85encode(b, *, foldspaces=False, wrapcol=0, pad=False, adobe=False):
    words, missing = _words_of(_checked(b))
    letters = bytes(range(33, 118))
    parts = []
    for n in words:
        if n == 0:
            parts.append(b"z")
        elif foldspaces and n == 0x20202020:
            parts.append(b"y")
        else:
            parts.append(_five(letters, n))
    if missing and not pad:
        if parts[-1] == b"z":
            parts[-1] = b"!!!!!"
        parts[-1] = parts[-1][:-missing]
    found = b"".join(parts)
    if adobe:
        found = b"<~" + found
    if wrapcol:
        wrapcol = max(2 if adobe else 1, wrapcol)
        lines = [found[i:i + wrapcol] for i in range(0, len(found), wrapcol)]
        if adobe and len(lines[-1]) + 2 > wrapcol:
            lines.append(b"")
        found = b"\n".join(lines)
    if adobe:
        found += b"~>"
    return found


def a85decode(b, *, foldspaces=False, adobe=False, ignorechars=b" \t\n\r\v"):
    b = _taken(b)
    if adobe:
        if not b.endswith(b"~>"):
            raise ValueError("Ascii85 encoded byte sequences must end with "
                             "b'~>'")
        b = b[2:-2] if b.startswith(b"<~") else b[:-2]
    found = []
    waiting = []
    for c in bytes(b) + b"u" * 4:
        if 33 <= c <= 117:
            waiting.append(c)
            if len(waiting) == 5:
                n = 0
                for x in waiting:
                    n = n * 85 + x - 33
                if n > 0xFFFFFFFF:
                    raise ValueError("Ascii85 overflow") from None
                found.append(n.to_bytes(4, "big"))
                waiting = []
        elif c == 122:
            if waiting:
                raise ValueError("z inside Ascii85 5-tuple")
            found.append(b"\0\0\0\0")
        elif foldspaces and c == 121:
            if waiting:
                raise ValueError("y inside Ascii85 5-tuple")
            found.append(b"    ")
        elif c not in ignorechars:
            raise ValueError("Non-Ascii85 digit found: " + chr(c))
    found = b"".join(found)
    missing = 4 - len(waiting)
    return found[:-missing] if missing else found
