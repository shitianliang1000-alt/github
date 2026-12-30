i = 0
while i < 3 {
  print("while", i)
  i += 1
}
n = 0
repeat 4 {
  n += 1
}
print(n)
k = 0
repeat {
  k += 1
  if k == 3 {
    break
  }
}
print(k)
for x in 1..<4 {
  print("range", x)
}
for x in 3..1 {
  print("never")
}
t = true
f = false
print(t and f, t or f, not t, not f, t and not f)
if 1 < 2 and "a" < "b" {
  print("both")
}
if nil == nil {
  print("nil is nil")
}
print(type(1), type("a"), type([]), type({}), type(nil), type(true), type(print))
print(str(42) + str([1, "a"]), num("1,234"), num("42"))
