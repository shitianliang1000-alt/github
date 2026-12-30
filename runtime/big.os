# raw
# Whole numbers too large for a small one (2n + 1 in 64 bits).
#
# A big number: +0 its kind (6), +4 how many 32-bit digits it has, +8 1 if
# it is below zero, +16 the digits, lowest first, 4 bytes each. The highest
# digit is not 0, and a number that fits in a small one is a small one, so
# the two are never equal.
#
# The functions below the line "digits" work on the digits only: where they
# start and how many there are. What they need while they work is taken from
# the free memory and given back at the end.

import "core"

let T_BIG = 6
let MIN_SMALL = -4611686018427387904
let MASK = 4294967295
# From so many digits on, a product is put together from three smaller ones,
# and a division from smaller divisions.
let MANY = 40
let MANY_DIVIDING = 60
# Text is made from so many groups of nine digits at a time.
let GROUPS = 32

# The remainder of the last divide (an Osumium value).
var REM = 1
# Room for two small numbers written as big ones.
var ROOM = 0

fn ready() {
  ROOM = core.alloc(48)
}

fn new(n, neg) {
  b = core.alloc_plain(16 + 4 * n)
  store32(b, T_BIG)
  store32(b + 4, n)
  store32(b + 8, neg)
  return b
}

fn size(b) {
  return load32(b + 4)
}

fn neg_of(b) {
  return load32(b + 8)
}

fn digit(b, i) {
  return load32(b + 16 + 4 * i)
}

# Any 64-bit number as a big one.
fn from_i64(x) {
  b = new(2, 0)
  put(b, x)
  return b
}

fn put(b, x) {
  neg = 0
  if x < 0 {
    neg = 1
    x = 0 - x
  }
  hi = shift_right_u(x, 32)
  store32(b + 4, (x != 0) + (hi != 0))
  store32(b + 8, neg)
  store32(b + 16, x)
  store32(b + 20, hi)
}

# A number as a big one: a small one is written into the room, the first
# (0) or the second (1).
fn to_big(v, which) {
  if bit_and(v, 1) == 0 {
    return v
  }
  b = ROOM + 24 * which
  put(b, shift_right(v, 1))
  return b
}

# Whether a big number fits in a plain machine number, and that number.
fn fits(b) {
  n = size(b)
  if n < 2 {
    return true
  }
  if n > 2 {
    return false
  }
  hi = digit(b, 1)
  return hi < 2147483648 or (hi == 2147483648 and digit(b, 0) == 0 and neg_of(b) == 1)
}

fn plain(b) {
  m = digit(b, 0)
  if size(b) > 1 {
    m += shift_left(digit(b, 1), 32)
  }
  if neg_of(b) == 1 {
    return 0 - m
  }
  return m
}

# The Osumium value of b, which may have zeros at the top: a small number if it
# fits.
fn finish(b) {
  n = used(b + 16, size(b))
  store32(b + 4, n)
  if n == 0 {
    return 1
  }
  if n <= 2 {
    lo = digit(b, 0)
    hi = 0
    if n == 2 {
      hi = digit(b, 1)
    }
    if hi < 1073741824 {
      m = shift_left(hi, 32) + lo
      if neg_of(b) == 1 {
        m = 0 - m
      }
      return core.small(m)
    }
    if hi == 1073741824 and lo == 0 and neg_of(b) == 1 {
      return core.small(MIN_SMALL)
    }
  }
  return b
}

fn add(x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  return add_signed(a, b, neg_of(b))
}

fn sub(x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  return add_signed(a, b, 1 - neg_of(b))
}

# a + b, where b has this sign.
fn add_signed(a, b, neg) {
  if size(a) < size(b) {
    return add_longer(b, neg, a, neg_of(a))
  }
  return add_longer(a, neg_of(a), b, neg)
}

