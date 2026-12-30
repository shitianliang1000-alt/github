# raw
# The functions of stdlib.h about numbers: texts that are numbers, whole
# numbers, and rand.

import "../core"
import "../numbers"
import "start"

let NO_SIGN = 0x7FFFFFFFFFFFFFFF
let INFINITY = 0x7FF0000000000000
let NOT_A_NUMBER = 0x7FF8000000000000
let TWO_52 = 4503599627370496
let TWO_32 = 4294967296
let TOO_LARGE = 34

# Where the last number that was read ends, or 0 if there was none.
var END = 0

fn is_space(c) {
  return c == 32 or c >= 9 and c <= 13
}

fn is_digit(c) {
  return below(c - 48, 10)
}

# What a letter or digit stands for: 0 to 35, or 99.
fn digit_value(c) {
  if c >= 48 and c <= 57 {
    return c - 48
  }
  c = bit_or(c, 32)
  if c >= 97 and c <= 122 {
    return c - 87
  }
  return 99
}

# ---------------------------------------------------------------- whole numbers

# Reads a whole number from the text at p. A number that is too large
# becomes the largest one there is, with or without a sign.
fn read_whole(p, base, is_signed) {
  END = 0
  while is_space(load8(p)) {
    p += 1
  }
  sign = load8(p)
  if sign == 45 or sign == 43 {
    p += 1
  }
  if (base == 0 or base == 16) and load8(p) == 48 and bit_or(load8(p + 1), 32) == 120 and digit_value(load8(p + 2)) < 16 {
    p += 2
    base = 16
  }
  if base == 0 {
    base = 10
    if load8(p) == 48 {
      base = 8
    }
  }
  n = 0
  over = 0
  d = digit_value(load8(p))
  if d >= base {
    return 0
  }
  while d < base {
    if n < 0 or n >= 144115188075855872 {
      # It may not fit any more.
      if below(divide_u(-1 - d, base), n) {
        over = 1
      }
    }
    n = n * base + d
    p += 1
    d = digit_value(load8(p))
  }
  END = p
  if is_signed == 1 {
    if sign == 45 {
      if over == 1 or n < 0 and n != -NO_SIGN - 1 {
        store32(start.ERRNO, TOO_LARGE)
        return 0 - NO_SIGN - 1
      }
      return 0 - n
    }
    if over == 1 or n < 0 {
      store32(start.ERRNO, TOO_LARGE)
      return NO_SIGN
    }
    return n
  }
  if over == 1 {
    store32(start.ERRNO, TOO_LARGE)
    return -1
  }
  if sign == 45 {
    return 0 - n
  }
  return n
}

# Tells the program where the number ended.
fn tell_end(p, place) {
  if place != 0 {
    if END != 0 {
      p = END
    }
    store(place, p)
  }
}

fn c_strtol(p, end, base) {
  n = read_whole(p, base, 1)
  tell_end(p, end)
  return n
}

fn c_strtoll(p, end, base) {
  return c_strtol(p, end, base)
}

fn c_strtoul(p, end, base) {
  n = read_whole(p, base, 0)
  tell_end(p, end)
  return n
}

fn c_strtoull(p, end, base) {
  return c_strtoul(p, end, base)
}

fn c_atoi(p) {
  return extend32(read_whole(p, 10, 1))
}

fn c_atol(p) {
  return read_whole(p, 10, 1)
}

fn c_atoll(p) {
  return read_whole(p, 10, 1)
}

# ---------------------------------------------------------------- numbers with a point

# Whether the small letters of `t` are at p, however they are written.
fn is_word(p, t) {
  for i in 0..<core.tlen(t) {
    if bit_or(load8(p + i), 32) != core.tchar(t, i) {
      return 0
    }
  }
  return 1
}

