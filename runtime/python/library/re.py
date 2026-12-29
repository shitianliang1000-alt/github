"""Regular expressions: patterns of texts and bytes.

_Reader reads a pattern into a tree, _Maker makes code from it, and
../modules/regex.lang goes through a text with this code."""

import _regex
from types import GenericAlias, MappingProxyType

__all__ = ["match", "fullmatch", "search", "sub", "subn", "split", "findall",
           "finditer", "compile", "purge", "escape", "error", "Pattern",
           "Match", "A", "I", "L", "M", "S", "X", "U", "ASCII", "IGNORECASE",
           "LOCALE", "MULTILINE", "DOTALL", "VERBOSE", "UNICODE", "NOFLAG",
           "RegexFlag", "PatternError"]


class PatternError(Exception):
    """A pattern that cannot be read: what is wrong, and where."""

    __module__ = "re"

    def __init__(self, msg, pattern=None, pos=None):
        self.msg = msg
        self.pattern = pattern
        self.pos = pos
        self.lineno = self.colno = None
        if pattern is not None and pos is not None:
            msg = f"{msg} at position {pos}"
            newline = "\n" if isinstance(pattern, str) else b"\n"
            self.lineno = pattern.count(newline, 0, pos) + 1
            self.colno = pos - pattern.rfind(newline, 0, pos)
            if newline in pattern:
                msg = f"{msg} (line {self.lineno}, column {self.colno})"
        super().__init__(msg)


error = PatternError

_FLAG_NAMES = ((256, "ASCII"), (2, "IGNORECASE"), (4, "LOCALE"),
               (32, "UNICODE"), (8, "MULTILINE"), (16, "DOTALL"),
               (64, "VERBOSE"), (128, "DEBUG"))


def _shown(flags, names):
    parts = []
    for bit, name in names:
        if flags & bit:
            parts.append("re." + name)
            flags &= ~bit
    if flags:
        parts.append(hex(flags))
    return "|".join(parts)


class RegexFlag(int):
    @property
    def value(self):
        return int(self)

    @property
    def name(self):
        names = [name for bit, name in _FLAG_NAMES if self & bit]
        return "|".join(names) if names else "NOFLAG"

    def __repr__(self):
        return _shown(int(self), _FLAG_NAMES) or "re.NOFLAG"

    __str__ = __repr__

    def __or__(self, other):
        return RegexFlag(int(self) | int(other))

    def __and__(self, other):
        return RegexFlag(int(self) & int(other))

    def __xor__(self, other):
        return RegexFlag(int(self) ^ int(other))

    def __invert__(self):
        return RegexFlag(511 & ~int(self))

    __ror__ = __or__
    __rand__ = __and__
    __rxor__ = __xor__


NOFLAG = RegexFlag(0)
IGNORECASE = I = RegexFlag(2)
LOCALE = L = RegexFlag(4)
MULTILINE = M = RegexFlag(8)
DOTALL = S = RegexFlag(16)
UNICODE = U = RegexFlag(32)
VERBOSE = X = RegexFlag(64)
DEBUG = RegexFlag(128)
ASCII = A = RegexFlag(256)

# ---------------------------------------------------------------- reading a pattern

# Nodes of the tree:
#   ("char", number, case)   ("any",) but the end of a line   ("all",)
#   ("set", others, items, case): each item is a number, a pair (from, to)
#     or "d", "D", "s", "S", "w", "W", with "a" after it for ASCII only
#   ("seq", nodes)   ("either", nodes)
#   ("times", least, most or None, "" or "?" or "+", node)
#   ("group", number, node)   ("once", node)
#   ("look", back, other, node)   ("again", group, case, its width)
#   ("if", group, node, node)   ("at", which)   ("never",)
# case: 1 if small and large letters are the same, 2 if only those of ASCII.

_LETTER_FLAGS = {"i": 2, "L": 4, "m": 8, "s": 16, "u": 32, "x": 64, "a": 256}
_TYPES = 4 + 32 + 256
_SIMPLE = {"a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11,
           "\\": 92}
_LARGEST = 4294967295