# a + b, where a has at least as many digits as b.
fn add_longer(a, a_neg, b, b_neg) {
  na = size(a)
  nb = size(b)
  if a_neg == b_neg {
    r = new(na + 1, a_neg)
    store32(r + 16 + 4 * na, add_digits(r + 16, a + 16, na, b + 16, nb))
    return finish(r)
  }
  c = order(a + 16, na, b + 16, nb)
  if c == 0 {
    return 1
  }
  if c > 0 {
    r = new(na, a_neg)
    sub_digits(r + 16, a + 16, na, b + 16, nb)
  } else {
    r = new(nb, b_neg)
    sub_digits(r + 16, b + 16, nb, a + 16, na)
  }
  return finish(r)
}

fn negate(x) {
  a = to_big(x, 0)
  n = size(a)
  r = new(n, 1 - neg_of(a))
  mem_copy(r + 16, a + 16, 4 * n)
  return finish(r)
}

fn mul(x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  na = size(a)
  nb = size(b)
  r = new(na + nb, bit_xor(neg_of(a), neg_of(b)))
  if na < nb {
    mul_digits(r + 16, b + 16, nb, a + 16, na)
  } else {
    mul_digits(r + 16, a + 16, na, b + 16, nb)
  }
  return finish(r)
}

# -1, 0 or 1.
fn compare(x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  if neg_of(a) != neg_of(b) {
    if neg_of(a) == 1 {
      return -1
    }
    return 1
  }
  if neg_of(a) == 1 {
    return order(b + 16, size(b), a + 16, size(a))
  }
  return order(a + 16, size(a), b + 16, size(b))
}

# The sign of a big number: -1 or 1.
fn sign(x) {
  if neg_of(x) == 1 {
    return -1
  }
  return 1
}

# x / y rounded towards zero; REM gets the remainder, which has the sign of
# x. y is not zero.
fn divide(x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  na = size(a)
  nb = size(b)
  if order(a + 16, na, b + 16, nb) < 0 {
    REM = x
    return 1
  }
  q = new(na - nb + 1, bit_xor(neg_of(a), neg_of(b)))
  r = new(nb, neg_of(a))
  div_digits(q + 16, r + 16, a + 16, na, b + 16, nb)
  REM = finish(r)
  return finish(q)
}

# x * 2^k.
# What `bitwise` does with two bits.
let AND = 0
let OR = 1
let XOR = 2

# Two whole numbers, bit by bit. Before the first bit of a negative one there
# are ones without end, as if the processor could write it.
fn bitwise(op, x, y) {
  a = to_big(x, 0)
  b = to_big(y, 1)
  n = size(a)
  m = size(b)
  if n < m {
    a = b
    b = to_big(x, 0)
    n = m
    m = size(b)
  }
  if neg_of(a) + neg_of(b) == 0 {
    if op == AND {
      r = new(m, 0)
      for i in 0..<m {
        store32(r + 16 + 4 * i, bit_and(digit(a, i), digit(b, i)))
      }
      return finish(r)
    }
    r = new(n, 0)
    mem_copy(r + 16, a + 16, 4 * n)
    for i in 0..<m {
      p = digit(a, i)
      if op == OR {
        p = bit_or(p, digit(b, i))
      } else {
        p = bit_xor(p, digit(b, i))
      }
      store32(r + 16 + 4 * i, p)
    }
    return finish(r)
  }
  # With one digit more for the sign.
  n += 1
  v = core.alloc_plain(4 * n)
  w = core.alloc_plain(4 * n)
  to_twos(v, a, n)
  to_twos(w, b, n)
  r = new(n, 0)
  for i in 0..<n {
    p = load32(v + 4 * i)
    q = load32(w + 4 * i)
    if op == AND {
      p = bit_and(p, q)
    } else if op == OR {
      p = bit_or(p, q)
    } else {
      p = bit_xor(p, q)
    }
    store32(r + 16 + 4 * i, p)
  }
  if digit(r, n - 1) >= 2147483648 {
    store32(r + 8, 1)
    turn(r + 16, n)
  }
  return finish(r)
}

