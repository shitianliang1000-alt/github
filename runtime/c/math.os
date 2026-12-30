# raw
# The functions of math.h. They take and return the 64 bits of numbers with
# a point. What the names with an f and an l at the end do comes from the
# same functions (see compiler/c/code.os).

import "../core"
import "../math"
import "number"
import "start"

let INFINITY = 0x7FF0000000000000
let NOT_A_NUMBER = 0x7FF8000000000000
let NO_SIGN = 0x7FFFFFFFFFFFFFFF
let SIGN = -9223372036854775808
let TWO_52 = 4503599627370496
let TWO_53 = 9007199254740992
let LN2 = 0.6931471805599453
let LN2_REST = 2.3190468138462996e-17
let HALF = 0x3FE0000000000000
let ONE = 0x3FF0000000000000
let OUTSIDE = 33
let TOO_LARGE = 34
let SPLIT = 134217729

# The part of the last product or sum that did not fit.
var LOST = 0

fn no_sign(b) {
  return bit_and(b, NO_SIGN)
}

fn is_nan(b) {
  return bit_and(b, NO_SIGN) > INFINITY
}

fn like(b, other) {
  return bit_or(bit_and(b, NO_SIGN), bit_and(other, SIGN))
}

# There is no result: errno says so. `sign` is the sign that the processor
# gives to such a result.
fn none(sign) {
  store32(start.ERRNO, OUTSIDE)
  return bit_or(sign, NOT_A_NUMBER)
}

fn too_large(b) {
  if no_sign(b) == INFINITY or no_sign(b) < TWO_52 {
    store32(start.ERRNO, TOO_LARGE)
  }
  return b
}

# ---------------------------------------------------------------- the nearest whole numbers

fn c_floor(b) {
  x = as_float(b)
  if no_sign(b) >= bits(to_float(TWO_52)) {
    return b
  }
  t = to_float(truncate(x))
  if t > x {
    t = t - 1
  }
  return bit_or(bits(t), bit_and(b, SIGN))
}

fn c_ceil(b) {
  x = as_float(b)
  if no_sign(b) >= bits(to_float(TWO_52)) {
    return b
  }
  t = to_float(truncate(x))
  if t < x {
    t = t + 1
  }
  return bit_or(bits(t), bit_and(b, SIGN))
}

fn c_trunc(b) {
  if no_sign(b) >= bits(to_float(TWO_52)) {
    return b
  }
  return bit_or(bits(to_float(truncate(as_float(b)))), bit_and(b, SIGN))
}

# From the middle away from 0.
fn c_round(b) {
  if no_sign(b) >= bits(to_float(TWO_52)) {
    return b
  }
  x = as_float(no_sign(b))
  t = to_float(truncate(x))
  if x - t >= 0.5 {
    t = t + 1
  }
  return bit_or(bits(t), bit_and(b, SIGN))
}

# From the middle to the even one.
fn c_rint(b) {
  if no_sign(b) >= bits(to_float(TWO_52)) {
    return b
  }
  t = as_float(no_sign(b)) + TWO_52
  return bit_or(bits(t - TWO_52), bit_and(b, SIGN))
}

fn c_nearbyint(b) {
  return c_rint(b)
}

fn whole(b) {
  if no_sign(b) >= bits(9223372036854775808.5) {
    return SIGN
  }
  return truncate(as_float(b))
}

fn c_lround(b) {
  return whole(c_round(b))
}

fn c_llround(b) {
  return whole(c_round(b))
}

fn c_lrint(b) {
  return whole(c_rint(b))
}

fn c_llrint(b) {
  return whole(c_rint(b))
}

fn c_modf(b, place) {
  if no_sign(b) == INFINITY {
    store(place, b)
    return bit_and(b, SIGN)
  }
  t = c_trunc(b)
  store(place, t)
  if is_nan(b) {
    return b
  }
  return like(bits(as_float(b) - as_float(t)), b)
}

fn c_modff(b, place) {
  t = c_modf(b, place)
  # The place has room for a number of 32 bits only.
  store32(place, number.to_single(c_trunc(b)))
  return t
}

# ---------------------------------------------------------------- parts of numbers

fn c_fabs(b) {
  return no_sign(b)
}

fn c_copysign(a, b) {
  return like(a, b)
}

# The same for a number of 32 bits, which is small sooner.
fn c___fpclassifyf(b) {
  kind = c___fpclassify(b)
  if kind == 4 and bit_and(b, 9223372036854775807) < 4039728865751334912 {
    return 3
  }
  return kind
}