# The bits of the number at p.
fn read_point(p) {
  END = 0
  while is_space(load8(p)) {
    p += 1
  }
  sign = 0
  if load8(p) == 45 {
    sign = -NO_SIGN - 1
  }
  if load8(p) == 45 or load8(p) == 43 {
    p += 1
  }
  if is_word(p, "inf") {
    END = p + 3
    if is_word(p, "infinity") {
      END = p + 8
    }
    return bit_or(sign, INFINITY)
  }
  if is_word(p, "nan") {
    END = p + 3
    return bit_or(sign, NOT_A_NUMBER)
  }
  if load8(p) == 48 and bit_or(load8(p + 1), 32) == 120 {
    q = p + 2
    if load8(q) == 46 {
      q += 1
    }
    if digit_value(load8(q)) < 16 {
      return bit_or(sign, in_base_16(p + 2))
    }
  }
  # The first 18 digits after the zeros at the start are in m; `more` says
  # whether there are others that are not 0.
  first = p
  m = 0
  count = 0
  power = 0
  more = 0
  any = 0
  point = 0
  while true {
    c = load8(p)
    if is_digit(c) {
      any = 1
      if count < 18 {
        m = 10 * m + c - 48
        if m > 0 {
          count += 1
        }
        power -= point
      } else {
        if c != 48 {
          more = 1
        }
        power += 1 - point
      }
    } else if c == 46 and point == 0 {
      point = 1
    } else {
      break
    }
    p += 1
  }
  if any == 0 {
    return 0
  }
  last = p
  END = p
  if bit_or(load8(p), 32) == 101 {
    q = p + 1
    e_sign = load8(q)
    if e_sign == 45 or e_sign == 43 {
      q += 1
    }
    if is_digit(load8(q)) {
      e = 0
      while is_digit(load8(q)) {
        if e < 100000 {
          e = 10 * e + load8(q) - 48
        }
        q += 1
      }
      END = q
      if e_sign == 45 {
        e = 0 - e
      }
      power += e
    }
  }
  b = with_power(m, power)
  if more == 1 {
    if with_power(m + 1, power) != b {
      b = exactly(first, last, power - extra_digits(first, last))
    }
  }
  if b == INFINITY or b < TWO_52 and m != 0 {
    store32(start.ERRNO, TOO_LARGE)
  }
  return bit_or(sign, b)
}

# The bits of the number closest to m * 10^power.
fn with_power(m, power) {
  if m == 0 {
    return 0
  }
  if m <= 9007199254740992 and power >= -22 and power <= 22 {
    # Both are exact, so that it is rounded once.
    if power < 0 {
      return bits(to_float(m) / as_float(ten(0 - power)))
    }
    return bits(to_float(m) * as_float(ten(power)))
  }
  if power > 310 {
    return INFINITY
  }
  if power < -345 {
    return 0
  }
  if power >= 0 {
    return numbers.closest(core.op_mul(core.small(m), numbers.ten_to(power)), numbers.ONE)
  }
  return numbers.closest(core.small(m), numbers.ten_to(0 - power))
}

# 10^n for an n up to 22.
fn ten(n) {
  p = 1.5 - 0.5
  while n >= 8 {
    p = p * 100000000
    n -= 8
  }
  while n > 0 {
    p = p * 10
    n -= 1
  }
  return bits(p)
}

# How many digits there are after the first 18 that count.
fn extra_digits(p, end) {
  count = 0
  extra = 0
  m = 0
  while p < end {
    c = load8(p)
    if c != 46 {
      if count < 18 {
        m += c - 48
        if m > 0 {
          count += 1
        }
      } else {
        extra += 1
      }
    }
    p += 1
  }
  return extra
}

# The number with all its digits, times 10^power.
fn exactly(p, end, power) {
  n = numbers.ZERO
  while p < end {
    # Up to 18 digits at a time.
    m = 0
    k = 0
    while p < end and k < 18 {
      if load8(p) != 46 {
        m = 10 * m + load8(p) - 48
        k += 1
      }
      p += 1
    }
    n = core.op_add(core.op_mul(n, numbers.ten_to(k)), core.small(m))
  }
  if power >= 0 {
    if power > 310 {
      return INFINITY
    }
    return numbers.closest(core.op_mul(n, numbers.ten_to(power)), numbers.ONE)
  }
  if power < -20000 {
    return 0
  }
  return numbers.closest(n, numbers.ten_to(0 - power))
}

# 1.8p3, after the 0x.
fn in_base_16(p) {
  m = 0
  power = 0
  point = 0
  while true {
    c = load8(p)
    d = digit_value(c)
    if d < 16 {
      if m < 288230376151711744 {
        m = 16 * m + d
        power -= 4 * point
      } else {
        if d != 0 {
          m = bit_or(m, 1)
        }
        power += 4 - 4 * point
      }
    } else if c == 46 and point == 0 {
      point = 1
    } else {
      break
    }
    p += 1
  }
  END = p
  if bit_or(load8(p), 32) == 112 {
    q = p + 1
    sign = load8(q)
    if sign == 45 or sign == 43 {
      q += 1
    }
    if is_digit(load8(q)) {
      e = 0
      while is_digit(load8(q)) {
        if e < 100000 {
          e = 10 * e + load8(q) - 48
        }
        q += 1
      }
      END = q
      if sign == 45 {
        e = 0 - e
      }
      power += e
    }
  }
  return numbers.rounded(m, power)
}

