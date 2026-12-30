"""Reads expressions of Python while a program runs: from a text to the nodes
of the module ast. eval, compile and ast.parse use it. Statements other than
expressions are not read yet.

It is what compiler/python/source.os and parser.os do before a program
starts, once more in Python: the same rules, and the same order in which
they look for mistakes."""

from ast import (
    Add, And, Attribute, Await, BinOp, BitAnd, BitOr, BitXor, BoolOp, Call,
    Compare, Constant, Dict, DictComp, Div, Eq, Expr, Expression, FloorDiv,
    FormattedValue, GeneratorExp, Gt, GtE, IfExp, In, Invert, Is, IsNot,
    JoinedStr, LShift, Lambda, List, ListComp, Load, Lt, LtE, MatMult, Mod,
    Mult, Name, NamedExpr, Not, NotEq, NotIn, Or, Pow, RShift, Set, SetComp,
    Slice, Starred, Store, Sub, Subscript, Tuple, UAdd, USub, UnaryOp, Yield,
    YieldFrom, arg, arguments, comprehension, keyword,
)

_WORDS = frozenset((
    "False None True and as assert async await break class continue def del "
    "elif else except finally for from global if import in is lambda "
    "nonlocal not or pass raise return try while with yield"
).split())
_SIGNS = frozenset((
    "( ) [ ] { } : , ; + - * / | & < > = . % ~ ^ @ ! == != <= >= << >> ** "
    "+= -= *= /= %= &= |= ^= // @= -> := <<= >>= **= //= ..."
).split())
_CLOSES = {"(": ")", "[": "]", "{": "}"}
_DIGITS = frozenset("0123456789")
_STARTS = frozenset("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_")
_GOES_ON = _STARTS | _DIGITS
_PREFIXES = frozenset("r u b f br rb fr rf".split())
_END = "\0"


class _Token:
    """k: its kind: name, num, str, bytes, newline, indent, dedent, end; for
    words of the language and signs the word or sign itself; fstart, ftext
    and fend for the parts of an f-string; bad where something is wrong.
    v: its text. Lines are counted from 1 and columns from 0."""

    __slots__ = ("k", "v", "line", "col", "end_line", "end_col", "raw", "quotes", "level")

    def __init__(self, k, v, line, col, end_line, end_col, level=0):
        self.k = k
        self.v = v
        self.line = line
        self.col = col
        self.end_line = end_line
        self.end_col = end_col
        self.raw = False
        self.quotes = 1
        self.level = level


class _Bad:
    """What is wrong with the tokens. If there is also something before it
    that does not fit the grammar, this is said when `wins` is "always" and
    not when it is "never" or "weak". `cut`: the line is told without its end."""

    __slots__ = ("kind", "text", "line", "col", "end_line", "end_col", "wins", "cut")

    def __init__(self, kind, text, line, col, end_line, end_col, wins="always", cut=False):
        self.kind = kind
        self.text = text
        self.line = line
        self.col = col
        self.end_line = end_line
        self.end_col = end_col
        self.wins = wins
        self.cut = cut


_STOP = _Token("stop", "", 0, 0, 0, 0)


def _starts_name(c):
    return c in _STARTS or c > "\x7f" and c.isidentifier()


def _goes_on(c):
    return c in _GOES_ON or c > "\x7f" and ("a" + c).isidentifier()


def _usual_letters(name):
    # Wide letters (ａ) are the same as the usual ones in a name.
    out = []
    for ch in name:
        c = ord(ch)
        if 0xFF21 <= c <= 0xFF3A or 0xFF41 <= c <= 0xFF5A or 0xFF10 <= c <= 0xFF19 or c == 0xFF3F:
            ch = chr(c - 0xFEE0)
        out.append(ch)
    return "".join(out)


def _is_shown(c):
    n = ord(c)
    return not (
        n < 32 or n == 127 or 0x80 <= n <= 0xA0 or n == 0xAD or 0x2000 <= n <= 0x200F
        or 0x2028 <= n <= 0x202F or 0x205F <= n <= 0x206F or n == 0x3000 or n == 0xFEFF
        or n == 0x1680 or 0xD800 <= n <= 0xF8FF or 0xFFF0 <= n <= 0xFFFB
    )


