#!/usr/bin/env python3
"""osumium0: the first step in building Osumium.

osumium0 runs programs written in Osumium core, the part of Osumium that the Osumium
compiler (compiler/*.os) is written in. It translates each program to
Python and runs it, using nothing but Python's standard library.

It has one job: to run the compiler once, so that the compiler can then
build itself (see bootstrap/README.md). It is kept small on purpose and
leaves out what the compiler does not use: keywords in other languages,
fractions and units, classes, nested functions and more. When it meets one
of those, it says so and stops.

    python3 bootstrap/osumium0.py program.os [arguments...]
"""

import functools
import os
import sys

# ---------------------------------------------------------------- errors


class OsumiumError(Exception):
    """An error in the program being run (shown as `error: ...`)."""

    def __init__(self, message, where=None):
        super().__init__(message)
        self.message = message
        self.where = where


class Stop(Exception):
    """`exit(code)`."""

    def __init__(self, code):
        super().__init__(code)
        self.code = code


# ---------------------------------------------------------------- lexer

KEYWORDS = {
    "let", "var", "fn", "function", "return", "if", "else", "while", "repeat",
    "for", "in", "break", "continue", "true", "false", "nil", "null", "and",
    "or", "not", "needs", "import", "as", "mod", "test", "expect",
    # Words of Osumium that Osumium core leaves out. They are still not names.
    "to", "then", "class", "self", "this", "match", "try", "catch", "throw",
    "finally",
}

OPS = ["..<", "..", "=>", "->", "==", "!=", "<=", ">=", "+=", "-=", "*=", "/=",
       "+", "-", "*", "/", "^", "%", "=", "<", ">", "(", ")", "[", "]", "{",
       "}", ",", ".", ":", ";", "!"]

ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", "\\": "\\", '"': '"',
           "'": "'", "{": "{", "}": "}"}


class Tok:
    __slots__ = ("kind", "val", "line", "col")

    def __init__(self, kind, val, line, col):
        self.kind, self.val, self.line, self.col = kind, val, line, col

    def __repr__(self):
        return "%s:%r@%d" % (self.kind, self.val, self.line)


def is_name_start(c):
    return c.isalpha() or c == "_"


def is_name_char(c):
    return c.isalnum() or c == "_"


def is_digit(c):
    return "0" <= c <= "9"


def lex(src, file, line=1, col=1):
    toks = []
    i, n = 0, len(src)
    depth = 0  # inside ( and [, a new line does not end a statement
    while i < n:
        c = src[i]
        if c == "\n":
            if depth == 0:
                toks.append(Tok("nl", None, line, col))
            i += 1
            line += 1
            col = 1
            continue
        if c in " \t\r\ufeff":
            i += 1
            col += 1
            continue
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if is_digit(c):
            j = i
            if src.startswith(("0x", "0X"), i):
                j = i + 2
                while j < n and src[j] in "0123456789abcdefABCDEF_":
                    j += 1
                val = int(src[i + 2:j].replace("_", ""), 16)
            elif src.startswith(("0b", "0B"), i):
                j = i + 2
                while j < n and src[j] in "01_":
                    j += 1
                val = int(src[i + 2:j].replace("_", ""), 2)
            else:
                while j < n and (is_digit(src[j]) or src[j] == "_"):
                    j += 1
                if j + 1 < n and src[j] == "." and is_digit(src[j + 1]):
                    raise OsumiumError("Osumium core has whole numbers only",
                                    (file, line))
                val = int(src[i:j].replace("_", ""))
            toks.append(Tok("int", val, line, col))
            col += j - i
            i = j
            continue
        if is_name_start(c):
            j = i
            while j < n and is_name_char(src[j]):
                j += 1
            word = src[i:j]
            toks.append(Tok("kw" if word in KEYWORDS else "name", word, line,
                            col))
            col += j - i
            i = j
            continue
        if c == '"' or c == "'":
            start_line, start_col = line, col
            parts, i, line, col = lex_text(src, i, line, col, file)
            toks.append(Tok("text", parts, start_line, start_col))
            continue
        for op in OPS:
            if src.startswith(op, i):
                break
        else:
            raise OsumiumError("unexpected character %r" % c, (file, line))
        if op in ("(", "["):
            depth += 1
        elif op in (")", "]"):
            depth = max(0, depth - 1)
        toks.append(Tok("op", op, line, col))
        i += len(op)
        col += len(op)
    toks.append(Tok("nl", None, line, col))
    toks.append(Tok("eof", None, line, col))
    return toks


def lex_text(src, i, line, col, file):
    """A text literal from src[i] (a quote). Returns its parts: ("lit", s)
    and ("code", source, line, col) for each {…}."""
    close = src[i]
    start_line = line
    i += 1
    col += 1
    n = len(src)
    parts, buf = [], []
    while True:
        if i >= n:
            raise OsumiumError("unterminated string (missing %s)" % close,
                            (file, start_line))
        c = src[i]
        if c == "\\":
            e = src[i + 1] if i + 1 < n else ""
            if e in ESCAPES:
                buf.append(ESCAPES[e])
                i += 2
                col += 2
            elif e == "u" and src.startswith("{", i + 2):
                j = src.index("}", i + 3)
                buf.append(chr(int(src[i + 3:j], 16)))
                col += j + 1 - i
                i = j + 1
            else:
                buf.append("\\" + e)
                i += 2
                col += 2
            continue
        if c == close:
            i += 1
            col += 1
            break
        if c == "{":
            if src.startswith("{{", i):
                buf.append("{")
                i += 2
                col += 2
                continue
            j, d = i + 1, 0
            while True:
                if j >= n:
                    raise OsumiumError("a { inside a string is never closed with }",
                                    (file, line))
                ch = src[j]
                if ch == "{":
                    d += 1
                elif ch == "}":
                    if d == 0:
                        break
                    d -= 1
                elif ch in "\"'":
                    j += 1
                    while j < n and src[j] != ch:
                        j += 2 if src[j] == "\\" else 1
                j += 1
            if buf:
                parts.append(("lit", "".join(buf)))
                buf = []
            parts.append(("code", src[i + 1:j], line, col + 1))
            seg = src[i:j + 1]
            line += seg.count("\n")
            col = col + len(seg) if "\n" not in seg else len(seg) - seg.rindex("\n")
            i = j + 1
            continue
        if c == "}" and src.startswith("}}", i):
            buf.append("}")
            i += 2
            col += 2
            continue
        buf.append(c)
        i += 1
        if c == "\n":
            line += 1
            col = 1
        else:
            col += 1
    if buf or not parts:
        parts.append(("lit", "".join(buf)))
    return parts, i, line, col


