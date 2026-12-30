# raw
# What the operators of Python do with values of any kind.

import "../core"
import "arith"
import "bytes"
import "calls"
import "dicts"
import "errors"
import "files"
import "format"
import "generics"
import "kinds"
import "lists"
import "loops"
import "sets"
import "show"
import "strings"
import "texts"
import "types"

let EQ = 0
let NE = 1
let LT = 2
let LE = 3
let GT = 4
let GE = 5

# ---------------------------------------------------------------- names of the operators

fn sign(op) {
  if op == arith.ADD { return "+" }
  if op == arith.SUB { return "-" }
  if op == arith.MUL { return "*" }
  if op == arith.DIV { return "/" }
  if op == arith.FLOOR { return "//" }
  if op == arith.MOD { return "%" }
  if op == arith.POW { return "** or pow()" }
  if op == arith.MATMUL { return "@" }
  if op == arith.LEFT { return "<<" }
  if op == arith.RIGHT { return ">>" }
  if op == arith.AND { return "&" }
  if op == arith.OR { return "|" }
  return "^"
}

fn method_name(op) {
  if op == arith.ADD { return "__add__" }
  if op == arith.SUB { return "__sub__" }
  if op == arith.MUL { return "__mul__" }
  if op == arith.DIV { return "__truediv__" }
  if op == arith.FLOOR { return "__floordiv__" }
  if op == arith.MOD { return "__mod__" }
  if op == arith.POW { return "__pow__" }
  if op == arith.MATMUL { return "__matmul__" }
  if op == arith.LEFT { return "__lshift__" }
  if op == arith.RIGHT { return "__rshift__" }
  if op == arith.AND { return "__and__" }
  if op == arith.OR { return "__or__" }
  return "__xor__"
}

fn turned_name(op) {
  if op == arith.ADD { return "__radd__" }
  if op == arith.SUB { return "__rsub__" }
  if op == arith.MUL { return "__rmul__" }
  if op == arith.DIV { return "__rtruediv__" }
  if op == arith.FLOOR { return "__rfloordiv__" }
  if op == arith.MOD { return "__rmod__" }
  if op == arith.POW { return "__rpow__" }
  if op == arith.MATMUL { return "__rmatmul__" }
  if op == arith.LEFT { return "__rlshift__" }
  if op == arith.RIGHT { return "__rrshift__" }
  if op == arith.AND { return "__rand__" }
  if op == arith.OR { return "__ror__" }
  return "__rxor__"
}

fn into_name(op) {
  if op == arith.ADD { return "__iadd__" }
  if op == arith.SUB { return "__isub__" }
  if op == arith.MUL { return "__imul__" }
  if op == arith.DIV { return "__itruediv__" }
  if op == arith.FLOOR { return "__ifloordiv__" }
  if op == arith.MOD { return "__imod__" }
  if op == arith.POW { return "__ipow__" }
  if op == arith.MATMUL { return "__imatmul__" }
  if op == arith.LEFT { return "__ilshift__" }
  if op == arith.RIGHT { return "__irshift__" }
  if op == arith.AND { return "__iand__" }
  if op == arith.OR { return "__ior__" }
  return "__ixor__"
}

# ---------------------------------------------------------------- two operands

# The method that a class of the program has itself for something that
# built-in types do in their own way; MISSING if there is none.
fn own_method(t, name) {
  if bit_and(load32(t + 4), types.OWN + types.METHODS) == 0 {
    return kinds.MISSING
  }
  f = types.find(t, name)
  if types.is_usual(f) {
    return kinds.MISSING
  }
  return f
}

# Calls a method found that way.
fn call_own0(f, o) {
  k = types.kind(f)
  if k == kinds.FUNCTION {
    return calls.call1(f, o)
  }
  if k == kinds.BUILTIN {
    return calls.call1(f, types.as_self(f, o))
  }
  return calls.call0(types.bind(f, o, types.of(o)))
}

fn call_own1(f, o, a) {
  k = types.kind(f)
  if k == kinds.FUNCTION {
    return calls.call2(f, o, a)
  }
  if k == kinds.BUILTIN {
    return calls.call2(f, types.as_self(f, o), a)
  }
  if f == kinds.NONE {
    return types.NOT_IMPLEMENTED
  }
  return calls.call1(types.bind(f, o, types.of(o)), a)
}

fn call_own2(f, o, a, b) {
  if types.kind(f) == kinds.FUNCTION {
    return calls.call3(f, o, a, b)
  }
  return calls.call2(types.bind(f, o, types.of(o)), a, b)
}

# a op b by the methods of classes of the program: the result, or MISSING.
fn by_methods(op, a, b) {
  s = types.of(a)
  t = types.of(b)
  f = own_method(s, method_name(op))
  g = kinds.MISSING
  if s != t {
    g = own_method(t, turned_name(op))
  }
  if g != kinds.MISSING {
    # That of a class made from the other one goes first.
    if types.is_part_of(t, s) and g != types.find(s, turned_name(op)) {
      r = call_own1(g, b, a)
      if r != types.NOT_IMPLEMENTED {
        return r
      }
      g = kinds.MISSING
    }
  }
  if f != kinds.MISSING {
    r = call_own1(f, a, b)
    if r != types.NOT_IMPLEMENTED {
      return r
    }
  }
  if g != kinds.MISSING {
    r = call_own1(g, b, a)
    if r != types.NOT_IMPLEMENTED {
      return r
    }
  }
  return kinds.MISSING
}

