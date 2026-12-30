# raw
# Numbers that are not whole: exact fractions, and approximate numbers.
#
#   fraction     +8 the number above the line, +16 the one below it: whole
#                numbers (Osumium values) without a common divisor, the lower
#                one 2 or more
#   approximate  a number with a point as processors have it, in 64 bits: the
#                sign, 11 bits for a power of 2, and 52 for the digits. Most
#                are kept in the value itself (core.pack); the others are
#                objects, +8 the 64 bits.
#
# Arithmetic with fractions is exact. With an approximate number the result
# is approximate. In this file "bits" are the 64 bits of an approximate
# number; the functions in math.os take and return them too.

import "big"
import "core"
import "math"

let T_BIG = 6
let T_FRACTION = 8
let T_FLOAT = 9
# Whole numbers as Osumium values.
let ZERO = 1
let ONE = 3
let TWO = 5
let TEN = 21
let TWO_52 = 4503599627370496
# The bits of infinity, and those that are not the sign.
let INFINITY = 0x7FF0000000000000
let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
# How many digits are shown: of an approximate number, or a fraction that
# goes on for ever; and at most of a fraction that ends.
let SHOWN = 12
let MOST_SHOWN = 30
# The powers of 10 up to this one fit in 64 bits, and approximate numbers
# have them without an error.
let MOST_EXACT = 18
# No power of a number may have more bits than about this.
let MOST_BITS = 8000000
# The longest lower part of an exact number, in bits: about 1000 digits.
let LONGEST = 3322

# A second result: the power of 2 of `parts` and that of 10 of `digits`.
var POWER = 0

# ---------------------------------------------------------------- whole numbers

fn both_small(a, b) {
  return bit_and(bit_and(a, b), 1) == 1
}

fn below_zero(v) {
  if bit_and(v, 1) == 1 {
    return v < 1
  }
  return big.neg_of(v) == 1
}

fn without_sign(v) {
  if below_zero(v) {
    return core.op_neg(v)
  }
  return v
}

# a / b, when b divides a.
fn quotient(a, b) {
  if both_small(a, b) {
    return core.number(core.untag(a) / core.untag(b))
  }
  return big.divide(a, b)
}

# The largest whole number that divides both.
fn common(a, b) {
  while not both_small(a, b) {
    if b == ZERO {
      return without_sign(a)
    }
    big.divide(a, b)
    a = b
    b = big.REM
  }
  return core.number(common_small(core.untag(a), core.untag(b)))
}

fn common_small(x, y) {
  while y != 0 {
    rest = x mod y
    x = y
    y = rest
  }
  if x < 0 {
    return 0 - x
  }
  return x
}

# How many bits a whole number has, without its sign.
fn length(v) {
  if bit_and(v, 1) == 1 {
    n = core.untag(v)
    if n < 0 {
      n = 0 - n
    }
    return 64 - leading_zeros(n)
  }
  n = big.size(v)
  return 32 * n + 32 - leading_zeros(big.digit(v, n - 1))
}

# 10^n.
fn ten_to(n) {
  if n <= 18 {
    return core.small(plain_ten_to(n))
  }
  return power_of_whole(TEN, n)
}

fn plain_ten_to(n) {
  p = 1
  repeat n {
    p = p * 10
  }
  return p
}

fn power_of_whole(x, n) {
  r = ONE
  while n > 0 {
    if bit_and(n, 1) == 1 {
      r = core.op_mul(r, x)
    }
    n = shift_right(n, 1)
    if n > 0 {
      x = core.op_mul(x, x)
    }
  }
  return r
}

# ---------------------------------------------------------------- fractions

fn is_fraction(v) {
  return core.is_obj(v, T_FRACTION)
}

# The two parts of a fraction or a whole number.
fn above(v) {
  if is_fraction(v) {
    return load(v + 8)
  }
  return v
}

fn below_line(v) {
  if is_fraction(v) {
    return load(v + 16)
  }
  return ONE
}

# n / d for a d above 0, without a common divisor.
fn fraction(n, d) {
  if d == ONE {
    return n
  }
  f = core.alloc(24)
  store32(f, T_FRACTION)
  store32(f + 4, 0)
  store(f + 8, n)
  store(f + 16, d)
  return f
}

# The result of a calculation. A fraction whose lower part has grown past
# LONGEST becomes approximate: such numbers come up only in long repeated
# calculations, and keeping them exact would make those slower and slower.
# One that would be 0 or infinity then stays as it is.
fn settle(v) {
  if is_fraction(v) and bit_and(below_line(v), 1) == 0 and length(below_line(v)) > LONGEST {
    b = closest(above(v), below_line(v))
    if is_finite(b) and bit_and(b, ALL_BUT_SIGN) != 0 {
      return core.pack(b)
    }
  }
  return v
}

# n / d for any whole numbers; d is not 0.
fn ratio(n, d) {
  if below_zero(d) {
    n = core.op_neg(n)
    d = core.op_neg(d)
  }
  g = common(n, d)
  if g != ONE {
    n = quotient(n, g)
    d = quotient(d, g)
  }
  return fraction(n, d)
}

fn add_exact(a, b) {
  n = above(a)
  d = below_line(a)
  m = above(b)
  e = below_line(b)
  if both_small(bit_and(n, d), bit_and(m, e)) {
    if core.bits_of(n) < 31 and core.bits_of(d) < 31 and core.bits_of(m) < 31 and core.bits_of(e) < 31 {
      # Nothing here gets too large for 64 bits.
      x = core.untag(d)
      y = core.untag(e)
      if x == y {
        n = core.untag(n) + core.untag(m)
      } else {
        n = core.untag(n) * y + core.untag(m) * x
        x = x * y
      }
      g = common_small(n, x)
      return fraction(core.small(n / g), core.small(x / g))
    }
  }
  if d == e {
    return ratio(core.op_add(n, m), d)
  }
  return ratio(core.op_add(core.op_mul(n, e), core.op_mul(m, d)), core.op_mul(d, e))
}

