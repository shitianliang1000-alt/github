# raw
# Python's module math. The functions themselves are those of the C library
# (../../c/math.os); here is what Python does with their arguments and
# with results that are no numbers.

import "../../big"
import "../../c/math" as cmath
import "../../c/start" as cstart
import "../../core"
import "../../math"
import "../../numbers"
import "../arith"
import "../errors"
import "../kinds"
import "../lists"
import "../loops"
import "../ops"
import "../types"

let INFINITY = 0x7FF0000000000000
let NOT_A_NUMBER = 0x7FF8000000000000
let NO_SIGN = 0x7FFFFFFFFFFFFFFF
let SIGN = -9223372036854775808

# The bits of a number: math's functions take whole numbers and objects with
# __float__ too.
fn point_of(v) {
  if cstart.ERRNO == 0 {
    # Where those functions write what went wrong.
    cstart.ERRNO = core.alloc(8)
  }
  if core.is_packed(v) {
    return bits(core.unpacked(v))
  }
  n = arith.number(v)
  if n != kinds.MISSING {
    if not arith.is_complex(n) {
      return arith.point(n)
    }
  }
  if types.kind(v) == kinds.INSTANCE {
    f = types.special(v, "__float__")
    if f != kinds.MISSING {
      r = ops.call_own0(f, v)
      if not core.is_float(r) {
        errors.fail5(kinds.TYPE_ERROR, types.name_of(v), ".__float__ returned non-float (type ", types.name_of(r), ")", "")
      }
      return arith.point(r)
    }
    n = ops.index_or(v)
    if n != kinds.MISSING {
      return arith.point(n)
    }
  }
  errors.fail_for("must be real number, not ", v, "")
}

fn outside() {
  errors.value_error("math domain error")
}

fn too_large() {
  errors.fail(kinds.OVERFLOW_ERROR, "math range error")
}

fn is_plain(b) {
  return bit_and(b, NO_SIGN) < INFINITY
}

# The result r of a function of x: not a number is an error unless x was
# none, and so is a result without end for an x that has one. The second
# kind is too large, or for some functions a place where they have no value.
fn result(r, x, grows) {
  if arith.is_nan(r) {
    if not arith.is_nan(x) {
      outside()
    }
  } else if arith.is_infinite(r) and is_plain(x) {
    if grows {
      too_large()
    }
    outside()
  }
  return core.pack(r)
}

fn sqrt(x) {
  b = point_of(x)
  if b < 0 and bit_and(b, NO_SIGN) != 0 and not arith.is_nan(b) {
    outside()
  }
  return core.pack(bits(square_root(as_float(b))))
}

fn exp(x) {
  b = point_of(x)
  return result(math.exp(b), b, true)
}

fn exp2(x) {
  b = point_of(x)
  return result(cmath.c_exp2(b), b, true)
}

fn expm1(x) {
  b = point_of(x)
  return result(cmath.c_expm1(b), b, true)
}

fn sin(x) {
  b = point_of(x)
  return result(cmath.c_sin(b), b, false)
}

fn cos(x) {
  b = point_of(x)
  return result(cmath.c_cos(b), b, false)
}

fn tan(x) {
  b = point_of(x)
  return result(cmath.c_tan(b), b, false)
}

fn asin(x) {
  b = point_of(x)
  return result(cmath.c_asin(b), b, false)
}

fn acos(x) {
  b = point_of(x)
  return result(cmath.c_acos(b), b, false)
}

fn atan(x) {
  b = point_of(x)
  return result(cmath.c_atan(b), b, false)
}

fn atan2(y, x) {
  a = point_of(y)
  return core.pack(cmath.c_atan2(a, point_of(x)))
}

fn sinh(x) {
  b = point_of(x)
  return result(cmath.c_sinh(b), b, true)
}

fn cosh(x) {
  b = point_of(x)
  return result(cmath.c_cosh(b), b, true)
}

fn tanh(x) {
  b = point_of(x)
  return result(cmath.c_tanh(b), b, false)
}

fn asinh(x) {
  b = point_of(x)
  return result(cmath.c_asinh(b), b, false)
}

fn acosh(x) {
  b = point_of(x)
  return result(cmath.c_acosh(b), b, false)
}

fn atanh(x) {
  b = point_of(x)
  return result(cmath.c_atanh(b), b, false)
}

