"""Rows of texts from lines, and lines from rows: the module csv uses it."""

QUOTE_MINIMAL, QUOTE_ALL, QUOTE_NONNUMERIC, QUOTE_NONE = 0, 1, 2, 3
QUOTE_STRINGS, QUOTE_NOTNULL = 4, 5

_dialects = {}
_limits = [128 * 1024]


class Error(Exception):
    pass


def field_size_limit(*new_limit):
    old = _limits[0]
    if new_limit:
        if not isinstance(new_limit[0], int):
            raise TypeError("limit must be an integer")
        _limits[0] = new_limit[0]
    return old


def _one_character(name, value, or_none):
    if value is None and or_none:
        return None
    if not isinstance(value, str):
        more = " or None" if or_none else ""
        raise TypeError(f'"{name}" must be string{more}, '
                        f"not {type(value).__name__}")
    if len(value) != 1:
        raise TypeError(f'"{name}" must be a 1-character string')
    return value


class Dialect:
    """How the fields of a file are written."""

    def __init__(self, dialect=None, **fmtparams):
        if isinstance(dialect, str):
            dialect = get_dialect(dialect)
        given = {"delimiter": ",", "doublequote": True, "escapechar": None,
                 "lineterminator": "\r\n", "quotechar": '"',
                 "quoting": QUOTE_MINIMAL, "skipinitialspace": False,
                 "strict": False}
        for name in fmtparams:
            if name not in given:
                raise TypeError("this function got an unexpected keyword "
                                f"argument '{name}'")
        for name in given:
            if name in fmtparams:
                given[name] = fmtparams[name]
            elif dialect is not None:
                given[name] = getattr(dialect, name, given[name])
        if (dialect is None and given["quotechar"] is None
                and "quoting" not in fmtparams):
            given["quoting"] = QUOTE_NONE
        self.delimiter = _one_character("delimiter", given["delimiter"], False)
        self.doublequote = bool(given["doublequote"])
        self.escapechar = _one_character("escapechar", given["escapechar"],
                                         True)
        end = given["lineterminator"]
        if end is None:
            raise TypeError("lineterminator must be set")
        if not isinstance(end, str):
            raise TypeError('"lineterminator" must be a string')
        self.lineterminator = end
        self.quotechar = _one_character("quotechar", given["quotechar"], True)
        quoting = given["quoting"]
        if type(quoting) is not int:
            raise TypeError('"quoting" must be an integer')
        if not 0 <= quoting <= 5:
            raise TypeError('bad "quoting" value')
        if quoting != QUOTE_NONE and self.quotechar is None:
            raise TypeError("quotechar must be set if quoting enabled")
        self.quoting = quoting
        self.skipinitialspace = bool(given["skipinitialspace"])
        self.strict = bool(given["strict"])
        self._check()

    def _check(self):
        one, two, three = self.delimiter, self.escapechar, self.quotechar
        for name, c in (("delimiter", one), ("escapechar", two),
                        ("quotechar", three)):
            if c is not None and (c in "\r\n" or c == " "
                                  and self.skipinitialspace
                                  and name != "delimiter"):
                raise ValueError(f"bad {name} value")
        if one == two:
            raise ValueError("bad delimiter or escapechar value")
        if one == three:
            raise ValueError("bad delimiter or quotechar value")
        if two is not None and two == three:
            raise ValueError("bad escapechar or quotechar value")
        for name, c in (("delimiter", one), ("escapechar", two),
                        ("quotechar", three)):
            if c is not None and c in self.lineterminator:
                raise ValueError(f"bad {name} or lineterminator value")


def register_dialect(name, dialect=None, /, **fmtparams):
    if not isinstance(name, str):
        raise TypeError("dialect name must be a string")
    _dialects[name] = Dialect(dialect, **fmtparams)


def unregister_dialect(name):
    if name not in _dialects:
        raise Error("unknown dialect")
    del _dialects[name]


def get_dialect(name):
    if name not in _dialects:
        raise Error("unknown dialect")
    return _dialects[name]