fn mul_exact(a, b) {
  n = above(a)
  d = below_line(a)
  m = above(b)
  e = below_line(b)
  if n == ZERO or m == ZERO {
    return ZERO
  }
  g = common(n, e)
  if g != ONE {
    n = quotient(n, g)
    e = quotient(e, g)
  }
  g = common(m, d)
  if g != ONE {
    m = quotient(m, g)
    d = quotient(d, g)
  }
  return fraction(core.op_mul(n, m), core.op_mul(d, e))
}

fn neg_exact(v) {
  return fraction(core.op_neg(above(v)), below_line(v))
}

# 1 / v; v is not 0.
fn turned(v) {
  n = below_line(v)
  d = above(v)
  if below_zero(d) {
    return fraction(core.op_neg(n), core.op_neg(d))
  }
  return fraction(n, d)
}

# The largest whole number that is not above n / d, for a d above 0.
fn floor_of(n, d) {
  if both_small(n, d) {
    x = core.untag(n)
    y = core.untag(d)
    q = x / y
    if x mod y < 0 {
      q -= 1
    }
    return core.number(q)
  }
  q = big.divide(n, d)
  if big.REM != ZERO and below_zero(big.REM) {
    return core.op_sub(q, ONE)
  }
  return q
}

fn compare_exact(a, b) {
  d = below_line(a)
  e = below_line(b)
  if d == e {
    return compare_whole(above(a), above(b))
  }
  return compare_whole(core.op_mul(above(a), e), core.op_mul(above(b), d))
}

fn compare_whole(a, b) {
  if both_small(a, b) {
    return (a > b) - (a < b)
  }
  return big.compare(a, b)
}

# v^n for a fraction or a whole number v and a plain n.
fn power_exact(v, n) {
  if n == 0 {
    return ONE
  }
  if v == ZERO {
    if n < 0 {
      core.fail(said("math"), said("division by zero"), 0)
    }
    return ZERO
  }
  m = n
  if n < 0 {
    m = 0 - n
  }
  size = length(above(v))
  more = length(below_line(v))
  if more > size {
    size = more
  }
  if size > 1 and (m > MOST_BITS or size * m > MOST_BITS) {
    core.rt_too_large()
  }
  if size == 1 {
    # 1 or -1.
    m = bit_and(m, 1) + 2
  }
  r = fraction(power_of_whole(above(v), m), power_of_whole(below_line(v), m))
  if n < 0 {
    return turned(r)
  }
  return r
}

# The k-th root of a whole number, or MISSING if that is not a whole number.
fn whole_root(v, k) {
  if below_zero(v) {
    if bit_and(k, 1) == 0 {
      return core.MISSING
    }
    r = whole_root(core.op_neg(v), k)
    if r == core.MISSING {
      return r
    }
    return core.op_neg(r)
  }
  if v == ZERO or v == ONE {
    return v
  }
  if k == 2 and bit_and(v, 1) == 1 {
    n = core.untag(v)
    r = truncate(square_root(to_float(n)))
    for x in r - 1..r + 1 {
      if x * x == n {
        return core.small(x)
      }
    }
    return core.MISSING
  }
  # Newton's way, from above.
  r = big.shift_up(ONE, (length(v) + k - 1) / k)
  while true {
    p = power_of_whole(r, k - 1)
    next = core.op_add(core.op_mul(r, core.small(k - 1)), big_quotient(v, p))
    next = big_quotient(next, core.small(k))
    if compare_whole(next, r) >= 0 {
      if compare_whole(core.op_mul(p, r), v) == 0 {
        return r
      }
      return core.MISSING
    }
    r = next
  }
}

fn big_quotient(a, b) {
  if both_small(a, b) {
    return core.small(core.untag(a) / core.untag(b))
  }
  return big.divide(a, b)
}

# The k-th root of an exact number, or MISSING if there is no exact one.
fn exact_root(v, k) {
  n = whole_root(above(v), k)
  if n == core.MISSING {
    return n
  }
  d = whole_root(below_line(v), k)
  if d == core.MISSING {
    return d
  }
  return fraction(n, d)
}

# ---------------------------------------------------------------- approximate numbers

fn some_approx(a, b) {
  return core.is_float(a) or core.is_float(b)
}

# The bits of the approximate number closest to any number.
fn bits_of(v) {
  if core.is_packed(v) {
    return bits(core.unpacked(v))
  }
  if bit_and(v, 1) == 1 {
    return bits(to_float(core.untag(v)))
  }
  if load32(v) == T_FLOAT {
    return load(v + 8)
  }
  n = above(v)
  d = below_line(v)
  if both_small(n, d) and length(n) < 54 and length(d) < 54 {
    return bits(to_float(core.untag(n)) / to_float(core.untag(d)))
  }
  return closest(n, d)
}

# The same for n / d, for a d above 0.
fn closest(n, d) {
  sign = 0
  if below_zero(n) {
    sign = shift_left(1, 63)
    n = core.op_neg(n)
  }
  if n == ZERO {
    return 0
  }
  start = core.here()
  # q = n / d * 2^k has 61 or 62 bits.
  k = 61 + length(d) - length(n)
  if k > 0 {
    n = big.shift_up(n, k)
  } else if k < 0 {
    d = big.shift_up(d, 0 - k)
  }
  m = shift_left(core.plain_whole(big.divide(n, d)), 1)
  if big.REM != ZERO {
    # Something is left: the last bit only says that.
    m += 1
  }
  core.give_back(start)
  return bit_or(sign, rounded(m, 0 - k - 1))
}

# The bits of the approximate number closest to m * 2^e, for an m of up to
# 63 bits. From the middle it is the one whose last bit is 0.
fn rounded(m, e) {
  if m == 0 {
    return 0
  }
  drop = 11 - leading_zeros(m)
  if e + drop < -1074 {
    # Close to 0 they have fewer digits.
    drop = -1074 - e
  }
  if drop > 63 {
    return 0
  }
  if drop > 0 {
    half = shift_left(1, drop - 1)
    rest = bit_and(m, half + half - 1)
    m = shift_right_u(m, drop)
    if rest > half or rest == half and bit_and(m, 1) == 1 {
      m += 1
    }
  } else {
    m = shift_left(m, 0 - drop)
  }
  e += drop + 1075
  if m < TWO_52 {
    return m
  }
  if e >= 2047 {
    return INFINITY
  }
  b = shift_left(e - 1, 52) + m
  if b > INFINITY {
    return INFINITY
  }
  return b
}

