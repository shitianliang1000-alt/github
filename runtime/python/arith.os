# raw
# Numbers of programs written in Python: whole numbers of any size, numbers
# with a point (64 bits, as Osumium's approximate numbers) and complex ones.
# "Bits" below are those of a number with a point.

import "../big"
import "../core"
import "../math"
import "../numbers"
import "errors"
import "kinds"
import "texts"

let TWO_52 = 4503599627370496
let TWO_53 = 9007199254740992
let TWO_61 = 2305843009213693951
let TWO_62 = 4611686018427387904
let INFINITY = 0x7FF0000000000000
let NOT_A_NUMBER = 0x7FF8000000000000
let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
let SIGN = -9223372036854775808
let ONE_POINT = 0x3FF0000000000000

# What the operators are called here, in the order of the names in ops.os.
let ADD = 0
let SUB = 1
let MUL = 2
let DIV = 3
let FLOOR = 4
let MOD = 5
let POW = 6
let MATMUL = 7
let LEFT = 8
let RIGHT = 9
let AND = 10
let OR = 11
let XOR = 12

fn both_small(a, b) {
  return bit_and(bit_and(a, b), 1) == 1
}

# The number that a value is: True counts as 1, and an instance of a class
# made from int as the number in it. MISSING for all other values.
fn number(v) {
  if bit_and(v, 1) == 1 or core.is_packed(v) {
    return v
  }
  if v == kinds.FALSE {
    return kinds.ZERO
  }
  if v == kinds.TRUE {
    return kinds.ONE
  }
  if below(v, 8) {
    return kinds.MISSING
  }
  k = load32(v)
  if k == kinds.BIG or k == kinds.FLOAT or k == kinds.COMPLEX {
    return v
  }
  if k == kinds.INSTANCE {
    if load(v + 24) != 0 {
      return number(load(v + 24))
    }
  }
  return kinds.MISSING
}

# The same for whole numbers only.
fn whole(v) {
  if bit_and(v, 1) == 1 {
    return v
  }
  v = number(v)
  if bit_and(v, 1) == 1 {
    return v
  }
  if bit_and(v, 3) == 0 {
    if load32(v) == kinds.BIG {
      return v
    }
  }
  return kinds.MISSING
}

fn is_whole(v) {
  return bit_and(v, 1) == 1 or core.is_obj(v, kinds.BIG)
}

fn is_complex(v) {
  return core.is_obj(v, kinds.COMPLEX)
}

fn is_nan(b) {
  return bit_and(b, ALL_BUT_SIGN) > INFINITY
}

fn is_infinite(b) {
  return bit_and(b, ALL_BUT_SIGN) == INFINITY
}

# The bits of a whole number or one with a point.
fn point(v) {
  if core.is_packed(v) {
    return bits(core.unpacked(v))
  }
  if bit_and(v, 1) == 1 {
    return bits(to_float(core.untag(v)))
  }
  if load32(v) == kinds.FLOAT {
    return load(v + 8)
  }
  b = numbers.closest(v, kinds.ONE)
  if is_infinite(b) {
    errors.fail(kinds.OVERFLOW_ERROR, "int too large to convert to float")
  }
  return b
}

fn is_zero(v) {
  if v == kinds.ZERO {
    return true
  }
  if bit_and(v, 1) == 1 or core.is_obj(v, kinds.BIG) {
    return false
  }
  if is_complex(v) {
    return bit_and(bit_or(load(v + 8), load(v + 16)), ALL_BUT_SIGN) == 0
  }
  return bit_and(point(v), ALL_BUT_SIGN) == 0
}

fn divided_by_zero(text) {
  errors.fail(kinds.ZERO_DIVISION_ERROR, text)
}

# ---------------------------------------------------------------- the operators

fn add(a, b) {
  if both_small(a, b) {
    return core.number(core.untag(a) + core.untag(b))
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) + core.unpacked(b)))
  }
  if is_whole(a) and is_whole(b) {
    return big.add(a, b)
  }
  if is_complex(a) or is_complex(b) {
    return complex(bits(as_float(first(a)) + as_float(first(b))), bits(as_float(second(a)) + as_float(second(b))))
  }
  return core.pack(bits(as_float(point(a)) + as_float(point(b))))
}

