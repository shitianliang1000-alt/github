# raw
# bytes and bytearray of Python.
#
#   +4    how many bytes, +8 the hash (0: not known yet)
#   +16   where they are, +24 room for how many (bytearray)
#
# Methods that texts have too work on a text with a character for each byte
# (strings.os), and what they give is made into bytes again.

import "../core"
import "arith"
import "calls"
import "codecs"
import "errors"
import "format"
import "kinds"
import "lists"
import "loops"
import "ops"
import "show"
import "strings"
import "texts"
import "types"

fn new(kind, n) {
  b = core.alloc(32)
  store32(b, kind)
  store32(b + 4, n)
  store(b + 8, 0)
  store(b + 16, core.alloc_plain(n + 8))
  store(b + 24, n + 8)
  return b
}

fn of(kind, p, n) {
  b = new(kind, n)
  mem_copy(load(b + 16), p, n)
  return b
}

fn is_bytes(v) {
  k = types.kind(v)
  return k == kinds.BYTES or k == kinds.BYTEARRAY
}

# The object with the bytes of a value, or MISSING if it has none.
fn as_bytes(v) {
  x = types.inside(v)
  k = types.kind(x)
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    return x
  }
  if k == kinds.MEMORYVIEW {
    return load(x + 8)
  }
  return kinds.MISSING
}

fn want(v) {
  b = as_bytes(v)
  if b == kinds.MISSING {
    errors.fail_for("a bytes-like object is required, not '", v, "'")
  }
  return b
}

fn want_byte(v) {
  n = ops.plain(ops.index(v))
  if not below(n, 256) {
    errors.value_error("byte must be in range(0, 256)")
  }
  return n
}

# Another one gets the content of b.
fn become(b, other) {
  store32(b + 4, load32(other + 4))
  store(b + 16, load(other + 16))
  store(b + 24, load(other + 24))
}

# ---------------------------------------------------------------- texts and bytes

fn as_text(b) {
  n = load32(b + 4)
  p = load(b + 16)
  if n == 1 {
    return texts.one(load8(p))
  }
  t = texts.new(n)
  q = texts.chars(t)
  for i in 0..<n {
    store32(q + 4 * i, load8(p + i))
  }
  return t
}

fn from_text(t) {
  return of_text(kinds.BYTES, t)
}

fn of_text(kind, t) {
  n = texts.size(t)
  b = new(kind, n)
  p = load(b + 16)
  q = texts.chars(t)
  for i in 0..<n {
    store8(p + i, load32(q + 4 * i))
  }
  return b
}

fn want_encoding(v, name, place, what) {
  if v == kinds.MISSING {
    return v
  }
  if not texts.is_text(v) {
    sb = core.sb_new()
    texts.add(sb, name)
    texts.add(sb, "() argument '")
    texts.add(sb, what)
    texts.add(sb, "' must be str, not ")
    texts.add(sb, types.name_of(v))
    errors.type_error(texts.done(sb))
  }
  return v
}

fn decode(b, encoding, how) {
  code = codecs.number_of(want_encoding(encoding, "decode", 1, "encoding"))
  way = codecs.way_of(want_encoding(how, "decode", 2, "errors"))
  ask(code, encoding)
  t = codecs.decode(load(b + 16), load32(b + 4), code, way)
  codecs.ASKED = 0
  return t
}

# Python does these five itself; for the others it looks somewhere else, and
# its messages have one line more.
fn ask(code, encoding) {
  if code != codecs.UTF_8 and code != codecs.ASCII and code != codecs.LATIN_1 and code != codecs.UTF_16 and code != codecs.UTF_32 {
    codecs.ASKED = encoding
  }
}

fn encode(t, encoding, how) {
  code = codecs.number_of(want_encoding(encoding, "encode", 1, "encoding"))
  way = codecs.way_of(want_encoding(how, "encode", 2, "errors"))
  ask(code, encoding)
  p = codecs.encode(t, code, way)
  codecs.ASKED = 0
  b = core.alloc(32)
  store32(b, kinds.BYTES)
  store32(b + 4, codecs.SIZE)
  store(b + 8, 0)
  store(b + 16, p)
  store(b + 24, codecs.SIZE)
  return b
}

# ---------------------------------------------------------------- making them

fn b_bytes(v, encoding, how) {
  return made(kinds.BYTES, v, encoding, how, "bytes")
}