class _Reader:
    def __init__(self, pattern, flags):
        self.pattern = pattern
        self.is_text = isinstance(pattern, str)
        self.text = pattern if self.is_text else _regex.as_text(pattern)
        self.size = len(self.text)
        self.at = 0
        self.flags = flags
        self.groups = 0
        self.names = {}
        self.open = []
        self.widths = {}
        # Groups that a look back may not use: those from this one on.
        self.behind = None
        self.later = {}

    def fail(self, msg, back=0):
        raise PatternError(msg, self.pattern, self.at - back)

    # The next character, with the one after it if it is \.
    def peek(self):
        c = self.text[self.at:self.at + 1]
        if c == "\\":
            if self.at + 1 >= self.size:
                raise PatternError("bad escape (end of pattern)", self.pattern,
                                   self.size - 1)
            return self.text[self.at:self.at + 2]
        return c

    def get(self):
        c = self.peek()
        self.at += len(c)
        return c

    def take(self, c):
        if self.peek() == c:
            self.at += 1
            return True
        return False

    def digits(self, allowed, most):
        start = self.at
        while (self.at < self.size and self.at - start < most
               and self.text[self.at] in allowed):
            self.at += 1
        return self.text[start:self.at]

    def until(self, end, what):
        start = self.at
        while True:
            c = self.get()
            if not c:
                name = self.text[start:self.at]
                if not name:
                    self.fail("missing " + what)
                self.fail(f"missing {end}, unterminated name", len(name))
            if c == end:
                name = self.text[start:self.at - 1]
                if not name:
                    self.fail("missing " + what, 1)
                return name

    def check_name(self, name, back):
        if not (name.isidentifier() and (self.is_text or name.isascii())):
            shown = name if self.is_text else name.encode("latin-1")
            self.fail(f"bad character in group name {shown!r}",
                      len(name) + back)

    def whole(self):
        node = self.either(self.flags, 0)
        if self.at < self.size:
            self.fail("unbalanced parenthesis")
        for number, pos in self.later.items():
            if number > self.groups:
                raise PatternError(f"invalid group reference {number}",
                                   self.pattern, pos)
        return node

    def either(self, flags, depth):
        nodes = [self.row(flags, depth, depth == 0)]
        while self.take("|"):
            if depth == 0:
                flags = self.flags
            nodes.append(self.row(flags, depth, False))
        if len(nodes) == 1:
            return nodes[0]
        items = []
        case = None
        for node in nodes:
            # a|b|[cd] is one set.
            if node[0] == "char" and case in (None, node[2]):
                items.append(node[1])
                case = node[2]
            elif (node[0] == "set" and not node[1]
                    and case in (None, node[3])):
                items.extend(node[2])
                case = node[3]
            else:
                return ("either", nodes)
        return ("set", False, items, case)

    # What stands between two |.
    def row(self, flags, depth, first):
        nodes = []
        while True:
            this = self.peek()
            if this in ("", "|", ")"):
                break
            self.at += len(this)
            if flags & 64:
                if this in " \t\n\r\v\f":
                    continue
                if this == "#":
                    while self.at < self.size:
                        if self.get() == "\n":
                            break
                    continue
            if this == "(":
                node = self.group(flags, depth, first and not nodes)
                if node is None:
                    # (?i) at the beginning, or a comment.
                    if first and not nodes:
                        flags = self.flags
                    continue
                nodes.append(node)
            elif this in ("*", "+", "?", "{"):
                self.times(nodes, this, flags)
            elif this == ".":
                nodes.append(("all",) if flags & 16 else ("any",))
            elif this == "[":
                nodes.append(self.set(flags))
            elif this == "^":
                nodes.append(("at", 1 if flags & 8 else 0))
            elif this == "$":
                nodes.append(("at", 3 if flags & 8 else 2))
            elif len(this) == 2:
                nodes.append(self.escape(this, flags))
            else:
                nodes.append(self.char(ord(this), flags))
        return nodes[0] if len(nodes) == 1 and nodes[0][0] != "times" \
            else ("seq", nodes)

    def case(self, flags):
        if not flags & 2:
            return 0
        return 2 if flags & 256 or not self.is_text else 1

    def char(self, number, flags):
        case = self.case(flags)
        if case == 2 and not (number < 128 and chr(number).isalpha()):
            case = 0
        return ("char", number, case)

    def times(self, nodes, this, flags):
        here = self.at
        least, most = 0, None
        if this == "?":
            most = 1
        elif this == "+":
            least = 1
        elif this == "{":
            if self.peek() == "}":
                nodes.append(self.char(123, flags))
                return
            low = self.digits("0123456789", self.size)
            high = low
            if self.take(","):
                high = self.digits("0123456789", self.size)
            if not self.take("}"):
                nodes.append(self.char(123, flags))
                self.at = here
                return
            if low:
                least = int(low)
                if least >= _LARGEST:
                    raise OverflowError("the repetition number is too large")
            if high:
                most = int(high)
                if most >= _LARGEST:
                    raise OverflowError("the repetition number is too large")
                if most < least:
                    self.fail("min repeat greater than max repeat",
                              self.at - here)
        back = self.at - here + 1
        if not nodes or nodes[-1][0] == "at":
            self.fail("nothing to repeat", back)
        if nodes[-1][0] == "times":
            self.fail("multiple repeat", back)
        how = ""
        if self.take("?"):
            how = "?"
        elif self.take("+"):
            how = "+"
        nodes[-1] = ("times", least, most, how, nodes[-1])

    def kind(self, letter, flags):
        if flags & 256 or not self.is_text:
            return letter + "a"
        return letter

    def set(self, flags):
        start = self.at - 1
        items = []
        others = self.take("^")
        while True:
            this = self.get()
            if not this:
                self.fail("unterminated character set", self.at - start)
            if this == "]" and items:
                break
            one = self.in_set(this, flags)
            if self.take("-"):
                that = self.get()
                if not that:
                    self.fail("unterminated character set", self.at - start)
                if that == "]":
                    items.append(one)
                    items.append(45)
                    break
                two = self.in_set(that, flags)
                if isinstance(one, str) or isinstance(two, str) or two < one:
                    shown = f"{this}-{that}"
                    self.fail(f"bad character range {shown}", len(shown))
                items.append((one, two))
            else:
                items.append(one)
        return ("set", others, items, self.case(flags))

    def in_set(self, this, flags):
        if len(this) == 1:
            return ord(this)
        c = this[1]
        if c in "dDsSwW":
            return self.kind(c, flags)
        number = self.number(this)
        if number is not None:
            return number
        if c in "01234567":
            text = this + self.digits("01234567", 2)
            number = int(text[1:], 8)
            if number > 0o377:
                self.fail(f"octal escape value {text} outside of range "
                          "0-0o377", len(text))
            return number
        if c.isascii() and c.isalnum():
            self.fail(f"bad escape {this}", 2)
        return ord(c)

    # \n, \x41, \u3042 and so on, or None.
    def number(self, this):
        c = this[1]
        if c in _SIMPLE:
            return _SIMPLE[c]
        size = {"x": 2, "u": 4, "U": 8}.get(c)
        if size is None or not self.is_text and size > 2:
            if c == "N" and self.is_text:
                if not self.take("{"):
                    self.fail("missing {")
                name = self.until("}", "character name")
                self.fail("Lang does not know characters by their names yet: "
                          f"{name!r}", len(name) + 4)
            return None
        text = this + self.digits("0123456789abcdefABCDEF", size)
        if len(text) != size + 2:
            self.fail(f"incomplete escape {text}", len(text))
        number = int(text[2:], 16)
        if number > 0x10ffff:
            self.fail(f"bad escape {text}", len(text))
        return number

    def escape(self, this, flags):
        c = this[1]
        if c in "dDsSwW":
            return ("set", False, [self.kind(c, flags)], 0)
        if c == "A":
            return ("at", 0)
        if c == "Z":
            return ("at", 4)
        if c in "bB":
            which = 5 if c == "b" else 6
            return ("at", which if self.is_text and not flags & 256
                    else which + 8)
        number = self.number(this)
        if number is not None:
            return self.char(number, flags)
        if c == "0":
            return self.char(int(c + self.digits("01234567", 2), 8), flags)
        if c in "123456789":
            text = this
            next = self.text[self.at:self.at + 1]
            if next and next in "0123456789":
                text += next
                self.at += 1
                after = self.text[self.at:self.at + 1]
                if c in "01234567" and next in "01234567" and after \
                        and after in "01234567":
                    text += after
                    self.at += 1
                    number = int(text[1:], 8)
                    if number > 0o377:
                        self.fail(f"octal escape value {text} outside of "
                                  "range 0-0o377", len(text))
                    return self.char(number, flags)
            number = int(text[1:])
            if number > self.groups:
                self.fail(f"invalid group reference {number}", len(text) - 1)
            return self.again(number, len(text), flags)
        if c.isascii() and c.isalpha():
            self.fail(f"bad escape {this}", 2)
        return self.char(ord(c), flags)

    def again(self, number, back, flags):
        if number in self.open:
            self.fail("cannot refer to an open group", back)
        self.check_behind(number)
        return ("again", number, self.case(flags), self.widths[number])

    def check_behind(self, number):
        if self.behind is None:
            return
        if number > self.groups or number in self.open:
            self.fail("cannot refer to an open group")
        if number > self.behind:
            self.fail("cannot refer to group defined in the same lookbehind "
                      "subpattern")

    def group(self, flags, depth, first):
        start = self.at - 1
        name = None
        number = None
        once = False
        if self.take("?"):
            c = self.get()
            if not c:
                self.fail("unexpected end of pattern")
            if c == "P":
                if self.take("<"):
                    name = self.until(">", "group name")
                    self.check_name(name, 1)
                elif self.take("="):
                    name = self.until(")", "group name")
                    self.check_name(name, 1)
                    if name not in self.names:
                        self.fail(f"unknown group name {name!r}",
                                  len(name) + 1)
                    return self.again(self.names[name], len(name) + 1, flags)
                else:
                    c = self.get()
                    if not c:
                        self.fail("unexpected end of pattern")
                    self.fail("unknown extension ?P" + c, len(c) + 2)
            elif c == "#":
                while True:
                    if self.at >= self.size:
                        self.fail("missing ), unterminated comment",
                                  self.at - start)
                    if self.get() == ")":
                        return None
            elif c in "=!<":
                return self.look(c, start, flags, depth)
            elif c == "(":
                return self.condition(start, flags, depth)
            elif c == ">":
                once = True
                number = 0
            elif c == ":":
                number = 0
            elif c == "-" or c in _LETTER_FLAGS:
                on = self.letters(c)
                if on is None:
                    if not first:
                        self.fail("global flags not at the start of the "
                                  "expression", self.at - start)
                    return None
                if on[0] & _TYPES:
                    flags &= ~_TYPES
                flags = (flags | on[0]) & ~on[1]
                number = 0
            else:
                self.fail("unknown extension ?" + c, len(c) + 1)
        if number is None:
            self.groups += 1
            number = self.groups
            if name is not None:
                if name in self.names:
                    self.fail(f"redefinition of group name {name!r} as group "
                              f"{number}; was group {self.names[name]}",
                              len(name) + 1)
                self.names[name] = number
            self.open.append(number)
        node = self.either(flags, depth + 1)
        self.close(start)
        if number:
            self.open.remove(number)
            self.widths[number] = _width(node)
            return ("group", number, node)
        if once:
            return ("once", node)
        return node if node[0] == "seq" else ("seq", [node])

    def close(self, start):
        if not self.take(")"):
            self.fail("missing ), unterminated subpattern", self.at - start)

    def look(self, c, start, flags, depth):
        back = c == "<"
        old = self.behind
        if back:
            c = self.get()
            if not c:
                self.fail("unexpected end of pattern")
            if c not in "=!":
                self.fail("unknown extension ?<" + c, len(c) + 2)
            if old is None:
                self.behind = self.groups
        node = self.either(flags, depth + 1)
        self.behind = old
        self.close(start)
        if c == "!" and node == ("seq", []):
            return ("never",)
        return ("look", back, c == "!", node)

    def condition(self, start, flags, depth):
        name = self.until(")", "group name")
        if name.isdecimal() and name.isascii():
            number = int(name)
            if number == 0:
                self.fail("bad group number", len(name) + 1)
            self.later.setdefault(number, self.at - len(name) - 1)
        else:
            self.check_name(name, 1)
            number = self.names.get(name)
            if number is None:
                self.fail(f"unknown group name {name!r}", len(name) + 1)
        self.check_behind(number)
        yes = self.row(flags, depth + 1, False)
        no = ("seq", [])
        if self.take("|"):
            no = self.row(flags, depth + 1, False)
            if self.peek() == "|":
                self.fail("conditional backref with more than two branches")
        self.close(start)
        return ("if", number, yes, no)

    # The letters in (?i) and (?i-s:...): None, or those to turn on and off.
    def letters(self, c):
        on = off = 0
        if c != "-":
            while True:
                flag = _LETTER_FLAGS[c]
                if self.is_text and c == "L":
                    self.fail("bad inline flags: cannot use 'L' flag with a "
                              "str pattern")
                if not self.is_text and c == "u":
                    self.fail("bad inline flags: cannot use 'u' flag with a "
                              "bytes pattern")
                on |= flag
                if flag & _TYPES and on & _TYPES != flag:
                    self.fail("bad inline flags: flags 'a', 'u' and 'L' are "
                              "incompatible")
                c = self.letter("missing -, : or )")
                if c in ")-:":
                    break
        if c == ")":
            self.flags |= on
            return None
        if c == "-":
            c = self.letter("missing flag", "")
            while True:
                flag = _LETTER_FLAGS[c]
                if flag & _TYPES:
                    self.fail("bad inline flags: cannot turn off flags 'a', "
                              "'u' and 'L'")
                off |= flag
                c = self.letter("missing :", ":")
                if c == ":":
                    break
        if on & off:
            self.fail("bad inline flags: flag turned on and off", 1)
        return on, off

    def letter(self, missing, ends=")-:"):
        c = self.get()
        if not c:
            self.fail(missing)
        if c not in _LETTER_FLAGS and (c not in ends or len(c) > 1):
            self.fail("unknown flag" if c.isalpha() else missing, len(c))
        return c