fn sub(a, b) {
  if both_small(a, b) {
    return core.number(core.untag(a) - core.untag(b))
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) - core.unpacked(b)))
  }
  if is_whole(a) and is_whole(b) {
    return big.sub(a, b)
  }
  if is_complex(a) or is_complex(b) {
    return complex(bits(as_float(first(a)) - as_float(first(b))), bits(as_float(second(a)) - as_float(second(b))))
  }
  return core.pack(bits(as_float(point(a)) - as_float(point(b))))
}

fn mul(a, b) {
  if both_small(a, b) {
    return mul_small(a, b)
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) * core.unpacked(b)))
  }
  if is_whole(a) and is_whole(b) {
    return big.mul(a, b)
  }
  if is_complex(a) or is_complex(b) {
    return complex_mul(a, b)
  }
  return core.pack(bits(as_float(point(a)) * as_float(point(b))))
}

fn mul_small(a, b) {
  x = core.untag(a)
  y = core.untag(b)
  # Two numbers with at most 61 bits together: the product fits.
  if core.bits_of(x) + core.bits_of(y) < 62 {
    return core.small(x * y)
  }
  if x == 0 or y == 0 {
    return kinds.ZERO
  }
  p = x * y
  if p / y == x and p >= core.MIN_SMALL and p <= core.MAX_SMALL {
    return core.small(p)
  }
  return big.mul(a, b)
}

fn divide(a, b) {
  if is_complex(a) or is_complex(b) {
    return complex_div(a, b)
  }
  if is_whole(a) and is_whole(b) {
    if b == kinds.ZERO {
      divided_by_zero("division by zero")
    }
    if both_small(a, b) {
      x = core.untag(a)
      y = core.untag(b)
      if x <= TWO_53 and x >= -TWO_53 and y <= TWO_53 and y >= -TWO_53 {
        return core.pack(bits(to_float(x) / to_float(y)))
      }
    }
    if numbers.below_zero(b) {
      a = negate(a)
      b = negate(b)
    }
    r = numbers.closest(a, b)
    if is_infinite(r) {
      errors.fail(kinds.OVERFLOW_ERROR, "integer division result too large for a float")
    }
    return core.pack(r)
  }
  y = point(b)
  if bit_and(y, ALL_BUT_SIGN) == 0 {
    divided_by_zero("float division by zero")
  }
  return core.pack(bits(as_float(point(a)) / as_float(y)))
}

# The rest of the last division of whole numbers.
var REST = 0

# a // b for whole numbers; REST has a % b.
fn floor_whole(a, b) {
  if both_small(a, b) {
    x = core.untag(a)
    y = core.untag(b)
    q = x / y
    r = x - q * y
    if r != 0 and bit_xor(r, y) < 0 {
      q -= 1
      r += y
    }
    REST = core.small(r)
    return core.number(q)
  }
  q = big.divide(a, b)
  r = big.REM
  if r != kinds.ZERO {
    if numbers.below_zero(r) != numbers.below_zero(b) {
      q = sub(q, kinds.ONE)
      r = add(r, b)
    }
  }
  REST = r
  return q
}

fn floor_divide(a, b) {
  if is_whole(a) and is_whole(b) {
    if b == kinds.ZERO {
      divided_by_zero("integer division or modulo by zero")
    }
    return floor_whole(a, b)
  }
  if is_complex(a) or is_complex(b) {
    return kinds.MISSING
  }
  y = point(b)
  if bit_and(y, ALL_BUT_SIGN) == 0 {
    divided_by_zero("float floor division by zero")
  }
  return core.pack(floor_point(point(a), y))
}