# The n lowest digits of a number, a negative one the way the processor
# writes it.
fn to_twos(p, v, n) {
  k = size(v)
  mem_copy(p, v + 16, 4 * k)
  mem_fill(p + 4 * k, 0, 4 * (n - k))
  if neg_of(v) == 1 {
    turn(p, n)
  }
}

fn turn(p, n) {
  more = 1
  for i in 0..<n {
    x = bit_xor(load32(p + 4 * i), MASK) + more
    store32(p + 4 * i, x)
    more = shift_right(x, 32)
  }
}

fn shift_up(x, k) {
  a = to_big(x, 0)
  n = size(a)
  skip = k / 32
  r = new(n + skip + 1, neg_of(a))
  mem_fill(r + 16, 0, 4 * skip)
  p = r + 16 + 4 * skip
  store32(p + 4 * n, up_bits(p, a + 16, n, k mod 32))
  return finish(r)
}

# x / 2^k, rounded down.
fn shift_down(x, k) {
  a = to_big(x, 0)
  n = size(a)
  skip = k / 32
  if skip >= n {
    if neg_of(a) == 1 {
      return -1
    }
    return 1
  }
  r = new(n - skip, neg_of(a))
  down_bits(r + 16, a + 16 + 4 * skip, n - skip, k mod 32)
  lost = bit_and(digit(a, skip), shift_left(1, k mod 32) - 1)
  i = 0
  while i < skip and lost == 0 {
    lost = digit(a, i)
    i += 1
  }
  r = finish(r)
  if lost != 0 and neg_of(a) == 1 {
    return core.op_sub(r, 3)
  }
  return r
}

# Adds the decimal digits of a big number to a text being built.
fn decimal(sb, x) {
  n = size(x)
  if neg_of(x) == 1 {
    core.sb_char(sb, 45)
  }
  # The powers 10^(9 * GROUPS * 2^k), the last one more than half as long as
  # x: where each is and how many digits it has.
  start = core.here()
  powers = core.alloc(16 * 32)
  k = -1
  groups = n + n / 14 + 1
  if groups > GROUPS {
    k = 0
    groups = 2 * GROUPS
    size_k = first_power(powers)
    while n > 2 * size_k - 2 {
      size_k = next_power(powers + 16 * k)
      k += 1
      groups = 2 * groups
    }
  }
  w = core.alloc_plain(4 * n)
  mem_copy(w, x + 16, 4 * n)
  out = core.alloc_plain(36 * groups)
  put_decimal(out, w, n, k, powers, groups)
  end = out + 36 * groups
  while load32(out) == 48 {
    out += 4
  }
  # The text may need more room, which stays: it cannot be on top of what is
  # given back.
  count = shift_right(end - out, 2)
  if core.sb_has_room(sb, count) {
    core.sb_chars(sb, out, count)
    core.give_back(start)
  } else {
    core.sb_chars(sb, out, count)
  }
}

# The whole number that n characters from 0 to 9 at p stand for.
fn from_decimal(p, n) {
  while n > 0 and load32(p) == 48 {
    p += 4
    n -= 1
  }
  if n <= 18 {
    v = 0
    end = p + 4 * n
    while p < end {
      v = 10 * v + load32(p) - 48
      p += 4
    }
    return core.small(v)
  }
  # Nine digits have less than 30 bits.
  r = new(n / 9 + 1, 0)
  start = core.here()
  k = -1
  powers = core.alloc(16 * 32)
  if n > 9 * GROUPS {
    first_power(powers)
    k = 0
    while n > shift_left(9 * GROUPS, k + 1) {
      next_power(powers + 16 * k)
      k += 1
    }
  }
  m = get_decimal(r + 16, p, n, k, powers)
  mem_fill(r + 16 + 4 * m, 0, 4 * (size(r) - m))
  core.give_back(start)
  return finish(r)
}

# ---------------------------------------------------------------- digits

