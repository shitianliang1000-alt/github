"""The module enum: Flag, IntFlag, their boundaries, and checks."""
from enum import *
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, "|", e)
class P(Flag):
    R = 4; W = 2; X = 1
    RW = 6
    NONE = 0
for f in (lambda: P.R, lambda: P.R | P.W, lambda: str(P.R | P.X), lambda: P.R & P.W, lambda: P.RW, lambda: P(5), lambda: P(7), lambda: P(8), lambda: P(-1), lambda: ~P.R, lambda: P.R ^ P.RW, lambda: P.R in P.RW, lambda: P.X in P.RW, lambda: list(P), lambda: len(P), lambda: list(P.RW), lambda: list(P(7)), lambda: len(P(7)), lambda: bool(P(0)), lambda: P(0), lambda: P.NONE, lambda: (P.R | P.W) is P.RW, lambda: (P.R | P.X).name, lambda: (P.R | P.X).value, lambda: P.R | 1, lambda: 1 in P.R, lambda: P, lambda: P.__members__, lambda: P("a"), lambda: P(5) in P, lambda: 5 in P, lambda: 9 in P, lambda: P["RW"], lambda: hash(P.R | P.X) == hash(P(5)), lambda: P.R < P.W, lambda: f"{P.R|P.X}", lambda: [p.name for p in P], lambda: P.R == 4, lambda: ~P(0), lambda: ~P(7), lambda: ~(P.R | P.W)): t(f)
class Q(Flag):
    A = auto(); B = auto(); C = auto(); AB = A | B
print(list(Q), Q.AB, Q.A | Q.C, [q.value for q in Q], Q.C.value, repr(Q(0)), str(Q(0)))
class I(IntFlag):
    A = 1; B = 2; D = 8
for f in (lambda: I.A | I.B, lambda: str(I.A | I.B), lambda: I.A | 4, lambda: I(20), lambda: I(4), lambda: I.A + 1, lambda: I.A & 3, lambda: ~I.A, lambda: I(-2), lambda: 3 & I.B, lambda: I.A == 1, lambda: list(I(11)), lambda: I(16).name, lambda: (I.A | 16).name, lambda: f"{I.B:04b}", lambda: I.A | "x", lambda: 9 in I, lambda: 4 in I, lambda: I(3) & ~I.A, lambda: int(I.D), lambda: ~I(0), lambda: I.B ^ 2): t(f)
class C(Flag, boundary=CONFORM): A = 1; B = 2
class E(Flag, boundary=EJECT): A = 1; B = 2
class K(Flag, boundary=KEEP): A = 1; B = 2
for f in (lambda: C(5), lambda: E(5), lambda: K(5), lambda: K(8), lambda: C(-1), lambda: K(-1), lambda: E(-1), lambda: STRICT, lambda: list(FlagBoundary), lambda: auto(), lambda: ~K.A, lambda: ~E.A): t(f)
def v1():
    @verify(UNIQUE)
    class X(Enum): A = 1; B = 1
def v2():
    @verify(CONTINUOUS)
    class X(IntEnum): A = 1; B = 5
def v3():
    @verify(NAMED_FLAGS)
    class X(Flag): A = 1; B = 6
def v4():
    class X(Flag): A = "x"; B = auto()
def v5():
    class X(P): Z = 1
for f in (v1, v2, v3, v4, v5): t(f)
@global_enum
class Day(Enum): MON = 1; TUE = 2
print(MON, repr(MON), Day.TUE)