fn add(a, b) {
  if arith.both_small(a, b) {
    return core.number(core.untag(a) + core.untag(b))
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) + core.unpacked(b)))
  }
  if texts.is_text(a) and texts.is_text(b) {
    return texts.join2(a, b)
  }
  return binary(arith.ADD, a, b)
}

fn sub(a, b) {
  if arith.both_small(a, b) {
    return core.number(core.untag(a) - core.untag(b))
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) - core.unpacked(b)))
  }
  return binary(arith.SUB, a, b)
}

fn mul(a, b) {
  if arith.both_small(a, b) {
    return arith.mul_small(a, b)
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) * core.unpacked(b)))
  }
  return binary(arith.MUL, a, b)
}

fn div(a, b) {
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) / core.unpacked(b)))
  }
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

fn matmul(a, b) {
  return binary(arith.MATMUL, a, b)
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

fn binary(op, a, b) {
  r = result(op, a, b)
  if r == kinds.MISSING {
    fail_operands(op, a, b, 0)
  }
  return r
}

fn fail_operands(op, a, b, into) {
  sb = core.sb_new()
  texts.add(sb, "unsupported operand type(s) for ")
  if into == 1 and op == arith.POW {
    texts.add(sb, "**")
  } else {
    texts.add(sb, sign(op))
  }
  if into == 1 {
    texts.add(sb, "=")
  }
  texts.add(sb, ": '")
  texts.add(sb, types.name_of(a))
  texts.add(sb, "' and '")
  texts.add(sb, types.name_of(b))
  texts.add(sb, "'")
  if op == arith.RIGHT and types.kind(a) == kinds.BUILTIN {
    if load(load(a + 8) + 40) == "print" {
      texts.add(sb, ". Did you mean \"print(<message>, file=<output_stream>)\"?")
    }
  }
  errors.type_error(texts.done(sb))
}

# The result, or MISSING when these values have none.
fn result(op, a, b) {
  given = b
  if types.kind(a) == kinds.INSTANCE or types.kind(b) == kinds.INSTANCE {
    r = by_methods(op, a, b)
    if r != kinds.MISSING {
      return r
    }
    a = types.inside(a)
    b = types.inside(b)
  }
  x = arith.number(a)
  y = arith.number(b)
  if x != kinds.MISSING and y != kinds.MISSING {
    return of_numbers(op, x, y, a, b)
  }
  k = types.kind(a)
  m = types.kind(b)
  if op == arith.ADD {
    return join(a, b)
  }
  if op == arith.MUL {
    if is_sequence(k) {
      return repeated(a, b, k)
    }
    if is_sequence(m) {
      return repeated(b, a, m)
    }
    return kinds.MISSING
  }
  if op == arith.MOD {
    if texts.is_text(a) {
      return format.percent(a, given)
    }
    if k == kinds.BYTES or k == kinds.BYTEARRAY {
      return bytes.percent(a, given)
    }
    return kinds.MISSING
  }
  if op == arith.OR or op == arith.AND or op == arith.SUB or op == arith.XOR {
    # What a dict has like a set goes together with anything that has items.
    if sets.is_like(k) and sets.is_like(m) or sets.is_view(k) or sets.is_view(m) {
      return sets.combine(op, a, b)
    }
    if op == arith.OR {
      if k == kinds.DICT and m == kinds.DICT {
        d = dicts.copy(a)
        dicts.add_all(d, b)
        return d
      }
      if may_be_type(a, k) and may_be_type(b, m) {
        return union(a, b)
      }
    }
  }
  return kinds.MISSING
}

fn may_be_type(v, k) {
  return k == kinds.TYPE or k == kinds.GENERIC or k == kinds.UNION or v == kinds.NONE
}

# int | str
fn union(a, b) {
  l = core.list_new(4)
  add_types(l, a)
  add_types(l, b)
  n = core.llen(l)
  if n == 1 {
    return core.lget(l, 0)
  }
  t = errors.tuple(n)
  mem_copy(t + 8, load(l + 16), 8 * n)
  u = core.alloc(16)
  store(u, kinds.UNION)
  store(u + 8, t)
  return u
}

fn add_types(l, a) {
  if types.kind(a) == kinds.UNION {
    t = load(a + 8)
    for i in 0..<load32(t + 4) {
      add_types(l, load(t + 8 + 8 * i))
    }
    return 0
  }
  if a == kinds.NONE {
    a = types.at(kinds.NONE_TYPE)
  }
  for i in 0..<core.llen(l) {
    if core.lget(l, i) == a {
      return 0
    }
  }
  core.lpush(l, a)
}

fn of_numbers(op, x, y, a, b) {
  if op == arith.ADD {
    return arith.add(x, y)
  }
  if op == arith.SUB {
    return arith.sub(x, y)
  }
  if op == arith.MUL {
    return arith.mul(x, y)
  }
  if op == arith.DIV {
    return arith.divide(x, y)
  }
  if op == arith.FLOOR {
    return arith.floor_divide(x, y)
  }
  if op == arith.MOD {
    return arith.modulo(x, y)
  }
  if op == arith.POW {
    return arith.power(x, y)
  }
  if op == arith.MATMUL {
    return kinds.MISSING
  }
  if not arith.is_whole(x) or not arith.is_whole(y) {
    return kinds.MISSING
  }
  if op == arith.LEFT or op == arith.RIGHT {
    return arith.shift_by(op, x, y)
  }
  r = arith.bitwise(op, x, y)
  if (a == kinds.TRUE or a == kinds.FALSE) and (b == kinds.TRUE or b == kinds.FALSE) {
    return core.truth(r == kinds.ONE)
  }
  return r
}

fn is_sequence(k) {
  return bit_and(k, 31) == kinds.TEXT or k == kinds.LIST or k == kinds.TUPLE or k == kinds.BYTES or k == kinds.BYTEARRAY
}

# Two sequences one after the other.
fn join(a, b) {
  k = types.kind(a)
  m = types.kind(b)
  if bit_and(k, 31) == kinds.TEXT {
    if bit_and(m, 31) == kinds.TEXT {
      return texts.join2(a, b)
    }
    errors.fail_for("can only concatenate str (not \"", b, "\") to str")
  }
  if k == kinds.LIST {
    if m == kinds.LIST {
      return lists.join2(a, b)
    }
    errors.fail_for("can only concatenate list (not \"", b, "\") to list")
  }
  if k == kinds.TUPLE {
    if m == kinds.TUPLE {
      return lists.join_tuples(a, b)
    }
    errors.fail_for("can only concatenate tuple (not \"", b, "\") to tuple")
  }
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    if m == kinds.BYTES or m == kinds.BYTEARRAY {
      return bytes.join2(a, b)
    }
    errors.fail5(kinds.TYPE_ERROR, "can't concat ", types.name_of(b), " to ", types.name_of(a), "")
  }
  return kinds.MISSING
}

