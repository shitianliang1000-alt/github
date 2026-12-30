# raw
# How values look as texts: what repr and str give.

import "../big"
import "../core"
import "../numbers"
import "arith"
import "bytes"
import "calls"
import "codecs"
import "dicts"
import "errors"
import "files"
import "imports"
import "kinds"
import "letters"
import "loops"
import "ops"
import "sets"
import "texts"
import "types"

# str of whole numbers with more digits is an error, so that nobody can keep
# a program busy with a large number.
# How many digits a whole number may have as a text; 0: any number.
var MOST_DIGITS = 4300

# The lists, dicts and so on that are being shown, so that one that is in
# itself does not go on for ever.
var OPEN = 0

fn repr(v) {
  sb = core.sb_new()
  add_repr(sb, v)
  return texts.done(sb)
}

fn text(v) {
  if texts.is_text(v) {
    return v
  }
  if bit_and(v, 1) == 1 {
    return core.int_text(core.untag(v))
  }
  sb = core.sb_new()
  add_text(sb, v)
  return texts.done(sb)
}

# What a method of the program says about v.
fn add_answer(sb, f, v, mistake) {
  r = ops.call_own0(f, v)
  if not texts.is_text(types.inside(r)) {
    errors.fail_for(mistake, r, ")")
  }
  texts.add(sb, types.inside(r))
}

# Whether Python calls this method of a built-in type a slot wrapper: the
# special ones, but for these.
fn is_slot(name, kind) {
  n = texts.size(name)
  if n < 5 {
    return false
  }
  if texts.at(name, 0) != 95 or texts.at(name, 1) != 95 or texts.at(name, n - 1) != 95 {
    return false
  }
  if name == "__getitem__" and (kind == kinds.LIST or kind == kinds.DICT) or name == "__contains__" and (kind == kinds.DICT or kind == kinds.SET) {
    return false
  }
  sb = core.sb_new()
  core.sb_char(sb, 32)
  texts.add(sb, name)
  core.sb_char(sb, 32)
  return not texts.contains(" __bytes__ __ceil__ __class_getitem__ __complex__ __dir__ __floor__ __format__ __getnewargs__ __getstate__ __instancecheck__ __reduce__ __reduce_ex__ __reversed__ __round__ __set_name__ __setstate__ __sizeof__ __subclasscheck__ __subclasses__ __trunc__ ", texts.done(sb))
}

# What str gives.
fn add_text(sb, v) {
  if texts.is_text(v) {
    texts.add(sb, v)
    return 0
  }
  k = types.kind(v)
  if k == kinds.INSTANCE or k == kinds.TYPE {
    t = types.of(v)
    f = ops.own_method(t, "__str__")
    if f != kinds.MISSING {
      add_answer(sb, f, v, "__str__ returned non-string (type ")
      return 0
    }
  }
  if k == kinds.INSTANCE {
    if errors.is_error(v) {
      add_error_text(sb, v)
      return 0
    }
    if ops.own_method(t, "__repr__") == kinds.MISSING {
      x = types.inside(v)
      if x != v {
        add_text(sb, x)
        return 0
      }
    }
  }
  add_repr(sb, v)
}

