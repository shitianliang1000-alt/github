# raw
# A number with a point in base 10, with as many digits as somebody wants
# to see: every number with a point is exactly some decimal, and this file
# works out its digits one group after the other and rounds them once, to
# the nearest, and from the middle to an even last digit. printf of C and
# the formats of Python need this.
#
# What the functions find is in DIGITS (one byte for each digit, COUNT of
# them), and the number is 0.d1d2d3… times 10^POINT. When it has fewer digits
# than wanted, the rest are zeros.

import "core"

let MOST_DIGITS = 1600
# A part of the number is a whole number in groups of 32 bits, lowest first.
let MOST_GROUPS = 40
let TWO_52 = 4503599627370496
let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
let GROUP = 4294967296
let BILLION = 1000000000

var DIGITS = 0
var COUNT = 0
var POINT = 0
# What is after the digits found so far: a fraction in LEFT groups at REST.
var REST = 0
var LEFT = 0

fn ready() {
  if DIGITS == 0 {
    DIGITS = core.alloc(MOST_DIGITS) + 8
    REST = core.alloc(4 * MOST_GROUPS)
  }
  COUNT = 0
  POINT = 0
  LEFT = 0
}

# Finds the digits before the point, and leaves the rest in REST. `b` has no
# sign and is a number.
fn start(b) {
  ready()
  m = bit_and(b, TWO_52 - 1)
  e = shift_right(b, 52)
  if e == 0 {
    e = 1
  } else {
    m += TWO_52
  }
  e -= 1075
  if m == 0 {
    return 0
  }
  if e >= 0 {
    if e <= 10 {
      whole_digits(shift_left(m, e))
    } else {
      large_digits(m, e)
    }
    return 0
  }
  k = 0 - e
  if k < 53 {
    whole_digits(shift_right(m, k))
    m = bit_and(m, shift_left(1, k) - 1)
  }
  if m == 0 {
    return 0
  }
  # m / 2^k as groups of 32 bits after the point.
  LEFT = (k + 31) / 32
  mem_fill(REST, 0, 4 * LEFT)
  up = 32 * LEFT - k
  # m has at most 53 bits, and moves by fewer than 32.
  low = shift_left(bit_and(m, GROUP - 1), up)
  high = shift_left(shift_right(m, 32), up) + shift_right_u(low, 32)
  store32(REST, low)
  if LEFT > 1 {
    store32(REST + 4, high)
  }
  if LEFT > 2 {
    store32(REST + 8, shift_right(high, 32))
  }
}

# The digits of a whole number below 2^63.
fn whole_digits(n) {
  if n == 0 {
    return 0
  }
  k = 1
  ten = 10
  while k < 19 and ten <= n {
    ten = ten * 10
    k += 1
  }
  i = k
  while i > 0 {
    i -= 1
    store8(DIGITS + i, n mod 10)
    n = n / 10
  }
  COUNT = k
  POINT = k
}

# The digits of m * 2^e, for one that needs more than 63 bits.
fn large_digits(m, e) {
  n = shift_right(e, 5)
  up = bit_and(e, 31)
  mem_fill(REST, 0, 4 * n)
  low = shift_left(bit_and(m, GROUP - 1), up)
  high = shift_left(shift_right(m, 32), up) + shift_right_u(low, 32)
  store32(REST + 4 * n, low)
  store32(REST + 4 * n + 4, high)
  store32(REST + 4 * n + 8, shift_right(high, 32))
  n += 3
  while n > 0 and load32(REST + 4 * n - 4) == 0 {
    n -= 1
  }
  # Divides by 10^9 again and again: what is left each time is the next
  # nine digits, from the end on.
  place = DIGITS + MOST_DIGITS - 16
  end = place
  while n > 0 {
    rest = 0
    i = n
    while i > 0 {
      i -= 1
      x = shift_left(rest, 32) + load32(REST + 4 * i)
      store32(REST + 4 * i, x / BILLION)
      rest = x mod BILLION
    }
    while n > 0 and load32(REST + 4 * n - 4) == 0 {
      n -= 1
    }
    repeat 9 {
      place -= 1
      store8(place, rest mod 10)
      rest = rest / 10
    }
  }
  while load8(place) == 0 {
    place += 1
  }
  COUNT = end - place
  POINT = COUNT
  mem_copy(DIGITS, place, COUNT)
}

# The next digits after the point, up to nine.
fn more_digits(n) {
  ten = 10
  k = 1
  while k < n and k < 9 {
    ten = ten * 10
    k += 1
  }
  over = 0
  for i in 0..<LEFT {
    x = load32(REST + 4 * i) * ten + over
    store32(REST + 4 * i, x)
    over = shift_right(x, 32)
  }
  # The lowest groups become 0 one after the other.
  skip = 0
  while skip < LEFT and load32(REST + 4 * skip) == 0 {
    skip += 1
  }
  if skip > 0 {
    LEFT -= skip
    for i in 0..<LEFT {
      store32(REST + 4 * i, load32(REST + 4 * (i + skip)))
    }
  }
  i = k
  while i > 0 {
    i -= 1
    store8(DIGITS + COUNT + i, over mod 10)
    over = over / 10
  }
  COUNT += k
}

# Leaves n of the digits, rounded.
fn cut(n) {
  if n >= COUNT {
    return 0
  }
  if n < 0 {
    COUNT = 0
    return 0
  }
  next = load8(DIGITS + n)
  up = next > 5
  if next == 5 {
    up = LEFT > 0
    i = n + 1
    while up == 0 and i < COUNT {
      up = load8(DIGITS + i) != 0
      i += 1
    }
    if up == 0 and n > 0 {
      up = bit_and(load8(DIGITS + n - 1), 1)
    }
  }
  COUNT = n
  if up == 0 {
    return 0
  }
  i = n - 1
  while i >= 0 and load8(DIGITS + i) == 9 {
    store8(DIGITS + i, 0)
    i -= 1
  }
  if i >= 0 {
    store8(DIGITS + i, load8(DIGITS + i) + 1)
    return 0
  }
  # 99.9 has become 100.
  i = COUNT
  while i > 0 {
    store8(DIGITS + i, load8(DIGITS + i - 1))
    i -= 1
  }
  store8(DIGITS, 1)
  COUNT += 1
  POINT += 1
}

# The digits of a number with so many places after the point.
fn fixed(b, places) {
  start(b)
  need = POINT + places + 1
  while COUNT < need and LEFT > 0 {
    more_digits(need - COUNT)
  }
  cut(POINT + places)
}

# n digits, from the first one on that is not 0.
fn exact(b, n) {
  start(b)
  if COUNT == 0 {
    # Leaves out the zeros after the point.
    while LEFT > 0 and COUNT == 0 {
      more_digits(9)
      skip = 0
      while skip < COUNT and load8(DIGITS + skip) == 0 {
        skip += 1
      }
      POINT -= skip
      COUNT -= skip
      mem_copy(DIGITS, DIGITS + skip, COUNT)
    }
  }
  while COUNT <= n and LEFT > 0 {
    more_digits(n + 1 - COUNT)
  }
  cut(n)
}

fn digit(i) {
  if i < 0 or i >= COUNT {
    return 0
  }
  return load8(DIGITS + i)
}
