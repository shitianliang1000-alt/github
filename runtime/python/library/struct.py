"""Numbers and texts as bytes in a fixed order, as files and other programs
have them."""

from _binary import from_float, to_float

__all__ = ["calcsize", "pack", "pack_into", "unpack", "unpack_from",
           "iter_unpack", "Struct", "error"]


class error(Exception):
    pass


# For each letter: the size, the size in the way of this computer, and what
# it is: a whole number with or without a sign, or something of its own.
_LETTERS = {
    "x": (1, 1, "x"), "c": (1, 1, "c"), "b": (1, 1, "i"), "B": (1, 1, "u"),
    "?": (1, 1, "?"), "h": (2, 2, "i"), "H": (2, 2, "u"), "i": (4, 4, "i"),
    "I": (4, 4, "u"), "l": (4, 8, "i"), "L": (4, 8, "u"), "q": (8, 8, "i"),
    "Q": (8, 8, "u"), "n": (0, 8, "i"), "N": (0, 8, "u"), "P": (0, 8, "u"),
    "e": (2, 2, "f"), "f": (4, 4, "f"), "d": (8, 8, "f"), "s": (1, 1, "s"),
    "p": (1, 1, "p"),
}


def _long_size():
    import os
    return 4 if os.name == "nt" else 8


