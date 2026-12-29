# The module re: patterns that cannot be read, and what its functions give.
import re


def t(f, *a, **k):
    try:
        r = f(*a, **k)
        if isinstance(r, re.Match):
            r = (r.span(), r.groups(), r.groupdict(), r.lastindex, r.lastgroup)
        print(repr(r))
    except Exception as e:
        print(type(e).__name__, e, getattr(e, "pos", ""), getattr(e, "lineno", ""), getattr(e, "colno", ""))
# syntax errors
for p in ["(", ")", "a)", "(a", "[", "[a", "[]", "[^", "[^]", "[]a]", "[^]a]", "a**", "a+*", "a???", "*a", "|*", "(*a)", "a{2,1}", "a{99999999999}", "a{1", "a{,3}", "a{,}", "a{}", "a{x}", "{", "{1}", "x{2}{3}", "\\", "a\\", "[\\", "\\q", "\\8", "\\1", "(a)\\2", "(a)\\1", "(\\1)", "(?P<n>a)(?P=n)", "(?P<n>a)(?P<n>b)", "(?P<1n>a)", "(?P<>a)", "(?P<n", "(?P<n>", "(?P=x)", "(?P=", "(?Px)", "(?P", "(?", "(?x", "(?z)", "(?<a)", "(?<", "(?<=a+)b", "(?<=a|bc)d", "(?<!a*)b", "(?<=(a))\\1", "(?<=(a)\\1)b", "(?(1)a|b)", "(a)?(?(1)b|c)", "(?(2)a|b)", "(?(x)a|b)", "(?(1)a|b|c)", "(?(0)a)", "(?(1a)a)", "(?#", "(?#abc)x", "a(?i)b", "(?i)a", "(?i:a)b", "(?i-s:a.)", "(?-i:a)", "(?i-i:a)", "(?-", "(?i-", "(?i-)", "(?i-:a)", "(?ia-:a)", "(?au:a)", "(?L)a", "(?L:a)", "(?iz)a", "(?i", "(?i#)", "[z-a]", "[a-\\d]", "[\\d-a]", "[a-", "[a-]", "[-a]", "[a\\-z]", "\\x1", "\\xg", "\\u12", "\\U00110000", "\\N", "\\400", "\\08", "\\0", "\\07", "\\12", "[\\400]", "[\\8]", "[\\b]", "[\\B]", "a|b)", "((a)", "x\n(a", "\n\n  *", "(?:a", "(?=a", "(?>a", "(?>a)", "(?!)", "(?=)", "()", "(|a)", "$*", "^*", "\\b+", "(?:)*", "a{2}{3}", "a{2}?", "a{2}+", "a{2}+?", "a?+", "a*+", "a++", "a+++", "(?i)(?x) a b # c", "(?x) a b # c\n d", "(?s:.)", "(?a:\\w)", "(?ai)k"]:
    t(lambda: (re.compile(p).groups, re.compile(p).flags, dict(re.compile(p).groupindex), re.compile(p)))
