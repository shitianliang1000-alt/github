# raw
# Powers, logarithms and angles for approximate numbers. These functions take
# and return the 64 bits of such numbers (see numbers.os).
#
# Each of them brings its argument close to 0 with a rule like
# e^(r + k ln 2) = e^r * 2^k, and adds up the first terms of the series for
# that. Tables with the results for some numbers make r very small. What is
# added at the end is in two parts: a number, and what that has no digits for
# (LOST). So nearly always the result is the closest number that there is.

import "big"
import "core"
import "numbers"

let TWO_52 = 4503599627370496
let INFINITY = 0x7FF0000000000000
let NOT_A_NUMBER = 0x7FF8000000000000
let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
let SIGN = -9223372036854775808
# The digits after the first one of the square root of 2.
let ROOT_OF_2 = 0x6A09E667F3BCD
# ln 2 in two parts. The first one has so few digits that a whole number up
# to 2^20 times it has no error.
let LN2 = 0.6931471803691238
let LN2_REST = 1.9082149292705877e-10
# The same for ln 2 / 128, and one with all digits in the first part.
let LN2_128 = 0.00541521234663378
let LN2_128_REST = 1.4907929134926466e-12
let ALL_LN2 = 0.6931471805599453
let ALL_LN2_REST = 2.3190468138462996e-17
# The same for a quarter turn, half of pi, in three parts; and in two.
let QUARTER = 1.5707963267341256
let QUARTER_MORE = 6.077100506303966e-11
let QUARTER_REST = 2.0222662487959506e-21
let HALF_PI = 1.5707963267948966
let HALF_PI_REST = 6.123233995736766e-17
let PI = 3.141592653589793
let PI_REST = 1.2246467991473532e-16
# x times this, less what that is more than x, has the upper half of the
# digits of x.
let SPLIT = 134217729
# 2^(1 / 128), and the sine and the cosine of 1 / 64.
let STEP = 1.0054299011128027
let STEP_REST = 9.499186535455032e-17
let STEP_SINE = 0.015624364224883372
let STEP_SINE_REST = -1.2650937552759816e-19
let STEP_COSINE = 0.9998779321710066
let STEP_COSINE_REST = 3.216122229972341e-17
# Larger angles need more digits of pi.
let LARGE = 1048576
let PI_DIGITS = 360

# What did not fit in the result of a function, and how many quarter turns
# `quarters` left out.
var LOST = 0
var TURNS = 0
# The result of `exponent` is still to be multiplied by 2^SCALE.
var SCALE = 0
# Tables, which are made when they are needed. All numbers in them have two
# parts: 2^(k / 128) for k from 0 to 127; ln(k / 128) for k from 91 to 181;
# the sine and the cosine of k / 64 for k up to 51; and the angle whose
# tangent is k / 64 for k up to 64.
var POWERS = 0
var LOGARITHMS = 0
var WAVES = 0
var ANGLES = 0

# The bits of 2^k.
fn two_to(k) {
  return shift_left(k + 1023, 52)
}

fn is_nan(b) {
  return bit_and(b, ALL_BUT_SIGN) > INFINITY
}

# The whole number closest to an x that is not too large.
fn nearest(b) {
  if b < 0 {
    return truncate(as_float(b) - 0.5)
  }
  return truncate(as_float(b) + 0.5)
}

# ---------------------------------------------------------------- numbers in two parts

# (x + x_low) * (y + y_low)
fn times(x, x_low, y, y_low) {
  p = x * y
  e = lost_in(x, y, p) + (x * y_low + x_low * y)
  r = p + e
  LOST = bits(e - (r - p))
  return r
}

# (x + x_low) + (y + y_low)
fn plus(x, x_low, y, y_low) {
  s = x + y
  t = s - x
  e = ((x - (s - t)) + (y - t)) + (x_low + y_low)
  r = s + e
  LOST = bits(e - (r - s))
  return r
}

# (x + x_low) / (y + y_low)
fn over(x, x_low, y, y_low) {
  q = x / y
  p = q * y
  e = (((x - p) - lost_in(q, y, p)) + (x_low - q * y_low)) / y
  r = q + e
  LOST = bits(e - (r - q))
  return r
}