# ---------------------------------------------------------------- making its code

# How many characters a node takes at least and at most (None: no limit).
def _width(node):
    kind = node[0]
    if kind in ("char", "any", "all", "set"):
        return 1, 1
    if kind == "seq":
        low, high = 0, 0
        for x in node[1]:
            a, b = _width(x)
            low += a
            high = None if high is None or b is None else high + b
        return low, high
    if kind in ("either", "if"):
        found = [_width(x) for x in (node[1] if kind == "either"
                                     else node[2:])]
        highs = [b for a, b in found]
        return min([a for a, b in found]), \
            None if None in highs else max(highs)
    if kind == "times":
        a, b = _width(node[4])
        if b == 0:
            return 0, 0
        return a * node[1], None if b is None or node[2] is None \
            else b * node[2]
    if kind == "group":
        return _width(node[2])
    if kind == "once":
        return _width(node[1])
    if kind == "again":
        return node[3]
    return 0, 0


_DIGITS = 0x3ff << 48
_SPACES = 0x1f << 9 | 1 << 32
_MORE_SPACES = 0xf << 28
_LARGE = 0x3ffffff << 65
_SMALL = 0x3ffffff << 97
_WORDS = _DIGITS | _LARGE | _SMALL | 1 << 95
_FIRST = (1 << 128) - 1