# What str of an exception gives without methods of the program.
fn add_error_text(sb, e) {
  r = errors.record_of(e)
  args = load(r + 8)
  n = load32(args + 4)
  t = types.of(e)
  if types.is_part_of(t, types.at(kinds.OS_ERROR)) {
    if load(r + 48) != kinds.NONE and load(r + 56) != kinds.NONE {
      texts.add(sb, "[Errno ")
      add_text(sb, load(r + 48))
      texts.add(sb, "] ")
      add_text(sb, load(r + 56))
      if load(r + 64) != kinds.NONE {
        texts.add(sb, ": ")
        add_repr(sb, load(r + 64))
        if load(r + 72) != kinds.NONE {
          texts.add(sb, " -> ")
          add_repr(sb, load(r + 72))
        }
      }
      return 0
    }
  }
  if types.is_part_of(t, types.at(kinds.SYNTAX_ERROR)) {
    add_text(sb, load(r + 48))
    file = load(load(r + 56) + 8)
    line = load(load(r + 56) + 16)
    has_file = types.kind(file) == kinds.TEXT
    has_line = bit_and(line, 1) == 1 or types.kind(line) == kinds.BIG
    if has_file or has_line {
      texts.add(sb, " (")
      if has_file {
        start = 0
        for i in 0..<texts.size(file) {
          if texts.at(file, i) == 47 {
            start = i + 1
          }
        }
        texts.add(sb, texts.part(file, start, texts.size(file) - start))
        if has_line {
          texts.add(sb, ", ")
        }
      }
      if has_line {
        texts.add(sb, "line ")
        if bit_and(line, 1) == 0 {
          line = core.small(-1)
        }
        core.sb_int(sb, core.untag(line))
      }
      core.sb_char(sb, 41)
    }
    return 0
  }
  if types.is_part_of(t, types.at(kinds.BASE_EXCEPTION_GROUP)) and n == 2 {
    add_text(sb, load(args + 8))
    k = ops.length(load(args + 16))
    texts.add(sb, " (")
    core.sb_int(sb, k)
    texts.add(sb, " sub-exception")
    if k != 1 {
      core.sb_char(sb, 115)
    }
    core.sb_char(sb, 41)
    return 0
  }
  if n == 0 {
    return 0
  }
  if n == 1 {
    if types.is_part_of(t, types.at(kinds.KEY_ERROR)) {
      add_repr(sb, load(args + 8))
    } else {
      add_text(sb, load(args + 8))
    }
    return 0
  }
  if n == 5 {
    if types.is_part_of(t, types.at(kinds.UNICODE_DECODE_ERROR)) {
      codecs.add_message(sb, args, true)
      return 0
    }
    if types.is_part_of(t, types.at(kinds.UNICODE_ENCODE_ERROR)) {
      codecs.add_message(sb, args, false)
      return 0
    }
  }
  add_repr(sb, args)
}

fn add_address(sb, v) {
  texts.add(sb, " at 0x")
  add_in_base(sb, core.small(v), 16, 0)
}

fn add_object(sb, v) {
  t = types.of(v)
  core.sb_char(sb, 60)
  if bit_and(load32(t + 4), types.OWN) != 0 {
    add_text(sb, load(t + 72))
    core.sb_char(sb, 46)
    texts.add(sb, load(t + 80))
  } else {
    texts.add(sb, load(t + 8))
  }
  texts.add(sb, " object")
  add_address(sb, v)
  core.sb_char(sb, 62)
}

# What repr gives.
fn add_repr(sb, v) {
  if bit_and(v, 1) == 1 {
    core.sb_int(sb, core.untag(v))
    return 0
  }
  if core.is_packed(v) {
    add_point(sb, bits(core.unpacked(v)), 1)
    return 0
  }
  if v == kinds.NONE {
    texts.add(sb, "None")
    return 0
  }
  if v == kinds.TRUE {
    texts.add(sb, "True")
    return 0
  }
  if v == kinds.FALSE {
    texts.add(sb, "False")
    return 0
  }
  if v == kinds.MISSING {
    texts.add(sb, "<NULL>")
    return 0
  }
  k = load32(v)
  if bit_and(k, 31) == kinds.TEXT {
    add_quoted(sb, v)
  } else if k == kinds.LIST or k == kinds.TUPLE or k == kinds.DICT or k == kinds.SET or k == kinds.FROZENSET or k >= kinds.KEYS and k <= kinds.ITEMS {
    add_many(sb, v, k)
  } else if k == kinds.INSTANCE {
    add_instance(sb, v)
  } else if k == kinds.BIG {
    add_big(sb, v)
  } else if k == kinds.FLOAT {
    add_point(sb, load(v + 8), 1)
  } else if k == kinds.TYPE {
    add_type(sb, v)
  } else if k == kinds.COMPLEX {
    add_complex(sb, v)
  } else if k == kinds.RANGE {
    texts.add(sb, "range(")
    add_repr(sb, load(v + 8))
    texts.add(sb, ", ")
    add_repr(sb, load(v + 16))
    if load(v + 24) != kinds.ONE {
      texts.add(sb, ", ")
      add_repr(sb, load(v + 24))
    }
    core.sb_char(sb, 41)
  } else if k == kinds.SLICE {
    texts.add(sb, "slice(")
    add_repr(sb, load(v + 8))
    texts.add(sb, ", ")
    add_repr(sb, load(v + 16))
    texts.add(sb, ", ")
    add_repr(sb, load(v + 24))
    core.sb_char(sb, 41)
  } else if k == kinds.BYTES or k == kinds.BYTEARRAY {
    bytes.add_repr(sb, v)
  } else if k == kinds.ELLIPSIS {
    texts.add(sb, "Ellipsis")
  } else if k == kinds.NOT_IMPLEMENTED {
    texts.add(sb, "NotImplemented")
  } else {
    add_rare(sb, v, k)
  }
  return 0
}