# ---------------------------------------------------------------- parser
#
# The syntax tree is made of tuples: (kind, line, ...).


class Parser:
    def __init__(self, toks, file):
        self.toks = toks
        self.i = 0
        self.file = file

    def peek(self, k=0):
        return self.toks[min(self.i + k, len(self.toks) - 1)]

    def at(self, kind, val=None):
        t = self.toks[self.i]
        return t.kind == kind and (val is None or t.val == val)

    def at_op(self, val):
        t = self.toks[self.i]
        return t.kind == "op" and t.val == val

    def at_kw(self, val):
        t = self.toks[self.i]
        return t.kind == "kw" and t.val == val

    def advance(self):
        t = self.toks[self.i]
        if self.i < len(self.toks) - 1:
            self.i += 1
        return t

    def error(self, msg, tok=None):
        tok = tok or self.peek()
        return OsumiumError(msg, (self.file, tok.line))

    def describe(self, t):
        if t.kind == "nl":
            return "the end of the line"
        if t.kind == "eof":
            return "the end of the file"
        if t.kind == "text":
            return "a string"
        return "'%s'" % t.val

    def expect_op(self, val):
        if not self.at_op(val):
            raise self.error("expected '%s' but found %s"
                             % (val, self.describe(self.peek())))
        return self.advance()

    def name(self):
        t = self.peek()
        if t.kind != "name":
            raise self.error("expected a name but found %s" % self.describe(t))
        self.advance()
        return t.val

    def skip_nl(self):
        while self.toks[self.i].kind == "nl":
            self.i += 1

    def skip_seps(self):
        while self.at("nl") or self.at_op(";"):
            self.advance()

    # ---- statements

    def program(self):
        stmts = []
        self.skip_seps()
        while not self.at("eof"):
            stmts.append(self.statement())
            self.end_statement()
        return stmts

    def end_statement(self):
        if self.at("nl") or self.at_op(";"):
            self.skip_seps()
        elif not (self.at_op("}") or self.at("eof")):
            raise self.error("expected the end of the statement but found %s"
                             % self.describe(self.peek()))

    def block(self):
        self.skip_nl()
        self.expect_op("{")
        stmts = []
        self.skip_seps()
        while not self.at_op("}"):
            if self.at("eof"):
                raise self.error("this block has no closing }")
            stmts.append(self.statement())
            self.end_statement()
        self.advance()
        return stmts

    def statement(self):
        t = self.peek()
        line = t.line
        if t.kind == "kw":
            k = t.val
            if k in ("let", "var"):
                self.advance()
                name = self.name()
                self.expect_op("=")
                self.skip_nl()
                return ("let", line, name, self.expr(), k == "let")
            if k in ("fn", "function") and self.peek(1).kind == "name":
                self.advance()
                name = self.name()
                return ("fn", line, name, self.params(), self.block())
            if k == "return":
                self.advance()
                if self.at("nl") or self.at_op(";") or self.at_op("}") or self.at("eof"):
                    return ("return", line, None)
                return ("return", line, self.expr())
            if k == "if":
                return self.if_statement()
            if k == "while":
                self.advance()
                cond = self.expr()
                return ("while", line, cond, self.block())
            if k == "repeat":
                self.advance()
                if self.at_op("{"):
                    return ("while", line, ("bool", line, True), self.block())
                count = self.expr()
                return ("repeat", line, count, self.block())
            if k == "for":
                self.advance()
                a = self.name()
                b = None
                if self.at_op(","):
                    self.advance()
                    b = self.name()
                if not self.at_kw("in"):
                    raise self.error("expected 'in' in this for loop")
                self.advance()
                it = self.expr()
                return ("for", line, a, b, it, self.block())
            if k in ("break", "continue"):
                self.advance()
                return (k, line)
            if k == "needs":
                while not (self.at("nl") or self.at("eof") or self.at_op(";")):
                    self.advance()
                return ("pass", line)
            if k == "import":
                self.advance()
                t = self.advance()
                if t.kind != "text" or len(t.val) != 1 or t.val[0][0] != "lit":
                    raise self.error("import needs the name of a file in quotes", t)
                alias = None
                if self.at_kw("as"):
                    self.advance()
                    alias = self.name()
                return ("import", line, t.val[0][1], alias)
            if k == "test":
                self.advance()
                self.advance()  # its name
                self.block()
                return ("pass", line)
            if k in ("class", "match", "try", "throw", "then", "self", "this",
                     "to", "catch", "finally"):
                raise self.error("Osumium core has no '%s' (osumium0 runs Osumium core only)" % k)
        e = self.expr()
        if self.at("op") and self.peek().val in ("=", "+=", "-=", "*=", "/="):
            op = self.advance().val
            if e[0] not in ("name", "index", "field"):
                raise self.error("only a name, a [position] or a .field can be given a value")
            self.skip_nl()
            value = self.expr()
            return ("assign", line, e, None if op == "=" else op[0], value)
        return ("expr", line, e)

    def if_statement(self):
        line = self.advance().line
        cond = self.expr()
        then = self.block()
        els = None
        # `else` may start the next line.
        k = self.i
        while self.toks[k].kind == "nl":
            k += 1
        if self.toks[k].kind == "kw" and self.toks[k].val == "else":
            self.i = k + 1
            if self.at_kw("if"):
                els = [self.if_statement()]
            else:
                els = self.block()
        return ("if", line, cond, then, els)

    def params(self):
        self.expect_op("(")
        names = []
        self.skip_nl()
        while not self.at_op(")"):
            names.append(self.name())
            if self.at_op("="):
                raise self.error("Osumium core has no default values for parameters")
            self.skip_nl()
            if not self.at_op(","):
                break
            self.advance()
            self.skip_nl()
        self.expect_op(")")
        return names

    # ---- expressions

    def expr(self):
        return self.or_expr()

    def binary_loop(self, sub, ops):
        left = sub()
        while True:
            t = self.peek()
            if (t.kind == "op" or t.kind == "kw") and t.val in ops:
                self.advance()
                self.skip_nl()
                right = sub()
                left = ("bin", t.line, t.val, left, right)
            else:
                return left

    def or_expr(self):
        left = self.and_expr()
        while self.at_kw("or"):
            line = self.advance().line
            self.skip_nl()
            left = ("or", line, left, self.and_expr())
        return left

    def and_expr(self):
        left = self.not_expr()
        while self.at_kw("and"):
            line = self.advance().line
            self.skip_nl()
            left = ("and", line, left, self.not_expr())
        return left

    def not_expr(self):
        if self.at_kw("not") or self.at_op("!"):
            line = self.advance().line
            return ("not", line, self.not_expr())
        return self.cmp_expr()

    CMP = ("==", "!=", "<", "<=", ">", ">=")

    def cmp_expr(self):
        left = self.range_expr()
        t = self.peek()
        op = None
        if t.kind == "op" and t.val in self.CMP:
            op = t.val
        elif t.kind == "kw" and t.val == "in":
            op = "in"
        if op is None:
            return left
        self.advance()
        self.skip_nl()
        right = self.range_expr()
        t2 = self.peek()
        if (t2.kind == "op" and t2.val in self.CMP) or (t2.kind == "kw" and t2.val == "in"):
            raise self.error("Osumium core has no chained comparisons (a < b < c)")
        return ("cmp", t.line, op, left, right)

    def range_expr(self):
        left = self.add_expr()
        if self.at_op("..") or self.at_op("..<"):
            t = self.advance()
            right = self.add_expr()
            return ("range", t.line, left, right, t.val == "..")
        return left

    def add_expr(self):
        return self.binary_loop(self.mul_expr, ("+", "-"))

    def mul_expr(self):
        left = self.unary()
        while True:
            t = self.peek()
            if (t.kind == "op" and t.val in ("*", "/")) or (t.kind == "kw" and t.val == "mod"):
                self.advance()
                self.skip_nl()
                left = ("bin", t.line, t.val, left, self.unary())
            elif t.kind == "op" and t.val == "%":
                raise self.error("% means percent in Osumium, which Osumium core does not have; write mod")
            else:
                return left

    def unary(self):
        if self.at_op("-"):
            line = self.advance().line
            return ("neg", line, self.unary())
        if self.at_op("+"):
            self.advance()
            return self.unary()
        return self.power()

    def power(self):
        base = self.postfix()
        if self.at_op("^"):
            line = self.advance().line
            return ("bin", line, "^", base, self.unary())
        return base

    def postfix(self):
        e = self.primary()
        while True:
            t = self.peek()
            if t.kind == "op" and t.val == "(":
                self.advance()
                e = ("call", t.line, e, self.args(")"))
            elif t.kind == "op" and t.val == "[":
                self.advance()
                self.skip_nl()
                idx = self.expr()
                self.skip_nl()
                self.expect_op("]")
                e = ("index", t.line, e, idx)
            elif t.kind == "op" and t.val == ".":
                self.advance()
                nt = self.advance()
                if nt.kind not in ("name", "kw"):
                    raise self.error("expected a name after '.'", nt)
                if self.at_op("("):
                    self.advance()
                    e = ("method", t.line, e, nt.val, self.args(")"))
                else:
                    e = ("field", t.line, e, nt.val)
            elif t.kind == "nl":
                k = self.i
                while self.toks[k].kind == "nl":
                    k += 1
                if self.toks[k].kind == "op" and self.toks[k].val == ".":
                    self.i = k
                    continue
                return e
            else:
                return e

    def args(self, close):
        items = []
        self.skip_nl()
        while not self.at_op(close):
            if self.at("name") and self.peek(1).kind == "op" and self.peek(1).val == ":" and close == ")":
                raise self.error("Osumium core has no arguments given by name")
            items.append(self.expr())
            self.skip_nl()
            if not self.at_op(","):
                break
            self.advance()
            self.skip_nl()
        self.skip_nl()
        self.expect_op(close)
        return items

    def lambda_ahead(self):
        """At '(': whether the matching ')' is followed by '=>'."""
        depth, k = 0, self.i
        while True:
            t = self.toks[k]
            if t.kind == "eof":
                return False
            if t.kind == "op":
                if t.val in ("(", "["):
                    depth += 1
                elif t.val in (")", "]"):
                    depth -= 1
                    if depth == 0:
                        n = self.toks[k + 1]
                        return n.kind == "op" and n.val == "=>"
            k += 1

    def primary(self):
        t = self.peek()
        line = t.line
        if t.kind == "int":
            self.advance()
            return ("int", line, t.val)
        if t.kind == "text":
            self.advance()
            parts = []
            for p in t.val:
                if p[0] == "lit":
                    parts.append(p)
                else:
                    toks = lex(p[1], self.file, p[2], p[3])
                    sub = Parser(toks, self.file)
                    sub.skip_nl()
                    e = sub.expr()
                    sub.skip_nl()
                    if not sub.at("eof"):
                        raise sub.error("unexpected %s inside {…}" % sub.describe(sub.peek()))
                    parts.append(("code", e))
            if len(parts) == 1 and parts[0][0] == "lit":
                return ("text", line, parts[0][1])
            return ("interp", line, parts)
        if t.kind == "name":
            if self.peek(1).kind == "op" and self.peek(1).val == "=>":
                self.advance()
                self.advance()
                self.skip_nl()
                return ("lambda", line, [t.val], self.expr())
            self.advance()
            return ("name", line, t.val)
        if t.kind == "kw":
            if t.val in ("true", "false"):
                self.advance()
                return ("bool", line, t.val == "true")
            if t.val in ("nil", "null"):
                self.advance()
                return ("nil", line)
            if t.val in ("fn", "function"):
                raise self.error("Osumium core writes functions as x => … or fn name(…) { … }")
            raise self.error("unexpected '%s'" % t.val)
        if t.kind == "op":
            if t.val == "(":
                if self.lambda_ahead():
                    params = self.params()
                    self.expect_op("=>")
                    self.skip_nl()
                    return ("lambda", line, params, self.expr())
                self.advance()
                self.skip_nl()
                e = self.expr()
                self.skip_nl()
                self.expect_op(")")
                return e
            if t.val == "[":
                self.advance()
                return ("list", line, self.args("]"))
            if t.val == "{":
                self.advance()
                entries = []
                self.skip_nl()
                while not self.at_op("}"):
                    k = self.advance()
                    if k.kind in ("name", "kw"):
                        key = k.val
                    elif k.kind == "text" and len(k.val) == 1 and k.val[0][0] == "lit":
                        key = k.val[0][1]
                    else:
                        raise self.error("a map key is a name or a string", k)
                    self.expect_op(":")
                    self.skip_nl()
                    entries.append((key, self.expr()))
                    self.skip_nl()
                    if not self.at_op(","):
                        break
                    self.advance()
                    self.skip_nl()
                self.skip_nl()
                self.expect_op("}")
                return ("map", line, entries)
        raise self.error("expected a value but found %s" % self.describe(t))


