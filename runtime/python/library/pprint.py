"""Shows lists, dicts and other values so that people can read them."""

import sys

__all__ = ["pprint", "pformat", "isreadable", "isrecursive", "saferepr",
           "PrettyPrinter", "pp"]


def pprint(object, stream=None, indent=1, width=80, depth=None, *,
           compact=False, sort_dicts=True, underscore_numbers=False):
    PrettyPrinter(stream=stream, indent=indent, width=width, depth=depth,
                  compact=compact, sort_dicts=sort_dicts,
                  underscore_numbers=underscore_numbers).pprint(object)


def pformat(object, indent=1, width=80, depth=None, *, compact=False,
            sort_dicts=True, underscore_numbers=False):
    return PrettyPrinter(indent=indent, width=width, depth=depth,
                         compact=compact, sort_dicts=sort_dicts,
                         underscore_numbers=underscore_numbers
                         ).pformat(object)


def pp(object, *args, sort_dicts=False, **kwargs):
    pprint(object, *args, sort_dicts=sort_dicts, **kwargs)


def saferepr(object):
    return PrettyPrinter()._short(object, {}, None, 0)[0]


def isreadable(object):
    return PrettyPrinter()._short(object, {}, None, 0)[1]


def isrecursive(object):
    return PrettyPrinter()._short(object, {}, None, 0)[2]


class _Key:
    """Puts values in an order that cannot be compared with each other."""

    __slots__ = ("value",)

    def __init__(self, value):
        self.value = value

    def __lt__(self, other):
        try:
            return self.value < other.value
        except TypeError:
            return (str(type(self.value)), id(self.value)) < \
                (str(type(other.value)), id(other.value))


def _pair_key(pair):
    return _Key(pair[0]), _Key(pair[1])


def _is_usual(cls, kind):
    """Whether values of this class are shown as those of the built-in
    type."""
    for x in cls.__mro__:
        if x is kind:
            return True
        if "__repr__" in x.__dict__:
            return False
    return False


def _again(object):
    return "<Recursion on %s with id=%s>" % (type(object).__name__,
                                             id(object))