fn add_rare(sb, v, k) {
  if k == kinds.FUNCTION {
    texts.add(sb, "<function ")
    texts.add(sb, load(load(v + 8) + 48))
    add_address(sb, v)
    core.sb_char(sb, 62)
  } else if k == kinds.BUILTIN {
    if load32(load(v + 8) + 100) == calls.LIKE_PYTHON {
      texts.add(sb, "<function ")
      texts.add(sb, load(load(v + 8) + 48))
      add_address(sb, v)
    } else {
      texts.add(sb, "<built-in function ")
      texts.add(sb, load(load(v + 8) + 40))
    }
    core.sb_char(sb, 62)
  } else if k == kinds.BOUND {
    f = load(v + 8)
    o = load(v + 16)
    if types.kind(f) == kinds.BUILTIN and load32(load(f + 8) + 100) != calls.LIKE_PYTHON {
      texts.add(sb, "<built-in method ")
      texts.add(sb, load(load(f + 8) + 40))
      texts.add(sb, " of ")
      texts.add(sb, types.name_of(o))
      texts.add(sb, " object")
      add_address(sb, o)
      core.sb_char(sb, 62)
    } else {
      texts.add(sb, "<bound method ")
      if types.kind(f) == kinds.FUNCTION {
        texts.add(sb, load(load(f + 8) + 48))
      } else {
        core.sb_char(sb, 63)
      }
      texts.add(sb, " of ")
      add_repr(sb, o)
      core.sb_char(sb, 62)
    }
  } else if k == kinds.UNBOUND {
    name = load(load(load(v + 8) + 8) + 40)
    if is_slot(name, load32(load(v + 16) + 56)) {
      texts.add(sb, "<slot wrapper '")
    } else {
      texts.add(sb, "<method '")
    }
    texts.add(sb, name)
    texts.add(sb, "' of '")
    texts.add(sb, load(load(v + 16) + 8))
    texts.add(sb, "' objects>")
  } else if k == kinds.PROPERTY and load32(v + 4) == types.FIELD and load(v + 16) != 0 {
    texts.add(sb, "<member '")
    texts.add(sb, load(v + 16))
    texts.add(sb, "' of '")
    texts.add(sb, load(load(v + 24) + 8))
    texts.add(sb, "' objects>")
  } else if k == kinds.PROPERTY and load32(v + 4) == types.FIELD {
    texts.add(sb, "_tuplegetter(")
    core.sb_int(sb, load(v + 8))
    texts.add(sb, ", 'Alias for field number ")
    core.sb_int(sb, load(v + 8))
    texts.add(sb, "')")
  } else if k == kinds.PROPERTY and load32(v + 4) != 0 {
    texts.add(sb, "<member '")
    texts.add(sb, load(v + 8))
    texts.add(sb, "' of '")
    texts.add(sb, load(load(v + 16) + 8))
    texts.add(sb, "' objects>")
  } else if k == kinds.GENERATOR or k == kinds.WAITING {
    texts.add(sb, "<")
    texts.add(sb, load(loops.type_of(v) + 8))
    texts.add(sb, " object ")
    texts.add(sb, load(load(v + 40) + 48))
    add_address(sb, v)
    core.sb_char(sb, 62)
  } else if k == kinds.MODULE {
    texts.add(sb, "<module '")
    texts.add(sb, load(v + 8))
    if load(v + 48) != 0 {
      if load(v + 32) != 0 {
        texts.add(sb, "' from ")
        texts.add(sb, repr(load(v + 48)))
      } else {
        texts.add(sb, "' (namespace) from [")
        texts.add(sb, repr(load(v + 48)))
        texts.add(sb, "]")
      }
      core.sb_char(sb, 62)
      return 0
    }
    file = dicts.get_name(load(v + 16), "__file__")
    if texts.is_text(file) {
      texts.add(sb, "' from '")
      texts.add(sb, file)
      texts.add(sb, "'>")
    } else if load(v + 40) == imports.MADE {
      texts.add(sb, "'>")
    } else {
      texts.add(sb, "' (built-in)>")
    }
  } else if k == kinds.GENERIC {
    add_type_name(sb, load(v + 8))
    core.sb_char(sb, 91)
    t = load(v + 16)
    n = load32(t + 4)
    for i in 0..<n {
      if i > 0 {
        texts.add(sb, ", ")
      }
      add_as_type(sb, load(t + 8 + 8 * i))
    }
    if n == 0 {
      texts.add(sb, "()")
    }
    core.sb_char(sb, 93)
  } else if k == kinds.UNION {
    t = load(v + 8)
    for i in 0..<load32(t + 4) {
      if i > 0 {
        texts.add(sb, " | ")
      }
      add_as_type(sb, load(t + 8 + 8 * i))
    }
  } else if k == kinds.SUPER {
    texts.add(sb, "<super: <class '")
    texts.add(sb, load(load(v + 8) + 8))
    texts.add(sb, "'>, <")
    texts.add(sb, load(load(v + 24) + 8))
    texts.add(sb, " object>>")
  } else if k == kinds.CLASSMETHOD or k == kinds.STATICMETHOD {
    core.sb_char(sb, 60)
    texts.add(sb, types.name_of(v))
    core.sb_char(sb, 40)
    add_repr(sb, load(v + 8))
    texts.add(sb, ")>")
  } else if k == kinds.MEMORYVIEW {
    texts.add(sb, "<memory")
    add_address(sb, v)
    core.sb_char(sb, 62)
  } else if k == kinds.FILE {
    files.add_repr(sb, v)
  } else if k == kinds.CODE {
    texts.add(sb, "<code object ")
    texts.add(sb, load(load(v + 8) + 40))
    add_address(sb, v)
    core.sb_char(sb, 62)
  } else {
    # That of object would come back here.
    f = types.find(types.of(v), "__repr__")
    if types.kind(f) == kinds.BUILTIN and f != types.find(types.at(kinds.OBJECT_TYPE), "__repr__") {
      texts.add(sb, calls.call1(f, v))
    } else {
      add_object(sb, v)
    }
  }
}