# The 32 bits of the number of that size that is closest.
fn to_single(b) {
  sign = bit_and(shift_right_u(b, 32), 2147483648)
  b = bit_and(b, NO_SIGN)
  if b > INFINITY {
    return bit_or(sign, 2143289344)
  }
  e = shift_right(b, 52) - 1023 + 127
  if e >= 255 {
    return bit_or(sign, 2139095040)
  }
  m = bit_and(b, TWO_52 - 1) + TWO_52
  drop = 29
  if e <= 0 {
    # Close to 0 there are fewer digits.
    drop = 30 - e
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
  return sign + shift_left(e, 23) + m
}

fn c_strtod(p, end) {
  b = read_point(p)
  tell_end(p, end)
  return b
}

fn c_atof(p) {
  return read_point(p)
}

# ---------------------------------------------------------------- whole numbers

fn c_abs(n) {
  if n < 0 {
    return extend32(0 - n)
  }
  return n
}

fn c_labs(n) {
  if n < 0 {
    return 0 - n
  }
  return n
}

fn c_llabs(n) {
  return c_labs(n)
}

fn check(b) {
  if b == 0 {
    start.fault(0, 8)
  }
}

fn c_div(into, a, b) {
  check(b)
  store32(into, a / b)
  store32(into + 4, a mod b)
  return into
}

fn c_ldiv(into, a, b) {
  check(b)
  store(into, a / b)
  store(into + 8, a mod b)
  return into
}

fn c_lldiv(into, a, b) {
  return c_ldiv(into, a, b)
}

# ---------------------------------------------------------------- random numbers

# The same numbers as on Linux: each one is the sum of the ones 3 and 31
# before it.
let KEPT = 31
var NUMBERS = 0
var NEXT = 0

fn c_srand(seed) {
  if NUMBERS == 0 {
    NUMBERS = core.alloc(4 * KEPT)
  }
  if seed == 0 {
    seed = 1
  }
  n = extend32(seed)
  store32(NUMBERS, n)
  for i in 1..<KEPT {
    n = 16807 * (n mod 127773) - 2836 * (n / 127773)
    if n < 0 {
      n += 2147483647
    }
    store32(NUMBERS + 4 * i, n)
  }
  NEXT = 3
  # The first ones are not random enough.
  repeat 310 {
    c_rand()
  }
}

fn c_rand() {
  if NUMBERS == 0 {
    c_srand(1)
  }
  i = NEXT
  j = i + 28
  if j >= KEPT {
    j -= KEPT
  }
  n = bit_and(load32(NUMBERS + 4 * i) + load32(NUMBERS + 4 * j), TWO_32 - 1)
  store32(NUMBERS + 4 * i, n)
  i += 1
  if i == KEPT {
    i = 0
  }
  NEXT = i
  return shift_right(n, 1)
}

fn c_random() {
  return c_rand()
}

fn c_srandom(seed) {
  c_srand(seed)
}

fn c_rand_r(place) {
  n = load32(place)
  n = bit_and(n * 1103515245 + 12345, TWO_32 - 1)
  r = bit_and(shift_right(n, 16), 2047)
  n = bit_and(n * 1103515245 + 12345, TWO_32 - 1)
  r = bit_xor(shift_left(r, 10), bit_and(shift_right(n, 16), 1023))
  n = bit_and(n * 1103515245 + 12345, TWO_32 - 1)
  r = bit_xor(shift_left(r, 10), bit_and(shift_right(n, 16), 1023))
  store32(place, n)
  return r
}

# The other generator, with 48 bits.
let TWO_48 = 281474976710656
var STATE = 0

fn step() {
  STATE = bit_and(STATE * 25214903917 + 11, TWO_48 - 1)
  return STATE
}

fn c_srand48(seed) {
  STATE = shift_left(bit_and(seed, TWO_32 - 1), 16) + 13070
}

fn c_lrand48() {
  return shift_right(step(), 17)
}

fn c_drand48() {
  return bits(to_float(step()) / TWO_48)
}
