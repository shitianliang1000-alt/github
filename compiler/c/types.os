# The types of C, with the sizes they have on 64-bit computers (LP64).
#
#   k       void, int, float, ptr, array, func, struct (also a union) or bad
#           (something was wrong: nothing more is said about it)
#   name    how messages call it, for void, int and float
#   size    in bytes; for an array and a struct see size_of
#   signed, rank   for whole numbers: rank 0 _Bool, 1 char, 2 short, 3 int,
#           4 long, 5 long long; for float 1, double 2, long double 3
#   of      what a pointer points to, the items of an array, or what a
#           function returns
#   count   how many items an array has (nil: not known); `vla` is the
#           expression that says it while the program runs
#   params  the types that a function takes (nil: not known), and `rest`
#           whether more can follow
#   s       a struct: {tag, word, members, size, align, done, loc}
#   const   whether it cannot be changed
#   id      for an enum: which one
#
# A member of a struct is {name, t, at, bits, from, loc}: `at` is its place in
# bytes, and one with only some bits has `bits` of them, from bit `from` on.

fn new_type(k, name, size) {
  return {
    k: k, name: name, size: size, signed: true, rank: 0, of: nil, count: nil,
    vla: nil, params: nil, rest: false, s: nil, const: false, names: nil,
    id: nil
  }
}

fn whole_type(name, size, signed, rank) {
  t = new_type("int", name, size)
  t.signed = signed
  t.rank = rank
  return t
}

fn float_type(name, size, rank) {
  t = new_type("float", name, size)
  t.rank = rank
  return t
}

let VOID = new_type("void", "void", 1)
let BAD = new_type("bad", "int", 4)
let BOOL = whole_type("_Bool", 1, false, 0)
let CHAR = whole_type("char", 1, true, 1)
let SCHAR = whole_type("signed char", 1, true, 1)
let UCHAR = whole_type("unsigned char", 1, false, 1)
let SHORT = whole_type("short int", 2, true, 2)
let USHORT = whole_type("short unsigned int", 2, false, 2)
let INT = whole_type("int", 4, true, 3)
let UINT = whole_type("unsigned int", 4, false, 3)
let LONG = whole_type("long int", 8, true, 4)
let ULONG = whole_type("long unsigned int", 8, false, 4)
let LLONG = whole_type("long long int", 8, true, 5)
let ULLONG = whole_type("long long unsigned int", 8, false, 5)
let FLOAT = float_type("float", 4, 1)
let DOUBLE = float_type("double", 8, 2)
let LDOUBLE = float_type("long double", 16, 3)

fn pointer(t) {
  p = new_type("ptr", nil, 8)
  p.of = t
  return p
}

fn array(t, count) {
  a = new_type("array", nil, nil)
  a.of = t
  a.count = count
  return a
}

fn func_type(t, params, rest) {
  f = new_type("func", nil, 1)
  f.of = t
  f.params = params
  f.rest = rest
  return f
}

let CHARS = pointer(CHAR)
let VOIDS = pointer(VOID)

fn copy(t) {
  c = {}
  for k, v in t {
    c[k] = v
  }
  return c
}

fn with_const(t) {
  if t.const or t.k == "bad" {
    return t
  }
  if t.k == "array" {
    # Its items are what cannot be changed.
    a = copy(t)
    a.of = with_const(t.of)
    return a
  }
  c = copy(t)
  c.const = true
  return c
}

fn without_const(t) {
  if not t.const {
    return t
  }
  c = copy(t)
  c.const = false
  return c
}

# How many bytes it takes, or nil when that is not known.
fn size_of(t) {
  if t.k == "array" {
    if t.count == nil {
      return nil
    }
    n = size_of(t.of)
    if n == nil {
      return nil
    }
    return n * t.count
  }
  if t.k == "struct" {
    return t.s.size
  }
  return t.size
}

fn align_of(t) {
  if t.k == "array" {
    return align_of(t.of)
  }
  if t.k == "struct" {
    return t.s.align
  }
  return t.size
}

fn round_up(n, step) {
  return n + (-n) mod step
}

fn is_int(t) {
  return t.k == "int"
}

fn is_number(t) {
  return t.k == "int" or t.k == "float"
}

# Whether it is one value: a number or an address.
fn is_scalar(t) {
  return t.k == "int" or t.k == "float" or t.k == "ptr"
}