fn modulo(a, b) {
  if is_whole(a) and is_whole(b) {
    if b == kinds.ZERO {
      divided_by_zero("integer modulo by zero")
    }
    floor_whole(a, b)
    return REST
  }
  if is_complex(a) or is_complex(b) {
    return kinds.MISSING
  }
  y = point(b)
  if bit_and(y, ALL_BUT_SIGN) == 0 {
    divided_by_zero("float modulo by zero")
  }
  floor_point(point(a), y)
  return core.pack(REST)
}

# The same for bits: a // b, and REST gets a % b.
fn floor_point(a, b) {
  x = as_float(a)
  y = as_float(b)
  m = rest(a, b)
  z = as_float(m)
  q = (x - z) / y
  if z != 0 {
    if (y < 0) != (z < 0) {
      m = bits(z + y)
      q = q - 1
    }
  } else {
    m = bit_and(b, SIGN)
  }
  REST = m
  if q != 0 {
    f = as_float(floor_bits(bits(q)))
    if q - f > 0.5 {
      f = f + 1
    }
    return bits(f)
  }
  return bit_and(bit_xor(a, b), SIGN)
}

# What is left of a after taking b as often as it fits, exactly, with the
# sign of a (fmod).
fn rest(a, b) {
  x = bit_and(a, ALL_BUT_SIGN)
  y = bit_and(b, ALL_BUT_SIGN)
  if x > INFINITY or y > INFINITY {
    return bits(as_float(a) + as_float(b))
  }
  if x == INFINITY or y == 0 {
    return NOT_A_NUMBER
  }
  if x < y {
    return a
  }
  ex = shift_right(x, 52)
  ey = shift_right(y, 52)
  mx = bit_and(x, TWO_52 - 1)
  my = bit_and(y, TWO_52 - 1)
  if ex == 0 {
    ex = 1
  } else {
    mx += TWO_52
  }
  if ey == 0 {
    ey = 1
  } else {
    my += TWO_52
  }
  n = ex - ey
  mx = mx mod my
  while n > 0 and mx != 0 {
    k = core.least(n, 10)
    mx = shift_left(mx, k) mod my
    n -= k
  }
  if mx == 0 {
    return bit_and(a, SIGN)
  }
  # mx * 2^(ey - 1075), exactly.
  k = leading_zeros(mx) - 11
  if ey - k < 1 {
    k = ey - 1
  }
  mx = shift_left(mx, k)
  if mx < TWO_52 {
    return bit_or(bit_and(a, SIGN), mx)
  }
  return bit_or(bit_and(a, SIGN), shift_left(ey - k - 1, 52) + mx)
}

# The largest whole number that is not above, as bits.
fn floor_bits(b) {
  if bit_and(b, ALL_BUT_SIGN) >= bits(to_float(TWO_52)) {
    return b
  }
  n = truncate(as_float(b))
  if to_float(n) > as_float(b) {
    n -= 1
  }
  if n == 0 {
    return bit_and(b, SIGN)
  }
  return bits(to_float(n))
}

fn power(a, b) {
  if is_whole(a) and is_whole(b) {
    if not numbers.below_zero(b) {
      if bit_and(b, 1) == 0 {
        if a == kinds.ZERO or a == kinds.ONE {
          return a
        }
        errors.fail(kinds.MEMORY_ERROR, "")
      }
      return whole_power(a, core.untag(b))
    }
    if a == kinds.ZERO {
      divided_by_zero("0.0 cannot be raised to a negative power")
    }
  }
  if is_complex(a) or is_complex(b) {
    return complex_pow(a, b)
  }
  return power_point(point(a), point(b))
}

fn whole_power(a, n) {
  if a == 5 and n > 0 {
    return shift(kinds.ONE, n)
  }
  return numbers.power_of_whole(a, n)
}

# Whether bits stand for a whole number that is odd (1), even (2), or not
# whole (0).
fn oddness(b) {
  b = bit_and(b, ALL_BUT_SIGN)
  if b >= INFINITY {
    return 0
  }
  if b >= bits(to_float(TWO_53)) {
    return 2
  }
  n = truncate(as_float(b))
  if to_float(n) != as_float(b) {
    return 0
  }
  return 2 - bit_and(n, 1)
}