fn b_bytearray(v, encoding, how) {
  return made(kinds.BYTEARRAY, v, encoding, how, "bytearray")
}

fn made(kind, v, encoding, how, name) {
  if encoding != kinds.MISSING or how != kinds.MISSING {
    want_encoding(encoding, name, 2, "encoding")
    if not texts.is_text(types.inside(v)) {
      if v == kinds.MISSING {
        errors.type_error("encoding without a string argument")
      }
      errors.type_error("encoding without a string argument")
    }
    b = encode(types.inside(v), encoding, how)
    store32(b, kind)
    return b
  }
  if v == kinds.MISSING {
    return new(kind, 0)
  }
  f = types.special(v, "__bytes__")
  if f != kinds.MISSING and kind == kinds.BYTES {
    r = ops.call_own0(f, v)
    if not is_bytes(types.inside(r)) {
      errors.fail_for("__bytes__ returned non-bytes (type ", r, ")")
    }
    return r
  }
  x = types.inside(v)
  if texts.is_text(x) {
    errors.type_error("string argument without an encoding")
  }
  b = as_bytes(x)
  if b != kinds.MISSING {
    if kind == kinds.BYTES and load32(b) == kinds.BYTES {
      return b
    }
    return of(kind, load(b + 16), load32(b + 4))
  }
  n = ops.index_or(x)
  if n != kinds.MISSING {
    n = ops.plain(n)
    if n < 0 {
      errors.value_error("negative count")
    }
    b = new(kind, n)
    mem_fill(load(b + 16), 0, n)
    return b
  }
  if not loops.can_go_through(x) {
    errors.fail3(kinds.TYPE_ERROR, "cannot convert '", types.name_of(v), join_words("' object to ", name))
  }
  l = 0
  if kind == kinds.BYTES {
    l = lists.to_list(x)
  } else {
    l = lists.taken(x)
  }
  n = load32(l + 4)
  b = new(kind, n)
  for i in 0..<n {
    k = ops.plain(ops.index(load(load(l + 16) + 8 * i)))
    if not below(k, 256) {
      if kind == kinds.BYTES {
        errors.value_error("bytes must be in range(0, 256)")
      }
      errors.value_error("byte must be in range(0, 256)")
    }
    store8(load(b + 16) + i, k)
  }
  return b
}

fn join_words(a, b) {
  return texts.join2(a, b)
}

# ---------------------------------------------------------------- what operators do

fn join2(a, b) {
  x = types.inside(a)
  y = as_bytes(b)
  if y == kinds.MISSING {
    errors.fail5(kinds.TYPE_ERROR, "can't concat ", types.name_of(b), " to ", types.name_of(a), "")
  }
  n = load32(x + 4)
  m = load32(y + 4)
  r = new(load32(x), n + m)
  mem_copy(load(r + 16), load(x + 16), n)
  mem_copy(load(r + 16) + n, load(y + 16), m)
  return r
}

fn repeat_bytes(b, k) {
  n = load32(b + 4)
  if k < 0 {
    k = 0
  }
  r = new(load32(b), n * k)
  for i in 0..<k {
    mem_copy(load(r + 16) + n * i, load(b + 16), n)
  }
  return r
}

# -1, 0 or 1
fn compare(a, b) {
  n = load32(a + 4)
  m = load32(b + 4)
  p = load(a + 16)
  q = load(b + 16)
  for i in 0..<core.least(n, m) {
    x = load8(p + i)
    y = load8(q + i)
    if x != y {
      if x < y {
        return -1
      }
      return 1
    }
  }
  if n == m {
    return 0
  }
  if n < m {
    return -1
  }
  return 1
}

fn hash(b) {
  h = load(b + 8)
  if h != 0 {
    return h
  }
  h = -3750763034362895579
  p = load(b + 16)
  for i in 0..<load32(b + 4) {
    h = bit_xor(h, load8(p + i)) * 1099511628211
  }
  if h == 0 or h == -1 {
    h = 1
  }
  store(b + 8, h)
  return h
}

