# What the expressions of C mean: the types they have, the conversions that
# C does by itself, what is worked out before the program runs, and what is
# wrong with them. parser.os says what a node looks like.

import "../floats"
import "source"
import "types"

let MOST_POSITIVE = 9223372036854775807
let SIGN = 9223372036854775808
# The bits of the number that is larger than all others.
let INFINITE = 9218868437227405312
let NOT_A_NUMBER = 9221120237041090560

fn node(k, t, tok) {
  return {k: k, t: t, tok: tok, lv: false}
}

fn number(v, t, tok) {
  e = node("num", t, tok)
  e.v = v
  return e
}

# A number with a point, by its 64 bits.
fn point(b, t, tok) {
  e = node("fnum", t, tok)
  e.b = b
  return e
}

fn one(k, a, t, tok) {
  e = node(k, t, tok)
  e.a = a
  return e
}

fn two(k, operator, a, b, t, tok) {
  e = node(k, t, tok)
  e.op = operator
  e.a = a
  e.b = b
  return e
}

fn bad(tok) {
  return node("bad", types.BAD, tok)
}

fn is_bad(e) {
  return e.t.k == "bad"
}

fn is_num(e) {
  return e.k == "num"
}

# ---------------------------------------------------------------- numbers known now

# The number with these bits as n / d: [n, d], or nil for the special ones.
fn exact(b) {
  if b < 0 {
    x = exact(b + SIGN)
    if x == nil {
      return nil
    }
    return [-x[1], x[2]]
  }
  e = shift_right(b, 52)
  if e == 2047 {
    return nil
  }
  m = bit_and(b, 4503599627370495)
  if e == 0 {
    e = 1
  } else {
    m += 4503599627370496
  }
  e -= 1075
  if e >= 0 {
    return [m * 2 ^ e, 1]
  }
  return [m, 2 ^ -e]
}

# The bits of n / d in this type.
fn bits_for(t, n, d) {
  if t.size == 4 {
    return floats.bits_of_single(n, d)
  }
  return floats.bits_of(n, d)
}

# A number with a point that was written in the program.
fn written(t, x, tok) {
  return point(bits_for(t, x.n, x.d), t, tok)
}

# e as another type, when it is known now; or nil.
fn known_as(e, t) {
  if e.k == "num" {
    if t.k == "int" or t.k == "ptr" {
      return number(types.fit(t, e.v), t, e.tok)
    }
    if t.k == "float" {
      return point(bits_for(t, e.v, 1), t, e.tok)
    }
  } else if e.k == "fnum" {
    x = exact(e.b)
    if t.k == "float" {
      if x == nil or t.size > 4 or e.t.size == 4 {
        return point(e.b, t, e.tok)
      }
      if x[1] == 0 {
        return point(e.b, t, e.tok)
      }
      return point(bits_for(t, x[1], x[2]), t, e.tok)
    }
    if t.k == "int" and x != nil {
      if t.rank == 0 {
        if x[1] != 0 {
          return number(1, t, e.tok)
        }
        return number(0, t, e.tok)
      }
      # Towards zero.
      return number(nearest(t, whole_part(x)), t, e.tok)
    }
    if t.k == "int" {
      # Not a number, or infinite.
      if bit_and(e.b, 4503599627370495) != 0 {
        return number(0, t, e.tok)
      }
      if e.b < 0 {
        return number(nearest(t, -2 ^ 70), t, e.tok)
      }
      return number(nearest(t, 2 ^ 70), t, e.tok)
    }
  }
  return nil
}

# The number of this type that is closest to n.
fn nearest(t, n) {
  least = 0
  most = 2 ^ (8 * t.size) - 1
  if t.signed {
    least = -2 ^ (8 * t.size - 1)
    most = -least - 1
  }
  if t.rank == 0 {
    return one_if(n != 0)
  }
  if n < least {
    return least
  }
  if n > most {
    return most
  }
  return n
}

# A member with few bits counts as an int when all its values fit there.
fn few_bits(e) {
  if e.k == "member" and e.m.bits != nil and e.t.rank >= 3 {
    if e.m.bits < 32 or e.m.bits == 32 and e.t.signed {
      return as_type(e, types.INT)
    }
    if e.m.bits == 32 {
      return as_type(e, types.UINT)
    }
  }
  return e
}

# What + - * / make of two numbers with a point when one of them is not an
# ordinary number, or the second one is 0: the bits.
fn special(operator, a, b) {
  if is_nan(a) {
    return a
  }
  if is_nan(b) {
    return b
  }
  if operator == "-" {
    return special("+", a, -SIGN + b)
  }
  a_minus = a < 0 or a >= SIGN
  b_minus = b < 0 or b >= SIGN
  a_size = a mod SIGN
  b_size = b mod SIGN
  if operator == "+" {
    if a_size == INFINITE and b_size == INFINITE and a_minus != b_minus {
      return NOT_A_NUMBER
    }
    if a_size == INFINITE {
      return a
    }
    return b
  }
  sign = 0
  if a_minus != b_minus {
    sign = -SIGN
  }
  if operator == "*" {
    if a_size == 0 or b_size == 0 {
      return NOT_A_NUMBER
    }
    return INFINITE + sign
  }
  if a_size == b_size and (a_size == 0 or a_size == INFINITE) {
    return NOT_A_NUMBER
  }
  if b_size == INFINITE {
    return sign
  }
  return INFINITE + sign
}

