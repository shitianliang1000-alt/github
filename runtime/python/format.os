# raw
# Values written in the form that a program asks for: format(v, "08.2f"),
# "{:>10}".format(v), f"{v:,}" and "%5.1f" % v.

import "../core"
import "../decimal"
import "../numbers"
import "arith"
import "bytes"
import "calls"
import "dicts"
import "errors"
import "kinds"
import "ops"
import "show"
import "texts"
import "types"

# What a format says: [[fill]align][sign][z][#][0][width][,_][.precision][type]
var FILL = 0
var ALIGN = 0
var SIGN = 0
var NO_MINUS_ZERO = 0
var ALT = 0
var WIDTH = 0
var GROUP = 0
var PRECISION = 0
var TYPE = 0

let LEFT = 60
let RIGHT = 62
let MIDDLE = 94
let INSIDE = 61
let NOT_THERE = -1

fn is_align(c) {
  return c == LEFT or c == RIGHT or c == MIDDLE or c == INSIDE
}

# Reads a format for the value v, with the type and the side that are usual
# for it.
fn read(spec, v, type, align) {
  p = texts.chars(spec)
  end = p + 4 * texts.size(spec)
  FILL = 32
  ALIGN = align
  SIGN = 0
  NO_MINUS_ZERO = 0
  ALT = 0
  WIDTH = NOT_THERE
  GROUP = 0
  PRECISION = NOT_THERE
  TYPE = type
  own_fill = false
  own_align = false
  if p + 8 <= end {
    if is_align(load32(p + 4)) {
      FILL = load32(p)
      ALIGN = load32(p + 4)
      own_fill = true
      own_align = true
      p += 8
    }
  }
  if not own_align and p < end {
    if is_align(load32(p)) {
      ALIGN = load32(p)
      own_align = true
      p += 4
    }
  }
  if p < end {
    c = load32(p)
    if c == 43 or c == 45 or c == 32 {
      SIGN = c
      p += 4
    }
  }
  if p < end {
    if load32(p) == 122 {
      NO_MINUS_ZERO = 1
      p += 4
    }
  }
  if p < end {
    if load32(p) == 35 {
      ALT = 1
      p += 4
    }
  }
  if p < end and not own_fill {
    if load32(p) == 48 {
      FILL = 48
      if not own_align and align == RIGHT {
        ALIGN = INSIDE
      }
      p += 4
    }
  }
  q = p
  WIDTH = 0
  while p < end {
    d = load32(p) - 48
    if not below(d, 10) {
      break
    }
    WIDTH = add_digit(WIDTH, d)
    p += 4
  }
  if p == q {
    WIDTH = NOT_THERE
  }
  if p < end {
    if load32(p) == 44 {
      GROUP = 44
      p += 4
    }
  }
  if p < end {
    if load32(p) == 95 {
      if GROUP != 0 {
        errors.value_error("Cannot specify both ',' and '_'.")
      }
      GROUP = 95
      p += 4
    }
  }
  if p < end {
    if load32(p) == 44 and GROUP == 95 {
      errors.value_error("Cannot specify both ',' and '_'.")
    }
  }
  if p < end {
    if load32(p) == 46 {
      p += 4
      q = p
      PRECISION = 0
      while p < end {
        d = load32(p) - 48
        if not below(d, 10) {
          break
        }
        PRECISION = add_digit(PRECISION, d)
        p += 4
      }
      if p == q {
        errors.value_error("Format specifier missing precision")
      }
    }
  }
  if p + 4 < end {
    sb = core.sb_new()
    texts.add(sb, "Invalid format specifier '")
    texts.add(sb, spec)
    texts.add(sb, "' for object of type '")
    texts.add(sb, types.name_of(v))
    texts.add(sb, "'")
    errors.value_error(texts.done(sb))
  }
  if p < end {
    TYPE = load32(p)
  }
  if GROUP != 0 {
    c = TYPE
    hex = c == 98 or c == 111 or c == 120 or c == 88
    if not (hex and GROUP == 95 or c == 100 or c == 0 or c == 37 or c >= 101 and c <= 103 or c >= 69 and c <= 71) {
      sb = core.sb_new()
      texts.add(sb, "Cannot specify '")
      core.sb_char(sb, GROUP)
      texts.add(sb, "' with '")
      add_code(sb, c)
      texts.add(sb, "'.")
      errors.value_error(texts.done(sb))
    }
  }
}

fn add_digit(n, d) {
  if n > 922337203685477579 {
    errors.value_error("Too many decimal digits in format string")
  }
  return n * 10 + d
}