fn c___fpclassify(b) {
  b = no_sign(b)
  if b > INFINITY {
    return 0
  }
  if b == INFINITY {
    return 1
  }
  if b == 0 {
    return 2
  }
  if b < TWO_52 {
    return 3
  }
  return 4
}

fn c___isnan(b) {
  return is_nan(b)
}

fn c___isinf(b) {
  if b == INFINITY {
    return 1
  }
  return 0 - (no_sign(b) == INFINITY)
}

fn c___isfinite(b) {
  return no_sign(b) < INFINITY
}

fn c___signbit(b) {
  return b < 0
}

# x = m * 2^e with m from 0.5 on, below 1.
fn c_frexp(b, place) {
  store32(place, 0)
  if no_sign(b) >= INFINITY or no_sign(b) == 0 {
    return b
  }
  e = 0
  if no_sign(b) < TWO_52 {
    b = bits(as_float(b) * TWO_52)
    e = -52
  }
  e += bit_and(shift_right(b, 52), 2047) - 1022
  store32(place, e)
  return bit_or(bit_and(b, bit_xor(INFINITY, -1)), HALF)
}

fn c_ldexp(b, n) {
  x = as_float(b)
  if no_sign(b) >= INFINITY or no_sign(b) == 0 {
    return b
  }
  if n > 5000 {
    n = 5000
  }
  if n < -5000 {
    n = -5000
  }
  while n > 1000 {
    x = x * as_float(math.two_to(1000))
    n -= 1000
  }
  # Not into the numbers with fewer digits before the last step.
  while n < -900 {
    if no_sign(bits(x)) < shift_left(200, 52) {
      # It becomes one of those, or 0: round once.
      return too_large(like(numbers_rounded(bits(x), n), b))
    }
    x = x * as_float(math.two_to(-900))
    n += 900
  }
  if n < 0 and no_sign(bits(x)) < shift_left(2 - n, 52) {
    return too_large(like(numbers_rounded(bits(x), n), b))
  }
  return too_large(bits(x * as_float(math.two_to(n))))
}

# |x| * 2^n, where the result is close to 0.
fn numbers_rounded(b, n) {
  b = no_sign(b)
  e = shift_right(b, 52)
  m = bit_and(b, TWO_52 - 1)
  if e == 0 {
    e = 1
  } else {
    m += TWO_52
  }
  # m * 2^(e - 1075 + n) in units of 2^-1074.
  drop = 1 - e - n
  if drop <= 0 {
    return shift_left(m, 0 - drop)
  }
  if drop > 55 {
    return 0
  }
  half = shift_left(1, drop - 1)
  rest = bit_and(m, half + half - 1)
  m = shift_right(m, drop)
  if rest > half or rest == half and bit_and(m, 1) == 1 {
    m += 1
  }
  return m
}

fn c_scalbn(b, n) {
  return c_ldexp(b, n)
}

fn c_scalbln(b, n) {
  return c_ldexp(b, n)
}

fn c_logb(b) {
  if no_sign(b) >= INFINITY {
    return no_sign(b)
  }
  if no_sign(b) == 0 {
    store32(start.ERRNO, TOO_LARGE)
    return bit_or(SIGN, INFINITY)
  }
  return bits(to_float(power_of_two(b)))
}

fn c_ilogb(b) {
  if no_sign(b) == 0 or no_sign(b) > INFINITY {
    store32(start.ERRNO, OUTSIDE)
    return -2147483648
  }
  if no_sign(b) == INFINITY {
    store32(start.ERRNO, OUTSIDE)
    return 2147483647
  }
  return power_of_two(b)
}

fn power_of_two(b) {
  b = no_sign(b)
  if b < TWO_52 {
    return 63 - leading_zeros(b) - 1074
  }
  return shift_right(b, 52) - 1023
}

fn c_nextafter(a, b) {
  if is_nan(a) {
    return a
  }
  if is_nan(b) {
    return b
  }
  x = as_float(a)
  y = as_float(b)
  if x == y {
    return b
  }
  if x == 0 {
    return bit_or(bit_and(b, SIGN), 1)
  }
  if (x < y) == (a >= 0) {
    return a + 1
  }
  return a - 1
}