fn power_point(a, b) {
  x = as_float(a)
  y = as_float(b)
  if y == 0 or a == ONE_POINT {
    return core.pack(ONE_POINT)
  }
  if is_nan(a) or is_nan(b) {
    return core.pack(bits(x + y))
  }
  odd = oddness(b)
  if is_infinite(b) {
    x = as_float(bit_and(a, ALL_BUT_SIGN))
    if x == 1 {
      return core.pack(ONE_POINT)
    }
    if (x > 1) == (b > 0) {
      return core.pack(INFINITY)
    }
    return core.pack(0)
  }
  sign = 0
  if a < 0 and odd == 1 {
    sign = SIGN
  }
  if is_infinite(a) {
    if b > 0 {
      return core.pack(bit_or(sign, INFINITY))
    }
    return core.pack(sign)
  }
  if x == 0 {
    if b > 0 {
      return core.pack(sign)
    }
    divided_by_zero("0.0 cannot be raised to a negative power")
  }
  if a < 0 and odd == 0 {
    return complex_pow(complex(a, 0), complex(b, 0))
  }
  r = 0
  if b == bits(0.5) {
    r = bits(square_root(x))
  } else if b == bits(to_float(2)) {
    r = bits(x * x)
  } else {
    r = bit_and(math.power(bit_and(a, ALL_BUT_SIGN), b), ALL_BUT_SIGN)
  }
  if r >= INFINITY {
    too_large()
  }
  return core.pack(bit_or(sign, r))
}

fn too_large() {
  errors.raise(errors.make(kinds.OVERFLOW_ERROR, errors.tuple2(core.small(34), "Numerical result out of range")))
}

# pow(a, b, m) for whole numbers.
fn power_mod(a, b, m) {
  if m == kinds.ZERO {
    errors.value_error("pow() 3rd argument cannot be 0")
  }
  minus = numbers.below_zero(m)
  if minus {
    m = negate(m)
  }
  if numbers.below_zero(b) {
    a = inverse(a, m)
    b = negate(b)
  }
  floor_whole(a, m)
  a = REST
  r = kinds.ONE
  if m == kinds.ONE {
    r = kinds.ZERO
  }
  if bit_and(m, 1) == 1 and m < 8589934592 {
    # The products fit.
    x = core.untag(a)
    y = core.untag(m)
    z = core.untag(r)
    n = length(b)
    for i in 0..<n {
      if bit_at(b, i) == 1 {
        z = z * x mod y
      }
      x = x * x mod y
    }
    r = core.small(z)
  } else {
    n = length(b)
    i = n - 1
    while i >= 0 {
      floor_whole(mul(r, r), m)
      r = REST
      if bit_at(b, i) == 1 {
        floor_whole(mul(r, a), m)
        r = REST
      }
      i -= 1
    }
  }
  if minus and r != kinds.ZERO {
    r = sub(r, m)
  }
  return r
}

# What has to be multiplied with a to get 1, counted in m.
fn inverse(a, m) {
  floor_whole(a, m)
  x = REST
  y = m
  # x = a * u, y = a * v
  u = kinds.ONE
  v = kinds.ZERO
  while x != kinds.ZERO {
    q = floor_whole(y, x)
    r = REST
    y = x
    x = r
    r = sub(v, mul(q, u))
    v = u
    u = r
  }
  if y != kinds.ONE {
    errors.value_error("base is not invertible for the given modulus")
  }
  floor_whole(v, m)
  return REST
}

# How many bits a whole number has, without its sign.
fn length(v) {
  return numbers.length(v)
}

# One of its bits, for a number that is not below 0.
fn bit_at(v, i) {
  if bit_and(v, 1) == 1 {
    if i > 62 {
      return 0
    }
    return bit_and(shift_right(core.untag(v), i), 1)
  }
  if i / 32 >= big.size(v) {
    return 0
  }
  return bit_and(shift_right(big.digit(v, i / 32), i mod 32), 1)
}