fn is_nan(b) {
  return b mod SIGN > INFINITE
}

# e as the type t, without a word about it.
fn as_type(e, t) {
  if e.t.k == t.k and types.same(e.t, t) and t.k != "ptr" {
    if e.t.const or e.t.name != t.name {
      if e.k == "num" or e.k == "fnum" {
        k = known_as(e, t)
        if k != nil {
          return k
        }
      }
      x = one("cast", e, t, e.tok)
      return x
    }
    return e
  }
  if is_bad(e) or t.k == "bad" {
    return e
  }
  k = known_as(e, t)
  if k != nil {
    return k
  }
  if t.k == "ptr" and e.t.k == "ptr" and types.same(e.t, t) {
    return e
  }
  return one("cast", e, t, e.tok)
}

# ---------------------------------------------------------------- the value of a place

# An array counts as the address of its first item, and a function as its
# own address.
fn value(p, e) {
  if e.t.k == "array" {
    return one("decay", e, types.pointer(e.t.of), e.tok)
  }
  if e.t.k == "func" {
    if e.k == "deref" {
      return e.a
    }
    return one("address", e, types.pointer(e.t), e.tok)
  }
  if e.t.k == "struct" and e.t.s.size == nil {
    source.wrong(p.s, e.tok, "open_struct", [types.shown(e.t)])
    return bad(e.tok)
  }
  return e
}

# One value that is a number or an address, to see whether it is 0.
fn truth(p, e) {
  e = value(p, e)
  if e.t.k == "struct" {
    source.wrong(p.s, e.tok, "need_scalar", [])
    return bad(e.tok)
  }
  if e.t.k == "void" {
    source.wrong(p.s, e.tok, "void_value", [])
    return bad(e.tok)
  }
  return e
}

fn is_null(e) {
  return e.k == "num" and e.v == 0 and (e.t.k == "int" or e.t.k == "ptr" and e.t.of.k == "void")
}

# How a place is written, for messages.
fn text_of(e) {
  k = e.k
  if k == "local" or k == "object" or k == "fn" {
    return e.v.name
  }
  if k == "num" {
    return str(e.v)
  }
  if k == "decay" or k == "cast" {
    return text_of(e.a)
  }
  if k == "str" {
    return "\"" + e.tok.v + "\""
  }
  if k == "address" {
    return "&" + text_of(e.a)
  }
  if k == "deref" {
    return "*" + text_of(e.a)
  }
  if k == "index" {
    return text_of(e.a) + "[" + text_of(e.i) + "]"
  }
  if k == "member" {
    if e.a.k == "deref" {
      return text_of(e.a.a) + "->" + e.name
    }
    return text_of(e.a) + "." + e.name
  }
  if k == "bin" or k == "cmp" {
    return text_of(e.a) + " " + e.op + " " + text_of(e.b)
  }
  return "<expression>"
}

# Whether giving it a value is not allowed: says so with the word for what
# is done with it (assignment, increment, decrement).
fn is_fixed(p, e, tok, word) {
  t = e.t
  if e.k == "member" and not t.const and is_const_object(e.a) {
    source.wrong(p.s, tok, "read_only_object", [word, e.name])
    return true
  }
  if not t.const and not has_const_member(t) {
    return false
  }
  if e.k == "local" or e.k == "object" {
    what = "variable"
    if e.v.is_param {
      what = "parameter"
    }
    source.wrong(p.s, tok, "read_only", [word, what, e.v.name])
  } else if e.k == "member" {
    source.wrong(p.s, tok, "read_only", [word, "member", e.name])
  } else {
    source.wrong(p.s, tok, "read_only", [word, "location", text_of(e)])
  }
  return true
}

fn is_const_object(e) {
  while e.k == "member" {
    if e.t.const {
      return true
    }
    e = e.a
  }
  return e.t.const
}

fn has_const_member(t) {
  if t.k != "struct" {
    return false
  }
  for m in t.s.members {
    if m.t.const or has_const_member(m.t) {
      return true
    }
  }
  return false
}

# ---------------------------------------------------------------- conversions

# What a function without known parameters, or behind the ..., is given.
fn usual_argument(p, e) {
  e = few_bits(value(p, e))
  if e.t.k == "float" and e.t.size == 4 {
    return as_type(e, types.DOUBLE)
  }
  if e.t.k == "int" {
    return as_type(e, types.promoted(e.t))
  }
  if e.t.k == "void" {
    source.wrong(p.s, e.tok, "void_value", [])
    return bad(e.tok)
  }
  return e
}