# The instruction for a set: see is_in in ../modules/regex.lang.
def _set_code(others, items, case):
    bits = 0
    ranges = []
    kinds = []
    for x in items:
        if isinstance(x, str):
            ascii = len(x) == 2
            c = x[0].lower()
            if c == "d":
                some = _DIGITS
            elif c == "s":
                some = _SPACES if ascii else _SPACES | _MORE_SPACES
            else:
                some = _WORDS
            turned = x[0] != c
            bits |= _FIRST & ~some if turned else some
            kinds.append("dsw".index(c) + 1 + 8 * turned + 16 * ascii)
            continue
        low, high = x if isinstance(x, tuple) else (x, x)
        if low < 128:
            bits |= (2 << min(high, 127)) - (1 << low)
        elif case == 1 and low == high:
            c = _regex.small_of(low)
            if c < 128:
                bits |= 1 << c
        if high >= 128:
            ranges.append((max(low, 128), high))
    if case:
        bits |= (bits & _LARGE) << 32 | (bits & _SMALL) >> 32
    code = [6, 0, others + 2 * (case == 1)]
    for i in range(4):
        code.append(bits >> 32 * i & 0xffffffff)
    code.append(len(ranges))
    for x in ranges:
        code.extend(x)
    code.append(len(kinds))
    code.extend(kinds)
    code[1] = len(code)
    return code