fn add_type(sb, t) {
  f = ops.own_method(types.of(t), "__repr__")
  if f != kinds.MISSING {
    add_answer(sb, f, t, "__repr__ returned non-string (type ")
    return 0
  }
  texts.add(sb, "<class '")
  add_type_name(sb, t)
  texts.add(sb, "'>")
}

fn add_type_name(sb, t) {
  if types.kind(t) != kinds.TYPE {
    add_repr(sb, t)
    return 0
  }
  name = load(t + 72)
  if name != "builtins" {
    add_text(sb, name)
    core.sb_char(sb, 46)
  }
  texts.add(sb, load(t + 80))
}

fn add_as_type(sb, v) {
  if v == types.ELLIPSIS {
    texts.add(sb, "...")
  } else if v == types.at(kinds.NONE_TYPE) {
    texts.add(sb, "None")
  } else if types.kind(v) == kinds.TYPE {
    add_type_name(sb, v)
  } else {
    add_repr(sb, v)
  }
}

fn add_instance(sb, v) {
  t = types.of(v)
  f = ops.own_method(t, "__repr__")
  if f != kinds.MISSING {
    add_answer(sb, f, v, "__repr__ returned non-string (type ")
    return 0
  }
  if errors.is_error(v) {
    texts.add(sb, load(t + 8))
    args = load(errors.record_of(v) + 8)
    if load32(args + 4) == 1 {
      core.sb_char(sb, 40)
      add_repr(sb, load(args + 8))
      core.sb_char(sb, 41)
    } else {
      add_repr(sb, args)
    }
    return 0
  }
  x = types.inside(v)
  if x != v {
    k = types.kind(x)
    if k == kinds.SET or k == kinds.FROZENSET {
      # With the name of its class.
      texts.add(sb, load(t + 8))
      core.sb_char(sb, 40)
      if sets.count(x) > 0 {
        core.sb_char(sb, 123)
        add_items(sb, x, k)
        core.sb_char(sb, 125)
      }
      core.sb_char(sb, 41)
      return 0
    }
    add_repr(sb, x)
    return 0
  }
  f = types.find(t, "__repr__")
  if types.kind(f) == kinds.BUILTIN {
    texts.add(sb, calls.call1(f, v))
    return 0
  }
  add_object(sb, v)
}

