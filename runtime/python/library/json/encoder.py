"""JSON texts from values."""

_MARKS = {'"': '\\"', "\\": "\\\\", "\n": "\\n", "\r": "\\r", "\t": "\\t",
          "\b": "\\b", "\f": "\\f"}


def encode_basestring(s):
    if s.isprintable() and '"' not in s and "\\" not in s:
        return '"' + s + '"'
    return '"' + "".join([_MARKS[c] if c in _MARKS else
                          c if c >= " " else f"\\u{ord(c):04x}"
                          for c in s]) + '"'


def encode_basestring_ascii(s):
    if s.isascii() and s.isprintable():
        return encode_basestring(s)
    parts = []
    for c in s:
        n = ord(c)
        if c in _MARKS:
            c = _MARKS[c]
        elif n > 0xFFFF:
            n -= 0x10000
            c = f"\\u{0xD800 + (n >> 10):04x}\\u{0xDC00 + (n & 0x3FF):04x}"
        elif not 32 <= n < 127:
            c = f"\\u{n:04x}"
        parts.append(c)
    return '"' + "".join(parts) + '"'


class JSONEncoder:
    item_separator = ", "
    key_separator = ": "

    def __init__(self, *, skipkeys=False, ensure_ascii=True,
                 check_circular=True, allow_nan=True, sort_keys=False,
                 indent=None, separators=None, default=None):
        self.skipkeys = skipkeys
        self.ensure_ascii = ensure_ascii
        self.check_circular = check_circular
        self.allow_nan = allow_nan
        self.sort_keys = sort_keys
        self.indent = indent
        if separators is not None:
            self.item_separator, self.key_separator = separators
        elif indent is not None:
            self.item_separator = ","
        if default is not None:
            self.default = default

    def default(self, o):
        raise TypeError(f"Object of type {o.__class__.__name__} "
                        "is not JSON serializable")

    def encode(self, o):
        return "".join(self.iterencode(o))

    def iterencode(self, o, _one_shot=False):
        indent = self.indent
        if indent is not None and not isinstance(indent, str):
            indent = " " * indent
        self._text = (encode_basestring_ascii if self.ensure_ascii
                      else encode_basestring)
        parts = []
        self._write(o, parts, "", None if indent is None else "\n", indent,
                    {})
        return iter(parts)

    # A number, a text or a constant; None for everything else.
    def _simple(self, o):
        if isinstance(o, str):
            return self._text(o)
        if o is None:
            return "null"
        if o is True:
            return "true"
        if o is False:
            return "false"
        if isinstance(o, int):
            return int.__repr__(o)
        if isinstance(o, float):
            return self._float(o)
        return None

    def _float(self, o):
        if o != o:
            text = "NaN"
        elif o == float("inf"):
            text = "Infinity"
        elif o == float("-inf"):
            text = "-Infinity"
        else:
            return float.__repr__(o)
        if not self.allow_nan:
            raise ValueError("Out of range float values are not JSON "
                             "compliant: " + repr(o))
        return text

    # Adds the parts of o, after `before`. A new line starts with `line`,
    # or it is None when all is in one line.
    def _write(self, o, parts, before, line, indent, open):
        text = self._simple(o)
        if text is not None:
            parts.append(before + text)
            return
        if self.check_circular:
            if id(o) in open:
                raise ValueError("Circular reference detected")
            open[id(o)] = o
        inner = None if line is None else line + indent
        between = self.item_separator
        if inner is not None:
            between += inner
        if isinstance(o, (list, tuple)):
            if o:
                next = before + "[" + (inner or "")
                for x in o:
                    self._write(x, parts, next, inner, indent, open)
                    next = between
                parts.append((line or "") + "]")
            else:
                parts.append(before + "[]")
        elif isinstance(o, dict):
            if o:
                next = before + "{" + (inner or "")
                for key, x in sorted(o.items()) if self.sort_keys \
                        else o.items():
                    name = self._key(key)
                    if name is None:
                        continue
                    self._write(x, parts,
                                next + self._text(name) + self.key_separator,
                                inner, indent, open)
                    next = between
                if next is not between:
                    parts.append(before + "{")
                    line = None
                parts.append((line or "") + "}")
            else:
                parts.append(before + "{}")
        else:
            self._write(self.default(o), parts, before, line, indent, open)
        if self.check_circular:
            del open[id(o)]

    def _key(self, key):
        if isinstance(key, str):
            return key
        if isinstance(key, float):
            return self._float(key)
        if key is None or isinstance(key, int):
            return self._simple(key)
        if self.skipkeys:
            return None
        raise TypeError("keys must be str, int, float, bool or None, "
                        f"not {key.__class__.__name__}")