fn repeated(a, b, k) {
  n = times(b)
  if bit_and(k, 31) == kinds.TEXT {
    return texts.repeat_text(a, n)
  }
  if k == kinds.LIST {
    return lists.repeat_list(a, n)
  }
  if k == kinds.TUPLE {
    return lists.repeat_tuple(a, n)
  }
  return bytes.repeat_bytes(a, n)
}

fn times(v) {
  n = arith.whole(v)
  if n == kinds.MISSING {
    n = index_or(v)
    if n == kinds.MISSING {
      errors.fail_for("can't multiply sequence by non-int of type '", v, "'")
    }
  }
  if bit_and(n, 1) == 0 {
    if arith.compare(n, kinds.ZERO) < 0 {
      return 0
    }
    errors.fail(kinds.OVERFLOW_ERROR, "cannot fit 'int' into an index-sized integer")
  }
  return core.untag(n)
}

# ---------------------------------------------------------------- a += b and so on

fn into(op, a, b) {
  k = types.kind(a)
  if k == kinds.INSTANCE {
    f = own_method(types.of(a), into_name(op))
    if f != kinds.MISSING {
      r = call_own1(f, a, b)
      if r != types.NOT_IMPLEMENTED {
        return r
      }
    } else {
      x = types.inside(a)
      if x != a and own_method(types.of(a), method_name(op)) == kinds.MISSING {
        r = change(op, x, b, types.kind(x))
        if r != kinds.MISSING {
          return a
        }
      }
    }
  } else {
    r = change(op, a, b, k)
    if r != kinds.MISSING {
      return a
    }
  }
  r = result(op, a, b)
  if r == kinds.MISSING {
    fail_operands(op, a, b, 1)
  }
  return r
}

# Changes the object a itself, if its kind can do that.
fn change(op, a, b, k) {
  if k == kinds.LIST {
    if op == arith.ADD {
      lists.l_extend(a, b)
      return a
    }
    if op == arith.MUL {
      lists.multiply(a, times(b))
      return a
    }
  }
  if k == kinds.SET {
    b = types.inside(b)
    if sets.is_like(types.kind(b)) and (op == arith.OR or op == arith.AND or op == arith.SUB or op == arith.XOR) {
      sets.become(a, sets.combine(op, a, b))
      return a
    }
  }
  if k == kinds.DICT and op == arith.OR {
    update_dict(a, b)
    return a
  }
  if k == kinds.BYTEARRAY and op == arith.ADD {
    bytes.extend(a, b)
    return a
  }
  return kinds.MISSING
}

fn into_add(a, b) {
  if arith.both_small(a, b) {
    return core.number(core.untag(a) + core.untag(b))
  }
  if core.is_packed(a) and core.is_packed(b) {
    return core.pack(bits(core.unpacked(a) + core.unpacked(b)))
  }
  if texts.is_text(a) and texts.is_text(b) {
    return texts.join2(a, b)
  }
  return into(arith.ADD, a, b)
}

# ---------------------------------------------------------------- one operand

fn negative(v) {
  x = arith.number(v)
  if types.kind(v) == kinds.INSTANCE {
    f = own_method(types.of(v), "__neg__")
    if f != kinds.MISSING {
      return call_own0(f, v)
    }
  }
  if x == kinds.MISSING {
    errors.fail_for("bad operand type for unary -: '", v, "'")
  }
  return arith.negate(x)
}

fn positive(v) {
  x = arith.number(v)
  if types.kind(v) == kinds.INSTANCE {
    f = own_method(types.of(v), "__pos__")
    if f != kinds.MISSING {
      return call_own0(f, v)
    }
  }
  if x == kinds.MISSING {
    errors.fail_for("bad operand type for unary +: '", v, "'")
  }
  return x
}

