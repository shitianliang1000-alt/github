# The built-in functions, as Osumium core has them. osumium0 and compiled programs
# must print the same.

# text
s = "  Hello, World  "
print(trim(s), len(trim(s)))
print(upper("abc"), lower("ABC"), upper("straße"))
print(split("a,b,,c", ","), split("one two  three"), split("abc", ""))
print(join(["x", "y", "z"], "-"), join([1, 2, 3]), join([], ","))
print(replace("a-b-c", "-", "+"), replace("aaa", "a", "bb"))
print(index_of("hello", "l"), index_of("hello", "z"), index_of([5, 6, 7], 7))
print(starts_with("hello", "he"), ends_with("hello", "lo"), starts_with("hi", "hello"))
print(chars("añ日"), reverse("abc"), reverse([1, 2, 3]))
print(code_point("A"), code_point("日"), from_code_point(97), from_code_point(26085))
print(contains("hello", "ell"), contains([1, 2], 3), "ell" in "hello")
print("abc"[2], "abc"[-1], "abcdef"[2..4], "abcdef"[3..-1], "abc"[0..1])
print(split_lines("a\nb\r\nc\n"), split_lines(""))
print(str(12) + "!", str([1, "a"]), str(nil))
print(num("42"), num(" -7 "), num("1,000"))
word = "x"
print("{1 + 2} and {word}", "\{not code\}")

# lists
xs = [3, 1, 2]
push(xs, 5)
print(xs, len(xs), pop(xs), xs)
insert(xs, 1, 9)
print(xs, remove(xs, 2), xs)
print(pop(xs, 1), xs)
ys = [5, 3, 8, 1, 9, 2]
sort(ys)
print(ys, sorted([3, 2, 1]), sorted(["b", "c", "a"]))
print(first(ys), last(ys), first(ys, 2), last(ys, 2), first("abc"), last("abc"))
print(map([1, 2, 3], x => x * 10), filter([1, 2, 3, 4], x => x mod 2 == 0))
print(any([false, true]), all([true, false]), any([1, 2], x => x > 1), all([1, 2], x => x > 1))
print(sum([1, 2, 3]), sum([]), min(3, 1, 2), max([4, 9, 2]), min([7]))
print(abs(-5), abs(5), [1, 2] + [3], [1, 2] == [1, 2], [1, 2] != [2, 1])
print(1..4, 2..5, len(1..3), (1..5)[2], steps(1, 10, 3), steps(5, 1, -2))
zs = [[2, "b"], [1, "z"], [2, "a"]]
print(sorted(zs), [1, 2] < [1, 3], ["a"] < ["a", "b"])
nums = []
for i in 1..5 {
  push(nums, i * i)
}
print(nums, nums[2..3], nums[-2..-1])
for i, x in ["a", "b"] {
  print(i, x)
}

# maps
m = {b: 2, a: 1}
m.c = 3
m["d"] = 4
print(m, keys(m), values(m), len(m))
print(has(m, "a"), has(m, "z"), get(m, "a"), get(m, "z"), get(m, "z", 0))
print(remove(m, "b"), m, remove(m, "nope"))
for k, v in {x: 1, y: 2} {
  print(k, v)
}
print({a: 1, b: [2]} == {b: [2], a: 1}, {a: 1} == {a: 2}, "a" in m, "q" in m)
counts = {}
for w in split("the cat the dog the end") {
  counts[w] = get(counts, w, 0) + 1
}
print(counts)

# numbers
print(7 mod 3, -7 mod 3, 7 mod -3, 6 / 3, -6 / 3, 2 ^ 10, 3 ^ 0)
big = 2 ^ 64
print(big, big + 1, big - 1, -big, big * big, big / 2 ^ 32, big mod 1000007)
print(big > 2 ^ 63, 2 ^ 63 == 2 ^ 63, 0 - 2 ^ 70 < 0, (2 ^ 64 - 1) / (2 ^ 32 + 1))
print(4611686018427387903 + 1, -4611686018427387904 - 1, 4611686018427387904 - 1)
print(123456789012345678901234567890 mod 97, 10 ^ 30 / 10 ^ 28)
print(hex(255), hex(0), hex(-1), hex(2 ^ 64))
print(bit_and(12, 10), bit_or(12, 10), bit_xor(12, 10), bit_not(5), bit_and(-1, 255))
print(shift_left(1, 10), shift_right(1024, 3), shift_right(-8, 1), shift_left(3, 70))
print(floor(7), 10 == 10, 10 != 11, 3 < 5, 5 <= 5, "a" < "b", "B" < "a")

# functions as values
fn twice(f, x) {
  return f(f(x))
}
fn inc(n) {
  return n + 1
}
print(twice(inc, 5), twice(x => x * 3, 2), type(inc), type(len), inc)
apply = {go: x => x + 100}
print(apply.go(1), [1, 2, 3].len(), "a-b".split("-"), 5.inc())