fn add_code(sb, c) {
  if c > 32 and c < 128 {
    core.sb_char(sb, c)
  } else {
    texts.add(sb, "\\x")
    show.add_in_base(sb, core.small(c), 16, 0)
  }
}

fn unknown(v) {
  sb = core.sb_new()
  texts.add(sb, "Unknown format code '")
  add_code(sb, TYPE)
  texts.add(sb, "' for object of type '")
  texts.add(sb, types.name_of(v))
  texts.add(sb, "'")
  errors.value_error(texts.done(sb))
}

# ---------------------------------------------------------------- one value

# format(v, spec)
fn value(v, spec) {
  if texts.size(spec) == 0 and types.kind(v) != kinds.INSTANCE {
    return show.text(v)
  }
  sb = core.sb_new()
  add(sb, v, spec)
  return texts.done(sb)
}

# What f"\{v}" adds.
fn add_plain(sb, v) {
  if types.kind(v) == kinds.INSTANCE {
    add(sb, v, "")
    return 0
  }
  show.add_text(sb, v)
}

fn add(sb, v, spec) {
  x = v
  if types.kind(v) == kinds.INSTANCE {
    f = ops.own_method(types.of(v), "__format__")
    if f != kinds.MISSING {
      r = ops.call_own1(f, v, spec)
      if not texts.is_text(types.inside(r)) {
        errors.fail_for("__format__ must return a str, not ", r, "")
      }
      texts.add(sb, types.inside(r))
      return 0
    }
    if texts.size(spec) == 0 {
      show.add_text(sb, v)
      return 0
    }
    x = types.inside(v)
  }
  if texts.size(spec) == 0 {
    show.add_text(sb, v)
    return 0
  }
  if texts.is_text(x) {
    add_formatted_text(sb, x, spec, v)
    return 0
  }
  n = arith.number(x)
  if n == kinds.MISSING {
    f = types.find(types.of(v), "__format__")
    if types.kind(f) == kinds.BUILTIN {
      texts.add(sb, calls.call2(f, v, spec))
      return 0
    }
    errors.fail_for("unsupported format string passed to ", v, ".__format__")
  }
  if arith.is_complex(n) {
    read(spec, v, 0, RIGHT)
    add_complex(sb, n, v)
    return 0
  }
  if core.is_float(n) {
    read(spec, v, 0, RIGHT)
    add_point(sb, arith.point(n), v)
    return 0
  }
  read(spec, v, 100, RIGHT)
  c = TYPE
  if c == 37 or c >= 101 and c <= 103 or c >= 69 and c <= 71 {
    add_point(sb, arith.point(n), v)
    return 0
  }
  add_whole(sb, n, v)
}

fn add_formatted_text(sb, t, spec, v) {
  read(spec, v, 115, LEFT)
  if TYPE != 115 {
    unknown(v)
  }
  if SIGN == 32 {
    errors.value_error("Space not allowed in string format specifier")
  }
  if SIGN != 0 {
    errors.value_error("Sign not allowed in string format specifier")
  }
  if NO_MINUS_ZERO == 1 {
    errors.value_error("Negative zero coercion (z) not allowed in string format specifier")
  }
  if ALT == 1 {
    errors.value_error("Alternate form (#) not allowed in string format specifier")
  }
  if ALIGN == INSIDE {
    errors.value_error("'=' alignment not allowed in string format specifier")
  }
  n = texts.size(t)
  if PRECISION >= 0 and PRECISION < n {
    n = PRECISION
  }
  pad(sb, texts.chars(t), n, FILL, ALIGN, WIDTH)
}

fn add_fill(sb, c, n) {
  while n > 0 {
    core.sb_char(sb, c)
    n -= 1
  }
}

# n characters at p, with others around them until there are enough.
fn pad(sb, p, n, fill, align, width) {
  more = width - n
  if more <= 0 {
    core.sb_chars(sb, p, n)
    return 0
  }
  before = 0
  if align == RIGHT or align == INSIDE {
    before = more
  } else if align == MIDDLE {
    before = more / 2
  }
  add_fill(sb, fill, before)
  core.sb_chars(sb, p, n)
  add_fill(sb, fill, more - before)
}

# ---------------------------------------------------------------- laying out numbers