class _Plan:
    """What a format means: (letter, kind, size, how many, where)."""

    __slots__ = ("items", "size", "many", "order")

    def __init__(self, format):
        if isinstance(format, (bytes, bytearray)):
            format = format.decode("ascii")
        elif not isinstance(format, str):
            raise TypeError("Struct() argument 1 must be a str or bytes "
                            "object, not " + type(format).__name__)
        order = "little"
        native = True
        i = 0
        if format[:1] and format[0] in "@=<>!":
            native = format[0] == "@"
            if format[0] in ">!":
                order = "big"
            i = 1
        items = []
        at = 0
        many = 0
        n = len(format)
        while i < n:
            c = format[i]
            i += 1
            if c.isspace():
                continue
            count = 1
            if c.isdecimal() and c.isascii():
                count = 0
                while c.isdecimal() and c.isascii():
                    count = count * 10 + int(c)
                    if i == n:
                        raise error("repeat count given without format "
                                    "specifier")
                    c = format[i]
                    i += 1
                if count > 1 << 62:
                    raise error("total struct size too long")
            found = _LETTERS.get(c)
            if found is None or not native and not found[0]:
                raise error("bad char in struct format")
            size = found[0]
            if native:
                size = found[1]
                if c in "lL":
                    size = _long_size()
                at = -(-at // size) * size
            kind = found[2]
            items.append((c, kind, size, count, at))
            at += size * count
            if at > 1 << 62:
                raise error("total struct size too long")
            if kind in "sp":
                many += 1
            elif kind != "x":
                many += count
        self.items = items
        self.size = at
        self.many = many
        self.order = order


_plans = {}


def _plan(format):
    found = _plans.get(format) if isinstance(format, (str, bytes)) else None
    if found is None:
        found = _Plan(format)
        if len(_plans) > 100:
            _plans.clear()
        if isinstance(format, (str, bytes)):
            _plans[format] = found
    return found


def _whole(value, letter, kind, size, order):
    if type(value) is not int:
        try:
            value = value.__index__()
        except AttributeError:
            raise error("required argument is not an integer") from None
    if kind == "i":
        least = -(1 << size * 8 - 1)
        most = -least - 1
    else:
        least = 0
        most = (1 << size * 8) - 1
    if not least <= value <= most:
        raise error(f"'{letter}' format requires {least} <= number <= {most}")
    return value.to_bytes(size, order, signed=kind == "i")


def _bytes_of(plan, values):
    if len(values) != plan.many:
        raise error(f"pack expected {plan.many} items for packing "
                    f"(got {len(values)})")
    parts = []
    at = 0
    i = 0
    order = plan.order
    for letter, kind, size, count, where in plan.items:
        if where > at:
            parts.append(b"\0" * (where - at))
        at = where + size * count
        if kind == "x":
            parts.append(b"\0" * count)
            continue
        if kind in "sp":
            value = values[i]
            i += 1
            if not isinstance(value, (bytes, bytearray)):
                raise error(f"argument for '{letter}' must be a bytes object")
            value = bytes(value)
            if kind == "p":
                if count:
                    value = value[:count - 1]
                    value = bytes([min(len(value), 255)]) + value
            parts.append(value[:count].ljust(count, b"\0"))
            continue
        for value in values[i:i + count]:
            if kind == "f":
                if type(value) is not float:
                    try:
                        value = float(value) if not isinstance(
                            value, (str, bytes, bytearray)) else None
                    except (TypeError, OverflowError):
                        value = None
                    if value is None:
                        raise error("required argument is not a float")
                data = from_float(value, size)
                parts.append(data if order == "little" else data[::-1])
            elif kind == "?":
                parts.append(b"\1" if value else b"\0")
            elif kind == "c":
                if not isinstance(value, (bytes, bytearray)) or \
                        len(value) != 1:
                    raise error("char format requires a bytes object of "
                                "length 1")
                parts.append(bytes(value))
            else:
                parts.append(_whole(value, letter, kind, size, order))
        i += count
    return b"".join(parts)


def _values_of(plan, data, start):
    values = []
    order = plan.order
    for letter, kind, size, count, where in plan.items:
        at = start + where
        if kind in "iu":
            signed = kind == "i"
            for i in range(count):
                values.append(int.from_bytes(data[at:at + size], order,
                                             signed=signed))
                at += size
        elif kind == "f":
            for i in range(count):
                part = data[at:at + size]
                values.append(to_float(part if order == "little"
                                       else part[::-1]))
                at += size
        elif kind == "s":
            values.append(data[at:at + count])
        elif kind == "p":
            many = data[at] if count else 0
            values.append(data[at + 1:at + 1 + min(many, max(count - 1, 0))])
        elif kind == "c":
            for i in range(at, at + count):
                values.append(data[i:i + 1])
        elif kind == "?":
            for i in range(at, at + count):
                values.append(data[i] != 0)
    return tuple(values)


def _data(buffer):
    if type(buffer) is bytes:
        return buffer
    if isinstance(buffer, (str, int, float, list, tuple)) or buffer is None:
        raise TypeError("a bytes-like object is required, not '" +
                        type(buffer).__name__ + "'")
    return bytes(buffer)


def _start(plan, length, offset, what):
    """Where the bytes begin; what is said when they do not fit."""
    if offset < 0:
        if what == "unpack" and offset + plan.size > 0:
            raise error(f"not enough data to unpack {plan.size} bytes at "
                        f"offset {offset}")
        if what == "pack" and offset + plan.size > 0:
            raise error(f"no space to pack {plan.size} bytes at offset "
                        f"{offset}")
        if offset + length < 0:
            raise error(f"offset {offset} out of range for {length}-byte "
                        "buffer")
        offset += length
    if length - offset < plan.size:
        raise error(f"{what}_{'from' if what == 'unpack' else 'into'} "
                    f"requires a buffer of at least {plan.size + offset} "
                    f"bytes for {what}ing {plan.size} bytes at offset "
                    f"{offset} (actual buffer size is {length})")
    return offset


def calcsize(format, /):
    return _plan(format).size


def pack(format, /, *values):
    return _bytes_of(_plan(format), values)


def pack_into(format, buffer, offset, /, *values):
    _pack_into(_plan(format), buffer, offset, values)


def _pack_into(plan, buffer, offset, values):
    if len(values) != plan.many:
        raise error(f"pack_into expected {plan.many} items for packing "
                    f"(got {len(values)})")
    if isinstance(buffer, (bytes, str)):
        raise TypeError("read-write bytes-like object expected" if
                        isinstance(buffer, str) else
                        "argument must be read-write bytes-like object, "
                        "not bytes")
    offset = _start(plan, len(buffer), offset, "pack")
    buffer[offset:offset + plan.size] = _bytes_of(plan, values)


def unpack(format, buffer, /):
    return _unpack(_plan(format), buffer)


def _unpack(plan, buffer):
    data = _data(buffer)
    if len(data) != plan.size:
        raise error(f"unpack requires a buffer of {plan.size} bytes")
    return _values_of(plan, data, 0)


def unpack_from(format, /, buffer, offset=0):
    plan = _plan(format)
    data = _data(buffer)
    return _values_of(plan, data, _start(plan, len(data), offset, "unpack"))


def iter_unpack(format, buffer, /):
    return _iter_unpack(_plan(format), buffer)


def _iter_unpack(plan, buffer):
    data = _data(buffer)
    if plan.size == 0:
        raise error("cannot iteratively unpack with a struct of length 0")
    if len(data) % plan.size:
        raise error("iterative unpacking requires a buffer of a multiple of "
                    f"{plan.size} bytes")
    return _all_of(plan, data)


def _all_of(plan, data):
    for at in range(0, len(data), plan.size):
        yield _values_of(plan, data, at)


class Struct:
    def __init__(self, format):
        self._plan = _plan(format)
        self.format = format.decode("ascii") if isinstance(format, bytes) \
            else format
        self.size = self._plan.size

    def pack(self, *values):
        return _bytes_of(self._plan, values)

    def pack_into(self, buffer, offset, /, *values):
        _pack_into(self._plan, buffer, offset, values)

    def unpack(self, buffer, /):
        return _unpack(self._plan, buffer)

    def unpack_from(self, buffer, offset=0):
        data = _data(buffer)
        return _values_of(self._plan, data,
                          _start(self._plan, len(data), offset, "unpack"))

    def iter_unpack(self, buffer, /):
        return _iter_unpack(self._plan, buffer)

    def __repr__(self):
        return f"Struct({self.format!r})"
