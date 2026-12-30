# raw vectors
# Arithmetic with many numbers at once: the inner loops of matrix.os. The
# numbers have a point, 64 bits each, and lie one after the other in memory.
#
# LANES of them are in a vector. In a WebAssembly module that is 2. In an
# executable this file is there three times, for processors that have 2, 4
# and 8 numbers in a register, and linux.WIDTH says which one runs.
#
# Loops here do whole vectors only. What is left over goes through `room`,
# 256 bytes of memory that only this call uses, where the numbers that are
# missing are all 1.

import "math"

# What to do with two numbers,
let ADD = 1
let SUBTRACT = 2
let TIMES = 3
let DIVIDE = 4
let LARGER = 5
let SMALLER = 6
let REST = 7
let POWER = 8
# or with one.
let ROOT = 11
let SIZE = 12
let EXP = 13
let LOG = 14
let TANH = 15
let SIGMOID = 16
let RELU = 17
let SINE = 18
let COSINE = 19

# Bytes of a vector, and of the longest one that any processor has.
let WIDE = LANES * 8
let WIDEST = 64

let ONE_BITS = 0x3FF0000000000000
let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
let SIGN = -9223372036854775808
let TWO_52 = 4503599627370496
# The smallest number above 0 that has all its digits: 2^-1022.
let LEAST = 2.2250738585072014e-308
# The largest number, and the one whose power of e is just below it.
let MOST = 1.7976931348623157e308
let MOST_POWER = 709.782712893384

# ---------------------------------------------------------------- one after the other

# out[i] = x[i] with y[i], for n numbers. dx and dy are 8, or 0 for a number
# that is the same every time: then there are 8 of it in memory. Returns 0,
# or something else if a quotient is not a number or too large, or if REST
# or POWER would need more care than this takes.
fn pairs(what, out, x, dx, y, dy, n, room) {
  whole = bit_and(n, -LANES)
  bad = 0
  if whole > 0 {
    bad = run(what, out, x, dx * LANES, y, dy * LANES, out + 8 * whole, room)
  }
  if whole < n {
    left = n - whole
    set_ones(room, 24)
    copy(room, x + dx * whole, left)
    copy(room + 64, y + dy * whole, left)
    made = room + 128
    bad = bit_or(bad, run(what, made, room, WIDE, room + 64, WIDE, made + WIDE, room))
    copy(out + 8 * whole, made, left)
  }
  return bad
}

# out[i] = what x[i] becomes, for n numbers. Returns 0, or something else if
# one of them needs more care than this takes.
fn each(what, out, x, n, room) {
  whole = bit_and(n, -LANES)
  bad = 0
  if whole > 0 {
    bad = run_each(what, out, x, out + 8 * whole, room)
  }
  if whole < n {
    left = n - whole
    set_ones(room, 8)
    copy(room, x + 8 * whole, left)
    made = room + 128
    bad = bit_or(bad, run_each(what, made, room, made + WIDE, room))
    copy(out + 8 * whole, made, left)
  }
  return bad
}

fn set_ones(p, n) {
  for i in 0..<n {
    store(p + 8 * i, ONE_BITS)
  }
}

fn copy(into, from, n) {
  for i in 0..<n {
    store(into + 8 * i, load(from + 8 * i))
  }
}

fn run(what, out, x, dx, y, dy, stop, room) {
  if what == ADD {
    while out < stop {
      store_vector(out, load_vector(x) + load_vector(y))
      x += dx
      y += dy
      out += WIDE
    }
  } else if what == SUBTRACT {
    while out < stop {
      store_vector(out, load_vector(x) - load_vector(y))
      x += dx
      y += dy
      out += WIDE
    }
  } else if what == TIMES {
    while out < stop {
      store_vector(out, load_vector(x) * load_vector(y))
      x += dx
      y += dy
      out += WIDE
    }
  } else if what == DIVIDE {
    # q - q is 0 for a usual number, and otherwise no number.
    bad = spread(to_float(0))
    while out < stop {
      q = load_vector(x) / load_vector(y)
      bad = bad + (q - q)
      store_vector(out, q)
      x += dx
      y += dy
      out += WIDE
    }
    return any_bits(bad, room)
  } else if what == LARGER {
    while out < stop {
      store_vector(out, vector_max(load_vector(x), load_vector(y)))
      x += dx
      y += dy
      out += WIDE
    }
  } else if what == SMALLER {
    while out < stop {
      store_vector(out, vector_min(load_vector(x), load_vector(y)))
      x += dx
      y += dy
      out += WIDE
    }
  } else if what == REST {
    bad = spread(to_float(0))
    while out < stop {
      a = load_vector(x)
      b = load_vector(y)
      q = a / b
      # q rounded, and 1 less if that is more than q.
      k = q + TO_WHOLE - TO_WHOLE
      k = k - vector_and(vector_less(q, k), 1)
      r = a - b * k
      store_vector(out, r)
      fine = vector_less(vector_and(q, as_float(ALL_BUT_SIGN)), MOST_WHOLE)
      fine = vector_and(fine, vector_less(vector_and(r, as_float(ALL_BUT_SIGN)), MOST))
      bad = vector_or(bad, vector_and_not(1, fine))
      x += dx
      y += dy
      out += WIDE
    }
    return any_bits(bad, room)
  } else if what == POWER {
    return raise(out, x, dx, y, dy, stop, room)
  }
  return 0
}