# A number: its sign (a character, or 0), a prefix like 0x, and n characters
# at p, of which the first `whole` are digits that may be grouped.
fn lay_out(sb, sign, prefix, p, n, whole, group, size, fill, align, width) {
  other = n - whole
  if sign != 0 {
    other += 1
  }
  if prefix != 0 {
    other += texts.size(prefix)
  }
  least = 0
  if fill == 48 and align == INSIDE {
    least = width - other
  }
  # The digits from the last one to the first.
  room = whole
  if least > room {
    room = least
  }
  t = core.alloc(8 * room + 16)
  k = 0
  left = whole
  if group == 0 {
    while left > 0 {
      left -= 1
      store32(t + 4 * k, load32(p + 4 * left))
      k += 1
    }
    while k < least {
      store32(t + 4 * k, 48)
      k += 1
    }
  } else {
    while true {
      j = 0
      many = left
      if least > many {
        many = least
      }
      if many < 1 {
        many = 1
      }
      if many > size {
        many = size
      }
      if left == 0 and least <= 0 {
        many = 0
      }
      while j < many {
        c = 48
        if left > 0 {
          left -= 1
          c = load32(p + 4 * left)
        }
        store32(t + 4 * k, c)
        k += 1
        j += 1
      }
      least -= many
      if left <= 0 and least <= 0 {
        break
      }
      least -= 1
      store32(t + 4 * k, group)
      k += 1
    }
  }
  more = width - other - k
  before = 0
  middle = 0
  if more > 0 {
    if align == RIGHT {
      before = more
    } else if align == MIDDLE {
      before = more / 2
    } else if align == INSIDE {
      middle = more
    }
    more -= before + middle
  }
  add_fill(sb, fill, before)
  if sign != 0 {
    core.sb_char(sb, sign)
  }
  if prefix != 0 {
    texts.add(sb, prefix)
  }
  add_fill(sb, fill, middle)
  while k > 0 {
    k -= 1
    core.sb_char(sb, load32(t + 4 * k))
  }
  core.sb_chars(sb, p + 4 * whole, n - whole)
  add_fill(sb, fill, more)
}

fn sign_for(minus) {
  if minus {
    return 45
  }
  if SIGN == 43 or SIGN == 32 {
    return SIGN
  }
  return 0
}

fn add_whole(sb, n, v) {
  c = TYPE
  if PRECISION != NOT_THERE {
    errors.value_error("Precision not allowed in integer format specifier")
  }
  if NO_MINUS_ZERO == 1 {
    errors.value_error("Negative zero coercion (z) not allowed in integer format specifier")
  }
  if c == 99 {
    if SIGN != 0 {
      errors.value_error("Sign not allowed with integer format specifier 'c'")
    }
    if ALT == 1 {
      errors.value_error("Alternate form (#) not allowed with integer format specifier 'c'")
    }
    x = -1
    if bit_and(n, 1) == 1 {
      x = core.untag(n)
    }
    if not below(x, 0x110000) {
      errors.fail(kinds.OVERFLOW_ERROR, "%c arg not in range(0x110000)")
    }
    pad(sb, texts.chars(texts.one(x)), 1, FILL, ALIGN, WIDTH)
    return 0
  }
  b = core.sb_new()
  prefix = 0
  size = 3
  if c == 100 or c == 110 {
    show.add_whole(b, arith.absolute(n))
  } else {
    size = 4
    if c == 98 {
      show.add_in_base(b, n, 2, 0)
      prefix = "0b"
    } else if c == 111 {
      show.add_in_base(b, n, 8, 0)
      prefix = "0o"
    } else if c == 120 {
      show.add_in_base(b, n, 16, 0)
      prefix = "0x"
    } else if c == 88 {
      show.add_in_base(b, n, 16, 1)
      prefix = "0X"
    } else {
      unknown(v)
    }
    if ALT == 0 {
      prefix = 0
    }
  }
  t = texts.done(b)
  k = texts.size(t)
  lay_out(sb, sign_for(arith.compare(n, kinds.ZERO) < 0), prefix, texts.chars(t), k, k, GROUP, size, FILL, ALIGN, WIDTH)
}

# ---------------------------------------------------------------- numbers with a point

fn add_point(sb, b, v) {
  t = point_text(b, v)
  p = texts.chars(t)
  n = texts.size(t)
  whole = 0
  while whole < n {
    if not below(load32(p + 4 * whole) - 48, 10) {
      break
    }
    whole += 1
  }
  minus = b < 0 and not arith.is_nan(b)
  if minus and NO_MINUS_ZERO == 1 {
    if is_all_zero(p, n) {
      minus = false
    }
  }
  lay_out(sb, sign_for(minus), 0, p, n, whole, GROUP, 3, FILL, ALIGN, WIDTH)
}

fn is_all_zero(p, n) {
  for i in 0..<n {
    c = load32(p + 4 * i)
    if below(c - 49, 9) {
      return false
    }
    if c == 101 or c == 69 {
      return true
    }
    if c == 105 {
      return false
    }
  }
  return true
}