# What the first character of a match can be: items of a set are put into
# `found`. True if the node takes a character in any case, False if it can be
# empty, None if nobody knows.
def _firsts(node, found):
    kind = node[0]
    if kind == "char":
        found.append(node[1])
        found.append(("case", node[2]))
        return True
    if kind == "set":
        if node[1]:
            return None
        found.extend(node[2])
        found.append(("case", node[3]))
        return True
    if kind == "seq":
        for x in node[1]:
            r = _firsts(x, found)
            if r is not False:
                return r
        return False
    if kind == "either":
        result = True
        for x in node[1]:
            r = _firsts(x, found)
            if r is None:
                return None
            result = result and r
        return result
    if kind == "times":
        r = _firsts(node[4], found)
        return False if r and node[1] == 0 else r
    if kind == "group":
        return _firsts(node[2], found)
    if kind == "once":
        return _firsts(node[1], found)
    if kind == "at" or kind == "look":
        return False
    return None


class _Maker:
    def __init__(self, groups):
        self.groups = groups
        self.registers = 2 * groups + 3
        self.code = [groups, 0, 0, 0, 0]
        # Where groups begin while their code is being made.
        self.starts = {}

    def new(self, n):
        first = self.registers
        self.registers += n
        return first

    def whole(self, node):
        code = self.code
        self.add(node)
        code.append(1)
        low, high = _width(node)
        code[4] = min(low, _LARGEST)
        first = node
        while first[0] in ("seq", "group") and first[1] != []:
            first = first[1][0] if first[0] == "seq" else first[2]
        if first == ("at", 0):
            code[2] = 3
        elif low > 0:
            found = []
            if _firsts(node, found):
                case = 0
                items = []
                for x in found:
                    if isinstance(x, tuple) and x[0] == "case":
                        if x[1]:
                            case = 1 if case == 1 else x[1]
                    else:
                        items.append(x)
                found = items
                if len(found) == 1 and isinstance(found[0], int) \
                        and not case:
                    code[2:4] = [1, found[0]]
                else:
                    code[2:4] = [2, len(code)]
                    code.extend(_set_code(False, found, case))
        code[1] = self.registers
        return _regex.pack(code)

    def one(self, node):
        kind = node[0]
        if kind == "char":
            c = node[1]
            if node[2] == 2:
                return _set_code(False, [c], 2)
            if node[2]:
                small = _regex.small_of(c)
                if small != c or chr(c).upper() != chr(c):
                    return [3, small]
            return [2, c]
        if kind == "any":
            return [4]
        if kind == "all":
            return [5]
        return _set_code(*node[1:])

    def add(self, node):
        code = self.code
        kind = node[0]
        if kind in ("char", "any", "all", "set"):
            code.extend(self.one(node))
        elif kind == "seq":
            for x in node[1]:
                self.add(x)
        elif kind == "at":
            code += [11, node[1]]
        elif kind == "group":
            start = self.starts[node[1]] = self.new(1)
            code += [9, start]
            self.add(node[2])
            code += [10, node[1], start]
            del self.starts[node[1]]
        elif kind == "either":
            ends = []
            for x in node[1][:-1]:
                here = len(code)
                code += [8, here + 3, 0]
                self.add(x)
                code += [7, 0]
                ends.append(len(code) - 1)
                code[here + 2] = len(code)
            self.add(node[1][-1])
            for i in ends:
                code[i] = len(code)
        elif kind == "times":
            self.times(*node[1:])
        elif kind == "look":
            self.look(*node[1:])
        elif kind == "once":
            r = self.new(1)
            code += [17, r]
            self.add(node[1])
            code += [18, r]
        elif kind == "again":
            code += [19, node[1], node[2]]
        elif kind == "if":
            here = len(code)
            code += [20, node[1], 0, self.starts.get(node[1], 2 * node[1])]
            self.add(node[2])
            code += [7, 0]
            code[here + 2] = len(code)
            here = len(code) - 1
            self.add(node[3])
            code[here] = len(code)
        else:
            code.append(21)

    def times(self, least, most, how, node):
        code = self.code
        while node[0] == "seq" and len(node[1]) == 1:
            node = node[1][0]
        limit = _LARGEST if most is None else most
        if node[0] in ("char", "any", "all", "set"):
            here = len(code)
            code += [12, least, limit, ("", "?", "+").index(how), 0]
            code.extend(self.one(node))
            code[here + 4] = len(code)
            return
        if how == "+":
            # What a round has found stays as it is too.
            r = self.new(1)
            code += [17, r]
            self.times(least, most, "", ("once", node))
            code += [18, r]
            return
        here = len(code)
        if (least, most) == (0, 1):
            code += [8, here + 3, 0]
            self.add(node)
            code[here + 2] = len(code)
            if how:
                code[here + 1:here + 3] = code[here + 2], here + 3
            return
        r = self.new(2)
        code += [13, r, 7, 0]
        self.add(node)
        code[here + 3] = len(code)
        code += [14, r, least, limit, int(how != ""), here + 4]

    def look(self, back, other, node):
        code = self.code
        width = 0
        if back:
            width, high = _width(node)
            if width != high:
                raise PatternError("look-behind requires fixed-width pattern")
        r = self.new(2)
        here = len(code)
        code += [15, r, int(other), width, 0]
        self.add(node)
        code += [16, r, int(other)]
        code[here + 4] = len(code)


