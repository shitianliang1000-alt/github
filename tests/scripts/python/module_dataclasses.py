"""The module dataclasses."""
from dataclasses import dataclass, field, asdict, astuple, replace, fields, is_dataclass, FrozenInstanceError, KW_ONLY, InitVar, make_dataclass
import dataclasses

def t(f):
    try:
        print(f())
    except Exception as e:
        print(type(e).__name__, "|", e)

@dataclass
class P:
    x: int
    y: int = 0

p = P(1)
print(p, p == P(1, 0), p != P(2), p == (1, 0), P(y=3, x=2), repr(P(1, 2)))
t(lambda: P())
t(lambda: P(1, 2, 3))
t(lambda: P(1, z=3))
t(lambda: P(1, x=3))
t(lambda: hash(p))
print(P.__doc__, P.__match_args__, P.__init__.__name__, P.__init__.__qualname__, P.__repr__.__qualname__)
p.x = 10
print(p, vars(p), p.__dict__)

@dataclass
class Item:
    name: str
    price: float
    tags: list = field(default_factory=list)
    count: int = field(default=1, repr=False)
    total: float = field(init=False)

    def __post_init__(self):
        self.total = self.price * self.count

a, b = Item("pen", 1.5), Item("ink", 3.0, ["blue"], count=2)
a.tags.append("red")
print(a, b, b.total, a.tags is b.tags)
print(asdict(b), astuple(b))
print([f.name for f in fields(Item)], [f.type for f in fields(Item)][:2], is_dataclass(Item), is_dataclass(a), is_dataclass(3))
print(replace(a, name="pencil"))
t(lambda: replace(a, total=5))

@dataclass(order=True, frozen=True)
class V:
    major: int
    minor: int = 0

vs = [V(1, 2), V(0, 9), V(1)]
print(sorted(vs), max(vs), V(1) < V(1, 1), V(1) >= V(1), len({V(1), V(1, 0)}), hash(V(1)) == hash(V(1)))
t(lambda: setattr(vs[0], "major", 5))
t(lambda: delattr(vs[0], "major"))
t(lambda: setattr(vs[0], "other", 5))
t(lambda: V(1) < 3)
t(lambda: V(1) < P(1))
def frozen():
    v = V(1)
    v.major = 7
t(frozen)

@dataclass
class Base:
    a: int
    b: str = "b"

@dataclass
class Child(Base):
    c: float = 0.5
    a: int = 7

print(Child(), Child(1, "x", 2.5), Base(1) == Child(1), [f.name for f in fields(Child)])

@dataclass
class K:
    a: int
    _: KW_ONLY
    b: int = 1
    c: int

print(K(1, c=3), K.__match_args__, K.__doc__)
t(lambda: K(1, 2, 3))
t(lambda: K(1))
t(lambda: K(1, b=2))

@dataclass(kw_only=True)
class Kw:
    a: int = 0
    b: int

print(Kw(b=1))
t(lambda: Kw(1))

@dataclass
class Iv:
    a: int
    scale: InitVar[int] = 2
    b: int = field(init=False)
    def __post_init__(self, scale):
        self.b = self.a * scale

print(Iv(3), Iv(3, 4), Iv(3, scale=5).b, [f.name for f in fields(Iv)])

def bad1():
    @dataclass
    class B:
        a: int = 1
        b: int
def bad2():
    @dataclass
    class B:
        a: list = []
def bad3():
    @dataclass
    class B:
        a = field(default=1)
def bad4():
    @dataclass(order=True, eq=False)
    class B:
        a: int
def bad5():
    @dataclass
    class B(V):
        z: int = 1
def bad6():
    @dataclass(order=True)
    class B:
        a: int
        def __lt__(self, o): return True
def bad7():
    field(default=1, default_factory=int)
def bad8():
    @dataclass(frozen=True)
    class B(Base):
        z: int = 1
def bad9():
    @dataclass
    class B:
        a: dict = {}
for f in (bad1, bad2, bad3, bad4, bad5, bad6, bad7, bad8, bad9):
    t(f)
t(lambda: asdict(3)); t(lambda: astuple(P)); t(lambda: fields(3)); t(lambda: replace(3))

C = make_dataclass("C", [("x", int), "y", ("z", int, field(default=5))], namespace={"add": lambda self: self.x + self.z})
print(C(1, 2), C(1, 2).add(), C.__name__, C.__module__)
t(lambda: make_dataclass("D", ["x", "x"]))
t(lambda: make_dataclass("D", ["1x"]))

@dataclass
class Tree:
    name: str
    kids: list = field(default_factory=list)
    up: "Tree" = None

r = Tree("r"); r.kids.append(Tree("k", up=r))
print(r)
print(asdict(Tree("a", [Tree("b"), {"x": Tree("c")}, (1, Tree("d"))])))
print(astuple(Tree("a", [Tree("b")])))

@dataclass(slots=True)
class S:
    x: int
    y: int = 2
s = S(1)
print(s, S.__slots__)
t(lambda: setattr(s, "z", 1))
@dataclass(eq=False)
class E:
    x: int
print(E(1) == E(1), hash(E(1)) is not None)
@dataclass(unsafe_hash=True)
class H:
    x: int
    y: int = field(default=0, compare=False)
print(hash(H(1)) == hash(H(1, 5)), H(1) == H(1, 6))
@dataclass(repr=False)
class NR:
    x: int
print(repr(NR(1)).startswith("<__main__.NR object at"))
match p:
    case P(x, y):
        print("matched", x, y)
f = fields(P)[1]
print(f.name, f.type, f.default, f.default_factory is dataclasses.MISSING, f.init, f.metadata)
print(P.__dataclass_params__)
