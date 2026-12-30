"""dataclasses with typing, enum and collections."""
import dataclasses
from dataclasses import dataclass, field
from typing import ClassVar, List, Optional
from collections import namedtuple, defaultdict
from enum import Enum

class Color(Enum):
    RED = 1
    BLUE = 2

@dataclass
class Shop:
    count: ClassVar[int] = 0
    name: str
    color: Color = Color.RED
    items: List[str] = field(default_factory=list)
    owner: Optional[str] = None

    def __post_init__(self):
        Shop.count += 1

    @property
    def size(self):
        return len(self.items)

    @classmethod
    def empty(cls, name):
        return cls(name)

    def __str__(self):
        return f"{self.name}({self.size})"

a = Shop("a", items=["x", "y"]); b = Shop.empty("b")
print(a, repr(a), b, Shop.count, [f.name for f in dataclasses.fields(a)])
print(dataclasses.asdict(a))
NT = namedtuple("NT", "p q")

@dataclass
class Mixed:
    n: NT
    d: dict
    s: set
    e: defaultdict

m = Mixed(NT(1, Shop("z")), {"k": [Shop("y")]}, {1}, defaultdict(list, {"a": [1]}))
print(dataclasses.asdict(m))
print(dataclasses.astuple(m))
print(Shop.__doc__)

@dataclass
class WithDefaultInstance:
    c: Color = Color.BLUE
    t: tuple = (1, 2)
    f: float = float("inf")
print(WithDefaultInstance(), WithDefaultInstance.__doc__)

@dataclass(frozen=True)
class Money:
    amount: int
    currency: str = "JPY"
    def __add__(self, other):
        return dataclasses.replace(self, amount=self.amount + other.amount)
print(Money(1) + Money(2), {Money(1): "a"}[Money(1)], sorted([Money(3), Money(1)], key=lambda m: m.amount))
@dataclass
class A:
    x: int
    def __eq__(self, o): return True
    def __repr__(self): return "own"
print(A(1), A(1) == 5)