fn run_each(what, out, x, stop, room) {
  if what == ROOT {
    bad = spread(to_float(0))
    while out < stop {
      r = vector_root(load_vector(x))
      bad = bad + (r - r)
      store_vector(out, r)
      x += WIDE
      out += WIDE
    }
    return any_bits(bad, room)
  }
  if what == SIZE {
    while out < stop {
      store_vector(out, vector_and(load_vector(x), as_float(ALL_BUT_SIGN)))
      x += WIDE
      out += WIDE
    }
  } else if what == EXP {
    top = load_vector(x)
    while out < stop {
      v = load_vector(x)
      top = vector_max(top, v)
      store_vector(out, exp(v))
      x += WIDE
      out += WIDE
    }
    return any_bits(vector_less(MOST_POWER, top), room)
  } else if what == LOG {
    top = load_vector(x)
    bottom = top
    while out < stop {
      v = load_vector(x)
      top = vector_max(top, v)
      bottom = vector_min(bottom, v)
      store_vector(out, log(v))
      x += WIDE
      out += WIDE
    }
    return any_bits(vector_or(vector_less(bottom, LEAST), vector_less(MOST, top)), room)
  } else if what == TANH {
    while out < stop {
      store_vector(out, tanh(load_vector(x)))
      x += WIDE
      out += WIDE
    }
  } else if what == SIGMOID {
    while out < stop {
      store_vector(out, sigmoid(load_vector(x)))
      x += WIDE
      out += WIDE
    }
  } else if what == RELU {
    while out < stop {
      store_vector(out, vector_max(load_vector(x), 0))
      x += WIDE
      out += WIDE
    }
  } else if what == SINE or what == COSINE {
    more = as_float(what - SINE)
    limit = spread(to_float(math.LARGE))
    far = spread(to_float(0))
    while out < stop {
      v = load_vector(x)
      near = vector_less(vector_and(v, as_float(ALL_BUT_SIGN)), limit)
      far = vector_or(far, vector_and_not(1, near))
      store_vector(out, wave(v, more))
      x += WIDE
      out += WIDE
    }
    return any_bits(far, room)
  }
  return 0
}

# 0 if all bits of a vector are 0, or something else.
fn any_bits(v, room) {
  store_vector(room, v)
  found = bit_or(load(room), load(room + 8))
  for i in 2..<LANES {
    found = bit_or(found, load(room + 8 * i))
  }
  return found
}

# ---------------------------------------------------------------- functions of a vector

# These are the ways of math.os without its branches. Adding TO_WHOLE to a
# number that is not too large rounds it, and leaves the whole number in the
# lowest bits.
let TO_WHOLE = 6755399441055744
let MOST_WHOLE = 2251799813685248
let SPLIT = 134217729
let TWO_THIRDS = 0.6666666666666666
let TWO_THIRDS_REST = 3.700743415417188e-17
let PER_LN2 = 1.4426950408889634
let LN2 = 0.6931471803691238
let LN2_REST = 1.9082149292705877e-10
let LESS_LN2 = -0.6931471803691238
let LESS_LN2_REST = -1.9082149292705877e-10

# (e^r - 1 - r) / r^2 for an r of at most ln 2 / 2, up to 1 / 2^58.
fn rest_of_exp(r) {
  p = multiply_add(r, 2.5000061183251388e-08, 2.763024847316803e-07)
  p = multiply_add(p, r, 2.7557586375678646e-06)
  p = multiply_add(p, r, 2.480149309863533e-05)
  p = multiply_add(p, r, 0.00019841269506575744)
  p = multiply_add(p, r, 0.001388888894363038)
  p = multiply_add(p, r, 0.008333333333494463)
  p = multiply_add(p, r, 0.041666666666530155)
  p = multiply_add(p, r, 0.16666666666666413)
  return multiply_add(p, r, 0.5000000000000011)
}

# e^x, for an x that is not too large.
fn exp(x) {
  # Below -746 the result is 0 all the same.
  v = vector_max(x, -746)
  t = multiply_add(v, PER_LN2, TO_WHOLE)
  k = t - TO_WHOLE
  r = multiply_add(k, LESS_LN2_REST, multiply_add(k, LESS_LN2, v))
  p = 1 + multiply_add(r * r, rest_of_exp(r), r)
  # Times 2^k: k goes to the bits that say which power of 2 it is. For the
  # smallest results it is 2^(k + 64) first, and then 2^-64.
  far = vector_and(vector_less(v, -700), as_float(288230376151711744))
  p = add_whole(add_whole(p, shift_left_whole(t, 52)), far)
  return p * subtract_whole(1, far)
}

# ln x, for an x of at least LEAST that is not infinite.
fn log(x) {
  # x = 2^k * (1 + f), with 1 + f between the square roots of 1/2 and 2. The
  # upper bits of j are k + 2048.
  j = add_whole(x, as_float(4618827765636973619))
  k = vector_or(shift_right_whole(j, 52), as_float(4841369599423283200)) - 4503599627372544
  f = add_whole(vector_and(j, as_float(4503599627370495)), as_float(4604544271217802189)) - 1
  # ln(1 + f) = 2 (s + s^3 / 3 + s^5 / 5 + …)
  s = f / (2 + f)
  z = s * s
  w = z * z
  a = multiply_add(w, 0.15313837699209373, 0.22222198432149784)
  a = multiply_add(a, w, 0.3999999999940942)
  b = multiply_add(w, 0.14798198605116586, 0.1818357216161805)
  b = multiply_add(b, w, 0.2857142874366239)
  b = multiply_add(b, w, 0.6666666666666735)
  half = f * f * 0.5
  low = multiply_add(s, half + multiply_add(b, z, a * w), k * LN2_REST)
  return k * LN2 - ((half - low) - f)
}