# ---------------------------------------------------------------- to Python

BUILTINS = set()  # filled in below, from the b_ functions


def mangle(name):
    if name.isascii():
        return "v_" + name
    return "v_" + "".join(c if c.isascii() and (c.isalnum() or c == "_")
                          else "_u%x_" % ord(c) for c in name)


def assigned_names(stmts, out, declared):
    """Names given a value in these statements (not inside lambdas)."""
    for s in stmts:
        k = s[0]
        if k == "let":
            out.add(s[2])
            declared.add(s[2])
        elif k == "assign" and s[2][0] == "name":
            out.add(s[2][2])
        elif k == "for":
            out.add(s[2])
            if s[3]:
                out.add(s[3])
            assigned_names(s[5], out, declared)
        elif k == "if":
            assigned_names(s[3], out, declared)
            if s[4]:
                assigned_names(s[4], out, declared)
        elif k in ("while", "repeat"):
            assigned_names(s[3], out, declared)
        elif k == "import":
            out.add(s[3] or module_stem(s[2]))


def module_stem(path):
    return os.path.splitext(os.path.basename(path))[0]


class Gen:
    def __init__(self, file, prog):
        self.file = file
        self.out = []
        self.lines = {}  # Python line -> Osumium line
        self.ind = 0
        self.tmp = 0
        self.module_vars = set()
        assigned_names(prog, self.module_vars, set())
        self.fns = {s[2] for s in prog if s[0] == "fn"}
        self.imports = {}
        for s in prog:
            if s[0] == "import":
                self.imports[s[3] or module_stem(s[2])] = s[2]
        self.locals = None  # inside a function: its local names
        self.lambda_params = []

    def emit(self, text, line):
        self.out.append("    " * self.ind + text)
        self.lines[len(self.out)] = line

    def fresh(self):
        self.tmp += 1
        return "_t%d" % self.tmp

    def program(self, prog):
        # Functions can be used before the line that defines them.
        for s in prog:
            if s[0] == "fn":
                self.fn(s)
        for s in prog:
            if s[0] != "fn":
                self.stmt(s)
        self.emit("pass", 0)

    def fn(self, s):
        _, line, name, params, body = s
        if self.locals is not None:
            raise OsumiumError("Osumium core has functions only at the top of a file",
                            (self.file, line))
        assigned, declared = set(), set()
        assigned_names(body, assigned, declared)
        for p in params:
            declared.add(p)
        local = set(params) | declared | {n for n in assigned if n not in self.module_vars}
        globs = sorted(n for n in assigned if n in self.module_vars and n not in declared)
        self.emit("def %s(%s):" % (mangle(name), ", ".join(mangle(p) for p in params)), line)
        self.ind += 1
        if globs:
            self.emit("global " + ", ".join(mangle(g) for g in globs), line)
        self.locals = local
        self.tail(body)
        self.locals = None
        self.ind -= 1

    def tail(self, body):
        """A function body: the value of its last statement is returned."""
        if not body:
            self.emit("return None", 0)
            return
        for s in body[:-1]:
            self.stmt(s)
        last = body[-1]
        if last[0] == "expr":
            self.emit("return " + self.expr(last[2]), last[1])
        elif last[0] == "if":
            self.emit("if _bool(%s):" % self.expr(last[2]), last[1])
            self.ind += 1
            self.tail(last[3])
            self.ind -= 1
            if last[4] is not None:
                self.emit("else:", last[1])
                self.ind += 1
                self.tail(last[4])
                self.ind -= 1
            self.emit("return None", last[1])
        else:
            self.stmt(last)
            self.emit("return None", last[1])

    def body(self, stmts, line):
        self.ind += 1
        if not stmts:
            self.emit("pass", line)
        for s in stmts:
            self.stmt(s)
        self.ind -= 1

    def var(self, name, line):
        if name in self.lambda_params:
            return mangle(name)
        if self.locals is not None and name in self.locals:
            return mangle(name)
        if name in self.module_vars or name in self.fns:
            return mangle(name)
        if name in BUILTINS:
            return "b_" + name
        return "_undefined(%r)" % name

    def stmt(self, s):
        k, line = s[0], s[1]
        if k == "let":
            self.emit("%s = %s" % (mangle(s[2]), self.expr(s[3])), line)
        elif k == "assign":
            self.assign(s)
        elif k == "expr":
            self.emit(self.expr(s[2]), line)
        elif k == "fn":
            self.fn(s)
        elif k == "return":
            if self.locals is None:
                raise OsumiumError("return is only for functions", (self.file, line))
            self.emit("return " + (self.expr(s[2]) if s[2] else "None"), line)
        elif k == "if":
            self.emit("if _bool(%s):" % self.expr(s[2]), line)
            self.body(s[3], line)
            if s[4] is not None:
                if len(s[4]) == 1 and s[4][0][0] == "if":
                    self.emit("else:", line)
                    self.ind += 1
                    self.stmt(s[4][0])
                    self.ind -= 1
                else:
                    self.emit("else:", line)
                    self.body(s[4], line)
        elif k == "while":
            self.emit("while _bool(%s):" % self.expr(s[2]), line)
            self.body(s[3], line)
        elif k == "repeat":
            self.emit("for _ in range(_count(%s)):" % self.expr(s[2]), line)
            self.body(s[3], line)
        elif k == "for":
            _, _, a, b, it, body = s
            if b is None:
                if it[0] == "range":
                    src = "range(_int(%s), _int(%s)%s)" % (
                        self.expr(it[2]), self.expr(it[3]), " + 1" if it[4] else "")
                else:
                    src = "_iter(%s)" % self.expr(it)
                self.emit("for %s in %s:" % (self.var(a, line), src), line)
            else:
                self.emit("for %s, %s in _iter2(%s):" % (
                    self.var(a, line), self.var(b, line), self.expr(it)), line)
            self.body(body, line)
        elif k in ("break", "continue"):
            self.emit(k, line)
        elif k == "pass":
            self.emit("pass", line)
        elif k == "import":
            alias = s[3] or module_stem(s[2])
            self.emit("%s = _import(%r, %r)" % (mangle(alias), s[2], self.file), line)
        else:
            raise OsumiumError("osumium0 cannot run '%s'" % k, (self.file, line))

    def assign(self, s):
        _, line, target, op, value = s
        v = self.expr(value)
        if target[0] == "name":
            name = target[2]
            dst = self.var(name, line)
            if dst.startswith(("b_", "_undefined")):
                dst = mangle(name)
            if op:
                v = "%s(%s, %s)" % (ARITH[op], dst, v)
            self.emit("%s = %s" % (dst, v), line)
        elif target[0] == "index":
            obj, idx = self.expr(target[2]), self.expr(target[3])
            if op:
                to, ti = self.fresh(), self.fresh()
                self.emit("%s = %s; %s = %s" % (to, obj, ti, idx), line)
                obj, idx = to, ti
                v = "%s(_index(%s, %s), %s)" % (ARITH[op], obj, idx, v)
            self.emit("_setindex(%s, %s, %s)" % (obj, idx, v), line)
        else:
            obj, name = self.expr(target[2]), target[3]
            if op:
                to = self.fresh()
                self.emit("%s = %s" % (to, obj), line)
                obj = to
                v = "%s(_field(%s, %r, None), %s)" % (ARITH[op], obj, name, v)
            self.emit("_setfield(%s, %r, %s)" % (obj, name, v), line)

    def expr(self, e):
        k = e[0]
        if k == "int":
            return repr(e[2])
        if k == "text":
            return repr(e[2])
        if k == "bool":
            return "True" if e[2] else "False"
        if k == "nil":
            return "None"
        if k == "interp":
            parts = [repr(p[1]) if p[0] == "lit" else "_show(%s)" % self.expr(p[1])
                     for p in e[2]]
            return "''.join((%s,))" % ", ".join(parts)
        if k == "name":
            return self.var(e[2], e[1])
        if k == "list":
            return "[%s]" % ", ".join(self.expr(x) for x in e[2])
        if k == "map":
            return "{%s}" % ", ".join("%r: %s" % (key, self.expr(v)) for key, v in e[2])
        if k == "neg":
            return "_neg(%s)" % self.expr(e[2])
        if k == "not":
            return "(not _bool(%s))" % self.expr(e[2])
        if k == "and":
            return "(_bool(%s) and _bool(%s))" % (self.expr(e[2]), self.expr(e[3]))
        if k == "or":
            return "(_bool(%s) or _bool(%s))" % (self.expr(e[2]), self.expr(e[3]))
        if k == "bin":
            return "%s(%s, %s)" % (ARITH[e[2]], self.expr(e[3]), self.expr(e[4]))
        if k == "cmp":
            a, b = self.expr(e[3]), self.expr(e[4])
            op = e[2]
            if op == "==":
                return "_eq(%s, %s)" % (a, b)
            if op == "!=":
                return "(not _eq(%s, %s))" % (a, b)
            if op == "in":
                return "_in(%s, %s)" % (a, b)
            return "%s(%s, %s)" % (CMP[op], a, b)
        if k == "range":
            return "_range(%s, %s, %s)" % (self.expr(e[2]), self.expr(e[3]), e[4])
        if k == "call":
            f = e[2]
            args = ", ".join(self.expr(a) for a in e[3])
            return "%s(%s)" % (self.callee(f), args)
        if k == "index":
            return "_index(%s, %s)" % (self.expr(e[2]), self.expr(e[3]))
        if k == "field":
            obj, name = e[2], e[3]
            if obj[0] == "name" and self.is_module(obj[2]):
                return "%s.%s" % (mangle(obj[2]), mangle(name))
            return "_field(%s, %r, %s)" % (self.expr(obj), name, self.fallback(name))
        if k == "method":
            obj, name, args = e[2], e[3], e[4]
            a = ", ".join(self.expr(x) for x in args)
            if obj[0] == "name" and self.is_module(obj[2]):
                return "%s.%s(%s)" % (mangle(obj[2]), mangle(name), a)
            return "_method(%s, %r, %s, (%s))" % (
                self.expr(obj), name, self.fallback(name), a + "," if a else "")
        if k == "lambda":
            params = e[2]
            saved = list(self.lambda_params)
            self.lambda_params.extend(params)
            body = self.expr(e[3])
            self.lambda_params = saved
            return "(lambda %s: %s)" % (", ".join(mangle(p) for p in params), body)
        raise OsumiumError("osumium0 cannot evaluate '%s'" % k, (self.file, e[1]))

    def is_module(self, name):
        if name in self.lambda_params:
            return False
        if self.locals is not None and name in self.locals:
            return False
        return name in self.imports

    def callee(self, f):
        if f[0] == "name":
            name = f[2]
            v = self.var(name, f[1])
            if v.startswith("_undefined"):
                return "_no_function(%r)" % name
            return v
        return "_callable(%s)" % self.expr(f)

    def fallback(self, name):
        """The function `x.name` and `x.name(…)` mean when x has no field
        called name: name(x, …). It is looked up only when x has no such
        field, so a variable is passed as `lambda: v`: it may have no value
        yet, and then it is not needed."""
        v = self.var(name, 0)
        if v.startswith("_undefined"):
            return "None"
        if name in self.fns or v.startswith("b_"):
            return v
        return "_Later(lambda: %s)" % v


