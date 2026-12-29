"""Letters, digits and signs, and texts with places to fill in."""

from _string import (ascii_letters, ascii_lowercase, ascii_uppercase, capwords,
                     digits, hexdigits, octdigits, printable, punctuation,
                     whitespace)

__all__ = ["ascii_letters", "ascii_lowercase", "ascii_uppercase", "capwords",
           "digits", "hexdigits", "octdigits", "printable", "punctuation",
           "whitespace", "Formatter", "Template"]


class Template:
    """A text with $name or ${name} where something is filled in."""

    delimiter = "$"
    idpattern = r"(?a:[_a-z][_a-z0-9]*)"
    braceidpattern = None
    flags = None

    def __init_subclass__(cls):
        super().__init_subclass__()
        cls._pattern_of()

    @classmethod
    def _pattern_of(cls):
        import re
        pattern = cls.__dict__.get("pattern")
        if pattern is None:
            sign = re.escape(cls.delimiter)
            name = cls.idpattern
            braced = cls.braceidpattern or name
            pattern = (sign + "(?:(?P<escaped>" + sign + ")|(?P<named>" + name
                       + r")|\{(?P<braced>" + braced + r")\}|(?P<invalid>))")
        flags = re.IGNORECASE if cls.flags is None else cls.flags
        cls.pattern = re.compile(pattern, flags | re.VERBOSE)
        cls._ready = cls
        return cls.pattern

    def __init__(self, template):
        self.template = template
        if type(self).__dict__.get("_ready") is None:
            type(self)._pattern_of()

    def _fail(self, m):
        i = m.start("invalid")
        lines = self.template[:i].splitlines(keepends=True)
        if lines:
            column = i - len("".join(lines[:-1]))
            line = len(lines)
        else:
            column = line = 1
        raise ValueError("Invalid placeholder in string: line %d, col %d"
                         % (line, column))

    def _filled(self, values, strict):
        def one(m):
            name = m.group("named") or m.group("braced")
            if name is not None:
                if strict:
                    return str(values[name])
                try:
                    return str(values[name])
                except KeyError:
                    return m.group()
            if m.group("escaped") is not None:
                return self.delimiter
            if m.group("invalid") is None:
                raise ValueError("Unrecognized named group in pattern",
                                 self.pattern)
            if strict:
                self._fail(m)
            return m.group()
        return self.pattern.sub(one, self.template)

    def substitute(self, mapping={}, /, **kws):
        if mapping and kws:
            from collections import ChainMap
            mapping = ChainMap(kws, mapping)
        return self._filled(mapping or kws, True)

    def safe_substitute(self, mapping={}, /, **kws):
        if mapping and kws:
            from collections import ChainMap
            mapping = ChainMap(kws, mapping)
        return self._filled(mapping or kws, False)

    def is_valid(self):
        for m in self.pattern.finditer(self.template):
            if m.group("invalid") is not None:
                return False
        return True

    def get_identifiers(self):
        names = []
        for m in self.pattern.finditer(self.template):
            name = m.group("named") or m.group("braced")
            if name is not None and name not in names:
                names.append(name)
        return names