# An approximate number as m * 2^POWER, both whole; the result is m.
fn parts(b) {
  e = bit_and(shift_right(b, 52), 2047)
  m = bit_and(b, TWO_52 - 1)
  if e == 0 {
    POWER = -1074
  } else {
    m += TWO_52
    POWER = e - 1075
  }
  if b < 0 {
    return 0 - m
  }
  return m
}

fn is_finite(b) {
  return bit_and(b, INFINITY) != INFINITY
}

# The result of a calculation, if there is one.
fn checked(b) {
  if not is_finite(b) {
    if bit_and(b, TWO_52 - 1) != 0 {
      no_result()
    }
    core.rt_too_large()
  }
  return core.pack(b)
}

fn no_result() {
  core.fail(said("math"), said("this calculation has no defined result (e.g. square root of a negative number)"), 0)
}

# The largest whole number that is not above the approximate number, as an
# approximate one.
fn floor_bits(b) {
  if bit_and(b, ALL_BUT_SIGN) >= bits(to_float(TWO_52)) {
    # It has no digits after the point.
    return b
  }
  n = truncate(as_float(b))
  if to_float(n) > as_float(b) {
    n -= 1
  }
  return bits(to_float(n))
}

# ---------------------------------------------------------------- arithmetic

# a + b and so on, for numbers that are not both whole.
fn add(a, b) {
  if some_approx(a, b) {
    return core.pack(bits(as_float(bits_of(a)) + as_float(bits_of(b))))
  }
  return settle(add_exact(a, b))
}

fn sub(a, b) {
  if some_approx(a, b) {
    return core.pack(bits(as_float(bits_of(a)) - as_float(bits_of(b))))
  }
  return settle(add_exact(a, neg_exact(b)))
}

fn mul(a, b) {
  if some_approx(a, b) {
    return core.pack(bits(as_float(bits_of(a)) * as_float(bits_of(b))))
  }
  return settle(mul_exact(a, b))
}

# a / b for any numbers.
fn div(a, b) {
  if some_approx(a, b) {
    y = bits_of(b)
    if bit_and(y, ALL_BUT_SIGN) == 0 {
      core.fail(said("math"), said("division by zero"), 0)
    }
    return checked(bits(as_float(bits_of(a)) / as_float(y)))
  }
  if b == ZERO {
    core.fail(said("math"), said("division by zero"), 0)
  }
  if is_fraction(a) or is_fraction(b) {
    return settle(mul_exact(a, turned(b)))
  }
  return settle(ratio(a, b))
}

# What is left of a after taking b as often as it fits; it has the sign of b.
fn rest_of(a, b) {
  if some_approx(a, b) {
    x = bits_of(a)
    y = bits_of(b)
    if bit_and(y, ALL_BUT_SIGN) == 0 {
      core.fail(said("math"), said("division by zero"), 0)
    }
    q = floor_bits(bits(as_float(x) / as_float(y)))
    return checked(bits(as_float(x) - as_float(y) * as_float(q)))
  }
  if b == ZERO {
    core.fail(said("math"), said("division by zero"), 0)
  }
  q = mul_exact(a, turned(b))
  q = floor_of(above(q), below_line(q))
  return settle(add_exact(a, neg_exact(core.op_mul(b, q))))
}

fn negate(v) {
  if core.is_float(v) {
    return core.pack(bit_xor(bits_of(v), shift_left(1, 63)))
  }
  return neg_exact(v)
}

# -1, 0 or 1 for any numbers.
fn compare(a, b) {
  if some_approx(a, b) {
    x = bits_of(a)
    y = bits_of(b)
    return (as_float(x) > as_float(y)) - (as_float(x) < as_float(y))
  }
  return compare_exact(a, b)
}

fn power(a, b) {
  if not some_approx(a, b) {
    n = above(b)
    k = below_line(b)
    if k == ONE {
      if bit_and(n, 1) == 0 {
        core.rt_too_large()
      }
      return settle(power_exact(a, core.untag(n)))
    }
    if both_small(n, k) and k <= core.small(64) {
      # A root: exact if there is an exact one.
      k = core.untag(k)
      if below_zero(above(a)) and bit_and(k, 1) == 0 {
        no_result()
      }
      r = exact_root(a, k)
      if r != core.MISSING {
        return settle(power_exact(r, core.untag(n)))
      }
    }
  }
  x = bits_of(a)
  y = bits_of(b)
  if bit_and(x, ALL_BUT_SIGN) == 0 and as_float(y) < to_float(0) {
    core.fail(said("math"), said("division by zero"), 0)
  }
  if y == bits(0.5) {
    return checked(bits(square_root(as_float(x))))
  }
  return checked(math.power(x, y))
}

fn b_sqrt(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.root(v)
    }
  }
  want(v, named("sqrt"))
  if core.is_float(v) {
    if as_float(bits_of(v)) < to_float(0) {
      no_result()
    }
  } else {
    if below_zero(above(v)) {
      no_result()
    }
    r = exact_root(v, 2)
    if r != core.MISSING {
      return r
    }
  }
  return checked(bits(square_root(as_float(bits_of(v)))))
}

# Whether v is a number with a unit. Programs without units leave out what is
# only for those.
fn has_unit(v) {
  return core.is_amount(v)
}

fn want(v, name) {
  if not core.is_number(v) {
    core.fail_arg(1, name, said("a number"), v)
  }
}

# ---------------------------------------------------------------- from approximate to exact

