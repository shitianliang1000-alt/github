# raw
# What gcc's functions __builtin_clz and so on do.

fn c___clz(x) {
  return leading_zeros(x) - 32
}

fn c___clzl(x) {
  return leading_zeros(x)
}

fn c___clzll(x) {
  return leading_zeros(x)
}

fn c___ctz(x) {
  return 63 - leading_zeros(bit_and(x, 0 - x))
}

fn c___ctzl(x) {
  return 63 - leading_zeros(bit_and(x, 0 - x))
}

fn c___ctzll(x) {
  return 63 - leading_zeros(bit_and(x, 0 - x))
}

# How many bits after the first one are the same.
fn c___clrsb(x) {
  return c___clrsbl(x) - 32
}

fn c___clrsbl(x) {
  if x < 0 {
    x = -1 - x
  }
  if x == 0 {
    return 63
  }
  return leading_zeros(x) - 1
}

fn c___clrsbll(x) {
  return c___clrsbl(x)
}

fn c___popcount(x) {
  return c___popcountl(x)
}

fn c___popcountl(x) {
  # Adds up pairs of bits, then pairs of those, and so on.
  x = x - bit_and(shift_right_u(x, 1), 0x5555555555555555)
  x = bit_and(x, 0x3333333333333333) + bit_and(shift_right_u(x, 2), 0x3333333333333333)
  x = bit_and(x + shift_right_u(x, 4), 0x0F0F0F0F0F0F0F0F)
  return shift_right_u(x * 0x0101010101010101, 56)
}

fn c___popcountll(x) {
  return c___popcountl(x)
}

fn c___parity(x) {
  return bit_and(c___popcountl(x), 1)
}

fn c___parityl(x) {
  return bit_and(c___popcountl(x), 1)
}

fn c___parityll(x) {
  return bit_and(c___popcountl(x), 1)
}

fn c___bswap16(x) {
  return shift_left(bit_and(x, 255), 8) + shift_right(x, 8)
}

fn c___bswap32(x) {
  return shift_right_u(c___bswap64(x), 32)
}

fn c___bswap64(x) {
  x = bit_or(shift_left(bit_and(x, 0x00FF00FF00FF00FF), 8), bit_and(shift_right_u(x, 8), 0x00FF00FF00FF00FF))
  x = bit_or(shift_left(bit_and(x, 0x0000FFFF0000FFFF), 16), bit_and(shift_right_u(x, 16), 0x0000FFFF0000FFFF))
  return bit_or(shift_left(x, 32), shift_right_u(x, 32))
}

# a + b, a - b or a * b (operation 0, 1 or 2), and whether the result does
# not fit. More bits of `operation` tell the kinds of numbers: 4 and 8 that
# a and b have a sign, 16 that the result has one, and its size in bytes
# times 32. The result goes to `into`, if that is not 0.
fn c___overflow(operation, a, b, into) {
  what = bit_and(operation, 3)
  a_high = 0
  if bit_and(operation, 4) != 0 {
    a_high = shift_right(a, 63)
  }
  b_high = 0
  if bit_and(operation, 8) != 0 {
    b_high = shift_right(b, 63)
  }
  # The result with 128 bits.
  if what == 0 {
    low = a + b
    high = a_high + b_high + below(low, a)
  } else if what == 1 {
    low = a - b
    high = a_high - b_high - below(a, b)
  } else {
    low = a * b
    high = high_part(a, b) + a_high * b + a * b_high
  }
  size = shift_right(operation, 5)
  if size == 1 {
    n = extend8(low)
  } else if size == 2 {
    n = extend16(low)
  } else if size == 4 {
    n = extend32(low)
  } else {
    n = low
  }
  n_high = shift_right(n, 63)
  if bit_and(operation, 16) == 0 {
    n_high = 0
    if size < 8 {
      n = bit_and(low, shift_left(1, 8 * size) - 1)
    }
  }
  if into != 0 {
    if size == 1 {
      store8(into, n)
    } else if size == 2 {
      store16(into, n)
    } else if size == 4 {
      store32(into, n)
    } else {
      store(into, n)
    }
  }
  return n != low or n_high != high
}

# The upper 64 bits of the product of two numbers without a sign.
fn high_part(a, b) {
  a1 = shift_right_u(a, 32)
  a0 = bit_and(a, 4294967295)
  b1 = shift_right_u(b, 32)
  b0 = bit_and(b, 4294967295)
  middle = a1 * b0 + shift_right_u(a0 * b0, 32)
  other = a0 * b1 + bit_and(middle, 4294967295)
  return a1 * b1 + shift_right_u(middle, 32) + shift_right_u(other, 32)
}
