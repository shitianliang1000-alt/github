# raw
# Python's module random, with the same numbers for the same seed: the
# Mersenne Twister (M. Matsumoto and T. Nishimura) and the ways of random.py
# to make other distributions from it.
#
# What an object of the type Random has inside: +4 its type, +8 how many
# numbers of the block were used (625: there is no block yet), +16 the
# second number of the last pair that gauss has made (or None), +24 1 for
# numbers from the system, +32 the block: 624 numbers of 32 bits.

import "../../c/math" as cmath
import "../../core"
import "../../math"
import "../arith"
import "../../big"
import "../bytes"
import "../codecs"
import "../errors"
import "../functions"
import "../kinds"
import "../lists"
import "../loops"
import "../ops"
import "../show"
import "../texts"
import "../types"
import "digests"
import "math" as pymath

let MANY = 624
let FRESH = 625
let SIZE = 2528
let LOW_32 = 4294967295
let TWO_PI = 6.283185307179586

# The generator that the functions of the module use.
var ONE = 0

fn new(from_system) {
  s = core.alloc(SIZE)
  store32(s, kinds.THING)
  store32(s + 4, kinds.RANDOM_TYPE)
  store(s + 8, FRESH)
  store(s + 16, kinds.NONE)
  store(s + 24, from_system)
  return s
}

fn one() {
  if ONE == 0 {
    ONE = new(0)
  }
  return ONE
}

fn b_random(x) {
  o = types.instance(types.at(kinds.RANDOM_TYPE))
  s = new(0)
  store(o + 24, s)
  if x != kinds.MISSING {
    r_seed(s, x, kinds.MISSING)
  }
  return o
}

fn b_system_random(x) {
  o = types.instance(types.at(kinds.SYSTEM_RANDOM_TYPE))
  store(o + 24, new(1))
  return o
}

fn r_init(s, x) {
  r_seed(s, x, kinds.MISSING)
  return kinds.NONE
}

# ---------------------------------------------------------------- the generator

# n bytes that nobody can know before.
fn from_system(p, n) {
  while n > 0 {
    k = system(318, real(p), n, 0)
    if k <= 0 {
      errors.fail(kinds.NOT_IMPLEMENTED_ERROR, "the system gives no random numbers")
    }
    p += k
    n -= k
  }
}

fn start_with(s, x) {
  p = s + 32
  store32(p, x)
  for i in 1..<MANY {
    x = bit_and(1812433253 * bit_xor(x, shift_right(x, 30)) + i, LOW_32)
    store32(p + 4 * i, x)
  }
}

# From n numbers of 32 bits at `key`.
fn start_with_key(s, key, n) {
  start_with(s, 19650218)
  p = s + 32
  i = 1
  j = 0
  k = MANY
  if n > k {
    k = n
  }
  while k > 0 {
    x = load32(p + 4 * i - 4)
    x = bit_xor(load32(p + 4 * i), bit_and(bit_xor(x, shift_right(x, 30)) * 1664525, LOW_32))
    store32(p + 4 * i, x + load32(key + 4 * j) + j)
    i += 1
    j += 1
    if i >= MANY {
      store32(p, load32(p + 4 * MANY - 4))
      i = 1
    }
    if j >= n {
      j = 0
    }
    k -= 1
  }
  k = MANY - 1
  while k > 0 {
    x = load32(p + 4 * i - 4)
    x = bit_xor(load32(p + 4 * i), bit_and(bit_xor(x, shift_right(x, 30)) * 1566083941, LOW_32))
    store32(p + 4 * i, x - i)
    i += 1
    if i >= MANY {
      store32(p, load32(p + 4 * MANY - 4))
      i = 1
    }
    k -= 1
  }
  store32(p, 2147483648)
  store(s + 8, MANY)
}

fn twisted(high, low, other) {
  x = bit_or(bit_and(high, 2147483648), bit_and(low, 2147483647))
  return bit_xor(bit_xor(other, shift_right(x, 1)), bit_and(low, 1) * 2567483615)
}

