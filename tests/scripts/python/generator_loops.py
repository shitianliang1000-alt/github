def a(items):
    for x in items:
        if x > 2:
            yield x
            break
    yield "end"
def b(items):
    for x in items:
        if x > 2:
            yield x
            break
    yield from items
def c(items):
    for x in items:
        if not x < 3:
            yield x
            break
        print("on", x)
    yield from items
def d(items):
    for x in items:
        if x > 2:
            break
    yield from items
class S:
    def go(self, p, items):
        for x in items:
            if not p(x):
                yield x
                break
        yield from items
print(list(a([1, 2, 3, 1])), list(b(iter([1, 2, 3, 1]))), list(c(iter([1, 2, 3, 1]))), list(d(iter([1, 2, 3, 1]))))
print(list(S().go(lambda x: x < 3, iter([1, 2, 3, 1]))))
def e(p, items):
    for x in items:
        if not p(x):
            yield x
            break
    yield from items
print(list(e(lambda x: x < 3, iter([1, 2, 3, 1]))))
def f(p, items):
    for x in items:
        if not p(x):
            yield x
            break
    yield 0
print(list(f(lambda x: x < 3, iter([1, 2, 3, 1]))))
def g(p, items):
    for x in items:
        if not p(x):
            print("in", x)
            break
    yield 0
print(list(g(lambda x: x < 3, iter([1, 2, 3, 1]))))
def h(p, items):
    for x in items:
        if p(x) == False:
            print("in", x)
            break
    return 0
print(h(lambda x: x < 3, iter([1, 2, 3, 1])))
