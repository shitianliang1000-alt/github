# Which methods Python asks, and in which order: __getattr__ after a property that fails, __class__, __len__, __ne__.
class A:
    @property
    def x(self): return self.missing
    @property
    def y(self): raise AttributeError("from y")
    def __getattr__(self, name): return "asked for " + name
a = A()
print(a.x, a.y, a.z, getattr(a, "y"), getattr(a, "y", 5), hasattr(a, "y"))
class B:
    @property
    def x(self): return self.missing
b = B()
try: b.x
except AttributeError as e: print(e, e.name, e.obj is b)
print(getattr(b, "x", "usual"), hasattr(b, "x"))
class C:
    def __getattribute__(self, name):
        if name == "k": raise AttributeError("no k")
        return object.__getattribute__(self, name)
    def __getattr__(self, name): return "second " + name
print(C().k, C().j)
class D:
    def __getattribute__(self, name): raise AttributeError("nothing: " + name)
try: D().k
except AttributeError as e: print(e)
print(getattr(D(), "k", 1))
class Des:
    def __get__(self, o, t=None): raise AttributeError("des")
class E:
    d = Des()
    def __getattr__(self, name): return "E " + name
print(E().d)
try: E.d
except AttributeError as e: print("class", e)
# isinstance and __class__
class Like:
    def __init__(self, c): self.c = c
    @property
    def __class__(self): return self.c
for c in (int, str, A, Like): print(isinstance(Like(c), int), isinstance(Like(c), (str, A)), isinstance(Like(c), Like), Like(c).__class__, type(Like(c)))
class Odd:
    __class__ = property(lambda self: 5)
print(isinstance(Odd(), int), isinstance(Odd(), Odd))
class Raises:
    @property
    def __class__(self): raise AttributeError("no class")
print(isinstance(Raises(), int), isinstance(Raises(), Raises))
class Meta(type):
    def __instancecheck__(cls, x): return x == 3
class M(metaclass=Meta): pass
print(isinstance(3, M), isinstance(Like(M), M))
from collections.abc import Sized
print(isinstance(Like(list), Sized), isinstance(Like(int), Sized), issubclass(list, Sized))
import types
print(isinstance(Like(types.ModuleType), types.ModuleType))
x = Like(int)
try: x.__class__ = str
except AttributeError as e: print(e)
match Like(str):
    case str(): print("matched str")
    case _: print("not")
class F:
    __class__ = int
print(isinstance(F(), int), F().__class__, type(F()))
class Log:
    def __len__(self): print("len"); return 2
    def __iter__(self): print("iter"); return iter([1, 2])
    def __length_hint__(self): print("hint"); return 1
print(list(Log()), tuple(Log()), set(Log()), sorted(Log()), [*Log()], sum(Log()), max(Log()), bytes(Log()), bytearray(Log()), dict.fromkeys(Log()), frozenset(Log()), ",".join(str(x) for x in Log()))
l = [0]; l.extend(Log()); l += Log(); l[1:2] = Log(); print(l)
a, b = Log(); print(a, b); a, *b = Log(); print(a, b)
print(list(map(str, Log())), list(zip(Log(), Log())), list(enumerate(Log())), any(Log()), (lambda *a: a)(*Log()), dict(zip(Log(), Log())))
class Eq:
    def __init__(self, n): self.n = n
    def __eq__(self, o): print("eq", self.n); return NotImplemented
print(Eq(1) != Eq(2), Eq(1) == Eq(2), Eq(1) != 5, Eq(1) == 5)
class Ne:
    def __eq__(self, o): print("eq"); return NotImplemented
    def __ne__(self, o): print("ne"); return NotImplemented
print(Ne() != 5, Ne() != Ne())