fn next_block(s) {
  if load(s + 8) == FRESH {
    key = core.alloc(4 * MANY)
    from_system(key, 4 * MANY)
    start_with_key(s, key, MANY)
  }
  p = s + 32
  for i in 0..<227 {
    store32(p + 4 * i, twisted(load32(p + 4 * i), load32(p + 4 * i + 4), load32(p + 4 * i + 1588)))
  }
  for i in 227..<623 {
    store32(p + 4 * i, twisted(load32(p + 4 * i), load32(p + 4 * i + 4), load32(p + 4 * i - 908)))
  }
  store32(p + 2492, twisted(load32(p + 2492), load32(p), load32(p + 1584)))
  store(s + 8, 0)
}

# The next number of 32 bits.
fn next(s) {
  if load(s + 24) == 1 {
    from_system(s + 32, 4)
    return load32(s + 32)
  }
  i = load(s + 8)
  if i >= MANY {
    next_block(s)
    i = 0
  }
  store(s + 8, i + 1)
  x = load32(s + 32 + 4 * i)
  x = bit_xor(x, shift_right(x, 11))
  x = bit_xor(x, bit_and(shift_left(x, 7), 2636928640))
  x = bit_xor(x, bit_and(shift_left(x, 15), 4022730752))
  return bit_xor(x, shift_right(x, 18))
}

# A number from 0 to 1 (not 1 itself): its bits.
fn part(s) {
  a = shift_right(next(s), 5)
  b = shift_right(next(s), 6)
  return bits(to_float(a * 67108864 + b) / 9007199254740992)
}

fn r_random(s) {
  return core.pack(part(s))
}

# As many random bits, up to 62.
fn few_bits(s, k) {
  if k <= 32 {
    return shift_right(next(s), 32 - k)
  }
  low = next(s)
  return bit_or(low, shift_left(shift_right(next(s), 64 - k), 32))
}

fn many_bits(s, k) {
  if k == 0 {
    return kinds.ZERO
  }
  if k <= 61 {
    return core.small(few_bits(s, k))
  }
  n = (k + 31) / 32
  r = big.new(n, 0)
  for i in 0..<n {
    x = next(s)
    if k < 32 {
      x = shift_right(x, 32 - k)
    }
    store32(r + 16 + 4 * i, x)
    k -= 32
  }
  return big.finish(r)
}

fn r_getrandbits(s, k) {
  n = ops.plain(ops.index(k))
  if n < 0 {
    errors.value_error("number of bits must be non-negative")
  }
  return many_bits(s, n)
}

# A whole number from 0 to below n, a plain one.
fn pick_plain(s, n) {
  k = core.bits_of(n)
  r = few_bits(s, k)
  while r >= n {
    r = few_bits(s, k)
  }
  return r
}

# The same for a value.
fn pick(s, n) {
  if bit_and(n, 1) == 1 {
    return core.small(pick_plain(s, core.untag(n)))
  }
  k = arith.length(n)
  r = many_bits(s, k)
  while arith.compare(r, n) >= 0 {
    r = many_bits(s, k)
  }
  return r
}

# ---------------------------------------------------------------- the seed

fn r_seed(s, a, version) {
  if load(s + 24) == 1 {
    return kinds.NONE
  }
  store(s + 16, kinds.NONE)
  if a == kinds.MISSING or a == kinds.NONE {
    store(s + 8, FRESH)
    return kinds.NONE
  }
  x = types.inside(a)
  k = types.kind(x)
  n = arith.whole(x)
  if n == kinds.MISSING {
    if core.is_float(x) {
      n = arith.hash(x)
      # As a number without a sign.
      if n < 0 {
        n = arith.add(core.small(n), arith.shift(kinds.ONE, 64))
      } else {
        n = core.small(n)
      }
    } else if texts.is_text(x) or k == kinds.BYTES or k == kinds.BYTEARRAY {
      n = of_bytes(x)
    } else {
      errors.type_error("The only supported seed types are:\nNone, int, float, str, bytes, and bytearray.")
    }
  }
  n = arith.absolute(n)
  # Its digits of 32 bits.
  many = 1
  key = 0
  if bit_and(n, 1) == 1 {
    key = core.alloc(8)
    store(key, core.untag(n))
    if core.untag(n) > LOW_32 {
      many = 2
    }
  } else {
    many = big.size(n)
    key = core.alloc(4 * many)
    for i in 0..<many {
      store32(key + 4 * i, big.digit(n, i))
    }
  }
  start_with_key(s, key, many)
  return kinds.NONE
}