fn erf(x) {
  return core.pack(cmath.c_erf(point_of(x)))
}

fn erfc(x) {
  return core.pack(cmath.c_erfc(point_of(x)))
}

fn cbrt(x) {
  b = point_of(x)
  return result(cmath.c_cbrt(b), b, false)
}

fn gamma(x) {
  b = point_of(x)
  if b == bit_or(INFINITY, SIGN) or bit_and(b, NO_SIGN) == 0 {
    outside()
  }
  return result(cmath.c_tgamma(b), b, true)
}

fn lgamma(x) {
  b = point_of(x)
  if is_plain(b) and as_float(b) <= to_float(0) and arith.floor_bits(b) == b {
    outside()
  }
  return result(cmath.c_lgamma(b), b, true)
}

fn fabs(x) {
  return core.pack(bit_and(point_of(x), NO_SIGN))
}

fn pow(x, y) {
  a = point_of(x)
  b = point_of(y)
  r = cmath.c_pow(a, b)
  if is_plain(a) and is_plain(b) {
    if arith.is_nan(r) {
      outside()
    }
    if arith.is_infinite(r) {
      if bit_and(a, NO_SIGN) == 0 {
        outside()
      }
      too_large()
    }
  }
  return core.pack(r)
}

# ---------------------------------------------------------------- logarithms

let LN2 = 0.6931471805599453

# The logarithm of a number that is no larger than numbers with a point go:
# which is 0 for the natural one, 2 or 10.
fn log_of(b, which) {
  if which == 2 {
    return cmath.c_log2(b)
  }
  if which == 10 {
    return cmath.c_log10(b)
  }
  return math.log(b)
}

fn any_log(x, which) {
  if core.is_obj(x, kinds.BIG) {
    if big.sign(x) < 0 {
      outside()
    }
    n = arith.length(x)
    if n > 1000 {
      # x = m * 2^n, with m from 0.5 to 1.
      m = numbers.closest(x, arith.shift(kinds.ONE, n))
      # The same as Python: two logarithms.
      two = as_float(log_of(bits(to_float(2)), which))
      return bits(as_float(log_of(m, which)) + two * to_float(n))
    }
  }
  b = point_of(x)
  if as_float(b) <= to_float(0) {
    outside()
  }
  return log_of(b, which)
}

fn log(x, base) {
  a = any_log(x, 0)
  if base == kinds.MISSING {
    return core.pack(a)
  }
  b = any_log(base, 0)
  if bit_and(b, NO_SIGN) == 0 {
    errors.fail(kinds.ZERO_DIVISION_ERROR, "float division by zero")
  }
  return core.pack(bits(as_float(a) / as_float(b)))
}

fn log2(x) {
  return core.pack(any_log(x, 2))
}

fn log10(x) {
  return core.pack(any_log(x, 10))
}

fn log1p(x) {
  b = point_of(x)
  return result(cmath.c_log1p(b), b, false)
}

# ---------------------------------------------------------------- whole numbers

# floor, ceil and trunc: `name` is what the object's own method is called.
fn to_side(x, name) {
  if bit_and(x, 1) == 1 or core.is_float(x) {
    return kinds.MISSING
  }
  n = arith.whole(x)
  if n != kinds.MISSING {
    return n
  }
  f = types.special(x, name)
  if f != kinds.MISSING {
    return ops.call_own0(f, x)
  }
  return kinds.MISSING
}

fn floor(x) {
  r = to_side(x, "__floor__")
  if r != kinds.MISSING {
    return r
  }
  if bit_and(x, 1) == 1 {
    return x
  }
  return arith.floored(point_of(x))
}

fn ceil(x) {
  r = to_side(x, "__ceil__")
  if r != kinds.MISSING {
    return r
  }
  if bit_and(x, 1) == 1 {
    return x
  }
  return arith.raised(point_of(x))
}

fn trunc(x) {
  if core.is_float(x) {
    return arith.truncated(arith.point(x))
  }
  r = to_side(x, "__trunc__")
  if r != kinds.MISSING {
    return r
  }
  if bit_and(x, 1) == 1 {
    return x
  }
  errors.fail_for("type ", x, " doesn't define __trunc__ method")
}

