"""Values from JSON texts."""

__all__ = ["JSONDecoder", "JSONDecodeError"]

_SPACES = " \t\n\r"
_DIGITS = "0123456789"
_HEX = _DIGITS + "abcdefABCDEF"
_LETTERS = {'"': '"', "\\": "\\", "/": "/", "b": "\b", "f": "\f", "n": "\n",
            "r": "\r", "t": "\t"}
_WORDS = {"n": ("null", None), "t": ("true", True), "f": ("false", False)}
_CONSTANTS = {"-Infinity": float("-inf"), "Infinity": float("inf"),
              "NaN": float("nan")}


class JSONDecodeError(ValueError):
    """What is wrong (msg), in which text (doc), and where."""

    def __init__(self, msg, doc, pos):
        self.msg = msg
        self.doc = doc
        self.pos = pos
        self.lineno = doc.count("\n", 0, pos) + 1
        self.colno = pos - doc.rfind("\n", 0, pos)
        ValueError.__init__(self, f"{msg}: line {self.lineno} column "
                                  f"{self.colno} (char {pos})")

    def __reduce__(self):
        return self.__class__, (self.msg, self.doc, self.pos)


def _four_digits(s, i):
    digits = s[i + 1:i + 5]
    if len(digits) == 4 and all(c in _HEX for c in digits):
        return int(digits, 16)
    raise JSONDecodeError("Invalid \\uXXXX escape", s, i)


# The text that starts before end, and where it stops.
def scanstring(s, end, strict=True):
    begin = end - 1
    parts = []
    while True:
        quote = s.find('"', end)
        stop = s.find("\\", end, quote if quote >= 0 else len(s))
        if stop < 0:
            stop = quote if quote >= 0 else len(s)
        part = s[end:stop]
        if strict and not part.isprintable():
            for i, c in enumerate(part):
                if c < " ":
                    raise JSONDecodeError("Invalid control character at", s,
                                          end + i)
        parts.append(part)
        if stop == quote:
            return "".join(parts), stop + 1
        c = s[stop + 1:stop + 2]
        if not c:
            raise JSONDecodeError("Unterminated string starting at", s, begin)
        end = stop + 2
        if c == "u":
            n = _four_digits(s, stop + 1)
            end += 4
            if 0xD800 <= n <= 0xDBFF and s[end:end + 2] == "\\u":
                m = _four_digits(s, end + 1)
                if 0xDC00 <= m <= 0xDFFF:
                    n = 0x10000 + ((n - 0xD800) << 10 | (m - 0xDC00))
                    end += 6
            c = chr(n)
        elif c in _LETTERS:
            c = _LETTERS[c]
        else:
            raise JSONDecodeError("Invalid \\escape", s, stop)
        parts.append(c)


def _after_spaces(s, i):
    while s[i:i + 1] in _SPACES and i < len(s):
        i += 1
    return i


def _after_digits(s, i):
    n = len(s)
    while i < n and s[i] in _DIGITS:
        i += 1
    return i


class JSONDecoder:
    def __init__(self, *, object_hook=None, parse_float=None, parse_int=None,
                 parse_constant=None, strict=True, object_pairs_hook=None):
        self.object_hook = object_hook
        self.parse_float = parse_float or float
        self.parse_int = parse_int or int
        self.parse_constant = parse_constant or _CONSTANTS.__getitem__
        self.strict = strict
        self.object_pairs_hook = object_pairs_hook

    def decode(self, s):
        value, end = self._value(s, _after_spaces(s, 0))
        end = _after_spaces(s, end)
        if end != len(s):
            raise JSONDecodeError("Extra data", s, end)
        return value

    def raw_decode(self, s, idx=0):
        return self._value(s, idx)

    # The value that starts at i, and where it stops.
    def _value(self, s, i):
        c = s[i:i + 1]
        if c == '"':
            return scanstring(s, i + 1, self.strict)
        if c == "{":
            return self._object(s, i + 1)
        if c == "[":
            return self._array(s, i + 1)
        if c in _WORDS:
            word, value = _WORDS[c]
            if s.startswith(word, i):
                return value, i + len(word)
        elif c in _DIGITS and c or c == "-":
            end = i + 1 if c == "-" else i
            first = s[end:end + 1]
            if first and first in _DIGITS:
                end = end + 1 if first == "0" else _after_digits(s, end)
                whole = end
                if s[end:end + 1] == ".":
                    after = _after_digits(s, end + 1)
                    if after > end + 1:
                        end = after
                if s[end:end + 1] in ("e", "E"):
                    after = end + 1
                    if s[after:after + 1] in ("+", "-"):
                        after += 1
                    last = _after_digits(s, after)
                    if last > after:
                        end = last
                if end > whole:
                    return self.parse_float(s[i:end]), end
                return self.parse_int(s[i:end]), end
        for word in _CONSTANTS:
            if s.startswith(word, i):
                return self.parse_constant(word), i + len(word)
        raise JSONDecodeError("Expecting value", s, i)

    def _array(self, s, i):
        values = []
        i = _after_spaces(s, i)
        if s[i:i + 1] == "]":
            return values, i + 1
        while True:
            value, i = self._value(s, i)
            values.append(value)
            i = _after_spaces(s, i)
            c = s[i:i + 1]
            if c == "]":
                return values, i + 1
            if c != ",":
                raise JSONDecodeError("Expecting ',' delimiter", s, i)
            comma = i
            i = _after_spaces(s, i + 1)
            if s[i:i + 1] == "]":
                raise JSONDecodeError("Illegal trailing comma before end of "
                                      "array", s, comma)

    def _object(self, s, i):
        pairs = []
        i = _after_spaces(s, i)
        c = s[i:i + 1]
        comma = None
        while c == '"':
            key, i = scanstring(s, i + 1, self.strict)
            i = _after_spaces(s, i)
            if s[i:i + 1] != ":":
                raise JSONDecodeError("Expecting ':' delimiter", s, i)
            value, i = self._value(s, _after_spaces(s, i + 1))
            pairs.append((key, value))
            i = _after_spaces(s, i)
            c = s[i:i + 1]
            if c == "}":
                comma = None
                break
            if c != ",":
                raise JSONDecodeError("Expecting ',' delimiter", s, i)
            comma = i
            i = _after_spaces(s, i + 1)
            c = s[i:i + 1]
        if c != "}":
            raise JSONDecodeError("Expecting property name enclosed in "
                                  "double quotes", s, i)
        if comma is not None:
            raise JSONDecodeError("Illegal trailing comma before end of "
                                  "object", s, comma)
        if self.object_pairs_hook is not None:
            return self.object_pairs_hook(pairs), i + 1
        value = dict(pairs)
        if self.object_hook is not None:
            value = self.object_hook(value)
        return value, i + 1