# x rounded to n digits (up to 17), for the bits b of an x above 0: the
# digits as a plain whole number; POWER is the power of 10 of the first one.
# From the middle between two results, `up` says whether it is always the
# larger one (1) or the one with an even last digit (0).
fn digits(b, n, up) {
  m = parts(b)
  # 0.30103 is about the logarithm of 2: this is right, or one too small.
  k = core.floor_div((core.bits_of(m) + POWER - 1) * 30103, 100000)
  while true {
    q = -1
    p = n - 1 - k
    if n <= SHOWN and p <= MOST_EXACT and p >= 0 - MOST_EXACT {
      q = digits_quickly(b, p)
    }
    if q < 0 {
      q = digits_exactly(b, p, up)
    }
    if q < plain_ten_to(n) {
      POWER = k
      return q
    }
    k += 1
  }
}

# x * 10^p rounded to a whole number, or -1: it is worked out with a small
# error, which matters when the result is close to the middle between two.
fn digits_quickly(b, p) {
  y = as_float(b)
  if p >= 0 {
    y = y * to_float(plain_ten_to(p))
  } else {
    y = y / to_float(plain_ten_to(0 - p))
  }
  q = truncate(y)
  y = y - to_float(q)
  if y < 0.499 {
    return q
  }
  if y > 0.501 {
    return q + 1
  }
  return -1
}

# The same without an error.
fn digits_exactly(b, p, up) {
  start = core.here()
  n = core.small(parts(b))
  d = ONE
  if POWER > 0 {
    n = big.shift_up(n, POWER)
  } else if POWER < 0 {
    d = big.shift_up(d, 0 - POWER)
  }
  if p > 0 {
    n = core.op_mul(n, ten_to(p))
  } else if p < 0 {
    d = core.op_mul(d, ten_to(0 - p))
  }
  q = core.plain_whole(big.divide(n, d))
  c = compare_whole(core.op_add(big.REM, big.REM), d)
  core.give_back(start)
  if c > 0 or c == 0 and bit_and(bit_or(q, up), 1) == 1 {
    return q + 1
  }
  return q
}

# q * 10^k as an exact number.
fn decimal(q, k) {
  if k >= 0 {
    return core.op_mul(q, ten_to(k))
  }
  return ratio(q, ten_to(0 - k))
}

# The number that people see in an approximate one: of all decimals that are
# closer to it than to any other approximate number, the one with the fewest
# digits; of two that are as close, the one with an even last digit.
fn exact(v) {
  if not core.is_float(v) {
    return v
  }
  b = bits_of(v)
  if not is_finite(b) {
    return v
  }
  if b < 0 {
    return core.op_neg(shortest(bit_and(b, ALL_BUT_SIGN)))
  }
  return shortest(b)
}

fn shortest(b) {
  if b == 0 {
    return ZERO
  }
  q = shortest_digits(b)
  return decimal(core.small(q), PLACES)
}

# Its digits as a plain whole number, for the bits of a number above 0; the
# decimal is this times a power of 10, which is PLACES.
var PLACES = 0

fn shortest_digits(b) {
  # Any decimal with up to 15 digits can be told from the others, and 17
  # digits are always enough.
  for n in 15..16 {
    q = digits(b, n, 0)
    PLACES = POWER - n + 1
    if bits_of(decimal(core.small(q), PLACES)) == b {
      return q
    }
    if bit_and(b, TWO_52 - 1) == 0 {
      # The numbers below a power of 2 are closer together than those above.
      if bits_of(decimal(core.small(q + 1), PLACES)) == b {
        return q + 1
      }
    }
  }
  q = digits(b, 17, 0)
  PLACES = POWER - 16
  return q
}

fn b_exact(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return core.rt_like(v, exact(core.rt_number_of(v)))
    }
  }
  want(v, named("exact"))
  return exact(v)
}

fn b_approx(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return core.rt_like(v, b_approx(core.rt_number_of(v)))
    }
  }
  want(v, named("approx"))
  return core.pack(bits_of(v))
}

# An approximate number that is whole, as a small one if it fits; anything
# else as it is.
fn as_whole(v) {
  if core.is_float(v) {
    b = bits_of(v)
    if bit_and(b, ALL_BUT_SIGN) < bits(to_float(TWO_52)) and floor_bits(b) == b {
      return core.small(truncate(as_float(b)))
    }
  }
  return v
}

# For functions that take whole numbers only: the whole number in v, which
# is argument i (an Osumium value) of the function called name.
fn rt_whole(v, i, name) {
  n = exact(v)
  if not core.is_whole(n) {
    core.fail_arg(core.untag(i), name, said("a whole number"), v)
  }
  return n
}

# ---------------------------------------------------------------- rounding

# v to so many places after the point; -2 stands for hundreds. DOWN and UP
# say where to, and NEAR to the nearest, from the middle away from 0.
let DOWN = 0
let UP = 1
let NEAR = 2

fn round_at(v, places, how) {
  if core.is_float(v) {
    b = bits_of(v)
    if places == 0 and bit_and(b, ALL_BUT_SIGN) < bits(to_float(TWO_52)) {
      return core.small(round_float(b, how))
    }
    v = exact(v)
    if core.is_float(v) {
      return v
    }
  }
  if places >= 0 {
    if not is_fraction(v) {
      return v
    }
    if places > core.MAX_SHIFT {
      places = core.MAX_SHIFT
    }
    s = ten_to(places)
    return ratio(rounded_ratio(core.op_mul(above(v), s), below_line(v), how), s)
  }
  if places < 0 - core.MAX_SHIFT {
    places = 0 - core.MAX_SHIFT
  }
  s = ten_to(0 - places)
  return core.op_mul(rounded_ratio(above(v), core.op_mul(below_line(v), s), how), s)
}

# n / d as a whole number.
fn rounded_ratio(n, d, how) {
  if how == DOWN {
    return floor_of(n, d)
  }
  if how == UP {
    return core.op_neg(floor_of(core.op_neg(n), d))
  }
  if below_zero(n) {
    return core.op_neg(rounded_ratio(core.op_neg(n), d, how))
  }
  return floor_of(core.op_add(core.op_add(n, n), d), core.op_add(d, d))
}