# The square root of x + x_low, which is above 0.
fn root(x, x_low) {
  q = square_root(x)
  p = q * q
  e = (((x - p) - lost_in(q, q, p)) + x_low) / (q + q)
  r = q + e
  LOST = bits(e - (r - q))
  return r
}

# What the product p of a and b has no digits for.
fn lost_in(a, b, p) {
  # Each number in two halves: then no product of these needs rounding.
  a_high = a * SPLIT
  a_high = a_high - (a_high - a)
  b_high = b * SPLIT
  b_high = b_high - (b_high - b)
  a_low = a - a_high
  b_low = b - b_high
  return (((a_high * b_high - p) + a_high * b_low) + a_low * b_high) + a_low * b_low
}

# The first ten terms of t + t^3 / 3 + t^5 / 5 + …, for t = n / d; or of the
# same with every second one taken away. That is ln((d + n) / (d - n)) / 2, or
# the angle whose tangent is t.
fn sum_of(n, d, taken) {
  t = over(to_float(n), to_float(0), to_float(d), to_float(0))
  t_low = as_float(LOST)
  z = times(t, t_low, t, t_low)
  z_low = as_float(LOST)
  if taken == 1 {
    z = -z
    z_low = -z_low
  }
  s = to_float(0)
  s_low = to_float(0)
  k = 19
  while k > 0 {
    p = times(s, s_low, z, z_low)
    p_low = as_float(LOST)
    c = over(to_float(1), to_float(0), to_float(k), to_float(0))
    s = plus(c, as_float(LOST), p, p_low)
    s_low = as_float(LOST)
    k -= 2
  }
  return bits(times(s, s_low, t, t_low))
}

# ---------------------------------------------------------------- powers of e

# e^x.
fn exp(b) {
  return exp_of(b, 0)
}

fn make_powers() {
  t = core.alloc_plain(2048)
  a = to_float(1)
  low = to_float(0)
  for k in 0..127 {
    store(t + 16 * k, bits(a))
    store(t + 16 * k + 8, bits(low))
    a = times(a, low, STEP, STEP_REST)
    low = as_float(LOST)
  }
  POWERS = t
}

# e^(x + y), where y is only what did not fit in the digits of x.
fn exp_of(b, y) {
  x = as_float(b)
  if is_nan(b) {
    return b
  }
  if x > 709.79 {
    return INFINITY
  }
  if x < -745.2 {
    return 0
  }
  if POWERS == 0 {
    make_powers()
  }
  # x = r + k ln 2 / 128, for an r of at most ln 2 / 256.
  k = nearest(bits(x * 184.6649652337873))
  n = to_float(k)
  high = x - n * LN2_128
  low = n * LN2_128_REST - as_float(y)
  r = high - low
  low = (high - r) - low
  # e^r = 1 + r + r^2 / 2! + r^3 / 3! + …
  p = 0.008333333333333333 * r + 0.041666666666666664
  p = p * r + 0.16666666666666666
  p = p * r + 0.5
  p = r + (r * r * p + low)
  t = POWERS + 16 * bit_and(k, 127)
  a = as_float(load(t))
  return scaled(bits(a + (a * p + as_float(load(t + 8)))), shift_right(k, 7))
}

# b * 2^k, for a b from 0.5 to 2.
fn scaled(b, k) {
  if k > -1021 and k < 1023 {
    return b + shift_left(k, 52)
  }
  # In two steps: 2^k alone may be too large or too small.
  half = shift_right(k, 1)
  return bits(as_float(b) * as_float(two_to(half)) * as_float(two_to(k - half)))
}

# e^(x + y) / 2^SCALE in two parts, for an x between -745 and 710.
fn exponent(b, y) {
  if POWERS == 0 {
    make_powers()
  }
  x = as_float(b)
  k = nearest(bits(x * 184.6649652337873))
  n = to_float(k)
  high = x - n * LN2_128
  low = n * LN2_128_REST
  r = high - low
  low = ((high - r) - low) + as_float(y)
  # The first two terms in two parts, the others are small.
  q = r * r
  q_low = lost_in(r, r, q)
  p = 0.0001984126984126984 * r + 0.001388888888888889
  p = p * r + 0.008333333333333333
  p = p * r + 0.041666666666666664
  p = p * r + 0.16666666666666666
  s = r + 0.5 * q
  s_low = (0.5 * q - (s - r)) + (0.5 * q_low + (low + (r * low + q * r * p)))
  t = POWERS + 16 * bit_and(k, 127)
  a = as_float(load(t))
  a_low = as_float(load(t + 8))
  s = times(a, a_low, s, s_low)
  s_low = as_float(LOST)
  SCALE = shift_right(k, 7)
  return bits(plus(a, a_low, s, s_low))
}