# How many digits there are, leaving out zeros at the top.
fn used(p, n) {
  while n > 0 and load32(p + 4 * n - 4) == 0 {
    n -= 1
  }
  return n
}

# -1, 0 or 1: a compared with b. Neither has zeros at the top.
fn order(a, na, b, nb) {
  if na != nb {
    if na < nb {
      return -1
    }
    return 1
  }
  return order_same(a, b, na)
}

# The same for as many digits each.
fn order_same(a, b, n) {
  i = 4 * n - 4
  while i >= 0 {
    x = load32(a + i)
    y = load32(b + i)
    if x != y {
      if x < y {
        return -1
      }
      return 1
    }
    i -= 4
  }
  return 0
}

# r = a + b, for na >= nb; r has na digits. Returns what is left to carry.
fn add_digits(r, a, na, b, nb) {
  t = 0
  i = 0
  while i < 4 * nb {
    t += load32(a + i) + load32(b + i)
    store32(r + i, t)
    t = shift_right_u(t, 32)
    i += 4
  }
  while i < 4 * na {
    t += load32(a + i)
    store32(r + i, t)
    t = shift_right_u(t, 32)
    i += 4
  }
  return t
}

# r = a - b, for na >= nb. Returns 1 when b is more than a (then r is that
# much below 2^(32 * na)).
fn sub_digits(r, a, na, b, nb) {
  t = 0
  i = 0
  while i < 4 * nb {
    t += load32(a + i) - load32(b + i)
    store32(r + i, t)
    t = shift_right(t, 32)
    i += 4
  }
  while i < 4 * na {
    t += load32(a + i)
    store32(r + i, t)
    t = shift_right(t, 32)
    i += 4
  }
  return 0 - t
}

# r = a * 2^k for k from 0 to 31. Returns the bits that go out at the top.
fn up_bits(r, a, n, k) {
  t = 0
  i = 0
  while i < 4 * n {
    t += shift_left(load32(a + i), k)
    store32(r + i, t)
    t = shift_right_u(t, 32)
    i += 4
  }
  return t
}

# r = a / 2^k for k from 0 to 31, leaving out the bits that go out below.
fn down_bits(r, a, n, k) {
  t = 0
  i = 4 * n - 4
  while i >= 0 {
    t = shift_left(t, 32) + load32(a + i)
    store32(r + i, shift_right_u(t, k))
    t = bit_and(t, MASK)
    i -= 4
  }
}

# r += a * m, for a number m of one digit. Returns what is left to carry.
fn add_row(r, a, n, m) {
  end = a + 4 * n
  t = 0
  while a < end {
    t = load32(a) * m + load32(r) + shift_right_u(t, 32)
    store32(r, t)
    a += 4
    r += 4
  }
  return shift_right_u(t, 32)
}

# r = a * b, with na + nb digits. a has at least as many digits as b.
fn mul_digits(r, a, na, b, nb) {
  if nb < MANY {
    if a == b and na == nb {
      square(r, a, na)
      return 0
    }
    mem_fill(r, 0, 4 * (na + nb))
    i = 0
    while i < 4 * nb {
      store32(r + i + 4 * na, add_row(r + i, a, na, load32(b + i)))
      i += 4
    }
    return 0
  }
  start = core.here()
  if na == nb {
    mul_same(r, a, b, na, core.alloc_plain(20 * na + 1024))
    core.give_back(start)
    return 0
  }
  # Pieces of a, each as long as b.
  mem_fill(r, 0, 4 * (na + nb))
  room = core.alloc_plain(20 * nb + 1024)
  piece = core.alloc_plain(8 * nb)
  i = 0
  while i < na {
    k = core.least(nb, na - i)
    if k == nb {
      mul_same(piece, a + 4 * i, b, nb, room)
    } else {
      mul_digits(piece, b, nb, a + 4 * i, k)
    }
    add_digits(r + 4 * i, r + 4 * i, nb + k, piece, nb + k)
    i += k
  }
  core.give_back(start)
}