# a * (a + 1) * … * z
fn product(a, z) {
  if z - a < 8 {
    r = kinds.ONE
    while a <= z {
      r = arith.mul(r, core.small(a))
      a += 1
    }
    return r
  }
  middle = (a + z) / 2
  return arith.mul(product(a, middle), product(middle + 1, z))
}

fn factorial(n) {
  v = ops.index(n)
  if arith.compare(v, kinds.ZERO) < 0 {
    errors.value_error("factorial() not defined for negative values")
  }
  if bit_and(v, 1) == 0 {
    errors.fail(kinds.OVERFLOW_ERROR, "factorial() argument should not exceed 9223372036854775807")
  }
  return product(2, core.untag(v))
}

fn two_gcd(a, b) {
  a = arith.absolute(a)
  b = arith.absolute(b)
  while b != kinds.ZERO {
    if arith.both_small(a, b) {
      x = core.untag(a)
      y = core.untag(b)
      while y != 0 {
        t = x mod y
        x = y
        y = t
      }
      return core.small(x)
    }
    t = arith.modulo(a, b)
    a = b
    b = t
  }
  return a
}

fn gcd(items) {
  r = kinds.ZERO
  for i in 0..<load32(items + 4) {
    r = two_gcd(r, ops.index(load(items + 8 + 8 * i)))
  }
  return r
}

fn lcm(items) {
  r = kinds.ONE
  for i in 0..<load32(items + 4) {
    v = ops.index(load(items + 8 + 8 * i))
    if v == kinds.ZERO or r == kinds.ZERO {
      r = kinds.ZERO
      continue
    }
    r = arith.absolute(arith.mul(arith.floor_divide(r, two_gcd(r, v)), v))
  }
  return r
}

fn want_count(v, name) {
  if arith.compare(v, kinds.ZERO) < 0 {
    errors.fail3(kinds.VALUE_ERROR, name, " must be a non-negative integer", "")
  }
}

fn comb(n, k) {
  n = ops.index(n)
  k = ops.index(k)
  want_count(n, "n")
  want_count(k, "k")
  rest = arith.sub(n, k)
  if arith.compare(rest, kinds.ZERO) < 0 {
    return kinds.ZERO
  }
  if arith.compare(rest, k) < 0 {
    k = rest
  }
  if bit_and(k, 1) == 0 {
    errors.fail(kinds.OVERFLOW_ERROR, "min(n - k, k) must not exceed 9223372036854775807")
  }
  r = kinds.ONE
  count = core.untag(k)
  for i in 0..<count {
    r = arith.floor_divide(arith.mul(r, arith.sub(n, core.small(i))), core.small(i + 1))
  }
  return r
}

fn perm(n, k) {
  if k == kinds.MISSING or k == kinds.NONE {
    return factorial(n)
  }
  n = ops.index(n)
  k = ops.index(k)
  want_count(n, "n")
  want_count(k, "k")
  if arith.compare(k, n) > 0 {
    return kinds.ZERO
  }
  if bit_and(k, 1) == 0 {
    errors.fail(kinds.OVERFLOW_ERROR, "k must not exceed 9223372036854775807")
  }
  if bit_and(n, 1) == 1 {
    return product(core.untag(n) - core.untag(k) + 1, core.untag(n))
  }
  r = kinds.ONE
  for i in 0..<core.untag(k) {
    r = arith.mul(r, arith.sub(n, core.small(i)))
  }
  return r
}

fn isqrt(n) {
  n = ops.index(n)
  if arith.compare(n, kinds.ZERO) < 0 {
    errors.value_error("isqrt() argument must be nonnegative")
  }
  if bit_and(n, 1) == 1 {
    x = core.untag(n)
    r = truncate(square_root(to_float(x)))
    while r * r > x {
      r -= 1
    }
    while (r + 1) * (r + 1) <= x {
      r += 1
    }
    return core.small(r)
  }
  # Newton: from above, until it does not become smaller.
  r = arith.shift(kinds.ONE, arith.length(n) / 2 + 1)
  while true {
    next = arith.floor_divide(arith.add(r, arith.floor_divide(n, r)), core.small(2))
    if arith.compare(next, r) >= 0 {
      return r
    }
    r = next
  }
}

# ---------------------------------------------------------------- parts of numbers

fn pair(a, b) {
  return errors.tuple2(a, b)
}

