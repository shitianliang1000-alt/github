print("hello", 1, 2.5, None, True, [1, 2, "x"], (1,), {"a": 1})
x = 5
y = x * 3 - 2
print(x, y, x / y, x // 2, x % 3, x ** 10, -x, +x, ~x)
print(2 ** 100, 10 ** 20 // 7, 7 // -2, 7 % -2, -7 // 2, -7 % 2)
s = "abc" + "def"
print(s, len(s), s[0], s[-1], s[1:4], s[::-1], s * 2)
a = [3, 1, 2]
a.append(10)
print(a, a[0], a[-1], sorted(a), sum(a), max(a), min(a))
a[1] = 7
print(a, 7 in a, 8 in a, 8 not in a)
d = {"one": 1, "two": 2}
d["three"] = 3
for k in d:
    print(k, d[k])
for k, v in d.items():
    print(k, "=", v)
if x > 3 and y < 100 or not x:
    print("yes")
elif x == 1:
    print("one")
else:
    print("no")
i = 0
while i < 5:
    i += 1
    if i == 2:
        continue
    if i == 4:
        break
    print("i", i)
else:
    print("never")
for i in range(3):
    print(i, end=" ")
print()
for i in range(10, 0, -3):
    print(i, end=",")
else:
    print("done")