# The bytes, and their digest after them, as one number.
fn of_bytes(x) {
  p = 0
  n = 0
  if texts.is_text(x) {
    p = codecs.encode(texts.plain(x), codecs.UTF_8, codecs.STRICT)
    n = codecs.SIZE
  } else {
    p = load(x + 16)
    n = load32(x + 4)
  }
  d = digests.sha512(p, n)
  all = core.alloc(n + 68)
  mem_copy(all, p, n)
  mem_copy(all + n, d, 64)
  many = (n + 67) / 4
  r = big.new(many, 0)
  # The first byte is the highest.
  for i in 0..<many {
    y = 0
    for j in 0..<4 {
      at = n + 63 - 4 * i - j
      if at >= 0 {
        y = bit_or(y, shift_left(load8(all + at), 8 * j))
      }
    }
    store32(r + 16 + 4 * i, y)
  }
  return big.finish(r)
}

fn r_getstate(s) {
  if load(s + 24) == 1 {
    errors.fail(kinds.NOT_IMPLEMENTED_ERROR, "System entropy source does not have state.")
  }
  if load(s + 8) == FRESH {
    next_block(s)
  }
  t = errors.tuple(625)
  for i in 0..<MANY {
    store(t + 8 + 8 * i, core.small(load32(s + 32 + 4 * i)))
  }
  store(t + 8 + 8 * MANY, core.small(load(s + 8)))
  r = errors.tuple(3)
  store(r + 8, core.small(3))
  store(r + 16, t)
  store(r + 24, load(s + 16))
  return r
}

fn r_setstate(s, state) {
  x = types.inside(state)
  ok = types.kind(x) == kinds.TUPLE
  if ok {
    ok = load32(x + 4) == 3
  }
  if not ok {
    errors.value_error("state with version None passed to Random.setstate() of version 3")
  }
  t = types.inside(load(x + 16))
  if types.kind(t) != kinds.TUPLE {
    errors.type_error("state vector must be a tuple")
  }
  if load32(t + 4) != 625 {
    errors.value_error("state vector is the wrong size")
  }
  for i in 0..<MANY {
    store32(s + 32 + 4 * i, ops.plain(ops.index(load(t + 8 + 8 * i))))
  }
  i = ops.plain(ops.index(load(t + 8 + 8 * MANY)))
  if i < 0 or i > MANY {
    errors.value_error("invalid state")
  }
  store(s + 8, i)
  store(s + 16, load(x + 24))
  return kinds.NONE
}

# ---------------------------------------------------------------- whole numbers

fn fail_range(start, stop, step) {
  sb = core.sb_new()
  texts.add(sb, "empty range in randrange(")
  show.add_repr(sb, start)
  texts.add(sb, ", ")
  show.add_repr(sb, stop)
  if step != kinds.MISSING {
    texts.add(sb, ", ")
    show.add_repr(sb, step)
  }
  texts.add(sb, ")")
  errors.value_error(texts.done(sb))
}

