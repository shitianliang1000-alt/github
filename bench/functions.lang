# Functions as values: map, filter and sum over a million numbers, and sorting
# with a key.
fn compose(f, g) {
  return x => f(g(x))
}

numbers = map(1..1000000, x => (x * 7919) mod 1000003)
step = compose(x => x + 1, x => x * 3)
print(sum(map(numbers, x => step(x))))
print(len(filter(numbers, x => x mod 3 == 0)))
print(reduce(numbers, (a, b) => (a + b) mod 1000007, 0))
print(first(sorted(numbers, x => x mod 1000), 3))