fn invert(v) {
  if types.kind(v) == kinds.INSTANCE {
    f = own_method(types.of(v), "__invert__")
    if f != kinds.MISSING {
      return call_own0(f, v)
    }
  }
  x = arith.whole(v)
  if x == kinds.MISSING {
    errors.fail_for("bad operand type for unary ~: '", v, "'")
  }
  return arith.invert(x)
}

# Whether v counts as true.
fn truth(v) {
  if below(v, 3) {
    return false
  }
  if bit_and(v, 1) == 1 or v == kinds.TRUE or core.is_packed(v) {
    return true
  }
  k = load32(v)
  if bit_and(k, 31) == kinds.TEXT or k == kinds.LIST or k == kinds.TUPLE or k == kinds.BYTES or k == kinds.BYTEARRAY {
    return load32(v + 4) != 0
  }
  if k == kinds.INSTANCE {
    f = types.special(v, "__bool__")
    if f != kinds.MISSING and not types.is_usual(f) {
      r = call_own0(f, v)
      if r != kinds.TRUE and r != kinds.FALSE {
        errors.fail_for("__bool__ should return bool, returned ", r, "")
      }
      return r == kinds.TRUE
    }
    f = own_method(types.of(v), "__len__")
    if f != kinds.MISSING {
      return length(v) != 0
    }
    x = types.inside(v)
    if x == v {
      return true
    }
    return truth(x)
  }
  if k == kinds.DICT or k == kinds.SET or k == kinds.FROZENSET or k == kinds.RANGE or k >= kinds.KEYS and k <= kinds.ITEMS {
    return length(v) != 0
  }
  if k == kinds.FLOAT or k == kinds.COMPLEX {
    return not arith.is_zero(v)
  }
  return true
}

# ---------------------------------------------------------------- comparing

# a op b as a value of Python.
fn compare(op, a, b) {
  if arith.both_small(a, b) {
    return core.truth(holds(op, (a > b) - (a < b)))
  }
  k = types.kind(a)
  m = types.kind(b)
  if k == kinds.INSTANCE or m == kinds.INSTANCE {
    r = compare_by_methods(op, a, b)
    if r != kinds.MISSING {
      return r
    }
    x = types.inside(a)
    y = types.inside(b)
    if x == a and k == kinds.INSTANCE or y == b and m == kinds.INSTANCE {
      # They are the same only if they are one object.
      if op == EQ {
        return core.truth(a == b)
      }
      if op == NE {
        return core.truth(a != b)
      }
      fail_order(op, a, b)
    }
    a = x
    b = y
  }
  return core.truth(relation(op, a, b))
}

# Whether that is true.
fn is_so(op, a, b) {
  return truth(compare(op, a, b))
}

fn eq(a, b) {
  return compare(EQ, a, b)
}

fn ne(a, b) {
  return compare(NE, a, b)
}

fn lt(a, b) {
  return compare(LT, a, b)
}

fn le(a, b) {
  return compare(LE, a, b)
}

fn gt(a, b) {
  return compare(GT, a, b)
}

fn ge(a, b) {
  return compare(GE, a, b)
}

# Whether the operator is true for the order c: -1, 0 or 1, or 2 for none.
fn holds(op, c) {
  if c == 2 {
    return op == NE
  }
  if op == EQ {
    return c == 0
  }
  if op == NE {
    return c != 0
  }
  if op == LT {
    return c < 0
  }
  if op == LE {
    return c <= 0
  }
  if op == GT {
    return c > 0
  }
  return c >= 0
}

fn compare_name(op) {
  if op == EQ { return "__eq__" }
  if op == NE { return "__ne__" }
  if op == LT { return "__lt__" }
  if op == LE { return "__le__" }
  if op == GT { return "__gt__" }
  return "__ge__"
}

fn compare_sign(op) {
  if op == EQ { return "==" }
  if op == NE { return "!=" }
  if op == LT { return "<" }
  if op == LE { return "<=" }
  if op == GT { return ">" }
  return ">="
}

# The operator for the two in the other order.
fn turned(op) {
  if op == LT { return GT }
  if op == LE { return GE }
  if op == GT { return LT }
  if op == GE { return LE }
  return op
}

fn compare_by_methods(op, a, b) {
  s = types.of(a)
  t = types.of(b)
  other_first = s != t and types.is_part_of(t, s)
  if other_first {
    r = answer(turned(op), t, b, a)
    if r != types.NOT_IMPLEMENTED {
      return r
    }
  }
  r = answer(op, s, a, b)
  if r != types.NOT_IMPLEMENTED {
    return r
  }
  if not other_first {
    r = answer(turned(op), t, b, a)
    if r != types.NOT_IMPLEMENTED {
      return r
    }
  }
  return kinds.MISSING
}

# What the method of a, whose type is t, says to a op b. A class without
# its own __ne__ gives the opposite of what its __eq__ says.
fn answer(op, t, a, b) {
  f = own_method(t, compare_name(op))
  if f != kinds.MISSING {
    return call_own1(f, a, b)
  }
  if op == NE {
    f = own_method(t, "__eq__")
    if f != kinds.MISSING {
      r = call_own1(f, a, b)
      if r == types.NOT_IMPLEMENTED {
        return r
      }
      return core.truth(not truth(r))
    }
  }
  return types.NOT_IMPLEMENTED
}