fn item(b, i) {
  n = load32(b + 4)
  if types.kind(i) == kinds.SLICE {
    ops.cut(i, n)
    m = ops.COUNT
    r = new(load32(b), m)
    p = load(b + 16) + ops.FROM
    if ops.STEP == 1 {
      mem_copy(load(r + 16), p, m)
    } else {
      step = ops.STEP
      for j in 0..<m {
        store8(load(r + 16) + j, load8(p + j * step))
      }
    }
    return r
  }
  x = ops.index_or(i)
  if x == kinds.MISSING {
    if load32(b) == kinds.BYTES {
      errors.fail_for("byte indices must be integers or slices, not ", i, "")
    }
    errors.fail_for("bytearray indices must be integers or slices, not ", i, "")
  }
  k = ops.plain(x)
  if k < 0 {
    k += n
  }
  if not below(k, n) {
    fail_index(b)
  }
  return core.small(load8(load(b + 16) + k))
}

fn fail_index(b) {
  if load32(b) == kinds.BYTES {
    errors.fail(kinds.INDEX_ERROR, "index out of range")
  }
  errors.fail(kinds.INDEX_ERROR, "bytearray index out of range")
}

fn contains(x, b) {
  y = as_bytes(x)
  if y == kinds.MISSING {
    n = ops.index_or(x)
    if n == kinds.MISSING {
      errors.fail_for("a bytes-like object is required, not '", x, "'")
    }
    k = want_byte(n)
    p = load(b + 16)
    for i in 0..<load32(b + 4) {
      if load8(p + i) == k {
        return true
      }
    }
    return false
  }
  return find(b, y, 0, load32(b + 4)) >= 0
}

# Where the bytes y start in those of b from `from` to `end`, or -1.
fn find(b, y, from, end) {
  n = load32(y + 4)
  p = load(b + 16)
  q = load(y + 16)
  i = from
  while i + n <= end {
    j = 0
    while j < n {
      if load8(p + i + j) != load8(q + j) {
        break
      }
      j += 1
    }
    if j == n {
      return i
    }
    i += 1
  }
  return -1
}

fn percent(b, v) {
  t = texts.done(format.percent_in(as_text(b), v, 1))
  return of_text(load32(b), t)
}

# What %s and %b write for a value, as a text with a character for each byte.
fn for_percent(v, c) {
  b = as_bytes(v)
  if b == kinds.MISSING {
    f = types.special(v, "__bytes__")
    if f != kinds.MISSING {
      return as_text(want(ops.call_own0(f, v)))
    }
    errors.fail_for("%b requires a bytes-like object, or an object that implements __bytes__, not '", v, "'")
  }
  return as_text(b)
}

fn one_for_percent(v) {
  b = as_bytes(v)
  if b != kinds.MISSING {
    if load32(b + 4) == 1 {
      return as_text(b)
    }
    errors.type_error("%c requires an integer in range(256) or a single byte")
  }
  n = arith.whole(v)
  if n == kinds.MISSING {
    errors.type_error("%c requires an integer in range(256) or a single byte")
  }
  k = -1
  if bit_and(n, 1) == 1 {
    k = core.untag(n)
  }
  if not below(k, 256) {
    errors.fail(kinds.OVERFLOW_ERROR, "%c arg not in range(256)")
  }
  return texts.one(k)
}

fn add_repr(sb, b) {
  n = load32(b + 4)
  p = load(b + 16)
  if load32(b) == kinds.BYTEARRAY {
    texts.add(sb, "bytearray(")
  }
  quote = 39
  double = false
  for i in 0..<n {
    c = load8(p + i)
    if c == 39 {
      quote = 34
    } else if c == 34 {
      double = true
    }
  }
  if double {
    quote = 39
  }
  core.sb_char(sb, 98)
  core.sb_char(sb, quote)
  for i in 0..<n {
    c = load8(p + i)
    if c == quote or c == 92 {
      core.sb_char(sb, 92)
      core.sb_char(sb, c)
    } else if c == 10 {
      texts.add(sb, "\\n")
    } else if c == 13 {
      texts.add(sb, "\\r")
    } else if c == 9 {
      texts.add(sb, "\\t")
    } else if c >= 32 and c < 127 {
      core.sb_char(sb, c)
    } else {
      texts.add(sb, "\\x")
      show.add_hex(sb, c, 2)
    }
  }
  core.sb_char(sb, quote)
  if load32(b) == kinds.BYTEARRAY {
    core.sb_char(sb, 41)
  }
}

# ---------------------------------------------------------------- changing a bytearray

# Room for n bytes.
fn want_room(b, n) {
  room = load(b + 24)
  if n <= room {
    return 0
  }
  room = core.least(room, 67108864) + n + 16
  p = core.alloc(room)
  mem_copy(p, load(b + 16), load32(b + 4))
  store(b + 16, p)
  store(b + 24, room)
}