print("---- functions")
t(re.sub, r"(\w+) (\w+)", r"\2 \1", "hello world foo bar")
t(re.sub, r"(\w+)", r"<\g<1>>", "ab cd")
t(re.sub, r"(?P<x>\w)", r"\g<x>\g<0>", "ab")
t(re.sub, r"x*", "-", "abxd")
t(re.sub, r"a", lambda m: m.group().upper(), "banana", count=2)
t(re.sub, "a", "\\n\\t\\\\", "bab")
t(re.sub, "a", r"\q", "bab")
t(re.sub, "a", r"\g<x>", "bab")
t(re.sub, "a", r"\g<1", "bab")
t(re.sub, "a", r"\g", "bab")
t(re.sub, "a", r"\g<>", "bab")
t(re.sub, "a", r"\g<1a>", "bab")
t(re.sub, "a", r"\1", "bab")
t(re.sub, "a", "\\", "bab")
t(re.sub, "a", r"\0", "bab")
t(re.sub, "a", r"\101\012", "bab")
t(re.sub, "(a)", r"\1\1b\10", "bab")
t(re.sub, "a", r"\400", "bab")
t(re.sub, "(a)|(b)", r"[\1\2]", "abc")
t(re.subn, "a", "b", "aaa", count=2)
t(re.subn, "a", "b", "aaa", count=-1)
t(re.subn, "", "-", "abc")
t(re.subn, "", r"\g<0>-", "abc")
t(re.split, "", "abc")
t(re.split, "x*", "axbc")
t(re.split, "(x)|(y)", "axbyc")
t(re.split, ",", "a,b,c", maxsplit=1)
t(re.split, ",", "a,b,c", maxsplit=-1)
t(re.split, r"\W+", "Words, words, words.")
t(re.split, r"(\W+)", "...words, words...")
t(re.findall, r"(a)(b)?", "abaab")
t(re.findall, r"", "ab")
t(re.findall, r"\bf[a-z]*", "which foot or hand fell fastest")
t(re.findall, r"(\w+)=(\d+)", "set width=20 and height=10")
t(re.match, "a", b"a")
t(re.match, b"a", "a")
t(re.match, "a", 5)
t(re.match, 5, "a")
t(re.match, b"(a)(.)", b"ab\xff")
t(re.sub, b"(a)", b"<\\1>", b"banana")
t(re.sub, b"a", "x", b"banana")
t(re.sub, "a", b"x", "banana")
t(re.sub, "a", 5, "banana")
t(re.split, b"n", b"banana")
t(re.findall, b"(a)(n)?", b"banana")
t(re.findall, b"\\w+", b"ab\xe9 c")
t(re.search, r"(?P<y>\d{4})-(?P<m>\d\d)", "on 2026-12-29")
t(re.escape, "a.b*c [x] \n-é~#&")
t(re.escape, b"a.b\x80")
t(re.compile, "a", re.I | re.M)
t(re.compile, "a", re.A)
t(re.compile, "a", re.A | re.U)
t(re.compile, b"a", re.U)
t(re.compile, b"a", re.I)
t(re.compile, "a", re.L)
print(re.I | re.M, repr(re.I), re.X.name, re.S.value, ~re.I & 511, int(re.A | re.S), re.NOFLAG, bool(re.NOFLAG))
p = re.compile(r"(\d+)(?P<unit>[a-z]+)?")
m = p.search("w 12kg x", 2, 5)
print(m, m.pos, m.endpos, m.re is p, m.string, m.regs, m[1], m["unit"], m.start("unit"), m.end(2), m.span(), m.group(1, 2), m.expand(r"\2:\g<unit>:\1"))
t(m.group, 3); t(m.group, "x"); t(m.start, "x"); t(lambda: m[None])
print(p.search("abc"), p.match("12"), p.match("12").groups("-"), p.match("12").groupdict("-"), p.match("12").span(2), p.fullmatch("12kg "))
print(p == re.compile(r"(\d+)(?P<unit>[a-z]+)?"), hash(p) == hash(p), p.pattern, p.groups, p.groupindex, type(p), type(m), re.Pattern, re.Match)
print([m.group() for m in re.finditer(r"\w", "a b")], list(re.finditer("x*", "ax")))
print(re.compile("a" * 300))
text = """2026-12-29 10:15 INFO  start user=alice
2026-12-29 10:16 ERROR disk full: /dev/sda1 99%
2026-12-29 10:17 INFO  stop user=bob
"""
line = re.compile(r"""
    (?P<date>\d{4}-\d\d-\d\d) \s (?P<time>[\d:]+) \s+
    (?P<level>[A-Z]+) \s+        # INFO, ERROR and so on
    (?P<what>.*)
""", re.VERBOSE)
for m in line.finditer(text):
    print(m.groupdict())
print(re.findall(r"^\S+ \S+ (\w+)", text, re.MULTILINE))
print(re.sub(r"(?m)^(\d+)-(\d+)-(\d+)", r"\3.\2.\1", text))
print(dict(re.findall(r"(\w+)=(\w+)", text)))