fn negate(v) {
  if bit_and(v, 1) == 1 {
    return core.number(0 - core.untag(v))
  }
  if core.is_packed(v) {
    return core.pack(bit_xor(bits(core.unpacked(v)), SIGN))
  }
  k = load32(v)
  if k == kinds.BIG {
    return big.negate(v)
  }
  if k == kinds.COMPLEX {
    return complex(bit_xor(load(v + 8), SIGN), bit_xor(load(v + 16), SIGN))
  }
  return core.pack(bit_xor(load(v + 8), SIGN))
}

fn absolute(v) {
  if is_whole(v) {
    if numbers.below_zero(v) {
      return negate(v)
    }
    return v
  }
  if is_complex(v) {
    r = hypot(load(v + 8), load(v + 16))
    if is_infinite(r) and not is_infinite(load(v + 8)) and not is_infinite(load(v + 16)) {
      errors.fail(kinds.OVERFLOW_ERROR, "absolute value too large")
    }
    return core.pack(r)
  }
  return core.pack(bit_and(point(v), ALL_BUT_SIGN))
}

fn invert(v) {
  return sub(core.number(-1), v)
}

# ---------------------------------------------------------------- bits of whole numbers

fn shift(a, n) {
  if bit_and(a, 1) == 1 and n < 62 {
    x = core.untag(a)
    if core.bits_of(x) + n < 62 {
      return core.small(shift_left(x, n))
    }
  }
  if a == kinds.ZERO {
    return a
  }
  return big.shift_up(a, n)
}

fn shift_by(op, a, b) {
  if numbers.below_zero(b) {
    errors.value_error("negative shift count")
  }
  if op == LEFT {
    if a == kinds.ZERO {
      return a
    }
    if bit_and(b, 1) == 0 or b > 2 * 68719476736 {
      errors.fail(kinds.OVERFLOW_ERROR, "too many digits in integer")
    }
    return shift(a, core.untag(b))
  }
  if bit_and(b, 1) == 0 {
    b = core.small(core.MAX_SMALL)
  }
  if bit_and(a, 1) == 1 {
    return core.small(shift_right(core.untag(a), core.least(core.untag(b), 63)))
  }
  return big.shift_down(a, core.untag(b))
}

fn bitwise(op, a, b) {
  if both_small(a, b) {
    if op == AND {
      return bit_and(a, b)
    }
    if op == OR {
      return bit_or(a, b)
    }
    return bit_or(bit_xor(a, b), 1)
  }
  if op == AND {
    return big.bitwise(big.AND, a, b)
  }
  if op == OR {
    return big.bitwise(big.OR, a, b)
  }
  return big.bitwise(big.XOR, a, b)
}

# ---------------------------------------------------------------- comparing

# -1, 0 or 1 for whole numbers and those with a point; 2 when one of them is
# not a number.
fn compare(a, b) {
  if both_small(a, b) {
    return (a > b) - (a < b)
  }
  x = core.is_float(a)
  y = core.is_float(b)
  if x and y {
    return compare_points(point(a), point(b))
  }
  if x {
    c = compare_mixed(b, point(a))
    if c == 2 {
      return 2
    }
    return 0 - c
  }
  if y {
    return compare_mixed(a, point(b))
  }
  return big.compare(a, b)
}

fn compare_points(a, b) {
  if is_nan(a) or is_nan(b) {
    return 2
  }
  return (as_float(a) > as_float(b)) - (as_float(a) < as_float(b))
}

# A whole number with one that has a point.
fn compare_mixed(n, b) {
  if is_nan(b) {
    return 2
  }
  if is_infinite(b) {
    if b < 0 {
      return 1
    }
    return -1
  }
  if bit_and(n, 1) == 1 {
    x = core.untag(n)
    if x < TWO_53 and x > -TWO_53 {
      return compare_points(bits(to_float(x)), b)
    }
  }
  w = to_whole(b)
  c = big_or_small(n, w)
  if c != 0 {
    return c
  }
  # The same but for what is after the point.
  return compare_points(floor_or_ceiling(b), b)
}