fn r_randrange(s, start, stop, step) {
  a = ops.index(start)
  if stop == kinds.MISSING or stop == kinds.NONE {
    if step != kinds.MISSING {
      errors.type_error("Missing a non-None stop argument")
    }
    if arith.compare(a, kinds.ZERO) <= 0 {
      errors.value_error("empty range for randrange()")
    }
    return pick(s, a)
  }
  b = ops.index(stop)
  width = arith.sub(b, a)
  c = kinds.ONE
  if step != kinds.MISSING {
    c = ops.index(step)
  }
  if c == kinds.ONE {
    if arith.compare(width, kinds.ZERO) <= 0 {
      fail_range(start, stop, kinds.MISSING)
    }
    return arith.add(a, pick(s, width))
  }
  if c == kinds.ZERO {
    errors.value_error("zero step for randrange()")
  }
  n = 0
  if arith.compare(c, kinds.ZERO) > 0 {
    n = arith.floor_divide(arith.sub(arith.add(width, c), kinds.ONE), c)
  } else {
    n = arith.floor_divide(arith.add(arith.add(width, c), kinds.ONE), c)
  }
  if arith.compare(n, kinds.ZERO) <= 0 {
    fail_range(start, stop, step)
  }
  return arith.add(a, arith.mul(c, pick(s, n)))
}

fn r_randint(s, a, b) {
  # The usual case.
  if arith.both_small(a, b) {
    x = core.untag(a)
    width = core.untag(b) - x + 1
    if width > 0 and width < 2305843009213693952 {
      return core.small(x + pick_plain(s, width))
    }
  }
  return r_randrange(s, a, arith.add(ops.index(b), kinds.ONE), kinds.MISSING)
}

fn r_choice(s, items) {
  n = ops.length(items)
  if n == 0 {
    errors.fail(kinds.INDEX_ERROR, "Cannot choose from an empty sequence")
  }
  return ops.item(items, core.small(pick_plain(s, n)))
}

fn r_shuffle(s, x) {
  n = ops.length(x)
  if types.kind(x) == kinds.LIST {
    p = load(x + 16)
    i = n - 1
    while i > 0 {
      j = pick_plain(s, i + 1)
      y = load(p + 8 * i)
      store(p + 8 * i, load(p + 8 * j))
      store(p + 8 * j, y)
      i -= 1
    }
    return kinds.NONE
  }
  i = n - 1
  while i > 0 {
    j = pick_plain(s, i + 1)
    y = ops.item(x, core.small(i))
    z = ops.item(x, core.small(j))
    ops.set_item(x, core.small(i), z)
    ops.set_item(x, core.small(j), y)
    i -= 1
  }
  return kinds.NONE
}

fn is_sequence(v) {
  x = types.inside(v)
  k = types.kind(x)
  if bit_and(k, 31) == kinds.TEXT or k == kinds.LIST or k == kinds.TUPLE or k == kinds.RANGE or k == kinds.BYTES or k == kinds.BYTEARRAY or k == kinds.MEMORYVIEW {
    return true
  }
  return bit_and(load32(types.of(v) + 4), types.LIKE_LIST) != 0
}

# The first place in the list of sums whose number is larger than x.
fn place_in(sums, x, high) {
  low = 0
  while low < high {
    middle = (low + high) / 2
    if ops.truth(ops.lt(x, load(load(sums + 16) + 8 * middle))) {
      high = middle
    } else {
      low = middle + 1
    }
  }
  return low
}

fn sums_of(v) {
  l = lists.new(8)
  it = loops.iter(v)
  all = kinds.MISSING
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return l
    }
    if all == kinds.MISSING {
      all = x
    } else {
      all = ops.add(all, x)
    }
    core.lpush(l, all)
  }
}