# out = x^y. Returns 0, or something else if one of these is not so: x is
# above 0 and has all its digits, or it is 0 and y above 0; and the same for
# the result.
fn raise(out, x, dx, y, dy, stop, room) {
  bad = spread(to_float(0))
  while out < stop {
    a = load_vector(x)
    b = load_vector(y)
    # ln a as in `log`, but in two parts: its error is multiplied by b.
    j = add_whole(a, as_float(4618827765636973619))
    k = vector_or(shift_right_whole(j, 52), as_float(4841369599423283200)) - 4503599627372544
    m = add_whole(vector_and(j, as_float(4503599627370495)), as_float(4604544271217802189))
    f = m - 1
    t = m + 1
    # s = f / t, and what it has no digits for is `more`. The same goes for
    # the other two parts of a number here.
    r = 1 / t
    s = f * r
    c = s * t
    more = (((f - c) - lost_in(s, t, c)) - s * (m - (t - 1))) * r
    z = s * s
    # 2/3 + 2/5 z + 2/7 z^2 + …
    c = multiply_add(z, 0.13196369045852652, 0.1325681323734934)
    c = multiply_add(c, z, 0.15386757533520534)
    c = multiply_add(c, z, 0.18181784362498601)
    c = multiply_add(c, z, 0.22222222519979065)
    c = multiply_add(c, z, 0.2857142857009924)
    c = multiply_add(c, z, 0.40000000000002256) * z
    d = c + TWO_THIRDS
    d_more = ((TWO_THIRDS - d) + c) + TWO_THIRDS_REST
    # s^3 times that.
    cube = s * z
    cube_more = (lost_in(s, z, cube) + s * lost_in(s, s, z)) + 3 * z * more
    c = cube * d
    c_more = (lost_in(cube, d, c) + cube * d_more) + cube_more * d
    # k ln 2 + 2 s + this.
    first = k * LN2
    twice = s + s
    sum = first + twice
    back = sum - first
    low = (first - (sum - back)) + (twice - back)
    high = sum + c
    low = ((sum - high) + c) + low + ((c_more + (more + more)) + k * LN2_REST)
    first = high + low
    low = (high - first) + low
    # y times that,
    p = first * b
    low = multiply_add(low, b, lost_in(first, b, p))
    # and e to this power.
    t = multiply_add(p, PER_LN2, TO_WHOLE)
    k = t - TO_WHOLE
    high = multiply_add(k, LESS_LN2, p)
    low = multiply_add(k, LESS_LN2_REST, low)
    r = high + low
    low = (high - r) + low
    c = 1 + (r + multiply_add(r * r, rest_of_exp(r), low))
    c = add_whole(c, shift_left_whole(t, 52))
    # What is right about it.
    size = vector_and(a, as_float(ALL_BUT_SIGN))
    small = vector_less(size, LEAST)
    fine = vector_and_not(vector_less(a, MOST), vector_less(a, LEAST))
    fine = vector_and(fine, vector_less(vector_and(p, as_float(ALL_BUT_SIGN)), 708))
    fine = vector_and(fine, vector_less(vector_and(b, as_float(ALL_BUT_SIGN)), 18446744073709551616))
    store_vector(out, vector_and(c, fine))
    # 0 to a power above 0 is 0.
    small = vector_and_not(vector_and(small, vector_less(0, b)), vector_less(0, size))
    bad = vector_or(bad, vector_and_not(1, vector_or(fine, small)))
    x += dx
    y += dy
    out += WIDE
  }
  return any_bits(bad, room)
}

# What the product p of a and b has no digits for.
fn lost_in(a, b, p) {
  if LANES > 2 {
    found = multiply_add(a, b, 0 - p)
  } else {
    # Each number in two halves: then no product of these needs rounding.
    a_high = a * SPLIT
    a_high = a_high - (a_high - a)
    b_high = b * SPLIT
    b_high = b_high - (b_high - b)
    a_low = a - a_high
    b_low = b - b_high
    found = (((a_high * b_high - p) + a_high * b_low) + a_low * b_high) + a_low * b_low
  }
  return found
}

# (e^2x - 1) / (e^2x + 1).
fn tanh(x) {
  # From 22 on it is 1.
  v = vector_min(vector_and(x, as_float(ALL_BUT_SIGN)), 22)
  y = v + v
  t = multiply_add(y, PER_LN2, TO_WHOLE)
  k = t - TO_WHOLE
  r = multiply_add(k, LESS_LN2_REST, multiply_add(k, LESS_LN2, y))
  q = multiply_add(r * r, rest_of_exp(r), r)
  two = add_whole(1, shift_left_whole(t, 52))
  e = multiply_add(two, q, two - 1)
  return vector_or(e / (e + 2), vector_and(x, as_float(SIGN)))
}