ARITH = {"+": "_add", "-": "_sub", "*": "_mul", "/": "_div", "mod": "_mod",
         "^": "_pow"}
CMP = {"<": "_lt", "<=": "_le", ">": "_gt", ">=": "_ge"}


# ---------------------------------------------------------------- values


class Range:
    __slots__ = ("a", "b")  # both ends included

    def __init__(self, a, b):
        self.a, self.b = a, b


class Module:
    def __init__(self, name, ns):
        self._name = name
        self._ns = ns

    def __getattr__(self, attr):
        try:
            return self.__dict__["_ns"][attr]
        except KeyError:
            raise OsumiumError("module '%s' has no '%s'"
                            % (self.__dict__["_name"], attr[2:])) from None


def kind(v):
    t = type(v)
    if t is int:
        return "number"
    if t is str:
        return "string"
    if t is list or t is Range:
        return "list"
    if t is dict:
        return "map"
    if t is bool:
        return "bool"
    if v is None:
        return "nil"
    if t is Module:
        return "module"
    return "function"


def quote(s):
    out = ['"']
    for c in s:
        if c == '"':
            out.append('\\"')
        elif c == "\\":
            out.append("\\\\")
        elif c == "\n":
            out.append("\\n")
        elif c == "\t":
            out.append("\\t")
        elif c == "{":
            out.append("\\{")
        elif c == "}":
            out.append("\\}")
        else:
            out.append(c)
    out.append('"')
    return "".join(out)