# The k bytes from the i-th on become the n bytes at p.
fn replace(b, i, k, p, n) {
  count = load32(b + 4)
  want_room(b, count + n - k)
  q = load(b + 16)
  mem_copy(q + i + n, q + i + k, count - i - k)
  mem_copy(q + i, p, n)
  store32(b + 4, count + n - k)
}

fn set_item(b, i, v) {
  n = load32(b + 4)
  if types.kind(i) == kinds.SLICE {
    y = as_bytes(v)
    if y == kinds.MISSING or y == b {
      if texts.is_text(v) {
        errors.type_error("can assign only bytes, buffers, or iterables of ints in range(0, 256)")
      }
      y = b_bytes(v, kinds.MISSING, kinds.MISSING)
      if y == b {
        y = of(kinds.BYTES, load(b + 16), n)
      }
    }
    ops.cut(i, n)
    m = load32(y + 4)
    if ops.STEP == 1 {
      replace(b, ops.FROM, ops.COUNT, load(y + 16), m)
      return 0
    }
    if m != ops.COUNT {
      sb = core.sb_new()
      texts.add(sb, "attempt to assign bytes of size ")
      core.sb_int(sb, m)
      texts.add(sb, " to extended slice of size ")
      core.sb_int(sb, ops.COUNT)
      errors.value_error(texts.done(sb))
    }
    for j in 0..<m {
      store8(load(b + 16) + ops.FROM + j * ops.STEP, load8(load(y + 16) + j))
    }
    return 0
  }
  x = ops.index_or(i)
  if x == kinds.MISSING {
    errors.fail_for("bytearray indices must be integers or slices, not ", i, "")
  }
  k = ops.plain(x)
  if k < 0 {
    k += n
  }
  if not below(k, n) {
    fail_index(b)
  }
  store8(load(b + 16) + k, want_byte(v))
}

fn delete_item(b, i) {
  n = load32(b + 4)
  if types.kind(i) == kinds.SLICE {
    ops.cut(i, n)
    if ops.STEP == 1 {
      replace(b, ops.FROM, ops.COUNT, 0, 0)
      return 0
    }
    from = ops.FROM
    step = ops.STEP
    count = ops.COUNT
    if step < 0 {
      from = from + step * (count - 1)
      step = 0 - step
    }
    p = load(b + 16)
    k = 0
    for j in 0..<n {
      if count > 0 and j >= from and (j - from) mod step == 0 {
        count -= 1
      } else {
        store8(p + k, load8(p + j))
        k += 1
      }
    }
    store32(b + 4, k)
    return 0
  }
  k = ops.plain(ops.index(i))
  if k < 0 {
    k += n
  }
  if not below(k, n) {
    fail_index(b)
  }
  replace(b, k, 1, 0, 0)
}

# a += b
fn extend(b, v) {
  y = as_bytes(v)
  if y == kinds.MISSING {
    errors.fail5(kinds.TYPE_ERROR, "can't concat ", types.name_of(v), " to ", types.name_of(b), "")
  }
  m = load32(y + 4)
  p = load(y + 16)
  want_room(b, load32(b + 4) + m)
  if y == b {
    p = load(b + 16)
  }
  replace(b, load32(b + 4), 0, p, m)
}

fn a_append(b, v) {
  k = want_byte(v)
  n = load32(b + 4)
  want_room(b, n + 1)
  store8(load(b + 16) + n, k)
  store32(b + 4, n + 1)
  return kinds.NONE
}

fn a_extend(b, v) {
  if texts.is_text(v) {
    errors.fail_for("expected iterable of integers; got: '", v, "'")
  }
  extend(b, b_bytes(v, kinds.MISSING, kinds.MISSING))
  return kinds.NONE
}

fn a_insert(b, i, v) {
  n = load32(b + 4)
  k = ops.plain(ops.index(i))
  x = want_byte(v)
  if k < 0 {
    k += n
    if k < 0 {
      k = 0
    }
  }
  if k > n {
    k = n
  }
  p = core.alloc(8)
  store8(p, x)
  replace(b, k, 0, p, 1)
  return kinds.NONE
}