fn r_sample(s, population, k, counts) {
  if not is_sequence(population) {
    errors.type_error("Population must be a sequence.  For dicts or sets, use sorted(d).")
  }
  n = ops.length(population)
  if counts != kinds.MISSING and counts != kinds.NONE {
    sums = sums_of(counts)
    many = load32(sums + 4)
    if many != n {
      errors.value_error("The number of counts does not match the population")
    }
    all = kinds.ZERO
    if many > 0 {
      all = load(load(sums + 16) + 8 * many - 8)
    }
    if not arith.is_whole(all) {
      errors.type_error("Counts must be integers")
    }
    if arith.compare(all, kinds.ZERO) < 0 {
      errors.value_error("Counts must be non-negative")
    }
    store32(sums + 4, many - 1)
    chosen = r_sample(s, loops.range(kinds.ZERO, all, kinds.ONE), k, kinds.MISSING)
    l = lists.new(load32(chosen + 4))
    for i in 0..<load32(chosen + 4) {
      at = place_in(sums, load(load(chosen + 16) + 8 * i), many - 1)
      core.lpush(l, ops.item(population, core.small(at)))
    }
    return l
  }
  if k == kinds.MISSING {
    errors.type_error("Random.sample() missing 1 required positional argument: 'k'")
  }
  many = ops.index(k)
  if arith.compare(many, kinds.ZERO) < 0 or arith.compare(many, core.small(n)) > 0 {
    errors.value_error("Sample larger than population or is negative")
  }
  many = core.untag(many)
  l = lists.new(many)
  # With few items a list of those that are left; otherwise a set of those
  # that were taken would be smaller.
  size = 21
  if many > 5 {
    x = 1
    while x < 3 * many {
      x = 4 * x
    }
    size += x
  }
  if n <= size {
    pool = core.alloc(8 * n + 8)
    from = lists.to_list(population)
    mem_copy(pool, load(from + 16), 8 * n)
    for i in 0..<many {
      j = pick_plain(s, n - i)
      core.lpush(l, load(pool + 8 * j))
      store(pool + 8 * j, load(pool + 8 * (n - i - 1)))
    }
    return l
  }
  # A table of the taken ones, plus 1.
  slots = 8
  while slots < 4 * many {
    slots = 2 * slots
  }
  taken = core.alloc(8 * slots)
  mem_fill(taken, 0, 8 * slots)
  for i in 0..<many {
    j = 0
    again = true
    while again {
      j = pick_plain(s, n)
      at = bit_and(j * 40503, slots - 1)
      again = false
      while load(taken + 8 * at) != 0 and not again {
        if load(taken + 8 * at) == j + 1 {
          again = true
        } else {
          at = bit_and(at + 1, slots - 1)
        }
      }
      if not again {
        store(taken + 8 * at, j + 1)
      }
    }
    core.lpush(l, ops.item(population, core.small(j)))
  }
  return l
}

fn r_choices(s, population, weights, sums, k) {
  many = 1
  if k != kinds.MISSING {
    many = ops.plain(ops.index(k))
  }
  n = ops.length(population)
  l = lists.new(many)
  if sums == kinds.MISSING or sums == kinds.NONE {
    if weights == kinds.MISSING or weights == kinds.NONE {
      for i in 0..<many {
        j = truncate(as_float(part(s)) * to_float(n))
        core.lpush(l, ops.item(population, core.small(j)))
      }
      return l
    }
    if arith.is_whole(weights) {
      errors.fail3(kinds.TYPE_ERROR, "The number of choices must be a keyword argument: k=", show.repr(weights), "")
    }
    sums = sums_of(weights)
  } else {
    if weights != kinds.MISSING and weights != kinds.NONE {
      errors.type_error("Cannot specify both weights and cumulative weights")
    }
    sums = lists.to_list(sums)
  }
  if load32(sums + 4) != n {
    errors.value_error("The number of weights does not match the population")
  }
  if n == 0 {
    errors.fail(kinds.INDEX_ERROR, "list index out of range")
  }
  all = pymath.point_of(load(load(sums + 16) + 8 * n - 8))
  if as_float(all) <= to_float(0) {
    errors.value_error("Total of weights must be greater than zero")
  }
  if not pymath.is_plain(all) {
    errors.value_error("Total of weights must be finite")
  }
  for i in 0..<many {
    x = core.pack(bits(as_float(part(s)) * as_float(all)))
    core.lpush(l, ops.item(population, core.small(place_in(sums, x, n - 1))))
  }
  return l
}