# e as the value of something of type t. `where` is assign, initial, return
# or argument (then `about` is {n, name, tok}: which argument of what, and
# where its parameter is).
fn for_place(p, e, t, where, about) {
  at = e.tok
  if where == "assign" {
    at = about
  }
  e = value(p, e)
  if is_bad(e) or t.k == "bad" {
    return e
  }
  from = e.t
  if from.k == "void" {
    source.wrong(p.s, at, "void_value", [])
    return bad(e.tok)
  }
  if types.is_number(t) and types.is_number(from) {
    if t.k == "int" and t.rank > 0 {
      if e.k == "num" {
        if types.fit(t, e.v) != e.v {
          overflow_note(p, e, t, where)
        }
      } else if e.k == "fnum" {
        x = exact(e.b)
        if x != nil {
          v = whole_part(x)
          if nearest(t, v) != v {
            lost_note(p, e, t, where, "overflow", shown_point(e), nearest(t, v))
          }
        }
      }
    }
    return as_type(e, t)
  }
  if t.k == "struct" or from.k == "struct" {
    if t.k == "struct" and from.k == "struct" and t.s.id == from.s.id {
      return e
    }
    no_fit(p, e, t, where, about, at)
    return bad(e.tok)
  }
  if t.k == "ptr" and from.k == "ptr" {
    a = t.of
    b = from.of
    if types.same(a, b) or a.k == "void" or b.k == "void" or are_chars(a, b) {
      if b.const and not a.const and b.k != "func" {
        say(p, "discards", e, t, where, about, at)
      }
    } else {
      say(p, "pointers", e, t, where, about, at)
    }
    return as_type(e, t)
  }
  if t.k == "ptr" and from.k == "int" {
    if not is_null(e) {
      say(p, "from_int", e, t, where, about, at)
    }
    return as_type(e, t)
  }
  if t.k == "int" and from.k == "ptr" {
    if t.rank != 0 {
      say(p, "to_int", e, t, where, about, at)
    }
    return as_type(e, t)
  }
  no_fit(p, e, t, where, about, at)
  return bad(e.tok)
}

# char, signed char and unsigned char, or int and unsigned int, are close
# enough.
fn are_chars(a, b) {
  return a.k == "int" and b.k == "int" and a.size == b.size and a.rank == b.rank
}

# The value of e does not fit in the type t. gcc says so only when the type
# with as many bits, but the other way with signs, could not have it either:
# 200 for a char and -1 for an unsigned char are all right.
fn overflow_note(p, e, t, where) {
  half = 2 ^ (8 * t.size - 1)
  id = "overflow"
  if t.signed {
    if e.v >= 0 and e.v < 2 * half {
      return nil
    }
  } else {
    if e.v >= -half and e.v < half {
      return nil
    }
    id = "overflow_unsigned"
  }
  if not e.t.signed {
    id = "overflow_plain"
  }
  lost_note(p, e, t, where, id, "" + e.v, types.fit(t, e.v))
}

fn lost_note(p, e, t, where, id, shown, left) {
  tok = get(e, "first", e.tok)
  size = source.width_of(tok)
  if where == "argument" and has(e, "last") {
    # On the same line, places are one after the other.
    if source.line_of(tok.loc) == source.line_of(e.last.loc) {
      size = e.last.loc + source.width_of(e.last) - tok.loc
    }
  }
  source.problem(p.s, "warning", tok.loc, id, [types.shown(e.t), types.shown(t), shown, left], size)
}

# n / d without what comes after the point.
fn whole_part(x) {
  v = floor(abs(x[1]) / x[2])
  if x[1] < 0 {
    return -v
  }
  return v
}

# A number with a point the way gcc shows it: 1.0e+10, with the 17 digits
# that tell all of them apart (9 for a float), without zeros at the end.
fn shown_point(e) {
  x = exact(e.b)
  if x == nil {
    return "Inf"
  }
  digits = 17
  if e.t.size == 4 {
    digits = 9
  }
  minus = ""
  n = abs(x[1])
  d = x[2]
  if x[1] < 0 {
    minus = "-"
  }
  if n == 0 {
    return "0.0"
  }
  power = 0
  while n >= 10 * d {
    d = d * 10
    power += 1
  }
  while n < d {
    n = n * 10
    power -= 1
  }
  all = floor(n * 10 ^ (digits - 1) * 2 / d + 1)
  all = floor(all / 2)
  if all >= 10 ^ digits {
    all = floor(all / 10)
    power += 1
  }
  t = "" + all
  while len(t) > 2 and t[len(t)] == "0" {
    t = t[1..len(t) - 1]
  }
  sign = "+"
  if power < 0 {
    sign = "-"
  }
  end = ""
  if e.t.size == 4 {
    end = "f"
  }
  return minus + t[1] + "." + t[2..len(t)] + "e" + sign + abs(power) + end
}

