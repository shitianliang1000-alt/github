# raw
# The built-in functions of Python, as far as no other file has them.

import "../big"
import "../core"
import "../numbers"
import "arith"
import "bytes"
import "calls"
import "classes"
import "dicts"
import "errors"
import "files"
import "format"
import "kinds"
import "letters"
import "lists"
import "loops"
import "ops"
import "sets"
import "show"
import "texts"
import "trace"
import "types"

# ---------------------------------------------------------------- print

# print(…): the values are a tuple.
fn b_print(values, sep, end, file, flush) {
  if sep == kinds.MISSING {
    sep = kinds.NONE
  }
  if end == kinds.MISSING {
    end = kinds.NONE
  }
  if sep != kinds.NONE {
    if not texts.is_text(types.inside(sep)) {
      errors.fail_for("sep must be None or a string, not ", sep, "")
    }
  }
  if end != kinds.NONE {
    if not texts.is_text(types.inside(end)) {
      errors.fail_for("end must be None or a string, not ", end, "")
    }
  }
  if file == kinds.MISSING or file == kinds.NONE {
    file = files.STDOUT
    if file == kinds.NONE {
      return kinds.NONE
    }
  }
  n = load32(values + 4)
  for i in 0..<n {
    if i > 0 {
      if sep == kinds.NONE {
        put(file, " ")
      } else {
        put(file, types.inside(sep))
      }
    }
    put_value(file, load(values + 8 + 8 * i))
  }
  if end == kinds.NONE {
    put(file, "\n")
  } else {
    put(file, types.inside(end))
  }
  if flush != kinds.MISSING {
    if ops.truth(flush) {
      if types.kind(file) == kinds.FILE {
        files.m_flush(file)
      } else {
        calls.call0(types.get(file, "flush"))
      }
    }
  }
  return kinds.NONE
}

# print(v) and nothing more
fn print1(v) {
  if files.is_plain_output() {
    write_value(v)
    core.out_byte(10)
    end_of_line()
    return kinds.NONE
  }
  return b_print(errors.tuple1(v), kinds.NONE, kinds.NONE, kinds.NONE, kinds.MISSING)
}

fn end_of_line() {
  if core.BY_LINE == 1 {
    core.out_flush()
  }
}

# Writes a value to standard output as print does.
fn write_value(v) {
  if bit_and(v, 1) == 1 {
    n = core.untag(v)
    if n < 0 {
      core.out_byte(45)
      n = 0 - n
    }
    core.out_int(n)
    return 0
  }
  if texts.is_text(v) {
    texts.out(v)
    return 0
  }
  texts.out(show.text(v))
}

fn put(file, t) {
  if types.kind(file) == kinds.FILE {
    files.write_text(file, t)
    return 0
  }
  calls.call1(types.get(file, "write"), t)
}

fn put_value(file, v) {
  put(file, show.text(v))
}

# ---------------------------------------------------------------- input

fn b_input(prompt) {
  if prompt != kinds.MISSING {
    put(files.STDOUT, show.text(prompt))
  }
  files.flush_output()
  t = files.next_line(files.STDIN)
  if t == kinds.MISSING {
    errors.fail(kinds.EOF_ERROR, "EOF when reading a line")
  }
  n = texts.size(t)
  if n > 0 {
    if texts.at(t, n - 1) == 10 {
      return texts.part(t, 0, n - 1)
    }
  }
  return t
}

# ---------------------------------------------------------------- numbers

fn b_abs(v) {
  n = arith.number(v)
  if n == kinds.MISSING {
    f = types.special(v, "__abs__")
    if f != kinds.MISSING {
      return ops.call_own0(f, v)
    }
    errors.fail_for("bad operand type for abs(): '", v, "'")
  }
  if types.kind(v) == kinds.INSTANCE {
    f = ops.own_method(types.of(v), "__abs__")
    if f != kinds.MISSING {
      return ops.call_own0(f, v)
    }
  }
  if arith.is_complex(n) {
    return core.pack(arith.hypot(load(n + 8), load(n + 16)))
  }
  if core.is_float(n) {
    return core.pack(bit_and(arith.point(n), arith.ALL_BUT_SIGN))
  }
  return arith.absolute(n)
}

