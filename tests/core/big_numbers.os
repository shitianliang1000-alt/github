# Large whole numbers. Products, quotients and texts are worked out in other
# ways from some sizes on, so this tries numbers of many sizes.
let PRIME = 1000000007

fn check(k) {
  a = 3 ^ (20 * k) + 7 ^ k
  b = 5 ^ (9 * k) - 2 ^ k
  p = a * b
  text = str(p)
  print(k, len(str(a)), len(str(b)), len(text), text[1..12], text[-12..-1])
  print(" ", p mod PRIME, a * a mod PRIME, (a + b) mod PRIME, (b - a) mod PRIME)
  print(" ", p / a == b, p / b == a, (p + b - 1) mod b == b - 1, (0 - p - 1) mod a == a - 1)
  print(" ", (p - p mod PRIME) / PRIME mod 1000003, a mod b mod PRIME, num(text) == p)
  print(" ", shift_left(a, k) == a * 2 ^ k, shift_right(p, k) mod PRIME, shift_right(-p, 5 * k) mod PRIME)
}

for k in [1, 2, 3, 7, 20, 39, 40, 41, 61, 100, 130, 300, 517, 1000] {
  check(k)
}

# All ones and long rows of zeros in binary.
for k in [64, 1279, 1280, 1281, 2560, 5000] {
  ones = 2 ^ k - 1
  print(k, ones * ones == 2 ^ (2 * k) - 2 ^ (k + 1) + 1, (ones * ones) mod (ones + 2), 2 ^ (3 * k) / 2 ^ k == ones + 1)
}

# Zeros in the middle and at the end of the decimal digits.
for k in [17, 18, 19, 287, 288, 289, 576, 577, 3000] {
  n = 10 ^ k
  print(k, len(str(n)), str(n + 7)[-3..-1], str(n - 1)[1..3], num(str(n * n + 1)) - 1 == n * n)
}