# Whether nothing is known about its size.
fn is_open(t) {
  return t.k == "void" or t.k == "func" or t.vla == nil and size_of(t) == nil
}

# Whether two types are the same, but for const.
fn same(a, b) {
  if a.k != b.k {
    return false
  }
  if a.k == "int" or a.k == "float" {
    if a.id == b.id {
      return a.name == b.name
    }
    if a.id != nil and b.id != nil {
      return false
    }
    # An enum is worth as much as the type that its numbers need.
    if a.id != nil {
      return enum_base(a) == b.name
    }
    return a.name == enum_base(b)
  }
  if a.k == "ptr" {
    return same(a.of, b.of)
  }
  if a.k == "array" {
    return same(a.of, b.of) and (a.count == nil or b.count == nil or a.count == b.count)
  }
  if a.k == "struct" {
    return a.s.id == b.s.id
  }
  if a.k == "func" {
    if not same(a.of, b.of) {
      return false
    }
    if a.params == nil or b.params == nil {
      return true
    }
    if len(a.params) != len(b.params) or a.rest != b.rest {
      return false
    }
    for i, p in a.params {
      if not same(p, b.params[i]) {
        return false
      }
    }
  }
  return true
}

fn enum_base(t) {
  if t.size == 8 {
    return LONG.name
  }
  if t.signed {
    return INT.name
  }
  return UINT.name
}

# What small whole numbers become before something is worked out with them.
fn promoted(t) {
  if t.k == "int" and t.rank < 3 {
    return INT
  }
  if t.k == "int" and t.id != nil {
    if t.size == 8 {
      return LONG
    }
    if t.signed {
      return INT
    }
    return UINT
  }
  return t
}

# The type that two numbers have in common.
fn common(a, b) {
  if a.k == "float" or b.k == "float" {
    if a.k != "float" {
      return without_const(b)
    }
    if b.k != "float" or a.rank >= b.rank {
      return without_const(a)
    }
    return without_const(b)
  }
  a = without_const(promoted(a))
  b = without_const(promoted(b))
  if a.signed == b.signed {
    if a.rank >= b.rank {
      return a
    }
    return b
  }
  if a.signed {
    other = a
    a = b
    b = other
  }
  # a has no sign, b has one.
  if a.rank >= b.rank {
    return a
  }
  if b.size > a.size {
    return b
  }
  if b.rank == 4 {
    return ULONG
  }
  return ULLONG
}

# A number as this type of whole numbers keeps it.
fn fit(t, n) {
  if t.rank == 0 and t.k == "int" {
    if n != 0 {
      return 1
    }
    return 0
  }
  if t.k != "int" {
    n = n mod 18446744073709551616
    return n
  }
  all = 2 ^ (8 * t.size)
  n = n mod all
  if t.signed and n >= all / 2 {
    n -= all
  }
  return n
}

# ---------------------------------------------------------------- showing types

fn shown(t) {
  return declared(t, "")
}

# A declaration of `inner`, the way gcc writes types.
fn declared(t, inner) {
  if t.k == "ptr" {
    star = "*"
    if t.const {
      star = "* const"
      if inner != "" {
        star += " "
      }
    }
    if t.of.k == "array" or t.of.k == "func" {
      return declared(t.of, "(" + star + inner + ")")
    }
    return declared(t.of, star + inner)
  }
  if t.k == "array" {
    n = ""
    if t.count != nil {
      n = str(t.count)
    }
    return declared(t.of, inner + "[" + n + "]")
  }
  if t.k == "func" {
    params = []
    if t.params != nil {
      for p in t.params {
        push(params, shown(p))
      }
      if t.rest {
        push(params, "...")
      }
      if len(params) == 0 {
        push(params, "void")
      }
    }
    return declared(t.of, inner + "(" + join(params, ",  ") + ")")
  }
  name = base_name(t)
  if inner != "" {
    if starts_with(inner, "(") and not starts_with(inner, "(*") or starts_with(inner, "[") {
      return name + inner
    }
    return name + " " + inner
  }
  return name
}

fn base_name(t) {
  if t.k == "struct" {
    name = t.s.word + " " + t.s.tag
    if t.s.tag == "" {
      name = t.s.word + " <anonymous>"
    }
  } else {
    name = t.name
  }
  if t.const {
    return "const " + name
  }
  return name
}