def key_repr(k):
    if k and (k[0].isalpha() or k[0] == "_") and all(c.isalnum() or c == "_" for c in k):
        return k
    return quote(k)


def _repr(v, depth=0):
    if depth > 64:
        return "…"
    t = type(v)
    if v is None:
        return "nil"
    if v is True:
        return "true"
    if v is False:
        return "false"
    if t is int:
        return str(v)
    if t is str:
        return quote(v)
    if t is list:
        return "[" + ", ".join(_repr(x, depth + 1) for x in v) + "]"
    if t is dict:
        if not v:
            return "{}"
        return "{" + ", ".join("%s: %s" % (key_repr(k), _repr(x, depth + 1))
                               for k, x in v.items()) + "}"
    if t is Range:
        return "%d..%d" % (v.a, v.b)
    if t is Module:
        return "<module %s>" % v._name
    name = getattr(v, "__name__", "")
    if name.startswith("v_"):
        return "<fn %s>" % name[2:]
    if name.startswith("b_"):
        return "<builtin %s>" % name[2:]
    return "<fn>"


def _show(v):
    return v if type(v) is str else _repr(v)


def _bool(v):
    if v is True or v is False:
        return v
    raise OsumiumError("a condition must be true or false, but got %s (%s)"
                    % (_repr(v), kind(v)))