fn modf(x) {
  b = point_of(x)
  if arith.is_infinite(b) {
    return pair(core.pack(bit_and(b, SIGN)), core.pack(b))
  }
  if arith.is_nan(b) {
    return pair(core.pack(b), core.pack(b))
  }
  whole = bit_or(arith.floor_bits(bit_and(b, NO_SIGN)), bit_and(b, SIGN))
  rest = bits(as_float(b) - as_float(whole))
  return pair(core.pack(bit_or(bit_and(rest, NO_SIGN), bit_and(b, SIGN))), core.pack(whole))
}

fn frexp(x) {
  b = point_of(x)
  place = core.alloc(8)
  m = cmath.c_frexp(b, place)
  return pair(core.pack(m), core.small(load32_s(place)))
}

fn ldexp(x, i) {
  b = point_of(x)
  n = arith.whole(i)
  if n == kinds.MISSING {
    errors.type_error("Expected an int as second argument to ldexp.")
  }
  if not is_plain(b) or bit_and(b, NO_SIGN) == 0 {
    return core.pack(b)
  }
  k = 100000
  if bit_and(n, 1) == 1 {
    if core.untag(n) < k {
      k = core.untag(n)
    }
  } else if big.sign(n) < 0 {
    k = -100000
  }
  if k < -100000 {
    k = -100000
  }
  r = cmath.c_ldexp(b, k)
  if arith.is_infinite(r) {
    too_large()
  }
  return core.pack(r)
}

fn copysign(x, y) {
  a = point_of(x)
  return core.pack(bit_or(bit_and(a, NO_SIGN), bit_and(point_of(y), SIGN)))
}

fn fmod(x, y) {
  a = point_of(x)
  b = point_of(y)
  if arith.is_infinite(b) and is_plain(a) {
    return core.pack(a)
  }
  if arith.is_nan(a) or arith.is_nan(b) {
    return core.pack(NOT_A_NUMBER)
  }
  if arith.is_infinite(a) or bit_and(b, NO_SIGN) == 0 {
    outside()
  }
  return core.pack(cmath.c_fmod(a, b))
}

fn remainder(x, y) {
  a = point_of(x)
  b = point_of(y)
  if arith.is_nan(a) {
    return core.pack(a)
  }
  if arith.is_nan(b) {
    return core.pack(b)
  }
  if arith.is_infinite(a) or bit_and(b, NO_SIGN) == 0 {
    outside()
  }
  if arith.is_infinite(b) {
    return core.pack(a)
  }
  return core.pack(cmath.c_remainder(a, b))
}

fn isnan(x) {
  if arith.is_nan(point_of(x)) {
    return kinds.TRUE
  }
  return kinds.FALSE
}

fn isinf(x) {
  if arith.is_infinite(point_of(x)) {
    return kinds.TRUE
  }
  return kinds.FALSE
}

fn isfinite(x) {
  if is_plain(point_of(x)) {
    return kinds.TRUE
  }
  return kinds.FALSE
}

fn isclose(a, b, relative, absolute) {
  x = point_of(a)
  y = point_of(b)
  r = 1e-09
  if relative != kinds.MISSING {
    r = as_float(point_of(relative))
  }
  s = to_float(0)
  if absolute != kinds.MISSING {
    s = as_float(point_of(absolute))
  }
  if r < 0 or s < 0 {
    errors.value_error("tolerances must be non-negative")
  }
  if as_float(x) == as_float(y) {
    return kinds.TRUE
  }
  if arith.is_infinite(x) or arith.is_infinite(y) {
    return kinds.FALSE
  }
  d = as_float(bit_and(bits(as_float(x) - as_float(y)), NO_SIGN))
  if d <= r * as_float(bit_and(y, NO_SIGN)) {
    return kinds.TRUE
  }
  if d <= r * as_float(bit_and(x, NO_SIGN)) or d <= s {
    return kinds.TRUE
  }
  return kinds.FALSE
}

fn degrees(x) {
  return core.pack(bits(as_float(point_of(x)) * 57.29577951308232))
}

fn radians(x) {
  return core.pack(bits(as_float(point_of(x)) * 0.017453292519943295))
}