fn say(p, what, e, t, where, about, at) {
  if where == "argument" {
    source.warn(p.s, at, what + "_argument", [about.n, about.name])
    if about.tok != nil {
      source.note(p.s, about.tok, "but_argument", [types.shown(t), types.shown(e.t)])
    }
  } else {
    source.warn(p.s, at, what + "_" + where, [types.shown(t), types.shown(e.t)])
  }
}

fn no_fit(p, e, t, where, about, at) {
  if where == "argument" {
    source.wrong(p.s, at, "no_fit_argument", [about.n, about.name])
    if about.tok != nil {
      source.note(p.s, about.tok, "but_argument", [types.shown(t), types.shown(e.t)])
    }
  } else if where == "initial" and t.k == "struct" {
    source.wrong(p.s, at, "invalid_initializer", [])
  } else {
    source.wrong(p.s, at, "no_fit_" + where, [types.shown(t), types.shown(e.t)])
  }
}

# (t) e, as the program says.
fn cast(p, e, t, tok) {
  if t.k == "void" {
    return one("cast", e, t, tok)
  }
  e = value(p, e)
  if is_bad(e) or t.k == "bad" {
    return bad(tok)
  }
  if t.k == "struct" or t.k == "array" or t.k == "func" {
    if t.k == "struct" and e.t.k == "struct" and t.s.id == e.t.s.id {
      return e
    }
    source.wrong(p.s, tok, "cast_struct", [])
    return bad(tok)
  }
  if e.t.k == "struct" {
    if t.k == "ptr" {
      source.wrong(p.s, tok, "cast_pointer", [])
    } else {
      source.wrong(p.s, tok, "need_number", [types.shown(e.t)])
    }
    return bad(tok)
  }
  if e.t.k == "void" {
    source.wrong(p.s, tok, "void_value", [])
    return bad(tok)
  }
  if t.k == "ptr" and e.t.k == "float" {
    source.wrong(p.s, tok, "cast_pointer", [])
    return bad(tok)
  }
  if t.k == "float" and e.t.k == "ptr" {
    source.wrong(p.s, tok, "cast_from_pointer", [])
    return bad(tok)
  }
  x = as_type(e, t)
  if x.k == "num" or x.k == "fnum" {
    x.tok = tok
  } else if x.lv or x.t.k != t.k or x.t.name != t.name {
    # (int) x is no place any more.
    x = one("cast", e, t, tok)
  }
  if t.k == "ptr" and x.t.k == "ptr" and x.k != "cast" {
    y = types.copy(x)
    y.t = t
    y.lv = false
    if y.k == "num" {
      return y
    }
    return one("cast", e, t, tok)
  }
  return x
}

# ---------------------------------------------------------------- operators

fn no_operands(p, operator, a, b, tok) {
  source.wrong(p.s, tok, "operands", [operator, types.shown(plain(a.t)), types.shown(plain(b.t))])
  return bad(tok)
}

fn plain(t) {
  return types.without_const(t)
}

# How many bytes something of this type has, as an expression.
fn size_node(p, t, tok) {
  if t.k == "array" and t.vla != nil {
    return arith(p, "*", as_type(t.vla, types.ULONG), size_node(p, t.of, tok), tok)
  }
  n = types.size_of(t)
  if n == nil {
    n = 1
  }
  return number(n, types.ULONG, tok)
}

fn check_open(p, t, tok) {
  if t.k == "struct" and t.s.size == nil {
    source.wrong(p.s, tok, "pointer_open", [types.shown(t)])
    return true
  }
  return false
}

# The address a, moved by b items.
fn move(p, a, b, minus, tok) {
  t = a.t
  if check_open(p, t.of, tok) {
    return bad(tok)
  }
  b = as_type(b, types.LONG)
  size = size_node(p, t.of, tok)
  if size.k == "num" and b.k == "num" and a.k == "num" {
    by = b.v * size.v
    if minus {
      by = -by
    }
    return number(types.fit(t, a.v + by), t, tok)
  }
  e = node("move", plain(t), tok)
  e.a = a
  e.b = b
  e.size = size
  e.minus = minus
  return e
}