fn a_pop(b, i) {
  n = load32(b + 4)
  if n == 0 {
    errors.fail(kinds.INDEX_ERROR, "pop from empty bytearray")
  }
  k = n - 1
  if i != kinds.MISSING {
    k = ops.plain(ops.index(i))
    if k < 0 {
      k += n
    }
  }
  if not below(k, n) {
    errors.fail(kinds.INDEX_ERROR, "pop index out of range")
  }
  v = core.small(load8(load(b + 16) + k))
  replace(b, k, 1, 0, 0)
  return v
}

fn a_remove(b, v) {
  k = want_byte(v)
  p = load(b + 16)
  for i in 0..<load32(b + 4) {
    if load8(p + i) == k {
      replace(b, i, 1, 0, 0)
      return kinds.NONE
    }
  }
  errors.value_error("value not found in bytearray")
}

fn a_reverse(b) {
  p = load(b + 16)
  q = p + load32(b + 4) - 1
  while p < q {
    x = load8(p)
    store8(p, load8(q))
    store8(q, x)
    p += 1
    q -= 1
  }
  return kinds.NONE
}

fn a_clear(b) {
  store32(b + 4, 0)
  return kinds.NONE
}

fn a_copy(b) {
  return of(kinds.BYTEARRAY, load(b + 16), load32(b + 4))
}

# ---------------------------------------------------------------- methods of both

fn m_decode(b, encoding, how) {
  return decode(b, encoding, how)
}

fn m_hex(b, sep, group) {
  n = load32(b + 4)
  p = load(b + 16)
  size = 1
  if group != kinds.MISSING {
    size = ops.plain(ops.index(group))
  }
  mark = 0
  if sep != kinds.MISSING {
    if is_bytes(sep) {
      sep = as_text(sep)
    }
    if texts.size(sep) != 1 {
      errors.value_error("sep must be length 1.")
    }
    mark = texts.at(sep, 0)
  }
  sb = core.sb_new()
  for i in 0..<n {
    if i > 0 and mark != 0 and size != 0 {
      if size > 0 and (n - i) mod size == 0 or size < 0 and i mod (0 - size) == 0 {
        core.sb_char(sb, mark)
      }
    }
    show.add_hex(sb, load8(p + i), 2)
  }
  return texts.done(sb)
}

fn from_hex(kind, t) {
  if not texts.is_text(t) {
    errors.fail_for("fromhex() argument must be str, not ", t, "")
  }
  n = texts.size(t)
  b = new(kind, n)
  k = 0
  i = 0
  while i < n {
    c = texts.at(t, i)
    if c == 32 or c >= 9 and c <= 13 {
      i += 1
      continue
    }
    x = hex_digit(c)
    if x < 0 {
      fail_hex(i)
    }
    if i + 1 >= n {
      fail_hex(i + 1)
    }
    y = hex_digit(texts.at(t, i + 1))
    if y < 0 {
      fail_hex(i + 1)
    }
    store8(load(b + 16) + k, 16 * x + y)
    k += 1
    i += 2
  }
  store32(b + 4, k)
  return b
}

fn fail_hex(i) {
  sb = core.sb_new()
  texts.add(sb, "non-hexadecimal number found in fromhex() arg at position ")
  core.sb_int(sb, i)
  errors.value_error(texts.done(sb))
}

fn hex_digit(c) {
  if below(c - 48, 10) {
    return c - 48
  }
  c = bit_or(c, 32)
  if below(c - 97, 6) {
    return c - 87
  }
  return -1
}

fn m_fromhex(type, t) {
  if type == types.at(kinds.BYTEARRAY_TYPE) {
    return from_hex(kinds.BYTEARRAY, t)
  }
  return from_hex(kinds.BYTES, t)
}

fn m_join(b, v) {
  if not loops.can_go_through(v) {
    errors.type_error("can only join an iterable")
  }
  l = lists.taken(v)
  n = load32(l + 4)
  size = 0
  for i in 0..<n {
    x = as_bytes(load(load(l + 16) + 8 * i))
    if x == kinds.MISSING {
      sb = core.sb_new()
      texts.add(sb, "sequence item ")
      core.sb_int(sb, i)
      texts.add(sb, ": expected a bytes-like object, ")
      texts.add(sb, types.name_of(load(load(l + 16) + 8 * i)))
      texts.add(sb, " found")
      errors.type_error(texts.done(sb))
    }
    size += load32(x + 4)
  }
  m = load32(b + 4)
  if n > 1 {
    size += m * (n - 1)
  }
  r = new(load32(b), size)
  p = load(r + 16)
  for i in 0..<n {
    if i > 0 {
      mem_copy(p, load(b + 16), m)
      p += m
    }
    x = as_bytes(load(load(l + 16) + 8 * i))
    mem_copy(p, load(x + 16), load32(x + 4))
    p += load32(x + 4)
  }
  return r
}

