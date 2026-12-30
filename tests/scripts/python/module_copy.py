import copy
def t(f):
    try: print(repr(f()))
    except Exception as e: print(type(e).__name__, e)
a = [1, [2, 3], {"x": [4]}]; b = copy.copy(a); c = copy.deepcopy(a); a[1].append(9); a[2]["x"].append(8); print(a, b, c, b[1] is a[1], c[1] is a[1])
class P:
    def __init__(self, x): self.x = x; self.l = [1]
    def __repr__(self): return f"P({self.x}, {self.l})"
p = P([1]); q = copy.copy(p); r = copy.deepcopy(p); p.x.append(2); p.l.append(3); p.y = 1; print(p, q, r, hasattr(q, "y"), type(r))
l = [1]; l.append(l); m = copy.deepcopy(l); print(m[1] is m, m is not l)
x = [1]; y = copy.deepcopy([x, x]); print(y[0] is y[1])
class S:
    __slots__ = ("a", "b")
    def __init__(self): self.a = [1]
s = S(); u = copy.deepcopy(s); s.a.append(2); print(u.a, hasattr(u, "b"), copy.copy(s).a is s.a)
class D(dict): pass
class L(list): pass
class I(int): pass
d = D(a=[1]); d.n = 5; e = copy.deepcopy(d); d["a"].append(2); print(e, type(e), e.n, copy.copy(L([1, 2])), type(copy.copy(L())), copy.deepcopy(I(5)), type(copy.deepcopy(I(5))))
class C:
    def __copy__(self): return "copied"
    def __deepcopy__(self, memo): return "deep"
print(copy.copy(C()), copy.deepcopy([C()]), copy.copy((1, [2])), copy.deepcopy((1, [2])), copy.deepcopy({1, 2}), copy.copy("a"), copy.deepcopy(None), copy.copy(len) is len)
t(lambda: copy.copy(x for x in [])); t(lambda: copy.deepcopy(open)); t(lambda: copy.deepcopy(p.__repr__)()); t(lambda: copy.deepcopy(frozenset([(1, 2)])))
import collections, datetime
t(lambda: copy.deepcopy(collections.defaultdict(list, {"a": [1]}))); t(lambda: copy.copy(collections.Counter("aab"))); t(lambda: copy.deepcopy(collections.deque([1, [2]]))); t(lambda: copy.deepcopy(collections.OrderedDict(a=[1]))); N = collections.namedtuple("N", "a b"); t(lambda: copy.deepcopy(N(1, [2]))); t(lambda: copy.replace(N(1, 2), b=5)); t(lambda: copy.replace(datetime.date(2024, 1, 2), day=5)); t(lambda: copy.replace(5, a=1)); t(lambda: copy.deepcopy(datetime.datetime(2024, 1, 2)))