fn r_randbytes(s, n) {
  many = ops.plain(ops.index(n))
  b = bytes.new(kinds.BYTES, many)
  p = load(b + 16)
  i = 0
  # The words come lowest first.
  while i < many {
    x = next(s)
    if many - i < 4 {
      x = shift_right(x, 32 - 8 * (many - i))
    }
    for j in 0..<4 {
      if i < many {
        store8(p + i, shift_right(x, 8 * j))
        i += 1
      }
    }
  }
  return b
}

# ---------------------------------------------------------------- distributions

fn or_else(v, n) {
  if v == kinds.MISSING {
    return n
  }
  return v
}

# mu + z * sigma
fn moved(z, mu, sigma) {
  if (mu == kinds.MISSING or mu == kinds.ZERO) and (sigma == kinds.MISSING or sigma == kinds.ONE) {
    return core.pack(z)
  }
  zero = core.pack(0)
  return ops.add(or_else(mu, zero), ops.mul(core.pack(z), or_else(sigma, kinds.ONE)))
}

fn r_uniform(s, a, b) {
  return ops.add(a, ops.mul(ops.sub(b, a), r_random(s)))
}

fn r_triangular(s, low, high, mode) {
  u = as_float(part(s))
  low = or_else(low, core.pack(0))
  high = or_else(high, core.pack(bits(to_float(1))))
  c = 0.5
  if mode != kinds.MISSING and mode != kinds.NONE {
    width = pymath.point_of(ops.sub(high, low))
    if bit_and(width, arith.ALL_BUT_SIGN) == 0 {
      return low
    }
    c = as_float(pymath.point_of(ops.sub(mode, low))) / as_float(width)
  }
  if u > c {
    u = 1 - u
    c = 1 - c
    x = low
    low = high
    high = x
  }
  return ops.add(low, ops.mul(ops.sub(high, low), core.pack(bits(square_root(u * c)))))
}

fn r_gauss(s, mu, sigma) {
  z = load(s + 16)
  store(s + 16, kinds.NONE)
  if z == kinds.NONE {
    turn = bits(as_float(part(s)) * TWO_PI)
    far = square_root(-2 * as_float(math.log(bits(1 - as_float(part(s))))))
    z = core.pack(bits(as_float(math.cos(turn)) * far))
    store(s + 16, core.pack(bits(as_float(math.sin(turn)) * far)))
  }
  return moved(arith.point(z), mu, sigma)
}

# A number of the normal distribution: its bits (A. J. Kinderman and J. F.
# Monahan).
fn normal(s) {
  while true {
    u = as_float(part(s))
    v = 1 - as_float(part(s))
    z = 1.7155277699214135 * (u - 0.5) / v
    if z * z / 4 <= -as_float(math.log(bits(v))) {
      return bits(z)
    }
  }
}

fn r_normalvariate(s, mu, sigma) {
  z = normal(s)
  zero = core.pack(0)
  return ops.add(or_else(mu, zero), ops.mul(core.pack(z), or_else(sigma, kinds.ONE)))
}

fn r_lognormvariate(s, mu, sigma) {
  return pymath.exp(r_normalvariate(s, mu, sigma))
}

fn r_expovariate(s, rate) {
  x = core.pack(bits(-as_float(math.log(bits(1 - as_float(part(s)))))))
  return ops.div(x, or_else(rate, kinds.ONE))
}

fn r_paretovariate(s, alpha) {
  u = core.pack(bits(1 - as_float(part(s))))
  return ops.power(u, ops.div(core.pack(bits(to_float(-1))), alpha))
}

fn r_weibullvariate(s, alpha, beta) {
  x = core.pack(bits(-as_float(math.log(bits(1 - as_float(part(s)))))))
  return ops.mul(alpha, ops.power(x, ops.div(core.pack(bits(to_float(1))), beta)))
}

