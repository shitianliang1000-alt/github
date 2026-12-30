# raw
# The methods of str. A function s_NAME(t, …) is the method NAME; what was
# not given is MISSING.

import "../core"
import "arith"
import "bytes"
import "dicts"
import "errors"
import "format"
import "functions"
import "kinds"
import "letters"
import "lists"
import "loops"
import "ops"
import "texts"
import "types"

# The text that an argument has to be. `what` says it for the message:
# "find() argument 1 must be str, not int".
fn want(v, what) {
  x = types.inside(v)
  if not texts.is_text(x) {
    errors.fail3(kinds.TYPE_ERROR, what, " must be str, not ", types.name_of(v))
  }
  return x
}

fn number_or(v, otherwise) {
  if v == kinds.MISSING {
    return otherwise
  }
  return ops.plain(ops.index(v))
}

# ---------------------------------------------------------------- parts

# t[a:b:c]
fn slice(t, s) {
  ops.cut(s, texts.size(t))
  n = ops.COUNT
  if ops.STEP == 1 {
    return texts.part(t, ops.FROM, n)
  }
  if n == 0 {
    return ""
  }
  r = texts.new(n)
  p = texts.chars(t) + 4 * ops.FROM
  step = 4 * ops.STEP
  q = r + 12
  for i in 0..<n {
    store32(q, load32(p))
    q += 4
    p += step
  }
  if n == 1 {
    return texts.one(load32(r + 12))
  }
  return r
}

# Where find() and others look: from the character A up to B.
var A = 0
var B = 0

fn cut(n, from, end) {
  A = 0
  B = n
  if from != kinds.MISSING and from != kinds.NONE {
    A = ops.slice_index(from)
    if A < 0 {
      A += n
      if A < 0 {
        A = 0
      }
    }
  }
  if end != kinds.MISSING and end != kinds.NONE {
    B = ops.slice_index(end)
    if B < 0 {
      B += n
      if B < 0 {
        B = 0
      }
    }
    if B > n {
      B = n
    }
  }
}

# ---------------------------------------------------------------- finding

# Where s is in t, counted from 0, or -1.
fn place_of(t, s, from, end, last) {
  cut(texts.size(t), from, end)
  p = texts.chars(t)
  n = texts.size(s)
  if A + n > B {
    return -1
  }
  q = 0
  if last {
    q = texts.find_last(p + 4 * A, p + 4 * B, texts.chars(s), n)
  } else {
    q = texts.find_chars(p + 4 * A, p + 4 * B, texts.chars(s), n)
  }
  if q == 0 {
    return -1
  }
  return (q - p) / 4
}

fn s_find(t, s, from, end) {
  return core.small(place_of(t, want(s, "find() argument 1"), from, end, false))
}

fn s_rfind(t, s, from, end) {
  return core.small(place_of(t, want(s, "rfind() argument 1"), from, end, true))
}

fn s_index(t, s, from, end) {
  i = place_of(t, want(s, "index() argument 1"), from, end, false)
  if i < 0 {
    errors.value_error("substring not found")
  }
  return core.small(i)
}

fn s_rindex(t, s, from, end) {
  i = place_of(t, want(s, "rindex() argument 1"), from, end, true)
  if i < 0 {
    errors.value_error("substring not found")
  }
  return core.small(i)
}

fn s_count(t, s, from, end) {
  s = want(s, "count() argument 1")
  cut(texts.size(t), from, end)
  n = texts.size(s)
  if A > B {
    return kinds.ZERO
  }
  if n == 0 {
    return core.small(B - A + 1)
  }
  p = texts.chars(t) + 4 * A
  stop = texts.chars(t) + 4 * B
  q = texts.chars(s)
  k = 0
  while true {
    p = texts.find_chars(p, stop, q, n)
    if p == 0 {
      break
    }
    k += 1
    p += 4 * n
  }
  return core.small(k)
}

# Whether s is at the start (or at the end) of the part of t.
fn is_at(t, s, at_end) {
  n = texts.size(s)
  if A + n > B {
    return false
  }
  i = A
  if at_end {
    i = B - n
  }
  return texts.same_chars(texts.chars(t) + 4 * i, texts.chars(s), n)
}

