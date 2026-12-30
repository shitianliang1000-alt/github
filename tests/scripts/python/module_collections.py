from collections import *
import collections
d = defaultdict(int); d["a"] += 5; d["b"] += 1; print(d, d["z"], len(d), d.default_factory)
g = defaultdict(list)
for k, v in [("x", 1), ("y", 2), ("x", 3)]: g[k].append(v)
print(g, dict(g), sorted(g.items()), g.copy() == g, type(g))
try: defaultdict(5)
except TypeError as e: print(e)
c = Counter("abracadabra"); print(c, c.most_common(2), c["q"], c.total(), list(c.elements())[:5])
c.update("aaa"); c.subtract({"b": 5}); print(c, +c, -c, c & Counter("ab"), c | Counter("zz"), c - Counter("a"), c + Counter("b"))
print(Counter(a=1, b=2) == Counter(b=2, a=1), Counter(a=1) <= Counter(a=2), Counter())
c = Counter(["東京", "大阪", "東京"]); print(c, c.most_common(1)[0][0])
o = OrderedDict([("b", 1), ("a", 2)]); o["c"] = 3; o.move_to_end("b"); print(o, o.popitem(), o.popitem(last=False), o)
o.move_to_end("a"); print(OrderedDict(), OrderedDict(a=1) == {"a": 1}, OrderedDict(a=1, b=2) == OrderedDict(b=2, a=1), list(reversed(OrderedDict(a=1, b=2))))
q = deque([1, 2, 3], maxlen=3); q.append(4); q.appendleft(0); print(q, q[0], q[-1], len(q), 2 in q, list(q), q.maxlen)
q = deque(range(6)); q.rotate(2); print(q); q.rotate(-3); print(q, q.popleft(), q.pop(), q, q.index(5), q.count(5)); q.extendleft([7, 8]); q.insert(1, 9); q.remove(9); q.reverse(); print(q)
q[1] = "k"; del q[0]; print(q, q == deque(q), q < deque([9]), q + deque([1]), q * 2)
for bad in ("deque().pop()", "q[99]", "q.remove(77)", "q.index(77)"):
    try: {"deque().pop()": lambda: deque().pop(), "q[99]": lambda: q[99], "q.remove(77)": lambda: q.remove(77), "q.index(77)": lambda: q.index(77)}[bad]()
    except Exception as e: print(type(e).__name__, e)
P = namedtuple("Point", "x y"); p = P(1, y=2); print(p, p.x, p[1], p == (1, 2), p._asdict(), p._replace(x=9), P._fields, P._make([3, 4]), P.__name__, P.__doc__)
x, y = p; print(x + y, isinstance(p, tuple), hash(p) == hash((1, 2)), len(p), {p: 1}[P(1, 2)])
E3 = namedtuple("E3", ["name", "price", "tax"], defaults=[0.1]); print(E3("a", 5), E3._field_defaults, E3("a", 5).tax)
class Item(namedtuple("Item", "name price")):
    def total(self, n): return self.price * n
print(Item("tea", 300).total(3), Item("tea", 300))
for f in (lambda: P(1), lambda: P(1, 2, 3), lambda: P(1, z=3), lambda: P(1, 2, x=3), lambda: namedtuple("a b", "x"), lambda: namedtuple("A", "x x"), lambda: namedtuple("A", "_x"), lambda: namedtuple("A", "class"), lambda: P(), lambda: E3(), lambda: p._replace(q=1), lambda: P._make([1])):
    try: print(f())
    except Exception as e: print(type(e).__name__, e)
try: p.x = 5
except AttributeError as e: print(e)
m = ChainMap({"a": 1}, {"a": 2, "b": 3}); print(m, m["a"], m["b"], dict(m), len(m), list(m), "b" in m, m.get("q", 0)); m["c"] = 5; print(m.maps, m.new_child({"z": 1})["c"], m.parents)
class U(UserDict):
    def __setitem__(self, k, v): super().__setitem__(k.lower(), v)
u = U(A=1); u["B"] = 2; print(u, u["a"], len(u), list(u.items()), "b" in u)
print(UserList([3, 1]) + [2], sorted(UserList([3, 1])), UserString("abc").upper(), UserString("a") + "b")
print(sum(Counter(a=2, b=3).values()), max(Counter("aab"), key=Counter("aab").get))