fn nextafter(x, y, steps) {
  a = point_of(x)
  b = point_of(y)
  n = 1
  if steps != kinds.MISSING and steps != kinds.NONE {
    v = ops.index(steps)
    if arith.compare(v, kinds.ZERO) < 0 {
      errors.value_error("steps must be a non-negative integer")
    }
    n = core.MAX_SMALL
    if bit_and(v, 1) == 1 {
      n = core.untag(v)
    }
  }
  if arith.is_nan(a) {
    return core.pack(a)
  }
  if arith.is_nan(b) {
    return core.pack(b)
  }
  # As places in a row, with 0 in the middle.
  p = place(a)
  q = place(b)
  if p < q {
    if q - p <= n {
      return core.pack(b)
    }
    p += n
  } else {
    if p - q <= n {
      return core.pack(b)
    }
    p -= n
  }
  if p < 0 {
    return core.pack(bit_or(0 - p, SIGN))
  }
  return core.pack(p)
}

fn place(b) {
  if b < 0 {
    return 0 - bit_and(b, NO_SIGN)
  }
  return b
}

fn ulp(x) {
  b = bit_and(point_of(x), NO_SIGN)
  if b >= INFINITY {
    return core.pack(b)
  }
  if b == INFINITY - 1 {
    return core.pack(bits(as_float(b) - as_float(b - 1)))
  }
  return core.pack(bits(as_float(b + 1) - as_float(b)))
}

fn fma(x, y, z) {
  a = point_of(x)
  b = point_of(y)
  c = point_of(z)
  r = cmath.c_fma(a, b, c)
  if arith.is_nan(r) {
    if not (arith.is_nan(a) or arith.is_nan(b) or arith.is_nan(c)) {
      errors.value_error("invalid operation in fma")
    }
  } else if arith.is_infinite(r) and is_plain(a) and is_plain(b) and is_plain(c) {
    errors.fail(kinds.OVERFLOW_ERROR, "overflow in fma")
  }
  return core.pack(r)
}

# ---------------------------------------------------------------- lengths

# The square root of the sum of the squares of the n numbers whose bits are
# at p.
fn norm(p, n) {
  most = 0
  odd = false
  for i in 0..<n {
    b = bit_and(load(p + 8 * i), NO_SIGN)
    store(p + 8 * i, b)
    if b > INFINITY {
      odd = true
    } else if b > most {
      most = b
    }
  }
  if most == INFINITY {
    return INFINITY
  }
  if odd {
    return NOT_A_NUMBER
  }
  if most == 0 or n == 1 {
    return most
  }
  if n == 2 {
    return cmath.c_hypot(load(p), load(p + 8))
  }
  # Without its power of 2 every number is below 1.
  e = shift_right(most, 52) - 1022
  high = to_float(0)
  low = to_float(0)
  for i in 0..<n {
    b = cmath.c_ldexp(load(p + 8 * i), 0 - e)
    h = as_float(cmath.product(b, b))
    low = low + as_float(cmath.LOST)
    s = high + h
    if high >= h {
      low = low + ((high - s) + h)
    } else {
      low = low + ((h - s) + high)
    }
    high = s
  }
  r = square_root(high + low)
  # Once more, with the error of the square.
  h = as_float(cmath.product(bits(r), bits(r)))
  rest = ((high - h) - as_float(cmath.LOST)) + low
  r = r + rest / (r + r)
  return cmath.c_ldexp(bits(r), e)
}

fn hypot(items) {
  n = load32(items + 4)
  p = core.alloc(8 * n + 8)
  for i in 0..<n {
    store(p + 8 * i, point_of(load(items + 8 + 8 * i)))
  }
  return core.pack(norm(p, n))
}

fn dist(a, b) {
  x = lists.to_tuple(a)
  y = lists.to_tuple(b)
  n = load32(x + 4)
  if n != load32(y + 4) {
    errors.value_error("both points must have the same number of dimensions")
  }
  p = core.alloc(8 * n + 8)
  for i in 0..<n {
    u = as_float(point_of(load(x + 8 + 8 * i)))
    store(p + 8 * i, bits(u - as_float(point_of(load(y + 8 + 8 * i)))))
  }
  return core.pack(norm(p, n))
}

# ---------------------------------------------------------------- sums and products

fn prod(items, start) {
  r = kinds.ONE
  if start != kinds.MISSING {
    r = start
  }
  it = loops.iter(items)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return r
    }
    r = ops.mul(r, x)
  }
}