# r = a * a
fn square(r, a, n) {
  # The products of two different digits, then those twice and the squares.
  mem_fill(r, 0, 8 * n)
  i = 0
  while i < n - 1 {
    place = r + 8 * i + 4
    rest = n - 1 - i
    store32(place + 4 * rest, add_row(place, a + 4 * i + 4, rest, load32(a + 4 * i)))
    i += 1
  }
  t = 0
  i = 0
  while i < n {
    d = load32(a + 4 * i)
    d = d * d
    t += 2 * load32(r + 8 * i) + bit_and(d, MASK)
    store32(r + 8 * i, t)
    t = shift_right_u(t, 32) + 2 * load32(r + 8 * i + 4) + shift_right_u(d, 32)
    store32(r + 8 * i + 4, t)
    t = shift_right_u(t, 32)
    i += 1
  }
}

# r = a * b, for n digits each; `room` is for 5n + 256 digits.
#
# With a = a1 * B + a0 and b = b1 * B + b0, the middle of the product is
# a0 * b1 + a1 * b0 = a0 * b0 + a1 * b1 - (a0 - a1) * (b0 - b1).
fn mul_same(r, a, b, n, room) {
  if n < MANY {
    mul_digits(r, a, n, b, n)
    return 0
  }
  half = shift_right(n + 1, 1)
  rest = n - half
  high = 4 * half
  mul_same(r, a, b, half, room)
  mul_same(r + 2 * high, a + high, b + high, rest, room)
  da = room
  sign = difference(da, a, half, a + high, rest)
  db = da
  if a == b {
    sign = 0
  } else {
    db = da + high
    sign = bit_xor(sign, difference(db, b, half, b + high, rest))
  }
  product = da + 2 * high
  mul_same(product, da, db, half, product + 2 * high)
  middle = product + 2 * high
  top = add_digits(middle, r, 2 * half, r + 2 * high, 2 * rest)
  if sign == 0 {
    top -= sub_digits(middle, middle, 2 * half, product, 2 * half)
  } else {
    top += add_digits(middle, middle, 2 * half, product, 2 * half)
  }
  store32(middle + 2 * high, top)
  add_digits(r + high, r + high, 2 * n - half, middle, 2 * half + 1)
}

# r = |a - b|, for na >= nb. Returns 1 when b is more than a.
fn difference(r, a, na, b, nb) {
  if order(a, used(a, na), b, used(b, nb)) >= 0 {
    sub_digits(r, a, na, b, nb)
    return 0
  }
  sub_digits(r, b, nb, a, nb)
  mem_fill(r + 4 * nb, 0, 4 * (na - nb))
  return 1
}

# q = a / b and r = the remainder: q has na - nb + 1 digits and r has nb.
# The highest digit of b is not 0, and a is not less than b.
fn div_digits(q, r, a, na, b, nb) {
  if nb == 1 {
    d = load32(b)
    rem = 0
    i = 4 * na - 4
    while i >= 0 {
      t = shift_left(rem, 32) + load32(a + i)
      x = divide_u(t, d)
      store32(q + i, x)
      rem = t - x * d
      i -= 4
    }
    store32(r, rem)
    return 0
  }
  # Both are multiplied by 2^k, so that the highest bit of b is 1.
  start = core.here()
  k = leading_zeros(load32(b + 4 * nb - 4)) - 32
  d = core.alloc_plain(4 * nb)
  up_bits(d, b, nb, k)
  nq = na - nb + 1
  if nb < MANY_DIVIDING or nq < MANY_DIVIDING {
    u = core.alloc_plain(4 * na + 4)
    store32(u + 4 * na, up_bits(u, a, na, k))
    div_rows(q, u, na + 1, d, nb)
  } else {
    # As many digits at a time as b has.
    times = (nq + nb - 1) / nb
    nu = nb * (times + 1)
    u = core.alloc_plain(4 * nu)
    mem_fill(u, 0, 4 * nu)
    store32(u + 4 * na, up_bits(u, a, na, k))
    parts = core.alloc_plain(4 * nb * times)
    room = core.alloc_plain(4 * nb)
    i = nb * (times - 1)
    while i >= 0 {
      div_same(parts + 4 * i, u + 4 * i, d, nb, room)
      i -= nb
    }
    mem_copy(q, parts, 4 * nq)
  }
  down_bits(r, u, nb, k)
  core.give_back(start)
}