# The digits as the format wants them, without a sign.
fn point_text(b, v) {
  c = TYPE
  precision = PRECISION
  b = bit_and(b, arith.ALL_BUT_SIGN)
  sb = core.sb_new()
  if c == 0 {
    if precision == NOT_THERE {
      show.add_point(sb, b, 1)
      return texts.done(sb)
    }
    add_digits(sb, b, 103, precision, ALT, 1)
    return texts.done(sb)
  }
  if precision == NOT_THERE {
    precision = 6
  }
  if c == 37 {
    b = bits(as_float(b) * 100.0)
    add_digits(sb, b, 102, precision, ALT, 0)
    core.sb_char(sb, 37)
    return texts.done(sb)
  }
  if c == 110 {
    c = 103
  }
  if not (c >= 101 and c <= 103 or c >= 69 and c <= 71) {
    unknown(v)
  }
  add_digits(sb, b, c, precision, ALT, 0)
  return texts.done(sb)
}

# The digits of a number that is not below 0, as e, f or g (or E, F, G)
# would write it; with `dot` a whole number gets .0 in the form g.
fn add_digits(sb, b, c, precision, alt, dot) {
  large = c < 97
  if large {
    c += 32
  }
  if arith.is_nan(b) or arith.is_infinite(b) {
    if arith.is_nan(b) {
      if large {
        texts.add(sb, "NAN")
      } else {
        texts.add(sb, "nan")
      }
    } else if large {
      texts.add(sb, "INF")
    } else {
      texts.add(sb, "inf")
    }
    return 0
  }
  if precision > 2147483647 {
    errors.value_error("precision too big")
  }
  if c == 102 {
    decimal.fixed(b, precision)
    add_places(sb, precision, alt)
    return 0
  }
  if c == 101 {
    decimal.exact(b, precision + 1)
    add_with_power(sb, precision, alt, large)
    return 0
  }
  if precision == 0 {
    precision = 1
  }
  decimal.exact(b, precision)
  point = decimal.POINT
  if decimal.COUNT == 0 {
    point = 1
  }
  digits = decimal.COUNT
  while digits > 0 {
    if decimal.digit(digits - 1) != 0 {
      break
    }
    digits -= 1
  }
  if alt == 1 {
    digits = precision
  }
  if point <= -4 or point > precision - dot {
    places = digits - 1
    if places < 0 {
      places = 0
    }
    add_with_power(sb, places, alt, large)
    return 0
  }
  places = digits - point
  if places < dot {
    places = dot
  }
  add_places(sb, places, alt)
}

# The digits that decimal.os has found, as 123.45 with some places.
fn add_places(sb, places, alt) {
  point = decimal.POINT
  if decimal.COUNT == 0 or point < 1 {
    core.sb_char(sb, 48)
  } else {
    for i in 0..<point {
      core.sb_char(sb, 48 + decimal.digit(i))
    }
  }
  if places > 0 or alt == 1 {
    core.sb_char(sb, 46)
  }
  for i in 0..<places {
    if decimal.COUNT == 0 {
      core.sb_char(sb, 48)
    } else {
      core.sb_char(sb, 48 + decimal.digit(point + i))
    }
  }
}

# The same as 1.2345e+02.
fn add_with_power(sb, places, alt, large) {
  k = decimal.POINT - 1
  if decimal.COUNT == 0 {
    k = 0
  }
  core.sb_char(sb, 48 + decimal.digit(0))
  if places > 0 or alt == 1 {
    core.sb_char(sb, 46)
  }
  for i in 0..<places {
    core.sb_char(sb, 48 + decimal.digit(1 + i))
  }
  if large {
    core.sb_char(sb, 69)
  } else {
    core.sb_char(sb, 101)
  }
  if k < 0 {
    core.sb_char(sb, 45)
    k = 0 - k
  } else {
    core.sb_char(sb, 43)
  }
  if k < 10 {
    core.sb_char(sb, 48)
  }
  core.sb_int(sb, k)
}

fn add_complex(sb, n, v) {
  if FILL == 48 {
    errors.value_error("Zero padding is not allowed in complex format specifier")
  }
  if ALIGN == INSIDE {
    errors.value_error("'=' alignment flag is not allowed in complex format specifier")
  }
  re = load(n + 8)
  im = load(n + 16)
  b = core.sb_new()
  brackets = false
  usual = TYPE == 0
  c = TYPE
  if c == 0 {
    brackets = re != 0
  }
  fill = FILL
  align = ALIGN
  width = WIDTH
  WIDTH = 0
  if brackets {
    core.sb_char(b, 40)
  }
  if not usual or re != 0 {
    add_part(b, re, v, usual)
    SIGN = 43
  }
  add_part(b, im, v, usual)
  core.sb_char(b, 106)
  if brackets {
    core.sb_char(b, 41)
  }
  t = texts.done(b)
  pad(sb, texts.chars(t), texts.size(t), fill, align, width)
}