# The sine of x and `more` quarter turns: with 1 it is the cosine of x. Only
# for numbers up to math.LARGE.
fn wave(x, more) {
  # x is k quarter turns and r, and `lost` is what r has no digits for.
  t = multiply_add(x, 0.6366197723675814, TO_WHOLE)
  k = t - TO_WHOLE
  a = x - k * math.QUARTER
  m = k * math.QUARTER_MORE
  high = a - m
  c = high - a
  low = ((a - (high - c)) - (m + c)) - k * math.QUARTER_REST
  r = high + low
  lost = (high - r) + low
  z = r * r
  # The sine of r,
  p = multiply_add(z, 2.8114572543455206e-15, -7.647163731819816e-13)
  p = multiply_add(p, z, 1.6059043836821613e-10)
  p = multiply_add(p, z, -2.505210838544172e-8)
  p = multiply_add(p, z, 2.7557319223985893e-6)
  p = multiply_add(p, z, -0.0001984126984126984)
  p = multiply_add(p, z, 0.008333333333333333)
  w = z * r
  sine = r - ((z * (0.5 * lost - w * p) - lost) + w * 0.16666666666666666)
  # and its cosine.
  q = multiply_add(z, 4.779477332387385e-14, -1.1470745597729725e-11)
  q = multiply_add(q, z, 2.08767569878681e-9)
  q = multiply_add(q, z, -2.755731922398589e-7)
  q = multiply_add(q, z, 2.48015873015873e-5)
  q = multiply_add(q, z, -0.001388888888888889)
  q = multiply_add(q, z, 0.041666666666666664)
  half = 0.5 * z
  w = 1 - half
  cosine = w + (((1 - w) - half) + (z * z * q - r * lost))
  # The lowest bits of t say which quarter it is: for every other one the
  # result is the cosine, and two of four are below zero.
  n = add_whole(t, more)
  other = subtract_whole(as_float(0), vector_and(n, as_float(1)))
  found = vector_or(vector_and(cosine, other), vector_and_not(sine, other))
  return found * vector_or(1, shift_left_whole(vector_and(n, as_float(2)), 62))
}

# 1 / (1 + e^-x), which is e^x / (1 + e^x).
fn sigmoid(x) {
  e = exp(vector_or(x, as_float(SIGN)))
  below_0 = vector_less(x, 0)
  above = vector_or(vector_and(e, below_0), vector_and_not(1, below_0))
  return above / (1 + e)
}

# ---------------------------------------------------------------- from many numbers to one

# The sum of n numbers. They are added in 16 rows, whatever the vectors of
# the processor are, and the halves of many numbers for themselves: so all
# processors get the same result, with a small error.
fn total(x, n, room) {
  if n > 1024 {
    half = bit_and(shift_right(n, 1) + 15, -16)
    first = total(x, half, room)
    second = total(x + 8 * half, n - half, room)
    return bits(as_float(first) + as_float(second))
  }
  stop = x + 8 * n
  p = room
  whole = x + bit_and(n, -16) * 8
  if LANES == 8 {
    a = spread(to_float(0))
    b = a
    while x < whole {
      a = a + load_vector(x)
      b = b + load_vector(x + 64)
      x += 128
    }
    store_vector(p, a + b)
  } else if LANES == 4 {
    a = spread(to_float(0))
    b = a
    c = a
    d = a
    while x < whole {
      a = a + load_vector(x)
      b = b + load_vector(x + 32)
      c = c + load_vector(x + 64)
      d = d + load_vector(x + 96)
      x += 128
    }
    store_vector(p, a + c)
    store_vector(p + 32, b + d)
  } else {
    a = spread(to_float(0))
    b = a
    c = a
    d = a
    e = a
    f = a
    g = a
    h = a
    while x < whole {
      a = a + load_vector(x)
      b = b + load_vector(x + 16)
      c = c + load_vector(x + 32)
      d = d + load_vector(x + 48)
      e = e + load_vector(x + 64)
      f = f + load_vector(x + 80)
      g = g + load_vector(x + 96)
      h = h + load_vector(x + 112)
      x += 128
    }
    store_vector(p, a + e)
    store_vector(p + 16, b + f)
    store_vector(p + 32, c + g)
    store_vector(p + 48, d + h)
  }
  sum = as_float(sum_of_8(p))
  while x < stop {
    sum = sum + load_float(x)
    x += 8
  }
  return bits(sum)
}

fn sum_of_8(p) {
  a = (load_float(p) + load_float(p + 32)) + (load_float(p + 16) + load_float(p + 48))
  b = (load_float(p + 8) + load_float(p + 40)) + (load_float(p + 24) + load_float(p + 56))
  return bits(a + b)
}