fn round_float(b, how) {
  n = truncate(as_float(b))
  rest = as_float(b) - to_float(n)
  if how == DOWN {
    if rest < to_float(0) {
      n -= 1
    }
  } else if how == UP {
    if rest > to_float(0) {
      n += 1
    }
  } else if rest >= 0.5 {
    n += 1
  } else if rest <= -0.5 {
    n -= 1
  }
  return n
}

fn b_floor(v) {
  if bit_and(v, 1) == 1 {
    return v
  }
  return round_any(v, 0, DOWN, named("floor"))
}

fn b_ceil(v) {
  return round_any(v, 0, UP, named("ceil"))
}

fn b_round(v) {
  return round_any(v, 0, NEAR, named("round"))
}

fn b_floor_to(v, places) {
  return round_any(v, core.want_int(places, 2, named("floor")), DOWN, named("floor"))
}

fn b_ceil_to(v, places) {
  return round_any(v, core.want_int(places, 2, named("ceil")), UP, named("ceil"))
}

fn b_round_to(v, places) {
  return round_any(v, core.want_int(places, 2, named("round")), NEAR, named("round"))
}

# The same for a value that may be no number; an amount keeps its unit.
fn round_any(v, places, how, name) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return core.rt_like(v, round_at(core.rt_number_of(v), places, how))
    }
  }
  want(v, name)
  return round_at(v, places, how)
}

# ---------------------------------------------------------------- showing them

# Adds the last n digits of q to a text.
fn sb_digits(sb, q, n) {
  if n > 0 {
    sb_digits(sb, q / 10, n - 1)
    core.sb_char(sb, 48 + q mod 10)
  }
}

fn sb_zeros(sb, n) {
  repeat n {
    core.sb_char(sb, 48)
  }
}

# An approximate number: up to 12 digits, like 0.333333333333, 1e20 and
# 1.5e-9.
fn show_approx(sb, b) {
  if not is_finite(b) {
    if bit_and(b, TWO_52 - 1) != 0 {
      core.sb_text(sb, "NaN")
      return 0
    }
    if b < 0 {
      core.sb_char(sb, 45)
    }
    core.sb_char(sb, 8734)
    return 0
  }
  if bit_and(b, ALL_BUT_SIGN) == 0 {
    core.sb_char(sb, 48)
    return 0
  }
  if b < 0 {
    core.sb_char(sb, 45)
    b = bit_and(b, ALL_BUT_SIGN)
  }
  q = digits(b, SHOWN, 0)
  k = POWER
  n = SHOWN
  while q mod 10 == 0 {
    q = q / 10
    n -= 1
  }
  if k < -7 or k >= 15 {
    core.sb_char(sb, 48 + q / plain_ten_to(n - 1))
    if n > 1 {
      core.sb_char(sb, 46)
      sb_digits(sb, q, n - 1)
    }
    core.sb_char(sb, 101)
    core.sb_int(sb, k)
  } else if k < 0 {
    core.sb_text(sb, "0.")
    sb_zeros(sb, 0 - k - 1)
    sb_digits(sb, q, n)
  } else if n <= k + 1 {
    sb_digits(sb, q, n)
    sb_zeros(sb, k + 1 - n)
  } else {
    n = n - k - 1
    core.sb_int(sb, q / plain_ten_to(n))
    core.sb_char(sb, 46)
    sb_digits(sb, q, n)
  }
  return 0
}

# A fraction: all its digits if it ends after at most 30 of them, or else
# the first ones: 0.333333333333…
fn show_fraction(sb, v) {
  n = above(v)
  d = below_line(v)
  if below_zero(n) {
    core.sb_char(sb, 45)
    n = core.op_neg(n)
  }
  whole = big_quotient(n, d)
  n = core.op_sub(n, core.op_mul(whole, d))
  core.sb_repr(sb, whole, 0)
  core.sb_char(sb, 46)
  if both_small(d, d) {
    # As many digits as 64 bits hold.
    p = 1
    k = 0
    while k < 18 {
      p = p * 10
      k += 1
      if p mod core.untag(d) == 0 {
        sb_digits(sb, core.untag(n) * (p / core.untag(d)), k)
        return 0
      }
    }
  }
  p = ten_to(MOST_SHOWN)
  if quotient_of_all(p, d) {
    p = core.op_mul(n, big.divide(p, d))
    sb_whole(sb, p, MOST_SHOWN)
    return 0
  }
  # It goes on for ever, or at least for a long time.
  found = 0
  k = 0
  while n != ZERO and k < 2000 {
    n = core.op_mul(n, TEN)
    digit = big.divide(n, d)
    n = big.REM
    k += 1
    core.sb_char(sb, 48 + core.untag(digit))
    if found > 0 or digit != ZERO {
      found += 1
    }
    if found >= SHOWN or whole != ZERO and k >= SHOWN {
      break
    }
  }
  if n != ZERO {
    core.sb_char(sb, 8230)
  }
  return 0
}

# Whether nothing is left of a / b.
fn quotient_of_all(a, b) {
  big.divide(a, b)
  return big.REM == ZERO
}

# The digits after the point of v / 10^n, without zeros at the end.
fn sb_whole(sb, v, n) {
  t = core.show(v)
  size = core.tlen(t)
  sb_zeros(sb, n - size)
  while size > 0 and core.tchar(t, size - 1) == 48 {
    size -= 1
  }
  core.sb_chars(sb, core.chars_at(t, 0), size)
}

