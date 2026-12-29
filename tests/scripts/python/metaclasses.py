"""Classes of classes: what they do when a class is made, asked and changed."""
import sys
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, e)
class NS(dict):
    def __setitem__(self, k, v):
        print("set", k, type(v).__name__)
        dict.__setitem__(self, k, v)
class M(type):
    @classmethod
    def __prepare__(mcs, name, bases, **kw):
        print("prepare", name, bases, kw)
        return NS()
    def __new__(mcs, name, bases, ns, **kw):
        print("new", type(ns).__name__, list(ns))
        return super().__new__(mcs, name, bases, dict(ns))
    def __init__(cls, name, bases, ns, **kw):
        super().__init__(name, bases, ns)
    def __call__(cls, *args, **kw):
        print("call", args, kw)
        return super().__call__(*args, **kw)
    def __iter__(cls): return iter([1, 2])
    def __len__(cls): return 2
    def __contains__(cls, x): return x == 1
    def __getitem__(cls, k): return k * 2
    def __repr__(cls): return "<M " + cls.__name__ + ">"
    def __setattr__(cls, k, v):
        print("setattr", k); type.__setattr__(cls, k, v)
    def __delattr__(cls, k):
        print("delattr", k); type.__delattr__(cls, k)
    def __bool__(cls): return True
    @property
    def __members__(cls): return {"a": 1}
    def __reversed__(cls): return iter([2, 1])
    def __dir__(cls): return ["x", "y"]
class A(metaclass=M):
    x = 1
    def f(self): return self.x
class B(A, z=5):
    y: int = 2
print(A, repr(B), [A], list(A), len(A), 1 in A, 3 in A, A["k"], A.__members__, list(reversed(A)), dir(A), B().f())
A.q = 5; del A.q
t(lambda: isinstance(A, M)); t(lambda: type(A)); t(lambda: type(A) is M); t(lambda: B.__mro__); t(lambda: A.x)
t(lambda: type("D", (A,), {"w": 5}))
t(lambda: M("E", (), {}))
t(lambda: vars(A)["x"]); t(lambda: sorted(k for k in vars(B) if not k.startswith("__")))
class Desc:
    def __set_name__(self, owner, name): self.name = name; print("set_name", owner.__name__, name)
    def __get__(self, i, owner=None):
        if i is None: raise AttributeError("no " + self.name)
        return i._v
class C:
    d = Desc()
    def __init__(self): self._v = 7
print(C().d); t(lambda: C.d); t(lambda: hasattr(C, "d"))
class N(int):
    def __new__(cls, v):
        o = int.__new__(cls, v); o.extra = v * 2; return o
print(N(4), N(4).extra, N.__new__ is object.__new__, int.__new__(N, 5), object.__new__(C).__class__.__name__)
t(lambda: str.__new__(str, "a")); t(lambda: sys._getframe(0).f_globals["__name__"])
