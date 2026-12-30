# classes
class A:
    count = 0
    def __init__(self, x):
        self.x = x
        A.count += 1
    def __repr__(self): return f"A({self.x})"
    def __eq__(self, o): return isinstance(o, A) and self.x == o.x
    def __hash__(self): return hash(self.x)
    def __add__(self, o):
        if isinstance(o, A): return A(self.x + o.x)
        return NotImplemented
    def __radd__(self, o): return A(o + self.x)
    def __iadd__(self, o):
        self.x += o
        return self
    def __neg__(self): return A(-self.x)
    def __bool__(self): return self.x != 0
    def __contains__(self, k): return k == self.x
    def __iter__(self): return iter([self.x] * 3)
    def __getattr__(self, name):
        if name.startswith("dyn_"): return name[4:]
        raise AttributeError("no " + name)
    def __setitem__(self, k, v): print("set", k, v)
    def __delitem__(self, k): print("del", k)
    def __enter__(self): return "entered"
    def __exit__(self, *a): return False
    def __index__(self): return self.x
    def __format__(self, spec): return f"<{spec}>"
a = A(3)
b = A(4)
print(a + b, 10 + a, -a, a == A(3), a != b, {a: 1}[A(3)], bool(A(0)), 3 in a, list(a), a.dyn_foo, A.count)
a += 5
print(a, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9][a], f"{a:spec}", format(a, "x"))
a["k"] = 1
del a["k"]
with a as z: print(z)
try: a.zip
except AttributeError as e: print(e)
try: a + "x"
except TypeError as e: print(e)
try: a < b
except TypeError as e: print(e)

class Meta(type):
    def __new__(m, name, bases, ns, **kw):
        ns["made"] = "by meta"
        c = super().__new__(m, name, bases, ns)
        print("new", name, kw)
        return c
    def __init__(c, name, bases, ns, **kw): super().__init__(name, bases, ns)
    def __call__(c, *a):
        print("creating", c.__name__)
        return super().__call__(*a)
    def __len__(c): return 42
    @property
    def prop(c): return "meta prop " + c.__name__
class M(metaclass=Meta, flag=1):
    def __init__(self, v): self.v = v
print(M(5).v, M.made, len(M), M.prop, type(M), type(M).__name__)
class N(M): pass
print(N(6).v)

class B1:
    def who(self): return ["B1"]
class C1(B1):
    def who(self): return ["C1"] + super().who()
class C2(B1):
    def who(self): return ["C2"] + super().who()
class D(C1, C2):
    def who(self): return ["D"] + super().who()
print(D().who(), [c.__name__ for c in D.__mro__])

class P:
    def __init__(self): self._v = 1
    @property
    def v(self): "doc of v"; return self._v
    @v.setter
    def v(self, x): self._v = x * 2
    @v.deleter
    def v(self): print("deleted")
p = P()
p.v = 5
print(p.v, p._v)
del p.v
try: P.v.fget
except Exception as e: print(e)
class RO:
    @property
    def r(self): return 1
try: RO().r = 5
except AttributeError as e: print(e)

class Desc:
    def __set_name__(self, owner, name): self.name = name; print("name", owner.__name__, name)
    def __get__(self, o, t=None):
        if o is None: return self
        return o.__dict__.get(self.name, "unset")
    def __set__(self, o, v): o.__dict__[self.name] = v + 1
class HasDesc:
    d = Desc()
h = HasDesc()
print(h.d); h.d = 4; print(h.d, h.__dict__, vars(h))

class S:
    __slots__ = ("a", "b")
s = S(); s.a = 1
print(s.a, hasattr(s, "b"), S.a)
try: s.c = 1
except AttributeError as e: print(e)
class L(list):
    def total(self): return sum(self)
l = L([1, 2, 3]); l.append(4)
print(l, l.total(), len(l), l[1:], isinstance(l, list), type(l).__name__, l + [5])
class DD(dict):
    def __missing__(self, k): return k * 2
d = DD(a=1); print(d["a"], d["zz"], d)
class I(int):
    def __add__(self, o): return I(int(self) * int(o))
print(I(3) + 4, I(3) * 2, type(I(3) + 4).__name__, I(7) == 7, hash(I(7)) == hash(7))
class St(str):
    def shout(self): return self.upper() + "!"
print(St("hey").shout(), St("a") + "b", len(St("abc")), St("x") == "x", {St("k"): 1}["k"])
class T(tuple):
    def __new__(cls, *a): return super().__new__(cls, a)
print(T(1, 2), T(1, 2)[0], len(T(1, 2, 3)))
print(getattr(p, "nope", "default"), hasattr(p, "v"), callable(p), callable(P))
setattr(p, "dynamic", 9); print(p.dynamic, sorted(vars(p)))
delattr(p, "dynamic"); print(hasattr(p, "dynamic"))
class E:
    def __del__(self): pass
    def __call__(self, *a, **k): return a, k
print(E()(1, 2, x=3))
class Cmp:
    def __init__(self, v): self.v = v
    def __lt__(self, o): return self.v < o.v
    def __le__(self, o): return self.v <= o.v
    def __repr__(self): return f"C{self.v}"
print(sorted([Cmp(3), Cmp(1), Cmp(2)]), max(Cmp(1), Cmp(5)), Cmp(1) > Cmp(0), Cmp(2) >= Cmp(3))
class Init:
    def __init_subclass__(cls, /, tag=None, **k): super().__init_subclass__(**k); cls.tag = tag; print("sub", cls.__name__, tag)
class Sub(Init, tag="t"): pass
print(Sub.tag, Init.__subclasses__())
class G:
    def __class_getitem__(cls, k): return f"{cls.__name__}[{k}]"
print(G[int], G["x"])
print(type("Dyn", (A,), {"extra": 5})(2).extra, type(a) is A, type(5), type(type))
class Outer:
    class Inner:
        def f(self): return "inner"
    i = Inner()
print(Outer.i.f(), Outer.Inner.__qualname__)