# Numbers whose sum is that of all numbers so far, exactly: from small to
# large, and none overlaps another. PARTS has their bits.
var PARTS = 0
var ROOM = 0
var MANY = 0

fn add_part(b) {
  x = as_float(b)
  k = 0
  for i in 0..<MANY {
    y = as_float(load(PARTS + 8 * i))
    if bit_and(bits(x), NO_SIGN) < bit_and(bits(y), NO_SIGN) {
      t = x
      x = y
      y = t
    }
    s = x + y
    low = y - (s - x)
    if low != to_float(0) {
      store(PARTS + 8 * k, bits(low))
      k += 1
    }
    x = s
  }
  if bits(x) != 0 {
    if not is_plain(bits(x)) {
      errors.fail(kinds.OVERFLOW_ERROR, "intermediate overflow in fsum")
    }
    if k >= ROOM {
      more = core.alloc(16 * ROOM)
      mem_copy(more, PARTS, 8 * k)
      PARTS = more
      ROOM = 2 * ROOM
    }
    store(PARTS + 8 * k, bits(x))
    k += 1
  }
  MANY = k
}

fn start_parts() {
  ROOM = 32
  PARTS = core.alloc(8 * ROOM)
  MANY = 0
}

# The number that is closest to the sum of the parts.
fn all_parts() {
  n = MANY
  if n == 0 {
    return 0
  }
  n -= 1
  high = as_float(load(PARTS + 8 * n))
  low = to_float(0)
  while n > 0 {
    x = high
    n -= 1
    y = as_float(load(PARTS + 8 * n))
    high = x + y
    low = y - (high - x)
    if low != to_float(0) {
      break
    }
  }
  # Exactly in the middle: the next part says to which side.
  if n > 0 {
    next = as_float(load(PARTS + 8 * (n - 1)))
    if low < 0 and next < 0 or low > 0 and next > 0 {
      y = low * 2
      x = high + y
      if y == x - high {
        high = x
      }
    }
  }
  return bits(high)
}

fn fsum(items) {
  start_parts()
  it = loops.iter(items)
  special = to_float(0)
  only_infinite = to_float(0)
  is_special = false
  while true {
    v = loops.next(it)
    if v == kinds.MISSING {
      break
    }
    b = point_of(v)
    if is_plain(b) {
      add_part(b)
    } else {
      if arith.is_infinite(b) {
        only_infinite = only_infinite + as_float(b)
      }
      special = special + as_float(b)
      is_special = true
    }
  }
  if is_special {
    if arith.is_nan(bits(only_infinite)) {
      errors.value_error("-inf + inf in fsum")
    }
    return core.pack(bits(special))
  }
  return core.pack(all_parts())
}

fn sumprod(a, b) {
  x = loops.iter(a)
  y = loops.iter(b)
  whole = kinds.ZERO
  points = false
  others = kinds.MISSING
  start_parts()
  special = to_float(0)
  is_special = false
  while true {
    u = loops.next(x)
    v = loops.next(y)
    if u == kinds.MISSING or v == kinds.MISSING {
      if u != v {
        errors.value_error("Inputs are not the same length")
      }
      break
    }
    m = arith.whole(u)
    n = arith.whole(v)
    if m != kinds.MISSING and n != kinds.MISSING {
      whole = arith.add(whole, arith.mul(m, n))
    } else if (m != kinds.MISSING or core.is_float(u)) and (n != kinds.MISSING or core.is_float(v)) {
      points = true
      p = point_of(u)
      q = point_of(v)
      r = cmath.product(p, q)
      if is_plain(r) {
        lost = cmath.LOST
        add_part(r)
        add_part(lost)
      } else {
        r = bits(as_float(p) * as_float(q))
        special = special + as_float(r)
        is_special = true
      }
    } else {
      z = ops.mul(u, v)
      if others == kinds.MISSING {
        others = z
      } else {
        others = ops.add(others, z)
      }
    }
  }
  r = whole
  if points {
    if whole != kinds.ZERO {
      add_part(arith.point(whole))
    }
    if is_special {
      r = core.pack(bits(special))
    } else {
      r = core.pack(all_parts())
    }
  }
  if others != kinds.MISSING {
    r = ops.add(r, others)
  }
  return r
}