fn starts(t, v, from, end, at_end, name) {
  cut(texts.size(t), from, end)
  x = types.inside(v)
  if texts.is_text(x) {
    return core.truth(is_at(t, x, at_end))
  }
  if types.kind(x) != kinds.TUPLE {
    errors.fail3(kinds.TYPE_ERROR, name, " first arg must be str or a tuple of str, not ", types.name_of(v))
  }
  for i in 0..<load32(x + 4) {
    s = types.inside(load(x + 8 + 8 * i))
    if not texts.is_text(s) {
      errors.fail5(kinds.TYPE_ERROR, "tuple for ", name, " must only contain str, not ", types.name_of(load(x + 8 + 8 * i)), "")
    }
    if is_at(t, s, at_end) {
      return kinds.TRUE
    }
  }
  return kinds.FALSE
}

fn s_startswith(t, v, from, end) {
  return starts(t, v, from, end, false, "startswith")
}

fn s_endswith(t, v, from, end) {
  return starts(t, v, from, end, true, "endswith")
}

fn s_removeprefix(t, s) {
  s = want(s, "removeprefix() argument")
  A = 0
  B = texts.size(t)
  if is_at(t, s, false) {
    return texts.part(t, texts.size(s), texts.size(t) - texts.size(s))
  }
  return t
}

fn s_removesuffix(t, s) {
  s = want(s, "removesuffix() argument")
  A = 0
  B = texts.size(t)
  if texts.size(s) > 0 and is_at(t, s, true) {
    return texts.part(t, 0, texts.size(t) - texts.size(s))
  }
  return t
}

# ---------------------------------------------------------------- taking apart

fn want_separator(v, what) {
  x = types.inside(v)
  if not texts.is_text(x) {
    errors.fail3(kinds.TYPE_ERROR, "must be ", what, types.name_of(v))
  }
  if texts.size(x) == 0 {
    errors.value_error("empty separator")
  }
  return x
}

fn s_split(t, sep, most) {
  k = number_or(most, -1)
  if k < 0 {
    k = core.MAX_SMALL
  }
  l = core.list_new(4)
  n = texts.size(t)
  p = texts.chars(t)
  i = 0
  if sep == kinds.MISSING or sep == kinds.NONE {
    # At any run of spaces.
    while true {
      while i < n {
        if not letters.is_space(load32(p + 4 * i)) {
          break
        }
        i += 1
      }
      if i >= n {
        break
      }
      if k == 0 {
        core.lpush(l, texts.part(t, i, n - i))
        break
      }
      k -= 1
      j = i
      while i < n {
        if letters.is_space(load32(p + 4 * i)) {
          break
        }
        i += 1
      }
      core.lpush(l, texts.part(t, j, i - j))
    }
    return l
  }
  s = want_separator(sep, "str or None, not ")
  m = texts.size(s)
  q = texts.chars(s)
  end = p + 4 * n
  while k > 0 {
    x = texts.find_chars(p + 4 * i, end, q, m)
    if x == 0 {
      break
    }
    j = (x - p) / 4
    core.lpush(l, texts.part(t, i, j - i))
    i = j + m
    k -= 1
  }
  core.lpush(l, texts.part(t, i, n - i))
  return l
}

fn s_rsplit(t, sep, most) {
  k = number_or(most, -1)
  if k < 0 {
    return s_split(t, sep, most)
  }
  l = core.list_new(4)
  n = texts.size(t)
  p = texts.chars(t)
  i = n
  if sep == kinds.MISSING or sep == kinds.NONE {
    while true {
      while i > 0 {
        if not letters.is_space(load32(p + 4 * i - 4)) {
          break
        }
        i -= 1
      }
      if i == 0 {
        break
      }
      if k == 0 {
        core.lpush(l, texts.part(t, 0, i))
        break
      }
      k -= 1
      j = i
      while i > 0 {
        if letters.is_space(load32(p + 4 * i - 4)) {
          break
        }
        i -= 1
      }
      core.lpush(l, texts.part(t, i, j - i))
    }
    lists.l_reverse(l)
    return l
  }
  s = want_separator(sep, "str or None, not ")
  m = texts.size(s)
  q = texts.chars(s)
  while k > 0 {
    x = 0
    if i >= m {
      x = texts.find_last(p, p + 4 * i, q, m)
    }
    if x == 0 {
      break
    }
    j = (x - p) / 4
    core.lpush(l, texts.part(t, j + m, i - j - m))
    i = j
    k -= 1
  }
  core.lpush(l, texts.part(t, 0, i))
  lists.l_reverse(l)
  return l
}

