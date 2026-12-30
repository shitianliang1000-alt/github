# Whole numbers around the places where one no longer fits in a machine word,
# or in half of one. Each line shows a number made from all the results.
let VALUES = [
  0, 1, -1, 2, -2, 3, -3, 7, -7, 8, 10, 63, -64, 1000, 2147483647, 2147483648,
  2147483649, -2147483648, -2147483649, 4294967296, 1099511627777,
  1152921504606846976, 2305843009213693951, 2305843009213693952,
  -2305843009213693952, -2305843009213693953, 4611686018427387902,
  4611686018427387903, 4611686018427387904, -4611686018427387903,
  -4611686018427387904, -4611686018427387905, 9223372036854775807,
  9223372036854775808, -9223372036854775808, 18446744073709551616
]

fn mix(total, result) {
  if type(result) == "bool" {
    if result {
      result = 5
    } else {
      result = 11
    }
  }
  return (total * 31 + result) mod 1000003
}

fn pairs(name, f) {
  total = 7
  for a in VALUES {
    for b in VALUES {
      total = mix(total, f(a, b))
    }
  }
  print(name, total)
}

fn each(name, fs) {
  totals = []
  for f in fs {
    total = 7
    for a in VALUES {
      total = mix(total, f(a))
    }
    push(totals, total)
  }
  print(name, totals)
}

fn divide(a, b) {
  if b == 0 {
    return -1
  }
  if a mod b != 0 {
    return a mod b
  }
  return a / b
}

fn halve(a) {
  if a mod 2 == 0 {
    return a / 2
  }
  return 0
}

fn fifth(a) {
  if a mod 5 == 0 {
    return a / 5
  }
  return 0
}

fn change(a) {
  x = a
  x += 1
  x *= 3
  x -= 7
  x = -x
  return x ^ 2
}

pairs("+", (a, b) => a + b)
pairs("-", (a, b) => a - b)
pairs("*", (a, b) => a * b)
pairs("/ mod", divide)
pairs("<", (a, b) => a < b)
pairs("<=", (a, b) => a <= b)
pairs(">", (a, b) => a > b)
pairs(">=", (a, b) => a >= b)
pairs("==", (a, b) => a == b)
pairs("!=", (a, b) => a != b)

each("+ known", [
  a => a + 0, a => a + 1, a => 1 + a, a => a + -1, a => a + 1000,
  a => a + 4611686018427387903, a => a + 4611686018427387904
])
each("- known", [
  a => a - 0, a => a - 1, a => 1 - a, a => a - -1, a => 0 - a, a => -a,
  a => a - 4611686018427387903, a => 4611686018427387904 - a
])
each("* known", [
  a => a * 0, a => a * 1, a => a * -1, a => a * 2, a => 3 * a, a => a * -8,
  a => a * 1000, a => a * 4611686018427387903, a => 4611686018427387904 * a
])
each("mod known", [
  a => a mod 1, a => a mod 2, a => a mod 3, a => a mod 1024, a => a mod 1000,
  a => a mod -3, a => a mod 4611686018427387903, a => a mod 4611686018427387904
])
each("/ known", [a => a / 1, halve, fifth])
each("< known", [
  a => a < 0, a => a <= 7, a => a > -1, a => a >= 1000, a => 7 < a,
  a => a == 7, a => a != -1, a => a < 4611686018427387904,
  a => -4611686018427387904 <= a, a => 0 <= a and a <= 2147483648
])
each("changing", [change])
