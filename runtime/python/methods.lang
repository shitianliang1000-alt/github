# raw
# Methods of the built-in types that the operators and built-in functions of
# Python call by themselves: (5).__add__(3), or super().__getitem__(i) in a
# class made from list. And a few more of numbers.
#
# The first argument is the object itself, not an instance around it.

import "../core"
import "../numbers"
import "arith"
import "bytes"
import "calls"
import "dicts"
import "errors"
import "functions"
import "kinds"
import "lists"
import "loops"
import "ops"
import "show"
import "texts"
import "types"

# ---------------------------------------------------------------- operators

fn binary(op, a, b) {
  v = ops.result(op, types.inside(a), types.inside(b))
  if v == kinds.MISSING {
    return types.NOT_IMPLEMENTED
  }
  return v
}

fn add(a, b) {
  return binary(arith.ADD, a, b)
}

fn sub(a, b) {
  return binary(arith.SUB, a, b)
}

fn mul(a, b) {
  return binary(arith.MUL, a, b)
}

fn div(a, b) {
  return binary(arith.DIV, a, b)
}

fn floor(a, b) {
  return binary(arith.FLOOR, a, b)
}

fn modulo(a, b) {
  return binary(arith.MOD, a, b)
}

fn power(a, b) {
  return binary(arith.POW, a, b)
}

fn left(a, b) {
  return binary(arith.LEFT, a, b)
}

fn right(a, b) {
  return binary(arith.RIGHT, a, b)
}

fn both(a, b) {
  return binary(arith.AND, a, b)
}

fn either(a, b) {
  return binary(arith.OR, a, b)
}

fn differ(a, b) {
  return binary(arith.XOR, a, b)
}

fn r_add(a, b) {
  return binary(arith.ADD, b, a)
}

fn r_sub(a, b) {
  return binary(arith.SUB, b, a)
}

fn r_mul(a, b) {
  return binary(arith.MUL, b, a)
}

fn r_div(a, b) {
  return binary(arith.DIV, b, a)
}

fn r_floor(a, b) {
  return binary(arith.FLOOR, b, a)
}

fn r_modulo(a, b) {
  return binary(arith.MOD, b, a)
}

fn r_power(a, b) {
  return binary(arith.POW, b, a)
}

fn r_left(a, b) {
  return binary(arith.LEFT, b, a)
}

fn r_right(a, b) {
  return binary(arith.RIGHT, b, a)
}

fn r_both(a, b) {
  return binary(arith.AND, b, a)
}

fn r_either(a, b) {
  return binary(arith.OR, b, a)
}

fn r_differ(a, b) {
  return binary(arith.XOR, b, a)
}

# a += b for an object that changes itself.
fn into(op, a, b) {
  v = ops.change(op, a, types.inside(b), types.kind(a))
  if v == kinds.MISSING {
    return binary(op, a, b)
  }
  return v
}

fn i_add(a, b) {
  return into(arith.ADD, a, b)
}

fn i_sub(a, b) {
  return into(arith.SUB, a, b)
}

fn i_mul(a, b) {
  return into(arith.MUL, a, b)
}

fn i_both(a, b) {
  return into(arith.AND, a, b)
}

fn i_either(a, b) {
  return into(arith.OR, a, b)
}

fn i_differ(a, b) {
  return into(arith.XOR, a, b)
}

# ---------------------------------------------------------------- comparing

# Values with the same number here can be compared.
fn group(v) {
  if arith.number(v) != kinds.MISSING {
    return kinds.BIG
  }
  k = types.kind(v)
  if k == kinds.VIEW {
    return kinds.TEXT
  }
  if k == kinds.BYTEARRAY {
    return kinds.BYTES
  }
  if k == kinds.FROZENSET or k == kinds.KEYS or k == kinds.ITEMS {
    return kinds.SET
  }
  return k
}

fn compare(op, a, b) {
  b = types.inside(b)
  if a == b and op == ops.EQ {
    return kinds.TRUE
  }
  k = group(a)
  if k != group(b) or k == 0 {
    return types.NOT_IMPLEMENTED
  }
  if op != ops.EQ and op != ops.NE {
    if k == kinds.COMPLEX or k == kinds.DICT or k == kinds.RANGE {
      return types.NOT_IMPLEMENTED
    }
  }
  return core.truth(ops.relation(op, a, b))
}

fn eq(a, b) {
  return compare(ops.EQ, a, b)
}