fn arith(p, operator, a, b, tok) {
  a = few_bits(value(p, a))
  b = few_bits(value(p, b))
  if is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  if a.t.k == "void" or b.t.k == "void" {
    source.wrong(p.s, tok, "void_value", [])
    return bad(tok)
  }
  if operator == "+" and a.t.k == "ptr" and b.t.k == "int" {
    return move(p, a, b, false, tok)
  }
  if operator == "+" and a.t.k == "int" and b.t.k == "ptr" {
    return move(p, b, a, false, tok)
  }
  if operator == "-" and a.t.k == "ptr" and b.t.k == "int" {
    return move(p, a, b, true, tok)
  }
  if operator == "-" and a.t.k == "ptr" and b.t.k == "ptr" {
    if not types.same(a.t.of, b.t.of) {
      return no_operands(p, operator, a, b, tok)
    }
    if check_open(p, a.t.of, tok) {
      return bad(tok)
    }
    e = node("apart", types.LONG, tok)
    e.a = a
    e.b = b
    e.size = size_node(p, a.t.of, tok)
    if a.k == "num" and b.k == "num" and e.size.k == "num" and e.size.v > 0 {
      return number(types.fit(types.LONG, worked_out("/", a.v - b.v, e.size.v)), types.LONG, tok)
    }
    return e
  }
  if not types.is_number(a.t) or not types.is_number(b.t) {
    return no_operands(p, operator, a, b, tok)
  }
  if operator in ["%", "&", "|", "^", "<<", ">>"] and (a.t.k == "float" or b.t.k == "float") {
    return no_operands(p, operator, a, b, tok)
  }
  if operator == "<<" or operator == ">>" {
    t = plain(types.promoted(a.t))
    a = as_type(a, t)
    b = as_type(b, plain(types.promoted(b.t)))
    if is_num(b) {
      if b.v < 0 {
        source.warn(p.s, tok, "shift_negative", [side(operator)])
      } else if b.v >= 8 * t.size {
        source.warn(p.s, tok, "shift_large", [side(operator)])
      } else if is_num(a) {
        if operator == "<<" {
          return number(types.fit(t, shift_left(a.v, b.v)), t, tok)
        }
        return number(shift_right(a.v, b.v), t, tok)
      }
    }
    return two("bin", operator, a, b, t, tok)
  }
  t = types.common(a.t, b.t)
  a = as_type(a, t)
  b = as_type(b, t)
  if is_num(b) and b.v == 0 and (operator == "/" or operator == "%") {
    source.warn(p.s, tok, "zero_division", [])
    return two("bin", operator, a, b, t, tok)
  }
  if is_num(a) and is_num(b) {
    v = worked_out(operator, a.v, b.v)
    fits = types.fit(t, v)
    if fits != v and t.signed {
      source.warn(p.s, tok, "integer_overflow", [types.shown(t), fits])
    }
    return number(fits, t, tok)
  }
  if a.k == "fnum" and b.k == "fnum" {
    x = exact(a.b)
    y = exact(b.b)
    if x != nil and y != nil and not (operator == "/" and y[1] == 0) {
      n = 0
      d = x[2] * y[2]
      if operator == "+" {
        n = x[1] * y[2] + y[1] * x[2]
      } else if operator == "-" {
        n = x[1] * y[2] - y[1] * x[2]
      } else if operator == "*" {
        n = x[1] * y[1]
      } else {
        n = x[1] * y[2]
        d = x[2] * y[1]
        if d < 0 {
          n = -n
          d = -d
        }
      }
      if n != 0 {
        return point(bits_for(t, n, d), t, tok)
      }
      return point(zero_of(operator, a.b, b.b), t, tok)
    }
  }
  return two("bin", operator, a, b, t, tok)
}

# 0 or -0: what comes out when a and b make 0.
fn zero_of(operator, a, b) {
  a_minus = a < 0 or a >= SIGN
  b_minus = b < 0 or b >= SIGN
  if operator == "+" and a_minus and b_minus or operator == "-" and a_minus and not b_minus {
    if a mod SIGN == 0 and b mod SIGN == 0 {
      return -SIGN
    }
    return 0
  }
  if (operator == "*" or operator == "/") and a_minus != b_minus {
    return -SIGN
  }
  return 0
}

fn side(operator) {
  if operator == "<<" {
    return "left"
  }
  return "right"
}

fn worked_out(operator, a, b) {
  if operator == "+" {
    return a + b
  }
  if operator == "-" {
    return a - b
  }
  if operator == "*" {
    return a * b
  }
  if operator == "&" {
    return bit_and(with_sign(a), with_sign(b))
  }
  if operator == "|" {
    return bit_or(with_sign(a), with_sign(b))
  }
  if operator == "^" {
    return bit_xor(with_sign(a), with_sign(b))
  }
  # Towards zero.
  q = floor(abs(a) / abs(b))
  if (a < 0) != (b < 0) {
    q = -q
  }
  if operator == "/" {
    return q
  }
  return a - q * b
}

# The same 64 bits as a number that may be below 0.
fn with_sign(n) {
  if n >= SIGN {
    return n - 2 * SIGN
  }
  return n
}