fn big_or_small(a, b) {
  if both_small(a, b) {
    return (a > b) - (a < b)
  }
  return big.compare(a, b)
}

fn floor_or_ceiling(b) {
  if bit_and(b, ALL_BUT_SIGN) >= bits(to_float(TWO_52)) {
    return b
  }
  return bits(to_float(truncate(as_float(b))))
}

# Whether two numbers are the same.
fn equal(a, b) {
  if both_small(a, b) {
    return a == b
  }
  if is_complex(a) or is_complex(b) {
    return as_float(first(a)) == as_float(first(b)) and as_float(second(a)) == as_float(second(b))
  }
  return compare(a, b) == 0
}

# ---------------------------------------------------------------- hashes

fn hash(v) {
  if bit_and(v, 1) == 1 {
    n = core.untag(v)
    if n < TWO_61 and n > -TWO_61 {
      if n == -1 {
        return -2
      }
      return n
    }
    return hash_whole(big.from_i64(n))
  }
  if core.is_packed(v) {
    return hash_point(bits(core.unpacked(v)), v)
  }
  k = load32(v)
  if k == kinds.BIG {
    return hash_whole(v)
  }
  if k == kinds.COMPLEX {
    h = hash_point(load(v + 8), v) + 1000003 * hash_point(load(v + 16), v)
    if h == -1 {
      h = -2
    }
    return h
  }
  return hash_point(load(v + 8), v)
}

fn hash_whole(v) {
  h = 0
  i = big.size(v) - 1
  while i >= 0 {
    h = turn_61(h, 32) + big.digit(v, i)
    if h >= TWO_61 {
      h -= TWO_61
    }
    i -= 1
  }
  if big.neg_of(v) == 1 {
    h = 0 - h
  }
  if h == -1 {
    h = -2
  }
  return h
}

# h * 2^k, counted in 2^61 - 1.
fn turn_61(h, k) {
  return bit_or(bit_and(shift_left(h, k), TWO_61), shift_right(h, 61 - k))
}

fn hash_point(b, v) {
  if is_nan(b) {
    return shift_right(v, 4)
  }
  if is_infinite(b) {
    if b < 0 {
      return -314159
    }
    return 314159
  }
  m = numbers.parts(bit_and(b, ALL_BUT_SIGN))
  k = numbers.POWER mod 61
  if k < 0 {
    k += 61
  }
  h = turn_61(m, k)
  if b < 0 {
    h = 0 - h
  }
  if h == -1 {
    h = -2
  }
  return h
}

# ---------------------------------------------------------------- from one kind to the other

# The whole number in front of the point, for bits that are a number.
fn to_whole(b) {
  if bit_and(b, ALL_BUT_SIGN) < bits(to_float(TWO_62)) {
    return core.small(truncate(as_float(b)))
  }
  m = numbers.parts(b)
  return big.shift_up(core.small(m), numbers.POWER)
}

fn want_finite(b) {
  if is_nan(b) {
    errors.value_error("cannot convert float NaN to integer")
  }
  if is_infinite(b) {
    errors.fail(kinds.OVERFLOW_ERROR, "cannot convert float infinity to integer")
  }
}

fn truncated(b) {
  want_finite(b)
  return to_whole(b)
}

fn floored(b) {
  want_finite(b)
  return to_whole(floor_bits(b))
}

fn raised(b) {
  want_finite(b)
  return to_whole(bit_xor(floor_bits(bit_xor(b, SIGN)), SIGN))
}

# The nearest whole number, and from the middle the even one, as bits.
fn nearest_bits(b) {
  x = bit_and(b, ALL_BUT_SIGN)
  if x >= bits(to_float(TWO_52)) {
    return b
  }
  f = floor_bits(x)
  half = as_float(x) - as_float(f)
  if half > 0.5 or half == 0.5 and oddness(f) == 1 {
    f = bits(as_float(f) + 1)
  }
  return bit_or(f, bit_and(b, SIGN))
}