fn b_divmod(a, b) {
  x = arith.number(a)
  y = arith.number(b)
  if x == kinds.MISSING or y == kinds.MISSING or arith.is_complex(x) or arith.is_complex(y) {
    f = types.special(a, "__divmod__")
    if f != kinds.MISSING {
      r = ops.call_own1(f, a, b)
      if r != types.NOT_IMPLEMENTED {
        return r
      }
    }
    f = types.special(b, "__rdivmod__")
    if f != kinds.MISSING {
      r = ops.call_own1(f, b, a)
      if r != types.NOT_IMPLEMENTED {
        return r
      }
    }
    errors.fail5(kinds.TYPE_ERROR, "unsupported operand type(s) for divmod(): '", types.name_of(a), "' and '", types.name_of(b), "'")
  }
  if core.is_float(x) or core.is_float(y) {
    if arith.is_zero(y) {
      errors.fail(kinds.ZERO_DIVISION_ERROR, "float divmod()")
    }
    q = arith.floor_point(arith.point(x), arith.point(y))
    return errors.tuple2(core.pack(q), arith.modulo(x, y))
  }
  if y == kinds.ZERO {
    errors.fail(kinds.ZERO_DIVISION_ERROR, "integer division or modulo by zero")
  }
  q = arith.floor_whole(x, y)
  return errors.tuple2(q, arith.REST)
}

fn b_pow(a, b, m) {
  if m == kinds.MISSING or m == kinds.NONE {
    if arith.number(a) == kinds.MISSING or arith.number(b) == kinds.MISSING {
      r = ops.by_methods(arith.POW, a, b)
      if r == kinds.MISSING {
        errors.fail5(kinds.TYPE_ERROR, "unsupported operand type(s) for ** or pow(): '", types.name_of(a), "' and '", types.name_of(b), "'")
      }
      return r
    }
    return ops.power(a, b)
  }
  f = types.special(a, "__pow__")
  if f != kinds.MISSING {
    return calls.call3(f, a, b, m)
  }
  x = arith.whole(a)
  y = arith.whole(b)
  z = arith.whole(m)
  if x == kinds.MISSING or y == kinds.MISSING or z == kinds.MISSING {
    if arith.number(a) != kinds.MISSING and arith.number(b) != kinds.MISSING and arith.number(m) != kinds.MISSING {
      errors.type_error("pow() 3rd argument not allowed unless all arguments are integers")
    }
    sb = core.sb_new()
    texts.add(sb, "unsupported operand type(s) for ** or pow(): '")
    texts.add(sb, types.name_of(a))
    texts.add(sb, "', '")
    texts.add(sb, types.name_of(b))
    texts.add(sb, "', '")
    texts.add(sb, types.name_of(m))
    texts.add(sb, "'")
    errors.type_error(texts.done(sb))
  }
  if z == kinds.ZERO {
    errors.value_error("pow() 3rd argument cannot be 0")
  }
  return arith.power_mod(x, y, z)
}

fn b_round(v, digits) {
  if digits == kinds.MISSING {
    digits = kinds.NONE
  }
  n = arith.number(v)
  if n == kinds.MISSING or arith.is_complex(n) {
    f = types.special(v, "__round__")
    if f == kinds.MISSING {
      errors.fail_for("type ", v, " doesn't define __round__ method")
    }
    if digits == kinds.NONE {
      return ops.call_own0(f, v)
    }
    return ops.call_own1(f, v, digits)
  }
  if digits == kinds.NONE {
    if core.is_float(n) {
      return arith.rounded(arith.point(n))
    }
    return n
  }
  k = ops.plain(ops.index(digits))
  if core.is_float(n) {
    return core.pack(round_point(arith.point(n), k))
  }
  if k >= 0 {
    return n
  }
  # To tens, hundreds …: to an even one from the middle.
  step = numbers.ten_to(0 - k)
  q = arith.floor_whole(n, step)
  rest = arith.REST
  c = arith.compare(arith.add(rest, rest), step)
  if c > 0 or c == 0 and arith.bit_at(q, 0) == 1 {
    q = arith.add(q, kinds.ONE)
  }
  return arith.mul(q, step)
}

# A number with k places after the point (bits): the one that is closest to
# its exact value written with so many digits.
fn round_point(b, k) {
  if arith.is_nan(b) or arith.is_infinite(b) or bit_and(b, arith.ALL_BUT_SIGN) == 0 {
    return b
  }
  a = bit_and(b, arith.ALL_BUT_SIGN)
  if k > 323 {
    return b
  }
  if k < -308 {
    return bit_xor(a, b)
  }
  x = as_float(a)
  if k >= 0 and k < 19 and x < 4503599627370496.0 {
    # The usual case: exact when it is far enough from the middle.
    p = to_float(numbers.plain_ten_to(k))
    y = x * p
    if y < 4503599627370496.0 {
      m = truncate(y)
      part = y - to_float(m)
      if part < 0.499 or part > 0.501 {
        if part > 0.5 {
          m += 1
        }
        if k <= 15 and m < 9007199254740992 {
          return bit_or(bits(to_float(m) / p), bit_xor(a, b))
        }
      }
    }
  }
  m = numbers.parts(a)
  e = numbers.POWER
  n = m
  d = kinds.ONE
  n = core.small(m)
  if e > 0 {
    n = arith.shift(n, e)
  } else {
    d = arith.shift(kinds.ONE, 0 - e)
  }
  if k >= 0 {
    n = arith.mul(n, numbers.ten_to(k))
  } else {
    d = arith.mul(d, numbers.ten_to(0 - k))
  }
  q = arith.floor_whole(n, d)
  rest = arith.REST
  c = arith.compare(arith.add(rest, rest), d)
  if c > 0 or c == 0 and arith.bit_at(q, 0) == 1 {
    q = arith.add(q, kinds.ONE)
  }
  r = 0
  if k >= 0 {
    r = numbers.closest(q, numbers.ten_to(k))
  } else {
    r = numbers.closest(arith.mul(q, numbers.ten_to(0 - k)), kinds.ONE)
  }
  if arith.is_infinite(r) {
    errors.fail(kinds.OVERFLOW_ERROR, "rounded value too large to represent")
  }
  return bit_or(r, bit_xor(a, b))
}

