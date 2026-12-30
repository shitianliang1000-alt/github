from pprint import pprint, pformat, pp, PrettyPrinter, isreadable, isrecursive, saferepr
from collections import OrderedDict, defaultdict, Counter, deque, namedtuple, ChainMap
from dataclasses import dataclass, field
from types import SimpleNamespace, MappingProxyType

@dataclass
class Item:
    name: str
    price: int = 0
    tags: list = field(default_factory=list)
    hidden: int = field(default=1, repr=False)

P = namedtuple("P", "x y")
data = {"name": "a rather long name for this", "numbers": list(range(30)), "nested": {"b": (1, 2), "a": {3, 1, 2}},
        "text": "The quick brown fox jumps over the lazy dog, again and again, until the line is full."}
pprint(data)
pprint(data, width=40, compact=True)
pprint(data, indent=4, width=60, sort_dicts=False)
pp({"z": 1, "a": 2})
pprint([Item("x", 5, ["long tag"] * 6), Item("y")])
pprint([OrderedDict(b=1, a=2), defaultdict(int, {"k": 1}), Counter("hello"), deque(range(5)), P(1, 2),
        ChainMap({"a": 1}, {"b": 2}), SimpleNamespace(a=1, b="x" * 70), MappingProxyType({"q": 1})], width=50)
a = [1]
a.append(a)
print(pformat(a).split(" id=")[0], isrecursive(a), isreadable(a), isreadable({"a": 1}), saferepr({"b": 1, "a": 2}))
print(pformat({"a": {"b": {"c": {"d": 1}}}}, depth=2), pformat(1234567, underscore_numbers=True),
      pformat(b"bytes " * 20), pformat("a\nb" * 30, width=50), pformat({(1, "a"): 1, 2: 3, None: 4}), sep="\n")
print(PrettyPrinter(width=20).pformat([["aaaaaaaa", "bbbbbbbb"], ["cccccccc"]]))
