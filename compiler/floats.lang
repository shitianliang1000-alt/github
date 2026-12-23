# Numbers with a point, as the 64 bits that processors keep them in: the
# sign, 11 bits for a power of 2 and 52 for the digits.

let TWO_52 = 4503599627370496

let TWO_23 = 8388608
# The bits of the one that is larger than all others.
let INFINITE = 9218868437227405312

# The bits of the number closest to n / d, for a d above 0.
fn bits_of(n, d) {
  if n == 0 {
    return 0
  }
  if n < 0 {
    return bits_of(-n, d) - 9223372036854775808
  }
  # n / d is q * 2^e, for a q from 2^52 to 2^53. The numbers closest to 0
  # have the lowest e and fewer digits.
  e = 0
  while n < d * TWO_52 and e > -1074 {
    n = n * 2
    e -= 1
  }
  while n >= d * 2 * TWO_52 {
    d = d * 2
    e += 1
  }
  rest = n mod d
  q = (n - rest) / d
  if 2 * rest > d or (2 * rest == d and q mod 2 == 1) {
    q += 1
  }
  b = (e + 1075) * TWO_52 + q - TWO_52
  if b > INFINITE {
    return INFINITE
  }
  return b
}

# The same after rounding to the 32 bits of a number that has 8 for the
# power of 2 and 23 for the digits.
fn bits_of_single(n, d) {
  if n == 0 {
    return 0
  }
  if n < 0 {
    return bits_of_single(-n, d) - 9223372036854775808
  }
  e = 0
  while n < d * TWO_23 and e > -149 {
    n = n * 2
    e -= 1
  }
  while n >= d * 2 * TWO_23 {
    d = d * 2
    e += 1
  }
  rest = n mod d
  q = (n - rest) / d
  if 2 * rest > d or (2 * rest == d and q mod 2 == 1) {
    q += 1
  }
  if e > 104 or (e == 104 and q == 2 * TWO_23) {
    return INFINITE
  }
  if e >= 0 {
    return bits_of(q * 2 ^ e, 1)
  }
  return bits_of(q, 2 ^ (0 - e))
}
