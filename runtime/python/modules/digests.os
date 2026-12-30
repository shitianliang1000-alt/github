# raw
# Digests: short numbers that stand for long texts (SHA-512 and others).
# Their constants are the first bits after the point of roots of the first
# primes; they are worked out when they are needed.

import "../../core"
import "../../big"
import "../../math"
import "../arith"
import "../kinds"

# 80 numbers from cube roots and 16 from square roots, of 64 bits each.
var CUBES = 0
var SQUARES = 0

fn is_prime(n) {
  i = 2
  while i * i <= n {
    if n mod i == 0 {
      return false
    }
    i += 1
  }
  return n > 1
}

fn prepare() {
  if CUBES != 0 {
    return 0
  }
  cubes = core.alloc(640)
  SQUARES = core.alloc(128)
  p = 2
  for i in 0..<80 {
    while not is_prime(p) {
      p += 1
    }
    store(cubes + 8 * i, root(p, 3))
    if i < 16 {
      store(SQUARES + 8 * i, root(p, 2))
    }
    p += 1
  }
  CUBES = cubes
}

# The first 64 bits after the point of the square or cube root of p: from
# the number with a point, one step of Newton's brings all of them.
fn root(p, k) {
  n = arith.shift(core.small(p), 64 * k)
  x = square_root(to_float(p))
  if k == 3 {
    x = as_float(math.power(bits(to_float(p)), bits(to_float(1) / to_float(3))))
  }
  # x * 2^64, a little too large so that the division goes down to it.
  r = arith.shift(core.small(truncate(x * 1125899906842624) + 8), 14)
  for i in 0..<2 {
    # r = ((k - 1) r + n / r^(k - 1)) / k
    q = r
    if k == 3 {
      q = arith.mul(r, r)
    }
    sum = arith.add(arith.mul(r, core.small(k - 1)), arith.floor_divide(n, q))
    r = arith.floor_divide(sum, core.small(k))
  }
  while arith.compare(powered(r, k), n) > 0 {
    r = arith.sub(r, kinds.ONE)
  }
  while arith.compare(powered(arith.add(r, kinds.ONE), k), n) <= 0 {
    r = arith.add(r, kinds.ONE)
  }
  return low_64(r)
}

fn powered(r, k) {
  if k == 3 {
    return arith.mul(arith.mul(r, r), r)
  }
  return arith.mul(r, r)
}

# The lowest 64 bits of a number that is not below 0.
fn low_64(v) {
  if bit_and(v, 1) == 1 {
    return core.untag(v)
  }
  x = big.digit(v, 0)
  if big.size(v) > 1 {
    x = bit_or(x, shift_left(big.digit(v, 1), 32))
  }
  return x
}

fn load_64(p) {
  x = 0
  for i in 0..<8 {
    x = bit_or(shift_left(x, 8), load8(p + i))
  }
  return x
}

fn store_64(p, x) {
  for i in 0..<8 {
    store8(p + i, shift_right_u(x, 56 - 8 * i))
  }
}

# The bytes with what every digest has at the end: a bit, zeros, and how
# many bits there were, up to a whole number of blocks. Their number goes to
# FULL.
var FULL = 0

fn filled(p, n, block, size_of_count) {
  FULL = (n + 1 + size_of_count + block - 1) / block * block
  q = core.alloc(FULL)
  mem_copy(q, p, n)
  mem_fill(q + n, 0, FULL - n)
  store8(q + n, 128)
  store_64(q + FULL - 8, 8 * n)
  return q
}

# SHA-512 of n bytes at p: the address of 64 bytes.
fn sha512(p, n) {
  prepare()
  h = core.alloc(64)
  mem_copy(h, SQUARES, 64)
  return sha512_from(h, p, n)
}

fn sha512_from(h, p, n) {
  q = filled(p, n, 128, 16)
  w = core.alloc(640)
  at = 0
  while at < FULL {
    sha512_block(h, q + at, w)
    at += 128
  }
  for i in 0..<8 {
    store_64(h + 8 * i, load(h + 8 * i))
  }
  return h
}

# One block of 128 bytes at p; w is room for 640 bytes.
fn sha512_block(h, p, w) {
  for i in 0..<16 {
    store(w + 8 * i, load_64(p + 8 * i))
  }
  for i in 16..<80 {
    x = load(w + 8 * i - 120)
    y = load(w + 8 * i - 16)
    s = bit_xor(bit_xor(rotate_right(x, 1), rotate_right(x, 8)), shift_right_u(x, 7))
    t = bit_xor(bit_xor(rotate_right(y, 19), rotate_right(y, 61)), shift_right_u(y, 6))
    store(w + 8 * i, load(w + 8 * i - 128) + s + load(w + 8 * i - 56) + t)
  }
  a = load(h)
  b = load(h + 8)
  c = load(h + 16)
  d = load(h + 24)
  e = load(h + 32)
  f = load(h + 40)
  g = load(h + 48)
  z = load(h + 56)
  for i in 0..<80 {
    s = bit_xor(bit_xor(rotate_right(e, 14), rotate_right(e, 18)), rotate_right(e, 41))
    one = z + s + bit_xor(bit_and(e, f), bit_and(bit_xor(e, -1), g)) + load(CUBES + 8 * i) + load(w + 8 * i)
    s = bit_xor(bit_xor(rotate_right(a, 28), rotate_right(a, 34)), rotate_right(a, 39))
    two = s + bit_xor(bit_xor(bit_and(a, b), bit_and(a, c)), bit_and(b, c))
    z = g
    g = f
    f = e
    e = d + one
    d = c
    c = b
    b = a
    a = one + two
  }
  store(h, load(h) + a)
  store(h + 8, load(h + 8) + b)
  store(h + 16, load(h + 16) + c)
  store(h + 24, load(h + 24) + d)
  store(h + 32, load(h + 32) + e)
  store(h + 40, load(h + 40) + f)
  store(h + 48, load(h + 48) + g)
  store(h + 56, load(h + 56) + z)
}

# The bits of the square root of the prime number k, from 0.
fn root_bits(k) {
  return load(SQUARES + 8 * k)
}
