"""The module enum: Enum, IntEnum, StrEnum and classes of one's own."""
from enum import *
import enum
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, "|", e)
class Color(Enum):
    RED = 1
    GREEN = 2
    BLUE = 3
    CRIMSON = 1
    def nice(self): return self.name.title()
    @property
    def double(self): return self.value * 2
    @classmethod
    def first(cls): return cls.RED
    @staticmethod
    def s(): return "s"
for f in (lambda: Color.RED, lambda: str(Color.RED), lambda: Color, lambda: list(Color), lambda: len(Color), lambda: Color(2), lambda: Color["BLUE"], lambda: Color(9), lambda: Color["X"], lambda: Color("a"), lambda: Color.CRIMSON, lambda: Color.CRIMSON is Color.RED, lambda: Color.RED.name, lambda: Color.RED.value, lambda: Color.RED == 1, lambda: Color.RED != Color.BLUE, lambda: Color.RED in Color, lambda: 1 in Color, lambda: 9 in Color, lambda: "x" in Color, lambda: Color.__members__, lambda: dict(Color.__members__)["RED"], lambda: list(Color.__members__.items()), lambda: hash(Color.RED) == hash("RED"), lambda: {Color.RED: 1}[Color(1)], lambda: Color.RED.nice(), lambda: Color.BLUE.double, lambda: Color.first(), lambda: Color.s(), lambda: isinstance(Color.RED, Color), lambda: type(Color.RED), lambda: type(Color), lambda: Color.RED < Color.BLUE, lambda: f"{Color.RED}|{Color.RED!r}|{Color.RED:>10}|", lambda: "%s %r" % (Color.RED, Color.RED), lambda: [c.name for c in Color], lambda: list(reversed(Color)), lambda: Color.RED.GREEN, lambda: Color.value, lambda: Color.nope, lambda: Color.RED.nope, lambda: Color(), lambda: Color(1, 2), lambda: bool(Color.RED), lambda: dir(Color), lambda: dir(Color.RED), lambda: Color.RED._sort_order_, lambda: Color.__name__, lambda: Color.__doc__, lambda: sorted(Color, key=lambda c: -c.value), lambda: Color.RED is Color(1), lambda: Enum("X"), lambda: Color.RED.__class__, lambda: Color.__contains__(1), lambda: setattr(Color, "RED", 5), lambda: delattr(Color, "RED"), lambda: setattr(Color.RED, "value", 5), lambda: setattr(Color.RED, "name", 5), lambda: setattr(Color.RED, "extra", 5), lambda: Color.RED.extra): t(f)
class Planet(Enum):
    MERCURY = (3.303e+23, 2.4397e6)
    EARTH = (5.976e+24, 6.37814e6)
    def __init__(self, mass, radius): self.mass = mass; self.radius = radius
    @property
    def gravity(self): return 6.67300E-11 * self.mass / (self.radius * self.radius)
print(Planet.EARTH.value, Planet.EARTH.gravity, Planet.EARTH.mass, Planet((3.303e+23, 2.4397e6)), Planet.EARTH)
class A(Enum):
    X = auto(); Y = auto(); Z = 10; W = auto()
print(list(A), [a.value for a in A])
class N(Enum):
    def _generate_next_value_(name, start, count, last_values): return name.lower() + str(count) + str(start) + str(last_values)
    ONE = auto(); TWO = auto()
print(list(N))
class I(IntEnum):
    LOW = 1; HIGH = 10
print(I.LOW, repr(I.LOW), I.LOW < I.HIGH, I.LOW + 1, I(10), [10, 20, 30][I.LOW], f"{I.LOW:03d} {I.LOW}", "%d %s" % (I.LOW, I.HIGH), I.HIGH == 10, max(I), sum(I), isinstance(I.LOW, int), sorted([I.HIGH, I.LOW]), str(I.LOW), int(I.HIGH), I.LOW.value, hash(I.LOW) == hash("LOW"), type(I.LOW + 1), I.LOW.bit_length(), I.LOW | 2, {1: "a"}.get(I.LOW), I.LOW.real)
class S(StrEnum):
    A = auto(); B = "bee"