# The same for numbers of 32 bits.
fn c_nextafterf(a, b) {
  if is_nan(a) {
    return a
  }
  if is_nan(b) {
    return b
  }
  x = as_float(a)
  y = as_float(b)
  if x == y {
    return b
  }
  if x == 0 {
    return bit_or(bit_and(b, SIGN), shift_left(1023 - 149, 52))
  }
  step = shift_left(1, 29)
  if no_sign(a) < shift_left(1023 - 126, 52) {
    # Close to 0 all steps have the same size.
    tiny = as_float(shift_left(1023 - 149, 52))
    if x < y {
      return bits(x + tiny)
    }
    return bits(x - tiny)
  }
  if (x < y) == (a >= 0) {
    a += step
    if no_sign(a) >= shift_left(1023 + 128, 52) {
      return like(INFINITY, a)
    }
    return a
  }
  return a - step
}

fn c_nan(p) {
  return NOT_A_NUMBER
}

# ---------------------------------------------------------------- arithmetic

fn c_sqrt(b) {
  if b < 0 and b != SIGN and is_nan(b) == 0 {
    return none(SIGN)
  }
  return bits(square_root(as_float(b)))
}

fn c_fmin(a, b) {
  if is_nan(a) {
    return b
  }
  if is_nan(b) or as_float(a) < as_float(b) {
    return a
  }
  if as_float(a) == as_float(b) {
    return bit_or(a, b)
  }
  return b
}

fn c_fmax(a, b) {
  if is_nan(a) {
    return b
  }
  if is_nan(b) or as_float(a) > as_float(b) {
    return a
  }
  if as_float(a) == as_float(b) {
    return bit_and(a, b)
  }
  return b
}

fn c_fdim(a, b) {
  if is_nan(a) {
    return a
  }
  if is_nan(b) {
    return b
  }
  if as_float(a) <= as_float(b) {
    return 0
  }
  return bits(as_float(a) - as_float(b))
}