# ---------------------------------------------------------------- numbers from texts

# Where the text to read is, and its end, without spaces around it.
var AT = 0
var END = 0

fn start_reading(t) {
  AT = texts.chars(t)
  END = AT + 4 * texts.size(t)
  while AT < END {
    if not letters.is_space(load32(AT)) {
      break
    }
    AT += 4
  }
  while AT < END {
    if not letters.is_space(load32(END - 4)) {
      break
    }
    END -= 4
  }
}

# The text of bytes, one character for each, or v itself.
fn text_from(v) {
  k = types.kind(v)
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    n = load32(v + 4)
    t = texts.new(n)
    for i in 0..<n {
      store32(texts.chars(t) + 4 * i, load8(load(v + 16) + i))
    }
    return t
  }
  return v
}

fn digit_of(c) {
  if c < 128 {
    if below(c - 48, 10) {
      return c - 48
    }
    c = bit_or(c, 32)
    if below(c - 97, 26) {
      return c - 87
    }
    return 99
  }
  d = letters.decimal_value(c)
  if d < 0 {
    return 99
  }
  return d
}

fn bad_whole(v, base) {
  sb = core.sb_new()
  texts.add(sb, "invalid literal for int() with base ")
  core.sb_int(sb, base)
  texts.add(sb, ": ")
  show.add_repr(sb, v)
  errors.value_error(texts.done(sb))
}

fn read_whole(v, base) {
  start_reading(text_from(v))
  minus = false
  given = base
  if AT < END {
    c = load32(AT)
    if c == 43 or c == 45 {
      minus = c == 45
      AT += 4
    }
  }
  if AT + 4 < END {
    if load32(AT) == 48 {
      c = bit_or(load32(AT + 4), 32)
      own = 0
      if c == 120 {
        own = 16
      } else if c == 111 {
        own = 8
      } else if c == 98 {
        own = 2
      }
      if own != 0 and (base == own or base == 0) {
        base = own
        AT += 8
        if AT < END {
          if load32(AT) == 95 {
            AT += 4
          }
        }
      }
    }
  }
  zeros = false
  if base == 0 {
    base = 10
    if AT < END {
      zeros = load32(AT) == 48
    }
  }
  # The digits without the signs between them.
  t = core.alloc(END - AT + 4)
  n = 0
  before = 95
  p = AT
  while p < END {
    c = load32(p)
    if c == 95 {
      if before == 95 {
        bad_whole(v, given)
      }
    } else {
      d = digit_of(c)
      if d >= base {
        bad_whole(v, given)
      }
      if zeros and d != 0 {
        bad_whole(v, given)
      }
      store32(t + 4 * n, d)
      n += 1
    }
    before = c
    p += 4
  }
  if n == 0 or before == 95 {
    bad_whole(v, given)
  }
  r = digits_to_whole(t, n, base)
  if minus {
    return arith.negate(r)
  }
  return r
}

# The number with these n digits (4 bytes each) in some base.
fn digits_to_whole(t, n, base) {
  if n <= 11 {
    x = 0
    for i in 0..<n {
      x = x * base + load32(t + 4 * i)
    }
    return core.small(x)
  }
  if base == 10 {
    if n > show.MOST_DIGITS and show.MOST_DIGITS != 0 {
      sb = core.sb_new()
      texts.add(sb, "Exceeds the limit (")
      core.sb_int(sb, show.MOST_DIGITS)
      texts.add(sb, " digits) for integer string conversion: value has ")
      core.sb_int(sb, n)
      texts.add(sb, " digits; use sys.set_int_max_str_digits() to increase the limit")
      errors.value_error(texts.done(sb))
    }
    for i in 0..<n {
      store32(t + 4 * i, 48 + load32(t + 4 * i))
    }
    return big.from_decimal(t, n)
  }
  r = kinds.ZERO
  i = 0
  while i < n {
    x = 0
    p = 1
    j = 0
    while j < 10 and i < n {
      x = x * base + load32(t + 4 * i)
      p = p * base
      i += 1
      j += 1
    }
    r = arith.add(arith.mul(r, core.small(p)), core.small(x))
  }
  return r
}