# ---------------------------------------------------------------- values with others in them

# Whether v is being shown already; otherwise it is from now on.
fn enter(v) {
  p = OPEN
  while p != 0 {
    if load(p) == v {
      return false
    }
    p = load(p + 8)
  }
  p = core.alloc(16)
  store(p, v)
  store(p + 8, OPEN)
  OPEN = p
  return true
}

fn leave() {
  OPEN = load(OPEN + 8)
}

fn add_many(sb, v, k) {
  if not enter(v) {
    if k == kinds.LIST {
      texts.add(sb, "[...]")
    } else if k == kinds.TUPLE {
      texts.add(sb, "(...)")
    } else if k == kinds.DICT {
      texts.add(sb, "\{...}")
    } else if k == kinds.SET or k == kinds.FROZENSET {
      texts.add(sb, types.name_of(v))
      texts.add(sb, "(...)")
    } else {
      texts.add(sb, "...")
    }
    return 0
  }
  old = load(OPEN + 8)
  try {
    if k == kinds.LIST {
      core.sb_char(sb, 91)
      add_items(sb, v, k)
      core.sb_char(sb, 93)
    } else if k == kinds.TUPLE {
      core.sb_char(sb, 40)
      add_items(sb, v, k)
      if load32(v + 4) == 1 {
        core.sb_char(sb, 44)
      }
      core.sb_char(sb, 41)
    } else if k == kinds.DICT {
      core.sb_char(sb, 123)
      add_items(sb, v, k)
      core.sb_char(sb, 125)
    } else if k == kinds.SET or k == kinds.FROZENSET {
      if k == kinds.FROZENSET or sets.count(v) == 0 {
        texts.add(sb, types.name_of(v))
        core.sb_char(sb, 40)
      }
      if sets.count(v) > 0 {
        core.sb_char(sb, 123)
        add_items(sb, v, k)
        core.sb_char(sb, 125)
      }
      if k == kinds.FROZENSET or sets.count(v) == 0 {
        core.sb_char(sb, 41)
      }
    } else {
      texts.add(sb, types.name_of(v))
      texts.add(sb, "([")
      add_items(sb, v, k)
      texts.add(sb, "])")
    }
  } catch e {
    OPEN = old
    throw e
  }
  OPEN = old
}

fn add_items(sb, v, k) {
  if k == kinds.LIST or k == kinds.TUPLE {
    i = 0
    while i < load32(v + 4) {
      if i > 0 {
        texts.add(sb, ", ")
      }
      add_repr(sb, load(ops.items_at(v) + 8 * i))
      i += 1
    }
    return 0
  }
  if k == kinds.SET or k == kinds.FROZENSET {
    p = sets.first(v)
    some = false
    while p != 0 {
      if some {
        texts.add(sb, ", ")
      }
      some = true
      add_repr(sb, load(p + 8))
      p = sets.next(v, p)
    }
    return 0
  }
  d = v
  if k != kinds.DICT {
    d = load(v + 8)
  }
  p = dicts.first(d)
  some = false
  while p != 0 {
    if some {
      texts.add(sb, ", ")
    }
    some = true
    if k == kinds.ITEMS {
      core.sb_char(sb, 40)
    }
    if k != kinds.VALUES {
      add_repr(sb, load(p + 8))
    }
    if k == kinds.DICT {
      texts.add(sb, ": ")
    } else if k == kinds.ITEMS {
      texts.add(sb, ", ")
    }
    if k != kinds.KEYS {
      add_repr(sb, load(p + 16))
    }
    if k == kinds.ITEMS {
      core.sb_char(sb, 41)
    }
    p = dicts.next(d, p)
  }
}

# ---------------------------------------------------------------- texts in quotes

fn add_quoted(sb, t) {
  p = texts.chars(t)
  end = p + 4 * texts.size(t)
  quote = 39
  double = false
  q = p
  while q < end {
    c = load32(q)
    if c == 39 {
      quote = 34
    } else if c == 34 {
      double = true
    }
    q += 4
  }
  if double {
    quote = 39
  }
  core.sb_char(sb, quote)
  while p < end {
    c = load32(p)
    if c == quote or c == 92 {
      core.sb_char(sb, 92)
      core.sb_char(sb, c)
    } else if c >= 32 and c < 127 {
      core.sb_char(sb, c)
    } else {
      add_special(sb, c)
    }
    p += 4
  }
  core.sb_char(sb, quote)
}