# A number the way other programs read it, for files: all its digits, if it
# ends after at most 30 of them, or else as many as an approximate number
# needs to be read again as the same one.
fn rt_for_files(v) {
  if core.is_whole(v) {
    return core.show(v)
  }
  if core.is_obj(v, T_FRACTION) {
    if quotient_of_all(ten_to(MOST_SHOWN), below_line(v)) {
      return core.show(v)
    }
  }
  b = bits_of(v)
  if b == 0 or not is_finite(b) {
    return core.show(v)
  }
  sb = core.sb_new()
  if b < 0 {
    core.sb_char(sb, 45)
  }
  q = shortest_digits(bit_and(b, ALL_BUT_SIGN))
  k = PLACES
  while q mod 10 == 0 {
    q = q / 10
    k += 1
  }
  if k >= 0 {
    core.sb_int(sb, q)
    sb_zeros(sb, k)
    return core.sb_done(sb)
  }
  p = 1
  n = 0
  while n <= 18 and q >= p {
    p = p * 10
    n += 1
  }
  if n + k <= 0 {
    core.sb_text(sb, "0.")
    sb_zeros(sb, 0 - k - n)
    sb_digits(sb, q, n)
  } else {
    p = plain_ten_to(0 - k)
    core.sb_int(sb, q / p)
    core.sb_char(sb, 46)
    sb_digits(sb, q, 0 - k)
  }
  return core.sb_done(sb)
}

# format(x): with a comma between each three digits before the point.
fn b_format(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.formatted(v)
    }
  }
  if not core.is_number(v) {
    return core.show(v)
  }
  return grouped(core.show(v))
}

# The same with so many digits after the point.
fn is_zeros(t) {
  n = core.tlen(t)
  if n == 0 {
    return false
  }
  for i in 0..<n {
    if core.tchar(t, i) != 48 {
      return false
    }
  }
  return true
}

# format(7, "000"): a whole number with at least so many digits.
fn with_zeros(v, size) {
  if not core.is_number(v) or core.is_float(v) or is_fraction(v) {
    core.fail_arg(1, named("format"), said("a whole number"), v)
  }
  t = core.show(without_sign(v))
  sb = core.sb_new()
  if below_zero(v) {
    core.sb_char(sb, 45)
  }
  for i in core.tlen(t)..<size {
    core.sb_char(sb, 48)
  }
  core.sb_text(sb, t)
  return core.sb_done(sb)
}

fn b_format_to(v, places) {
  if DATES == 1 {
    if core.is_date(v) {
      return dates.formatted(v, places)
    }
  }
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.formatted_to(v, places)
    }
  }
  if core.is_map(v) {
    if core.is_text(places) {
      core.fail(said("type"), core.say1(said("a \{} cannot be written in this form"), core.kind_name(v)),
        core.say2(said("\{} is today's date, and \{} has the time too"), core.say1("\{}()", named("today")),
          core.say1("\{}().text", named("now"))))
    }
  }
  if core.is_text(places) {
    if is_zeros(places) {
      return with_zeros(v, core.tlen(places))
    }
  }
  places = core.want_int(places, 2, named("format"))
  if not core.is_number(v) {
    return core.show(v)
  }
  if places < 0 {
    places = 0
  }
  if places > 100 {
    places = 100
  }
  v = exact(v)
  if core.is_float(v) {
    return core.show(v)
  }
  t = core.show(rounded_ratio(core.op_mul(above(v), ten_to(places)), below_line(v), NEAR))
  sb = core.sb_new()
  n = core.tlen(t)
  p = core.chars_at(t, 0)
  if load32(p) == 45 {
    core.sb_char(sb, 45)
    p += 4
    n -= 1
  }
  if n <= places {
    core.sb_char(sb, 48)
  } else {
    core.sb_chars(sb, p, n - places)
    p += 4 * (n - places)
    n = places
  }
  if places > 0 {
    core.sb_char(sb, 46)
    sb_zeros(sb, places - n)
    core.sb_chars(sb, p, n)
  }
  return grouped(core.sb_done(sb))
}

# format(1250.5, 2, ","): 1.250,50 where the comma stands before the decimals.
fn b_format_with(v, places, sign) {
  sign = decimal_sign(sign, 3, named("format"))
  usable = core.is_number(v)
  if AMOUNTS == 1 {
    if has_unit(v) {
      usable = 1
    }
  }
  if usable == 0 {
    core.fail_arg(1, named("format"), said("a number"), v)
  }
  t = b_format_to(v, places)
  if sign == 46 {
    return t
  }
  sb = core.sb_new()
  n = core.tlen(t)
  for i in 0..<n {
    c = core.tchar(t, i)
    if (c == 44 or c == 46) and i > 0 and i + 1 < n {
      if core.is_digit(core.tchar(t, i - 1)) and core.is_digit(core.tchar(t, i + 1)) {
        # A comma (44) for a point (46), and the other way round.
        c = 90 - c
      }
    }
    core.sb_char(sb, c)
  }
  return core.sb_done(sb)
}

fn grouped(t) {
  n = core.tlen(t)
  first = 0
  if core.tchar(t, 0) == 45 {
    first = 1
  }
  end = first
  while end < n and core.is_digit(core.tchar(t, end)) {
    end += 1
  }
  for i in end..<n {
    if core.tchar(t, i) == 101 {
      # 1.5e20 stays as it is.
      return t
    }
  }
  sb = core.sb_new()
  for i in 0..<n {
    if i > first and i < end and (end - i) mod 3 == 0 {
      core.sb_char(sb, 44)
    }
    core.sb_char(sb, core.tchar(t, i))
  }
  return core.sb_done(sb)
}

# ---------------------------------------------------------------- the functions of math.os

fn b_exp(v) {
  want(v, named("exp"))
  b = bits_of(v)
  if bit_and(b, ALL_BUT_SIGN) == 0 {
    return ONE
  }
  r = math.exp(b)
  if not is_finite(r) {
    core.rt_too_large()
  }
  return core.pack(r)
}

fn b_log(v) {
  want(v, named("log"))
  want_above_zero(v)
  if v == ONE or core.is_float(v) and bits_of(v) == bits(to_float(1)) {
    return ZERO
  }
  return core.pack(log_of(v))
}