fn fail_order(op, a, b) {
  sb = core.sb_new()
  texts.add(sb, "'")
  texts.add(sb, compare_sign(op))
  texts.add(sb, "' not supported between instances of '")
  texts.add(sb, types.name_of(a))
  texts.add(sb, "' and '")
  texts.add(sb, types.name_of(b))
  texts.add(sb, "'")
  errors.type_error(texts.done(sb))
}

# Whether a op b is true, for values that are no instances of classes.
fn relation(op, a, b) {
  if op == EQ {
    return same(a, b)
  }
  if op == NE {
    return not same(a, b)
  }
  if texts.is_text(a) and texts.is_text(b) {
    return holds(op, texts.compare(a, b))
  }
  x = arith.number(a)
  y = arith.number(b)
  if x != kinds.MISSING and y != kinds.MISSING {
    if not arith.is_complex(x) and not arith.is_complex(y) {
      return holds(op, arith.compare(x, y))
    }
    fail_order(op, a, b)
  }
  k = types.kind(a)
  m = types.kind(b)
  if (k == kinds.LIST or k == kinds.TUPLE) and k == m {
    return sequence_relation(op, a, b)
  }
  if sets.is_like(k) and sets.is_like(m) {
    return sets.relation(op, a, b)
  }
  if (k == kinds.BYTES or k == kinds.BYTEARRAY) and (m == kinds.BYTES or m == kinds.BYTEARRAY) {
    return holds(op, bytes.compare(a, b))
  }
  fail_order(op, a, b)
}

# Where the items of a list or tuple are.
fn items_at(v) {
  if load32(v) == kinds.LIST {
    return load(v + 16)
  }
  return v + 8
}

fn sequence_relation(op, a, b) {
  i = 0
  while i < load32(a + 4) and i < load32(b + 4) {
    x = load(items_at(a) + 8 * i)
    y = load(items_at(b) + 8 * i)
    if not equal(x, y) {
      return is_so(op, x, y)
    }
    i += 1
  }
  n = load32(a + 4)
  m = load32(b + 4)
  return holds(op, (n > m) - (n < m))
}

# Whether two values are equal, the way lists and dicts look at it: one
# object is always equal to itself.
fn equal(a, b) {
  if a == b {
    return true
  }
  if bit_and(a, 1) == 1 and bit_and(b, 1) == 1 {
    return false
  }
  if types.kind(a) == kinds.INSTANCE or types.kind(b) == kinds.INSTANCE {
    return truth(compare(EQ, a, b))
  }
  return same(a, b)
}

# a == b for values that are no instances of classes.
fn same(a, b) {
  if texts.is_text(a) {
    if texts.is_text(b) {
      return texts.equal(a, b)
    }
    return false
  }
  x = arith.number(a)
  if x != kinds.MISSING {
    y = arith.number(b)
    if y == kinds.MISSING {
      return false
    }
    return arith.equal(x, y)
  }
  if a == b {
    return true
  }
  k = types.kind(a)
  m = types.kind(b)
  if k == 0 or m == 0 {
    return false
  }
  if k == m {
    if k == kinds.LIST or k == kinds.TUPLE {
      n = load32(a + 4)
      if n != load32(b + 4) {
        return false
      }
      i = 0
      while i < n {
        if i >= load32(a + 4) or i >= load32(b + 4) {
          return false
        }
        if not equal(load(items_at(a) + 8 * i), load(items_at(b) + 8 * i)) {
          return false
        }
        i += 1
      }
      return true
    }
    if k == kinds.DICT {
      return dicts.equal(a, b)
    }
    if k == kinds.RANGE {
      n = load(a + 32)
      if n != load(b + 32) {
        return false
      }
      if n == 0 {
        return true
      }
      return arith.equal(load(a + 8), load(b + 8)) and (n == 1 or arith.equal(load(a + 24), load(b + 24)))
    }
    if k == kinds.SLICE {
      return equal(load(a + 8), load(b + 8)) and equal(load(a + 16), load(b + 16)) and equal(load(a + 24), load(b + 24))
    }
    if k == kinds.BOUND {
      return load(a + 8) == load(b + 8) and load(a + 16) == load(b + 16)
    }
    if k == kinds.GENERIC {
      return load(a + 8) == load(b + 8) and same(load(a + 16), load(b + 16))
    }
    if k == kinds.UNION {
      return sets.same_items(load(a + 8), load(b + 8))
    }
  }
  if sets.is_like(k) and sets.is_like(m) {
    return sets.relation(EQ, a, b)
  }
  if (k == kinds.BYTES or k == kinds.BYTEARRAY) and (m == kinds.BYTES or m == kinds.BYTEARRAY) {
    return bytes.compare(a, b) == 0
  }
  return false
}

# ---------------------------------------------------------------- hashes