class _Tokens:
    """The tokens of a text, in `found`. The last one is of kind end, or bad:
    then `bad` says what is wrong there that has nothing to do with the
    grammar."""

    def __init__(self, text):
        self.text = text
        self.cs = text + _END * 4
        self.size = len(text)
        self.lines = text.split("\n")
        self.found = []
        self.notes = []
        self.bad = None
        # Where this is: the character, its line, and the first one of it.
        self.i = 0
        self.line = 1
        self.base = 0
        # The first character that Python has in its hands: it takes the next
        # line to them as long as it is in a token.
        self.held = 0
        # The brackets that are open, the f-strings that this is inside of,
        # and how far the open blocks are moved in.
        self.open = []
        self.inside = []
        self.marks = [0]
        self.tabs = [0]
        self.lex(None)

    def add(self, k, v, start):
        t = _Token(k, v, self.line, start - self.base, self.line, self.i - self.base, len(self.open))
        self.found.append(t)
        return t

    def stop(self, kind, text, line, col, end_col, weak=False):
        if self.bad is None:
            wins = "never" if self.inside else "weak" if weak else "always"
            self.bad = _Bad(kind, text, line, col, line, end_col, wins, not weak)
        self.found.append(_Token("bad", "", line, col, line, col + 1))
        self.i = self.size + 1

    def stop_here(self, text):
        # At the character before self.i.
        col = self.i - self.base - 1
        self.stop("SyntaxError", text, self.line, col, col)

    def lex(self, field):
        """Reads to the end, or inside of an f-string to the end of the part
        in { }: `field` is how many brackets are open there, with this one."""
        cs = self.cs
        size = self.size
        fresh = field is None
        comment = -1
        while self.bad is None:
            if fresh:
                fresh = False
                comment = -1
                if not self.indent():
                    break
            i = self.i
            c = cs[i]
            while c == " " or c == "\t" or c == "\f":
                i += 1
                c = cs[i]
            self.i = i
            if i >= size:
                self.finish(field)
                break
            if _starts_name(c):
                i += 1
                while _goes_on(cs[i]):
                    i += 1
                name = cs[self.i:i]
                if (cs[i] == '"' or cs[i] == "'") and len(name) < 3 and name.lower() in _PREFIXES:
                    self.string(i, name)
                    continue
                start = self.i
                self.i = i
                if name in _WORDS:
                    self.add(name, name, start)
                else:
                    if not name.isascii():
                        name = _usual_letters(name)
                    self.add("name", name, start)
                continue
            if c in _DIGITS or c == "." and cs[i + 1] in _DIGITS:
                self.number()
                continue
            if c == '"' or c == "'":
                self.string(i, "")
                continue
            if c == "\n":
                if self.open or field is not None:
                    self.next_line(i)
                    continue
                if self.found and self.found[-1].k not in ("newline", "indent", "dedent"):
                    # A comment in front of it belongs to it.
                    self.i = i + 1
                    self.add("newline", "", i if comment < 0 else comment)
                self.next_line(i)
                fresh = True
                continue
            if c == "#":
                comment = i
                while i < size and cs[i] != "\n":
                    i += 1
                self.i = i
                continue
            if c == "\\":
                col = i - self.base
                if cs[i + 1] == "\n" and i + 1 < size:
                    self.i = i + 2
                    self.line += 1
                    self.base = i + 2
                    if self.i >= size:
                        if self.open:
                            self.finish(field)
                            break
                        self.line -= 1
                        self.stop("SyntaxError", "unexpected EOF while parsing", self.line, col + 1, -2, True)
                    continue
                col = i - self.held
                if i + 1 < size:
                    col += 1
                col = min(col, len(self.lines[self.line - 1]) + 1)
                self.stop(
                    "SyntaxError", "unexpected character after line continuation character",
                    self.line, col, -1, True)
                continue
            # A sign.
            n = 1
            if cs[i:i + 3] in _SIGNS:
                n = 3
            elif cs[i:i + 2] in _SIGNS:
                n = 2
            sign = cs[i:i + n]
            if sign not in _SIGNS:
                self.i = i + 1
                if c == "$" or c == "?" or c == "`":
                    # Signs that nothing has a use for.
                    self.add("?", c, i)
                elif _is_shown(c):
                    self.stop_here("invalid character '" + c + "' (U+" + hex(ord(c))[2:].upper().zfill(4) + ")")
                else:
                    self.stop_here("invalid non-printable character U+" + hex(ord(c))[2:].upper().zfill(4))
                continue
            if field is not None and len(self.open) == field and sign in ("}", ":", "!", ":="):
                # The end of the expression in an f-string.
                if sign == ":=":
                    n = 1
                    sign = ":"
                self.i = i + n
                if sign == "}":
                    self.open.pop()
                self.add(sign, sign, i)
                return
            if sign == "(" or sign == "[" or sign == "{":
                if len(self.open) >= 200:
                    self.i = i + 1
                    self.stop_here("too many nested parentheses")
                    continue
                self.open.append((sign, self.line, i - self.base))
            elif sign == ")" or sign == "]" or sign == "}":
                self.i = i + 1
                if not self.open or field is not None and len(self.open) <= field:
                    if field is not None:
                        self.stop_here("f-string: unmatched '" + sign + "'")
                    else:
                        self.stop_here("unmatched '" + sign + "'")
                    continue
                first, line, _ = self.open.pop()
                if _CLOSES[first] != sign:
                    text = "closing parenthesis '" + sign + "' does not match opening parenthesis '" + first + "'"
                    if line != self.line:
                        text += " on line " + str(line)
                    self.stop_here(text)
                    continue
            self.i = i + n
            self.add(sign, sign, i)

    def next_line(self, i):
        # i is the end of this line.
        self.i = i + 1
        self.line += 1
        self.base = i + 1
        if not self.inside:
            self.held = i + 1

    def indent(self):
        """At the start of a line: how far it is moved in, and the tokens that
        come from that. Lines with nothing or only a comment do not count."""
        cs = self.cs
        while True:
            i = self.i
            col = 0
            # The same with tabs that are one place wide: if the two ways to
            # count disagree about a line, it is not clear what it belongs to.
            other = 0
            c = cs[i]
            while c == " " or c == "\t" or c == "\f":
                if c == " ":
                    col += 1
                    other += 1
                elif c == "\t":
                    col = (col // 8 + 1) * 8
                    other += 1
                else:
                    col = other = 0
                i += 1
                c = cs[i]
            is_comment = c == "#"
            if is_comment:
                while i < self.size and cs[i] != "\n":
                    i += 1
                c = cs[i]
            if i >= self.size:
                self.i = i
                if col > self.marks[-1] and not is_comment:
                    self.found.append(_Token("indent", "", self.line, 0, self.line, col))
                return True
            if c == "\\" and cs[i + 1] != "\n":
                self.i = i
                return True
            if c != "\n":
                break
            self.next_line(i)
        self.i = i
        if col == self.marks[-1]:
            if other != self.tabs[-1]:
                return self.mixed()
            return True
        if col > self.marks[-1]:
            if other <= self.tabs[-1]:
                return self.mixed()
            if len(self.marks) >= 100:
                self.stop("IndentationError", "too many levels of indentation", self.line, 0, 0, True)
                return False
            self.marks.append(col)
            self.tabs.append(other)
            self.found.append(_Token("indent", "", self.line, 0, self.line, i - self.base))
            return True
        n = len(self.marks)
        while col < self.marks[n - 1]:
            n -= 1
        if col != self.marks[n - 1]:
            size = len(self.lines[self.line - 1])
            self.stop(
                "IndentationError", "unindent does not match any outer indentation level",
                self.line, size, size + 1, True)
            return False
        if other != self.tabs[n - 1]:
            return self.mixed()
        while len(self.marks) > n:
            self.marks.pop()
            self.tabs.pop()
            self.found.append(_Token("dedent", "", self.line, i - self.base - 1, self.line, -1))
        return True

    def mixed(self):
        self.stop("TabError", "inconsistent use of tabs and spaces in indentation", self.line, 0, 0, True)
        return False

    def finish(self, field):
        """The end of the text."""
        if self.open:
            if self.bad is None:
                self.bad = self.never_closed()
            self.found.append(_Token("bad", "", self.line, 0, self.line, 0))
            return
        if self.found and self.found[-1].k not in ("newline", "indent", "dedent"):
            # The last line has no end of line: it is nowhere.
            self.found.append(_Token("newline", "", self.line, -1, self.line, -1))
        elif self.line > 1 and self.size == self.base:
            self.line -= 1
        for _ in range(len(self.marks) - 1):
            self.found.append(_Token("dedent", "", self.line, -1, self.line, -1))
        self.found.append(_Token("end", "", self.line, -1, self.line, -1))

    def never_closed(self):
        sign, line, col = self.open[-1]
        return _Bad(
            "SyntaxError", "'" + sign + "' was never closed", line, col, line, -1,
            "never" if self.inside else "later")

    # Numbers

    def number(self):
        cs = self.cs
        i = start = self.i
        c = cs[i]
        if c == "0" and cs[i + 1] in ("x", "X", "o", "O", "b", "B"):
            digits, name = {
                "x": ("0123456789abcdefABCDEF", "hexadecimal"), "o": ("01234567", "octal"), "b": ("01", "binary"),
            }[cs[i + 1].lower()]
            i += 2
            while True:
                if cs[i] == "_":
                    i += 1
                if cs[i] not in digits:
                    if cs[i] in _DIGITS:
                        self.i = i + 1
                        self.stop_here("invalid digit '" + cs[i] + "' in " + name + " literal")
                    else:
                        self.i = i
                        self.stop_here("invalid " + name + " literal")
                    return
                while cs[i] in digits:
                    i += 1
                if cs[i] != "_":
                    break
            if cs[i] in _DIGITS:
                self.i = i + 1
                self.stop_here("invalid digit '" + cs[i] + "' in " + name + " literal")
                return
            self.i = i
            if self.number_ends(name):
                self.add("num", cs[start:self.i], start)
            return
        has_point = False
        if c != ".":
            i = self.digits(i)
            if i < 0:
                return
        whole = i
        if cs[i] == ".":
            has_point = True
            i += 1
            if cs[i] in _DIGITS:
                i = self.digits(i)
                if i < 0:
                    return
        if cs[i] == "e" or cs[i] == "E":
            j = i + 1
            if cs[j] == "+" or cs[j] == "-":
                j += 1
                if cs[j] not in _DIGITS:
                    self.i = j
                    self.stop_here("invalid decimal literal")
                    return
            if cs[j] in _DIGITS:
                has_point = True
                i = self.digits(j)
                if i < 0:
                    return
        name = "decimal"
        if cs[i] == "j" or cs[i] == "J":
            i += 1
            name = "imaginary"
        elif not has_point and c == "0" and whole > start + 1 and cs[i] != "e" and cs[i] != "E":
            # 007: zeros in front are only for the number 0.
            j = start
            while cs[j] == "0" or cs[j] == "_":
                j += 1
            if j < whole:
                self.i = start + 1
                self.stop(
                    "SyntaxError",
                    "leading zeros in decimal integer literals are not permitted; "
                    "use an 0o prefix for octal integers",
                    self.line, start - self.base, j - self.base)
                return
        self.i = i
        if self.number_ends(name):
            self.add("num", cs[start:self.i], start)

    def digits(self, i):
        # Digits with single _ between them: the place after them, or -1.
        cs = self.cs
        while True:
            while cs[i] in _DIGITS:
                i += 1
            if cs[i] != "_":
                return i
            i += 1
            if cs[i] not in _DIGITS:
                self.i = i
                self.stop_here("invalid decimal literal")
                return -1

    def number_ends(self, name):
        # A number may not run into a name, except for a word like in
        # `1if x else 2`.
        cs = self.cs
        i = self.i
        if cs[i] not in _GOES_ON:
            return True
        is_word = cs.startswith(("if", "in", "is"), i)
        for word in ("and", "else", "for", "not", "or"):
            if cs.startswith(word, i):
                c = cs[i + len(word)]
                is_word = c not in _GOES_ON and c < "\x80"
        if is_word:
            self.notes.append((self.line, "invalid " + name + " literal"))
            return True
        self.stop_here("invalid " + name + " literal")
        return False

    # Texts

    def string(self, i, prefix):
        """A text whose quotes start at character i, after its prefix."""
        cs = self.cs
        size = self.size
        quote = cs[i]
        quotes = 3 if cs[i + 1] == quote and cs[i + 2] == quote else 1
        prefix_ = prefix.lower()
        raw = "r" in prefix_
        if "f" in prefix_:
            self.f_string(i, prefix, quote, quotes, raw)
            return
        start = self.i
        line = self.line
        col = start - self.base
        i += quotes
        first = i
        end = quote * quotes
        has_escaped = False
        while True:
            c = cs[i]
            if i >= size or c == "\n" and quotes == 1:
                if self.inside and self.inside[-1] == end:
                    # These quotes were meant to end the f-string around it.
                    self.stop("SyntaxError", "f-string: expecting '}'", line, col, col)
                else:
                    more = "; perhaps you escaped the end quote?" if has_escaped and quotes == 1 else ""
                    self.never_ends("", quotes, line, col, more)
                return
            if c == quote and (quotes == 1 or cs.startswith(end, i)):
                break
            if c == "\\":
                i += 1
                if i >= size:
                    continue
                c = cs[i]
                if c == quote:
                    has_escaped = True
            if c == "\n":
                self.line += 1
                self.base = i + 1
            i += 1
        t = _Token(
            "bytes" if "b" in prefix_ else "str", cs[first:i], line, col, self.line, i + quotes - self.base,
            len(self.open))
        t.raw = raw
        t.quotes = prefix
        self.found.append(t)
        self.i = i + quotes

    def never_ends(self, kind, quotes, line, col, more=""):
        last = len(self.lines)
        if last > 1 and self.lines[-1] == "":
            last -= 1
        text = "unterminated "
        if quotes == 3:
            text += "triple-quoted "
        elif self.line < last:
            last = self.line
        self.stop(
            "SyntaxError", text + kind + "string literal (detected at line " + str(last) + ")" + more,
            line, col, col)

    def f_string(self, i, prefix, quote, quotes, raw):
        start = self.i
        line = self.line
        col = start - self.base
        self.i = i + quotes
        self.add("fstart", prefix, start)
        self.inside.append(quote * quotes)
        self.f_text(quote * quotes, raw, line, col, False)
        self.inside.pop()
        if self.bad is None:
            start = self.i
            self.i += quotes
            self.add("fend", "", start)

    def f_text(self, end, raw, line, col, is_spec):
        """The text of an f-string and the parts in { }, up to its end; or,
        for what comes after the : in one of these parts, up to the }."""
        cs = self.cs
        size = self.size
        first = self.line
        first_col = self.i - self.base
        out = ""
        # The start of what is not in `out` yet.
        start = self.i
        # For Python what comes after a part in { } is not in the { } any more.
        is_first = is_spec
        while True:
            i = self.i
            c = cs[i]
            if i >= size or c == "\n" and len(end) == 1:
                if is_first and len(end) == 1 and i < size:
                    self.stop(
                        "SyntaxError",
                        "f-string: newlines are not allowed in format specifiers for single quoted f-strings",
                        self.line, i - self.base, i - self.base)
                else:
                    self.never_ends("f-", len(end), line, col)
                return
            if c == end[0] and cs.startswith(end, i):
                break
            if c == "\\":
                # The sign after \ belongs to it, but not { and }.
                after = cs[i + 1]
                if not raw and after == "N" and cs[i + 2] == "{":
                    while i < size and cs[i] not in ("}", "\n", end[0]):
                        i += 1
                    if cs[i] == "}":
                        i += 1
                    self.i = i
                    continue
                if after != "{" and after != "}":
                    i += 1
                if cs[i] == "\n":
                    self.line += 1
                    self.base = i + 1
                self.i = i + 1
                continue
            if c == "\n":
                self.next_line(i)
                continue
            if (c == "{" and not is_first or c == "}" and not is_spec) and cs[i + 1] == c:
                # {{ is a {.
                out += cs[start:i + 1]
                self.i = start = i + 2
                continue
            if c == "}":
                if is_spec:
                    break
                self.i = i + 1
                self.stop_here("f-string: single '}' is not allowed")
                return
            self.i = i + 1
            if c != "{":
                continue
            # A part in { }.
            out += cs[start:i]
            if out:
                self.i = i
                self.f_part(out, first, first_col, raw)
                self.i = i + 1
            self.open.append(("{", self.line, i - self.base))
            self.add("{", "{", i)
            self.lex(len(self.open))
            while self.bad is None and self.found[-1].k == "!":
                # What comes next is a name, and then : or }.
                self.lex(len(self.open))
            if self.bad is not None:
                return
            if self.found[-1].k == ":":
                self.f_text(end, raw, line, col, True)
                if self.bad is not None:
                    return
                if cs[self.i] == "}":
                    self.i += 1
                    self.open.pop()
                    self.add("}", "}", self.i - 1)
            first = self.line
            first_col = self.i - self.base
            out = ""
            start = self.i
            is_first = False
        out += cs[start:self.i]
        if out:
            self.f_part(out, first, first_col, raw)

    def f_part(self, text, line, col, raw):
        t = _Token("ftext", text, line, col, self.line, self.i - self.base)
        t.raw = raw
        self.found.append(t)


# How tightly the operators with two sides hold, and their nodes.
_LEVELS = {
    "|": 1, "^": 2, "&": 3, "<<": 4, ">>": 4, "+": 5, "-": 5, "*": 6, "/": 6, "//": 6, "%": 6, "@": 6,
}
_OPERATORS = {
    "|": BitOr, "^": BitXor, "&": BitAnd, "<<": LShift, ">>": RShift, "+": Add, "-": Sub, "*": Mult,
    "/": Div, "//": FloorDiv, "%": Mod, "@": MatMult, "**": Pow,
}
_UNARY = {"-": USub, "+": UAdd, "~": Invert}
_COMPARE = {
    "==": Eq, "!=": NotEq, "<": Lt, ">": Gt, "<=": LtE, ">=": GtE, "in": In, "is": Is, "not in": NotIn,
    "is not": IsNot,
}
_COMPARES = frozenset(["==", "!=", "<", ">", "<=", ">=", "in", "is", "not"])
_CONSTANTS = {"None": None, "True": True, "False": False, "...": ...}
_EXPRESSION = frozenset([
    "name", "num", "str", "bytes", "fstart", "(", "[", "{", "-", "+", "~", "not", "lambda", "await", "None",
    "True", "False", "...",
])
# Words that are only special in some places.
_SOFT = frozenset(["match", "case", "type", "_"])
_STATEMENTS = frozenset((
    "@ as assert async break class continue def del elif else except finally for from global if "
    "import nonlocal pass raise return try while with"
).split())
_OPERATORS_WITH = frozenset("+= -= *= /= %= &= |= ^= // @= <<= >>= **= //=".split())

# What a kind of expression is called in messages.
_NAMES = {
    Attribute: "attribute", Subscript: "subscript", Starred: "starred", Name: "name", List: "list",
    Tuple: "tuple", Lambda: "lambda", Call: "function call", BoolOp: "expression", BinOp: "expression",
    UnaryOp: "expression", GeneratorExp: "generator expression", Yield: "yield expression",
    YieldFrom: "yield expression", Await: "await expression", ListComp: "list comprehension",
    SetComp: "set comprehension", DictComp: "dict comprehension", Dict: "dict literal", Set: "set display",
    JoinedStr: "f-string expression", FormattedValue: "f-string expression", Compare: "comparison",
    IfExp: "conditional expression", NamedExpr: "named expression",
}


def _name_of(e):
    if type(e) is Constant:
        v = e.value
        if v is ...:
            return "ellipsis"
        if v is None or v is True or v is False:
            return repr(v)
        return "literal"
    return _NAMES[type(e)]


def _is_place(e):
    # Whether a value can be put there: into a name, a part of something, or
    # several of these.
    if type(e) is List or type(e) is Tuple:
        return all([_is_place(x) for x in e.elts])
    if type(e) is Starred:
        return _is_place(e.value)
    return type(e) in (Name, Attribute, Subscript)


def _bad_target(e, in_for):
    """The part of what gets a value that cannot, or None."""
    k = type(e)
    if k is List or k is Tuple:
        for x in e.elts:
            bad = _bad_target(x, in_for)
            if bad is not None:
                return bad
        return None
    if k is Starred:
        return _bad_target(e.value, in_for)
    if k is Compare and in_for:
        if type(e.ops[0]) is In:
            return _bad_target(e.left, in_for)
        return None
    if k is Name or k is Attribute or k is Subscript:
        return None
    return e


def _stored(e):
    """Says that a name or place gets a value here."""
    e.ctx = Store()
    if type(e) is Tuple or type(e) is List:
        for x in e.elts:
            _stored(x)
    elif type(e) is Starred:
        _stored(e.value)
    return e


class _Parser:
    """A rule that does not fit sets `failed` to 1, and then the token is one
    that fits nowhere: so every rule comes to its end. When the text does not
    fit the grammar, it is read again (`again`), and now the rules look for
    the usual mistakes: this is the order in which Python itself looks for
    them. One that is found sets `failed` to 2."""

    def __init__(self, tokens):
        self.x = tokens
        self.toks = tokens.found
        self.toks.append(_STOP)
        self.n = len(self.toks) - 1
        self.failed = 0
        self.error = None
        self.again = False
        self.second = False
        self.memo = {}
        # The last token that was read.
        self.most = 0
        self.plain = tokens.text.isascii()
        self.go(0)

    # Moving on

    def go(self, at):
        if self.failed < 2:
            self.at = at
            self.t = self.toks[at]

    def advance(self):
        if self.at == self.n:
            return
        self.at += 1
        self.t = self.toks[self.at]
        if self.at > self.most:
            self.most = self.at
        if self.second and self.t.k == "bad" and self.failed == 0:
            # Python reads a token when it needs one, and stops here.
            self.stop(self.x.bad)

    def stop(self, bad):
        self.go(self.n)
        self.failed = 2
        self.error = bad

    def next_kind(self):
        if self.at + 1 > self.n:
            return "stop"
        return self.toks[self.at + 1].k

    def last(self):
        """The last token of what was just read. The ends of lines and blocks
        do not count."""
        i = self.at - 1
        while i > 0 and self.toks[i].k in ("newline", "dedent", "indent", "end"):
            i -= 1
        return self.toks[i if i > 0 else 0]

    def miss(self):
        """This token does not fit."""
        if self.failed == 0:
            self.failed = 1
            self.go(self.n)
        return _BAD

    def found(self, a, z, text):
        """A mistake was found, from the token or node a to z."""
        if self.failed == 0:
            line, col = self.start_of(a)
            end_line, end_col = self.end_of(z)
            self.stop(_Bad("SyntaxError", text, line, col, end_line, end_col))
        return _BAD

    def found_there(self, text):
        """The same at the last token that was seen."""
        t = self.toks[self.most]
        return self.found(t, t, text)

    def found_from(self, a, text):
        """The same from the token a to where the reader is."""
        t = self.toks[self.most]
        if self.failed == 0:
            line, col = self.start_of(a)
            self.stop(_Bad("SyntaxError", text, line, col, t.end_line, t.end_col - 1))
        return _BAD

    def need(self, k):
        if self.t.k == k:
            self.advance()
            return True
        self.miss()
        return False

    def accept(self, k):
        if self.t.k == k:
            self.advance()
            return True
        return False

    def attempt(self, rule):
        """Tries a rule: what it returns, or None when it does not fit; then
        this is where it was before."""
        at = self.at
        r = rule()
        if self.failed == 1:
            self.failed = 0
            self.go(at)
            return None
        return r

    def plainly(self, rule):
        """Tries a rule without looking for mistakes in it."""
        was = self.again
        self.again = False
        r = self.attempt(rule)
        self.again = was
        return r

    def partly(self, rule):
        """Tries a rule, and when a part at its end does not fit, what is
        before it counts."""
        was = self.second, self.again
        self.second = True
        self.again = False
        r = self.attempt(rule)
        self.second, self.again = was
        return r

    def back(self, at):
        """When it is read again, a part that does not fit is left out, and
        what is before it counts: whether that is so for the part from `at`
        on. Then this is there again."""
        if self.failed == 1 and self.second:
            self.failed = 0
            self.go(at)
            return True
        return False

    def remembered(self, name, rule):
        """The rule at this place, from memory if it was read here before:
        also when that was without looking for mistakes, as Python does it."""
        key = (name, self.at)
        known = self.memo.get(key)
        if known is not None:
            if known[2]:
                return self.miss()
            self.go(known[1])
            return known[0]
        r = rule()
        if self.failed < 2:
            self.memo[key] = (r, self.at, self.failed == 1)
        return r

    # Places

    def byte(self, line, col):
        # Columns of nodes are counted in bytes.
        if self.plain or col <= 0:
            return col
        return len(self.x.lines[line - 1][:col].encode("utf-8", "surrogatepass"))

    def character(self, line, col):
        if self.plain or col <= 0:
            return col
        return len(self.x.lines[line - 1].encode("utf-8", "surrogatepass")[:col].decode("utf-8", "surrogatepass"))

    def start_of(self, a):
        if type(a) is _Token:
            return a.line, a.col
        return a.lineno, self.character(a.lineno, a.col_offset)

    def end_of(self, z):
        if type(z) is _Token:
            return z.end_line, z.end_col
        return z.end_lineno, self.character(z.end_lineno, z.end_col_offset)

    def made(self, e, a, z=None):
        """Says where the node e is: from the token a to the token z, or to
        the last one."""
        if z is None:
            z = self.last()
        e.lineno = a.line
        e.end_lineno = z.end_line
        if self.plain:
            e.col_offset = a.col
            e.end_col_offset = z.end_col
        else:
            e.col_offset = self.byte(a.line, a.col)
            e.end_col_offset = self.byte(z.end_line, z.end_col)
        return e

    # What the whole is

    def expression_input(self):
        """All of the text is one expression."""
        body = self.expressions()
        while self.t.k == "newline":
            self.advance()
        self.need("end")
        return Expression(body)

    def program_input(self):
        """Statements that are expressions."""
        body = []
        while self.t.k != "end" and self.failed == 0:
            if self.t.k == "newline":
                self.advance()
                continue
            a = self.t
            if a.k in _STATEMENTS:
                self.no_statement(a.k)
            e = self.yield_expression() if a.k == "yield" else self.star_expressions()
            if self.failed > 0:
                break
            if self.t.k == ":" or self.t.k == "=" or self.t.k in _OPERATORS_WITH:
                self.no_statement(self.t.k)
            body.append(self.made(Expr(e), a))
            if self.accept(";"):
                self.accept("newline")
            else:
                self.need("newline")
        return body

    def no_statement(self, what):
        raise NotImplementedError(
            "Osumium reads only expressions while a program runs, not statements yet: " + repr(what))

    def explain(self, rule):
        """Finds out what is wrong with what does not fit."""
        bad = self.x.bad
        far = self.most
        if self.failed == 1 and self.toks[far].k != "bad":
            self.failed = 0
            self.again = True
            self.second = True
            self.memo = {}
            self.go(0)
            rule()
        if self.error is bad and bad is not None:
            return bad
        t = self.toks[far]
        if self.failed != 2 and self.toks[self.most].k != "bad":
            if t.k == "indent":
                return _Bad("IndentationError", "unexpected indent", t.line, t.end_col - 1, t.line, -2)
            if t.k == "dedent":
                return _Bad("IndentationError", "unexpected unindent", t.line, t.col, t.line, -2)
        # What is wrong with the tokens comes first: if it is weak, only when
        # it was reached, and a bracket that is open to the end only when it
        # is on a line before this one.
        if bad is not None:
            t2 = self.toks[self.most]
            if t2.k == "bad" or bad.wins == "always":
                return bad
            if bad.wins == "weak" and self.x.open:
                bad = self.x.never_closed()
            if bad.wins == "later" and t2.line > bad.line:
                # Not when Python has already seen the end.
                x = self.x
                if t2.end_line < len(x.lines) or t2.end_col < len(x.lines[-1]):
                    return bad
        if self.failed == 2:
            return self.error
        return _Bad("SyntaxError", "invalid syntax", t.line, t.col, t.end_line, t.end_col)

    # Expressions

    def several(self, item, may_star):
        """Several with commas between them are a tuple."""
        a = self.t
        e = item()
        if self.t.k != ",":
            return e
        items = [e]
        while self.accept(","):
            if self.t.k not in _EXPRESSION and not (may_star and self.t.k == "*"):
                break
            at = self.at
            e = item()
            if self.back(at):
                break
            items.append(e)
        return self.made(Tuple(items, Load()), a)

    def starred(self, rule):
        """*e, or what the rule reads."""
        a = self.t
        if a.k == "*":
            self.advance()
            e = self.bits_or()
            return self.made(Starred(e, Load()), a)
        return rule()

    def star_expressions(self):
        return self.several(self.star_expression, True)

    def star_expression(self):
        return self.starred(self.expression)

    def expressions(self):
        return self.several(self.expression, False)

    def target_list(self):
        # Things with commas between them, each without `in` and the like.
        return self.several(self.star_target, True)

    def star_target(self):
        return self.starred(self.bits_or)

    def star_named_expression(self):
        return self.starred(self.named_expression)

    def expression(self):
        if self.again:
            return self.remembered("e", self.expression_again)
        if self.second:
            return self.remembered("e", self.simple_expression)
        return self.simple_expression()

    def expression_again(self):
        at = self.at
        t = self.t
        after = self.next_kind()
        if not (t.k == "name" and (after == "str" or after == "bytes" or t.v in _SOFT)):
            e = self.attempt(self.disjunction)
            if self.failed > 0:
                return e
            if e is not None and self.t.k in _EXPRESSION:
                b = self.plainly(self.simple_expression)
                is_old = type(e) is Name and (e.id == "print" or e.id == "exec")
                if b is not None and not is_old and self.last().level > 0:
                    return self.found(e, b, "invalid syntax. Perhaps you forgot a comma?")
            self.go(at)
        e = self.attempt(self.disjunction)
        if self.failed > 0:
            return e
        if e is not None and self.accept("if"):
            c = self.attempt(self.disjunction)
            if self.failed > 0:
                return c
            if c is not None and self.t.k != "else" and self.t.k != ":":
                return self.found(e, c, "expected 'else' after 'if' expression")
        self.go(at)
        if t.k == "name" and after != "(":
            self.advance()
            e = None
            if self.t.k in _EXPRESSION or self.t.k == "*":
                e = self.attempt(self.star_expressions)
            if self.failed > 0:
                return e
            if e is not None and (t.v == "print" or t.v == "exec"):
                return self.found(
                    t, e, "Missing parentheses in call to '" + t.v + "'. Did you mean " + t.v + "(...)?")
            self.go(at)
        return self.simple_expression()

    def simple_expression(self):
        a = self.t
        if a.k == "lambda":
            return self.lambda_()
        e = self.disjunction()
        if self.t.k != "if":
            return e
        at = self.at
        self.advance()
        c = self.disjunction()
        self.need("else")
        no = self.expression()
        if self.back(at):
            return e
        return self.made(IfExp(c, e, no), a)

    def lambda_(self):
        a = self.t
        self.advance()
        params = self.parameters(":")
        if self.again and self.t.k == ":" and self.next_kind() == "ftext":
            return self.found(a, self.t, "f-string: lambda expressions are not allowed without parentheses")
        self.need(":")
        body = self.expression()
        return self.made(Lambda(params, body), a)

    def named_expression(self):
        """x := e, or an expression."""
        a = self.t
        if a.k == "name" and self.next_kind() == ":=":
            l = self.made(Name(a.v, Store()), a, a)
            self.advance()
            self.advance()
            e = self.expression()
            return self.made(NamedExpr(l, e), a)
        if self.again:
            at = self.at
            e = self.attempt(self.expression)
            if self.failed > 0:
                return e
            if e is not None and self.accept(":="):
                if self.attempt(self.expression) is not None and self.failed == 0:
                    return self.found(e, e, "cannot use assignment expressions with " + _name_of(e))
                if self.failed > 0:
                    return e
            self.go(at)
            if self.starts_fixed():
                return self.expression()
            e = self.attempt(self.bits_or)
            if self.failed > 0:
                return e
            if e is not None and self.t.k == "=":
                self.advance()
                b = self.attempt(self.bits_or)
                if self.failed > 0:
                    return e
                if b is not None and self.t.k != "=" and self.t.k != ":=":
                    if type(e) is Name and a.k == "name":
                        return self.found(
                            a, b, "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")
                    return self.found(
                        e, e, "cannot assign to " + _name_of(e) + " here. Maybe you meant '==' instead of '='?")
            self.go(at)
        e = self.expression()
        if self.t.k == ":=":
            return self.miss()
        return e

    def starts_fixed(self):
        """Whether a list, a tuple, a generator, True, False or None starts
        here."""
        a = self.t
        if a.k == "None" or a.k == "True" or a.k == "False":
            return True
        if a.k != "(" and a.k != "[":
            return False
        at = self.at
        e = self.attempt(self.atom)
        if self.failed > 0:
            return True
        self.go(at)
        return type(e) in (List, Tuple, GeneratorExp) and self.start_of(e) == self.start_of(a)

    def disjunction(self):
        if self.second:
            return self.remembered("d", self.any_of)
        return self.any_of()

    def any_of(self):
        return self.chain("or", Or, self.all_of)

    def all_of(self):
        return self.chain("and", And, self.inversion)

    def chain(self, word, op, rule):
        a = self.t
        e = rule()
        if self.t.k != word:
            return e
        items = [e]
        while self.t.k == word:
            at = self.at
            self.advance()
            r = rule()
            if self.back(at):
                break
            items.append(r)
        if len(items) == 1:
            return e
        return self.made(BoolOp(op(), items), a)

    def inversion(self):
        a = self.t
        if a.k == "not":
            self.advance()
            e = self.inversion()
            return self.made(UnaryOp(Not(), e), a)
        return self.comparison()

    def comparison(self):
        a = self.t
        e = self.bits_or()
        if self.t.k not in _COMPARES:
            return e
        ops = []
        items = []
        while self.t.k in _COMPARES:
            at = self.at
            k = self.t.k
            if k == "not":
                if self.next_kind() != "in":
                    if self.at >= self.most and self.failed == 0:
                        self.most = self.at + 1
                    break
                self.advance()
                k = "not in"
            elif k == "is" and self.next_kind() == "not":
                self.advance()
                k = "is not"
            elif k == "<" and self.again:
                t = self.toks[self.at + 1]
                if t.k == ">" and t.line == self.t.line and t.col == self.t.end_col:
                    return self.found(self.t, t, "invalid syntax.  Maybe you meant '!=' instead of '<>'?")
            self.advance()
            r = self.bits_or()
            if self.back(at):
                break
            ops.append(_COMPARE[k]())
            items.append(r)
        if not ops:
            return e
        return self.made(Compare(e, ops, items), a)

    def bits_or(self):
        if self.second:
            return self.remembered("b", self.binary)
        return self.binary()

    def binary(self, level=1):
        """Operators with two sides that hold at least as tightly as `level`."""
        a = self.t
        e = self.factor()
        while True:
            sign = self.t
            here = _LEVELS.get(sign.k, 0)
            if here < level:
                return e
            at = self.at
            self.advance()
            if self.again:
                self.double_sign(sign)
            r = self.binary(here + 1)
            if self.back(at):
                return e
            e = self.made(BinOp(e, _OPERATORS[sign.k](), r), a)

    def double_sign(self, sign):
        # A not after an operator, as in 1 + not x.
        if self.t.k == "not" and sign.k in ("+", "-", "*", "/", "%", "//", "@"):
            t = self.t
            at = self.at
            e = self.attempt(self.inversion)
            if self.failed == 0:
                if e is not None:
                    self.found(t, e, "'not' after an operator must be parenthesized")
                else:
                    self.go(at)

    def factor(self, after_sign=False):
        a = self.t
        if a.k in _UNARY:
            self.advance()
            if self.again and self.t.k == "not" and not after_sign:
                t = self.t
                self.advance()
                e = self.factor()
                return self.found(t, e, "'not' after an operator must be parenthesized")
            e = self.factor(True)
            return self.made(UnaryOp(_UNARY[a.k](), e), a)
        e = self.awaited()
        if self.t.k != "**":
            return e
        at = self.at
        self.advance()
        r = self.factor()
        if self.back(at):
            return e
        return self.made(BinOp(e, Pow(), r), a)

    def awaited(self):
        a = self.t
        if a.k == "await":
            self.advance()
            e = self.primary()
            return self.made(Await(e), a)
        return self.primary()

    def primary(self):
        if self.second:
            return self.remembered("p", self.primary_of)
        return self.primary_of()

    def after_value(self):
        # Python tries after each value whether what stands there in brackets
        # is a comprehension, and sees the mistakes in it.
        at = self.at
        self.advance()
        self.look_at_star("")
        e = self.attempt(self.star_named_expression)
        if e is not None and self.failed == 0:
            self.attempt(lambda: self.more_items(e, "]"))
        if self.failed == 0:
            self.go(at)

    def primary_of(self):
        a = self.t
        e = self.atom()
        while True:
            k = self.t.k
            at = self.at
            if self.again and (k == "[" or k == "{") and self.failed == 0:
                self.after_value()
                if self.failed > 0:
                    return e
            if k == ".":
                self.advance()
                name = self.t
                if name.k != "name":
                    self.miss()
                    self.back(at)
                    return e
                self.advance()
                e = self.made(Attribute(e, name.v, Load()), a, name)
            elif k == "(":
                open_ = self.t
                self.advance()
                args, kws, is_bare = self.arguments()
                if not self.need(")"):
                    self.back(at)
                    return e
                if is_bare:
                    # f(x for x in y): the brackets belong to both.
                    self.made(args[0], open_)
                e = self.made(Call(e, args, kws), a)
            elif k == "[":
                self.advance()
                i = self.subscript()
                if not self.need("]"):
                    self.back(at)
                    return e
                e = self.made(Subscript(e, i, Load()), a)
            else:
                return e

    def subscript(self):
        a = self.t
        e = self.slice_or_star()
        if self.t.k != ",":
            if type(e) is Starred:
                return self.made(Tuple([e], Load()), a)
            return e
        items = [e]
        while self.accept(","):
            if self.t.k == "]":
                break
            items.append(self.slice_or_star())
        return self.made(Tuple(items, Load()), a)

    def slice_or_star(self):
        a = self.t
        if a.k == "*":
            self.advance()
            e = self.expression()
            if self.again and self.failed == 1:
                self.failed = 0
                return self.found_there("Invalid star expression")
            return self.made(Starred(e, Load()), a)
        lo = hi = step = None
        if a.k != ":":
            is_named = a.k == "name" and self.next_kind() == ":="
            lo = self.named_expression()
            if self.t.k != ":" or is_named:
                return lo
        if not self.need(":"):
            return self.miss()
        if self.t.k not in (":", ",", "]"):
            hi = self.expression()
        if self.accept(":"):
            if self.t.k != "," and self.t.k != "]":
                step = self.expression()
        return self.made(Slice(lo, hi, step), a)

    def arguments(self, later=False):
        """What is between ( and ) of a call: the arguments, those with names,
        and whether the only one is a generator without brackets. `later`: only
        what comes after an argument that is in the wrong place."""
        args = []
        kws = []
        is_bare = False
        start = self.at
        while self.t.k != ")" and self.failed == 0:
            a = self.t
            if a.k == "*":
                args.append(self.star_argument(a, kws, later))
            elif a.k == "**":
                self.advance()
                e = self.expression()
                self.no_value_for(a, "keyword argument unpacking")
                kws.append(self.made(keyword(None, e), a))
            elif a.k == "name" and self.next_kind() == "=":
                self.advance()
                sign = self.t
                self.advance()
                if self.again and not later and (self.t.k == "," or self.t.k == ")"):
                    self.found(a, sign, "expected argument value expression")
                e = self.expression()
                if self.again and not later and self.t.k == "for" and self.failed == 0:
                    if self.attempt(self.comprehension) is not None and self.failed == 0:
                        self.found(a, sign, "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")
                kws.append(self.made(keyword(a.v, e), a))
            else:
                if kws and not self.again:
                    # Only a name with = may come here.
                    if a.k == "name":
                        self.advance()
                    self.miss()
                    break
                is_named = a.k == "name" and self.next_kind() == ":="
                e = self.argument()
                if self.failed > 0:
                    break
                if is_named and self.t.k == "=":
                    self.miss()
                    break
                if self.again and self.t.k == "=":
                    if a.k == "True" or a.k == "False" or a.k == "None":
                        if self.at == start + 1 or self.toks[self.at - 1].k == a.k:
                            self.found(a, self.t, "cannot assign to " + a.k)
                    self.found(e, self.t, 'expression cannot contain assignment, perhaps you meant "=="?')
                if self.t.k == "async" and self.next_kind() != "for":
                    # Python looks at what follows only when a generator can
                    # be here.
                    if self.at == self.most and (self.again or not args and not kws):
                        self.most += 1
                elif (self.t.k == "for" or self.t.k == "async") and not later:
                    if (args or kws) and not self.again:
                        self.miss()
                        break
                    fors = self.comprehension()
                    if self.failed > 0:
                        break
                    if args or kws or self.t.k == ",":
                        if self.again:
                            f = fors[-1]
                            z = f.ifs[-1] if f.ifs else f.iter
                            if not args and not kws:
                                # Python looks at the other arguments first.
                                self.advance()
                                self.arguments(True)
                                if self.failed == 1:
                                    self.failed = 0
                            self.found(e, z, "Generator expression must be parenthesized")
                        self.miss()
                        break
                    e = self.made(GeneratorExp(e, fors), a)
                    is_bare = True
                if kws:
                    self.after_keywords(kws, later)
                args.append(e)
            if not self.accept(","):
                break
        if self.again and not later and self.t.k == "for":
            # As in f(a, b, **c for d in e): Python shows the last of a and b.
            fors = self.attempt(self.comprehension)
            if fors is not None and self.failed == 0 and len(args) > 1:
                f = fors[-1]
                self.found(
                    args[-1], f.ifs[-1] if f.ifs else f.iter,
                    "Generator expression must be parenthesized")
        return args, kws, is_bare

    def star_argument(self, a, kws, later):
        self.advance()
        if self.again:
            e = self.attempt(self.expression)
        else:
            e = self.partly(self.expression)
        if e is None and self.failed == 0:
            self.found_there("Invalid star expression")
        self.no_value_for(a, "iterable argument unpacking")
        for x in kws:
            if x.arg is None:
                if self.again and not later and self.failed == 0:
                    i = self.at
                    while self.toks[i].line > a.line or self.toks[i].line == a.line and self.toks[i].col >= a.col:
                        i -= 1
                    while self.accept(",") and self.accept("*"):
                        self.attempt(self.expression)
                    self.found_from(
                        self.toks[i], "iterable argument unpacking follows keyword argument unpacking")
                elif self.failed == 0:
                    self.miss()
        return self.made(Starred(e, Load()), a)

    def no_value_for(self, a, what):
        if self.again and self.t.k == "=" and self.failed == 0:
            self.advance()
            b = self.attempt(self.expression)
            if self.failed == 0 and b is not None:
                self.found(a, b, "cannot assign to " + what)
            self.miss()

    def after_keywords(self, kws, later):
        # An argument without a name after those with names.
        if self.again and not later:
            text = "positional argument follows keyword argument"
            for x in kws:
                if x.arg is None:
                    text += " unpacking"
                    break
            # The place is after the arguments that follow.
            if self.accept(","):
                self.arguments(True)
                if self.failed == 1:
                    self.failed = 0
            self.found_there(text)
        self.go(self.at - 1)
        self.miss()

    def argument(self):
        """An argument without a name: x := 1 is one, x = 1 is not."""
        if self.t.k == "name" and self.next_kind() == ":=":
            return self.named_expression()
        e = self.expression()
        if self.t.k == ":=":
            return self.miss()
        return e

    def comprehension(self):
        """for … in … if …, one or more."""
        fors = []
        if self.t.k == "async" and self.next_kind() != "for":
            self.advance()
            self.miss()
            return fors
        while self.t.k == "for" or self.t.k == "async" and self.next_kind() == "for":
            wait = self.accept("async")
            self.advance()
            at = self.at
            target = self.attempt(self.target_list) if self.again else self.partly(self.target_list)
            if self.failed == 0:
                if target is None and not self.again:
                    self.go(at)
                    target = self.target_list()
                elif target is not None and self.t.k != "in" and self.toks[at].k != "*":
                    self.found_there("'in' expected after for-loop variables")
            if self.failed == 0 and (target is None or not _is_place(target)):
                if self.again:
                    self.go(at)
                    e = self.attempt(self.star_expressions)
                    if self.failed == 0 and e is not None:
                        bad = _bad_target(e, True)
                        if bad is not None:
                            self.found(bad, bad, "cannot assign to " + _name_of(bad))
                self.miss()
            self.need("in")
            iter_ = self.disjunction()
            ifs = []
            while self.accept("if"):
                ifs.append(self.disjunction())
            if self.failed > 0:
                break
            fors.append(comprehension(_stored(target), iter_, ifs, int(wait)))
        return fors

    def is_second_star(self, in_lambda, close):
        """Whether a parameter without a value, or a comma, comes after this
        *."""
        at = self.at
        self.advance()
        fits = self.t.k == ","
        if self.t.k == "name":
            self.attempt(lambda: self.parameter(in_lambda))
            fits = self.t.k == "," or self.t.k == close
        self.go(at)
        return fits and self.failed == 0

    def parameters(self, close):
        """The parameters of a lambda, or of a function up to )."""
        in_lambda = close == ":"
        plain = []
        before = []
        rest = others = None
        named = []
        defaults = []
        named_defaults = []
        star = None
        slash = False
        while self.t.k != close:
            t = self.t
            if t.k == "/":
                if self.again:
                    if not plain and star is None:
                        if self.next_kind() == ",":
                            self.found(t, t, "at least one argument must precede /")
                    elif slash:
                        self.found(t, t, "/ may appear only once")
                    elif star is not None:
                        self.found(t, t, "/ must be ahead of *")
                if not plain or slash or star is not None:
                    self.miss()
                    break
                slash = True
                before = plain
                plain = []
                self.advance()
                if self.again and self.t.k == "*":
                    self.found(self.t, self.t, "expected comma between / and *")
            elif t.k == "*":
                if star is not None:
                    if self.again and self.is_second_star(in_lambda, close):
                        self.found(t, t, "* argument may appear only once")
                    self.miss()
                    break
                star = t
                self.advance()
                if self.t.k == "," or self.t.k == close:
                    k = self.next_kind()
                    if self.t.k == close or k == close or k == "**":
                        if self.again:
                            if in_lambda:
                                self.advance()
                                self.found_there("named arguments must follow bare *")
                            else:
                                self.found(t, t, "named arguments must follow bare *")
                        self.miss()
                        break
                else:
                    rest = self.parameter(in_lambda, True)
                    if self.t.k == "=":
                        if self.again:
                            self.found(self.t, self.t, "var-positional argument cannot have default value")
                        self.miss()
                        break
            elif t.k == "**":
                self.advance()
                others = self.parameter(in_lambda)
                if self.t.k == "=":
                    if self.again:
                        self.found(self.t, self.t, "var-keyword argument cannot have default value")
                    self.miss()
                    break
                self.accept(",")
                if self.t.k != close:
                    if self.again and self.t.k in ("name", "*", "**", "/") and self.toks[self.at - 1].k == ",":
                        t = z = self.t
                        if t.k == "name":
                            z = self.parameter(in_lambda)
                        self.found(t, z, "arguments cannot follow var-keyword argument")
                    self.miss()
                break
            elif t.k == "(" and self.again and not defaults:
                self.old_parameters(t, in_lambda)
                break
            else:
                x = self.parameter(in_lambda)
                e = None
                if self.accept("="):
                    if self.again and (self.t.k == "," or self.t.k == ")"):
                        sign = self.toks[self.at - 1]
                        self.found(sign, sign, "expected default value expression")
                    e = self.expression()
                elif defaults and star is None:
                    if self.again and (self.t.k == "," or self.t.k == close):
                        self.found(t, t, "parameter without a default follows parameter with a default")
                    self.miss()
                    break
                if star is None:
                    plain.append(x)
                    if e is not None:
                        defaults.append(e)
                else:
                    named.append(x)
                    named_defaults.append(e)
            if not self.accept(","):
                break
        return arguments(before, plain, rest, named, named_defaults, others, defaults)

    def old_parameters(self, t, in_lambda):
        # Python 2 had parameters in brackets.
        at = self.at
        self.advance()
        n = 0
        while self.t.k == "name" and self.failed == 0:
            n += 1
            self.parameter(in_lambda)
            if not self.accept(","):
                break
        if n > 0 and self.t.k == ")":
            if in_lambda:
                self.found(t, self.t, "Lambda expression parameters cannot be parenthesized")
            else:
                self.found(t, self.t, "Function parameters cannot be parenthesized")
        self.go(at)
        self.miss()

    def parameter(self, in_lambda, may_star=False):
        a = self.t
        self.need("name")
        ann = None
        if not in_lambda and self.accept(":"):
            ann = self.starred(self.expression) if may_star else self.expression()
        return self.made(arg(a.v, ann), a)

    # The smallest parts

    def atom(self):
        a = self.t
        k = a.k
        if k == "name":
            self.advance()
            return self.made(Name(a.v, Load()), a, a)
        if k == "num":
            self.advance()
            return self.number(a)
        if k == "str" or k == "bytes" or k == "fstart":
            return self.texts()
        if k == "(":
            return self.in_round()
        if k == "[":
            self.advance()
            self.look_at_star("]")
            items = []
            if self.t.k != "]":
                e = self.star_named_expression()
                if self.t.k == "for" or self.t.k == "async":
                    return self.made_of(ListComp, a, e, "]")
                items = self.more_items(e, "]")
            self.need("]")
            return self.made(List(items, Load()), a)
        if k == "{":
            return self.in_curly()
        if k in _CONSTANTS:
            self.advance()
            return self.made(Constant(_CONSTANTS[k]), a, a)
        return self.miss()

    def made_of(self, kind, a, e, close):
        # [e for …] and the like.
        fors = self.comprehension()
        if type(e) is Starred and self.failed == 0:
            return self.found(e, e, "iterable unpacking cannot be used in comprehension")
        self.need(close)
        return self.made(kind(e, fors), a)

    def look_at_star(self, close):
        # A * after a bracket: Python looks whether this is a comprehension.
        if self.again and self.t.k == "*" and self.failed == 0:
            at = self.at
            t = self.t
            self.advance()
            e = self.attempt(self.expression)
            if e is not None and self.failed == 0:
                z = self.last()
                if self.t.k == "for" or self.t.k == "async":
                    if self.attempt(self.comprehension) is not None and self.failed == 0:
                        self.found(t, z, "iterable unpacking cannot be used in comprehension")
                elif close == ")" and self.t.k == ")":
                    self.found(t, z, "cannot use starred expression here")
            elif self.failed == 0:
                self.found_there("Invalid star expression")
            if self.failed == 0:
                self.go(at)

    def more_items(self, first, close):
        """The items of a list, tuple or set after the first one."""
        items = [first]
        while self.t.k == ",":
            comma = self.t
            self.advance()
            if self.t.k == close:
                break
            if self.again and self.t.k == "for" and close != ")":
                if self.attempt(self.comprehension) is not None and self.failed == 0:
                    self.found(first, comma, "did you forget parentheses around the comprehension target?")
            items.append(self.star_named_expression())
            if self.failed > 0:
                break
        if self.again and self.failed == 0 and self.t.k == "for" and close != ")" and len(items) > 1:
            if self.attempt(self.comprehension) is not None and self.failed == 0:
                self.found(first, items[-1], "did you forget parentheses around the comprehension target?")
        return items

    def in_round(self):
        a = self.t
        self.advance()
        if self.t.k == ")":
            self.advance()
            return self.made(Tuple([], Load()), a)
        self.look_at_star(")")
        if self.t.k == "yield":
            e = self.yield_expression()
            self.need(")")
            return e
        if self.again and self.t.k == "**":
            t = self.t
            self.advance()
            e = self.attempt(self.expression)
            if self.failed == 0 and e is not None and self.t.k == ")":
                return self.found(t, t, "cannot use double starred expression here")
            return self.miss()
        e = self.star_named_expression()
        if self.t.k == "for" or self.t.k == "async":
            return self.made_of(GeneratorExp, a, e, ")")
        if self.t.k == ",":
            items = self.more_items(e, ")")
            self.need(")")
            return self.made(Tuple(items, Load()), a)
        if type(e) is Starred:
            if self.again and self.t.k == ")":
                return self.found(e, e, "cannot use starred expression here")
            return self.miss()
        self.need(")")
        return e

    def in_curly(self):
        a = self.t
        self.advance()
        ks = []
        vs = []
        if self.accept("}"):
            return self.made(Dict(ks, vs), a)
        self.look_at_star("}")
        if self.t.k != "**":
            is_named = self.t.k == "name" and self.next_kind() == ":="
            e = self.star_named_expression()
            if self.t.k != ":":
                if self.t.k == "for" or self.t.k == "async":
                    return self.made_of(SetComp, a, e, "}")
                items = self.more_items(e, "}")
                self.need("}")
                return self.made(Set(items), a)
            if type(e) is Starred or is_named:
                return self.miss()
            v = self.dict_value()
            if self.t.k == "for" or self.t.k == "async":
                fors = self.comprehension()
                self.need("}")
                return self.made(DictComp(e, v, fors), a)
            ks.append(e)
            vs.append(v)
            if self.t.k != ",":
                self.need("}")
                return self.made(Dict(ks, vs), a)
            self.advance()
        while self.t.k != "}":
            at = self.at
            t = self.t
            if t.k == "**":
                self.advance()
                ks.append(None)
                vs.append(self.bits_or())
                if self.again and len(ks) == 1 and self.t.k in ("for", "async") and self.failed == 0:
                    if self.attempt(self.comprehension) is not None and self.t.k == "}":
                        return self.found(t, t, "dict unpacking cannot be used in dict comprehension")
                    self.miss()
            else:
                ks.append(self.expression())
                vs.append(self.dict_value())
            if self.failed > 0:
                if self.failed == 1 and len(ks) > 1:
                    return self.bad_pair(at)
                break
            if not self.accept(","):
                break
        self.need("}")
        return self.made(Dict(ks, vs), a)

    def bad_pair(self, at):
        """A pair of a dictionary that is not the first one does not fit:
        Python looks at once for what is missing, and not only when it reads
        again."""
        was = self.again, self.second
        self.again = False
        self.second = True
        self.failed = 0
        self.go(at)
        e = None
        if self.t.k != "**":
            e = self.attempt(self.expression)
        if e is not None:
            if self.t.k != ":":
                if self.failed == 0:
                    line, col = self.end_of(e)
                    self.stop(_Bad(
                        "SyntaxError", "':' expected after dictionary key", line, col - 1, line, -1))
            else:
                self.look_at_value()
        self.again, self.second = was
        return self.miss()

    def dict_value(self):
        if self.t.k == ":":
            self.look_at_value()
        self.need(":")
        return self.expression()

    def look_at_value(self):
        # What is wrong with what comes after the : in a dictionary, if
        # anything is.
        sign = self.t
        k = self.next_kind()
        if k == "}" or k == ",":
            self.found(sign, sign, "expression expected after dictionary key and ':'")
        elif k == "*":
            at = self.at
            self.advance()
            t = self.t
            self.advance()
            if self.attempt(self.bits_or) is not None and self.failed == 0:
                self.found_from(t, "cannot use a starred expression in a dictionary value")
            if self.failed == 0:
                self.go(at)

    def yield_expression(self):
        a = self.t
        self.advance()
        if self.accept("from"):
            e = self.expression()
            return self.made(YieldFrom(e), a)
        e = None
        if self.t.k in _EXPRESSION or self.t.k == "*":
            e = self.star_expressions()
        return self.made(Yield(e), a)

    # Numbers and texts

    def number(self, t):
        text = t.v
        c = text[-1]
        second = text[1:2]
        if second in ("x", "X", "o", "O", "b", "B"):
            v = int(text, 0)
        elif c == "j" or c == "J":
            v = complex(0.0, float(text[:-1]))
        elif text.isdigit():
            v = int(text)
        else:
            text = text.replace("_", "")
            v = int(text) if text.isdigit() else float(text)
        return self.made(Constant(v), t, t)

    def texts(self):
        """One or more texts, one after the other: they are one."""
        a = self.t
        kind = None
        parts = []
        is_f = is_mixed = False
        while self.t.k == "str" or self.t.k == "bytes" or self.t.k == "fstart":
            t = self.t
            this_kind = "bytes" if t.k == "bytes" else "str"
            if kind is not None and kind != this_kind:
                is_mixed = True
            kind = this_kind
            if t.k != "fstart":
                parts.append((t, self.decoded(t, kind == "bytes")))
                self.advance()
            else:
                is_f = True
                self.advance()
                first = len(parts)
                while self.t.k != "fend" and self.failed == 0:
                    if self.t.k == "ftext":
                        parts.append((self.t, None))
                        self.advance()
                    elif self.t.k == "{":
                        self.field(parts)
                    else:
                        self.miss()
                if self.failed > 0:
                    return self.miss()
                # Python looks at the texts when it has seen the end.
                end = self.toks[self.most]
                for i in range(first, len(parts)):
                    x = parts[i]
                    if type(x) is tuple and x[1] is None:
                        parts[i] = (x[0], self.decoded(x[0], False, end))
                self.advance()
        if self.failed > 0:
            return _BAD
        if is_mixed:
            # Python has seen the token after them.
            t = self.t
            self.found(t, t, "cannot mix bytes and nonbytes literals")
            if t.col < 0:
                self.error.col = len(self.x.lines[t.line - 1]) - 1
                self.error.end_col = -2
            return _BAD
        if is_f:
            return self.made(JoinedStr(self.joined(parts)), a)
        if kind == "bytes":
            return self.made(Constant(b"".join([v for _, v in parts])), a)
        # u"…" is told apart from "…".
        return self.made(Constant("".join([v for _, v in parts]), "u" if a.quotes == "u" else None), a)

    def joined(self, parts):
        """Texts next to each other in an f-string are one, and empty ones
        nothing."""
        out = []
        first = last = None
        text = ""
        for x in parts:
            if type(x) is tuple:
                if first is None:
                    first = x[0]
                last = x[0]
                text += x[1]
                continue
            if text:
                out.append(self.made(Constant(text), first, last))
                text = ""
            first = None
            out.append(x)
        if text:
            out.append(self.made(Constant(text), first, last))
        return out

    def field(self, parts):
        """A part of an f-string in { }."""
        a = self.t
        self.advance()
        if self.again and self.t.k in ("=", "!", ":", "}"):
            return self.found(self.t, self.t, "f-string: valid expression required before '" + self.t.k + "'")
        if self.again and not (self.t.k in _EXPRESSION or self.t.k == "*" or self.t.k == "yield"):
            return self.found(self.t, self.t, "f-string: expecting a valid expression after '{'")
        t = self.t
        rule = self.yield_expression if t.k == "yield" else self.star_expressions
        if self.again:
            e = self.attempt(rule)
            if e is None and self.failed == 0:
                self.found(t, t, "f-string: expecting a valid expression after '{'")
        else:
            e = rule()
        if self.failed > 0:
            return None
        debug = None
        if self.t.k == "=":
            self.advance()
            t = self.t
            debug = _Token("debug", self.between(a, t), a.line, a.col + 1, t.line, t.col)
        conversion = -1
        if self.t.k == "!":
            sign = self.t
            self.advance()
            t = self.t
            if t.k != "name":
                if self.again:
                    if t.k == ":" or t.k == "}":
                        return self.found(t, t, "f-string: missing conversion character")
                    return self.found(t, t, "f-string: invalid conversion character")
                return self.miss()
            if sign.end_col != t.col or sign.line != t.line:
                return self.found(
                    sign, t, "f-string: conversion type must come right after the exclamation mark")
            conversion = ord(t.v[0])
            word = t
            self.advance()
        spec = None
        if self.t.k == ":":
            t = self.t
            self.advance()
            inner = []
            while self.t.k == "ftext" or self.t.k == "{":
                if self.t.k == "ftext":
                    inner.append((self.t, self.decoded(self.t, False)))
                    self.advance()
                else:
                    self.field(inner)
            if self.failed == 0:
                spec = self.made(JoinedStr(self.joined(inner)), t)
        if self.t.k != "}":
            if self.again and self.failed == 0:
                if spec is not None:
                    text = "f-string: expecting '}', or format specs"
                elif conversion >= 0:
                    text = "f-string: expecting ':' or '}'"
                elif debug is not None:
                    text = "f-string: expecting '!', or ':', or '}'"
                else:
                    text = "f-string: expecting '=', or '!', or ':', or '}'"
                return self.found(self.t, self.t, text)
            return self.miss()
        if conversion >= 0 and word.v not in ("s", "r", "a"):
            return self.found(
                word, word, "f-string: invalid conversion character '" + word.v + "': expected 's', 'r', or 'a'")
        self.advance()
        if debug is not None:
            parts.append((debug, debug.v))
            if conversion < 0 and spec is None:
                conversion = 114
        parts.append(self.made(FormattedValue(e, conversion, spec), a))
        return None

    def between(self, a, z):
        """The text of the program between two tokens."""
        lines = self.x.lines
        if a.end_line == z.line:
            return lines[z.line - 1][a.end_col:z.col]
        out = [lines[a.end_line - 1][a.end_col:]]
        out.extend(lines[a.end_line:z.line - 1])
        out.append(lines[z.line - 1][:z.col])
        return "\n".join(out)

    def decoded(self, t, is_bytes, place=None):
        """What a text in the program stands for. `place`: where mistakes are
        shown, if not there."""
        text = t.v
        if place is None:
            place = t
        if is_bytes and not text.isascii():
            self.found(t, t, "bytes can only contain ASCII literal characters")
            return b""
        if not t.raw and "\\" in text:
            text = self.unescaped(t, text, is_bytes, place)
        if is_bytes:
            return text.encode("latin-1")
        return text

    def unescaped(self, t, text, is_bytes, place):
        out = []
        n = len(text)
        start = 0
        while True:
            i = text.find("\\", start)
            if i < 0:
                out.append(text[start:])
                return "".join(out)
            out.append(text[start:i])
            first = i
            ch = text[i + 1:i + 2]
            i += 2
            if ch in _ESCAPES:
                out.append(_ESCAPES[ch])
            elif ch in _OCTAL and ch:
                while i < first + 4 and text[i:i + 1] in _OCTAL and i < n:
                    i += 1
                v = int(text[first + 1:i], 8)
                if v > 255:
                    self.x.notes.append((t.line, "invalid octal escape sequence '" + text[first:i] + "'"))
                    if is_bytes:
                        v &= 255
                out.append(chr(v))
            elif ch == "x" or (ch == "u" or ch == "U") and not is_bytes:
                size = {"x": 2, "u": 4, "U": 8}[ch]
                while i < first + 2 + size and i < n and text[i] in "0123456789abcdefABCDEF":
                    i += 1
                if i < first + 2 + size:
                    if is_bytes:
                        self.found(place, place, "(value error) invalid \\x escape at position " + str(first))
                    else:
                        self.cannot_decode(place, text, first, i, "truncated \\" + ch + "X" * size + " escape")
                    return ""
                v = int(text[first + 2:i], 16)
                if v > 0x10FFFF:
                    self.cannot_decode(place, text, first, i, "illegal Unicode character")
                    return ""
                out.append(chr(v))
            elif ch == "N" and not is_bytes:
                end = text.find("}", i)
                if text[i:i + 1] != "{" or end < i + 2:
                    if text[i:i + 1] == "{":
                        i = i + 1 if end >= 0 else n
                    self.cannot_decode(place, text, first, i, "malformed \\N character escape")
                    return ""
                raise NotImplementedError("Osumium does not know characters by their names yet: use \\u and their number")
            else:
                if ch:
                    self.x.notes.append((t.line, "invalid escape sequence '\\" + ch + "'"))
                out.append("\\" + ch)
            start = i

    def cannot_decode(self, t, text, first, end, what):
        # For Python a letter that is not in ASCII is \\U and its number.
        more = 9 * sum([c > "\x7f" for c in text[:first]])
        self.found(
            t, t, "(unicode error) 'unicodeescape' codec can't decode bytes in position "
            + str(first + more) + "-" + str(end - 1 + more) + ": " + what)


_BAD = Constant(None)
_BAD.lineno = _BAD.end_lineno = 1
_BAD.col_offset = _BAD.end_col_offset = 0
_OCTAL = "01234567"
_ESCAPES = {
    "n": "\n", "t": "\t", "r": "\r", "\\": "\\", "'": "'", '"': '"', "a": "\a", "b": "\b", "f": "\f",
    "v": "\v", "\n": "",
}


def _raise(bad, x, filename, line):
    # `line`: up to where Python has read.
    kinds = {"SyntaxError": SyntaxError, "IndentationError": IndentationError, "TabError": TabError}
    lines = x.lines
    text = lines[bad.line - 1] if bad.line > 0 else ""
    if 0 < bad.line < len(lines) and not bad.cut and line <= bad.line:
        text += "\n"
    end = bad.end_col + 1
    if bad.end_line > bad.line > 0:
        # Python counts in the first line, even if the end is in another one.
        end = len(lines[bad.end_line - 1][:bad.end_col].encode("utf-8", "replace")) + 1
        end = len((text + "\0").encode("utf-8", "replace")[:end].decode("utf-8", "replace"))
    raise kinds[bad.kind](bad.text, (filename, bad.line, bad.col + 1, text, bad.end_line, end))


def _read(text, filename, statements):
    # Gives the parser and what it has read.
    if "\0" in text:
        raise SyntaxError("source code string cannot contain null bytes")
    if "\r" in text:
        text = text.replace("\r\n", "\n").replace("\r", "\n")
    x = _Tokens(text)
    p = _Parser(x)
    rule = p.program_input if statements else p.expression_input
    if p.t.k == "end" and not statements:
        n = p.t.line if text else 0
        _raise(_Bad("SyntaxError", "invalid syntax", n, -1, n, -1), x, filename, n)
    tree = rule()
    if p.failed > 0:
        bad = p.explain(rule)
        line = p.toks[p.most].end_line
        if bad is x.bad:
            line = x.line - (x.size == x.base and x.line > 1)
        _raise(bad, x, filename, line)
    return p, tree


def expression(text, filename="<unknown>"):
    """The tree of a text that is one expression."""
    return _read(text, filename, False)[1]


def path_of(name):
    """The name of a file as a text."""
    if isinstance(name, str):
        return name
    if isinstance(name, bytes):
        return name.decode("utf-8", "surrogateescape")
    if hasattr(type(name), "__fspath__"):
        return name.__fspath__()
    raise TypeError("expected str, bytes or os.PathLike object, not " + type(name).__name__)


def text_of(source, filename, problem):
    """The text of a program that can be given as bytes too. `problem` is
    said for anything else."""
    if isinstance(source, str):
        return source
    if not isinstance(source, (bytes, bytearray, memoryview)):
        raise TypeError(problem)
    data = bytes(source)
    name = "utf-8"
    if data.startswith(b"\xef\xbb\xbf"):
        data = data[3:]
    else:
        # One of the first two lines can say it: # coding: latin-1
        for line in data.split(b"\n", 2)[:2]:
            line = line.strip()
            if line and not line.startswith(b"#"):
                break
            at = line.find(b"coding")
            if at >= 0 and line[at + 6:at + 7] in (b":", b"="):
                name = line[at + 7:].decode("latin-1").split()[0].rstrip("-*")
                break
    try:
        return data.decode(name)
    except UnicodeDecodeError as e:
        raise SyntaxError("(unicode error) " + str(e), (filename, 1, 0, None, 1, 0)) from None


def tree_of(source, filename, mode, problem):
    """What ast.parse gives."""
    filename = path_of(filename)
    text = text_of(source, filename, problem)
    if mode == "eval":
        return expression(text, filename)
    from ast import Interactive, Module
    body = _read(text, filename, True)[1]
    if mode == "single":
        return Interactive(body)
    return Module(body, [])