fn compared(p, operator, a, b, tok) {
  a = few_bits(value(p, a))
  b = few_bits(value(p, b))
  if is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  if types.is_number(a.t) and types.is_number(b.t) {
    t = types.common(a.t, b.t)
    a = as_type(a, t)
    b = as_type(b, t)
    if is_num(a) and is_num(b) {
      return number(one_if(holds(operator, a.v, b.v)), types.INT, tok)
    }
    if a.k == "fnum" and b.k == "fnum" {
      x = exact(a.b)
      y = exact(b.b)
      if x != nil and y != nil {
        return number(one_if(holds(operator, x[1] * y[2], y[1] * x[2])), types.INT, tok)
      }
    }
    return two("cmp", operator, a, b, types.INT, tok)
  }
  if a.t.k == "ptr" and b.t.k == "ptr" {
    x = a.t.of
    y = b.t.of
    if not types.same(x, y) and x.k != "void" and y.k != "void" and not are_chars(x, y) {
      source.warn(p.s, tok, "compare_pointers", [])
    }
    if is_num(a) and is_num(b) {
      return number(one_if(holds(operator, a.v, b.v)), types.INT, tok)
    }
    return two("cmp", operator, a, b, types.INT, tok)
  }
  if a.t.k == "ptr" and b.t.k == "int" or a.t.k == "int" and b.t.k == "ptr" {
    if not is_null(a) and not is_null(b) {
      source.warn(p.s, tok, "compare_int", [])
    }
    if a.t.k == "int" {
      a = as_type(a, b.t)
    } else {
      b = as_type(b, a.t)
    }
    return two("cmp", operator, a, b, types.INT, tok)
  }
  if a.t.k == "void" or b.t.k == "void" {
    source.wrong(p.s, tok, "void_value", [])
    return bad(tok)
  }
  return no_operands(p, operator, a, b, tok)
}

fn holds(operator, a, b) {
  if operator == "==" {
    return a == b
  }
  if operator == "!=" {
    return a != b
  }
  if operator == "<" {
    return a < b
  }
  if operator == "<=" {
    return a <= b
  }
  if operator == ">" {
    return a > b
  }
  return a >= b
}

fn one_if(yes) {
  if yes {
    return 1
  }
  return 0
}

# Whether a value known now is 0: 0 or 1, or nil when it is not known.
fn known_truth(e) {
  if e.k == "num" {
    return one_if(e.v != 0)
  }
  if e.k == "fnum" {
    return one_if(e.b != 0 and e.b != -SIGN)
  }
  if e.k == "decay" and e.a.k == "str" {
    return 1
  }
  return nil
}

fn both(p, operator, a, b, tok) {
  a = value(p, a)
  b = value(p, b)
  if is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  if not types.is_scalar(a.t) or not types.is_scalar(b.t) {
    return no_operands(p, operator, a, b, tok)
  }
  k = "or"
  if operator == "&&" {
    k = "and"
  }
  x = known_truth(a)
  y = known_truth(b)
  if x != nil {
    if x == 0 and k == "and" or x == 1 and k == "or" {
      return number(x, types.INT, tok)
    }
    if y != nil {
      return number(y, types.INT, tok)
    }
  }
  return two(k, operator, a, b, types.INT, tok)
}

fn not_true(p, a, tok) {
  a = value(p, a)
  if is_bad(a) {
    return bad(tok)
  }
  if not types.is_scalar(a.t) {
    source.wrong(p.s, tok, "unary_type", ["unary exclamation mark"])
    return bad(tok)
  }
  x = known_truth(a)
  if x != nil {
    return number(1 - x, types.INT, tok)
  }
  return one("not", a, types.INT, tok)
}

fn negated(p, operator, a, tok) {
  a = few_bits(value(p, a))
  if is_bad(a) {
    return bad(tok)
  }
  if not types.is_number(a.t) or operator == "~" and a.t.k != "int" {
    word = "unary minus"
    if operator == "~" {
      word = "bit-complement"
    } else if operator == "+" {
      word = "unary plus"
    }
    source.wrong(p.s, tok, "unary_type", [word])
    return bad(tok)
  }
  t = plain(types.promoted(a.t))
  a = as_type(a, t)
  if operator == "+" {
    if a.lv {
      return one("cast", a, t, tok)
    }
    return a
  }
  if is_num(a) {
    v = -a.v
    if operator == "~" {
      v -= 1
    }
    return number(types.fit(t, v), t, tok)
  }
  if a.k == "fnum" {
    if a.b < 0 {
      return point(a.b + SIGN, t, tok)
    }
    return point(a.b - SIGN, t, tok)
  }
  if operator == "~" {
    return one("inv", a, t, tok)
  }
  return one("neg", a, t, tok)
}