fn b_int(v, base) {
  if v == kinds.MISSING {
    if base != kinds.MISSING {
      errors.type_error("int() missing string argument")
    }
    return kinds.ZERO
  }
  x = types.inside(v)
  k = types.kind(x)
  if base != kinds.MISSING {
    b = ops.plain(ops.index(base))
    if b != 0 and (b < 2 or b > 36) {
      errors.value_error("int() base must be >= 2 and <= 36, or 0")
    }
    if bit_and(k, 31) != kinds.TEXT and k != kinds.BYTES and k != kinds.BYTEARRAY {
      errors.type_error("int() can't convert non-string with explicit base")
    }
    return read_whole(x, b)
  }
  if bit_and(x, 1) == 1 or k == kinds.BIG {
    if types.kind(v) == kinds.INSTANCE {
      f = ops.own_method(types.of(v), "__int__")
      if f != kinds.MISSING {
        return ops.index(ops.call_own0(f, v))
      }
    }
    return x
  }
  if x == kinds.TRUE {
    return kinds.ONE
  }
  if x == kinds.FALSE {
    return kinds.ZERO
  }
  if core.is_float(x) {
    return arith.truncated(arith.point(x))
  }
  if bit_and(k, 31) == kinds.TEXT or k == kinds.BYTES or k == kinds.BYTEARRAY {
    return read_whole(x, 10)
  }
  f = types.special(v, "__int__")
  if f == kinds.MISSING {
    f = types.special(v, "__index__")
  }
  if f == kinds.MISSING {
    f = types.special(v, "__trunc__")
  }
  if f != kinds.MISSING {
    r = ops.call_own0(f, v)
    if arith.whole(types.inside(r)) == kinds.MISSING {
      errors.fail_for("__int__ returned non-int (type ", r, ")")
    }
    return arith.whole(types.inside(r))
  }
  errors.fail_for("int() argument must be a string, a bytes-like object or a real number, not '", v, "'")
}

# The bits of the number with a point from AT on, which is as far as it is
# one; AT is after it then. MISSING if there is none.
fn read_point() {
  minus = 0
  if AT < END {
    c = load32(AT)
    if c == 43 or c == 45 {
      if c == 45 {
        minus = arith.SIGN
      }
      AT += 4
    }
  }
  if is_word("infinity") or is_word("inf") {
    return bit_or(arith.INFINITY, minus)
  }
  if is_word("nan") {
    return bit_or(arith.NOT_A_NUMBER, minus)
  }
  t = core.alloc(END - AT + 4)
  n = 0
  many = 0
  after = 0
  point = false
  before = 95
  while AT < END {
    c = load32(AT)
    if c == 46 and not point {
      if before == 95 and many > 0 {
        return kinds.MISSING
      }
      point = true
    } else if c == 95 {
      if not below(digit_of(before), 10) {
        return kinds.MISSING
      }
    } else {
      d = digit_of(c)
      if d > 9 {
        break
      }
      if n > 0 or d != 0 {
        store32(t + 4 * n, d)
        n += 1
      }
      many += 1
      if point {
        after += 1
      }
    }
    before = c
    AT += 4
  }
  if many == 0 or before == 95 {
    return kinds.MISSING
  }
  power = 0
  if AT < END {
    if bit_or(load32(AT), 32) == 101 {
      old = AT
      AT += 4
      down = false
      if AT < END {
        if load32(AT) == 43 or load32(AT) == 45 {
          down = load32(AT) == 45
          AT += 4
        }
      }
      some = false
      before = 95
      while AT < END {
        c = load32(AT)
        if c == 95 and before != 95 {
          before = c
          AT += 4
          continue
        }
        d = digit_of(c)
        if d > 9 {
          break
        }
        some = true
        if power < 100000 {
          power = power * 10 + d
        }
        before = c
        AT += 4
      }
      if not some or before == 95 {
        AT = old
        power = 0
        return kinds.MISSING
      }
      if down {
        power = 0 - power
      }
    }
  }
  return bit_or(number_from(t, n, power - after), minus)
}

# The bits of the n digits (4 bytes each) times 10^e.
fn number_from(t, n, e) {
  if n == 0 {
    return 0
  }
  while n > 1 {
    if load32(t + 4 * n - 4) != 0 {
      break
    }
    n -= 1
    e += 1
  }
  if n + e > 310 {
    return arith.INFINITY
  }
  if n + e < -330 {
    return 0
  }
  if n <= 15 {
    x = 0
    for i in 0..<n {
      x = x * 10 + load32(t + 4 * i)
    }
    if e >= 0 and e <= 22 {
      return bits(to_float(x) * as_float(ten_bits(e)))
    }
    if e < 0 and e >= -22 {
      return bits(to_float(x) / as_float(ten_bits(0 - e)))
    }
    if e >= 0 {
      return numbers.closest(arith.mul(core.small(x), numbers.ten_to(e)), kinds.ONE)
    }
    return numbers.closest(core.small(x), numbers.ten_to(0 - e))
  }
  for i in 0..<n {
    store32(t + 4 * i, 48 + load32(t + 4 * i))
  }
  m = big.from_decimal(t, n)
  if e >= 0 {
    return numbers.closest(arith.mul(m, numbers.ten_to(e)), kinds.ONE)
  }
  return numbers.closest(m, numbers.ten_to(0 - e))
}