# What is looked for: bytes, or the number of one.
fn wanted(v) {
  y = as_bytes(v)
  if y != kinds.MISSING {
    return as_text(y)
  }
  n = ops.index_or(v)
  if n == kinds.MISSING {
    errors.fail_for("argument should be integer or bytes-like object, not '", v, "'")
  }
  return texts.one(want_byte(n))
}

fn m_find(b, v, from, end) {
  return strings.s_find(as_text(b), wanted(v), from, end)
}

fn m_rfind(b, v, from, end) {
  return strings.s_rfind(as_text(b), wanted(v), from, end)
}

fn m_index(b, v, from, end) {
  r = m_find(b, v, from, end)
  if r == core.small(-1) {
    errors.value_error("subsection not found")
  }
  return r
}

fn m_rindex(b, v, from, end) {
  r = m_rfind(b, v, from, end)
  if r == core.small(-1) {
    errors.value_error("subsection not found")
  }
  return r
}

fn m_count(b, v, from, end) {
  return strings.s_count(as_text(b), wanted(v), from, end)
}

# A text method's result as bytes like b.
fn back(b, t) {
  return of_text(load32(b), t)
}

fn back_list(b, l) {
  for i in 0..<load32(l + 4) {
    p = load(l + 16) + 8 * i
    store(p, back(b, load(p)))
  }
  return l
}

fn back_tuple(b, t) {
  r = errors.tuple(load32(t + 4))
  for i in 0..<load32(t + 4) {
    store(r + 8 + 8 * i, back(b, load(t + 8 + 8 * i)))
  }
  return r
}

fn text_or(v) {
  if v == kinds.MISSING or v == kinds.NONE {
    return v
  }
  return as_text(want(v))
}

fn m_replace(b, old, new, count) {
  return back(b, strings.s_replace(as_text(b), as_text(want(old)), as_text(want(new)), count))
}

fn m_split(b, sep, most) {
  return back_list(b, strings.s_split(as_text(b), text_or(sep), most))
}

fn m_rsplit(b, sep, most) {
  return back_list(b, strings.s_rsplit(as_text(b), text_or(sep), most))
}

fn m_splitlines(b, keep) {
  # Only \n and \r end lines here.
  t = as_text(b)
  return back_list(b, strings.lines_of(t, keep != kinds.MISSING and ops.truth(keep) == 1, 1))
}

fn m_strip(b, what) {
  return back(b, strings.stripped(as_text(b), text_or(what), 3))
}

fn m_lstrip(b, what) {
  return back(b, strings.stripped(as_text(b), text_or(what), 1))
}

fn m_rstrip(b, what) {
  return back(b, strings.stripped(as_text(b), text_or(what), 2))
}

# What startswith and endswith take: bytes, or a tuple of them.
fn starts(v, name) {
  x = types.inside(v)
  if types.kind(x) == kinds.TUPLE {
    r = errors.tuple(load32(x + 4))
    for i in 0..<load32(x + 4) {
      store(r + 8 + 8 * i, as_text(want(load(x + 8 + 8 * i))))
    }
    return r
  }
  y = as_bytes(x)
  if y == kinds.MISSING {
    errors.fail3(kinds.TYPE_ERROR, name, " first arg must be bytes or a tuple of bytes, not ", types.name_of(v))
  }
  return as_text(y)
}

fn m_startswith(b, v, from, end) {
  return strings.s_startswith(as_text(b), starts(v, "startswith"), from, end)
}

fn m_endswith(b, v, from, end) {
  return strings.s_endswith(as_text(b), starts(v, "endswith"), from, end)
}

fn m_removeprefix(b, v) {
  return back(b, strings.s_removeprefix(as_text(b), as_text(want(v))))
}

fn m_removesuffix(b, v) {
  return back(b, strings.s_removesuffix(as_text(b), as_text(want(v))))
}

fn m_partition(b, v) {
  return back_tuple(b, strings.s_partition(as_text(b), as_text(want(v))))
}