fn hash(v) {
  if bit_and(v, 1) == 1 or core.is_packed(v) {
    return arith.hash(v)
  }
  if below(v, 8) {
    if v == kinds.NONE {
      return 4238894112
    }
    return v == kinds.TRUE
  }
  k = load32(v)
  if bit_and(k, 31) == kinds.TEXT {
    return texts.hash(v)
  }
  if k == kinds.TUPLE {
    return hash_tuple(v)
  }
  if k == kinds.BIG or k == kinds.FLOAT or k == kinds.COMPLEX {
    return arith.hash(v)
  }
  if k == kinds.INSTANCE {
    f = types.special(v, "__hash__")
    if f == kinds.NONE {
      fail_hash(v)
    }
    if f != kinds.MISSING and not types.is_usual(f) {
      h = arith.whole(call_own0(f, v))
      if h == kinds.MISSING {
        errors.type_error("__hash__ method should return an integer")
      }
      if bit_and(h, 1) == 0 {
        return arith.hash(h)
      }
      h = core.untag(h)
      if h == -1 {
        h = -2
      }
      return h
    }
    x = types.inside(v)
    if x != v {
      return hash(x)
    }
    return shift_right(v, 4)
  }
  if k == kinds.FROZENSET {
    return sets.hash(v)
  }
  if k == kinds.BYTES {
    return bytes.hash(v)
  }
  if k == kinds.LIST or k == kinds.DICT or k == kinds.SET or k == kinds.BYTEARRAY or k == kinds.KEYS or k == kinds.ITEMS {
    fail_hash(v)
  }
  if k == kinds.RANGE or k == kinds.SLICE {
    t = errors.tuple(3)
    store(t + 8, load(v + 8))
    store(t + 16, load(v + 16))
    store(t + 24, load(v + 24))
    if k == kinds.RANGE {
      store(t + 8, core.small(load(v + 32)))
      store(t + 16, load(v + 8))
    }
    return hash_tuple(t)
  }
  if k == kinds.BOUND {
    return bit_xor(shift_right(load(v + 8), 4), shift_right(load(v + 16), 4))
  }
  if k == kinds.GENERIC {
    return bit_xor(hash(load(v + 8)), hash(load(v + 16)))
  }
  if k == kinds.UNION {
    h = 0
    t = load(v + 8)
    for i in 0..<load32(t + 4) {
      h = bit_xor(h, hash(load(t + 8 + 8 * i)))
    }
    return h
  }
  return shift_right(v, 4)
}

fn fail_hash(v) {
  errors.fail_for("unhashable type: '", v, "'")
}

fn hash_tuple(t) {
  n = load32(t + 4)
  h = 2870177450012600261
  for i in 0..<n {
    h += hash(load(t + 8 + 8 * i)) * -4417276706812531889
    h = rotate_left(h, 31)
    h = h * -7046029288634856825
  }
  h += bit_xor(n, 2870177450013471926)
  if h == -1 {
    return 1546275796
  }
  return h
}

# ---------------------------------------------------------------- length and places

fn length(v) {
  k = types.kind(v)
  if bit_and(k, 31) == kinds.TEXT or k == kinds.LIST or k == kinds.TUPLE or k == kinds.BYTES or k == kinds.BYTEARRAY {
    return load32(v + 4)
  }
  if k == kinds.DICT {
    return dicts.count(v)
  }
  if k == kinds.SET or k == kinds.FROZENSET {
    return sets.count(v)
  }
  if k >= kinds.KEYS and k <= kinds.ITEMS {
    return dicts.count(load(v + 8))
  }
  if k == kinds.RANGE {
    return load(v + 32)
  }
  if k == kinds.INSTANCE {
    f = own_method(types.of(v), "__len__")
    if f != kinds.MISSING {
      n = call_own0(f, v)
      x = arith.whole(n)
      if x == kinds.MISSING {
        errors.fail_for("'", n, "' object cannot be interpreted as an integer")
      }
      if x < kinds.ZERO {
        errors.value_error("__len__() should return >= 0")
      }
      return core.untag(x)
    }
    x = types.inside(v)
    if x != v {
      return length(x)
    }
  }
  if k == kinds.MEMORYVIEW {
    return length(load(v + 8))
  }
  if k == kinds.TYPE {
    f = own_method(types.of(v), "__len__")
    if f != kinds.MISSING {
      return core.untag(call_own0(f, v))
    }
  }
  errors.fail_for("object of type '", v, "' has no len()")
}

# The whole number that a value stands for as a place, or MISSING.
fn index_or(v) {
  x = arith.whole(v)
  if x == kinds.MISSING and types.kind(v) == kinds.INSTANCE {
    f = types.special(v, "__index__")
    if f != kinds.MISSING {
      r = call_own0(f, v)
      x = arith.whole(r)
      if x == kinds.MISSING {
        errors.fail_for("__index__ returned non-int (type ", r, ")")
      }
    }
  }
  return x
}

fn index(v) {
  x = index_or(v)
  if x == kinds.MISSING {
    errors.fail_for("'", v, "' object cannot be interpreted as an integer")
  }
  return x
}

# The same as a plain number; very large ones become the largest.
fn plain(v) {
  x = index(v)
  if bit_and(x, 1) == 1 {
    return core.untag(x)
  }
  if arith.compare(x, kinds.ZERO) < 0 {
    return core.MIN_SMALL
  }
  return core.MAX_SMALL
}

# What a slice takes of n items: the first place, the step and how many are
# left in these three.
var FROM = 0
var STEP = 1
var COUNT = 0

