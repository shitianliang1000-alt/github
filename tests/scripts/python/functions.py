def f(a, b=2, *args, c=3, **kw):
    return (a, b, args, c, kw)

print(f(1))
print(f(1, 5))
print(f(1, 5, 6, 7, c=8, d=9))
print(f(b=1, a=2))

def fact(n):
    if n <= 1:
        return 1
    return n * fact(n - 1)

print(fact(5), fact(30))

def counter():
    n = 0
    def up(k=1):
        nonlocal n
        n += k
        return n
    return up

c = counter()
c()
c(5)
print(c())
sq = lambda x: x * x
print(list(map(sq, range(5))), [sq(i) for i in range(6) if i % 2])
print({i: i * i for i in range(4)}, {i % 3 for i in range(10)})
print(list(filter(lambda x: x > 2, [1, 2, 3, 4])))
print(sum(i * i for i in range(10)))

def gen(n):
    i = 0
    while i < n:
        yield i
        i += 1
    return "end"

print(list(gen(4)))
for x in gen(3):
    print("g", x)
a, b = 1, 2
a, b = b, a
print(a, b)
(x, *y, z) = [1, 2, 3, 4, 5]
print(x, y, z)
print(f"{a} and {b:03d} {x!r:>5} {3.14159:.2f} {'q'!r}")
print("%d %s %5.1f" % (3, "abc", 2.25))
print("{} {:>4} {x}".format(1, 2, x="hey"))
print(f(*[1, 2, 3], **{"c": 4}))