def _int(v):
    if type(v) is int:
        return v
    raise OsumiumError("expected a whole number, but got %s (%s)" % (_repr(v), kind(v)))


def _count(v):
    return max(0, _int(v))


def _undefined(name):
    raise OsumiumError("'%s' is not defined" % name)


def _no_function(name):
    raise OsumiumError("there is no function named '%s'" % name)


def _callable(f):
    if callable(f) and type(f) is not Module:
        return f
    raise OsumiumError("%s (%s) is not a function" % (_repr(f), kind(f)))


def both_ints(a, b, what):
    if type(a) is int and type(b) is int:
        return
    raise OsumiumError("cannot %s %s and %s" % (what, kind(a), kind(b)))


def _add(a, b):
    ta, tb = type(a), type(b)
    if ta is int and tb is int:
        return a + b
    if ta is str:
        return a + (b if tb is str else _show(b))
    if tb is str:
        return _show(a) + b
    if ta is list and tb is list:
        return a + b
    raise OsumiumError("cannot add %s and %s" % (kind(a), kind(b)))


def _sub(a, b):
    both_ints(a, b, "subtract")
    return a - b


def _mul(a, b):
    ta, tb = type(a), type(b)
    if ta is int and tb is int:
        return a * b
    if ta is str and tb is int:
        return a * max(0, b)
    if ta is int and tb is str:
        return b * max(0, a)
    raise OsumiumError("cannot multiply %s and %s" % (kind(a), kind(b)))


def _div(a, b):
    both_ints(a, b, "divide")
    if b == 0:
        raise OsumiumError("division by zero")
    if a % b:
        raise OsumiumError("%d / %d is a fraction, which Osumium core does not have" % (a, b))
    return a // b


def _mod(a, b):
    both_ints(a, b, "take the remainder of")
    if b == 0:
        raise OsumiumError("division by zero")
    return a % b


def _pow(a, b):
    both_ints(a, b, "raise")
    if b < 0:
        raise OsumiumError("a negative power is a fraction, which Osumium core does not have")
    return a ** b


def _neg(a):
    if type(a) is int:
        return -a
    raise OsumiumError("cannot negate %s" % kind(a))


def order(a, b):
    """-1, 0 or 1. Numbers go with numbers and text with text; lists go item
    by item, and a shorter list comes first when the rest are the same."""
    ta, tb = type(a), type(b)
    if (ta is int and tb is int) or (ta is str and tb is str):
        return (a > b) - (a < b)
    if ta is list and tb is list:
        for x, y in zip(a, b):
            c = order(x, y)
            if c:
                return c
        return (len(a) > len(b)) - (len(a) < len(b))
    raise OsumiumError("cannot order a %s and a %s" % (kind(a), kind(b)))


def _lt(a, b):
    return order(a, b) < 0


def _le(a, b):
    return order(a, b) <= 0


def _gt(a, b):
    return order(a, b) > 0


def _ge(a, b):
    return order(a, b) >= 0


def _eq(a, b):
    ta, tb = type(a), type(b)
    if ta is not tb:
        return False
    if ta is list:
        return len(a) == len(b) and all(_eq(x, y) for x, y in zip(a, b))
    if ta is dict:
        return a.keys() == b.keys() and all(_eq(a[k], b[k]) for k in a)
    if ta is Range:
        return a.a == b.a and a.b == b.b
    return a == b


def _in(x, c):
    t = type(c)
    if t is list:
        return any(_eq(x, y) for y in c)
    if t is dict:
        return type(x) in (str, int) and _key(x) in c
    if t is str:
        if type(x) is not str:
            raise OsumiumError("only text can be part of text")
        return x in c
    if t is Range:
        return type(x) is int and c.a <= x <= c.b
    raise OsumiumError("cannot look inside %s" % kind(c))


def _range(a, b, inclusive):
    both_ints(a, b, "make a range of")
    return Range(a, b if inclusive else b - 1)


def items(n):
    return "1 item" if n == 1 else "%d items" % n


def position(i, n):
    if type(i) is not int:
        raise OsumiumError("a position must be a whole number, but got %s (%s)"
                        % (_repr(i), kind(i)))
    if 0 < i <= n:
        return i - 1
    if i < 0 and -i <= n:
        return n + i
    if i == 0:
        raise OsumiumError("positions start at 1 (there is no [0])")
    raise OsumiumError("position %d is out of range (there %s %s)"
                    % (i, "is" if n == 1 else "are", items(n)))


def slice_bounds(a, b, n):
    def conv(k):
        return n + k + 1 if k < 0 else k
    start, end = max(conv(a), 1), min(conv(b), n)
    if start > end:
        return 0, 0
    return start - 1, end


def _index(c, i):
    t = type(c)
    if t is list or t is str:
        if type(i) is Range:
            x, y = slice_bounds(i.a, i.b, len(c))
            return c[x:y]
        return c[position(i, len(c))]
    if t is dict:
        i = _key(i)
        try:
            return c[i]
        except KeyError:
            raise OsumiumError("the map has no key '%s'" % i) from None
    if t is Range:
        n = max(0, c.b - c.a + 1)
        return c.a + position(i, n)
    raise OsumiumError("cannot take a part of %s" % kind(c))


def _setindex(c, i, v):
    t = type(c)
    if t is list:
        c[position(i, len(c))] = v
    elif t is dict:
        c[_key(i)] = v
    else:
        raise OsumiumError("cannot change a part of %s" % kind(c))


def _key(k):
    """Map keys are text; any other value stands for how it is shown."""
    return k if type(k) is str else _show(k)


class _Later:
    """A variable that `x.name` uses only when x has no field called name."""

    __slots__ = ("get",)

    def __init__(self, get):
        self.get = get


def _fallback(fallback):
    if type(fallback) is _Later:
        return _callable(fallback.get())
    return fallback