def list_dialects():
    return list(_dialects)


# Where a reader is: before a row, before a field, after the sign that says
# that the next character has no special meaning, in a field, in quotes, the
# same sign there, after a quote in quotes, after the end of the line, after
# an end of the line that belongs to the field.
_ROW, _FIELD, _ESCAPED, _IN, _QUOTED, _ESCAPED_IN, _QUOTE, _END, _AFTER = \
    range(9)


class reader:
    def __init__(self, csvfile, /, dialect=None, **fmtparams):
        self._lines = iter(csvfile)
        self.dialect = Dialect(dialect, **fmtparams)
        self.line_num = 0

    def __iter__(self):
        return self

    def __next__(self):
        f = self.dialect
        quote = None if f.quoting == QUOTE_NONE else f.quotechar
        escape = f.escapechar
        self._state = _ROW
        self._row = []
        self._parts = []
        self._bare = True
        while True:
            try:
                line = next(self._lines)
            except StopIteration:
                if self._state == _QUOTED or any(self._parts):
                    if f.strict:
                        raise Error("unexpected end of data") from None
                    self._save()
                    return self._row
                raise
            if not isinstance(line, str):
                raise Error("iterator should return strings, not "
                            f"{type(line).__name__} "
                            "(the file should be opened in text mode)")
            self.line_num += 1
            if (self._state == _ROW and (quote is None or quote not in line)
                    and (escape is None or escape not in line)
                    and f.quoting in (QUOTE_MINIMAL, QUOTE_ALL, QUOTE_NONE)):
                return self._simple(line)
            self._read(line, quote, escape)
            if self._state == _ROW:
                return self._row

    # A line in which nothing but the delimiter is special.
    def _simple(self, line):
        f = self.dialect
        text = line.rstrip("\r\n")
        if "\n" in text or "\r" in text:
            raise Error(_NEW_LINE)
        if not text:
            return []
        fields = text.split(f.delimiter)
        if f.skipinitialspace:
            fields = [x.lstrip(" ") for x in fields]
        if len(text) > _limits[0]:
            for x in fields:
                _check_size(x)
        return fields

    def _save(self):
        text = "".join(self._parts)
        _check_size(text)
        quoting = self.dialect.quoting
        if self._bare:
            if text:
                if quoting in (QUOTE_NONNUMERIC, QUOTE_STRINGS):
                    text = float(text)
            elif quoting in (QUOTE_STRINGS, QUOTE_NOTNULL):
                text = None
        self._row.append(text)
        self._parts = []
        self._bare = True

    def _read(self, line, quote, escape):
        f = self.dialect
        delimiter = f.delimiter
        state = self._state
        n = len(line)
        i = 0
        while i <= n:
            c = line[i] if i < n else None
            ends = c is None or c == "\n" or c == "\r"
            i += 1
            if state == _ROW:
                if c is None:
                    break
                if ends:
                    state = _END
                    continue
                state = _FIELD
            if state == _FIELD:
                if ends:
                    self._save()
                    state = _ROW if c is None else _END
                elif c == quote:
                    self._bare = False
                    state = _QUOTED
                elif c == escape:
                    state = _ESCAPED
                elif c == " " and f.skipinitialspace:
                    pass
                elif c == delimiter:
                    self._save()
                else:
                    self._parts.append(c)
                    state = _IN
            elif state == _ESCAPED:
                self._parts.append("\n" if c is None else c)
                state = _AFTER if ends and c is not None else _IN
            elif state == _QUOTED:
                if c is None:
                    pass
                elif c == escape:
                    state = _ESCAPED_IN
                elif c == quote:
                    state = _QUOTE if f.doublequote else _IN
                else:
                    # All up to the next quote.
                    j = line.find(quote, i)
                    if j < 0:
                        j = n
                    if escape is not None and 0 <= line.find(escape, i) < j:
                        j = line.find(escape, i)
                    self._parts.append(line[i - 1:j])
                    i = j
            elif state == _ESCAPED_IN:
                self._parts.append("\n" if c is None else c)
                state = _QUOTED
            elif state == _QUOTE and c == quote:
                self._parts.append(c)
                state = _QUOTED
            elif state == _END:
                if c is None:
                    state = _ROW
                elif not ends:
                    raise Error(_NEW_LINE)
            elif state == _AFTER and c is None:
                pass
            elif ends:
                self._save()
                state = _ROW if c is None else _END
            elif c == delimiter:
                self._save()
                state = _FIELD
            elif state == _QUOTE:
                if f.strict:
                    raise Error(f"'{delimiter}' expected after '{quote}'")
                self._parts.append(c)
                state = _IN
            elif c == escape:
                state = _ESCAPED
            else:
                self._parts.append(c)
                state = _IN
        self._state = state