fn add_part(sb, b, v, usual) {
  if usual and PRECISION == NOT_THERE {
    x = core.sb_new()
    show.add_point(x, bit_and(b, arith.ALL_BUT_SIGN), 0)
    add_done_part(sb, b, texts.done(x))
    return 0
  }
  if usual {
    x = core.sb_new()
    add_digits(x, bit_and(b, arith.ALL_BUT_SIGN), 103, PRECISION, ALT, 0)
    add_done_part(sb, b, texts.done(x))
    return 0
  }
  if TYPE == 37 {
    unknown(v)
  }
  add_done_part(sb, b, point_text(b, v))
}

fn add_done_part(sb, b, t) {
  p = texts.chars(t)
  n = texts.size(t)
  whole = 0
  while whole < n {
    if not below(load32(p + 4 * whole) - 48, 10) {
      break
    }
    whole += 1
  }
  lay_out(sb, sign_for(b < 0 and not arith.is_nan(b)), 0, p, n, whole, GROUP, 3, 32, RIGHT, 0)
}

# ---------------------------------------------------------------- "…\{}…".format(…)

# Where numbering is: -1 not yet, -2 with own numbers, otherwise the next.
var NEXT = 0

fn b_format(t, args, named) {
  old = NEXT
  NEXT = -1
  sb = core.sb_new()
  fill_in(sb, texts.chars(t), texts.chars(t) + 4 * texts.size(t), args, named, 2)
  NEXT = old
  return texts.done(sb)
}

fn b_format_map(t, named) {
  return b_format(t, errors.tuple(0), named)
}

fn fill_in(sb, p, end, args, named, depth) {
  if depth <= 0 {
    errors.value_error("Max string recursion exceeded")
  }
  while p < end {
    c = load32(p)
    if c != 123 and c != 125 {
      q = p
      while q < end {
        c = load32(q)
        if c == 123 or c == 125 {
          break
        }
        q += 4
      }
      core.sb_chars(sb, p, (q - p) / 4)
      p = q
      continue
    }
    p += 4
    if p < end {
      if load32(p) == c {
        core.sb_char(sb, c)
        p += 4
        continue
      }
    }
    if c == 125 {
      errors.value_error("Single '}' encountered in format string")
    }
    if p == end {
      errors.value_error("Single '\{' encountered in format string")
    }
    p = field(sb, p, end, args, named, depth)
  }
}

# One field, from after its bracket on: where it ends.
fn field(sb, p, end, args, named, depth) {
  # The name goes to the first : or !, or the bracket that ends it.
  q = p
  while q < end {
    c = load32(q)
    if c == 58 or c == 33 or c == 125 {
      break
    }
    if c == 123 {
      errors.value_error("unexpected '\{' in field name")
    }
    q += 4
    if c == 91 {
      while q < end {
        if load32(q) == 93 {
          break
        }
        q += 4
      }
    }
  }
  if q >= end {
    errors.value_error("expected '}' before end of string")
  }
  name_end = q
  c = load32(q)
  q += 4
  how = 0
  if c == 33 {
    if q >= end {
      errors.value_error("end of string while looking for conversion specifier")
    }
    how = load32(q)
    q += 4
    if q >= end {
      errors.value_error("unmatched '\{' in format spec")
    }
    c = load32(q)
    q += 4
    if c != 58 and c != 125 {
      errors.value_error("expected ':' after conversion specifier")
    }
  }
  a = q
  b = q
  nested = false
  if c == 58 {
    open = 1
    while q < end {
      c = load32(q)
      if c == 123 {
        open += 1
        nested = true
      } else if c == 125 {
        open -= 1
        if open == 0 {
          break
        }
      }
      q += 4
    }
    if q >= end {
      errors.value_error("unmatched '\{' in format spec")
    }
    b = q
    q += 4
  }
  v = field_value(p, name_end, args, named)
  if how != 0 {
    v = converted(v, how)
  }
  spec = ""
  if nested {
    inner = core.sb_new()
    fill_in(inner, a, b, args, named, depth - 1)
    spec = texts.done(inner)
  } else if b > a {
    spec = texts.from(a, (b - a) / 4)
  }
  add(sb, v, spec)
  return q
}