fn m_rpartition(b, v) {
  return back_tuple(b, strings.s_rpartition(as_text(b), as_text(want(v))))
}

# ASCII letters only.
let TO_UPPER = 1
let TO_LOWER = 2
let TO_OTHER = 3
let TO_TITLE = 4
let TO_FIRST = 5

fn changed(b, how) {
  n = load32(b + 4)
  r = new(load32(b), n)
  p = load(b + 16)
  q = load(r + 16)
  before = false
  for i in 0..<n {
    c = load8(p + i)
    small = below(c - 97, 26)
    large = below(c - 65, 26)
    want_large = how == TO_UPPER or how == TO_OTHER and small or how == TO_TITLE and not before or how == TO_FIRST and i == 0
    if small and want_large {
      store8(q + i, c - 32)
    } else if large and not want_large {
      store8(q + i, c + 32)
    } else {
      store8(q + i, c)
    }
    before = small or large
  }
  return r
}

fn m_upper(b) {
  return changed(b, TO_UPPER)
}

fn m_lower(b) {
  return changed(b, TO_LOWER)
}

fn m_swapcase(b) {
  return changed(b, TO_OTHER)
}

fn m_title(b) {
  return changed(b, TO_TITLE)
}

fn m_capitalize(b) {
  return changed(b, TO_FIRST)
}

# Whether all bytes are of a kind: ASCII texts have the same answers, and
# other bytes are of none.
fn only_ascii(b) {
  p = load(b + 16)
  for i in 0..<load32(b + 4) {
    if load8(p + i) >= 128 {
      return false
    }
  }
  return true
}

fn m_isalpha(b) {
  if not only_ascii(b) {
    return kinds.FALSE
  }
  return strings.s_isalpha(as_text(b))
}

fn m_isdigit(b) {
  if not only_ascii(b) {
    return kinds.FALSE
  }
  return strings.s_isdigit(as_text(b))
}

fn m_isalnum(b) {
  if not only_ascii(b) {
    return kinds.FALSE
  }
  return strings.s_isalnum(as_text(b))
}

fn m_isspace(b) {
  n = load32(b + 4)
  for i in 0..<n {
    c = load8(load(b + 16) + i)
    if c != 32 and (c < 9 or c > 13) {
      return kinds.FALSE
    }
  }
  return core.truth(n > 0)
}

fn m_isupper(b) {
  return core.truth(has_case(b, 65))
}

fn m_islower(b) {
  return core.truth(has_case(b, 97))
}

# Whether there are letters, and only those from `first` on.
fn has_case(b, first) {
  some = false
  for i in 0..<load32(b + 4) {
    c = load8(load(b + 16) + i)
    if below(c - first, 26) {
      some = true
    } else if below(bit_or(c, 32) - 97, 26) {
      return false
    }
  }
  return some
}

fn m_istitle(b) {
  return strings.s_istitle(as_text(b))
}

fn m_isascii(b) {
  return core.truth(only_ascii(b))
}

fn fill_of(v, name) {
  if v == kinds.MISSING {
    return " "
  }
  y = as_bytes(v)
  if y != kinds.MISSING {
    if load32(y + 4) == 1 {
      return as_text(y)
    }
  }
  errors.fail5(kinds.TYPE_ERROR, name, "() argument 2 must be a byte string of length 1, not ", types.name_of(v), "", "")
}

fn m_center(b, n, fill) {
  return back(b, strings.s_center(as_text(b), n, fill_of(fill, "center")))
}

fn m_ljust(b, n, fill) {
  return back(b, strings.s_ljust(as_text(b), n, fill_of(fill, "ljust")))
}

fn m_rjust(b, n, fill) {
  return back(b, strings.s_rjust(as_text(b), n, fill_of(fill, "rjust")))
}

fn m_zfill(b, n) {
  return back(b, strings.s_zfill(as_text(b), n))
}

fn m_expandtabs(b, n) {
  return back(b, strings.s_expandtabs(as_text(b), n))
}

fn m_translate(b, table, delete) {
  t = kinds.NONE
  if table != kinds.NONE {
    t = want(table)
    if load32(t + 4) != 256 {
      errors.value_error("translation table must be 256 characters long")
    }
  }
  gone = kinds.MISSING
  if delete != kinds.MISSING {
    gone = want(delete)
  }
  n = load32(b + 4)
  r = new(load32(b), n)
  k = 0
  for i in 0..<n {
    c = load8(load(b + 16) + i)
    if gone != kinds.MISSING {
      one = core.alloc(8)
      if contains(core.small(c), gone) {
        continue
      }
    }
    if t != kinds.NONE {
      c = load8(load(t + 16) + c)
    }
    store8(load(r + 16) + k, c)
    k += 1
  }
  store32(r + 4, k)
  return r
}