# Divides the nu digits at u by the n digits at d, whose highest bit is 1
# (n is 2 or more). q gets nu - n digits, and the remainder is then in the
# first n digits of u. Returns the digit of the quotient above those: 0 or 1.
fn div_rows(q, u, nu, d, n) {
  d1 = load32(d + 4 * n - 4)
  d2 = load32(d + 4 * n - 8)
  i = 4 * (nu - n)
  above = 0
  if order_same(u + i, d, n) >= 0 {
    above = 1
    sub_digits(u + i, u + i, n, d, n)
  }
  i -= 4
  while i >= 0 {
    p = u + i + 4 * n
    high = load32(p)
    t = shift_left(high, 32) + load32(p - 4)
    # A guess from the first digits, which is at most 2 too large; the next
    # digit nearly always says when.
    if high >= d1 {
      x = MASK
    } else {
      x = divide_u(t, d1)
    }
    rem = t - x * d1
    while rem <= MASK and below(shift_left(rem, 32) + load32(p - 8), x * d2) {
      x -= 1
      rem += d1
    }
    if sub_row(u + i, d, n, x) != 0 {
      x -= 1
      store32(p, load32(p) + add_digits(u + i, u + i, n, d, n))
    }
    store32(q + i, x)
    i -= 4
  }
  return above
}

# u -= d * x, where u has a digit more than d. Returns whether that went
# below 0.
fn sub_row(u, d, n, x) {
  end = d + 4 * n
  carry = 0
  t = 0
  while d < end {
    carry += load32(d) * x
    t += load32(u) - bit_and(carry, MASK)
    store32(u, t)
    t = shift_right(t, 32)
    carry = shift_right_u(carry, 32)
    d += 4
    u += 4
  }
  t += load32(u) - carry
  store32(u, t)
  return t < 0
}

# The same for u with 2n digits: q gets n digits. First the upper half of
# the quotient from the upper halves of the numbers, then the lower half.
# `room` is for n digits.
fn div_same(q, u, d, n, room) {
  if n < MANY_DIVIDING {
    return div_rows(q, u, 2 * n, d, n)
  }
  lo = shift_right(n, 1)
  hi = n - lo
  above = div_same(q + 4 * lo, u + 8 * lo, d + 4 * lo, hi, room)
  mul_digits(room, q + 4 * lo, hi, d, lo)
  low = sub_digits(u + 4 * lo, u + 4 * lo, n, room, n)
  if above != 0 {
    low += sub_digits(u + 4 * n, u + 4 * n, lo, d, lo)
  }
  while low != 0 {
    above -= less_one(q + 4 * lo, hi)
    low -= add_digits(u + 4 * lo, u + 4 * lo, n, d, n)
  }
  over = div_same(q, u + 4 * hi, d + 4 * hi, lo, room)
  mul_digits(room, d, hi, q, lo)
  low = sub_digits(u, u, n, room, n)
  if over != 0 {
    low += sub_digits(u + 4 * lo, u + 4 * lo, hi, d, hi)
  }
  while low != 0 {
    less_one(q, lo)
    low -= add_digits(u, u, n, d, n)
  }
  return above
}

# p -= 1; returns 1 when p was 0.
fn less_one(p, n) {
  end = p + 4 * n
  while p < end {
    x = load32(p)
    store32(p, x - 1)
    if x != 0 {
      return 0
    }
    p += 4
  }
  return 1
}

# ---------------------------------------------------------------- decimal digits