# The bits of 10^e, which is exact up to 22.
fn ten_bits(e) {
  if e <= 18 {
    return bits(to_float(numbers.plain_ten_to(e)))
  }
  return bits(to_float(numbers.plain_ten_to(18)) * to_float(numbers.plain_ten_to(e - 18)))
}

fn is_word(w) {
  n = load32(w + 4)
  if AT + 4 * n > END {
    return false
  }
  for i in 0..<n {
    c = load32(AT + 4 * i)
    if c > 127 or bit_or(c, 32) != load32(w + 12 + 4 * i) {
      return false
    }
  }
  AT += 4 * n
  return true
}

fn b_float(v) {
  if v == kinds.MISSING {
    return core.pack(0)
  }
  x = types.inside(v)
  if types.kind(v) == kinds.INSTANCE {
    f = types.special(v, "__float__")
    if f == kinds.MISSING and x == v {
      f = types.special(v, "__index__")
    }
    if f != kinds.MISSING and not types.is_usual(f) {
      r = types.inside(ops.call_own0(f, v))
      if not core.is_float(r) {
        if arith.is_whole(r) and types.special(v, "__float__") == kinds.MISSING {
          return core.pack(arith.point(r))
        }
        sb = core.sb_new()
        texts.add(sb, types.name_of(v))
        texts.add(sb, ".__float__ returned non-float (type ")
        texts.add(sb, types.name_of(r))
        texts.add(sb, ")")
        errors.type_error(texts.done(sb))
      }
      return r
    }
  }
  n = arith.number(x)
  if n != kinds.MISSING {
    if not arith.is_complex(n) {
      if core.is_float(n) {
        return n
      }
      return core.pack(arith.point(n))
    }
  }
  k = types.kind(x)
  if bit_and(k, 31) == kinds.TEXT or k == kinds.BYTES or k == kinds.BYTEARRAY {
    start_reading(text_from(x))
    b = read_point()
    if b == kinds.MISSING or AT != END {
      sb = core.sb_new()
      texts.add(sb, "could not convert string to float: ")
      show.add_repr(sb, x)
      errors.value_error(texts.done(sb))
    }
    return core.pack(b)
  }
  errors.fail_for("float() argument must be a string or a real number, not '", v, "'")
}

fn b_complex(a, b) {
  if a == kinds.MISSING and b == kinds.MISSING {
    return arith.complex(0, 0)
  }
  x = kinds.ZERO
  if a != kinds.MISSING {
    x = types.inside(a)
  }
  if texts.is_text(x) {
    if b != kinds.MISSING {
      errors.type_error("complex() can't take second arg if first is a string")
    }
    return read_complex(x)
  }
  if b != kinds.MISSING {
    if texts.is_text(b) {
      errors.type_error("complex() second arg can't be a string")
    }
  }
  if types.kind(x) == kinds.INSTANCE {
    f = types.special(x, "__complex__")
    if f != kinds.MISSING {
      x = ops.call_own0(f, x)
    } else {
      f = types.special(x, "__float__")
      if f != kinds.MISSING {
        x = ops.call_own0(f, x)
      }
    }
  }
  n = arith.number(x)
  if n == kinds.MISSING {
    if b == kinds.MISSING {
      errors.fail_for("complex() first argument must be a string or a number, not '", a, "'")
    }
    errors.fail_for("complex() argument 'real' must be a real number, not ", a, "")
  }
  if b == kinds.MISSING {
    if arith.is_complex(n) {
      return n
    }
    return arith.complex(arith.point(n), 0)
  }
  m = arith.number(b)
  if m == kinds.MISSING {
    errors.fail_for("complex() argument 'imag' must be a real number, not ", b, "")
  }
  # a + b·i, where both may be complex themselves.
  re = as_float(arith.first(n))
  im = as_float(arith.first(m))
  if arith.is_complex(m) {
    re = re - as_float(arith.second(m))
  }
  if arith.is_complex(n) {
    im = im + as_float(arith.second(n))
  }
  return arith.complex(bits(re), bits(im))
}

