"""What Unicode says about characters."""

import _unicode
from bisect import bisect_right as _place

__all__ = ["bidirectional", "category", "combining", "decimal",
           "decomposition", "digit", "east_asian_width", "is_normalized",
           "lookup", "mirrored", "name", "normalize", "numeric",
           "unidata_version"]

unidata_version = "15.1.0"
_LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ()[]"
_NONE = object()


def _one(c, name, which=""):
    if not isinstance(c, str) or len(c) != 1:
        raise TypeError(f"{name}() argument {which}must be a unicode "
                        f"character, not {type(c).__name__}")
    return ord(c)


def _first(c, name):
    return _one(c, name, "1 ")


class _Runs:
    """Where each run of characters of one kind starts."""

    def __init__(self, text, names):
        names = names.split()
        starts = []
        kinds = []
        at = 0
        i = 0
        n = len(text)
        while i < n:
            kinds.append(names[_LETTERS.index(text[i])])
            starts.append(at)
            i += 1
            j = i
            while j < n and (text[j].islower() or text[j].isdecimal()):
                j += 1
            at += int(text[i:j], 36) if j > i else 1
            i = j
        self.starts = starts
        self.kinds = kinds

    def of(self, n):
        return self.kinds[_place(self.starts, n) - 1]


_made = {}


def _categories():
    if "category" not in _made:
        _made["category"] = _Runs(_unicode.CATEGORY, _unicode.CATEGORIES)
    return _made["category"]


def category(chr, /):
    n = _one(chr, "category")
    return _categories().of(n)


def bidirectional(chr, /):
    n = _one(chr, "bidirectional")
    if "direction" not in _made:
        _made["direction"] = _Runs(_unicode.DIRECTION, _unicode.DIRECTIONS)
    kind = _made["direction"].of(n)
    return "" if kind == "-" else kind


def east_asian_width(chr, /):
    n = _one(chr, "east_asian_width")
    if "width" not in _made:
        _made["width"] = _Runs(_unicode.WIDTH, _unicode.WIDTHS)
    return _made["width"].of(n)


def mirrored(chr, /):
    n = _one(chr, "mirrored")
    if "mirrored" not in _made:
        starts = []
        at = 0
        for x in _unicode.MIRRORED.split():
            starts.append(at)
            at += int(x, 36)
        _made["mirrored"] = starts
    return (_place(_made["mirrored"], n) - 1) % 2


def _classes():
    """The combining class of each character that has one."""
    if "class" not in _made:
        found = {}
        at = 0
        for x in _unicode.COMBINING.split():
            many, sign, kind = x.partition(":")
            end = at + int(many, 36)
            if sign:
                kind = int(kind, 36)
                for i in range(at, end):
                    found[i] = kind
            at = end
        _made["class"] = found
    return _made["class"]


def combining(chr, /):
    return _classes().get(_one(chr, "combining"), 0)


def _parts(text, kinds):
    """For each character what it consists of, and which kind that is."""
    found = {}
    at = 0
    kind = ""
    for x in text.split():
        where, sign, parts = x.partition("=")
        if where and where[0] in _LETTERS:
            kind = kinds[_LETTERS.index(where[0])]
            where = where[1:]
        at += int(where, 36) if where else 1
        parts, sign, many = parts.partition("*")
        parts = [int(p, 36) for p in parts.split(",")]
        found[at] = (kind, parts)
        for i in range(1, int(many, 36) if sign else 1):
            at += 1
            found[at] = (kind, parts[:-1] + [parts[-1] + i])
    return found


def _canonical():
    if "canonical" not in _made:
        _made["canonical"] = _parts(_unicode.CANONICAL, [""])
    return _made["canonical"]


def _compatible():
    if "compatible" not in _made:
        _made["compatible"] = _parts(_unicode.COMPATIBLE,
                                     [""] + _unicode.KINDS.split())
    return _made["compatible"]


def decomposition(chr, /):
    n = _one(chr, "decomposition")
    found = _canonical().get(n) or _compatible().get(n)
    if found is None:
        return ""
    kind, parts = found
    return " ".join([kind] * bool(kind) + ["%04X" % x for x in parts])


def _numbers():
    if "number" not in _made:
        found = {}
        at = 0
        for x in _unicode.NUMBERS.split():
            where, sign, value = x.partition("=")
            at += int(where, 36)
            value, sign, many = value.partition("*")
            above, slash, below = value.partition("/")
            value = int(above) / int(below) if slash else float(above)
            found[at] = value
            for i in range(1, int(many) if sign else 1):
                at += 1
                value += 1
                found[at] = value
        _made["number"] = found
    return _made["number"]


