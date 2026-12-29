# The names of files as objects: pathlib without files.
import random, os, copy
from pathlib import *
import pathlib
r = random.Random(5)
def t(f, *a, **k):
    try: return repr(f(*a, **k))
    except Exception as e: return type(e).__name__ + " " + str(e)
P = PurePosixPath; W = PureWindowsPath
names = ["", ".", "a", "a/b.txt", "/a/b/c.tar.gz", "//a/b", "///a", "a//b/./c/", "a/../b", ".hid", "a.", "a..b", "..", "/", "a b.x y", "日本/語.txt", "C:\\a\\b.txt", "c:a", "\\\\s\\sh\\x.y", "\\a", "C:", "C:/", "\\\\s\\sh", ".a.b", "a.b.", "...", "x/.."]
for n in names:
    for K in (P, W):
        p = K(n)
        print(repr(n), p, repr(p), p.parts, repr(p.drive), repr(p.root), repr(p.anchor), repr(p.name), repr(p.stem), repr(p.suffix), p.suffixes, p.parent, list(p.parents), p.is_absolute(), p.as_posix(), bytes(p), os.fspath(p), len(p.parents), t(p.as_uri))
        print("  ", t(p.with_name, "z.q"), t(p.with_name, ""), t(p.with_name, "a/b"), t(p.with_stem, "s"), t(p.with_stem, ""), t(p.with_suffix, ".k"), t(p.with_suffix, ""), t(p.with_suffix, "k"), t(p.with_suffix, "."), t(p.joinpath, "u", "v"), p / "w", "w" / p, p == K(n + "/"), hash(p) == hash(K(n)))
A = ["a", "b", "..", ".", "/", "a.b", "B", "x*"]
def rnd(): return "/".join(r.choice(A) for _ in range(r.randrange(4)))
pats = ["*", "**", "a", "a.*", "?", "/", "b", "", "..", "[ab]", "**/b"]
for i in range(250):
    a, b, c = rnd(), rnd(), rnd(); q = "/".join(r.choice(pats) for _ in range(r.randrange(1, 4)))
    for K in (P, W):
        x, y = K(a), K(b)
        print(repr((a, b, c, q)), K.__name__, x / b, K(a, b, c), t(x.relative_to, y), t(x.relative_to, y, walk_up=True), x.is_relative_to(y), x < y, x == y, x >= y, t(x.match, q), t(x.full_match, q), t(x.match, q, case_sensitive=False))
p = P("/a/b/c/d")
print(p.parents[0], p.parents[-1], p.parents[1:3], p.parents, t(lambda: p.parents[9]), t(lambda: p.parents[-9]), t(lambda: P("a") < "a"), t(lambda: P("a") / 5), t(lambda: 5 / P("a")), t(P, 5), t(P, b"a"), t(P, None), t(lambda: P("a") < W("a")), P("a") == W("a"), P("a") == "a", P("A") == P("a"), W("A") == W("a"), W("A") < W("b"), P(W("a\\b")), W(P("a/b")), t(p.relative_to, "x"))
print(sorted([P("b"), P("a/c"), P("a"), P("a b")]), {P("a"): 1}[P("a")], copy.copy(p) == p, copy.deepcopy(p) == p, [type(x).__name__ for x in (P("a"), W("a"), PurePath("a"), Path("a"))], isinstance(Path("a"), PurePosixPath), t(WindowsPath, "a"), issubclass(UnsupportedOperation, NotImplementedError), pathlib.__name__, P(), Path(), PurePath("a", "b"), PurePath(P("a"), "b"))
class My(PurePosixPath):
    def __init__(self, *a, tag=None): super().__init__(*a); self.tag = tag
    def with_segments(self, *a): return type(self)(*a, tag=self.tag)
m = My("a/b", tag=7); print(m, m.tag, (m / "c").tag, m.parent.tag, m.parent, m.with_name("q").tag, repr(m), type(m.parent).__name__, [x.tag for x in m.parents])
class PP(type(Path())): pass
print(PP("a") / "b", repr(PP("a").parent), type(PP("a/b").parent).__name__)