# x[1] y[1] + x[2] y[2] + …, for n numbers.
fn dot(x, y, n, room) {
  if n > 4096 {
    half = bit_and(shift_right(n, 1) + 31, -32)
    first = dot(x, y, half, room)
    second = dot(x + 8 * half, y + 8 * half, n - half, room)
    return bits(as_float(first) + as_float(second))
  }
  stop = x + 8 * n
  p = room
  if LANES == 2 {
    whole = x + bit_and(n, -8) * 8
    a = spread(to_float(0))
    b = a
    c = a
    d = a
    while x < whole {
      a = a + load_vector(x) * load_vector(y)
      b = b + load_vector(x + 16) * load_vector(y + 16)
      c = c + load_vector(x + 32) * load_vector(y + 32)
      d = d + load_vector(x + 48) * load_vector(y + 48)
      x += 64
      y += 64
    }
    store_vector(p, a)
    store_vector(p + 16, b)
    store_vector(p + 32, c)
    store_vector(p + 48, d)
  } else {
    whole = x + bit_and(n, -32) * 8
    a = spread(to_float(0))
    b = a
    c = a
    d = a
    if LANES == 8 {
      while x < whole {
        a = multiply_add(load_vector(x), load_vector(y), a)
        b = multiply_add(load_vector(x + 64), load_vector(y + 64), b)
        c = multiply_add(load_vector(x + 128), load_vector(y + 128), c)
        d = multiply_add(load_vector(x + 192), load_vector(y + 192), d)
        x += 256
        y += 256
      }
      store_vector(p, (a + c) + (b + d))
    } else {
      e = a
      f = a
      g = a
      h = a
      while x < whole {
        a = multiply_add(load_vector(x), load_vector(y), a)
        b = multiply_add(load_vector(x + 32), load_vector(y + 32), b)
        c = multiply_add(load_vector(x + 64), load_vector(y + 64), c)
        d = multiply_add(load_vector(x + 96), load_vector(y + 96), d)
        e = multiply_add(load_vector(x + 128), load_vector(y + 128), e)
        f = multiply_add(load_vector(x + 160), load_vector(y + 160), f)
        g = multiply_add(load_vector(x + 192), load_vector(y + 192), g)
        h = multiply_add(load_vector(x + 224), load_vector(y + 224), h)
        x += 256
        y += 256
      }
      store_vector(p, (a + e) + (c + g))
      store_vector(p + 32, (b + f) + (d + h))
    }
  }
  sum = as_float(sum_of_8(p))
  while x < stop {
    sum = multiply_add(load_float(x), load_float(y), sum)
    x += 8
    y += 8
  }
  return bits(sum)
}

# The largest (LARGER) or smallest (SMALLER) of n numbers.
fn extreme(what, x, n, room) {
  best = load_float(x)
  stop = x + 8 * n
  if n >= 2 * LANES {
    whole = stop - 2 * WIDE
    a = load_vector(x)
    b = load_vector(x + WIDE)
    if what == LARGER {
      while x <= whole {
        a = vector_max(a, load_vector(x))
        b = vector_max(b, load_vector(x + WIDE))
        x += 2 * WIDE
      }
      a = vector_max(a, b)
    } else {
      while x <= whole {
        a = vector_min(a, load_vector(x))
        b = vector_min(b, load_vector(x + WIDE))
        x += 2 * WIDE
      }
      a = vector_min(a, b)
    }
    p = room
    store_vector(p, a)
    best = load_float(p)
    for i in 1..<LANES {
      y = load_float(p + 8 * i)
      if what == LARGER and y > best or what == SMALLER and y < best {
        best = y
      }
    }
  }
  while x < stop {
    y = load_float(x)
    if what == LARGER and y > best or what == SMALLER and y < best {
      best = y
    }
    x += 8
  }
  return bits(best)
}

# ---------------------------------------------------------------- products of matrices

# C = A B, where A has n rows and m columns, and B has m rows and p columns.
# The rows of A are a_row bytes apart, and the numbers of a row a_next (so A
# can also be the transposed of what is in memory); the same for B. C is row
# by row. `room` has space_for(…) bytes, on an address that is a multiple of
# 64.
#
# This is the way of Goto and van de Geijn, and of BLIS: a block of B that
# fits in the processor's second cache is copied so that the kernel reads it
# from one end to the other, and the kernel makes as much of C at once as
# there are registers for: `high` rows and a panel of `wide` columns.
fn product(n, m, p, a, a_row, a_next, b, b_row, b_next, c, c_row, room) {
  high = kernel_rows()
  is_turned = a_next != 8
  most = n
  if is_turned {
    most = MOST_ROWS
  }
  # First the place for a part of C, then the copy of A, and that of B.
  copy_a = room + PART
  copy_b = copy_a + space_for_a(n, m, is_turned)
  i0 = 0
  while i0 < n {
    ni = least(n - i0, most)
    k0 = 0
    while k0 < m {
      mk = least(m - k0, DEPTH)
      from = a + i0 * a_row + k0 * a_next
      if is_turned {
        copy_rows(copy_a, from, a_row, a_next, ni, mk, high)
      } else if ni mod high != 0 {
        # The last rows are too few for the kernel: the others are 0.
        done = ni - ni mod high
        copy_rows(copy_a, from + done * a_row, a_row, a_next, ni - done, mk, high)
      }
      j0 = 0
      while j0 < p {
        pj = least(p - j0, MOST_COLUMNS)
        # A small block of B can stay where it is, except for its last panel
        # if that is not a whole one.
        part_b = b + k0 * b_row + j0 * b_next
        whole = 0
        if b_next == 8 and mk * pj <= SMALL {
          whole = whole_panels(pj)
        }
        copy_columns(copy_b, part_b + 8 * whole, b_row, b_next, mk, pj - whole)
        into = c + i0 * c_row + 8 * j0
        i = 0
        while i < ni {
          rows = least(ni - i, high)
          # Where the kernel gets these rows of A from.
          at = copy_a
          at_row = 8
          at_next = 8 * high
          if is_turned {
            at += 8 * i * mk
          } else if rows == high {
            at = from + i * a_row
            at_row = a_row
            at_next = 8
          }
          strip(mk, at, at_row, at_next, part_b, b_row, whole, copy_b, into, c_row, rows, pj, k0, room)
          into += rows * c_row
          i += rows
        }
        j0 += pj
      }
      k0 += mk
    }
    i0 += ni
  }
  return 0
}