# The logarithm of a number above 0, in two parts like the results in
# math.os. An exact number may be too large or too close to 0 for an
# approximate one.
fn log_of(v) {
  if core.is_float(v) {
    return math.log(bits_of(v))
  }
  n = above(v)
  d = below_line(v)
  k = length(n) - length(d)
  if k < 1000 and k > -1000 {
    return math.log(bits_of(v))
  }
  # v = m * 2^k
  if k > 0 {
    d = big.shift_up(d, k)
  } else {
    n = big.shift_up(n, 0 - k)
  }
  a = as_float(math.log(closest(n, d)))
  low = as_float(math.LOST)
  b = math.times(to_float(k), to_float(0), math.ALL_LN2, math.ALL_LN2_REST)
  b_low = as_float(math.LOST)
  return bits(math.plus(b, b_low, a, low))
}

fn want_above_zero(v) {
  if core.is_float(v) {
    if not (as_float(bits_of(v)) > to_float(0)) {
      no_result()
    }
  } else if above(v) == ZERO or below_zero(above(v)) {
    no_result()
  }
}

# log(x, base): a whole number when x is a whole power of a whole base.
fn b_log_base(v, base) {
  want(v, named("log"))
  if not core.is_number(base) {
    core.fail_arg(2, named("log"), said("a number"), base)
  }
  want_above_zero(v)
  want_above_zero(base)
  if compare(base, ONE) == 0 {
    no_result()
  }
  if not some_approx(v, base) and not is_fraction(base) {
    n = v
    sign = 1
    if above(v) == ONE {
      n = below_line(v)
      sign = -1
    }
    if not is_fraction(n) {
      p = ONE
      k = 0
      while compare_whole(p, n) < 0 and k < 100000 {
        p = core.op_mul(p, base)
        k += 1
      }
      if compare_whole(p, n) == 0 {
        return core.small(sign * k)
      }
    }
  }
  x = as_float(log_of(v))
  low = as_float(math.LOST)
  y = as_float(log_of(base))
  if not is_finite(bits(x)) or not is_finite(bits(y)) {
    return defined(bits(x / y))
  }
  return core.pack(bits(math.over(x, low, y, as_float(math.LOST))))
}

fn b_sin(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.sine(v)
    }
  }
  want_angle(v, named("sin"))
  return defined(math.sin(bits_of(v)))
}

fn b_cos(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.cosine(v)
    }
  }
  want_angle(v, named("cos"))
  return defined(math.cos(bits_of(v)))
}

fn b_tan(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return amounts.tangent(v)
    }
  }
  want_angle(v, named("tan"))
  return defined(math.tan(bits_of(v)))
}

fn want_angle(v, name) {
  if not core.is_number(v) {
    core.fail_arg(1, name, said("an angle or a number"), v)
  }
}

fn defined(b) {
  if not is_finite(b) {
    no_result()
  }
  return core.pack(b)
}

fn b_asin(v) {
  want(v, named("asin"))
  want_up_to_one(bits_of(v))
  return core.pack(math.asin(bits_of(v)))
}

fn b_acos(v) {
  want(v, named("acos"))
  want_up_to_one(bits_of(v))
  return core.pack(math.acos(bits_of(v)))
}

fn want_up_to_one(b) {
  if not (as_float(b) >= to_float(-1) and as_float(b) <= to_float(1)) {
    no_result()
  }
}

fn b_atan(v) {
  want(v, named("atan"))
  return core.pack(math.atan(bits_of(v)))
}

fn b_atan2(y, x) {
  want(y, named("atan2"))
  if not core.is_number(x) {
    core.fail_arg(2, named("atan2"), said("a number"), x)
  }
  return core.pack(math.atan2(bits_of(y), bits_of(x)))
}

# An angle in degrees as radians.
fn b_radians(v) {
  if AMOUNTS == 1 {
    if has_unit(v) {
      return b_radians(amounts.in_degrees(v, named("radians")))
    }
  }
  want_angle(v, named("radians"))
  return core.pack(bits(as_float(bits_of(v)) * 0.017453292519943295))
}

# ---------------------------------------------------------------- numbers in texts

# The number that a text shows. Spaces around it do not count, and full-width
# digits are digits. Before the point there may be _ after the first digit,
# and commas where people put them: 1,234,567, but not 1,23, which may well
# mean 1.23.
fn b_num(v) {
  if v == core.TRUE {
    return ONE
  }
  if v == core.FALSE {
    return ZERO
  }
  if not core.is_text(v) {
    if core.is_number(v) or core.rt_is_amount(v) == core.TRUE {
      return v
    }
    core.fail_arg(1, named("num"), said("a string"), v)
  }
  r = rt_in_text(v)
  if r == core.NIL {
    not_a_number(v, 46)
  }
  return r
}

# num("1.250,5", ","): for texts with a comma before the decimals.
fn b_num_with(v, sign) {
  sign = decimal_sign(sign, 2, named("num"))
  if not core.is_text(v) {
    return b_num(v)
  }
  r = read_with(v, sign)
  if r == core.NIL {
    not_a_number(v, sign)
  }
  return r
}

# The sign before the decimals that a program names in argument i of a
# function: 46 for a point or 44 for a comma.
fn decimal_sign(sign, i, name) {
  if core.is_text(sign) {
    if core.tlen(sign) == 1 {
      c = core.tchar(sign, 0)
      if c == 44 or c == 46 {
        return c
      }
    }
  }
  core.fail_arg(i, name, said("\",\" or \".\""), sign)
}

fn not_a_number(v, sign) {
  hint = core.rt_no_text(v)
  if read_with(v, 90 - sign) != core.NIL {
    if sign == 46 {
      hint = said("if the comma stands before the decimals, write \{}")
    } else {
      hint = said("if the point stands before the decimals, write \{}")
    }
    other = ", \",\")"
    if sign == 44 {
      other = ")"
    }
    hint = core.say1(hint, core.say3("\{}(\{}\{}", named("num"), core.repr(v), other))
  }
  core.fail(said("type"), core.say1(said("'\{}' is not a number"), v), hint)
}

# The sign before the decimals in the texts that are read: 46 for 1,250.5, and
# 44 for 1.250,5, as many countries write it.
var DECIMAL = 46

# The number or the amount in a text that has this sign before its decimals, or
# nil.
fn read_with(v, sign) {
  DECIMAL = sign
  r = rt_in_text(v)
  DECIMAL = 46
  return r
}