fn ends_line(c) {
  return c >= 10 and c <= 13 or c >= 28 and c <= 30 or c == 133 or c == 8232 or c == 8233
}

# With `few` only \n and \r end a line, as in bytes.
fn lines_of(t, keep, few) {
  l = core.list_new(4)
  n = texts.size(t)
  p = texts.chars(t)
  i = 0
  while i < n {
    j = i
    while i < n {
      c = load32(p + 4 * i)
      if c == 10 or c == 13 or few == 0 and ends_line(c) {
        break
      }
      i += 1
    }
    end = i
    if i < n {
      c = load32(p + 4 * i)
      i += 1
      if c == 13 and i < n {
        if load32(p + 4 * i) == 10 {
          i += 1
        }
      }
    }
    if keep {
      end = i
    }
    core.lpush(l, texts.part(t, j, end - j))
  }
  return l
}

fn s_splitlines(t, keep) {
  with_ends = false
  if keep != kinds.MISSING {
    with_ends = ops.truth(keep)
  }
  return lines_of(t, with_ends, 0)
}

fn s_partition(t, sep) {
  s = want_separator(sep, "str, not ")
  r = errors.tuple(3)
  p = texts.chars(t)
  n = texts.size(t)
  x = texts.find_chars(p, p + 4 * n, texts.chars(s), texts.size(s))
  if x == 0 {
    store(r + 8, t)
    store(r + 16, "")
    store(r + 24, "")
    return r
  }
  return three(r, t, s, (x - p) / 4)
}

fn s_rpartition(t, sep) {
  s = want_separator(sep, "str, not ")
  r = errors.tuple(3)
  p = texts.chars(t)
  n = texts.size(t)
  x = 0
  if n >= texts.size(s) {
    x = texts.find_last(p, p + 4 * n, texts.chars(s), texts.size(s))
  }
  if x == 0 {
    store(r + 8, "")
    store(r + 16, "")
    store(r + 24, t)
    return r
  }
  return three(r, t, s, (x - p) / 4)
}

fn three(r, t, s, i) {
  j = i + texts.size(s)
  store(r + 8, texts.part(t, 0, i))
  store(r + 16, s)
  store(r + 24, texts.part(t, j, texts.size(t) - j))
  return r
}

# ---------------------------------------------------------------- putting together

fn s_join(t, v) {
  l = types.inside(v)
  k = types.kind(l)
  p = 0
  if k == kinds.LIST {
    p = load(l + 16)
  } else if k == kinds.TUPLE {
    p = l + 8
  } else {
    if not loops.can_go_through(v) {
      errors.type_error("can only join an iterable")
    }
    l = lists.taken(v)
    p = load(l + 16)
  }
  n = load32(l + 4)
  if n == 0 {
    return ""
  }
  m = texts.size(t)
  size = m * (n - 1)
  for i in 0..<n {
    x = types.inside(load(p + 8 * i))
    if not texts.is_text(x) {
      sb = core.sb_new()
      texts.add(sb, "sequence item ")
      core.sb_int(sb, i)
      texts.add(sb, ": expected str instance, ")
      texts.add(sb, types.name_of(load(p + 8 * i)))
      texts.add(sb, " found")
      errors.type_error(texts.done(sb))
    }
    size += texts.size(x)
  }
  if n == 1 {
    return load(p)
  }
  if size <= 1 {
    sb = core.sb_new()
    for i in 0..<n {
      if i > 0 {
        texts.add(sb, t)
      }
      texts.add(sb, types.inside(load(p + 8 * i)))
    }
    return texts.done(sb)
  }
  r = texts.new(size)
  q = r + 12
  from = texts.chars(t)
  for i in 0..<n {
    if m > 0 and i > 0 {
      if m == 1 {
        store32(q, load32(from))
      } else {
        mem_copy(q, from, 4 * m)
      }
      q += 4 * m
    }
    x = types.inside(load(p + 8 * i))
    size = 4 * texts.size(x)
    if size == 4 {
      store32(q, load32(texts.chars(x)))
    } else {
      mem_copy(q, texts.chars(x), size)
    }
    q += size
  }
  return r
}