# ---------------------------------------------------------------- logarithms

fn make_logarithms() {
  t = core.alloc_plain(1456)
  a = to_float(0)
  low = to_float(0)
  store(t + 16 * 37, 0)
  store(t + 16 * 37 + 8, 0)
  # ln((k + 1) / k) = ln((d + 1) / (d - 1)), for d = 2 k + 1
  for k in 128..180 {
    g = as_float(sum_of(1, 2 * k + 1, 0))
    g_low = as_float(LOST)
    a = plus(a, low, g + g, g_low + g_low)
    low = as_float(LOST)
    store(t + 16 * (k - 90), bits(a))
    store(t + 16 * (k - 90) + 8, bits(low))
  }
  a = to_float(0)
  low = to_float(0)
  k = 127
  while k > 90 {
    g = as_float(sum_of(1, 2 * k + 1, 0))
    g_low = as_float(LOST)
    a = plus(a, low, -(g + g), -(g_low + g_low))
    low = as_float(LOST)
    store(t + 16 * (k - 91), bits(a))
    store(t + 16 * (k - 91) + 8, bits(low))
    k -= 1
  }
  LOGARITHMS = t
}

# ln x, for an x above 0. LOST has what the result has no digits for.
fn log(b) {
  LOST = 0
  if b >= INFINITY {
    return b
  }
  if LOGARITHMS == 0 {
    make_logarithms()
  }
  k = -1023
  if b < TWO_52 {
    # It is too close to 0 to have all its digits.
    b = bits(as_float(b) * TWO_52)
    k -= 52
  }
  # x = 2^k z, with z between the square roots of 1/2 and 2.
  k += shift_right(b, 52)
  b = bit_and(b, TWO_52 - 1)
  if b > ROOT_OF_2 {
    k += 1
    b -= TWO_52
  }
  z = as_float(b + two_to(0))
  # z = m (1 + u), for the m from the table that is next to it.
  j = truncate(z * 128 + 0.5)
  m = to_float(j) * 0.0078125
  d = z - m
  u = d / m
  # What u has no digits for: m has so few that these products are exact.
  half = u * SPLIT
  half = half - (half - u)
  u_low = ((d - half * m) - (u - half) * m) / m
  # ln(1 + u) = u - u^2 / 2 + u^3 / 3 - …
  q = u * u
  q_low = lost_in(u, u, q) + 2 * u * u_low
  p = 0.1111111111111111 - 0.1 * u
  p = 0.125 - p * u
  p = 0.14285714285714285 - p * u
  p = 0.16666666666666666 - p * u
  p = 0.2 - p * u
  p = 0.25 - p * u
  p = 0.3333333333333333 - p * u
  p = p * u * q
  q = 0.5 * q
  t = LOGARITHMS + 16 * (j - 91)
  a = as_float(load(t))
  n = to_float(k) * LN2
  s = n + a
  low = a - (s - n)
  r = s + u
  low = low + (u - (r - s))
  s = r - q
  low = low + ((r - s) - q)
  low = low + (as_float(load(t + 8)) + (u_low + (to_float(k) * LN2_REST + (p - 0.5 * q_low))))
  r = s + low
  LOST = bits(low - (r - s))
  return bits(r)
}

# ln(x + y), where y is what did not fit in the digits of x.
fn log_of(b, y) {
  r = as_float(log(b))
  low = as_float(LOST)
  d = as_float(y) / as_float(b)
  return bits(plus(r, low, d, to_float(0)))
}

# The logarithm of x to another base: c + c_low is 1 / ln of that.
fn log_to(b, c, c_low) {
  r = as_float(log(b))
  low = as_float(LOST)
  return bits(times(r, low, as_float(c), as_float(c_low)))
}