def _field(o, name, fallback):
    if type(o) is dict:
        if name in o:
            return o[name]
        if fallback is not None:
            return _fallback(fallback)(o)
        raise OsumiumError("the map has no key '%s'" % name)
    if type(o) is Module:
        return getattr(o, mangle(name))
    if fallback is not None:
        return _fallback(fallback)(o)
    raise OsumiumError("%s (%s) has no field '%s'" % (_repr(o), kind(o), name))


def _setfield(o, name, v):
    if type(o) is dict:
        o[name] = v
    else:
        raise OsumiumError("cannot give %s (%s) a field" % (_repr(o), kind(o)))


def _method(o, name, fallback, args):
    if type(o) is dict and name in o:
        return _callable(o[name])(*args)
    if type(o) is Module:
        return getattr(o, mangle(name))(*args)
    if fallback is None:
        raise OsumiumError("there is no function named '%s'" % name)
    return _fallback(fallback)(o, *args)


def _iter(v):
    t = type(v)
    if t is list:
        return list(v)
    if t is Range:
        return range(v.a, v.b + 1)
    if t is dict:
        return list(v.keys())
    if t is str:
        return list(v)
    raise OsumiumError("cannot go through %s (%s) with for" % (_repr(v), kind(v)))


def _iter2(v):
    t = type(v)
    if t is dict:
        return list(v.items())
    if t is list or t is str:
        return list(enumerate(v, 1))
    if t is Range:
        return list(enumerate(range(v.a, v.b + 1), 1))
    raise OsumiumError("cannot go through %s (%s) with for" % (_repr(v), kind(v)))


# ---------------------------------------------------------------- built-ins

ARGS = []
OUT = sys.stdout


def arg(cond, fn, what, v):
    if not cond:
        raise OsumiumError("%s needs %s, but got %s (%s)" % (fn, what, _repr(v), kind(v)))


def b_print(*args):
    OUT.write(" ".join(_show(a) for a in args) + "\n")


def b_len(x):
    t = type(x)
    if t in (str, list, dict):
        return len(x)
    if t is Range:
        return max(0, x.b - x.a + 1)
    raise OsumiumError("len needs text, a list or a map, but got %s (%s)" % (_repr(x), kind(x)))


def b_type(x):
    return kind(x)


def b_str(x):
    return _show(x)


def b_num(x):
    if type(x) is int:
        return x
    arg(type(x) is str, "num", "text", x)
    s = x.strip().replace(",", "").replace("_", "")
    digits = s[1:] if s[:1] in ("-", "+") else s
    if not (digits.isascii() and digits.isdigit()):
        if digits.replace(".", "", 1).isdigit():
            raise OsumiumError("'%s' has a fraction, which osumium0 does not have" % x)
        raise OsumiumError("'%s' is not a number" % x)
    return int(s)


def b_push(xs, *vs):
    arg(type(xs) is list, "push", "a list", xs)
    xs.extend(vs)


def b_pop(xs, i=None):
    arg(type(xs) is list, "pop", "a list", xs)
    if not xs:
        raise OsumiumError("pop: the list is empty")
    return xs.pop() if i is None else xs.pop(position(i, len(xs)))


def b_insert(xs, i, v):
    arg(type(xs) is list, "insert", "a list", xs)
    n = len(xs)
    if i == n + 1:
        xs.append(v)
    else:
        xs.insert(position(i, n), v)


def b_remove(c, k):
    if type(c) is dict:
        return c.pop(_key(k), None)
    arg(type(c) is list, "remove", "a list or a map", c)
    return c.pop(position(k, len(c)))


def b_keys(m):
    arg(type(m) is dict, "keys", "a map", m)
    return list(m.keys())


def b_values(m):
    arg(type(m) is dict, "values", "a map", m)
    return list(m.values())


def b_has(m, k):
    arg(type(m) is dict, "has", "a map", m)
    return _key(k) in m


def b_get(m, k, default=None):
    arg(type(m) is dict, "get", "a map", m)
    return m.get(_key(k), default)


def b_join(xs, sep=""):
    arg(type(xs) is list, "join", "a list", xs)
    arg(type(sep) is str, "join", "text", sep)
    return sep.join(_show(x) for x in xs)


def b_split(s, sep=None):
    arg(type(s) is str, "split", "text", s)
    if sep is None:
        return s.split()
    arg(type(sep) is str, "split", "text to split at", sep)
    if sep == "":
        return list(s)
    return s.split(sep)


def b_split_lines(s):
    """Lines end at \n or \r\n, as in the other versions of Osumium."""
    arg(type(s) is str, "split_lines", "text", s)
    lines = s.split("\n")
    if lines[-1] == "":
        lines.pop()
    return [line[:-1] if line.endswith("\r") else line for line in lines]


def b_chars(s):
    arg(type(s) is str, "chars", "text", s)
    return list(s)


def b_code_point(c):
    arg(type(c) is str and len(c) == 1, "code_point", "a single character", c)
    return ord(c)


def b_from_code_point(n):
    arg(type(n) is int, "from_code_point", "a whole number", n)
    if not (0 <= n <= 0x10FFFF) or 0xD800 <= n <= 0xDFFF:
        raise OsumiumError("%d is not the number of a character" % n)
    return chr(n)


def b_contains(c, x):
    return _in(x, c)


def b_index_of(c, x):
    if type(c) is str:
        arg(type(x) is str, "index_of", "text", x)
        k = c.find(x)
        return None if k < 0 else k + 1
    arg(type(c) is list, "index_of", "a list or text", c)
    for k, y in enumerate(c):
        if _eq(x, y):
            return k + 1
    return None


def b_starts_with(s, p):
    arg(type(s) is str and type(p) is str, "starts_with", "text", s)
    return s.startswith(p)


def b_ends_with(s, p):
    arg(type(s) is str and type(p) is str, "ends_with", "text", s)
    return s.endswith(p)


def b_replace(s, old, new):
    arg(type(s) is str and type(old) is str, "replace", "text", s)
    return s if old == "" else s.replace(old, _show(new))


def b_upper(s):
    arg(type(s) is str, "upper", "text", s)
    return s.upper()


def b_lower(s):
    arg(type(s) is str, "lower", "text", s)
    return s.lower()


def b_trim(s):
    arg(type(s) is str, "trim", "text", s)
    return s.strip()


def b_reverse(x):
    if type(x) is str:
        return x[::-1]
    arg(type(x) is list, "reverse", "a list or text", x)
    return x[::-1]


def b_first(xs, n=None):
    arg(type(xs) in (list, str), "first", "a list", xs)
    if n is None:
        return xs[0] if xs else None
    return xs[:max(0, n)]