# How many columns of A and rows of B the kernel goes through at once, and
# the sizes of the blocks. A block of B of up to SMALL numbers is not copied.
let DEPTH = 256
let MOST_ROWS = 960
let MOST_COLUMNS = 240
let SMALL = 24000
# Bytes for what the kernel makes at once.
let PART = 1536

fn least(x, y) {
  if x < y {
    return x
  }
  return y
}

# The part of C that the kernel makes at once.
fn kernel_rows() {
  if LANES == 8 {
    return 8
  }
  if LANES == 4 {
    return 6
  }
  return 4
}

# How many columns the next panel has, when there are p left.
fn panel(p) {
  if LANES == 8 {
    if p < 24 {
      return 8
    }
    return 24
  }
  return 2 * LANES
}

# How many of p columns are in whole panels.
fn whole_panels(p) {
  if LANES == 8 {
    return bit_and(p, -8)
  }
  return bit_and(p, -2 * LANES)
}

# How much room `product` needs.
fn space_for(n, m, p, is_turned) {
  return PART + space_for_a(n, m, is_turned) + 8 * least(m, DEPTH) * (least(p, MOST_COLUMNS) + 24)
}

fn space_for_a(n, m, is_turned) {
  rows = 8
  if is_turned {
    rows += least(n, MOST_ROWS)
  }
  return bit_and(8 * least(m, DEPTH) * rows + 63, -64)
}

# Copies rows of A for the kernel, `high` of them at a time: first the first
# number of each, then the second of each, and so on.
fn copy_rows(out, a, a_row, a_next, n, m, high) {
  i = 0
  while i < n {
    if a_row == 8 and i + high <= n {
      # They lie side by side.
      from = a + 8 * i
      for k in 0..<m {
        store_vector(out, load_vector(from))
        for r in LANES..<high {
          store(out + 8 * r, load(from + 8 * r))
        }
        from += a_next
        out += 8 * high
      }
    } else {
      for r in 0..<high {
        into = out + 8 * r
        stop = into + 8 * high * m
        if i + r < n {
          from = a + (i + r) * a_row
          while into < stop {
            store(into, load(from))
            from += a_next
            into += 8 * high
          }
        } else {
          while into < stop {
            store(into, 0)
            into += 8 * high
          }
        }
      }
      out += 8 * high * m
    }
    i += high
  }
}

# Copies columns of B, a panel at a time: the numbers of the first row, then
# those of the second, and so on.
fn copy_columns(out, b, b_row, b_next, m, p) {
  j = 0
  while j < p {
    wide = panel(p - j)
    from = b + j * b_next
    n = least(p - j, wide)
    if n == wide and b_next == 8 {
      for k in 0..<m {
        store_vector(out, load_vector(from))
        if wide > LANES {
          store_vector(out + WIDE, load_vector(from + WIDE))
          if wide > 2 * LANES {
            store_vector(out + 2 * WIDE, load_vector(from + 2 * WIDE))
          }
        }
        from += b_row
        out += 8 * wide
      }
    } else {
      for k in 0..<m {
        for i in 0..<n {
          store(out + 8 * i, load(from + b_next * i))
        }
        for i in n..<wide {
          store(out + 8 * i, 0)
        }
        from += b_row
        out += 8 * wide
      }
    }
    j += wide
  }
}

# The kernel for `rows` rows of C and all p columns. The first `whole`
# columns of B are in place, and the others in `copy`. If k0 is 0, these are
# the first numbers for C, otherwise they are added.
fn strip(m, a, a_row, a_next, b, b_row, whole, copy, c, c_row, rows, p, k0, part) {
  high = kernel_rows()
  j = 0
  while j < p {
    wide = panel(p - j)
    if j >= whole {
      b = copy + 8 * m * (j - whole)
      b_row = 8 * wide
    }
    if rows == high and p - j >= wide {
      if LANES == 8 {
        if wide == 24 {
          kernel_8(m, a, a_row, a_next, b, b_row, c, c_row, k0)
        } else {
          narrow_8(m, a, a_row, a_next, b, b_row, c, c_row, k0)
        }
      } else if LANES == 4 {
        kernel_4(m, a, a_row, a_next, b, b_row, c, c_row, k0)
      } else {
        kernel_2(m, a, a_row, a_next, b, b_row, c, c_row, k0)
      }
    } else {
      # Not all of it belongs to C.
      if LANES == 8 {
        if wide == 24 {
          kernel_8(m, a, a_row, a_next, b, b_row, part, 192, 0)
        } else {
          narrow_8(m, a, a_row, a_next, b, b_row, part, 64, 0)
        }
      } else if LANES == 4 {
        kernel_4(m, a, a_row, a_next, b, b_row, part, 64, 0)
      } else {
        kernel_2(m, a, a_row, a_next, b, b_row, part, 32, 0)
      }
      put_part(c, c_row, part, 8 * wide, rows, least(p - j, wide), k0)
    }
    b += 8 * wide
    c += 8 * wide
    j += wide
  }
}