fn add_special(sb, c) {
  if c == 10 {
    texts.add(sb, "\\n")
  } else if c == 13 {
    texts.add(sb, "\\r")
  } else if c == 9 {
    texts.add(sb, "\\t")
  } else if letters.is_printable(c) {
    core.sb_char(sb, c)
  } else {
    add_code(sb, c)
  }
}

# A character as \x7f, \u200b or \U0001f600.
fn add_code(sb, c) {
  core.sb_char(sb, 92)
  if c < 256 {
    core.sb_char(sb, 120)
    add_hex(sb, c, 2)
  } else if c < 65536 {
    core.sb_char(sb, 117)
    add_hex(sb, c, 4)
  } else {
    core.sb_char(sb, 85)
    add_hex(sb, c, 8)
  }
}

fn add_hex(sb, n, digits) {
  i = 4 * (digits - 1)
  while i >= 0 {
    add_digit(sb, bit_and(shift_right(n, i), 15))
    i -= 4
  }
}

fn add_digit(sb, d) {
  if d < 10 {
    core.sb_char(sb, 48 + d)
  } else {
    core.sb_char(sb, 87 + d)
  }
}

# ---------------------------------------------------------------- whole numbers

fn add_big(sb, v) {
  if MOST_DIGITS != 0 {
    # 10^n has about 3.32 n bits.
    if numbers.length(v) > MOST_DIGITS * 332 / 100 - 4 {
      if arith.compare(arith.absolute(v), numbers.ten_to(MOST_DIGITS)) >= 0 {
        b = core.sb_new()
        texts.add(b, "Exceeds the limit (")
        core.sb_int(b, MOST_DIGITS)
        texts.add(b, " digits) for integer string conversion; use sys.set_int_max_str_digits() to increase the limit")
        errors.value_error(texts.done(b))
      }
    }
  }
  big.decimal(sb, v)
}

fn add_whole(sb, v) {
  if bit_and(v, 1) == 1 {
    core.sb_int(sb, core.untag(v))
  } else {
    add_big(sb, v)
  }
}

# The digits of a whole number, without its sign, in base 2, 8 or 16; with
# large letters if `large` is 1.
fn add_in_base(sb, v, base, large) {
  size = 1
  if base == 8 {
    size = 3
  } else if base == 16 {
    size = 4
  }
  v = arith.absolute(v)
  n = (numbers.length(v) + size - 1) / size
  if n == 0 {
    n = 1
  }
  i = n - 1
  while i >= 0 {
    d = 0
    j = size - 1
    while j >= 0 {
      d = 2 * d + arith.bit_at(v, i * size + j)
      j -= 1
    }
    if large == 1 and d > 9 {
      core.sb_char(sb, 55 + d)
    } else {
      add_digit(sb, d)
    }
    i -= 1
  }
}

# ---------------------------------------------------------------- numbers with a point

# The digits that a number needs so that nobody takes it for another one: as
# a whole number (DIGITS) with so many digits (MANY); the first one stands
# for so many times 10^FIRST.
var DIGITS = 0
var MANY = 0
var FIRST = 0

# For bits above 0.
fn find_digits(b) {
  x = as_float(b)
  if x < 1000000000000000 and x >= 0.0001 {
    # With so many places after the point as few as possible, if they are few.
    p = 1
    k = 0
    while x * to_float(p) < 1000000000000000 and k < 19 {
      y = x * to_float(p)
      m = truncate(y + 0.5)
      if to_float(m) / to_float(p) == x {
        DIGITS = m
        MANY = 0
        while m > 0 {
          MANY += 1
          m = m / 10
        }
        FIRST = MANY - 1 - k
        without_zeros()
        return 0
      }
      p = p * 10
      k += 1
    }
  }
  n = 15
  if b < 0x0010000000000000 {
    # So close to 0 they have fewer digits.
    n = 1
  }
  while n < 17 {
    q = numbers.digits(b, n, 0)
    k = numbers.POWER
    if back(q, k - n + 1) == b {
      break
    }
    if bit_and(b, arith.TWO_52 - 1) == 0 {
      # The numbers below a power of 2 are closer together than those above.
      if back(q + 1, k - n + 1) == b {
        q += 1
        break
      }
    }
    n += 1
  }
  if n == 17 {
    q = numbers.digits(b, 17, 0)
    k = numbers.POWER
  }
  DIGITS = q
  MANY = n
  FIRST = k
  if q == numbers.plain_ten_to(n) {
    DIGITS = 1
    MANY = 1
    FIRST = k + 1
  }
  without_zeros()
}