fn read_complex(t) {
  start_reading(t)
  if AT < END {
    if load32(AT) == 40 and load32(END - 4) == 41 {
      AT += 4
      END -= 4
      while AT < END {
        if not letters.is_space(load32(AT)) {
          break
        }
        AT += 4
      }
      while AT < END {
        if not letters.is_space(load32(END - 4)) {
          break
        }
        END -= 4
      }
    }
  }
  re = 0
  im = 0
  start = AT
  x = read_point()
  if x == kinds.MISSING {
    # Only j, +j or -j.
    AT = start
    x = one_with_sign()
    if AT < END {
      if bit_or(load32(AT), 32) == 106 and AT + 4 == END {
        return arith.complex(0, x)
      }
    }
    bad_complex()
  }
  if AT == END {
    return arith.complex(x, 0)
  }
  if bit_or(load32(AT), 32) == 106 {
    AT += 4
    if AT != END {
      bad_complex()
    }
    return arith.complex(0, x)
  }
  re = x
  if load32(AT) != 43 and load32(AT) != 45 {
    bad_complex()
  }
  start = AT
  im = read_point()
  if im == kinds.MISSING {
    AT = start
    im = one_with_sign()
  }
  if AT + 4 != END {
    bad_complex()
  }
  if bit_or(load32(AT), 32) != 106 {
    bad_complex()
  }
  return arith.complex(re, im)
}

fn one_with_sign() {
  x = bits(1.0)
  if AT < END {
    c = load32(AT)
    if c == 43 or c == 45 {
      AT += 4
      if c == 45 {
        x = bit_or(x, arith.SIGN)
      }
    }
  }
  return x
}

fn bad_complex() {
  errors.value_error("complex() arg is a malformed string")
}

fn b_bool(v) {
  if v == kinds.MISSING {
    return kinds.FALSE
  }
  return core.truth(ops.truth(v))
}

# ---------------------------------------------------------------- texts

fn b_str(v, encoding, how) {
  if encoding == kinds.MISSING and how == kinds.MISSING {
    if v == kinds.MISSING {
      return ""
    }
    return show.text(v)
  }
  if v == kinds.MISSING {
    return ""
  }
  want_text_for(encoding, "encoding")
  want_text_for(how, "errors")
  x = types.inside(v)
  if texts.is_text(x) {
    errors.type_error("decoding str is not supported")
  }
  k = types.kind(x)
  if k != kinds.BYTES and k != kinds.BYTEARRAY {
    errors.fail_for("decoding to str: need a bytes-like object, ", v, " found")
  }
  return bytes.decode(x, encoding, how)
}

fn want_text_for(v, name) {
  if v != kinds.MISSING and not texts.is_text(types.inside(v)) {
    errors.fail5(kinds.TYPE_ERROR, "str() argument '", name, "' must be str, not ", types.name_of(v), "")
  }
}

fn b_chr(v) {
  n = ops.plain(ops.index(v))
  if not below(n, 0x110000) {
    errors.value_error("chr() arg not in range(0x110000)")
  }
  return texts.one(n)
}

fn b_ord(v) {
  x = types.inside(v)
  n = 0
  k = types.kind(x)
  if texts.is_text(x) {
    n = texts.size(x)
    if n == 1 {
      return core.small(texts.at(x, 0))
    }
  } else if k == kinds.BYTES or k == kinds.BYTEARRAY {
    n = load32(x + 4)
    if n == 1 {
      return core.small(load8(load(x + 16)))
    }
  } else {
    errors.fail_for("ord() expected string of length 1, but ", v, " found")
  }
  sb = core.sb_new()
  texts.add(sb, "ord() expected a character, but string of length ")
  core.sb_int(sb, n)
  texts.add(sb, " found")
  errors.type_error(texts.done(sb))
}

fn b_format(v, spec) {
  if spec == kinds.MISSING {
    spec = ""
  }
  if not texts.is_text(types.inside(spec)) {
    errors.fail_for("format() argument 2 must be str, not ", spec, "")
  }
  return format.value(v, types.inside(spec))
}

fn is_identifier(t) {
  n = texts.size(t)
  if n == 0 {
    return false
  }
  for i in 0..<n {
    c = texts.at(t, i)
    if not (letters.is_alpha(c) or c == 95 or i > 0 and (letters.is_decimal(c) or c == 183) or is_mark(c) and i > 0) {
      return false
    }
  }
  return true
}

# Signs that belong to a letter before them, as in Indian scripts.
fn is_mark(c) {
  return c >= 768 and c <= 879 or c >= 2304 and c <= 6000 and letters.is_printable(c) and not letters.is_digit(c) or c >= 12441 and c <= 12442
}

# ---------------------------------------------------------------- lists and others

fn b_list(v) {
  if v == kinds.MISSING {
    return lists.new(0)
  }
  return lists.to_list(v)
}

fn b_tuple(v) {
  if v == kinds.MISSING {
    return errors.tuple(0)
  }
  return lists.to_tuple(v)
}

# dict(…): args and named are what the call has given.
fn b_dict(args, named) {
  n = load32(args + 4)
  if n > 1 {
    sb = core.sb_new()
    texts.add(sb, "dict expected at most 1 argument, got ")
    core.sb_int(sb, n)
    errors.type_error(texts.done(sb))
  }
  d = dicts.new()
  if n == 1 {
    ops.update_dict(d, load(args + 8))
  }
  dicts.add_all(d, named)
  return d
}

