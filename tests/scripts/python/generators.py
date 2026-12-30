# generators
def g1():
    x = yield 1
    print("got", x)
    y = yield x
    print("got", y)
    return "done"

g = g1()
print(next(g))
print(g.send("a"))
try:
    g.send("b")
except StopIteration as e:
    print("stop", e.value)

def g2(n):
    for i in range(n):
        if i % 2 == 0:
            yield i
        else:
            for j in range(i):
                yield (i, j)
print(list(g2(5)))

def g3():
    try:
        yield 1
        yield 2
    finally:
        print("cleanup")
for x in g3():
    print(x)
g = g3()
print(next(g))
g.close()
g = g3()
next(g)
try:
    g.throw(ValueError("inside"))
except ValueError as e:
    print("thrown", e)

def g4():
    r = yield from g1()
    print("r =", r)
    yield from [10, 20]
    return 5
g = g4()
print(next(g), g.send(7), g.send(8), next(g))
try:
    next(g)
except StopIteration as e:
    print(e.value)

def g5():
    while True:
        try:
            x = yield
            print("x", x)
        except KeyError as e:
            print("key", e)
            yield "handled"
g = g5()
next(g)
g.send(1)
print(g.throw(KeyError("k")))
next(g)
g.send(3)

def fib():
    a, b = 0, 1
    while True:
        yield a
        a, b = b, a + b
f = fib()
print([next(f) for _ in range(20)])

def pairs(xs, ys):
    return ((x, y) for x in xs for y in ys if x != y)
print(list(pairs([1, 2, 3], [2, 3])))

def g6():
    a = (yield 1) + (yield 2) * (yield 3)
    print("a", a)
    c = {"k": (yield "k"), **{"z": 1}}
    print(c)
    if (yield "cond") and (yield "second"):
        print("both")
    else:
        print("not both")
    d = f"{(yield 'f')}!"
    print(d)
    return (yield "last")
g = g6()
print(next(g))
for v in [10, 20, 3, "vk", 1, 0, "text", "end"]:
    try:
        print("->", g.send(v))
    except StopIteration as e:
        print("stop", e.value)

def countdown(n):
    with open("/dev/null") as f:
        while n:
            try:
                yield n
            finally:
                n -= 1
print(list(countdown(3)))

def nested():
    def inner(x):
        yield x
        yield x * 2
    for i in range(3):
        yield from inner(i)
print(sum(nested()), max(nested()))
print(g.__next__ is not None, type(g), hasattr(g, "send"))
def e():
    raise ValueError("in gen")
    yield
try:
    list(e())
except ValueError as x:
    print(repr(x))
def stop():
    yield 1
    raise StopIteration
try:
    list(stop())
except RuntimeError as x:
    print(repr(x), repr(x.__cause__))