fn back(q, k) {
  if k >= 0 {
    return numbers.closest(arith.mul(core.small(q), numbers.ten_to(k)), kinds.ONE)
  }
  return numbers.closest(core.small(q), numbers.ten_to(0 - k))
}

fn without_zeros() {
  while DIGITS != 0 and DIGITS mod 10 == 0 {
    DIGITS = DIGITS / 10
    MANY -= 1
  }
}

# A number as repr shows it; without ".0" for whole ones if `point` is 0.
fn add_point(sb, b, point) {
  if arith.is_nan(b) {
    texts.add(sb, "nan")
    return 0
  }
  if b < 0 {
    core.sb_char(sb, 45)
    b = bit_and(b, arith.ALL_BUT_SIGN)
  }
  if b == arith.INFINITY {
    texts.add(sb, "inf")
    return 0
  }
  if b == 0 {
    core.sb_char(sb, 48)
    if point == 1 {
      texts.add(sb, ".0")
    }
    return 0
  }
  find_digits(b)
  add_digits(sb, FIRST >= -4 and FIRST < 16, point)
}

# The digits that were found: with a point in its place, or as 1.5e+20.
fn add_digits(sb, plain, point) {
  n = MANY
  if not plain {
    put_digits(sb, 1, 1)
    if n > 1 {
      core.sb_char(sb, 46)
      put_digits(sb, 2, n)
    }
    add_power(sb, FIRST)
    return 0
  }
  if FIRST < 0 {
    texts.add(sb, "0.")
    repeat -1 - FIRST {
      core.sb_char(sb, 48)
    }
    put_digits(sb, 1, n)
    return 0
  }
  whole = FIRST + 1
  put_digits(sb, 1, core.least(n, whole))
  if n <= whole {
    repeat whole - n {
      core.sb_char(sb, 48)
    }
    if point == 1 {
      texts.add(sb, ".0")
    }
    return 0
  }
  core.sb_char(sb, 46)
  put_digits(sb, whole + 1, n)
}

# The digits from the i-th to the j-th, counted from 1.
fn put_digits(sb, i, j) {
  p = 1
  repeat MANY - i {
    p = p * 10
  }
  while i <= j {
    core.sb_char(sb, 48 + DIGITS / p mod 10)
    p = p / 10
    i += 1
  }
}

fn add_power(sb, k) {
  if k < 0 {
    texts.add(sb, "e-")
    k = 0 - k
  } else {
    texts.add(sb, "e+")
  }
  if k < 10 {
    core.sb_char(sb, 48)
  }
  core.sb_int(sb, k)
}

fn add_complex(sb, v) {
  a = load(v + 8)
  b = load(v + 16)
  if a == 0 {
    add_point(sb, b, 0)
    core.sb_char(sb, 106)
    return 0
  }
  core.sb_char(sb, 40)
  add_point(sb, a, 0)
  if b >= 0 or arith.is_nan(b) {
    core.sb_char(sb, 43)
  }
  add_point(sb, b, 0)
  texts.add(sb, "j)")
}

# ---------------------------------------------------------------- built-in functions

fn b_repr(v) {
  return repr(v)
}

fn b_ascii(v) {
  t = repr(v)
  sb = core.sb_new()
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if c < 128 {
      core.sb_char(sb, c)
    } else {
      add_code(sb, c)
    }
  }
  return texts.done(sb)
}

fn b_bin(v) {
  return in_base(v, 2, 98)
}

fn b_oct(v) {
  return in_base(v, 8, 111)
}

fn b_hex(v) {
  return in_base(v, 16, 120)
}

fn in_base(v, base, letter) {
  v = ops.index(v)
  sb = core.sb_new()
  if arith.compare(v, kinds.ZERO) < 0 {
    core.sb_char(sb, 45)
  }
  core.sb_char(sb, 48)
  core.sb_char(sb, letter)
  add_in_base(sb, v, base, 0)
  return texts.done(sb)
}
