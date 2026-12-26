fn add(a, b) {
  return a + b
}
fn sign(x) {
  if x > 0 {
    "positive"
  } else if x < 0 {
    "negative"
  } else {
    "zero"
  }
}
fn nothing() {
}
fn fact(n) {
  if n <= 1 {
    return 1
  }
  n * fact(n - 1)
}
print(add(2, 3), sign(5), sign(-1), sign(0), nothing(), fact(25))
print(early(1), later())
fn early(x) {
  x * 100
}
fn later() {
  "defined after use"
}
count = 0
fn bump() {
  count = count + 1
}
bump()
bump()
print(count)
fn local() {
  var count = 99
  count
}
print(local(), count)
double = x => x * 2
pair = (a, b) => [a, b]
print(double(21), pair(1, 2), (x => x + 1)(1))
fn apply(f, x) {
  f(x)
}
print(apply(double, 4), apply(sign, -3))
print([1, 2, 3].len, "abc".upper(), [3, 1].sorted())