# c ? a : b
fn choice(p, c, a, b, tok) {
  c = truth(p, c)
  a = few_bits(value(p, a))
  b = few_bits(value(p, b))
  if is_bad(c) or is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  t = nil
  if types.is_number(a.t) and types.is_number(b.t) {
    t = types.common(a.t, b.t)
  } else if a.t.k == "void" or b.t.k == "void" {
    t = types.VOID
  } else if a.t.k == "struct" and b.t.k == "struct" and a.t.s.id == b.t.s.id {
    t = a.t
  } else if a.t.k == "ptr" and b.t.k == "ptr" {
    if is_null(a) and a.t.of.k == "void" {
      t = b.t
    } else if is_null(b) and b.t.of.k == "void" {
      t = a.t
    } else if types.same(a.t.of, b.t.of) {
      t = a.t
      if b.t.of.const {
        t = b.t
      }
    } else {
      if a.t.of.k != "void" and b.t.of.k != "void" {
        source.warn(p.s, tok, "choice_pointers", [])
      }
      t = types.VOIDS
    }
  } else if a.t.k == "ptr" and b.t.k == "int" {
    if not is_null(b) {
      source.warn(p.s, tok, "choice_int", [])
    }
    t = a.t
  } else if a.t.k == "int" and b.t.k == "ptr" {
    if not is_null(a) {
      source.warn(p.s, tok, "choice_int", [])
    }
    t = b.t
  } else {
    source.wrong(p.s, tok, "choice_types", [])
    return bad(tok)
  }
  if t.k == "int" or t.k == "float" or t.k == "ptr" {
    a = as_type(a, t)
    b = as_type(b, t)
  }
  x = known_truth(c)
  if x != nil and t.k != "void" {
    e = b
    if x == 1 {
      e = a
    }
    if e.lv {
      return one("cast", e, t, tok)
    }
    return e
  }
  e = two("choose", "", a, b, t, tok)
  e.c = c
  return e
}

# ---------------------------------------------------------------- places

# The address of a place, of a function, or of *p.
fn address(p, e, tok) {
  if is_bad(e) {
    return bad(tok)
  }
  if e.t.k == "func" {
    if e.k == "deref" {
      return e.a
    }
    return one("address", e, types.pointer(e.t), tok)
  }
  if not e.lv {
    source.wrong(p.s, tok, "address_of", [])
    return bad(tok)
  }
  if e.k == "member" and e.m.bits != nil {
    source.wrong(p.s, tok, "address_of_bits", [e.name])
    return bad(tok)
  }
  if e.k == "deref" {
    x = types.copy(e.a)
    x.lv = false
    if e.a.lv {
      return one("cast", e.a, e.a.t, tok)
    }
    return x
  }
  needs_address(p, e, tok)
  return one("address", e, types.pointer(e.t), tok)
}

# The variable that this place is a part of has to be in memory.
fn needs_address(p, e, tok) {
  while e.k == "member" or e.k == "index" and e.a.t.k == "array" {
    e = e.a
  }
  if e.k == "local" {
    e.v.mem = true
    if get(e.v, "register", false) {
      source.wrong(p.s, tok, "address_of_register", [e.v.name])
    }
  }
}

# *a
fn follow(p, a, tok) {
  a = value(p, a)
  if is_bad(a) {
    return bad(tok)
  }
  if a.t.k != "ptr" {
    source.wrong(p.s, tok, "deref_type", [types.shown(plain(a.t))])
    return bad(tok)
  }
  if a.t.of.k == "void" {
    source.warn(p.s, tok, "deref_void", [])
  }
  if a.k == "address" {
    return a.a
  }
  e = one("deref", a, a.t.of, tok)
  e.lv = true
  return e
}

# a[i]
fn item(p, a, i, tok) {
  if is_bad(a) or is_bad(i) {
    return bad(tok)
  }
  if a.t.k == "int" and (i.t.k == "ptr" or i.t.k == "array") {
    other = a
    a = i
    i = other
  }
  if a.t.k != "ptr" and a.t.k != "array" {
    source.wrong(p.s, tok, "subscript_of", [])
    return bad(tok)
  }
  i = value(p, i)
  if i.t.k != "int" {
    source.wrong(p.s, tok, "subscript_type", [])
    return bad(tok)
  }
  if a.t.of.k == "func" {
    source.wrong(p.s, tok, "subscript_function", [])
    return bad(tok)
  }
  if check_open(p, a.t.of, tok) {
    return bad(tok)
  }
  if a.t.k == "ptr" and a.t.of.k == "void" {
    source.warn(p.s, tok, "deref_void", [])
  }
  e = one("index", a, a.t.of, tok)
  e.lv = true
  e.i = as_type(i, types.LONG)
  e.size = size_node(p, a.t.of, tok)
  e.count = nil
  if a.t.k == "array" {
    if a.k == "local" and a.v.t.k == "array" {
      a.v.mem = true
    }
    if a.t.vla != nil {
      e.count = a.t.vla
    } else if a.t.count != nil and not is_last_member(a) {
      e.count = number(a.t.count, types.LONG, tok)
    }
  }
  return e
}

# An array at the end of a struct may go on after it: \{ int n; char s[1]; }
fn is_last_member(a) {
  if a.k != "member" or a.t.count != nil and a.t.count > 1 {
    return false
  }
  while a.k == "member" {
    members = a.a.t.s.members
    if a.a.t.s.word == "struct" and members[len(members)].name != a.m.name {
      return false
    }
    a = a.a
  }
  return true
}