fn cut(s, n) {
  start = load(s + 8)
  stop = load(s + 16)
  step = load(s + 24)
  STEP = 1
  if step != kinds.NONE {
    STEP = slice_index(step)
    if STEP == 0 {
      errors.value_error("slice step cannot be zero")
    }
  }
  step = STEP
  low = 0
  high = n
  if step < 0 {
    low = -1
    high = n - 1
  }
  a = low
  b = high
  if step < 0 {
    a = high
    b = low
  }
  if start != kinds.NONE {
    a = into_bounds(slice_index(start), n, low, high)
  }
  if stop != kinds.NONE {
    b = into_bounds(slice_index(stop), n, low, high)
  }
  STEP = step
  FROM = a
  COUNT = 0
  if step > 0 and b > a {
    COUNT = (b - a - 1) / step + 1
  } else if step < 0 and b < a {
    COUNT = (a - b - 1) / (0 - step) + 1
  }
}

fn into_bounds(i, n, low, high) {
  if i < 0 {
    i += n
    if i < low {
      return low
    }
    return i
  }
  if i > high {
    return high
  }
  return i
}

fn slice_index(v) {
  x = index_or(v)
  if x == kinds.MISSING {
    errors.type_error("slice indices must be integers or None or have an __index__ method")
  }
  return plain(x)
}

fn slice(a, b, step) {
  s = core.alloc(32)
  store(s, kinds.SLICE)
  store(s + 8, a)
  store(s + 16, b)
  store(s + 24, step)
  return s
}

# o[i]
fn item(o, i) {
  if bit_and(o, 3) != 0 or below(o, 8) {
    fail_item(o)
  }
  k = load32(o)
  if k == kinds.LIST or k == kinds.TUPLE {
    if bit_and(i, 1) == 1 {
      n = core.untag(i)
      count = load32(o + 4)
      if n < 0 {
        n += count
      }
      if not below(n, count) {
        if k == kinds.LIST {
          errors.fail(kinds.INDEX_ERROR, "list index out of range")
        }
        errors.fail(kinds.INDEX_ERROR, "tuple index out of range")
      }
      return load(items_at(o) + 8 * n)
    }
    if types.kind(i) == kinds.SLICE {
      return lists.part(o, i)
    }
    x = index_or(i)
    if x == kinds.MISSING {
      if k == kinds.LIST {
        errors.fail_for("list indices must be integers or slices, not ", i, "")
      }
      errors.fail_for("tuple indices must be integers or slices, not ", i, "")
    }
    if bit_and(x, 1) == 0 {
      errors.fail(kinds.INDEX_ERROR, "cannot fit 'int' into an index-sized integer")
    }
    return item(o, x)
  }
  if k == kinds.DICT {
    return dicts.item(o, i)
  }
  if bit_and(k, 31) == kinds.TEXT {
    return text_item(o, i)
  }
  if k == kinds.INSTANCE {
    return item_of_instance(o, i)
  }
  if k == kinds.RANGE {
    return loops.range_item(o, i)
  }
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    return bytes.item(o, i)
  }
  if k == kinds.TYPE {
    return item_of_type(o, i)
  }
  if k == kinds.MEMORYVIEW {
    return item(load(o + 8), i)
  }
  if k == kinds.MATCH {
    f = types.find(types.of(o), "group")
    return calls.call2(f, o, i)
  }
  if k == kinds.GENERIC or k == kinds.UNION {
    return generics.item(o, i)
  }
  fail_item(o)
}

fn fail_item(o) {
  if types.is_type(o) {
    errors.fail3(kinds.TYPE_ERROR, "type '", load(o + 8), "' is not subscriptable")
  }
  errors.fail_for("'", o, "' object is not subscriptable")
}

fn text_item(t, i) {
  if types.kind(i) == kinds.SLICE {
    return strings.slice(t, i)
  }
  x = i
  if bit_and(i, 1) == 0 {
    x = index_or(i)
    if x == kinds.MISSING {
      errors.fail_for("string indices must be integers, not '", i, "'")
    }
    if bit_and(x, 1) == 0 {
      errors.fail(kinds.INDEX_ERROR, "cannot fit 'int' into an index-sized integer")
    }
  }
  n = core.untag(x)
  count = texts.size(t)
  if n < 0 {
    n += count
  }
  if not below(n, count) {
    errors.fail(kinds.INDEX_ERROR, "string index out of range")
  }
  return texts.one(texts.at(t, n))
}

fn item_of_instance(o, i) {
  t = types.of(o)
  f = own_method(t, "__getitem__")
  if f != kinds.MISSING {
    return call_own1(f, o, i)
  }
  x = types.inside(o)
  if x == o {
    fail_item(o)
  }
  if load32(x) == kinds.DICT {
    p = dicts.find(x, i, hash(i))
    if p != 0 {
      if load(p + 16) != kinds.MISSING {
        return load(p + 16)
      }
    }
    f = own_method(t, "__missing__")
    if f != kinds.MISSING {
      return call_own1(f, o, i)
    }
    f = types.find(t, "__missing__")
    if f != kinds.MISSING {
      return calls.call2(f, o, i)
    }
    dicts.fail_key(i)
  }
  return item(x, i)
}

# list[int], or the class of an enum by a name.
fn item_of_type(t, i) {
  f = own_method(types.of(t), "__getitem__")
  if f != kinds.MISSING {
    return call_own1(f, t, i)
  }
  f = types.find(t, "__class_getitem__")
  if f != kinds.MISSING {
    return calls.call1(types.get(t, "__class_getitem__"), i)
  }
  if bit_and(load32(t + 4), types.GENERIC_TYPE) == 0 {
    fail_item(t)
  }
  return generics.b_generic(t, i)
}

