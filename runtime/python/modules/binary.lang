# raw
# Numbers with a point as 2, 4 or 8 bytes, as IEEE 754 lays them out: for
# the module struct (the hidden module _binary).

import "../../core"
import "../../math"
import "../arith"
import "../bytes"
import "../errors"
import "../kinds"
import "../texts"
import "math"

let INFINITY = 9218868437227405312
let NO_SIGN = 9223372036854775807
let TWO_52 = 4503599627370496

# The closest number with `e_bits` for the exponent and `m_bits` for the
# digits; -1 when there is none.
fn narrow(b, e_bits, m_bits) {
  sign = shift_left(shift_right_u(b, 63), e_bits + m_bits)
  b = bit_and(b, NO_SIGN)
  top = shift_left(shift_left(1, e_bits) - 1, m_bits)
  if b > INFINITY {
    return sign + top + shift_left(1, m_bits - 1)
  }
  if b == INFINITY {
    return sign + top
  }
  e = shift_right(b, 52) - 1023 + shift_left(1, e_bits - 1) - 1
  m = bit_and(b, TWO_52 - 1) + TWO_52
  drop = 52 - m_bits
  if e <= 0 {
    # Close to 0 there are fewer digits.
    drop += 1 - e
    e = 0
    if drop > 55 {
      return sign
    }
  } else {
    m -= TWO_52
  }
  half = shift_left(1, drop - 1)
  rest = bit_and(m, half + half - 1)
  m = shift_right(m, drop)
  if rest > half or rest == half and bit_and(m, 1) == 1 {
    m += 1
  }
  # When m has become too long, it is the next exponent.
  r = shift_left(e, m_bits) + m
  if r >= top {
    return -1
  }
  return sign + r
}

fn wide(n, e_bits, m_bits) {
  sign = shift_left(shift_right(n, e_bits + m_bits), 63)
  most = shift_left(1, e_bits) - 1
  e = bit_and(shift_right(n, m_bits), most)
  one = shift_left(1, m_bits)
  m = bit_and(n, one - 1)
  if e == most {
    return bit_or(sign, INFINITY + shift_left(m, 52 - m_bits))
  }
  if e == 0 {
    if m == 0 {
      return sign
    }
    e = 1
    while bit_and(m, one) == 0 {
      m += m
      e -= 1
    }
    m -= one
  }
  e += 1023 - shift_right(most, 1)
  return bit_or(sign, shift_left(e, 52) + shift_left(m, 52 - m_bits))
}

# The bytes of a number, the last ones first.
fn from_float(x, size) {
  size = core.untag(size)
  b = math.point_of(x)
  r = bytes.new(kinds.BYTES, size)
  p = load(r + 16)
  if size == 8 {
    store(p, b)
    return r
  }
  n = 0
  if size == 4 {
    n = narrow(b, 8, 23)
  } else {
    n = narrow(b, 5, 10)
  }
  if n == -1 {
    if size == 4 {
      errors.fail(kinds.OVERFLOW_ERROR, "float too large to pack with f format")
    }
    errors.fail(kinds.OVERFLOW_ERROR, "float too large to pack with e format")
  }
  for i in 0..<size {
    store8(p + i, shift_right_u(n, 8 * i))
  }
  return r
}

# The number from so many bytes, the last ones first.
fn to_float(data) {
  b = bytes.want(data)
  p = load(b + 16)
  size = load32(b + 4)
  if size == 8 {
    return core.pack(load(p))
  }
  n = 0
  for i in 0..<size {
    n += shift_left(load8(p + i), 8 * i)
  }
  if size == 4 {
    return core.pack(wide(n, 8, 23))
  }
  return core.pack(wide(n, 5, 10))
}