_NEW_LINE = ("new-line character seen in unquoted field - "
             "do you need to open the file with newline=''?")


def _check_size(text):
    if len(text) > _limits[0]:
        raise Error(f"field larger than field limit ({_limits[0]})")


class writer:
    def __init__(self, fileobj, /, dialect=None, **fmtparams):
        self._write = getattr(fileobj, "write", None)
        if not callable(self._write):
            raise TypeError('argument 1 must have a "write" method')
        self.dialect = f = Dialect(dialect, **fmtparams)
        self._special = [c for c in {f.delimiter, f.escapechar, f.quotechar,
                                     "\n", "\r", *f.lineterminator} if c]

    def writerows(self, rows, /):
        for row in rows:
            self.writerow(row)

    def writerow(self, row, /):
        f = self.dialect
        quoting = f.quoting
        try:
            row = iter(row)
        except TypeError:
            raise Error("iterable expected, not "
                        f"{type(row).__name__}") from None
        fields = []
        x = 0
        for x in row:
            if isinstance(x, str):
                text = x
                quoted = quoting != QUOTE_MINIMAL and quoting != QUOTE_NONE
            else:
                if x is None:
                    text = ""
                elif type(x) is float:
                    text = repr(x)
                else:
                    text = str(x)
                quoted = (quoting == QUOTE_ALL
                          or quoting == QUOTE_NOTNULL and x is not None
                          or quoting == QUOTE_NONNUMERIC
                          and not _is_number(x))
            for c in self._special:
                if c in text:
                    text, quoted = self._marked(text, quoted)
                    break
            if not text and f.delimiter == " " and f.skipinitialspace:
                if (quoting == QUOTE_NONE or x is None
                        and quoting in (QUOTE_STRINGS, QUOTE_NOTNULL)):
                    raise Error("empty field must be quoted if delimiter is "
                                "a space and skipinitialspace is true")
                quoted = True
            if quoted:
                text = f.quotechar + text + f.quotechar
            fields.append(text)
        if len(fields) == 1 and not fields[0]:
            if (quoting == QUOTE_NONE or x is None
                    and quoting in (QUOTE_STRINGS, QUOTE_NOTNULL)):
                raise Error("single empty field record must be quoted")
            fields[0] = f.quotechar * 2
        return self._write(f.delimiter.join(fields) + f.lineterminator)

    # A text in which there is something special.
    def _marked(self, text, quoted):
        f = self.dialect
        done = []
        for c in text:
            if c in self._special:
                if f.quoting == QUOTE_NONE or c == f.escapechar:
                    escaped = True
                elif c == f.quotechar:
                    escaped = not f.doublequote
                    if not escaped:
                        done.append(c)
                else:
                    escaped = False
                if escaped:
                    if f.escapechar is None:
                        raise Error("need to escape, but no escapechar set")
                    done.append(f.escapechar)
                else:
                    quoted = True
            done.append(c)
        return "".join(done), quoted


def _is_number(x):
    kind = type(x)
    return (hasattr(kind, "__float__") or hasattr(kind, "__int__")
            or hasattr(kind, "__index__") or isinstance(x, complex))