# The way to a member through the structs without a name: a list of
# members, or nil.
fn find_member(s, name) {
  for m in s.members {
    if m.name == name {
      return [m]
    }
    if m.name == "" and m.t.k == "struct" and m.bits == nil {
      inner = find_member(m.t.s, name)
      if inner != nil {
        return [m] + inner
      }
    }
  }
  return nil
}

# a.name; `tok` is the name.
fn member(p, a, name, tok, sign) {
  if is_bad(a) {
    return bad(tok)
  }
  if a.t.k != "struct" {
    if a.t.k == "ptr" and a.t.of.k == "struct" {
      source.wrong(p.s, sign, "use_arrow", [text_of(a)])
      p.s.problems[len(p.s.problems)].put = "->"
    } else {
      source.wrong(p.s, sign, "member_of", [name.v])
    }
    return bad(tok)
  }
  if a.t.s.size == nil {
    source.wrong(p.s, sign, "open_struct", [types.shown(plain(a.t))])
    return bad(tok)
  }
  found = find_member(a.t.s, name.v)
  if found == nil {
    close = nil
    if p.close != nil {
      find_close = p.close
      close = find_close(name.v, member_names(a.t.s))
    }
    if close != nil {
      source.wrong(p.s, name, "no_member_like", [types.shown(plain(a.t)), name.v, close])
      p.s.problems[len(p.s.problems)].put = close
    } else {
      source.wrong(p.s, sign, "no_member", [types.shown(plain(a.t)), name.v])
    }
    return bad(tok)
  }
  e = a
  for m in found {
    x = one("member", e, m.t, tok)
    if e.t.const {
      x.t = types.with_const(m.t)
    }
    x.m = m
    x.name = m.name
    if m.name == "" {
      x.name = name.v
    }
    x.lv = e.lv
    e = x
  }
  return e
}

fn member_names(s) {
  names = []
  for m in s.members {
    if m.name != "" {
      push(names, m.name)
    } else if m.t.k == "struct" {
      names += member_names(m.t.s)
    }
  }
  return names
}

# ---------------------------------------------------------------- giving values

fn assigned(p, a, b, tok) {
  if is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  if a.t.k == "array" {
    source.wrong(p.s, tok, "assign_array", [])
    return bad(tok)
  }
  if not a.lv {
    source.wrong(p.s, tok, "not_a_place", ["left operand of assignment"])
    return bad(tok)
  }
  if is_fixed(p, a, tok, "assignment") {
    return bad(tok)
  }
  t = plain(a.t)
  b = for_place(p, b, t, "assign", tok)
  if is_bad(b) {
    return bad(tok)
  }
  return two("set", "=", a, b, t, tok)
}

# a op= b
fn changed(p, operator, a, b, tok) {
  if is_bad(a) or is_bad(b) {
    return bad(tok)
  }
  if a.t.k == "array" {
    source.wrong(p.s, tok, "assign_array", [])
    return bad(tok)
  }
  if not a.lv {
    source.wrong(p.s, tok, "not_a_place", ["left operand of assignment"])
    return bad(tok)
  }
  if is_fixed(p, a, tok, "assignment") {
    return bad(tok)
  }
  t = plain(a.t)
  # What it would be with a separate value, to find the types.
  x = value_of(a)
  y = arith(p, operator, x, b, tok)
  if is_bad(y) {
    return bad(tok)
  }
  if y.k == "move" {
    e = two("change", operator, a, y.b, t, tok)
    e.size = y.size
    e.calc = t
    return e
  }
  if not types.is_number(y.t) or not types.is_number(t) {
    return no_operands(p, operator, a, b, tok)
  }
  e = two("change", operator, a, y.b, t, tok)
  e.calc = y.t
  e.size = nil
  return e
}

# A place whose value is not known, so that nothing is worked out with it.
fn value_of(a) {
  x = types.copy(a)
  x.t = plain(a.t)
  return x
}

# ++ and --
fn stepped(p, a, by, after, tok) {
  if is_bad(a) {
    return bad(tok)
  }
  word = "increment"
  if by < 0 {
    word = "decrement"
  }
  if not a.lv or a.t.k == "array" {
    source.wrong(p.s, tok, "not_a_place", [word + " operand"])
    return bad(tok)
  }
  if not types.is_scalar(a.t) {
    source.wrong(p.s, tok, "unary_type", [word])
    return bad(tok)
  }
  if is_fixed(p, a, tok, word) {
    return bad(tok)
  }
  t = plain(a.t)
  e = one("step", a, t, tok)
  e.by = number(by, types.LONG, tok)
  if t.k == "ptr" {
    if check_open(p, t.of, tok) {
      return bad(tok)
    }
    e.by = arith(p, "*", number(by, types.LONG, tok), as_type(size_node(p, t.of, tok), types.LONG), tok)
  }
  e.after = after
  return e
}