fn b_set(v) {
  return sets.make_set(v)
}

fn b_frozenset(v) {
  return sets.make_frozenset(v)
}

fn b_len(v) {
  return core.small(ops.length(v))
}

fn b_sorted(v, key, down) {
  return lists.sorted(v, key, down)
}

fn b_slice(a, b, step) {
  if b == kinds.MISSING {
    return ops.slice(kinds.NONE, a, kinds.NONE)
  }
  if step == kinds.MISSING {
    step = kinds.NONE
  }
  return ops.slice(a, b, step)
}

fn b_any(v) {
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return kinds.FALSE
    }
    if ops.truth(x) {
      return kinds.TRUE
    }
  }
}

fn b_all(v) {
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return kinds.TRUE
    }
    if not ops.truth(x) {
      return kinds.FALSE
    }
  }
}

# The sum of numbers with a point is worked out with the parts that got
# lost: sum([0.1] * 10) is 1.0.
fn b_sum(v, start) {
  if start == kinds.MISSING {
    start = kinds.ZERO
  } else {
    x = types.inside(start)
    k = types.kind(x)
    if bit_and(k, 31) == kinds.TEXT {
      errors.type_error("sum() can't sum strings [use ''.join(seq) instead]")
    }
    if k == kinds.BYTES {
      errors.type_error("sum() can't sum bytes [use b''.join(seq) instead]")
    }
    if k == kinds.BYTEARRAY {
      errors.type_error("sum() can't sum bytearray [use b''.join(seq) instead]")
    }
  }
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return start
    }
    if arith.both_small(start, x) {
      start = arith.add(start, x)
      continue
    }
    if core.is_float(start) and (core.is_float(x) or bit_and(x, 1) == 1) {
      start = sum_points(it, start, x)
      if LEFT == kinds.MISSING {
        return start
      }
      x = LEFT
    }
    start = ops.add(start, x)
  }
}

# The value that was no number, or MISSING at the end.
var LEFT = 0

fn sum_points(it, start, x) {
  high = as_float(arith.point(start))
  low = to_float(0)
  while true {
    if core.is_float(x) {
      y = as_float(arith.point(x))
      t = high + y
      if size_of(high) >= size_of(y) {
        low = low + ((high - t) + y)
      } else {
        low = low + ((y - t) + high)
      }
      high = t
    } else if bit_and(x, 1) == 1 {
      high = high + to_float(core.untag(x))
    } else {
      break
    }
    x = loops.next(it)
  }
  LEFT = x
  b = bits(low)
  if low != 0.0 and not arith.is_nan(b) and not arith.is_infinite(b) {
    high = high + low
  }
  return core.pack(bits(high))
}

# The bits of a number without its sign.
fn size_of(x) {
  return bit_and(bits(x), arith.ALL_BUT_SIGN)
}

fn b_max(items, key, otherwise) {
  return best(items, key, otherwise, "max", ops.GT)
}

fn b_min(items, key, otherwise) {
  return best(items, key, otherwise, "min", ops.LT)
}

fn best(items, key, otherwise, name, op) {
  n = load32(items + 4)
  if n == 0 {
    errors.fail3(kinds.TYPE_ERROR, "", name, " expected at least 1 argument, got 0")
  }
  if key == kinds.NONE {
    key = kinds.MISSING
  }
  it = 0
  if n == 1 {
    it = loops.iter(load(items + 8))
  } else {
    if otherwise != kinds.MISSING {
      errors.fail3(kinds.TYPE_ERROR, "Cannot specify a default for ", name, "() with multiple positional arguments")
    }
    it = loops.iter(items)
  }
  v = loops.next(it)
  if v == kinds.MISSING {
    if otherwise != kinds.MISSING {
      return otherwise
    }
    errors.fail3(kinds.VALUE_ERROR, "", name, "() iterable argument is empty")
  }
  w = v
  if key != kinds.MISSING {
    w = calls.call1(key, v)
  }
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return v
    }
    y = x
    if key != kinds.MISSING {
      y = calls.call1(key, x)
    }
    if ops.is_so(op, y, w) {
      v = x
      w = y
    }
  }
}

# max(a, b) and min(a, b) without anything more
fn max2(a, b) {
  if ops.is_so(ops.GT, b, a) {
    return b
  }
  return a
}

fn min2(a, b) {
  if ops.is_so(ops.LT, b, a) {
    return b
  }
  return a
}

# ---------------------------------------------------------------- objects

fn b_hash(v) {
  return hash_as_number(ops.hash(v))
}

fn hash_as_number(h) {
  if h == texts.hash("") {
    # Of an empty text or bytes; dicts want a hash that is not 0.
    return kinds.ZERO
  }
  if h >= 0 - core.MAX_SMALL and h <= core.MAX_SMALL {
    return core.small(h)
  }
  return big.finish(big.from_i64(h))
}