# A number of the gamma distribution, for 1 as the second parameter: bits.
fn gamma_of(s, a) {
  alpha = as_float(a)
  if alpha > 1 {
    # R. C. H. Cheng, 1977
    root = square_root(2 * alpha - 1)
    b = alpha - 1.3862943611198906
    c = alpha + root
    while true {
      u = as_float(part(s))
      if u > 1e-07 and u < 0.9999999 {
        w = 1 - as_float(part(s))
        v = as_float(math.log(bits(u / (1 - u)))) / root
        x = alpha * as_float(math.exp(bits(v)))
        z = u * u * w
        r = b + c * v - x
        if r + 2.504077396776274 - 4.5 * z >= 0 or r >= as_float(math.log(bits(z))) {
          return bits(x)
        }
      }
    }
  }
  if alpha == 1 {
    return bits(-as_float(math.log(bits(1 - as_float(part(s))))))
  }
  # J. H. Ahrens and U. Dieter, 1974
  while true {
    u = as_float(part(s))
    b = (2.718281828459045 + alpha) / 2.718281828459045
    p = b * u
    x = to_float(0)
    if p <= 1 {
      x = as_float(math.power(bits(p), bits(1 / alpha)))
    } else {
      x = -as_float(math.log(bits((b - p) / alpha)))
    }
    w = as_float(part(s))
    if p > 1 {
      if w <= as_float(math.power(bits(x), bits(alpha - 1))) {
        return bits(x)
      }
    } else if w <= as_float(math.exp(bits(-x))) {
      return bits(x)
    }
  }
}

fn r_gammavariate(s, alpha, beta) {
  a = pymath.point_of(alpha)
  b = pymath.point_of(beta)
  if as_float(a) <= to_float(0) or as_float(b) <= to_float(0) {
    errors.value_error("gammavariate: alpha and beta must be > 0.0")
  }
  return core.pack(bits(as_float(gamma_of(s, a)) * as_float(b)))
}

fn r_betavariate(s, alpha, beta) {
  a = pymath.point_of(alpha)
  b = pymath.point_of(beta)
  if as_float(a) <= to_float(0) or as_float(b) <= to_float(0) {
    errors.value_error("gammavariate: alpha and beta must be > 0.0")
  }
  y = as_float(gamma_of(s, a))
  if y == 0 {
    return core.pack(0)
  }
  return core.pack(bits(y / (y + as_float(gamma_of(s, b)))))
}

fn r_vonmisesvariate(s, mu, kappa) {
  k = as_float(pymath.point_of(kappa))
  if k <= 1e-06 {
    return core.pack(bits(TWO_PI * as_float(part(s))))
  }
  # N. I. Fisher, "Statistical Analysis of Circular Data"
  h = 0.5 / k
  r = h + square_root(1 + h * h)
  z = to_float(0)
  again = true
  while again {
    z = as_float(math.cos(bits(3.141592653589793 * as_float(part(s)))))
    d = z / (r + z)
    u = as_float(part(s))
    if u < 1 - d * d or u <= (1 - d) * as_float(math.exp(bits(d))) {
      again = false
    }
  }
  q = 1 / r
  f = (q + z) / (1 + q * z)
  turn = core.pack(cmath.c_acos(bits(f)))
  sum = 0
  if as_float(part(s)) > 0.5 {
    sum = ops.add(mu, turn)
  } else {
    sum = ops.sub(mu, turn)
  }
  return ops.modulo(sum, core.pack(bits(TWO_PI)))
}

# The bits of the logarithm of (n - 1)!
fn log_gamma(n) {
  return cmath.c_lgamma(bits(to_float(n)))
}

fn r_binomialvariate(s, n, p) {
  many = 1
  if n != kinds.MISSING {
    many = ops.plain(ops.index(n))
  }
  if many < 0 {
    errors.value_error("n must be non-negative")
  }
  chance = 0.5
  if p != kinds.MISSING {
    chance = as_float(pymath.point_of(p))
  }
  if chance <= 0 or chance >= 1 {
    if chance == 0 {
      return kinds.ZERO
    }
    if chance == 1 {
      return core.small(many)
    }
    errors.value_error("p must be in the range 0.0 <= p <= 1.0")
  }
  if many == 1 {
    return core.small(as_float(part(s)) < chance)
  }
  if chance > 0.5 {
    return core.small(many - successes(s, many, bits(1 - chance)))
  }
  return core.small(successes(s, many, bits(chance)))
}

