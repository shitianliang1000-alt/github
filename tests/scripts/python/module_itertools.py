from itertools import *
import itertools, functools, operator
from functools import *
from operator import itemgetter, attrgetter, methodcaller
print(list(chain([1], (2, 3), "ab")), list(chain.from_iterable([[1], [2, 3]])), list(islice(count(5, 2), 4)), list(islice("abcdef", 1, None, 2)), list(islice("abc", 2)))
print(list(accumulate([1, 2, 3, 4])), list(accumulate([3, 1, 2], max)), list(accumulate([1, 2], initial=10)), list(accumulate([])))
rows = [("a", 1), ("a", 2), ("b", 3), ("a", 4)]
print([(k, list(v)) for k, v in groupby(rows, key=lambda r: r[0])], [k for k, g in groupby("aabbca")], [len(list(g)) for k, g in groupby([1, 1, 2])])
gs = groupby("aab"); k, g1 = next(gs); k2, g2 = next(gs); print(k, k2, list(g1), list(g2))
print(list(product("ab", [1, 2])), list(product([0, 1], repeat=2)), list(product()), list(product("ab", [])))
print(list(permutations([1, 2, 3])), list(permutations("abc", 2)), list(permutations([], 0)), list(permutations([1], 2)))
print(list(combinations("abcd", 2)), list(combinations([1, 2], 0)), list(combinations([1, 2], 3)), list(combinations_with_replacement("ab", 3)))
print(list(zip_longest([1, 2, 3], "ab", fillvalue="-")), list(zip_longest()), list(pairwise([1, 2, 3])), list(pairwise([1])), list(batched("abcdefg", 3)))
print(list(takewhile(lambda x: x < 3, [1, 2, 3, 1])), list(dropwhile(lambda x: x < 3, [1, 2, 3, 1])), list(filterfalse(lambda x: x % 2, range(6))), list(filterfalse(None, [0, 1, ""])))
print(list(starmap(pow, [(2, 3), (3, 2)])), list(compress("abcd", [1, 0, 1, 1])), list(repeat(7, 3)), list(islice(cycle("ab"), 5)), count(3), repeat(5), repeat(5, 2), count(1, 0.5))
a, b, c = tee([1, 2, 3], 3); print(next(a), next(a), list(b), list(a), list(c))
for f in (lambda: islice([1], -1), lambda: list(batched([1], 0)), lambda: islice([1], 0, 1, 0), lambda: chain(5), lambda: list(chain(5)), lambda: groupby(5), lambda: combinations([1], -1)):
    try: r = f(); print(type(r).__name__)
    except Exception as e: print(type(e).__name__, e)
print(reduce(lambda a, b: a * b, [1, 2, 3, 4]), reduce(operator.add, [[1], [2]], [0]))
try: reduce(operator.add, [])
except TypeError as e: print(e)
half = partial(operator.truediv, 1); print(half(4), partial(int, base=2)("101"), partial(int, base=2), partial(partial(max, 1), 5).args)
@lru_cache(maxsize=None)
def fib(n):
    "Fibonacci"
    return n if n < 2 else fib(n - 1) + fib(n - 2)
print(fib(80), fib.cache_info(), fib.__name__, fib.__doc__, fib.__wrapped__(3)); fib.cache_clear(); print(fib.cache_info())
@lru_cache(maxsize=2)
def sq(x): print("sq", x); return x * x
sq(1); sq(2); sq(1); sq(3); sq(2); print(sq.cache_info(), sq.cache_parameters())
@cache
def f3(a, *, b=1): return a + b
print(f3(1), f3(1, b=2), f3(1), f3.cache_info())
@lru_cache
def f4(x): return x
print(f4(3), f4.cache_info())
def deco(f):
    @wraps(f)
    def inner(*a): return f(*a) + 1
    return inner
@deco
def g(x):
    "doc of g"
    return x
print(g(1), g.__name__, g.__doc__, g.__wrapped__(1))
print(sorted([5, 3, 11], key=cmp_to_key(lambda a, b: b - a)), max([3, 4], key=cmp_to_key(lambda a, b: b - a)))
@total_ordering
class V:
    def __init__(s, n): s.n = n
    def __eq__(s, o): return s.n == o.n
    def __lt__(s, o): return s.n < o.n
print(V(1) < V(2), V(1) <= V(1), V(3) > V(2), V(2) >= V(3), V(2) >= V(2), V(1) > V(1))
class T:
    n = 0
    @cached_property
    def area(self): T.n += 1; return 42
t = T(); print(t.area, t.area, T.n, t.__dict__)
@singledispatch
def show(x): return "other"
@show.register
def _(x: int): return "int"
@show.register(list)
def _(x): return "list"
print(show(1), show([]), show("a"), show(True))
data = [{"n": "b", "p": 2}, {"n": "a", "p": 1}]
print(sorted(data, key=itemgetter("n")), itemgetter(1, 0)("xy"), attrgetter("real")(5), methodcaller("split", ",")("a,b"), itemgetter(1), attrgetter("a.b", "c"), methodcaller("f", 1, k=2))
print(operator.add(1, 2), operator.contains([1], 1), operator.mul("a", 3), operator.itemgetter(slice(1, 3))("abcd"), operator.countOf([1, 2, 1], 1), operator.indexOf([4, 5], 5), operator.is_not(1, None), operator.iadd([1], [2]))