# x^y.
fn power(bx, by) {
  if bit_and(by, ALL_BUT_SIGN) == 0 or bx == two_to(0) {
    return two_to(0)
  }
  if is_nan(bx) or is_nan(by) {
    return NOT_A_NUMBER
  }
  sign = 0
  if bx < 0 {
    # Only whole powers; the odd ones are below 0.
    if numbers.floor_bits(by) != by {
      return NOT_A_NUMBER
    }
    if bit_and(by, ALL_BUT_SIGN) < two_to(53) {
      sign = shift_left(truncate(as_float(by)), 63)
    }
    bx = bit_and(bx, ALL_BUT_SIGN)
  }
  if bx == 0 or bx == INFINITY {
    if (bx == 0) == (by < 0) {
      return sign + INFINITY
    }
    return sign
  }
  if bit_and(by, ALL_BUT_SIGN) >= two_to(64) {
    if bx == two_to(0) {
      return bx
    }
    if (bx > two_to(0)) == (by > 0) {
      return INFINITY
    }
    return 0
  }
  y = as_float(by)
  high = as_float(log(bx))
  low = as_float(LOST)
  p = high * y
  return sign + exp_of(bits(p), bits(lost_in(high, y, p) + low * y))
}

# ---------------------------------------------------------------- angles

# x less the number of quarter turns that brings it closest to 0. This
# number is in TURNS, and LOST has what did not fit in the result.
fn quarters(b) {
  LOST = 0
  TURNS = 0
  size = bit_and(b, ALL_BUT_SIGN)
  if size <= bits(0.7853981633974483) {
    return b
  }
  if size >= INFINITY {
    return NOT_A_NUMBER
  }
  if size >= bits(to_float(LARGE)) {
    return many_quarters(b)
  }
  x = as_float(b)
  TURNS = nearest(bits(x * 0.6366197723675814))
  n = to_float(TURNS)
  a = x - n * QUARTER
  m = n * QUARTER_MORE
  high = a - m
  c = high - a
  low = ((a - (high - c)) - (m + c)) - n * QUARTER_REST
  r = high + low
  LOST = bits((high - r) + low)
  return bits(r)
}

# The same with exact numbers. Its error is as small for the largest x.
fn many_quarters(b) {
  start = core.here()
  p = core.alloc_plain(4 * PI_DIGITS)
  put(p, 0, "314159265358979323846264338327950288419716939937510582097494")
  put(p, 60, "459230781640628620899862803482534211706798214808651328230664")
  put(p, 120, "709384460955058223172535940812848111745028410270193852110555")
  put(p, 180, "964462294895493038196442881097566593344612847564823378678316")
  put(p, 240, "527120190914564856692346034861045432664821339360726024914127")
  put(p, 300, "372458700660631558817488152092096282925409171536436789259036")
  # pi = p / s, and x / (pi / 2) = n / d.
  p = big.from_decimal(p, PI_DIGITS)
  s = numbers.ten_to(PI_DIGITS - 1)
  s = core.op_add(s, s)
  n = core.op_mul(core.small(numbers.parts(b)), s)
  d = p
  if numbers.POWER > 0 {
    n = big.shift_up(n, numbers.POWER)
  } else if numbers.POWER < 0 {
    d = big.shift_up(d, 0 - numbers.POWER)
  }
  q = numbers.rounded_ratio(n, d, numbers.NEAR)
  TURNS = core.untag(core.op_mod(q, 9))
  # What is left, times pi / 2.
  n = core.op_mul(core.op_sub(n, core.op_mul(q, d)), p)
  r = numbers.closest(n, core.op_mul(d, s))
  core.give_back(start)
  return r
}

fn put(p, i, t) {
  mem_copy(p + 4 * i, core.chars_at(t, 0), 4 * core.tlen(t))
}