# The first of the powers of ten, 10^(9 * GROUPS), and the next after the
# one at `place`: its square. Both return how many digits it has.
fn first_power(place) {
  p = core.alloc_plain(4 * GROUPS)
  store32(p, 1)
  n = 1
  repeat GROUPS {
    n = times_plus(p, n, 0)
  }
  store(place, p)
  store(place + 8, n)
  return n
}

fn next_power(place) {
  p = load(place)
  n = load(place + 8)
  r = core.alloc_plain(8 * n)
  mul_digits(r, p, n, p, n)
  store(place + 16, r)
  store(place + 24, used(r, 2 * n))
  return load(place + 24)
}

# p = p * 10^9 + x. Returns how many digits it has now.
fn times_plus(p, n, x) {
  i = 0
  while i < 4 * n {
    x += load32(p + i) * 1000000000
    store32(p + i, x)
    x = shift_right_u(x, 32)
    i += 4
  }
  if x != 0 {
    store32(p + i, x)
    return n + 1
  }
  return n
}

# Writes w, which is lost, as so many groups of nine characters: in two
# halves, with the remainder and the quotient by the power number k.
fn put_decimal(out, w, n, k, powers, groups) {
  n = used(w, n)
  if k < 0 {
    put_groups(out, w, n, groups)
    return 0
  }
  p = load(powers + 16 * k)
  np = load(powers + 16 * k + 8)
  groups = shift_right(groups, 1)
  if order(w, n, p, np) < 0 {
    put_groups(out, w, 0, groups)
    put_decimal(out + 36 * groups, w, n, k - 1, powers, groups)
    return 0
  }
  start = core.here()
  q = core.alloc_plain(4 * (n - np + 1))
  r = core.alloc_plain(4 * np)
  div_digits(q, r, w, n, p, np)
  put_decimal(out, q, n - np + 1, k - 1, powers, groups)
  put_decimal(out + 36 * groups, r, np, k - 1, powers, groups)
  core.give_back(start)
}

fn put_groups(out, w, n, groups) {
  p = out + 36 * groups
  while p > out {
    rem = 0
    i = 4 * n - 4
    while i >= 0 {
      t = shift_left(rem, 32) + load32(w + i)
      x = t / 1000000000
      store32(w + i, x)
      rem = t - x * 1000000000
      i -= 4
    }
    if n > 0 and load32(w + 4 * n - 4) == 0 {
      n -= 1
    }
    repeat 9 {
      p -= 4
      x = rem / 10
      store32(p, 48 + rem - 10 * x)
      rem = x
    }
  }
}

# Puts the number that n characters from 0 to 9 stand for at r, and returns
# how many digits it has.
fn get_decimal(r, p, n, k, powers) {
  while k >= 0 and n <= shift_left(9 * GROUPS, k) {
    k -= 1
  }
  if k < 0 {
    # A first group of 1 to 9 characters, then groups of 9.
    m = 0
    left = (n - 1) mod 9 + 1
    end = p + 4 * n
    while p < end {
      x = 0
      repeat left {
        x = 10 * x + load32(p) - 48
        p += 4
      }
      m = times_plus(r, m, x)
      left = 9
    }
    return m
  }
  low = shift_left(9 * GROUPS, k)
  high = n - low
  start = core.here()
  a = core.alloc_plain(4 * (high / 9 + 1))
  na = get_decimal(a, p, high, k - 1, powers)
  b = core.alloc_plain(4 * (low / 9 + 1))
  nb = get_decimal(b, p + 4 * high, low, k - 1, powers)
  t = load(powers + 16 * k)
  nt = load(powers + 16 * k + 8)
  product = core.alloc_plain(4 * (na + nt + 1))
  if na < nt {
    mul_digits(product, t, nt, a, na)
  } else {
    mul_digits(product, a, na, t, nt)
  }
  add_digits(product, product, na + nt, b, nb)
  n = used(product, na + nt)
  mem_copy(r, product, 4 * n)
  core.give_back(start)
  return n
}