fn s_replace(t, old, new, count) {
  old = want(old, "replace() argument 1")
  new = want(new, "replace() argument 2")
  k = number_or(count, -1)
  if k < 0 {
    k = core.MAX_SMALL
  }
  n = texts.size(t)
  m = texts.size(old)
  p = texts.chars(t)
  end = p + 4 * n
  if k == 0 {
    return t
  }
  if m == 0 {
    # Between all characters.
    sb = core.sb_new()
    while k > 0 {
      texts.add(sb, new)
      k -= 1
      if p == end {
        break
      }
      core.sb_char(sb, load32(p))
      p += 4
    }
    core.sb_chars(sb, p, (end - p) / 4)
    return texts.done(sb)
  }
  q = texts.chars(old)
  x = texts.find_chars(p, end, q, m)
  if x == 0 {
    return t
  }
  if m == 1 and texts.size(new) == 1 {
    r = texts.new(n)
    mem_copy(r + 12, p, 4 * n)
    c = load32(q)
    d = load32(texts.chars(new))
    x = r + 12 + (x - p)
    end = r + 12 + 4 * n
    while x < end and k > 0 {
      if load32(x) == c {
        store32(x, d)
        k -= 1
      }
      x += 4
    }
    if n == 1 {
      return texts.one(load32(r + 12))
    }
    return r
  }
  sb = core.sb_new()
  while k > 0 and x != 0 {
    core.sb_chars(sb, p, (x - p) / 4)
    texts.add(sb, new)
    p = x + 4 * m
    k -= 1
    x = texts.find_chars(p, end, q, m)
  }
  core.sb_chars(sb, p, (end - p) / 4)
  return texts.done(sb)
}

# ---------------------------------------------------------------- at the ends

# sides: 1 at the start, 2 at the end, 3 both.
fn stripped(t, what, sides) {
  n = texts.size(t)
  p = texts.chars(t)
  i = 0
  j = n
  if what == kinds.MISSING or what == kinds.NONE {
    if bit_and(sides, 1) != 0 {
      while i < j {
        if not letters.is_space(load32(p + 4 * i)) {
          break
        }
        i += 1
      }
    }
    if bit_and(sides, 2) != 0 {
      while j > i {
        if not letters.is_space(load32(p + 4 * j - 4)) {
          break
        }
        j -= 1
      }
    }
    return texts.part(t, i, j - i)
  }
  s = types.inside(what)
  q = texts.chars(s)
  end = q + 4 * texts.size(s)
  if bit_and(sides, 1) != 0 {
    while i < j {
      if texts.find_chars(q, end, p + 4 * i, 1) == 0 {
        break
      }
      i += 1
    }
  }
  if bit_and(sides, 2) != 0 {
    while j > i {
      if texts.find_chars(q, end, p + 4 * j - 4, 1) == 0 {
        break
      }
      j -= 1
    }
  }
  return texts.part(t, i, j - i)
}

fn want_signs(v, name) {
  if v != kinds.MISSING and v != kinds.NONE {
    if not texts.is_text(types.inside(v)) {
      errors.type_error(texts.join2(name, " arg must be None or str"))
    }
  }
  return v
}

fn s_strip(t, what) {
  return stripped(t, want_signs(what, "strip"), 3)
}

fn s_lstrip(t, what) {
  return stripped(t, want_signs(what, "lstrip"), 1)
}

fn s_rstrip(t, what) {
  return stripped(t, want_signs(what, "rstrip"), 2)
}