fn make_waves() {
  t = core.alloc_plain(1664)
  s = to_float(0)
  s_low = to_float(0)
  c = to_float(1)
  c_low = to_float(0)
  for k in 0..51 {
    store(t + 32 * k, bits(s))
    store(t + 32 * k + 8, bits(s_low))
    store(t + 32 * k + 16, bits(c))
    store(t + 32 * k + 24, bits(c_low))
    # sin(a + b) = sin a cos b + cos a sin b, and so on.
    x = times(s, s_low, STEP_COSINE, STEP_COSINE_REST)
    x_low = as_float(LOST)
    y = times(c, c_low, STEP_SINE, STEP_SINE_REST)
    y_low = as_float(LOST)
    x = plus(x, x_low, y, y_low)
    x_low = as_float(LOST)
    y = times(c, c_low, STEP_COSINE, STEP_COSINE_REST)
    y_low = as_float(LOST)
    z = times(s, s_low, STEP_SINE, STEP_SINE_REST)
    z_low = as_float(LOST)
    c = plus(y, y_low, -z, -z_low)
    c_low = as_float(LOST)
    s = x
    s_low = x_low
  }
  WAVES = t
}

# sin(r + LOST), or with `which` 1 the cosine, for an r close to 0. LOST has
# what the result has no digits for.
fn wave(b, which) {
  if WAVES == 0 {
    more = LOST
    make_waves()
    LOST = more
  }
  sign = bit_and(b, SIGN)
  r = as_float(bit_xor(b, sign))
  low = as_float(bit_xor(LOST, sign))
  if which == 1 {
    sign = 0
  }
  # r = k / 64 + d
  k = truncate(r * 64 + 0.5)
  d = r - to_float(k) * 0.015625
  t = WAVES + 32 * k
  if which == 0 {
    s = as_float(load(t))
    s_low = as_float(load(t + 8))
    c = as_float(load(t + 16))
    c_low = as_float(load(t + 24))
  } else {
    s = as_float(load(t + 16))
    s_low = as_float(load(t + 24))
    c = -as_float(load(t))
    c_low = -as_float(load(t + 8))
  }
  # sin(k / 64 + d) = s cos d + c sin d
  #                 = s + c d - (s (1 - cos d) + c (d - sin d))
  q = d * d
  e = d * q * (((0.0001984126984126984 * q) - 0.008333333333333333) * q + 0.16666666666666666)
  f = q * ((0.001388888888888889 * q - 0.041666666666666664) * q + 0.5)
  p = c * d
  h = s + p
  l = (p - (h - s)) + ((lost_in(c, d, p) + (s_low + c_low * d)) + (c * (low - e) - s * f))
  r = h + l
  LOST = bit_xor(bits(l - (r - h)), sign)
  return bit_xor(bits(r), sign)
}

fn sin(b) {
  r = quarters(b)
  return on_circle(r, TURNS)
}

fn cos(b) {
  r = quarters(b)
  return on_circle(r, TURNS + 1)
}

# The sine of r and n quarter turns.
fn on_circle(r, n) {
  if is_nan(r) {
    return r
  }
  r = wave(r, bit_and(n, 1))
  if bit_and(n, 2) != 0 {
    r = bit_xor(r, SIGN)
  }
  return r
}

fn tan(b) {
  r = quarters(b)
  if is_nan(r) {
    return r
  }
  more = LOST
  s = as_float(wave(r, 0))
  s_low = as_float(LOST)
  LOST = more
  c = as_float(wave(r, 1))
  c_low = as_float(LOST)
  if bit_and(TURNS, 1) == 1 {
    return bits(-over(c, c_low, s, s_low))
  }
  return bits(over(s, s_low, c, c_low))
}

fn make_angles() {
  t = core.alloc_plain(1040)
  a = to_float(0)
  low = to_float(0)
  store(t, 0)
  store(t + 8, 0)
  # The angle between those for (k - 1) / 64 and k / 64.
  for k in 1..64 {
    g = as_float(sum_of(64, 4096 + k * (k - 1), 1))
    a = plus(a, low, g, as_float(LOST))
    low = as_float(LOST)
    store(t + 16 * k, bits(a))
    store(t + 16 * k + 8, bits(low))
  }
  ANGLES = t
}

