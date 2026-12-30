from abc import ABC, abstractmethod
from collections.abc import Iterable, Mapping, Sequence, Callable, Hashable, Iterator, MutableMapping, Sized, Set, Generator
import collections.abc
class Shape(ABC):
    @abstractmethod
    def area(self): ...
    @property
    @abstractmethod
    def name(self): ...
    def show(self): return f"{self.name}: {self.area()}"
class Sq(Shape):
    def __init__(self, a): self.a = a
    def area(self): return self.a ** 2
    @property
    def name(self): return "square"
print(Sq(3).show(), isinstance(Sq(1), Shape), issubclass(Sq, Shape))
class Half(Shape):
    def area(self): return 1
for c in (Shape, Half):
    try: c()
    except TypeError as e: print(e)
print([isinstance(x, Iterable) for x in ([], 1, "a", {}, iter([]), range(3))], [isinstance(x, Mapping) for x in ({}, [])], [isinstance(x, Sequence) for x in ([], (), "a", {}, range(2))])
print(isinstance(len, Callable), isinstance([], Hashable), isinstance((), Hashable), isinstance(iter([]), Iterator), isinstance([], Iterator), isinstance((x for x in []), Generator), isinstance({1}, Set), isinstance({}.keys(), Set))
class M(MutableMapping):
    def __init__(self): self.d = {}
    def __getitem__(self, k): return self.d[k]
    def __setitem__(self, k, v): self.d[k] = v
    def __delitem__(self, k): del self.d[k]
    def __iter__(self): return iter(self.d)
    def __len__(self): return len(self.d)
m = M(); m["a"] = 1; m.update(b=2); print(dict(m), m.get("z"), "a" in m, list(m.items()), m.pop("a"), len(m), m == {"b": 2}, m.setdefault("q", 5), sorted(m.keys()))
class Seq(Sequence):
    def __getitem__(self, i): return [5, 6, 7][i]
    def __len__(self): return 3
s = Seq(); print(list(s), 6 in s, s.index(7), s.count(5), list(reversed(s)))
print(isinstance(collections.Counter(), Mapping), isinstance(collections.deque(), Iterable), isinstance(collections.OrderedDict(), collections.abc.MutableMapping))

# A metaclass without a __new__ of its own
class M2(type):
    def __instancecheck__(cls, x): return "asked " + cls.__name__ + str(x)
    def reg(cls, s): cls.kinds = [s]; return s
class A2(metaclass=M2): pass
print(isinstance(1, A2), type(A2), A2.__subclasses__(), A2.__subclasshook__(int), getattr(int, "__iter__", None), getattr(list, "__iter__", None) is None, list.__hash__)
class B(A2):
    @classmethod
    def __subclasshook__(cls, C): return True
print(B.__subclasshook__(3), A2.__subclasses__())
B.x = classmethod(lambda cls: cls.__name__); print(B.x(), B().x())

class M3(type):
    def f(cls): return cls.__name__
    def g(cls): return cls.__mro__
    def h(cls): return cls.y
    def __instancecheck__(cls, x): return cls.__name__
class A3(metaclass=M3):
    y = 5
print(A3.__name__)
print(A3.h())
print(A3.g())
print(A3.f())