# ---------------------------------------------------------------- width

fn fill_of(v) {
  if v == kinds.MISSING {
    return 32
  }
  x = types.inside(v)
  if not texts.is_text(x) {
    errors.fail_for("The fill character must be a unicode character, not ", v, "")
  }
  if texts.size(x) != 1 {
    errors.type_error("The fill character must be exactly one character long")
  }
  return texts.at(x, 0)
}

fn padded(t, before, after, fill) {
  if before <= 0 and after <= 0 {
    return t
  }
  n = texts.size(t)
  r = texts.new(before + n + after)
  q = r + 12
  for i in 0..<before {
    store32(q, fill)
    q += 4
  }
  mem_copy(q, texts.chars(t), 4 * n)
  q += 4 * n
  for i in 0..<after {
    store32(q, fill)
    q += 4
  }
  if before + n + after == 1 {
    return texts.one(load32(r + 12))
  }
  return r
}

fn s_center(t, width, fill) {
  w = number_or(width, 0)
  c = fill_of(fill)
  n = texts.size(t)
  if w <= n {
    return t
  }
  more = w - n
  before = more / 2 + bit_and(bit_and(more, w), 1)
  return padded(t, before, more - before, c)
}

fn s_ljust(t, width, fill) {
  w = number_or(width, 0)
  return padded(t, 0, w - texts.size(t), fill_of(fill))
}

fn s_rjust(t, width, fill) {
  w = number_or(width, 0)
  return padded(t, w - texts.size(t), 0, fill_of(fill))
}

fn s_zfill(t, width) {
  w = number_or(width, 0)
  n = texts.size(t)
  if w <= n {
    return t
  }
  r = padded(t, w - n, 0, 48)
  if n > 0 {
    c = texts.at(t, 0)
    if c == 43 or c == 45 {
      store32(r + 12, c)
      store32(r + 12 + 4 * (w - n), 48)
    }
  }
  return r
}

fn s_expandtabs(t, size) {
  every = number_or(size, 8)
  sb = core.sb_new()
  column = 0
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if c == 9 {
      if every > 0 {
        k = every - column mod every
        column += k
        repeat k {
          core.sb_char(sb, 32)
        }
      }
    } else {
      column += 1
      if c == 10 or c == 13 {
        column = 0
      }
      core.sb_char(sb, c)
    }
  }
  return texts.done(sb)
}

# ---------------------------------------------------------------- capital and small letters

fn only_ascii(t) {
  p = texts.chars(t)
  end = p + 4 * texts.size(t)
  while p < end {
    if load32(p) >= 128 {
      return false
    }
    p += 4
  }
  return true
}

# Texts of ASCII characters: `first` is the first letter that changes, by
# `more`.
fn quick_change(t, first, more) {
  n = texts.size(t)
  if n == 1 {
    c = texts.at(t, 0)
    if below(c - first, 26) {
      c += more
    }
    return texts.one(c)
  }
  if n == 0 {
    return t
  }
  r = texts.new(n)
  p = texts.chars(t)
  q = r + 12
  for i in 0..<n {
    c = load32(p + 4 * i)
    if below(c - first, 26) {
      c += more
    }
    store32(q + 4 * i, c)
  }
  return r
}

fn s_upper(t) {
  if only_ascii(t) {
    return quick_change(t, 97, -32)
  }
  sb = core.sb_new()
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    letters.add_upper(sb, load32(p + 4 * i))
  }
  return texts.done(sb)
}

fn has_case(c) {
  return letters.is_lower(c) or letters.is_upper(c) or letters.is_title(c)
}

# Signs that do not end a word: ' . : and accents.
fn is_passed_over(c) {
  if c < 128 {
    return c == 39 or c == 46 or c == 58 or c == 94 or c == 96
  }
  return c == 168 or c == 173 or c == 175 or c == 180 or c == 183 or c == 184 or c >= 688 and c <= 879 or c >= 8203 and c <= 8207 or c == 8216 or c == 8217 or c == 8228 or c == 8231
}