def numeric(chr, default=_NONE, /):
    value = _numbers().get(_first(chr, "numeric"))
    if value is None:
        if default is _NONE:
            raise ValueError("not a numeric character")
        return default
    return value


def decimal(chr, default=_NONE, /):
    _first(chr, "decimal")
    if chr.isdecimal():
        return int(chr)
    if default is _NONE:
        raise ValueError("not a decimal")
    return default


def digit(chr, default=_NONE, /):
    n = _first(chr, "digit")
    if chr.isdigit():
        return int(_numbers()[n])
    if default is _NONE:
        raise ValueError("not a digit")
    return default


def name(chr, default=None, /):
    raise NotImplementedError("Osumium does not know the names of characters")


def lookup(name, /):
    raise NotImplementedError("Osumium does not know the names of characters")


# The syllables of Hangul are put together by a rule.
_S, _L, _V, _T = 0xac00, 0x1100, 0x1161, 0x11a7


def _apart(n, all_kinds, done):
    """What a character consists of in the end, as numbers."""
    if n in done:
        return done[n]
    if _S <= n < _S + 11172:
        n -= _S
        r = [_L + n // 588, _V + n % 588 // 28]
        if n % 28:
            r.append(_T + n % 28)
        return r
    found = _canonical().get(n)
    if found is None and all_kinds:
        found = _compatible().get(n)
    if found is None:
        r = [n]
    else:
        r = []
        for x in found[1]:
            r += _apart(x, all_kinds, done)
    done[n] = r
    return r


def _pairs():
    """Which two characters are one."""
    if "pairs" not in _made:
        left = set()
        at = 0
        for x in _unicode.EXCLUDED.split():
            where, sign, many = x.partition("*")
            at += int(where, 36)
            left.add(at)
            for i in range(1, int(many, 36) if sign else 1):
                at += 1
                left.add(at)
        found = {}
        for n, (kind, parts) in _canonical().items():
            if len(parts) == 2 and n not in left:
                found[parts[0], parts[1]] = n
        _made["pairs"] = found
    return _made["pairs"]


def _together(numbers):
    pairs = _pairs()
    classes = _classes()
    result = []
    start = -1
    last = -1
    for n in numbers:
        kind = classes.get(n, 0)
        if start >= 0 and (last < kind or last == -1):
            first = result[start]
            one = pairs.get((first, n))
            if one is None:
                if _L <= first < _L + 19 and _V <= n < _V + 21:
                    one = _S + ((first - _L) * 21 + n - _V) * 28
                elif _S <= first < _S + 11172 and \
                        (first - _S) % 28 == 0 and _T < n < _T + 28:
                    one = first + n - _T
            if one is not None:
                result[start] = one
                continue
        if kind == 0:
            start = len(result)
            last = -1
        else:
            last = kind
        result.append(n)
    return result


def normalize(form, unistr, /):
    if not isinstance(form, str):
        raise TypeError("normalize() argument 1 must be str, not " +
                        type(form).__name__)
    if not isinstance(unistr, str):
        raise TypeError("normalize() argument 2 must be str, not " +
                        type(unistr).__name__)
    if form not in ("NFC", "NFKC", "NFD", "NFKD"):
        if unistr:
            raise ValueError("invalid normalization form")
        return unistr
    if unistr.isascii():
        return unistr
    all_kinds = "K" in form
    key = "all" if all_kinds else "some"
    if key not in _made:
        _made[key] = {}
    done = _made[key]
    classes = _classes()
    numbers = []
    for c in unistr:
        n = ord(c)
        if n < 128:
            numbers.append(n)
        else:
            numbers += _apart(n, all_kinds, done)
    # Signs that belong to one letter have an order.
    i = 0
    many = len(numbers)
    while i < many:
        if numbers[i] < 768 or numbers[i] not in classes:
            i += 1
            continue
        j = i + 1
        while j < many and numbers[j] in classes:
            j += 1
        if j - i > 1:
            numbers[i:j] = sorted(numbers[i:j], key=classes.get)
        i = j
    if form[-1] == "C":
        numbers = _together(numbers)
    return "".join([chr(n) for n in numbers])


def is_normalized(form, unistr, /):
    if not isinstance(form, str):
        raise TypeError("is_normalized() argument 1 must be str, not " +
                        type(form).__name__)
    if not isinstance(unistr, str):
        raise TypeError("is_normalized() argument 2 must be str, not " +
                        type(unistr).__name__)
    return normalize(form, unistr) == unistr
