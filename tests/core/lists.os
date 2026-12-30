xs = [3, 1, 2]
push(xs, 5)
print(xs, len(xs), xs[1], xs[-1], xs[2..3], xs[-2..-1])
xs[1] = 30
xs[-1] += 1
print(xs, pop(xs), xs)
insert(xs, 1, 0)
print(xs, remove(xs, 2), xs)
print([1, 2] + [3], [1, [2, 3]] == [1, [2, 3]], [1] == [1, 2], 2 in [1, 2])
for x in xs {
  print("item", x)
}
for i, x in ["a", "b"] {
  print(i, x)
}
ys = []
for i in 1..5 {
  if i == 2 {
    continue
  }
  if i == 4 {
    break
  }
  push(ys, i * i)
}
print(ys, 1..3, 2..4, first([7, 8]), last([7, 8]))
zs = [1, 2, 3]
for z in zs {
  push(zs, z)
}
print(zs)
print(map([1, 2, 3], x => x * 10), filter([1, 2, 3, 4], x => x mod 2 == 0))
print(sorted([3, 1, 2]), sorted(["b", "a"]), sum([1, 2, 3]))
print(any([1, 2], x => x > 1), all([1, 2], x => x > 1))