# The direction of the point (x, y), from 0 to a quarter turn, for y from 0 to
# x. Both have two parts, and so has the result.
fn angle(by, by_low, bx, bx_low) {
  if ANGLES == 0 {
    make_angles()
  }
  y = as_float(by)
  x = as_float(bx)
  # Its tangent is close to c = k / 64. The rest is the angle for
  # (y - c x) / (x + c y).
  k = truncate(y / x * 64 + 0.5)
  c = to_float(k) * 0.015625
  p = c * x
  u = y - p
  u_low = (as_float(by_low) - lost_in(c, x, p)) - c * as_float(bx_low)
  p = c * y
  v = x + p
  v_low = (p - (v - x)) + (lost_in(c, y, p) + (as_float(bx_low) + c * as_float(by_low)))
  r = over(u, u_low, v, v_low)
  low = as_float(LOST)
  z = r * r
  p = 0.1111111111111111 * z - 0.14285714285714285
  p = p * z + 0.2
  p = p * z - 0.3333333333333333
  t = ANGLES + 16 * k
  a = as_float(load(t))
  return bits(plus(a, as_float(load(t + 8)), r, low + r * z * p))
}

# The same for all directions above and on the line through 0: with `left` 1
# it is that of (-x, y).
fn direction(y, y_low, x, x_low, left) {
  if as_float(y) <= as_float(x) {
    a = as_float(angle(y, y_low, x, x_low))
    low = as_float(LOST)
    if left == 0 {
      return bits(a)
    }
    return bits(plus(PI, PI_REST, -a, -low))
  }
  a = as_float(angle(x, x_low, y, y_low))
  low = as_float(LOST)
  if left == 0 {
    a = -a
    low = -low
  }
  return bits(plus(HALF_PI, HALF_PI_REST, a, low))
}

fn atan(b) {
  if is_nan(b) {
    return b
  }
  sign = bit_and(b, SIGN)
  b = bit_xor(b, sign)
  if b > two_to(60) {
    return bit_xor(sign, bits(HALF_PI))
  }
  if b < two_to(-30) {
    x = as_float(b)
    return bit_xor(sign, bits(x - x * x * x * 0.3333333333333333))
  }
  return bit_xor(sign, direction(b, 0, two_to(0), 0, 0))
}

# The direction of the point (x, y).
fn atan2(by, bx) {
  if is_nan(bx) or is_nan(by) {
    return NOT_A_NUMBER
  }
  sign = bit_and(by, SIGN)
  y = bit_xor(by, sign)
  x = bit_and(bx, ALL_BUT_SIGN)
  if x == 0 and y == 0 {
    return by
  }
  left = 0
  if bx < 0 {
    left = 1
  }
  if y > x + shift_left(60, 52) {
    return bit_xor(sign, bits(HALF_PI))
  }
  if x > y + shift_left(60, 52) {
    if left == 1 {
      return bit_xor(sign, bits(PI))
    }
    return bit_xor(sign, bits(as_float(y) / as_float(x)))
  }
  # So that products are neither too large nor too small.
  if x > two_to(500) or y > two_to(500) {
    x = bits(as_float(x) * as_float(two_to(-600)))
    y = bits(as_float(y) * as_float(two_to(-600)))
  } else if x < two_to(-500) {
    x = bits(as_float(x) * as_float(two_to(600)))
    y = bits(as_float(y) * as_float(two_to(600)))
  }
  return bit_xor(sign, direction(y, 0, x, 0, left))
}

# The square root of 1 - x^2.
fn beside(b) {
  x = as_float(b)
  p = x * x
  h = 1 - p
  return bits(root(h, ((1 - h) - p) - lost_in(x, x, p)))
}

fn asin(b) {
  sign = bit_and(b, SIGN)
  b = bit_xor(b, sign)
  if b == two_to(0) {
    return bit_xor(sign, bits(HALF_PI))
  }
  if b > two_to(0) {
    return NOT_A_NUMBER
  }
  if b < two_to(-30) {
    x = as_float(b)
    return bit_xor(sign, bits(x + x * x * x * 0.16666666666666666))
  }
  y = beside(b)
  return bit_xor(sign, direction(b, 0, y, LOST, 0))
}

fn acos(b) {
  left = shift_right(b, 63)
  b = bit_and(b, ALL_BUT_SIGN)
  if b == two_to(0) {
    if left != 0 {
      return bits(PI)
    }
    return 0
  }
  if b > two_to(0) {
    return NOT_A_NUMBER
  }
  if b < two_to(-60) {
    return bits(HALF_PI)
  }
  y = beside(b)
  return direction(y, LOST, b, 0, 0 - left)
}