fn rt_with_commas(v) {
  return read_with(v, 44)
}

# Whether a sign can stand between groups of three digits: a comma if the point
# is before the decimals, otherwise a point or a space.
fn is_between_groups(c) {
  if DECIMAL == 46 {
    return c == 44
  }
  return c == 46 or is_gap(c)
}

# The spaces that stand between groups of digits, usual ones and those that
# hold a number together.
fn is_gap(c) {
  return c == 32 or c == 160 or c == 8239 or c == 8201
}

# The number or the amount that a text shows, or nil.
fn rt_in_text(v) {
  r = in_text(v)
  if r != core.MISSING {
    return r
  }
  if AMOUNTS == 1 {
    return amounts.in_text(v)
  }
  return core.NIL
}

# The plain number that a text shows, or nil, for amounts.os.
fn rt_plain(v) {
  r = in_text(v)
  if r == core.MISSING {
    return core.NIL
  }
  return r
}

# How many characters the number at the start of a text takes: 5 in 1,500円.
# `signed` is whether it may have a minus.
fn rt_size_in(v, signed) {
  n = core.tlen(v)
  i = 0
  if signed == core.TRUE and n > 0 and core.tchar(v, 0) == 45 {
    i = 1
  }
  found = 0
  point = 0
  while i < n {
    c = core.tchar(v, i)
    if core.is_digit(c) {
      found = 1
    } else if c == DECIMAL and point == 0 {
      point = 1
    } else if (c == 101 or c == 69) and found == 1 and digit_after(v, i) > 0 {
      i = digit_after(v, i)
    } else if not ((is_between_groups(c) or c == 95) and found == 1 and point == 0) {
      return core.small(found * i)
    } else if DECIMAL == 44 and (i + 1 == n or not core.is_digit(core.tchar(v, i + 1))) {
      # The space in 5 km belongs to no number.
      return core.small(found * i)
    }
    i += 1
  }
  return core.small(found * i)
}

# Where the first digit is that comes after the e at i, maybe with a sign
# between them, or 0.
fn digit_after(v, i) {
  n = core.tlen(v)
  if i + 1 < n and (core.tchar(v, i + 1) == 45 or core.tchar(v, i + 1) == 43) {
    i += 1
  }
  if i + 1 < n and core.is_digit(core.tchar(v, i + 1)) {
    return i + 1
  }
  return 0
}

fn rt_is_exact(v) {
  return core.truth(not core.is_float(v))
}

# The plain number that a text shows, or MISSING.
fn in_text(v) {
  n = core.tlen(v)
  if n == 1 and core.is_digit(core.tchar(v, 0)) {
    return core.small(core.tchar(v, 0) - 48)
  }
  i = 0
  while i < n and core.is_space(core.tchar(v, i)) {
    i += 1
  }
  while n > i and core.is_space(core.tchar(v, n - 1)) {
    n -= 1
  }
  # The digits, one after the other, how many of them come after the point
  # (-1: there is no point), and how many places the point moves.
  start = core.here()
  p = core.alloc_plain(4 * n)
  k = 0
  after = -1
  places = 0
  first = i
  sign = 1
  # How many digits there are since the last sign between groups of three (-1:
  # there is none), and which sign that is: all of them are the same.
  group = -1
  between = 0
  while i < n {
    c = core.usual_char(core.tchar(v, i))
    if core.is_digit(c) {
      store32(p + 4 * k, c)
      k += 1
      if after >= 0 {
        after += 1
      } else if group >= 0 {
        group += 1
      }
    } else if c == DECIMAL {
      if after >= 0 {
        return core.MISSING
      }
      after = 0
    } else if is_between_groups(c) and k > 0 and after < 0 {
      if group >= 0 and (group != 3 or c != between) or group < 0 and (k > 3 or load32(p) == 48) {
        return core.MISSING
      }
      group = 0
      between = c
    } else if c == 45 and i == first {
      sign = -1
    } else if (c == 101 or c == 69) and k > 0 {
      places = power_in_text(v, i + 1, n)
      i = n
    } else if not (c == 43 and i == first or c == 95 and k > 0 and after < 0) {
      return core.MISSING
    }
    i += 1
  }
  if k == 0 or group >= 0 and group != 3 {
    return core.MISSING
  }
  if after > 0 {
    places -= after
  }
  if places > MOST_POWER or places < 0 - MOST_POWER {
    return core.MISSING
  }
  r = big.from_decimal(p, k)
  if bit_and(r, 1) == 1 {
    core.give_back(start)
  }
  if places != 0 {
    r = decimal(r, places)
  }
  if sign < 0 {
    return core.op_neg(r)
  }
  return r
}

let MOST_POWER = 20000

# What comes after the e of 1.5e9, or TOO_FAR when that is no whole number.
let TOO_FAR = 1099511627776

fn power_in_text(v, i, n) {
  sign = 1
  if i < n {
    c = core.usual_char(core.tchar(v, i))
    if c == 45 or c == 43 {
      sign = 44 - c
      i += 1
    }
  }
  if i >= n {
    return TOO_FAR
  }
  found = 0
  while i < n {
    c = core.usual_char(core.tchar(v, i))
    if not core.is_digit(c) {
      return TOO_FAR
    }
    if found < MOST_POWER * 10 {
      found = 10 * found + c - 48
    }
    i += 1
  }
  return sign * found
}

# ---------------------------------------------------------------- chance

# Splitmix64: 64 bits that look like chance, for a number that goes on by
# SEED_STEP each time.
let SEED_STEP = -7046029254386353131

fn scrambled(z) {
  z = bit_xor(z, shift_right_u(z, 30)) * -4658895280553007687
  z = bit_xor(z, shift_right_u(z, 27)) * -7723592293110705685
  return bit_xor(z, shift_right_u(z, 31))
}

# The bits of a number from 0 up, less than 1, for such 64 bits.
fn part_of_one(z) {
  return bits(to_float(shift_right_u(z, 11)) * 1.1102230246251565e-16)
}