# ---------------------------------------------------------------- patterns

_cache = {}


def _compile(pattern, flags):
    flags = int(flags)
    key = (type(pattern), pattern, flags)
    found = _cache.get(key)
    if found is not None:
        return found
    if isinstance(pattern, Pattern):
        if flags:
            raise ValueError("cannot process flags argument with a compiled "
                             "pattern")
        return pattern
    if not isinstance(pattern, (str, bytes, bytearray)):
        raise TypeError("first argument must be string or compiled pattern")
    found = Pattern(pattern, flags)
    if len(_cache) >= 512:
        _cache.pop(next(iter(_cache)))
    _cache[key] = found
    return found


def _checked(flags, is_text):
    if is_text:
        if flags & 4:
            raise ValueError("cannot use LOCALE flag with a str pattern")
        if flags & 256 and flags & 32:
            raise ValueError("ASCII and UNICODE flags are incompatible")
        return flags if flags & 256 else flags | 32
    if flags & 32:
        raise ValueError("cannot use UNICODE flag with a bytes pattern")
    if flags & 256 and flags & 4:
        raise ValueError("ASCII and LOCALE flags are incompatible")
    return flags


class Pattern:
    """A pattern that is ready to be used: re.compile gives it."""

    __c_name__ = "re.Pattern"
    __slots__ = ("pattern", "flags", "groups", "groupindex", "_code",
                 "_is_text", "_group_names", "_templates")

    def __init__(self, pattern, flags):
        reader = _Reader(pattern, flags)
        tree = reader.whole()
        self.flags = _checked(reader.flags, reader.is_text)
        self.pattern = pattern
        self.groups = reader.groups
        self.groupindex = MappingProxyType(reader.names)
        self._code = _Maker(reader.groups).whole(tree)
        self._is_text = reader.is_text
        self._group_names = reader.names
        self._templates = {}

    # What to look at: the text, and from where to where.
    def _text(self, string, pos=0, endpos=None):
        if isinstance(string, str):
            if not self._is_text:
                raise TypeError("cannot use a bytes pattern on a string-like "
                                "object")
            text = string
        elif isinstance(string, (bytes, bytearray, memoryview)):
            if self._is_text:
                raise TypeError("cannot use a string pattern on a bytes-like "
                                "object")
            text = _regex.as_text(string)
        else:
            raise TypeError("expected string or bytes-like object, got "
                            f"{type(string).__name__!r}")
        size = len(text)
        endpos = size if endpos is None else min(max(endpos, 0), size)
        return text, min(max(pos, 0), size), endpos

    def _find(self, string, pos, endpos, how):
        text, pos, endpos = self._text(string, pos, endpos)
        spans = _regex.find(self._code, text, pos, endpos, how, False)
        if spans is None:
            return None
        return Match(self, string, pos, endpos, spans)

    def match(self, string, pos=0, endpos=None):
        return self._find(string, pos, endpos, 0)

    def fullmatch(self, string, pos=0, endpos=None):
        return self._find(string, pos, endpos, 2)

    def search(self, string, pos=0, endpos=None):
        return self._find(string, pos, endpos, 1)

    def finditer(self, string, pos=0, endpos=None):
        text, pos, endpos = self._text(string, pos, endpos)
        return self._all(string, text, pos, endpos)

    def _all(self, string, text, pos, endpos):
        at = pos
        empty = False
        while at <= endpos:
            spans = _regex.find(self._code, text, at, endpos, 1, empty)
            if spans is None:
                return
            at = spans[1]
            empty = at == spans[0]
            yield Match(self, string, pos, endpos, spans)

    def findall(self, string, pos=0, endpos=None):
        text, pos, endpos = self._text(string, pos, endpos)
        found = _regex.find_all(self._code, text, pos, endpos)
        if self._is_text:
            return found
        if self.groups < 2:
            return [x.encode("latin-1") for x in found]
        return [tuple([y.encode("latin-1") for y in x]) for x in found]

    def split(self, string, maxsplit=0):
        text, at, end = self._text(string)
        found = []
        done = 0
        empty = False
        while at <= end and (maxsplit == 0 or len(found) < maxsplit
                             * (self.groups + 1)):
            spans = _regex.find(self._code, text, at, end, 1, empty)
            if spans is None or maxsplit < 0:
                break
            at = spans[1]
            empty = at == spans[0]
            found.append(string[done:spans[0]])
            for i in range(self.groups):
                a = spans[2 * i + 2]
                found.append(None if a < 0 else string[a:spans[2 * i + 3]])
            done = at
        found.append(string[done:])
        return found

    def sub(self, repl, string, count=0):
        return self.subn(repl, string, count)[0]

    def subn(self, repl, string, count=0):
        text, at, end = self._text(string)
        if callable(repl):
            parts = None
        else:
            parts = self._template(repl)
            kind = str if self._is_text else bytes
            if count >= 0 and all([isinstance(x, (int, kind)) for x in parts]):
                if self._is_text:
                    return _regex.replace(self._code, text, parts, count)
                parts = [x if isinstance(x, int) else _regex.as_text(x)
                         for x in parts]
                made, n = _regex.replace(self._code, text, parts, count)
                return made.encode("latin-1"), n
        found = []
        done = n = 0
        for m in self._all(string, text, at, end):
            if count and n >= count:
                break
            a, z = m.span()
            if a > done:
                found.append(string[done:a])
            if parts is None:
                new = repl(m)
                if new is not None:
                    found.append(new)
            else:
                found.append(m._filled(parts))
            done = z
            n += 1
        if done < len(string):
            found.append(string[done:])
        return ("" if self._is_text else b"").join(found), n

    # The parts of "\1 and \g<name>": texts, and the numbers of groups.
    def _template(self, repl):
        key = (type(repl), repl) if isinstance(repl, (str, bytes)) else None
        found = self._templates.get(key)
        if found is None:
            found = _read_template(repl, self)
            if key is not None:
                self._templates[key] = found
        return found

    def __repr__(self):
        flags = self.flags
        if self._is_text and flags & (4 + 32 + 256) == 32:
            flags &= ~32
        flags = ", " + _shown(flags, sorted(_FLAG_NAMES)) if flags else ""
        return f"re.compile({self.pattern!r:.200}{flags})"

    def __eq__(self, other):
        if not isinstance(other, Pattern):
            return NotImplemented
        return (self.flags == other.flags
                and type(self.pattern) is type(other.pattern)
                and self.pattern == other.pattern)

    def __hash__(self):
        return hash((self.flags, self.pattern))

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    __class_getitem__ = classmethod(GenericAlias)