fn converted(v, how) {
  if how == 114 {
    return show.repr(v)
  }
  if how == 115 {
    return show.text(v)
  }
  if how == 97 {
    return show.b_ascii(v)
  }
  sb = core.sb_new()
  if how > 32 and how < 127 {
    texts.add(sb, "Unknown conversion specifier ")
    core.sb_char(sb, how)
  } else {
    texts.add(sb, "Unknown conversion specifier \\x")
    show.add_in_base(sb, core.small(how), 16, 0)
  }
  errors.value_error(texts.done(sb))
}

fn whole_from(p, end) {
  if p >= end {
    return -1
  }
  n = 0
  while p < end {
    d = load32(p) - 48
    if not below(d, 10) {
      return -1
    }
    n = add_digit(n, d)
    p += 4
  }
  return n
}

# The value for 0.name[key] and so on.
fn field_value(p, end, args, named) {
  q = p
  while q < end {
    c = load32(q)
    if c == 46 or c == 91 {
      break
    }
    q += 4
  }
  v = kinds.MISSING
  n = whole_from(p, q)
  if n >= 0 or p == q {
    if p == q {
      if NEXT == -2 {
        errors.value_error("cannot switch from manual field specification to automatic field numbering")
      }
      if NEXT == -1 {
        NEXT = 0
      }
      n = NEXT
      NEXT += 1
    } else {
      if NEXT >= 0 {
        errors.value_error("cannot switch from automatic field numbering to manual field specification")
      }
      NEXT = -2
    }
    if n >= load32(args + 4) {
      sb = core.sb_new()
      texts.add(sb, "Replacement index ")
      core.sb_int(sb, n)
      texts.add(sb, " out of range for positional args tuple")
      errors.fail(kinds.INDEX_ERROR, texts.done(sb))
    }
    v = load(args + 8 + 8 * n)
  } else {
    name = texts.from(p, (q - p) / 4)
    if types.kind(named) == kinds.DICT {
      v = dicts.get(named, name)
      if v == kinds.MISSING {
        dicts.fail_key(name)
      }
    } else {
      v = ops.item(named, name)
    }
  }
  while q < end {
    c = load32(q)
    q += 4
    a = q
    if c == 46 {
      while q < end {
        c = load32(q)
        if c == 46 or c == 91 {
          break
        }
        q += 4
      }
      if q == a {
        errors.value_error("Empty attribute in format string")
      }
      v = types.get(v, types.intern(texts.from(a, (q - a) / 4)))
    } else if c == 91 {
      while q < end {
        if load32(q) == 93 {
          break
        }
        q += 4
      }
      if q >= end {
        errors.value_error("Missing ']' in format string")
      }
      if q == a {
        errors.value_error("Empty attribute in format string")
      }
      n = whole_from(a, q)
      if n >= 0 {
        v = ops.item(v, core.small(n))
      } else {
        v = ops.item(v, texts.from(a, (q - a) / 4))
      }
      q += 4
    } else {
      errors.value_error("Only '.' or '[' may follow ']' in format field specifier")
    }
  }
  return v
}

# ---------------------------------------------------------------- "…%d…" % v

let MINUS = 1
let PLUS = 2
let SPACE = 4
let HASH = 8
let ZERO = 16

# Which value is next, and how many there are; ONE when there is no tuple.
var VALUES = 0
var USED = 0
var MANY = 0
var SINGLE = 0

fn next_value() {
  if SINGLE != kinds.MISSING {
    if USED > 0 {
      errors.type_error("not enough arguments for format string")
    }
    USED = 1
    return SINGLE
  }
  if USED >= MANY {
    errors.type_error("not enough arguments for format string")
  }
  USED += 1
  return load(VALUES + 8 * USED)
}

fn percent(t, v) {
  return texts.done(percent_in(t, v, 0))
}

