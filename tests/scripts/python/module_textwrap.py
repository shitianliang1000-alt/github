# The module textwrap; at the end checksums for 1500 random texts.
import textwrap, random
from textwrap import *
def t(f, *a, **k):
    try: print(repr(f(*a, **k)))
    except Exception as e: print(type(e).__name__, e)
s = "Hello there -- you goof-ball, use the -b option! It's a well-known state-of-the-art (or so) thing.  See http://example.com/a-b-c-d/e--f and x-1 1-2 a-b ab-c ab-cd---ef. \"Quoted.\"  New one?  yes. no.  E.g. this"
for w in (1, 5, 8, 12, 20, 33, 60, 200):
    t(wrap, s, w); t(wrap, s, w, break_on_hyphens=False, break_long_words=False); t(fill, s, w, initial_indent="* ", subsequent_indent="    ")
    t(shorten, s, w); t(shorten, s, w, placeholder="..."); t(wrap, s, w, max_lines=3); t(wrap, s, w, max_lines=2, placeholder="~"); t(wrap, s, w, fix_sentence_endings=True); t(wrap, "  " + s, w, drop_whitespace=False)
t(wrap, "a\tb\nc\n\nd   e", 10); t(wrap, "a\tb\nc\n\nd   e", 10, expand_tabs=False, replace_whitespace=False); t(wrap, "a\tb", 10, tabsize=4); t(wrap, ""); t(wrap, "   "); t(fill, "   "); t(shorten, "", 10); t(wrap, "abc", 0); t(shorten, "Hello  world!", width=12); t(shorten, "Hello  world!", width=11); t(shorten, "Hello world", width=10, placeholder="..."); t(shorten, "abc", 2)
t(dedent, "  a\n    b\n  c\n"); t(dedent, "\ta\n\tb"); t(dedent, "  a\n\tb"); t(dedent, "  a\n\n  \n b\n   "); t(dedent, "a\n  b"); t(dedent, ""); t(dedent, "   \n "); t(dedent, "  \x0c a\n  b"); t(dedent, 5); t(dedent, "  a\r\n  b\r\n"); t(dedent, """
    def f():
        return 1

    x = 2
    """)
t(indent, "a\n\nb\n  \nc", "> "); t(indent, "a\n\nb", "> ", lambda l: True); t(indent, "a\nb", "  ", lambda l: l.startswith("b")); t(indent, "", "x")
w = TextWrapper(width=20); w.max_lines = 2; w.initial_indent = "- "; t(w.fill, s); t(w.wrap, "日本語の文章はどこでも折り返せる わけではない。 とても長い文章です。これは二十文字を超えています。")
seed = 5
def rnd(n):
    global seed
    seed = (seed * 1103515245 + 12345) % 2147483648
    return (seed >> 8) % n
total = 0
for i in range(1500):
    s = "".join([["a", "b", "ab", "abc", "-", "--", " ", " ", "  ", ".", "!", "'", "\"", "1", "é", "_", ",", "(", "\n", "\t", "longword"][rnd(21)] for _ in range(rnd(40))])
    w = 4 + rnd(16)
    k = {}
    if rnd(3) == 0: k["break_on_hyphens"] = False
    if rnd(3) == 0: k["break_long_words"] = False
    if rnd(3) == 0: k["drop_whitespace"] = False
    if rnd(4) == 0: k["fix_sentence_endings"] = True
    if rnd(3) == 0: k["max_lines"] = 1 + rnd(4)
    if rnd(3) == 0: k["placeholder"] = ["..", "", " x", " [...]"][rnd(4)]
    if rnd(3) == 0: k["initial_indent"] = " " * rnd(4)
    if rnd(3) == 0: k["subsequent_indent"] = " " * rnd(4)
    try:
        out = repr(wrap(s, w, **k))
    except ValueError as e:
        out = str(e)
    for c in out:
        total = (total * 31 + ord(c)) % 4294967296
    if i % 100 == 99:
        print(i + 1, total)