# o[i] = v
fn set_item(o, i, v) {
  k = types.kind(o)
  if k == kinds.LIST {
    lists.set_item(o, i, v)
    return 0
  }
  if k == kinds.DICT {
    dicts.set(o, i, v)
    return 0
  }
  if k == kinds.INSTANCE {
    f = own_method(types.of(o), "__setitem__")
    if f != kinds.MISSING {
      call_own2(f, o, i, v)
      return 0
    }
    x = types.inside(o)
    if x != o {
      set_item(x, i, v)
      return 0
    }
  }
  if k == kinds.BYTEARRAY {
    bytes.set_item(o, i, v)
    return 0
  }
  if k == kinds.TYPE {
    f = own_method(types.of(o), "__setitem__")
    if f != kinds.MISSING {
      call_own2(f, o, i, v)
      return 0
    }
  }
  errors.fail_for("'", o, "' object does not support item assignment")
}

# del o[i]
fn delete_item(o, i) {
  k = types.kind(o)
  if k == kinds.LIST {
    lists.delete_item(o, i)
    return 0
  }
  if k == kinds.DICT {
    dicts.delete(o, i)
    return 0
  }
  if k == kinds.INSTANCE {
    f = own_method(types.of(o), "__delitem__")
    if f != kinds.MISSING {
      call_own1(f, o, i)
      return 0
    }
    x = types.inside(o)
    if x != o {
      delete_item(x, i)
      return 0
    }
  }
  if k == kinds.BYTEARRAY {
    bytes.delete_item(o, i)
    return 0
  }
  if k == 0 or bit_and(k, 31) == kinds.TEXT or k == kinds.TUPLE or k == kinds.RANGE or k == kinds.BYTES {
    errors.fail_for("'", o, "' object doesn't support item deletion")
  }
  errors.fail_for("'", o, "' object does not support item deletion")
}

# ---------------------------------------------------------------- in

# Whether x is in c.
fn contains(x, c) {
  k = types.kind(c)
  if k == kinds.LIST or k == kinds.TUPLE {
    i = 0
    while i < load32(c + 4) {
      if equal(load(items_at(c) + 8 * i), x) {
        return true
      }
      i += 1
    }
    return false
  }
  if k == kinds.DICT {
    return dicts.get(c, x) != kinds.MISSING
  }
  if k == kinds.SET or k == kinds.FROZENSET {
    return sets.has_item(c, x)
  }
  if bit_and(k, 31) == kinds.TEXT {
    y = types.inside(x)
    if not texts.is_text(y) {
      errors.fail_for("'in <string>' requires string as left operand, not ", x, "")
    }
    return texts.contains(c, y)
  }
  if k == kinds.KEYS {
    return dicts.get(load(c + 8), x) != kinds.MISSING
  }
  if k == kinds.RANGE {
    n = arith.number(x)
    if n != kinds.MISSING {
      return loops.range_has(c, n)
    }
  }
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    return bytes.contains(x, c)
  }
  if k == kinds.INSTANCE {
    f = own_method(types.of(c), "__contains__")
    if f != kinds.MISSING {
      return truth(call_own1(f, c, x))
    }
    y = types.inside(c)
    if y != c and own_method(types.of(c), "__iter__") == kinds.MISSING {
      return contains(x, y)
    }
  }
  if k == kinds.TYPE {
    f = own_method(types.of(c), "__contains__")
    if f != kinds.MISSING {
      return truth(call_own1(f, c, x))
    }
  }
  if not loops.can_go_through(c) {
    errors.fail_for("argument of type '", c, "' is not iterable")
  }
  it = loops.iter(c)
  while true {
    y = loops.next(it)
    if y == kinds.MISSING {
      return false
    }
    if equal(y, x) {
      return true
    }
  }
}

# ---------------------------------------------------------------- dicts from other values

# What dict.update does with its argument.
fn update_dict(d, v) {
  x = types.inside(v)
  if types.kind(x) == kinds.DICT {
    if x == v or own_method(types.of(v), "keys") == kinds.MISSING {
      dicts.add_all(d, x)
      return 0
    }
  }
  if types.kind(v) != kinds.LIST and types.kind(v) != kinds.TUPLE and bit_and(v, 3) == 0 and below(8, v) {
    keys = types.get_or(v, "keys")
    if keys != kinds.MISSING {
      it = loops.iter(calls.call0(keys))
      while true {
        key = loops.next(it)
        if key == kinds.MISSING {
          return 0
        }
        dicts.set(d, key, item(v, key))
      }
    }
  }
  it = loops.iter(v)
  i = 0
  while true {
    y = loops.next(it)
    if y == kinds.MISSING {
      return 0
    }
    if not loops.can_go_through(y) {
      sb = core.sb_new()
      texts.add(sb, "cannot convert dictionary update sequence element #")
      core.sb_int(sb, i)
      texts.add(sb, " to a sequence")
      errors.type_error(texts.done(sb))
    }
    t = lists.to_tuple(y)
    if load32(t + 4) != 2 {
      sb = core.sb_new()
      texts.add(sb, "dictionary update sequence element #")
      core.sb_int(sb, i)
      texts.add(sb, " has length ")
      core.sb_int(sb, load32(t + 4))
      texts.add(sb, "; 2 is required")
      errors.value_error(texts.done(sb))
    }
    dicts.set(d, load(t + 8), load(t + 16))
    i += 1
  }
}