class PrettyPrinter:
    def __init__(self, indent=1, width=80, depth=None, stream=None, *,
                 compact=False, sort_dicts=True, underscore_numbers=False):
        indent = int(indent)
        width = int(width)
        if indent < 0:
            raise ValueError("indent must be >= 0")
        if depth is not None and depth <= 0:
            raise ValueError("depth must be > 0")
        if not width:
            raise ValueError("width must be != 0")
        self._depth = depth
        self._indent_per_level = indent
        self._width = width
        self._stream = sys.stdout if stream is None else stream
        self._compact = bool(compact)
        self._sort_dicts = sort_dicts
        self._underscore_numbers = underscore_numbers

    def pprint(self, object):
        if self._stream is not None:
            self._stream.write(self.pformat(object) + "\n")

    def pformat(self, object):
        out = []
        self._write(object, out.append, 0, 0, {}, 0)
        return "".join(out)

    def isrecursive(self, object):
        return self.format(object, {}, 0, 0)[2]

    def isreadable(self, object):
        text, readable, recursive = self.format(object, {}, 0, 0)
        return readable and not recursive

    def format(self, object, context, maxlevels, level):
        """The value on one line, whether Python can read it, and whether it
        contains itself. A class can change this."""
        return self._short(object, context, maxlevels, level)

    def _one_line(self, object, context, level):
        text, readable, recursive = self.format(object, context.copy(),
                                                self._depth, level)
        return text

    # ---------------------------------------------------- on several lines

    def _write(self, object, write, indent, allowance, context, level):
        """Writes the value from column `indent` on; `allowance` characters
        have to fit behind it."""
        number = id(object)
        if number in context:
            write(_again(object))
            return
        text = self._one_line(object, context, level)
        if len(text) > self._width - indent - allowance:
            how = self._way_of(object)
            if how is not None:
                context[number] = 1
                how(object, write, indent, allowance, context, level + 1)
                del context[number]
                return
        write(text)

    def _way_of(self, object):
        cls = type(object)
        if _is_usual(cls, dict):
            return self._write_dict
        if _is_usual(cls, list):
            return self._write_list
        if _is_usual(cls, tuple):
            return self._write_tuple
        if _is_usual(cls, set) or _is_usual(cls, frozenset):
            return self._write_set
        if _is_usual(cls, str):
            return self._write_text
        if _is_usual(cls, bytes):
            return self._write_bytes
        if _is_usual(cls, bytearray):
            return self._write_bytearray
        for x in cls.__mro__:
            if x.__name__ in _OTHERS and \
                    x.__module__ in ("collections", "types", "builtins"):
                return getattr(self, _OTHERS[x.__name__])
            if "__repr__" in x.__dict__:
                break
        if hasattr(cls, "__dataclass_fields__") and \
                getattr(cls.__repr__, "__module__", "") == "dataclasses":
            return self._write_dataclass
        return None

    def _write_dict(self, object, write, indent, allowance, context, level):
        write("{")
        self._space(write)
        if len(object):
            if self._sort_dicts:
                items = sorted(object.items(), key=_pair_key)
            else:
                items = list(object.items())
            self._write_pairs(items, write, indent, allowance + 1, context,
                              level)
        write("}")

    def _space(self, write):
        if self._indent_per_level > 1:
            write((self._indent_per_level - 1) * " ")

    def _write_pairs(self, items, write, indent, allowance, context, level):
        indent += self._indent_per_level
        last = len(items) - 1
        for i, (key, value) in enumerate(items):
            text = self._one_line(key, context, level)
            write(text)
            write(": ")
            self._write(value, write, indent + len(text) + 2,
                        allowance if i == last else 1, context, level)
            if i != last:
                write(",\n" + " " * indent)

    def _write_items(self, items, write, indent, allowance, context, level):
        indent += self._indent_per_level
        self._space(write)
        new_line = ",\n" + " " * indent
        between = ""
        width = room = self._width - indent + 1
        items = list(items)
        last = len(items) - 1
        for i, x in enumerate(items):
            if i == last:
                room -= allowance
                width -= allowance
            if self._compact:
                text = self._one_line(x, context, level)
                size = len(text) + 2
                if width < size:
                    width = room
                    if between:
                        between = new_line
                if width >= size:
                    width -= size
                    write(between)
                    between = ", "
                    write(text)
                    continue
            write(between)
            between = new_line
            self._write(x, write, indent, allowance if i == last else 1,
                        context, level)

    def _write_list(self, object, write, indent, allowance, context, level):
        write("[")
        self._write_items(object, write, indent, allowance + 1, context,
                          level)
        write("]")

    def _write_tuple(self, object, write, indent, allowance, context, level):
        write("(")
        end = ",)" if len(object) == 1 else ")"
        self._write_items(object, write, indent, allowance + len(end),
                          context, level)
        write(end)

    def _write_set(self, object, write, indent, allowance, context, level):
        if not len(object):
            write(repr(object))
            return
        cls = type(object)
        if cls is set:
            write("{")
            end = "}"
        else:
            write(cls.__name__ + "({")
            end = "})"
            indent += len(cls.__name__) + 1
        self._write_items(sorted(object, key=_Key), write, indent,
                          allowance + len(end), context, level)
        write(end)

    def _write_text(self, object, write, indent, allowance, context, level):
        if not len(object):
            write(repr(object))
            return
        lines = object.splitlines(True)
        if level == 1:
            indent += 1
            allowance += 1
        room = self._width - indent
        pieces = []
        for i, line in enumerate(lines):
            is_last = i == len(lines) - 1
            text = repr(line)
            if len(text) <= room - (allowance if is_last else 0):
                pieces.append(text)
                continue
            words = _words(line)
            now = ""
            for j, word in enumerate(words):
                size = room
                if is_last and j == len(words) - 1:
                    size -= allowance
                if len(repr(now + word)) > size:
                    if now:
                        pieces.append(repr(now))
                    now = word
                else:
                    now += word
            if now:
                pieces.append(repr(now))
        if len(pieces) == 1:
            write(text)
            return
        if level == 1:
            write("(")
        write(("\n" + " " * indent).join(pieces))
        if level == 1:
            write(")")

    def _write_bytes(self, object, write, indent, allowance, context, level):
        if len(object) <= 4:
            write(repr(object))
            return
        if level == 1:
            indent += 1
            allowance += 1
            write("(")
        width = self._width - indent
        pieces = []
        now = b""
        last = len(object) // 4 * 4
        for i in range(0, len(object), 4):
            part = object[i:i + 4]
            if i == last:
                width -= allowance
            if len(repr(now + part)) > width:
                if now:
                    pieces.append(repr(now))
                now = part
            else:
                now += part
        if now:
            pieces.append(repr(now))
        write(("\n" + " " * indent).join(pieces))
        if level == 1:
            write(")")

    def _write_bytearray(self, object, write, indent, allowance, context,
                         level):
        write("bytearray(")
        self._write_bytes(bytes(object), write, indent + 10, allowance + 1,
                          context, level + 1)
        write(")")

    def _write_ordered(self, object, write, indent, allowance, context,
                       level):
        if not len(object):
            write(repr(object))
            return
        name = type(object).__name__
        write(name + "(")
        self._write(list(object.items()), write, indent + len(name) + 1,
                    allowance + 1, context, level)
        write(")")

    def _write_default(self, object, write, indent, allowance, context,
                       level):
        if not len(object):
            write(repr(object))
            return
        name = type(object).__name__
        indent += len(name) + 1
        write(name + "(" + self._one_line(object.default_factory, context,
                                          level) + ",\n" + " " * indent)
        self._write_dict(object, write, indent, allowance + 1, context, level)
        write(")")

    def _write_counter(self, object, write, indent, allowance, context,
                       level):
        if not len(object):
            write(repr(object))
            return
        name = type(object).__name__
        write(name + "({")
        self._space(write)
        self._write_pairs(object.most_common(), write,
                          indent + len(name) + 1, allowance + 2, context,
                          level)
        write("})")

    def _write_chain(self, object, write, indent, allowance, context, level):
        name = type(object).__name__
        write(name + "(")
        indent += len(name) + 1
        last = len(object.maps) - 1
        for i, x in enumerate(object.maps):
            self._write(x, write, indent, allowance + 1 if i == last else 1,
                        context, level)
            write(")" if i == last else ",\n" + " " * indent)

    def _write_deque(self, object, write, indent, allowance, context, level):
        if not len(object):
            write(repr(object))
            return
        name = type(object).__name__
        write(name + "([")
        indent += len(name) + 1
        if object.maxlen is None:
            self._write_items(object, write, indent, allowance + 2, context,
                              level)
            write("])")
        else:
            self._write_items(object, write, indent, 2, context, level)
            write("],\n" + " " * indent + "maxlen=" +
                  self._one_line(object.maxlen, context, level) + ")")

    def _write_user(self, object, write, indent, allowance, context, level):
        self._write(object.data, write, indent, allowance, context, level - 1)

    def _write_proxy(self, object, write, indent, allowance, context, level):
        write("mappingproxy(")
        self._write(object.copy(), write, indent + 13, allowance + 1, context,
                    level)
        write(")")

    def _write_namespace(self, object, write, indent, allowance, context,
                         level):
        name = type(object).__name__
        if name == "SimpleNamespace":
            name = "namespace"
        self._write_named(name, list(object.__dict__.items()), write, indent,
                          allowance, context, level)

    def _write_dataclass(self, object, write, indent, allowance, context,
                         level):
        fields = type(object).__dataclass_fields__
        items = [(name, getattr(object, name)) for name in fields
                 if fields[name].repr and
                 fields[name]._field_type.name == "_FIELD"]
        self._write_named(type(object).__name__, items, write, indent,
                          allowance, context, level)

    def _write_named(self, name, items, write, indent, allowance, context,
                     level):
        write(name + "(")
        indent += len(name) + 1
        last = len(items) - 1
        for i, (key, value) in enumerate(items):
            write(key + "=")
            if id(value) in context:
                # As the usual texts of these classes show it.
                write("...")
            else:
                self._write(value, write, indent + len(key) + 1,
                            allowance if i == last else 1, context, level)
            if i != last:
                write(",\n" + " " * indent)
        write(")")

    # ---------------------------------------------------- on one line

    def _short(self, object, context, maxlevels, level):
        cls = type(object)
        if cls is str or cls is bytes or cls is float or cls is bool or \
                object is None or cls is bytearray or cls is complex:
            return repr(object), True, False
        if _is_usual(cls, int):
            if self._underscore_numbers:
                return format(object, "_d"), True, False
            return repr(object), True, False
        if _is_usual(cls, dict):
            if not object:
                return "{}", True, False
            shape = "{%s}"
        elif _is_usual(cls, list):
            if not object:
                return "[]", True, False
            shape = "[%s]"
        elif _is_usual(cls, tuple):
            if not object:
                return "()", True, False
            shape = "(%s,)" if len(object) == 1 else "(%s)"
        else:
            text = repr(object)
            return text, bool(text) and not text.startswith("<"), False
        number = id(object)
        if maxlevels and level >= maxlevels:
            return shape % "...", False, number in context
        if number in context:
            return _again(object), False, True
        context[number] = 1
        readable = True
        recursive = False
        level += 1
        parts = []
        if shape == "{%s}":
            items = object.items()
            if self._sort_dicts:
                items = sorted(items, key=_pair_key)
            for key, value in items:
                a = self.format(key, context, maxlevels, level)
                b = self.format(value, context, maxlevels, level)
                parts.append(a[0] + ": " + b[0])
                readable = readable and a[1] and b[1]
                recursive = recursive or a[2] or b[2]
        else:
            for x in object:
                a = self.format(x, context, maxlevels, level)
                parts.append(a[0])
                readable = readable and a[1]
                recursive = recursive or a[2]
        del context[number]
        return shape % ", ".join(parts), readable, recursive


_OTHERS = {"OrderedDict": "_write_ordered", "defaultdict": "_write_default",
           "Counter": "_write_counter", "ChainMap": "_write_chain",
           "deque": "_write_deque", "UserDict": "_write_user",
           "UserList": "_write_user", "UserString": "_write_user",
           "mappingproxy": "_write_proxy",
           "SimpleNamespace": "_write_namespace"}


def _words(line):
    """The words of a line, each with the spaces behind it."""
    words = []
    start = 0
    n = len(line)
    while start < n:
        i = start
        while i < n and not line[i].isspace():
            i += 1
        while i < n and line[i].isspace():
            i += 1
        words.append(line[start:i])
        start = i
    return words