# The parts of a format text: (text, field or None, format, conversion).
def _parse(text):
    i = 0
    n = len(text)
    piece = []
    while i < n:
        c = text[i]
        i += 1
        if c not in "{}":
            j = i
            while j < n and text[j] not in "{}":
                j += 1
            piece.append(text[i - 1:j])
            i = j
            continue
        if text[i:i + 1] == c:
            yield "".join(piece) + c, None, None, None
            piece = []
            i += 1
            continue
        if c == "}":
            raise ValueError("Single '}' encountered in format string")
        if i >= n:
            raise ValueError("Single '{' encountered in format string")
        start = i
        depth = 1
        inside = False
        while i < n:
            c = text[i]
            if c == "[":
                inside = True
            elif c == "]":
                inside = False
            elif not inside or depth > 1:
                if c == "{":
                    depth += 1
                elif c == "}":
                    depth -= 1
                    if depth == 0:
                        break
            i += 1
        else:
            raise ValueError("expected '}' before end of string")
        field = text[start:i]
        i += 1
        end = len(field)
        inside = False
        for k, c in enumerate(field):
            if c == "[":
                inside = True
            elif c == "]":
                inside = False
            elif c in ":!" and not inside:
                end = k
                break
        name, rest = field[:end], field[end:]
        conversion = None
        if rest[:1] == "!":
            conversion = rest[1:2]
            if not conversion:
                raise ValueError("unmatched '{' in format spec")
            rest = rest[2:]
            if rest and rest[0] != ":":
                raise ValueError("expected ':' after conversion specifier")
        yield "".join(piece), name, rest[1:], conversion
        piece = []
    if piece:
        yield "".join(piece), None, None, None


# "a.b[0]": the first name, and the steps from it: (is it .name, name).
def _split_field(name):
    n = len(name)
    i = 0
    while i < n and name[i] not in ".[":
        i += 1
    first = name[:i]
    steps = []
    while i < n:
        if name[i] == ".":
            j = i + 1
            while j < n and name[j] not in ".[":
                j += 1
            step = name[i + 1:j]
            steps.append((True, step))
        elif name[i] == "[":
            j = name.find("]", i)
            if j < 0:
                raise ValueError("Missing ']' in format string")
            step = name[i + 1:j]
            steps.append((False, int(step) if step.isdecimal() else step))
            j += 1
        else:
            raise ValueError("Only '.' or '[' may follow ']' in format field "
                             "specifier")
        if step == "":
            raise ValueError("Empty attribute in format string")
        i = j
    return int(first) if first.isdecimal() else first, steps


class Formatter:
    """What str.format does, with parts that a class can change."""

    def format(self, format_string, /, *args, **kwargs):
        return self.vformat(format_string, args, kwargs)

    def vformat(self, format_string, args, kwargs):
        used = set()
        result, _ = self._vformat(format_string, args, kwargs, used, 2)
        self.check_unused_args(used, args, kwargs)
        return result

    def _vformat(self, format_string, args, kwargs, used, depth, number=0):
        if depth < 0:
            raise ValueError("Max string recursion exceeded")
        result = []
        for text, name, spec, conversion in self.parse(format_string):
            if text:
                result.append(text)
            if name is None:
                continue
            first, _ = _split_field(name)
            if first == "":
                if number is False:
                    raise ValueError("cannot switch from manual field "
                                     "specification to automatic field "
                                     "numbering")
                name = str(number) + name
                number += 1
            elif isinstance(first, int):
                if number:
                    raise ValueError("cannot switch from manual field "
                                     "specification to automatic field "
                                     "numbering")
                number = False
            value, key = self.get_field(name, args, kwargs)
            used.add(key)
            value = self.convert_field(value, conversion)
            spec, number = self._vformat(spec, args, kwargs, used, depth - 1,
                                         number)
            result.append(self.format_field(value, spec))
        return "".join(result), number

    def get_value(self, key, args, kwargs):
        if isinstance(key, int):
            return args[key]
        return kwargs[key]

    def check_unused_args(self, used_args, args, kwargs):
        pass

    def format_field(self, value, format_spec):
        return format(value, format_spec)

    def convert_field(self, value, conversion):
        if conversion is None:
            return value
        if conversion == "s":
            return str(value)
        if conversion == "r":
            return repr(value)
        if conversion == "a":
            return ascii(value)
        raise ValueError(f"Unknown conversion specifier {conversion!s}")

    def parse(self, format_string):
        return _parse(format_string)

    def get_field(self, field_name, args, kwargs):
        first, steps = _split_field(field_name)
        value = self.get_value(first, args, kwargs)
        for is_attribute, step in steps:
            value = getattr(value, step) if is_attribute else value[step]
        return value, first