fn put_part(c, c_row, x, x_row, n, p, k0) {
  whole = 8 * bit_and(p, -LANES)
  repeat n {
    j = 0
    while j < whole {
      put(c + j, load_vector(x + j), k0)
      j += WIDE
    }
    while j < 8 * p {
      if k0 == 0 {
        store(c + j, load(x + j))
      } else {
        store_float(c + j, load_float(c + j) + load_float(x + j))
      }
      j += 8
    }
    c += c_row
    x += x_row
  }
}

fn put(p, x, k0) {
  if k0 == 0 {
    store_vector(p, x)
  } else {
    store_vector(p, load_vector(p) + x)
  }
}

# 8 rows with 3 vectors each: a0 to a7, b0 to b7 and c0 to c7 are the first,
# second and third vector of every row.
fn kernel_8(m, a, a_row, a_next, b, b_row, c, c_row, k0) {
  a0 = spread(to_float(0))
  a1 = a0
  a2 = a0
  a3 = a0
  a4 = a0
  a5 = a0
  a6 = a0
  a7 = a0
  b0 = a0
  b1 = a0
  b2 = a0
  b3 = a0
  b4 = a0
  b5 = a0
  b6 = a0
  b7 = a0
  c0 = a0
  c1 = a0
  c2 = a0
  c3 = a0
  c4 = a0
  c5 = a0
  c6 = a0
  c7 = a0
  a_row3 = 3 * a_row
  lower = a + 4 * a_row
  stop = b + b_row * m
  while b < stop {
    x = load_vector(b)
    y = load_vector(b + 64)
    z = load_vector(b + 128)
    t = spread(load_float(a))
    a0 = multiply_add(t, x, a0)
    b0 = multiply_add(t, y, b0)
    c0 = multiply_add(t, z, c0)
    t = spread(load_float(a + a_row))
    a1 = multiply_add(t, x, a1)
    b1 = multiply_add(t, y, b1)
    c1 = multiply_add(t, z, c1)
    t = spread(load_float(a + 2 * a_row))
    a2 = multiply_add(t, x, a2)
    b2 = multiply_add(t, y, b2)
    c2 = multiply_add(t, z, c2)
    t = spread(load_float(a + a_row3))
    a3 = multiply_add(t, x, a3)
    b3 = multiply_add(t, y, b3)
    c3 = multiply_add(t, z, c3)
    t = spread(load_float(lower))
    a4 = multiply_add(t, x, a4)
    b4 = multiply_add(t, y, b4)
    c4 = multiply_add(t, z, c4)
    t = spread(load_float(lower + a_row))
    a5 = multiply_add(t, x, a5)
    b5 = multiply_add(t, y, b5)
    c5 = multiply_add(t, z, c5)
    t = spread(load_float(lower + 2 * a_row))
    a6 = multiply_add(t, x, a6)
    b6 = multiply_add(t, y, b6)
    c6 = multiply_add(t, z, c6)
    t = spread(load_float(lower + a_row3))
    a7 = multiply_add(t, x, a7)
    b7 = multiply_add(t, y, b7)
    c7 = multiply_add(t, z, c7)
    a += a_next
    lower += a_next
    b += b_row
  }
  put(c, a0, k0)
  put(c + 64, b0, k0)
  put(c + 128, c0, k0)
  c += c_row
  put(c, a1, k0)
  put(c + 64, b1, k0)
  put(c + 128, c1, k0)
  c += c_row
  put(c, a2, k0)
  put(c + 64, b2, k0)
  put(c + 128, c2, k0)
  c += c_row
  put(c, a3, k0)
  put(c + 64, b3, k0)
  put(c + 128, c3, k0)
  c += c_row
  put(c, a4, k0)
  put(c + 64, b4, k0)
  put(c + 128, c4, k0)
  c += c_row
  put(c, a5, k0)
  put(c + 64, b5, k0)
  put(c + 128, c5, k0)
  c += c_row
  put(c, a6, k0)
  put(c + 64, b6, k0)
  put(c + 128, c6, k0)
  c += c_row
  put(c, a7, k0)
  put(c + 64, b7, k0)
  put(c + 128, c7, k0)
}

# The same for 8 rows with 1 vector each.
fn narrow_8(m, a, a_row, a_next, b, b_row, c, c_row, k0) {
  a0 = spread(to_float(0))
  a1 = a0
  a2 = a0
  a3 = a0
  a4 = a0
  a5 = a0
  a6 = a0
  a7 = a0
  a_row3 = 3 * a_row
  lower = a + 4 * a_row
  stop = b + b_row * m
  while b < stop {
    x = load_vector(b)
    t = spread(load_float(a))
    a0 = multiply_add(t, x, a0)
    t = spread(load_float(a + a_row))
    a1 = multiply_add(t, x, a1)
    t = spread(load_float(a + 2 * a_row))
    a2 = multiply_add(t, x, a2)
    t = spread(load_float(a + a_row3))
    a3 = multiply_add(t, x, a3)
    t = spread(load_float(lower))
    a4 = multiply_add(t, x, a4)
    t = spread(load_float(lower + a_row))
    a5 = multiply_add(t, x, a5)
    t = spread(load_float(lower + 2 * a_row))
    a6 = multiply_add(t, x, a6)
    t = spread(load_float(lower + a_row3))
    a7 = multiply_add(t, x, a7)
    a += a_next
    lower += a_next
    b += b_row
  }
  put(c, a0, k0)
  c += c_row
  put(c, a1, k0)
  c += c_row
  put(c, a2, k0)
  c += c_row
  put(c, a3, k0)
  c += c_row
  put(c, a4, k0)
  c += c_row
  put(c, a5, k0)
  c += c_row
  put(c, a6, k0)
  c += c_row
  put(c, a7, k0)
}