# The small letter for the i-th character. A Greek sigma has another form at
# the end of a word.
fn add_small(sb, p, n, i) {
  c = load32(p + 4 * i)
  if c != 0x3A3 {
    letters.add_lower(sb, c)
    return 0
  }
  j = i - 1
  while j >= 0 {
    if not is_passed_over(load32(p + 4 * j)) {
      break
    }
    j -= 1
  }
  last = false
  if j >= 0 {
    last = has_case(load32(p + 4 * j))
  }
  if last {
    j = i + 1
    while j < n {
      if not is_passed_over(load32(p + 4 * j)) {
        break
      }
      j += 1
    }
    if j < n {
      last = not has_case(load32(p + 4 * j))
    }
  }
  if last {
    core.sb_char(sb, 0x3C2)
  } else {
    core.sb_char(sb, 0x3C3)
  }
}

fn s_lower(t) {
  if only_ascii(t) {
    return quick_change(t, 65, 32)
  }
  sb = core.sb_new()
  p = texts.chars(t)
  n = texts.size(t)
  for i in 0..<n {
    add_small(sb, p, n, i)
  }
  return texts.done(sb)
}

fn s_casefold(t) {
  if only_ascii(t) {
    return quick_change(t, 65, 32)
  }
  sb = core.sb_new()
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    letters.add_folded(sb, load32(p + 4 * i))
  }
  return texts.done(sb)
}

fn s_title(t) {
  sb = core.sb_new()
  p = texts.chars(t)
  n = texts.size(t)
  before = false
  for i in 0..<n {
    if before {
      add_small(sb, p, n, i)
    } else {
      letters.add_title(sb, load32(p + 4 * i))
    }
    before = has_case(load32(p + 4 * i))
  }
  return texts.done(sb)
}

fn s_capitalize(t) {
  sb = core.sb_new()
  p = texts.chars(t)
  n = texts.size(t)
  for i in 0..<n {
    if i == 0 {
      letters.add_title(sb, load32(p))
    } else {
      add_small(sb, p, n, i)
    }
  }
  return texts.done(sb)
}

fn s_swapcase(t) {
  sb = core.sb_new()
  p = texts.chars(t)
  n = texts.size(t)
  for i in 0..<n {
    c = load32(p + 4 * i)
    if letters.is_upper(c) {
      add_small(sb, p, n, i)
    } else if letters.is_lower(c) {
      letters.add_upper(sb, c)
    } else {
      core.sb_char(sb, c)
    }
  }
  return texts.done(sb)
}

# ---------------------------------------------------------------- questions

let ALPHA = 1
let DECIMAL = 2
let DIGIT = 3
let NUMERIC = 4
let ALNUM = 5
let SPACE = 6

fn is_of(c, what) {
  if what == ALPHA {
    return letters.is_alpha(c)
  }
  if what == DECIMAL {
    return letters.is_decimal(c)
  }
  if what == DIGIT {
    return letters.is_digit(c)
  }
  if what == NUMERIC {
    return letters.is_numeric(c)
  }
  if what == SPACE {
    return letters.is_space(c)
  }
  return letters.is_alpha(c) or letters.is_decimal(c) or letters.is_digit(c) or letters.is_numeric(c)
}

fn all_of(t, what) {
  p = texts.chars(t)
  n = texts.size(t)
  if n == 0 {
    return kinds.FALSE
  }
  for i in 0..<n {
    if not is_of(load32(p + 4 * i), what) {
      return kinds.FALSE
    }
  }
  return kinds.TRUE
}

fn s_isalpha(t) {
  return all_of(t, ALPHA)
}

fn s_isdecimal(t) {
  return all_of(t, DECIMAL)
}

fn s_isdigit(t) {
  return all_of(t, DIGIT)
}

fn s_isnumeric(t) {
  return all_of(t, NUMERIC)
}

fn s_isalnum(t) {
  return all_of(t, ALNUM)
}

fn s_isspace(t) {
  return all_of(t, SPACE)
}

fn s_isascii(t) {
  return core.truth(only_ascii(t))
}