# With `in_bytes` 1 the result is going to be bytes, and %s takes bytes.
fn percent_in(t, v, in_bytes) {
  old_values = VALUES
  old_used = USED
  old_many = MANY
  old_single = SINGLE
  VALUES = 0
  USED = 0
  MANY = 0
  SINGLE = v
  x = types.inside(v)
  k = types.kind(x)
  if k == kinds.TUPLE {
    VALUES = x
    MANY = load32(x + 4)
    SINGLE = kinds.MISSING
  }
  mapping = kinds.MISSING
  if k == kinds.DICT or k == kinds.LIST or k == kinds.INSTANCE and types.special(v, "__getitem__") != kinds.MISSING {
    mapping = v
  }
  sb = core.sb_new()
  p = texts.chars(t)
  start = p
  end = p + 4 * texts.size(t)
  while p < end {
    q = p
    while q < end {
      if load32(q) == 37 {
        break
      }
      q += 4
    }
    core.sb_chars(sb, p, (q - p) / 4)
    p = q
    if p < end {
      p = one_percent(sb, p + 4, end, start, mapping, in_bytes)
    }
  }
  if SINGLE == kinds.MISSING {
    if USED < MANY {
      errors.type_error("not all arguments converted during string formatting")
    }
  } else if USED == 0 and mapping == kinds.MISSING {
    errors.type_error("not all arguments converted during string formatting")
  }
  VALUES = old_values
  USED = old_used
  MANY = old_many
  SINGLE = old_single
  return sb
}

fn star(v) {
  if v == kinds.MISSING {
    v = next_value()
  }
  n = arith.whole(v)
  if n == kinds.MISSING {
    errors.type_error("* wants int")
  }
  return ops.plain(n)
}

fn incomplete() {
  errors.value_error("incomplete format")
}

fn one_percent(sb, p, end, start, mapping, in_bytes) {
  v = kinds.MISSING
  if p < end {
    if load32(p) == 37 {
      core.sb_char(sb, 37)
      return p + 4
    }
    if load32(p) == 40 {
      if mapping == kinds.MISSING {
        errors.type_error("format requires a mapping")
      }
      open = 1
      p += 4
      a = p
      while p < end and open > 0 {
        c = load32(p)
        if c == 41 {
          open -= 1
        } else if c == 40 {
          open += 1
        }
        p += 4
      }
      if open > 0 {
        errors.value_error("incomplete format key")
      }
      key = texts.from(a, (p - a) / 4 - 1)
      if in_bytes == 1 {
        key = bytes.from_text(key)
      }
      v = ops.item(mapping, key)
      USED = 1
    }
  }
  flags = 0
  while p < end {
    c = load32(p)
    if c == 45 {
      flags = bit_or(flags, MINUS)
    } else if c == 43 {
      flags = bit_or(flags, PLUS)
    } else if c == 32 {
      flags = bit_or(flags, SPACE)
    } else if c == 35 {
      flags = bit_or(flags, HASH)
    } else if c == 48 {
      flags = bit_or(flags, ZERO)
    } else {
      break
    }
    p += 4
  }
  width = NOT_THERE
  # A value found by its name can only be the width or what is shown.
  taken = kinds.MISSING
  if p < end {
    if load32(p) == 42 {
      width = star(v)
      taken = v
      v = kinds.MISSING
      if width < 0 {
        flags = bit_or(flags, MINUS)
        width = 0 - width
      }
      p += 4
    } else {
      while p < end {
        d = load32(p) - 48
        if not below(d, 10) {
          break
        }
        if width < 0 {
          width = 0
        }
        width = add_digit(width, d)
        p += 4
      }
    }
  }
  precision = NOT_THERE
  if p < end {
    if load32(p) == 46 {
      precision = 0
      p += 4
      if p < end {
        if load32(p) == 42 {
          precision = star(v)
          if v != kinds.MISSING {
            taken = v
            v = kinds.MISSING
          }
          if precision < 0 {
            precision = 0
          }
          p += 4
        } else {
          while p < end {
            d = load32(p) - 48
            if not below(d, 10) {
              break
            }
            precision = add_digit(precision, d)
            p += 4
          }
        }
      }
    }
  }
  if p < end {
    c = load32(p)
    if c == 104 or c == 108 or c == 76 {
      p += 4
    }
  }
  if p >= end {
    incomplete()
  }
  c = load32(p)
  p += 4
  if v == kinds.MISSING {
    if taken != kinds.MISSING {
      errors.type_error("not enough arguments for format string")
    }
    v = next_value()
  }
  align = RIGHT
  if bit_and(flags, MINUS) != 0 {
    align = LEFT
  }
  if c == 115 or c == 114 or c == 97 or c == 98 and in_bytes == 1 {
    r = 0
    if in_bytes == 1 and c != 114 and c != 97 {
      r = bytes.for_percent(v, c)
    } else if c == 115 {
      r = show.text(v)
    } else if c == 114 and in_bytes == 0 {
      r = show.repr(v)
    } else {
      r = show.b_ascii(v)
    }
    n = texts.size(r)
    if precision >= 0 and precision < n {
      n = precision
    }
    pad(sb, texts.chars(r), n, 32, align, width)
    return p
  }
  if c == 99 {
    pad(sb, texts.chars(one_character(v, in_bytes)), 1, 32, align, width)
    return p
  }
  SIGN = 0
  if bit_and(flags, PLUS) != 0 {
    SIGN = 43
  } else if bit_and(flags, SPACE) != 0 {
    SIGN = 32
  }
  fill = 32
  if bit_and(flags, ZERO) != 0 {
    fill = 48
    if align == RIGHT {
      align = INSIDE
    } else {
      fill = 32
    }
  }
  if c == 100 or c == 105 or c == 117 or c == 111 or c == 120 or c == 88 {
    n = whole_for(v, c)
    b = core.sb_new()
    prefix = 0
    hash = bit_and(flags, HASH) != 0
    if c == 111 {
      show.add_in_base(b, n, 8, 0)
      if hash {
        prefix = "0o"
      }
    } else if c == 120 {
      show.add_in_base(b, n, 16, 0)
      if hash {
        prefix = "0x"
      }
    } else if c == 88 {
      show.add_in_base(b, n, 16, 1)
      if hash {
        prefix = "0X"
      }
    } else {
      show.add_whole(b, arith.absolute(n))
    }
    digits = texts.done(b)
    k = texts.size(digits)
    if precision > k {
      b = core.sb_new()
      add_fill(b, 48, precision - k)
      texts.add(b, digits)
      digits = texts.done(b)
      k = precision
    }
    lay_out(sb, sign_for(arith.compare(n, kinds.ZERO) < 0), prefix, texts.chars(digits), k, k, 0, 3, fill, align, width)
    return p
  }
  if c >= 101 and c <= 103 or c >= 69 and c <= 71 {
    n = arith.number(v)
    x = 0
    if n == kinds.MISSING or arith.is_complex(n) {
      f = types.special(v, "__float__")
      if f == kinds.MISSING {
        errors.fail_for("must be real number, not ", v, "")
      }
      x = arith.point(ops.call_own0(f, v))
    } else {
      x = arith.point(n)
    }
    if precision == NOT_THERE {
      precision = 6
    }
    b = core.sb_new()
    alt = 0
    if bit_and(flags, HASH) != 0 {
      alt = 1
    }
    add_digits(b, bit_and(x, arith.ALL_BUT_SIGN), c, precision, alt, 0)
    digits = texts.done(b)
    k = texts.size(digits)
    lay_out(sb, sign_for(x < 0 and not arith.is_nan(x)), 0, texts.chars(digits), k, k, 0, 3, fill, align, width)
    return p
  }
  sb = core.sb_new()
  texts.add(sb, "unsupported format character '")
  if c > 31 and c < 127 {
    core.sb_char(sb, c)
  } else {
    core.sb_char(sb, 63)
  }
  texts.add(sb, "' (0x")
  show.add_in_base(sb, core.small(c), 16, 0)
  texts.add(sb, ") at index ")
  core.sb_int(sb, (p - start) / 4 - 1)
  errors.value_error(texts.done(sb))
}