def _read_template(repl, pattern):
    is_text = isinstance(repl, str)
    if not is_text and not isinstance(repl, (bytes, bytearray)):
        raise TypeError("decoding to str: need a bytes-like object, "
                        f"{type(repl).__name__} found")
    if "\\" not in repl if is_text else b"\\" not in repl:
        return [repl] if repl else []
    s = _Reader(repl, 0)
    parts = []
    piece = []

    def add_group(number, back):
        if number > pattern.groups:
            s.fail(f"invalid group reference {number}", back)
        if piece:
            text = "".join(piece)
            parts.append(text if is_text else text.encode("latin-1"))
            piece.clear()
        parts.append(number)

    while True:
        this = s.get()
        if not this:
            break
        if len(this) == 1:
            piece.append(this)
            continue
        c = this[1]
        if c == "g":
            if not s.take("<"):
                s.fail("missing <")
            name = s.until(">", "group name")
            if name.isdecimal() and name.isascii():
                number = int(name)
            else:
                s.check_name(name, 1)
                number = pattern._group_names.get(name)
                if number is None:
                    raise IndexError(f"unknown group name {name!r}")
            add_group(number, len(name) + 1)
        elif c == "0":
            piece.append(chr(int(c + s.digits("01234567", 2), 8)))
        elif c in "123456789":
            text = this + s.digits("0123456789", 1)
            if len(text) == 3 and text[1] in "0123" and text[2] in "01234567" \
                    or len(text) == 3 and text[1] in "4567" \
                    and text[2] in "01234567":
                more = s.digits("01234567", 1)
                if more:
                    text += more
                    number = int(text[1:], 8)
                    if number > 0o377:
                        s.fail(f"octal escape value {text} outside of range "
                               "0-0o377", len(text))
                    piece.append(chr(number))
                    continue
            add_group(int(text[1:]), len(text) - 1)
        elif c in _SIMPLE:
            piece.append(chr(_SIMPLE[c]))
        elif c.isascii() and c.isalpha():
            s.fail(f"bad escape {this}", 2)
        else:
            piece.append(this)
    if piece:
        text = "".join(piece)
        parts.append(text if is_text else text.encode("latin-1"))
    return parts


