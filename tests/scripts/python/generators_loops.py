# Generators whose yields are in the else part of loops, and what they give at
# the end.
def g(env, clauses, i, items, item):
    store, _, tests = clauses[i]
    i += 1
    for x in items:
        store(env, x)
        for test in tests:
            if not test(env):
                break
        else:
            if i == len(clauses):
                yield item(env)
            else:
                yield from g(env, clauses, i, clauses[i][1](env), item)
class E: pass
def st(env, x): env.vars = x
e = E()
print(list(g(e, [(st, None, [lambda env: env.vars % 2])], 0, range(10), lambda env: env.vars)))
def g(items, tests):
    for x in items:
        for test in tests:
            if not test(x): break
        else:
            yield x
print(list(g(range(6), [lambda v: v % 2])))
def h(items, tests):
    for x in items:
        for test in tests:
            if test(x): continue
            break
        else:
            yield x
            yield -x
        yield "."
print(list(h(range(4), [lambda v: v % 2, lambda v: v > 1])))
def a(n):
    i = 0
    while i < n:
        i += 1
        if i == 7: break
        if i % 2: yield i
    else:
        yield "else"
        yield "again"
    yield "end"
print(list(a(3)), list(a(9)), list(a(0)))
def b(n):
    for i in range(n):
        for j in range(3):
            if i == j: break
            yield (i, j)
        else:
            for k in "xy": yield k
            else: yield "z"
        yield i
print(list(b(5)))
def c(xs):
    for x in xs:
        try:
            for y in x:
                if y < 0: break
            else:
                got = yield x
                if got: yield got
        finally:
            yield "f"
g = c([[1], [-1], [2, 3]]); print(next(g), g.send("s"), list(g))
def d():
    for x in ():
        yield 1
    else:
        x = yield 2
        print("got", x)
        return 5
def e(): r = yield from d(); print("r", r)
g = e(); print(next(g))
try: g.send("v")
except StopIteration as s: print("stop", s.value)
print([*(x for x in b(2))])
def e():
    r = yield 1
g = e(); next(g)
try: g.send("v")
except StopIteration as s: print("stop", s.value, s.args)
def e():
    r = yield 1
    print("r")
g = e(); next(g)
try: g.send("v")
except StopIteration as s: print("stop", s.value, s.args)
def e2(): r = yield from e(); print("r", r)
g = e2(); print(next(g))
try: g.send("v")
except StopIteration as s: print("stop", s.value)
def e3():
    r = yield from e()
g = e3(); print(next(g))
try: g.send("v")
except StopIteration as s: print("stop", s.value)
def f(): yield 1
g = f(); print(g.__name__, g.__qualname__); g.__name__ = "x"; print(g.__name__, g.__qualname__, f().__name__)
try: g.__name__ = 5
except TypeError as e: print(e)