fn whole_for(v, c) {
  n = arith.whole(v)
  if n != kinds.MISSING {
    return n
  }
  x = arith.number(v)
  if x != kinds.MISSING and (c == 100 or c == 105 or c == 117) {
    if core.is_float(x) {
      return arith.truncated(arith.point(x))
    }
  }
  if c == 100 or c == 105 or c == 117 {
    f = types.special(v, "__int__")
    if f != kinds.MISSING {
      return ops.index(ops.call_own0(f, v))
    }
  }
  f = types.special(v, "__index__")
  if f != kinds.MISSING {
    return ops.index(v)
  }
  sb = core.sb_new()
  core.sb_char(sb, 37)
  core.sb_char(sb, c)
  if c == 100 or c == 105 or c == 117 {
    texts.add(sb, " format: a real number is required, not ")
  } else {
    texts.add(sb, " format: an integer is required, not ")
  }
  texts.add(sb, types.name_of(v))
  errors.type_error(texts.done(sb))
}

fn one_character(v, in_bytes) {
  x = types.inside(v)
  if in_bytes == 1 {
    return bytes.one_for_percent(x)
  }
  if texts.is_text(x) {
    if texts.size(x) == 1 {
      return x
    }
    errors.type_error("%c requires int or char")
  }
  n = arith.whole(x)
  if n == kinds.MISSING {
    errors.type_error("%c requires int or char")
  }
  k = -1
  if bit_and(n, 1) == 1 {
    k = core.untag(n)
  }
  if not below(k, 0x110000) {
    errors.fail(kinds.OVERFLOW_ERROR, "%c arg not in range(0x110000)")
  }
  return texts.one(k)
}
