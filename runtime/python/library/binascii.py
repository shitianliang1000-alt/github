"""Bytes as text and back: hexadecimal, base64, and checksums."""

import _digests


class Error(ValueError):
    __c_name__ = "binascii.Error"


class Incomplete(Exception):
    __c_name__ = "binascii.Incomplete"


_WRONG = ("", "Leading padding not allowed", "Excess padding not allowed",
          "Excess data after padding", "Only base64 data is allowed",
          "Discontinuous padding not allowed", "Incorrect padding")


def _taken(data):
    if isinstance(data, str):
        if not data.isascii():
            raise ValueError("string argument should contain only ASCII "
                             "characters")
        return data.encode()
    if isinstance(data, (bytes, bytearray, memoryview)):
        return data
    raise TypeError("argument should be bytes, buffer or ASCII string, not "
                    "'" + type(data).__name__ + "'")


def b2a_base64(data, /, *, newline=True):
    found = _digests.to_64(data)
    return found + b"\n" if newline else found


def a2b_base64(data, /, *, strict_mode=False):
    found = _digests.from_64(_taken(data), bool(strict_mode))
    if isinstance(found, int):
        if found < 0:
            raise Error("Invalid base64-encoded string: number of data "
                        "characters (" + str(-found) + ") cannot be 1 more "
                        "than a multiple of 4")
        raise Error(_WRONG[found])
    return found


def hexlify(data, sep=None, bytes_per_sep=1):
    if isinstance(data, str) or not isinstance(data, (bytes, bytearray,
                                                      memoryview)):
        raise TypeError("a bytes-like object is required, not '" +
                        type(data).__name__ + "'")
    if sep is None:
        return data.hex().encode()
    return data.hex(sep, bytes_per_sep).encode()


b2a_hex = hexlify


def unhexlify(hexstr, /):
    data = bytes(_taken(hexstr))
    if len(data) % 2:
        raise Error("Odd-length string")
    text = data.decode("latin-1")
    if any(c not in "0123456789abcdefABCDEF" for c in text):
        raise Error("Non-hexadecimal digit found")
    return bytes.fromhex(text)


a2b_hex = unhexlify


def crc32(data, value=0, /):
    return _digests.crc32(data, value & 0xFFFFFFFF)


def crc_hqx(data, value, /):
    for x in bytes(data):
        value ^= x << 8
        for i in range(8):
            value = value << 1 ^ 0x1021 if value & 0x8000 else value << 1
        value &= 0xFFFF
    return value


def b2a_qp(data, quotetabs=False, istext=True, header=False):
    import quopri
    return quopri._encoded(_taken(data), quotetabs, istext, header)


def a2b_qp(data, header=False):
    import quopri
    return quopri._decoded(_taken(data), header)