fn s_isprintable(t) {
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    if not letters.is_printable(load32(p + 4 * i)) {
      return kinds.FALSE
    }
  }
  return kinds.TRUE
}

fn s_isidentifier(t) {
  return core.truth(functions.is_identifier(t))
}

fn s_islower(t) {
  some = false
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if letters.is_upper(c) or letters.is_title(c) {
      return kinds.FALSE
    }
    if letters.is_lower(c) {
      some = true
    }
  }
  return core.truth(some)
}

fn s_isupper(t) {
  some = false
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if letters.is_lower(c) or letters.is_title(c) {
      return kinds.FALSE
    }
    if letters.is_upper(c) {
      some = true
    }
  }
  return core.truth(some)
}

fn s_istitle(t) {
  some = false
  before = false
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if letters.is_upper(c) or letters.is_title(c) {
      if before {
        return kinds.FALSE
      }
      before = true
      some = true
    } else if letters.is_lower(c) {
      if not before {
        return kinds.FALSE
      }
      some = true
    } else {
      before = false
    }
  }
  return core.truth(some)
}

# ---------------------------------------------------------------- tables

fn s_translate(t, table) {
  sb = core.sb_new()
  p = texts.chars(t)
  in_dict = types.kind(table) == kinds.DICT
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    v = kinds.MISSING
    if in_dict {
      v = dicts.get(table, core.small(c))
    } else {
      v = item_or(table, core.small(c))
    }
    if v == kinds.MISSING {
      core.sb_char(sb, c)
    } else if v != kinds.NONE {
      x = types.inside(v)
      if texts.is_text(x) {
        texts.add(sb, x)
      } else {
        n = arith.whole(x)
        if n == kinds.MISSING {
          errors.type_error("character mapping must return integer, None or str")
        }
        if bit_and(n, 1) == 0 or not below(core.untag(n), 0x110000) {
          errors.value_error("character mapping must be in range(0x110000)")
        }
        core.sb_char(sb, core.untag(n))
      }
    }
  }
  return texts.done(sb)
}

# o[key], or MISSING if there is none.
fn item_or(o, key) {
  frame = errors.FRAME
  handling = errors.HANDLING
  r = kinds.MISSING
  try {
    r = ops.item(o, key)
  } catch e {
    if not errors.is_a(e, kinds.LOOKUP_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
    r = kinds.MISSING
  }
  return r
}

fn b_maketrans(x, y, z) {
  d = dicts.new()
  if y == kinds.MISSING {
    if types.kind(types.inside(x)) != kinds.DICT {
      errors.type_error("if you give only one argument to maketrans it must be a dict")
    }
    from = types.inside(x)
    p = dicts.first(from)
    while p != 0 {
      key = load(p + 8)
      if texts.is_text(types.inside(key)) {
        if texts.size(types.inside(key)) != 1 {
          errors.value_error("string keys in translate table must be of length 1")
        }
        key = core.small(texts.at(types.inside(key), 0))
      } else if arith.whole(key) == kinds.MISSING {
        errors.type_error("keys in translate table must be strings or integers")
      }
      dicts.set(d, key, load(p + 16))
      p = dicts.next(from, p)
    }
    return d
  }
  if not texts.is_text(types.inside(x)) {
    errors.type_error("first maketrans argument must be a string if there is a second argument")
  }
  x = types.inside(x)
  y = want(y, "maketrans() argument 2")
  if texts.size(x) != texts.size(y) {
    errors.value_error("the first two maketrans arguments must have equal length")
  }
  for i in 0..<texts.size(x) {
    dicts.set(d, core.small(texts.at(x, i)), core.small(texts.at(y, i)))
  }
  if z != kinds.MISSING {
    z = want(z, "maketrans() argument 3")
    for i in 0..<texts.size(z) {
      dicts.set(d, core.small(texts.at(z, i)), kinds.NONE)
    }
  }
  return d
}

fn s_encode(t, encoding, how) {
  return bytes.encode(t, encoding, how)
}

fn s_format(t, args, named) {
  return format.b_format(t, args, named)
}

fn s_format_map(t, named) {
  return format.b_format_map(t, named)
}