fn ne(a, b) {
  return compare(ops.NE, a, b)
}

fn lt(a, b) {
  return compare(ops.LT, a, b)
}

fn le(a, b) {
  return compare(ops.LE, a, b)
}

fn gt(a, b) {
  return compare(ops.GT, a, b)
}

fn ge(a, b) {
  return compare(ops.GE, a, b)
}

# ---------------------------------------------------------------- items

fn set_item(o, i, v) {
  ops.set_item(o, i, v)
  return kinds.NONE
}

fn delete_item(o, i) {
  ops.delete_item(o, i)
  return kinds.NONE
}

fn contains(o, v) {
  return core.truth(ops.contains(v, o))
}

# What an iterator knows about how many values are left.
fn length_hint(it) {
  n = 0
  copy = core.alloc(48)
  mem_copy(copy, it, 48)
  while loops.next(copy) != kinds.MISSING {
    n += 1
  }
  return core.number(n)
}

# ---------------------------------------------------------------- functions

fn call(f, args, named) {
  return calls.call_all(f, args, named)
}

# What a function, a property … gives when it is looked up:
# f.__get__(o, type), or f.__get__(None, type) for the class itself
fn get(f, o, t) {
  if t == kinds.NONE {
    t = kinds.MISSING
  }
  k = types.kind(f)
  if o == kinds.NONE {
    if t == kinds.MISSING {
      errors.type_error("__get__(None, None) is invalid")
    }
    if k != kinds.CLASSMETHOD and k != kinds.STATICMETHOD {
      return f
    }
  } else if t == kinds.MISSING {
    t = types.of(o)
  }
  if k == kinds.UNBOUND {
    return types.bind(load(f + 8), o, t)
  }
  return types.bind(f, o, t)
}

fn instance_of(t, v) {
  return core.truth(types.is_part_of(types.of(v), t))
}

fn part_of(t, u) {
  if not types.is_type(u) {
    errors.type_error("issubclass() arg 1 must be a class")
  }
  return core.truth(types.is_part_of(u, t))
}

# dict.fromkeys(…)
fn from_keys(t, v, x) {
  if x == kinds.MISSING {
    x = kinds.NONE
  }
  d = kinds.MISSING
  if t == types.at(kinds.DICT_TYPE) {
    d = dicts.new()
  } else {
    d = calls.call0(t)
  }
  it = loops.iter(v)
  key = loops.next(it)
  while key != kinds.MISSING {
    ops.set_item(d, key, x)
    key = loops.next(it)
  }
  return d
}

# ---------------------------------------------------------------- numbers

fn bit_length(v) {
  return core.number(arith.length(arith.whole(v)))
}

fn bit_count(v) {
  n = arith.whole(v)
  if ops.is_so(ops.LT, n, kinds.ZERO) {
    n = arith.negate(n)
  }
  c = 0
  for i in 0..<arith.length(n) {
    c += arith.bit_at(n, i)
  }
  return core.number(c)
}

fn same_number(v) {
  return arith.number(v)
}

fn same_complex(v) {
  return arith.complex(load(v + 8), bit_xor(load(v + 16), arith.SIGN))
}

fn yes(v) {
  return kinds.TRUE
}

fn is_integer(v) {
  b = arith.point(v)
  if arith.is_nan(b) or arith.is_infinite(b) {
    return kinds.FALSE
  }
  return core.truth(as_float(arith.nearest_bits(b)) == as_float(b))
}

# (1.5).as_integer_ratio() is (3, 2).
fn ratio(v) {
  n = arith.whole(v)
  if n != kinds.MISSING {
    return errors.tuple2(n, kinds.ONE)
  }
  b = arith.point(v)
  if arith.is_nan(b) {
    errors.value_error("cannot convert NaN to integer ratio")
  }
  if arith.is_infinite(b) {
    errors.fail(kinds.OVERFLOW_ERROR, "cannot convert Infinity to integer ratio")
  }
  m = numbers.parts(b)
  k = numbers.POWER
  if m == 0 {
    return errors.tuple2(kinds.ZERO, kinds.ONE)
  }
  while bit_and(m, 1) == 0 and k < 0 {
    m = shift_right(m, 1)
    k += 1
  }
  top = core.number(m)
  low = kinds.ONE
  if k > 0 {
    top = arith.shift(top, k)
  } else {
    low = arith.shift(low, 0 - k)
  }
  return errors.tuple2(top, low)
}

fn whole_of(v) {
  return functions.b_int(v, kinds.MISSING)
}