def b_last(xs, n=None):
    arg(type(xs) in (list, str), "last", "a list", xs)
    if n is None:
        return xs[-1] if xs else None
    return xs[len(xs) - min(len(xs), max(0, n)):]


def b_steps(a, b, step):
    a, b, step = _int(a), _int(b), _int(step)
    return list(range(a, b + (1 if step > 0 else -1), step))


def as_list(xs, fn):
    if type(xs) is Range:
        return list(range(xs.a, xs.b + 1))
    arg(type(xs) is list, fn, "a list", xs)
    return xs


def b_map(xs, f):
    return [f(x) for x in as_list(xs, "map")]


def b_filter(xs, f):
    return [x for x in as_list(xs, "filter") if _bool(f(x))]


def b_any(xs, f=None):
    return any(_bool(f(x) if f else x) for x in as_list(xs, "any"))


def b_all(xs, f=None):
    return all(_bool(f(x) if f else x) for x in as_list(xs, "all"))


def b_sum(xs, f=None):
    total = 0
    for x in as_list(xs, "sum"):
        total = _add(total, f(x) if f else x)
    return total


def pick(fn, args, better):
    xs = args[0] if len(args) == 1 and type(args[0]) is list else list(args)
    if not xs:
        raise OsumiumError("%s of nothing" % fn)
    best = xs[0]
    for x in xs[1:]:
        if better(order(x, best)):
            best = x
    return best


def b_min(*args):
    return pick("min", args, lambda c: c < 0)


def b_max(*args):
    return pick("max", args, lambda c: c > 0)


def b_abs(x):
    return abs(_int(x))


def b_floor(x):
    return _int(x)


def b_sort(xs, f=None):
    arg(type(xs) is list, "sort", "a list", xs)
    key = functools.cmp_to_key(order)
    if f is None:
        xs.sort(key=key)
    else:
        f = _callable(f)
        xs.sort(key=lambda x: key(f(x)))


def b_sorted(xs, f=None):
    ys = list(as_list(xs, "sorted"))
    b_sort(ys, f)
    return ys


def b_shift_left(a, n):
    return _int(a) << _int(n)


def b_shift_right(a, n):
    return _int(a) >> _int(n)


def b_bit_and(a, b):
    return _int(a) & _int(b)


def b_bit_or(a, b):
    return _int(a) | _int(b)


def b_bit_xor(a, b):
    return _int(a) ^ _int(b)


def b_bit_not(a):
    return ~_int(a)


def b_hex(n):
    n = _int(n)
    return "-0x%x" % -n if n < 0 else "0x%x" % n


def b_args():
    return list(ARGS)


def b_exit(code=0):
    raise Stop(_int(code))


def b_error(v):
    raise OsumiumError(_show(v))


def b_read_text(path):
    arg(type(path) is str, "read_text", "a path", path)
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError as e:
        raise OsumiumError("file '%s': %s" % (path, e.strerror)) from None
    if data.startswith(b"\xef\xbb\xbf"):
        data = data[3:]
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        raise OsumiumError("file '%s' is not UTF-8 text (osumium0 reads UTF-8 only)" % path) from None


def b_read_lines(path):
    return b_read_text(path).splitlines()


def make_folder(path):
    folder = os.path.dirname(path)
    if folder:
        os.makedirs(folder, exist_ok=True)


def b_write_text(path, text):
    arg(type(path) is str, "write_text", "a path", path)
    make_folder(path)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(_show(text))


def b_read_bytes(path):
    arg(type(path) is str, "read_bytes", "a path", path)
    try:
        with open(path, "rb") as f:
            return list(f.read())
    except OSError as e:
        raise OsumiumError("file '%s': %s" % (path, e.strerror)) from None


def b_write_bytes(path, data):
    arg(type(path) is str, "write_bytes", "a path", path)
    arg(type(data) is list and all(type(b) is int and 0 <= b <= 255 for b in data),
        "write_bytes", "a list of numbers from 0 to 255", data)
    make_folder(path)
    with open(path, "wb") as f:
        f.write(bytes(data))


def b_file_exists(path):
    return os.path.isfile(path)


BUILTINS.update(n[2:] for n in list(globals()) if n.startswith("b_"))


# ---------------------------------------------------------------- modules

MODULES = {}
LOADING = []
LINEMAPS = {}  # file -> {python line: Osumium line}


def _import(path, importer):
    full = os.path.join(os.path.dirname(importer), path)
    if not os.path.splitext(full)[1]:
        full += ".os"
    return load(full)


def load(full):
    key = os.path.abspath(full)
    if key in MODULES:
        return MODULES[key]
    if key in LOADING:
        raise OsumiumError("circular import (%s)" % full)
    LOADING.append(key)
    try:
        src = b_read_text(full)
    except OsumiumError:
        raise OsumiumError("cannot import '%s'" % full) from None
    prog = Parser(lex(src, full), full).program()
    gen = Gen(full, prog)
    gen.program(prog)
    LINEMAPS[full] = gen.lines
    code = compile("\n".join(gen.out) + "\n", full, "exec")
    ns = dict(RUNTIME)
    module = Module(module_stem(full), ns)
    MODULES[key] = module
    exec(code, ns)
    LOADING.remove(key)
    return module


RUNTIME = {k: v for k, v in globals().items()
           if k.startswith(("_", "b_")) and not k.startswith("__")}


def where_in(tb):
    """The Osumium file and line a Python traceback was at."""
    found = None
    while tb is not None:
        f = tb.tb_frame.f_code.co_filename
        if f in LINEMAPS:
            found = (f, LINEMAPS[f].get(tb.tb_lineno, 0))
        tb = tb.tb_next
    return found


def main(argv):
    if len(argv) < 2:
        sys.stderr.write("usage: python3 osumium0.py program.os [arguments...]\n")
        return 2
    ARGS.extend(argv[2:])
    sys.setrecursionlimit(20000)
    if hasattr(sys, "set_int_max_str_digits"):
        sys.set_int_max_str_digits(0)
    try:
        load(argv[1])
        return 0
    except Stop as s:
        return s.code
    except (OsumiumError, TypeError, RecursionError) as e:
        where = getattr(e, "where", None) or where_in(e.__traceback__)
        if isinstance(e, OsumiumError):
            msg = e.message
        elif isinstance(e, RecursionError):
            msg = "too many calls inside one another"
        else:
            msg = str(e).replace("v_", "").replace("b_", "")
        if where:
            sys.stderr.write("error: %s\n  --> %s:%d\n" % (msg, where[0], where[1]))
        else:
            sys.stderr.write("error: %s\n" % msg)
        return 1
    finally:
        OUT.flush()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