fn rounded(b) {
  want_finite(b)
  return to_whole(nearest_bits(b))
}

# ---------------------------------------------------------------- complex numbers

fn complex(a, b) {
  c = core.alloc(24)
  store(c, kinds.COMPLEX)
  store(c + 8, a)
  store(c + 16, b)
  return c
}

fn first(v) {
  if is_complex(v) {
    return load(v + 8)
  }
  return point(v)
}

fn second(v) {
  if is_complex(v) {
    return load(v + 16)
  }
  return 0
}

fn complex_mul(a, b) {
  p = as_float(first(a))
  q = as_float(second(a))
  r = as_float(first(b))
  s = as_float(second(b))
  return complex(bits(p * r - q * s), bits(p * s + q * r))
}

fn complex_div(a, b) {
  p = as_float(first(a))
  q = as_float(second(a))
  r = as_float(first(b))
  s = as_float(second(b))
  if bit_and(bits(r), ALL_BUT_SIGN) >= bit_and(bits(s), ALL_BUT_SIGN) {
    if r == 0 {
      divided_by_zero("division by zero")
    }
    t = s / r
    d = r + s * t
    return complex(bits((p + q * t) / d), bits((q - p * t) / d))
  }
  t = r / s
  d = r * t + s
  return complex(bits((p * t + q) / d), bits((q * t - p) / d))
}

# The length of the way from 0 to (a, b).
fn hypot(a, b) {
  x = as_float(bit_and(a, ALL_BUT_SIGN))
  y = as_float(bit_and(b, ALL_BUT_SIGN))
  if bits(x) == INFINITY or bits(y) == INFINITY {
    return INFINITY
  }
  if x < y {
    t = x
    x = y
    y = t
  }
  if y == 0 {
    return bits(x)
  }
  # In numbers that are neither too large nor too small to be squared.
  scale = as_float(ONE_POINT)
  if bits(x) > 0x5F00000000000000 {
    scale = as_float(0x20B0000000000000)
  } else if bits(y) < 0x20B0000000000000 {
    scale = as_float(0x5F30000000000000)
  }
  x = x * scale
  y = y * scale
  xx = x * x
  yy = y * y
  low = math.lost_in(x, x, xx) + math.lost_in(y, y, yy)
  s = xx + yy
  low = low + (yy - (s - xx))
  h = square_root(s + low)
  # Once more, with the error of the square.
  hh = h * h
  h = h + ((s - hh) - math.lost_in(h, h, hh) + low) / (h + h)
  return bits(h / scale)
}

fn complex_pow(a, b) {
  p = as_float(first(a))
  q = as_float(second(a))
  r = as_float(first(b))
  s = as_float(second(b))
  if r == 0 and s == 0 {
    return complex(ONE_POINT, 0)
  }
  if p == 0 and q == 0 {
    if s != 0 or r < 0 {
      divided_by_zero("0.0 to a negative or complex power")
    }
    return complex(0, 0)
  }
  if s == 0 and oddness(bits(r)) != 0 and r <= 100 and r >= -100 {
    # As often as that.
    n = truncate(r)
    m = n
    if n < 0 {
      m = 0 - n
    }
    x = complex(ONE_POINT, 0)
    y = complex(bits(p), bits(q))
    while m > 0 {
      if bit_and(m, 1) == 1 {
        x = complex_mul(x, y)
      }
      m = shift_right(m, 1)
      if m > 0 {
        y = complex_mul(y, y)
      }
    }
    if n < 0 {
      x = complex_div(kinds.ONE, x)
    }
    return x
  }
  v = as_float(hypot(bits(p), bits(q)))
  size = as_float(math.power(bits(v), bits(r)))
  angle = as_float(math.atan2(bits(q), bits(p)))
  turned = angle * r
  if s != 0 {
    size = size * as_float(math.exp(bits(0 - angle * s)))
    turned = turned + s * as_float(math.log(bits(v)))
  }
  return complex(bits(size * as_float(math.cos(bits(turned)))), bits(size * as_float(math.sin(bits(turned)))))
}
