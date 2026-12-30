from functools import reduce

def compose(f, g):
    return lambda x: f(g(x))

numbers = list(map(lambda x: (x * 7919) % 1000003, range(1, 1000001)))
step = compose(lambda x: x + 1, lambda x: x * 3)
print(sum(map(lambda x: step(x), numbers)))
print(len(list(filter(lambda x: x % 3 == 0, numbers))))
print(reduce(lambda a, b: (a + b) % 1000007, numbers, 0))
print(sorted(numbers, key=lambda x: x % 1000)[:3])
