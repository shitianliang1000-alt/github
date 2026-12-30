# scopes, closures, defaults, decorators
x = "global"
def f():
    x = "local"
    def g():
        nonlocal x
        x = "changed"
        def h():
            global x
            x = "new global"
        h()
        return x
    r = g()
    return r, x
print(f(), x)

def deco(fn):
    def wrapper(*args, **kwargs):
        print("call", fn.__name__, args, sorted(kwargs.items()))
        return fn(*args, **kwargs)
    wrapper.__name__ = fn.__name__
    return wrapper
@deco
def add(a, b=10, *, c=0):
    """Adds."""
    return a + b + c
print(add(1), add(1, 2), add(1, c=5), add.__name__)

def repeat(n):
    def deco(fn):
        def w(*a):
            return [fn(*a) for _ in range(n)]
        return w
    return deco
@repeat(3)
@repeat(2)
def two():
    return 2
print(two())

def d(a, l=[]):
    l.append(a)
    return l
d(1); d(2)
print(d(3), d.__defaults__)
fs = [lambda: i for i in range(3)]
print([g() for g in fs])
fs = [lambda i=i: i for i in range(3)]
print([g() for g in fs])
def outer():
    a = 1
    class C:
        b = a + 1
        def m(self):
            return a, self.b
    a = 5
    return C
print(outer()().m())
def kw(**k): return k
print(kw(a=1, **{"b": 2, "c": 3}))
def pos(a, b, /, c, *, d): return a, b, c, d
print(pos(1, 2, c=3, d=4), pos(1, 2, 3, d=4))
for call in ["pos(1, 2, 3)", "pos(a=1, b=2, c=3, d=4)"]:
    pass
for bad in [lambda: pos(1), lambda: pos(1, 2, 3, 4), lambda: pos(a=1, b=2, c=3, d=4), lambda: pos(1, 2, 3), lambda: pos(1, 2, 3, d=4, e=5), lambda: add(), lambda: add.x, lambda: (lambda a: a)(), lambda: d(), lambda: d(1, 2, 3), lambda: kw(1), lambda: d(1, a=1), lambda: f(5), lambda: pos(1, 2, 3, d=1, c=5)]:
    try:
        bad()
    except (TypeError, AttributeError) as e:
        print(type(e).__name__, e)
print(add.__doc__, deco.__doc__, f.__qualname__, outer().m.__qualname__)
def star(a, *b, **c): return a, b, c
print(star(*range(3), *[7], x=1, **{"y": 2}))
args = (1, 2)
print(star(0, *args, 5))
def rec(n): return n if n < 2 else rec(n - 1) + rec(n - 2)
print(rec(15))
i = 5
[i for i in range(3)]
print(i)
def u():
    try:
        return y
    except NameError as e:
        return str(e)
print(u())
y = 7
print(u())
del y
print(u())
print((lambda *a, k=2, **kw: (a, k, kw))(1, 2, k=3, z=4))
def ann(a: int, b: "str" = "x") -> list: return [a, b]
print(ann(1), ann.__annotations__)
def gg(n):
    if n: return gg
print(gg(0), gg(1) is gg)
print((lambda: (yield))().__class__.__name__)
import_ = 3
_ = 1; __ = 2
print(_, __, import_)
a = b = c = [1]
b.append(2)
print(a, b, c, a is c)
a, (b, c), *d = 1, (2, 3), 4, 5
print(a, b, c, d)
[a, b] = "xy"
print(a, b)
x = 1,
print(x)
x = y = 3
x += y; x *= 2; x -= 1; x //= 2; x **= 2; x %= 7; x <<= 3; x |= 1; x &= 0xff; x ^= 5; x >>= 1
print(x)
l = [1, 2, 3]
l += (4,)
l *= 2
l[0] += 10
l[1:3] = [9]
print(l)
del l[0], l[-1]
print(l)
if (n := len(l)) > 3:
    print("n", n)
print([y := 1, y ** 2], y)
print(1 if 0 else 2 if 0 else 3)
print(not 1 == 2, 1 < 2 < 3, 1 < 3 < 2, 1 == 1 != 2, 3 > 2 >= 2)
print(1 and 0 or 5, None or [], [] and 1, "" or "x")