# How many of n tries succeed when the chance (bits) is at most a half.
fn successes(s, n, chance) {
  p = as_float(chance)
  m = to_float(n)
  if m * p < 10 {
    # From one success to the next (L. Devroye).
    c = as_float(cmath.c_log2(bits(1 - p)))
    x = 0
    y = 0
    if c == 0 {
      return 0
    }
    while true {
      far = as_float(cmath.c_log2(part(s))) / c
      if far > m {
        return x
      }
      y += truncate(far) + 1
      if y > n {
        return x
      }
      x += 1
    }
  }
  # W. Hörmann, "The generation of binomial random variates" (BTRS)
  spread = square_root(m * p * (1 - p))
  b = 1.15 + 2.53 * spread
  a = -0.0873 + 0.0248 * b + 0.01 * p
  c = m * p + 0.5
  sure = 0.92 - 4.2 / b
  alpha = (2.83 + 5.1 / b) * spread
  ratio = as_float(math.log(bits(p / (1 - p))))
  middle = truncate((m + 1) * p)
  h = as_float(log_gamma(middle + 1)) + as_float(log_gamma(n - middle + 1))
  while true {
    u = as_float(part(s)) - 0.5
    us = 0.5 - as_float(bit_and(bits(u), arith.ALL_BUT_SIGN))
    k = core.untag(arith.floored(bits((2 * a / us + b) * u + c)))
    if k >= 0 and k <= n {
      v = as_float(part(s))
      if us >= 0.07 and v <= sure {
        return k
      }
      v = v * (alpha / (a / (us * us) + b))
      # The logarithm of the chance of k successes and that of the middle.
      far = to_float(k - middle) * ratio
      if as_float(math.log(bits(v))) <= h - as_float(log_gamma(k + 1)) - as_float(log_gamma(n - k + 1)) + far {
        return k
      }
    }
  }
}

# ---------------------------------------------------------------- the functions of the module

fn seed(a, version) {
  return r_seed(one(), a, version)
}

fn randint(a, b) {
  return r_randint(one(), a, b)
}

fn randrange(start, stop, step) {
  return r_randrange(one(), start, stop, step)
}

fn choice(seq) {
  return r_choice(one(), seq)
}

fn choices(population, weights, sums, k) {
  return r_choices(one(), population, weights, sums, k)
}

fn shuffle(x) {
  return r_shuffle(one(), x)
}

fn sample(population, k, counts) {
  return r_sample(one(), population, k, counts)
}

fn uniform(a, b) {
  return r_uniform(one(), a, b)
}

fn gauss(mu, sigma) {
  return r_gauss(one(), mu, sigma)
}

fn normalvariate(mu, sigma) {
  return r_normalvariate(one(), mu, sigma)
}

fn triangular(low, high, mode) {
  return r_triangular(one(), low, high, mode)
}

fn expovariate(rate) {
  return r_expovariate(one(), rate)
}

fn lognormvariate(mu, sigma) {
  return r_lognormvariate(one(), mu, sigma)
}

fn paretovariate(alpha) {
  return r_paretovariate(one(), alpha)
}

fn weibullvariate(alpha, beta) {
  return r_weibullvariate(one(), alpha, beta)
}

fn gammavariate(alpha, beta) {
  return r_gammavariate(one(), alpha, beta)
}

fn betavariate(alpha, beta) {
  return r_betavariate(one(), alpha, beta)
}

fn vonmisesvariate(mu, kappa) {
  return r_vonmisesvariate(one(), mu, kappa)
}

fn binomialvariate(n, p) {
  return r_binomialvariate(one(), n, p)
}

fn getrandbits(k) {
  return r_getrandbits(one(), k)
}

fn randbytes(n) {
  return r_randbytes(one(), n)
}

fn getstate() {
  return r_getstate(one())
}

fn setstate(state) {
  return r_setstate(one(), state)
}

fn random() {
  return r_random(one())
}