# The same for 6 rows with 2 vectors each.
fn kernel_4(m, a, a_row, a_next, b, b_row, c, c_row, k0) {
  a0 = spread(to_float(0))
  a1 = a0
  a2 = a0
  a3 = a0
  a4 = a0
  a5 = a0
  b0 = a0
  b1 = a0
  b2 = a0
  b3 = a0
  b4 = a0
  b5 = a0
  lower = a + 3 * a_row
  stop = b + b_row * m
  while b < stop {
    x = load_vector(b)
    y = load_vector(b + 32)
    t = spread(load_float(a))
    a0 = multiply_add(t, x, a0)
    b0 = multiply_add(t, y, b0)
    t = spread(load_float(a + a_row))
    a1 = multiply_add(t, x, a1)
    b1 = multiply_add(t, y, b1)
    t = spread(load_float(a + 2 * a_row))
    a2 = multiply_add(t, x, a2)
    b2 = multiply_add(t, y, b2)
    t = spread(load_float(lower))
    a3 = multiply_add(t, x, a3)
    b3 = multiply_add(t, y, b3)
    t = spread(load_float(lower + a_row))
    a4 = multiply_add(t, x, a4)
    b4 = multiply_add(t, y, b4)
    t = spread(load_float(lower + 2 * a_row))
    a5 = multiply_add(t, x, a5)
    b5 = multiply_add(t, y, b5)
    a += a_next
    lower += a_next
    b += b_row
  }
  put(c, a0, k0)
  put(c + 32, b0, k0)
  c += c_row
  put(c, a1, k0)
  put(c + 32, b1, k0)
  c += c_row
  put(c, a2, k0)
  put(c + 32, b2, k0)
  c += c_row
  put(c, a3, k0)
  put(c + 32, b3, k0)
  c += c_row
  put(c, a4, k0)
  put(c + 32, b4, k0)
  c += c_row
  put(c, a5, k0)
  put(c + 32, b5, k0)
}

# The same for 4 rows with 2 vectors each.
fn kernel_2(m, a, a_row, a_next, b, b_row, c, c_row, k0) {
  a0 = spread(to_float(0))
  a1 = a0
  a2 = a0
  a3 = a0
  b0 = a0
  b1 = a0
  b2 = a0
  b3 = a0
  a_row3 = 3 * a_row
  stop = b + b_row * m
  while b < stop {
    x = load_vector(b)
    y = load_vector(b + 16)
    t = spread(load_float(a))
    a0 = a0 + t * x
    b0 = b0 + t * y
    t = spread(load_float(a + a_row))
    a1 = a1 + t * x
    b1 = b1 + t * y
    t = spread(load_float(a + 2 * a_row))
    a2 = a2 + t * x
    b2 = b2 + t * y
    t = spread(load_float(a + a_row3))
    a3 = a3 + t * x
    b3 = b3 + t * y
    a += a_next
    b += b_row
  }
  put(c, a0, k0)
  put(c + 16, b0, k0)
  c += c_row
  put(c, a1, k0)
  put(c + 16, b1, k0)
  c += c_row
  put(c, a2, k0)
  put(c + 16, b2, k0)
  c += c_row
  put(c, a3, k0)
  put(c + 16, b3, k0)
}

# out[j] += x[1] y[1][j] + x[2] y[2][j] + …, for n rows of y, y_row bytes
# apart, with p numbers each. The numbers of x are x_next bytes apart.
fn add_rows(out, p, x, x_next, y, y_row, n) {
  k = 0
  while k + 4 <= n {
    a = spread(load_float(x))
    b = spread(load_float(x + x_next))
    c = spread(load_float(x + 2 * x_next))
    d = spread(load_float(x + 3 * x_next))
    y2 = y + 2 * y_row
    i = 0
    whole = 8 * bit_and(p, -LANES)
    while i < whole {
      v = multiply_add(a, load_vector(y + i), load_vector(out + i))
      v = multiply_add(b, load_vector(y + y_row + i), v)
      v = multiply_add(c, load_vector(y2 + i), v)
      store_vector(out + i, multiply_add(d, load_vector(y2 + y_row + i), v))
      i += WIDE
    }
    while i < 8 * p {
      s = multiply_add(load_float(x), load_float(y + i), load_float(out + i))
      s = multiply_add(load_float(x + x_next), load_float(y + y_row + i), s)
      s = multiply_add(load_float(x + 2 * x_next), load_float(y2 + i), s)
      s = multiply_add(load_float(x + 3 * x_next), load_float(y2 + y_row + i), s)
      store_float(out + i, s)
      i += 8
    }
    x += 4 * x_next
    y += 4 * y_row
    k += 4
  }
  while k < n {
    a = spread(load_float(x))
    i = 0
    whole = 8 * bit_and(p, -LANES)
    while i < whole {
      store_vector(out + i, multiply_add(a, load_vector(y + i), load_vector(out + i)))
      i += WIDE
    }
    while i < 8 * p {
      store_float(out + i, multiply_add(load_float(x), load_float(y + i), load_float(out + i)))
      i += 8
    }
    x += x_next
    y += y_row
    k += 1
  }
}