fn floor_of(v) {
  n = arith.whole(v)
  if n != kinds.MISSING {
    return n
  }
  return arith.floored(arith.point(v))
}

fn ceil_of(v) {
  n = arith.whole(v)
  if n != kinds.MISSING {
    return n
  }
  return arith.raised(arith.point(v))
}

# (0.1).hex() is '0x1.999999999999ap-4'.
fn hex_of(v) {
  b = arith.point(v)
  if arith.is_nan(b) or arith.is_infinite(b) {
    return show.repr(v)
  }
  sb = core.sb_new()
  if b < 0 {
    texts.add(sb, "-")
  }
  e = bit_and(shift_right(b, 52), 2047)
  m = bit_and(b, arith.TWO_52 - 1)
  if e == 0 and m == 0 {
    texts.add(sb, "0x0.0p+0")
    return texts.done(sb)
  }
  if e == 0 {
    texts.add(sb, "0x0.")
    e = 1
  } else {
    texts.add(sb, "0x1.")
  }
  show.add_hex(sb, m, 13)
  texts.add(sb, "p")
  e -= 1023
  if e < 0 {
    texts.add(sb, "-")
    e = 0 - e
  } else {
    texts.add(sb, "+")
  }
  core.sb_int(sb, e)
  return texts.done(sb)
}

fn bad_hex() {
  errors.value_error("invalid hexadecimal floating-point string")
}

fn hex_digit(c) {
  if c >= 48 and c <= 57 {
    return c - 48
  }
  c = bit_or(c, 32)
  if c >= 97 and c <= 102 {
    return c - 87
  }
  return -1
}

# float.fromhex(text)
fn from_hex(t, v) {
  if not texts.is_text(types.inside(v)) {
    errors.type_error("bad argument type for built-in operation")
  }
  v = types.inside(v)
  p = texts.chars(v)
  end = p + 4 * texts.size(v)
  while p < end and core.is_space(load32(p)) {
    p += 4
  }
  while end > p and core.is_space(load32(end - 4)) {
    end -= 4
  }
  below = false
  if p < end {
    if load32(p) == 45 or load32(p) == 43 {
      below = load32(p) == 45
      p += 4
    }
  }
  if p == end {
    bad_hex()
  }
  c = bit_or(load32(p), 32)
  if c == 105 or c == 110 {
    # inf, infinity and nan
    return functions.b_float(v)
  }
  if p + 8 <= end {
    if load32(p) == 48 and bit_or(load32(p + 4), 32) == 120 {
      p += 8
    }
  }
  # The first digits that matter as a whole number, and the power of 2.
  m = 0
  power = 0
  some = false
  lost = 0
  point = false
  while p < end {
    c = load32(p)
    if c == 46 and not point {
      point = true
    } else {
      d = hex_digit(c)
      if d < 0 {
        break
      }
      some = true
      if m < shift_left(1, 58) {
        m = 16 * m + d
        if point {
          power -= 4
        }
      } else {
        lost = bit_or(lost, d)
        if not point {
          power += 4
        }
      }
    }
    p += 4
  }
  if not some {
    bad_hex()
  }
  if p < end {
    if bit_or(load32(p), 32) != 112 {
      bad_hex()
    }
    p += 4
    down = false
    if p < end {
      if load32(p) == 45 or load32(p) == 43 {
        down = load32(p) == 45
        p += 4
      }
    }
    if p == end {
      bad_hex()
    }
    e = 0
    while p < end {
      c = load32(p) - 48
      if c < 0 or c > 9 {
        bad_hex()
      }
      if e < 100000 {
        e = 10 * e + c
      }
      p += 4
    }
    if down {
      e = 0 - e
    }
    power += e
  }
  if m == 0 {
    power = 0
  }
  if lost != 0 {
    m = bit_or(m, 1)
  }
  b = numbers.rounded(m, power)
  if bit_and(b, arith.INFINITY) == arith.INFINITY {
    errors.fail(kinds.OVERFLOW_ERROR, "hexadecimal value too large to represent as a float")
  }
  if below {
    b = bit_xor(b, arith.SIGN)
  }
  x = core.pack(b)
  if t != types.at(kinds.FLOAT_TYPE) {
    return calls.call1(t, x)
  }
  return x
}

fn complex_of(v) {
  return functions.b_complex(v, kinds.MISSING)
}

fn round_of(v, digits) {
  return functions.b_round(v, digits)
}