fn b_id(v) {
  return core.small(v)
}

fn b_callable(v) {
  return core.truth(calls.can_be_called(v))
}

fn want_name(name) {
  x = types.inside(name)
  if not texts.is_text(x) {
    errors.fail_for("attribute name must be string, not '", name, "'")
  }
  return types.intern(x)
}

fn b_getattr(o, name, otherwise) {
  name = want_name(name)
  if otherwise == kinds.MISSING {
    return types.get(o, name)
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  v = kinds.MISSING
  try {
    v = types.get_or(o, name)
  } catch e {
    if not errors.is_a(e, kinds.ATTRIBUTE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  if v == kinds.MISSING {
    types.check_left_out(o, name)
    return otherwise
  }
  return v
}

fn b_hasattr(o, name) {
  name = want_name(name)
  frame = errors.FRAME
  handling = errors.HANDLING
  v = kinds.MISSING
  try {
    v = types.get_or(o, name)
  } catch e {
    if not errors.is_a(e, kinds.ATTRIBUTE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  if v == kinds.MISSING {
    types.check_left_out(o, name)
  }
  return core.truth(v != kinds.MISSING)
}

fn b_setattr(o, name, v) {
  types.set(o, want_name(name), v)
  return kinds.NONE
}

fn b_delattr(o, name) {
  types.delete(o, want_name(name))
  return kinds.NONE
}

fn b_vars(o) {
  k = types.kind(o)
  v = kinds.MISSING
  if k == kinds.INSTANCE or k == kinds.TYPE or k == kinds.FUNCTION {
    v = types.get_or(o, "__dict__")
  } else if k == kinds.MODULE {
    v = load(o + 16)
  }
  if v == kinds.MISSING {
    errors.type_error("vars() argument must have __dict__ attribute")
  }
  return v
}

fn b_dir(o) {
  k = types.kind(o)
  f = kinds.MISSING
  if k == kinds.INSTANCE or k == kinds.TYPE {
    f = ops.own_method(types.of(o), "__dir__")
  }
  if f != kinds.MISSING {
    return lists.sorted(ops.call_own0(f, o), kinds.MISSING, kinds.FALSE)
  }
  return lists.to_list(trace.all_names(o))
}

# exit(…), quit(…) and sys.exit(…)
fn b_exit(code) {
  args = 0
  if code == kinds.MISSING {
    args = errors.tuple(0)
  } else {
    args = errors.tuple1(code)
  }
  e = types.instance(types.at(kinds.SYSTEM_EXIT))
  errors.prepare(e, args)
  errors.raise(e)
}

# The special functions when they are values: they do not know where they are
# called, or are not there yet.
fn b_globals() {
  at = errors.FRAME
  while at > errors.FRAMES {
    if load(at) != 0 {
      file = trace.file_of(load32(at), load32(at + 4))
      if load(file + 8) != 0 {
        return load(file + 24)
      }
    }
    at -= 8
  }
  return dicts.new()
}

fn b_locals() {
  only_called("locals()")
}

fn b_eval(args, named) {
  only_called("eval()")
}

fn b_exec(args, named) {
  only_called("exec()")
}

fn b_compile(args, named) {
  only_called("compile()")
}

fn only_called(name) {
  errors.fail3(kinds.NOT_IMPLEMENTED_ERROR, "", name, " has to be called by its name in Osumium")
}

fn b_breakpoint(args, named) {
  not_supported("breakpoint()")
}

fn b_help(args, named) {
  not_supported("help()")
}

fn b_import(args, named) {
  not_supported("__import__()")
}

fn b_build_class(args, named) {
  not_supported("__build_class__()")
}

fn b_copyright() {
  not_supported("copyright()")
}

fn b_credits() {
  not_supported("credits()")
}

fn b_license() {
  not_supported("license()")
}

# What is not there yet: the functions above, async def, except*
fn not_supported(name) {
  errors.fail3(kinds.NOT_IMPLEMENTED_ERROR, "", name, " is not supported by Osumium yet")
}

# Whether the type c counts as the type t of collections.abc or numbers.
fn is_like(c, t) {
  return false
}

# print(a, b, …) without anything else
fn print_all(values) {
  if files.is_plain_output() {
    p = values + 8
    end = p + 8 * load32(values + 4)
    while p < end {
      write_value(load(p))
      p += 8
      if p < end {
        core.out_byte(32)
      }
    }
    core.out_byte(10)
    end_of_line()
    return kinds.NONE
  }
  return b_print(values, kinds.NONE, kinds.NONE, kinds.NONE, kinds.MISSING)
}

# dir() without an argument: the names in a dict, sorted.
fn names_of(d) {
  return lists.sorted(d, kinds.MISSING, kinds.FALSE)
}