# ---------------------------------------------------------------- matches

class Match:
    """What a pattern has found."""

    __c_name__ = "re.Match"
    __slots__ = ("re", "string", "pos", "endpos", "_spans")

    def __init__(self, re, string, pos, endpos, spans):
        self.re = re
        self.string = string
        self.pos = pos
        self.endpos = endpos
        self._spans = spans

    @property
    def lastindex(self):
        return self._spans[-1] or None

    @property
    def lastgroup(self):
        number = self._spans[-1]
        for name, n in self.re._group_names.items():
            if n == number:
                return name
        return None

    @property
    def regs(self):
        return tuple([self.span(i) for i in range(self.re.groups + 1)])

    def _number(self, group):
        if isinstance(group, int):
            if 0 <= group <= self.re.groups:
                return group
        elif isinstance(group, (str, bytes)):
            number = self.re._group_names.get(group)
            if number is not None:
                return number
        elif hasattr(group, "__index__"):
            return self._number(group.__index__())
        raise IndexError("no such group")

    def __getitem__(self, group):
        i = 2 * self._number(group)
        start = self._spans[i]
        if start < 0:
            return None
        return self.string[start:self._spans[i + 1]]

    def group(self, *groups):
        if not groups:
            return self.string[self._spans[0]:self._spans[1]]
        if len(groups) == 1:
            return self[groups[0]]
        return tuple([self[x] for x in groups])

    def groups(self, default=None):
        spans = self._spans
        return tuple([default if spans[2 * i] < 0
                      else self.string[spans[2 * i]:spans[2 * i + 1]]
                      for i in range(1, self.re.groups + 1)])

    def groupdict(self, default=None):
        found = {}
        for name in self.re._group_names:
            value = self[name]
            found[name] = default if value is None else value
        return found

    def start(self, group=0, /):
        return self._spans[2 * self._number(group)]

    def end(self, group=0, /):
        return self._spans[2 * self._number(group) + 1]

    def span(self, group=0, /):
        i = 2 * self._number(group)
        return self._spans[i], self._spans[i + 1]

    def _filled(self, parts):
        if len(parts) == 1 and not isinstance(parts[0], int):
            return parts[0]
        found = []
        for x in parts:
            if isinstance(x, int):
                x = self[x]
                if x is None:
                    continue
            found.append(x)
        return ("" if isinstance(self.string, str) else b"").join(found)

    def expand(self, template):
        return self._filled(self.re._template(template))

    def __repr__(self):
        return (f"<re.Match object; span={self.span()!r}, "
                f"match={self.group()!r}>")

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    __class_getitem__ = classmethod(GenericAlias)


# ---------------------------------------------------------------- functions

def compile(pattern, flags=0):
    return _compile(pattern, flags)


def match(pattern, string, flags=0):
    return _compile(pattern, flags).match(string)


def fullmatch(pattern, string, flags=0):
    return _compile(pattern, flags).fullmatch(string)


def search(pattern, string, flags=0):
    return _compile(pattern, flags).search(string)


def split(pattern, string, maxsplit=0, flags=0):
    return _compile(pattern, flags).split(string, maxsplit)


def findall(pattern, string, flags=0):
    return _compile(pattern, flags).findall(string)


def finditer(pattern, string, flags=0):
    return _compile(pattern, flags).finditer(string)


def sub(pattern, repl, string, count=0, flags=0):
    return _compile(pattern, flags).sub(repl, string, count)


def subn(pattern, repl, string, count=0, flags=0):
    return _compile(pattern, flags).subn(repl, string, count)


def purge():
    _cache.clear()


_SPECIAL = {ord(c): "\\" + c for c in "()[]{}?*+-|^$\\.&~# \t\n\r\v\f"}


def escape(pattern):
    if isinstance(pattern, str):
        return pattern.translate(_SPECIAL)
    return _regex.as_text(pattern).translate(_SPECIAL).encode("latin-1")