fn m_maketrans(from, into) {
  a = want(from)
  b = want(into)
  if load32(a + 4) != load32(b + 4) {
    errors.value_error("maketrans arguments must have same length")
  }
  r = new(kinds.BYTES, 256)
  p = load(r + 16)
  for i in 0..<256 {
    store8(p + i, i)
  }
  for i in 0..<load32(a + 4) {
    store8(p + load8(load(a + 16) + i), load8(load(b + 16) + i))
  }
  return r
}

# ---------------------------------------------------------------- whole numbers and bytes

fn is_little(order) {
  if order == kinds.MISSING {
    return false
  }
  if texts.is_text(order) {
    if texts.equal(order, "little") {
      return true
    }
    if texts.equal(order, "big") {
      return false
    }
  }
  errors.value_error("byteorder must be either 'little' or 'big'")
}

# int.from_bytes(…)
fn i_from_bytes(type, v, order, signed) {
  little = is_little(order)
  b = b_bytes(v, kinds.MISSING, kinds.MISSING)
  n = load32(b + 4)
  p = load(b + 16)
  r = kinds.ZERO
  i = 0
  # Seven bytes at a time.
  while i < n {
    x = 0
    k = 0
    while k < 7 and i < n {
      j = i
      if little {
        j = n - 1 - i
      }
      x = 256 * x + load8(p + j)
      k += 1
      i += 1
    }
    r = arith.add(arith.shift(r, 8 * k), core.small(x))
  }
  if signed != kinds.MISSING and n > 0 {
    if ops.truth(signed) {
      top = load8(p)
      if little {
        top = load8(p + n - 1)
      }
      if top >= 128 {
        r = arith.sub(r, arith.shift(kinds.ONE, 8 * n))
      }
    }
  }
  if type != types.at(kinds.INT_TYPE) {
    return calls.call1(type, r)
  }
  return r
}

# n.to_bytes(…)
fn i_to_bytes(v, length, order, signed) {
  v = arith.whole(v)
  n = 1
  if length != kinds.MISSING {
    n = ops.plain(ops.index(length))
  }
  little = is_little(order)
  if n < 0 {
    errors.value_error("length argument must be non-negative")
  }
  minus = arith.compare(v, kinds.ZERO) < 0
  with_sign = false
  if signed != kinds.MISSING {
    with_sign = ops.truth(signed)
  }
  if minus and not with_sign {
    errors.fail(kinds.OVERFLOW_ERROR, "can't convert negative int to unsigned")
  }
  size = arith.length(v)
  if with_sign {
    if minus {
      size = arith.length(arith.invert(v))
    }
    size += 1
  }
  if size > 8 * n and not (n == 0 and v == kinds.ZERO) {
    errors.fail(kinds.OVERFLOW_ERROR, "int too big to convert")
  }
  if minus {
    v = arith.add(v, arith.shift(kinds.ONE, 8 * n))
  }
  b = new(kinds.BYTES, n)
  p = load(b + 16)
  for i in 0..<n {
    x = 0
    for j in 0..<8 {
      x += shift_left(arith.bit_at(v, 8 * i + j), j)
    }
    if little {
      store8(p + i, x)
    } else {
      store8(p + n - 1 - i, x)
    }
  }
  return b
}

# ---------------------------------------------------------------- memoryview

fn b_memoryview(v) {
  b = as_bytes(v)
  if b == kinds.MISSING {
    errors.fail_for("memoryview: a bytes-like object is required, not '", v, "'")
  }
  m = core.alloc(16)
  store(m, kinds.MEMORYVIEW)
  store(m + 8, b)
  return m
}

fn v_tolist(m) {
  return lists.to_list(load(m + 8))
}

fn v_tobytes(m) {
  b = load(m + 8)
  return of(kinds.BYTES, load(b + 16), load32(b + 4))
}

fn v_hex(m, sep, group) {
  return m_hex(load(m + 8), sep, group)
}

fn v_release(v) {
  return kinds.NONE
}