print(S.A, repr(S.B), S.A == "a", S.B.upper(), f"{S.B}!", S("bee"), "-".join(S), [*S], S.A + "x", len(S.B), {"a": 1}[S.A], isinstance(S.A, str), str(S.A), "%s" % S.B, S.B in ("bee",), S.A.name)
class M(str, Enum):
    A = "a"; B = "b"
print(M.A, repr(M.A), M.A == "a", M.A.value, f"{M.A} {M.A:>5}", "%s" % M.A, "x" + M.A, M("b"), M.A.upper(), str(M.A), {"a": 5}[M.A], "".join([M.A, M.B]))
class O(Enum):
    ONE = [1]; TWO = {"a": 1}; NONE = None; F = 1.5; T = True
print(list(O), O([1]), O({"a": 1}), O(None), O(1), [1] in O, [2] in O, O(1.5)); t(lambda: O([5]))
F = Enum("F", "A B C"); print(F, list(F), F.A, F(2), F.__module__, F.__qualname__); G = Enum("G", {"a": 5, "b": 6}); print(list(G)); H = Enum("H", [("x", 1), ("y", "q")]); print(list(H)); J = IntEnum("J", ["p", "q"], start=5); print(list(J), J.p + 1); K = Enum("K", "a,b", type=int, module="mm"); print(list(K), K.__module__, K.a + 1)
match Color(2):
    case Color.RED: print("r")
    case Color.GREEN: print("g")
class Miss(Enum):
    A = 1
    @classmethod
    def _missing_(cls, value):
        if value == "a": return cls.A
        if value == "b": return 5
        if value == "c": raise KeyError("c")
print(Miss("a")); t(lambda: Miss("b")); t(lambda: Miss("c")); t(lambda: Miss("d"))
class Inner(Enum):
    A = 1
    class P: x = 5
    B = nonmember(7); C = member(lambda: 3); __p = 9
    def f(self): return Inner.__p
print(list(Inner)[:1], Inner.P.x, Inner.B, Inner.C.value(), Inner.A.f(), len(Inner))
class New(Enum):
    A = (1, "one"); B = (2, "two")
    def __new__(cls, n, label):
        o = object.__new__(cls); o._value_ = n; o.label = label; return o
print(New.A, repr(New.B), New(2).label, New.A.label); t(lambda: New("one"))
class V(Enum):
    name = 1; value = 2; x = 3
print(V.name, V.value, V.x.name, V.x.value, V.name.name, V.name.value, V.value.value)
def dec(src):
    try: src()
    except Exception as e: print(type(e).__name__, "|", e)
def d1():
    class X(Enum):
        A = 1
        A = 2
def d2():
    class X(Color): D = 1
def d3():
    class X(Enum): _foo_ = 1
def d4():
    class X(Enum):
        A = 1
        def _generate_next_value_(n, s, c, l): return n
        B = auto()
def d5():
    class X(Enum):
        A = auto()
        def _generate_next_value_(n, s, c, l): return n
def d6():
    class X(Enum): mro = 1
def d7():
    class X(Enum): A = "a"; B = auto()
def d8():
    class X(StrEnum): A = 1
def d9():
    class X(IntEnum): A = "x"
def d11():
    class X(int, Enum, str): A = 1
def d12():
    class X(Enum):
        _ignore_ = "A"
        A = 1; B = 2
    print(list(X))
def d13():
    class X(Enum):
        _order_ = "B A"
        A = 1; B = 2
def d14():
    @unique
    class X(Enum): A = 1; B = 1; C = 1; D = 2; E = 2
def d15():
    class X(Enum): pass
    X(1)
def d16():
    class X(Enum):
        A = 1
        def A(self): pass
def d17():
    class X(Enum):
        def __init_subclass__(cls, **kw): print("sub", cls, list(cls), kw)
    class Y(X): A = 1
for f in (d1, d2, d3, d4, d5, d6, d7, d8, d9, d11, d12, d13, d14, d15, d16, d17): dec(f)