# What is left of x after taking y as often as it fits, with the sign of x.
fn c_fmod(a, b) {
  if is_nan(a) or is_nan(b) {
    return bits(as_float(a) + as_float(b))
  }
  x = no_sign(a)
  y = no_sign(b)
  if x == INFINITY or y == 0 {
    return none(SIGN)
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

# The same with the nearest number of times.
fn c_remainder(a, b) {
  if is_nan(a) or is_nan(b) {
    return bits(as_float(a) + as_float(b))
  }
  if no_sign(a) == INFINITY or no_sign(b) == 0 {
    return none(SIGN)
  }
  if no_sign(b) == INFINITY {
    return a
  }
  y = as_float(no_sign(b))
  r = as_float(no_sign(a))
  if y < 8.9e307 {
    r = as_float(c_fmod(no_sign(a), bits(y + y)))
  }
  # r is below 2y: take y once or not.
  if y > 4.5e-308 {
    half = 0.5 * y
    if r > half {
      r = r - y
      if r >= half {
        r = r - y
      }
    }
  } else if r + r > y {
    r = r - y
    if r + r >= y {
      r = r - y
    }
  }
  if r == 0 {
    return bit_and(a, SIGN)
  }
  if a < 0 {
    return bits(-r)
  }
  return bits(r)
}

# x * y; LOST is what the result left out.
fn product(a, b) {
  x = as_float(a)
  y = as_float(b)
  p = x * y
  t = SPLIT * x
  x1 = t - (t - x)
  x2 = x - x1
  t = SPLIT * y
  y1 = t - (t - y)
  y2 = y - y1
  LOST = bits(((x1 * y1 - p) + x1 * y2 + x2 * y1) + x2 * y2)
  return bits(p)
}

# x + y in the same way.
fn sum(a, b) {
  x = as_float(a)
  y = as_float(b)
  s = x + y
  t = s - x
  LOST = bits((x - (s - t)) + (y - t))
  return bits(s)
}

# x * y + z, rounded once.
fn c_fma(a, b, c) {
  x = as_float(a)
  y = as_float(b)
  z = as_float(c)
  if no_sign(a) >= INFINITY or no_sign(b) >= INFINITY or no_sign(c) >= INFINITY {
    return bits(x * y + z)
  }
  if x == 0 or y == 0 or z == 0 {
    if z == 0 and x != 0 and y != 0 {
      return bits(x * y)
    }
    return bits(x * y + z)
  }
  p = product(a, b)
  p_low = LOST
  s = sum(p, c)
  s_low = LOST
  # The three small parts, with the last bit set when something is left out.
  low = sum(p_low, s_low)
  if LOST != 0 and LOST != SIGN and bit_and(low, 1) == 0 {
    if (as_float(LOST) > 0) == (as_float(low) > 0) {
      low += 1
    } else {
      low -= 1
    }
  }
  return bits(as_float(s) + as_float(low))
}

fn c_hypot(a, b) {
  if no_sign(a) == INFINITY or no_sign(b) == INFINITY {
    return INFINITY
  }
  if is_nan(a) or is_nan(b) {
    return bits(as_float(a) + as_float(b))
  }
  x = no_sign(a)
  y = no_sign(b)
  if x < y {
    t = x
    x = y
    y = t
  }
  if y == 0 {
    return x
  }
  if x - y > shift_left(60, 52) {
    return bits(as_float(x) + as_float(y))
  }
  # So that the squares are neither too large nor too small.
  scale = 0
  if x > shift_left(1023 + 500, 52) {
    scale = -600
  } else if y < shift_left(1023 - 450, 52) {
    scale = 600
  }
  if scale != 0 {
    x = c_ldexp(x, scale)
    y = c_ldexp(y, scale)
  }
  xx = product(x, x)
  low = as_float(LOST)
  yy = product(y, y)
  low = low + as_float(LOST)
  s = sum(xx, yy)
  low = low + as_float(LOST)
  r = square_root(as_float(s) + low)
  # Once more, with the error of the square.
  rr = product(bits(r), bits(r))
  rest = ((as_float(s) - as_float(rr)) - as_float(LOST)) + low
  r = r + rest / (r + r)
  if scale != 0 {
    return too_large(c_ldexp(bits(r), 0 - scale))
  }
  return bits(r)
}

# ---------------------------------------------------------------- powers and logarithms

fn c_exp(b) {
  r = math.exp(b)
  if no_sign(b) < INFINITY {
    too_large(r)
  }
  return r
}

fn c_exp2(b) {
  if is_nan(b) {
    return b
  }
  return c_pow(bits(to_float(2)), b)
}

fn c_expm1(b) {
  if is_nan(b) or no_sign(b) < shift_left(1023 - 54, 52) {
    return b
  }
  x = as_float(b)
  if x > 0.25 or x < -0.25 {
    if x > 709.79 {
      return too_large(INFINITY)
    }
    if x < -45 {
      return bits(-1 + as_float(math.exp(b)))
    }
    e = as_float(math.exponent(b, 0))
    low = as_float(math.LOST)
    two = as_float(math.two_to(math.SCALE))
    return bits(math.plus(e * two, low * two, to_float(-1), to_float(0)))
  }
  # x + x^2 / 2! + …
  p = 1.1470745597729725e-11 * x + 1.6059043836821613e-10
  p = p * x + 2.08767569878681e-9
  p = p * x + 2.505210838544172e-8
  p = p * x + 2.755731922398589e-7
  p = p * x + 2.7557319223985893e-6
  p = p * x + 2.48015873015873e-5
  p = p * x + 0.0001984126984126984
  p = p * x + 0.001388888888888889
  p = p * x + 0.008333333333333333
  p = p * x + 0.041666666666666664
  p = p * x + 0.16666666666666666
  q = x * x
  return bits(math.plus(x, to_float(0), 0.5 * q, 0.5 * math.lost_in(x, x, q) + q * x * p))
}

fn before_log(b) {
  if no_sign(b) == 0 {
    store32(start.ERRNO, TOO_LARGE)
    return bit_or(SIGN, INFINITY)
  }
  if is_nan(b) {
    return b
  }
  if b < 0 {
    return none(SIGN)
  }
  return 0
}

fn c_log(b) {
  r = before_log(b)
  if r != 0 {
    return r
  }
  return math.log(b)
}

fn c_log1p(b) {
  if is_nan(b) or no_sign(b) < shift_left(1023 - 54, 52) {
    return b
  }
  x = as_float(b)
  if x <= -1 {
    return before_log(bits(x + 1))
  }
  if b == INFINITY {
    return b
  }
  u = 1 + x
  # What 1 + x left out.
  if x < 1 {
    rest = x - (u - 1)
  } else {
    rest = 1 - (u - x)
  }
  return math.log_of(bits(u), bits(rest))
}

fn c_log2(b) {
  r = before_log(b)
  if r != 0 or b >= INFINITY {
    if r != 0 {
      return r
    }
    return b
  }
  return math.log_to(b, bits(1.4426950408889634), bits(2.0355273740931033e-17))
}

fn c_log10(b) {
  r = before_log(b)
  if r != 0 or b >= INFINITY {
    if r != 0 {
      return r
    }
    return b
  }
  return math.log_to(b, bits(0.4342944819032518), bits(1.098319650216765e-17))
}

fn c_pow(a, b) {
  x = as_float(a)
  y = as_float(b)
  if y == 0 or a == ONE {
    return ONE
  }
  if is_nan(a) or is_nan(b) {
    return bits(x + y)
  }
  # Whether y is whole, and odd.
  kind = 0
  if no_sign(b) < INFINITY {
    if no_sign(b) >= bits(to_float(TWO_53)) {
      kind = 2
    } else if to_float(truncate(y)) == y {
      kind = 2 - bit_and(truncate(y), 1)
    }
  }
  if no_sign(b) == INFINITY {
    if no_sign(a) == ONE {
      return ONE
    }
    if (no_sign(a) > ONE) == (b > 0) {
      return INFINITY
    }
    return 0
  }
  sign = 0
  if a < 0 and kind == 1 {
    sign = SIGN
  }
  if no_sign(a) == INFINITY {
    if b > 0 {
      return bit_or(sign, INFINITY)
    }
    return sign
  }
  if x == 0 {
    if b > 0 {
      return sign
    }
    store32(start.ERRNO, TOO_LARGE)
    return bit_or(sign, INFINITY)
  }
  if a < 0 and kind == 0 {
    return none(SIGN)
  }
  return too_large(bit_or(sign, no_sign(math.power(no_sign(a), b))))
}

# The third root.
fn c_cbrt(b) {
  if no_sign(b) >= INFINITY or no_sign(b) == 0 {
    return b
  }
  x = no_sign(b)
  scale = 0
  if x < TWO_52 {
    x = c_ldexp(x, 54)
    scale = -18
  }
  r = as_float(math.exp(bits(as_float(math.log(x)) / 3)))
  # A step nearer, with the exact error.
  q = r * r
  p = math.times(q, math.lost_in(r, r, q), r, to_float(0))
  r = r + ((as_float(x) - p) - as_float(math.LOST)) / (3 * q)
  if scale != 0 {
    return like(c_ldexp(bits(r), scale), b)
  }
  return like(bits(r), b)
}

# ---------------------------------------------------------------- angles

fn c_sin(b) {
  if no_sign(b) >= INFINITY {
    if is_nan(b) {
      return b
    }
    return none(SIGN)
  }
  if no_sign(b) == 0 {
    return b
  }
  return math.sin(b)
}

fn c_cos(b) {
  if no_sign(b) >= INFINITY {
    if is_nan(b) {
      return b
    }
    return none(SIGN)
  }
  return math.cos(b)
}

fn c_tan(b) {
  if no_sign(b) >= INFINITY {
    if is_nan(b) {
      return b
    }
    return none(SIGN)
  }
  if no_sign(b) == 0 {
    return b
  }
  return math.tan(b)
}

fn c_sincos(b, sine, cosine) {
  store(sine, c_sin(b))
  store(cosine, c_cos(b))
}

fn c_asin(b) {
  if is_nan(b) or no_sign(b) == 0 {
    return b
  }
  if no_sign(b) > ONE {
    return none(0)
  }
  return math.asin(b)
}

fn c_acos(b) {
  if is_nan(b) {
    return b
  }
  if no_sign(b) > ONE {
    return none(0)
  }
  return math.acos(b)
}

fn c_atan(b) {
  if is_nan(b) or no_sign(b) == 0 {
    return b
  }
  return math.atan(b)
}

fn c_atan2(a, b) {
  if is_nan(a) or is_nan(b) {
    return bits(as_float(a) + as_float(b))
  }
  if no_sign(a) == 0 {
    if b >= 0 {
      return a
    }
    return like(bits(3.141592653589793), a)
  }
  if no_sign(b) == INFINITY {
    if no_sign(a) == INFINITY {
      if b > 0 {
        return like(bits(0.7853981633974483), a)
      }
      return like(bits(2.356194490192345), a)
    }
    if b > 0 {
      return bit_and(a, SIGN)
    }
    return like(bits(3.141592653589793), a)
  }
  if no_sign(a) == INFINITY or no_sign(b) == 0 {
    return like(bits(1.5707963267948966), a)
  }
  return math.atan2(a, b)
}

fn c_sinh(b) {
  if no_sign(b) >= INFINITY or no_sign(b) < shift_left(1023 - 28, 52) {
    return b
  }
  x = as_float(no_sign(b))
  if x <= 0.25 {
    return like(bits(x + as_float(sinh_rest(bits(x)))), b)
  }
  if x > 711 {
    return too_large(like(INFINITY, b))
  }
  e = as_float(math.exponent(bits(x), 0))
  low = as_float(math.LOST)
  if x > 40 {
    return too_large(like(math.scaled(bits(e), math.SCALE - 1), b))
  }
  two = as_float(math.two_to(math.SCALE))
  e = e * two
  low = low * two
  q = math.over(to_float(1), to_float(0), e, low)
  q_low = as_float(math.LOST)
  return like(bits(0.5 * math.plus(e, low, -q, -q_low)), b)
}

# x^3 / 3! + x^5 / 5! + …
fn sinh_rest(b) {
  x = as_float(b)
  z = x * x
  p = 1.6059043836821613e-10 * z + 2.505210838544172e-8
  p = p * z + 2.7557319223985893e-6
  p = p * z + 0.0001984126984126984
  p = p * z + 0.008333333333333333
  p = p * z + 0.16666666666666666
  return bits(x * z * p)
}

fn c_cosh(b) {
  if no_sign(b) >= INFINITY {
    return no_sign(b)
  }
  x = as_float(no_sign(b))
  if x > 711 {
    return too_large(INFINITY)
  }
  e = as_float(math.exponent(bits(x), 0))
  low = as_float(math.LOST)
  if x > 40 {
    return too_large(math.scaled(bits(e), math.SCALE - 1))
  }
  two = as_float(math.two_to(math.SCALE))
  e = e * two
  low = low * two
  q = math.over(to_float(1), to_float(0), e, low)
  q_low = as_float(math.LOST)
  return bits(0.5 * math.plus(e, low, q, q_low))
}

fn c_tanh(b) {
  if is_nan(b) or no_sign(b) < shift_left(1023 - 28, 52) {
    return b
  }
  x = as_float(no_sign(b))
  if x > 22 {
    return like(ONE, b)
  }
  if x <= 0.25 {
    # sinh x / cosh x
    z = x * x
    p = 2.08767569878681e-9 * z + 2.755731922398589e-7
    p = p * z + 2.48015873015873e-5
    p = p * z + 0.001388888888888889
    p = p * z + 0.041666666666666664
    q = 0.5 * z + z * z * p
    c = 1 + q
    return like(bits(math.over(x, as_float(sinh_rest(bits(x))), c, q - (c - 1))), b)
  }
  # 1 - 2 / (e^2x + 1)
  e = as_float(math.exponent(bits(2 * x), 0))
  low = as_float(math.LOST)
  two = as_float(math.two_to(math.SCALE))
  e = math.plus(e * two, low * two, to_float(1), to_float(0))
  low = as_float(math.LOST)
  q = math.over(to_float(2), to_float(0), e, low)
  low = as_float(math.LOST)
  return like(bits(math.plus(to_float(1), to_float(0), -q, -low)), b)
}

# ln(x + sqrt(x^2 + n))
fn log_beside(b, n) {
  x = as_float(b)
  if x > 268435456 {
    r = as_float(math.log(b))
    low = as_float(math.LOST)
    return bits(math.plus(r, low, math.ALL_LN2, math.ALL_LN2_REST))
  }
  q = x * x
  s = math.plus(q, math.lost_in(x, x, q), to_float(n), to_float(0))
  if s == 0 {
    return 0
  }
  s = math.root(s, as_float(math.LOST))
  low = as_float(math.LOST)
  s = math.plus(s, low, x, to_float(0))
  return math.log_of(bits(s), math.LOST)
}

fn c_asinh(b) {
  if no_sign(b) >= INFINITY or no_sign(b) < shift_left(1023 - 28, 52) {
    return b
  }
  return like(log_beside(no_sign(b), 1), b)
}

fn c_acosh(b) {
  if is_nan(b) or b == INFINITY {
    return b
  }
  if as_float(b) < 1 {
    return none(SIGN)
  }
  return log_beside(b, -1)
}

fn c_atanh(b) {
  if is_nan(b) or no_sign(b) < shift_left(1023 - 28, 52) {
    return b
  }
  x = as_float(no_sign(b))
  if x > 1 {
    return none(SIGN)
  }
  if x == 1 {
    store32(start.ERRNO, TOO_LARGE)
    return like(INFINITY, b)
  }
  # (ln(1 + x) - ln(1 - x)) / 2
  u = 1 + x
  c = as_float(math.log_of(bits(u), bits(x - (u - 1))))
  c_low = as_float(math.LOST)
  u = 1 - x
  d = as_float(math.log_of(bits(u), bits((1 - u) - x)))
  d_low = as_float(math.LOST)
  return like(bits(0.5 * math.plus(c, c_low, -d, -d_low)), b)
}

# ---------------------------------------------------------------- others

# 2 / sqrt(pi) times the area below e^(-t^2) from 0 to x.
fn c_erf(b) {
  if is_nan(b) or no_sign(b) == 0 {
    return b
  }
  x = as_float(no_sign(b))
  if x > 6 {
    return like(ONE, b)
  }
  if x < 2.5 {
    return like(erf_near(bits(x)), b)
  }
  return like(bits(1 - as_float(erfc_far(bits(x)))), b)
}

fn c_erfc(b) {
  if is_nan(b) {
    return b
  }
  x = as_float(no_sign(b))
  if x < 2.5 {
    r = as_float(erf_near(bits(x)))
    low = as_float(math.LOST)
    if b >= 0 {
      r = -r
      low = -low
    }
    return bits(math.plus(to_float(1), to_float(0), r, low))
  }
  if b < 0 {
    if x > 6 {
      return bits(to_float(2))
    }
    return bits(2 - as_float(erfc_far(bits(x))))
  }
  if x > 27.3 {
    return 0
  }
  return erfc_far(b)
}

# e^(-x^2) in two parts, still to be multiplied by 2^SCALE.
fn bell(b) {
  x = as_float(b)
  q = x * x
  return math.exponent(bits(-q), bits(-math.lost_in(x, x, q)))
}

# 2 / sqrt(pi) * e^(-x^2) * (x + 2/3 x^3 + 4/15 x^5 + …)
fn erf_near(b) {
  x = as_float(b)
  q = 2 * x * x
  q_low = 2 * math.lost_in(x, x, 0.5 * q)
  term = x
  term_low = to_float(0)
  all = x
  all_low = to_float(0)
  k = 1
  while term > all * 1e-24 {
    term = math.times(term, term_low, q, q_low)
    term_low = as_float(math.LOST)
    term = math.over(term, term_low, to_float(2 * k + 1), to_float(0))
    term_low = as_float(math.LOST)
    all = math.plus(all, all_low, term, term_low)
    all_low = as_float(math.LOST)
    k += 1
  }
  e = as_float(bell(b))
  e_low = as_float(math.LOST)
  two = as_float(math.two_to(math.SCALE))
  all = math.times(all, all_low, e * two, e_low * two)
  all_low = as_float(math.LOST)
  return bits(math.times(all, all_low, 1.1283791670955126, 1.533545961316588e-17))
}

# e^(-x^2) / sqrt(pi) / (x + 1/2 / (x + 1 / (x + 3/2 / (x + …))))
fn erfc_far(b) {
  x = as_float(b)
  k = 20 + truncate(200 / (x * x))
  t = x
  low = to_float(0)
  while k > 0 {
    t = math.over(0.5 * to_float(k), to_float(0), t, low)
    low = as_float(math.LOST)
    t = math.plus(x, to_float(0), t, low)
    low = as_float(math.LOST)
    k -= 1
  }
  e = as_float(bell(b))
  e_low = as_float(math.LOST)
  e = math.over(e, e_low, t, low)
  e_low = as_float(math.LOST)
  e = math.times(e, e_low, 0.5641895835477563, 7.66772980658294e-18)
  k = 0
  if e < 0.5 {
    # `scaled` wants a number from 0.5 to 2.
    k = -8
    e = e * 256
  }
  while e < 0.5 {
    e = e * 2
    k -= 1
  }
  return math.scaled(bits(e), math.SCALE + k)
}

# Lanczos' formula, with the numbers that Python and Boost use, so that the
# results are the same: gamma(x) = S(x) y^(x - 1/2) / e^y for y = x + G - 1/2,
# where S(x) is what `lanczos` gives.
let G = 6.02468004077673
let G_LESS = 5.52468004077673
let LN_PI = 1.1447298858494002

fn lanczos(b) {
  x = as_float(b)
  if x < 5 {
    n = 2.5066282746310002 * x + 210.82427775157936
    n = n * x + 8071.672002365816
    n = n * x + 186056.26539522348
    n = n * x + 2876370.6289353725
    n = n * x + 31426415.585400194
    n = n * x + 248874557.86205417
    n = n * x + 1439720407.3117216
    n = n * x + 6039542586.352028
    n = n * x + 17921034426.037209
    n = n * x + 35711959237.35567
    n = n * x + 42919803642.6491
    n = n * x + 23531376880.41076
    d = x + 66
    d = d * x + 1925
    d = d * x + 32670
    d = d * x + 357423
    d = d * x + 2637558
    d = d * x + 13339535
    d = d * x + 45995730
    d = d * x + 105258076
    d = d * x + 150917976
    d = d * x + 120543840
    d = d * x + 39916800
    return bits(n / (d * x))
  }
  n = 23531376880.41076 / x + 42919803642.6491
  n = n / x + 35711959237.35567
  n = n / x + 17921034426.037209
  n = n / x + 6039542586.352028
  n = n / x + 1439720407.3117216
  n = n / x + 248874557.86205417
  n = n / x + 31426415.585400194
  n = n / x + 2876370.6289353725
  n = n / x + 186056.26539522348
  n = n / x + 8071.672002365816
  n = n / x + 210.82427775157936
  n = n / x + 2.5066282746310002
  d = 39916800 / x + 120543840
  d = d / x + 150917976
  d = d / x + 105258076
  d = d / x + 45995730
  d = d / x + 13339535
  d = d / x + 2637558
  d = d / x + 357423
  d = d / x + 32670
  d = d / x + 1925
  d = d / x + 66
  d = d / x + 1
  return bits(n / d)
}

fn c_tgamma(b) {
  if is_nan(b) or b == INFINITY {
    return b
  }
  x = as_float(b)
  if x == 0 {
    store32(start.ERRNO, TOO_LARGE)
    return like(INFINITY, b)
  }
  if x < 0 and (no_sign(b) == INFINITY or c_floor(b) == b) {
    return none(SIGN)
  }
  if x > 0 and x <= 23 and c_floor(b) == b {
    p = to_float(1)
    for i in 2..<truncate(x) {
      p = p * to_float(i)
    }
    return bits(p)
  }
  size = as_float(no_sign(b))
  if size < 1e-20 {
    return too_large(bits(1 / x))
  }
  if size > 200 {
    if x > 0 {
      return too_large(INFINITY)
    }
    return too_large(bits(0 / as_float(sine_of_pi(b))))
  }
  y = size + G_LESS
  # What y has no digits for.
  if size > G_LESS {
    z = (y - size) - G_LESS
  } else {
    z = (y - G_LESS) - size
  }
  z = z * G / y
  sum_of = as_float(lanczos(bits(size)))
  e = as_float(math.exp(bits(y)))
  if x < 0 {
    r = -3.141592653589793 / as_float(sine_of_pi(bits(size))) / size * e / sum_of
    r = r - z * r
  } else {
    r = sum_of / e
    r = r + z * r
  }
  # y^(x - 1/2), in two steps if it could be too large.
  if size < 140 {
    q = as_float(math.power(bits(y), bits(size - 0.5)))
    if x < 0 {
      return too_large(bits(r / q))
    }
    return too_large(bits(r * q))
  }
  q = as_float(math.power(bits(y), bits(size / 2 - 0.25)))
  if x < 0 {
    return too_large(bits(r / q / q))
  }
  return too_large(bits(r * q * q))
}

# sin(pi x)
fn sine_of_pi(b) {
  y = as_float(c_fmod(no_sign(b), bits(to_float(2))))
  n = truncate(2 * y + 0.5)
  if n == 0 {
    r = math.sin(bits(3.141592653589793 * y))
  } else if n == 1 {
    r = math.cos(bits(3.141592653589793 * (y - 0.5)))
  } else if n == 2 {
    r = math.sin(bits(3.141592653589793 * (1 - y)))
  } else if n == 3 {
    r = bit_xor(math.cos(bits(3.141592653589793 * (y - 1.5))), SIGN)
  } else {
    r = math.sin(bits(3.141592653589793 * (y - 2)))
  }
  return bit_xor(r, bit_and(b, SIGN))
}

# The logarithm of |gamma(x)|.
fn c_lgamma(b) {
  if is_nan(b) {
    return b
  }
  if no_sign(b) == INFINITY {
    return INFINITY
  }
  x = as_float(b)
  if x <= 0 and as_float(c_floor(b)) == x {
    store32(start.ERRNO, TOO_LARGE)
    return INFINITY
  }
  if x == 1 or x == 2 {
    return 0
  }
  size = as_float(no_sign(b))
  if size < 1e-20 {
    return bit_xor(math.log(bits(size)), SIGN)
  }
  r = as_float(math.log(lanczos(bits(size)))) - G
  r = r + (size - 0.5) * (as_float(math.log(bits(size + G - 0.5))) - 1)
  if x < 0 {
    r = LN_PI - as_float(math.log(no_sign(sine_of_pi(bits(size))))) - as_float(math.log(bits(size))) - r
  }
  return bits(r)
}
