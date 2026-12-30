# raw
# Texts of programs written in Python. A text is one of two things:
#
#   TEXT   +4 how many characters, +8 its hash (0: not known), +12 the
#          characters, 4 bytes each
#   VIEW   the same at +4 and +8, +16 where the characters are, +24 the
#          buffer or the text that they are in: +16 alone would not keep it,
#          because it need not be a multiple of 8 (../heap.os)
#
# A buffer is +0 where its used part ends, +8 where it ends, and the
# characters. When something is added to a long text that is the last one in
# its buffer, only the new characters have to be written; the old text does
# not change by that. So a loop that makes a text piece by piece is not slow.

import "../core"
import "kinds"

# A sum that has fewer characters gets no buffer.
let LONG = 128

fn is_text(v) {
  if bit_and(v, 3) != 0 or below(v, 8) {
    return false
  }
  return bit_and(load32(v), 31) == kinds.TEXT
}

fn size(t) {
  return load32(t + 4)
}

# Where the characters are.
fn chars(t) {
  if load32(t) == kinds.TEXT {
    return t + 12
  }
  return load(t + 16)
}

fn at(t, i) {
  return load32(chars(t) + 4 * i)
}

fn new(n) {
  t = core.alloc_plain(12 + 4 * n)
  store32(t, kinds.TEXT)
  store32(t + 4, n)
  store32(t + 8, 0)
  return t
}

fn one(c) {
  if c < 256 {
    return core.CHARS + 16 * c
  }
  t = new(1)
  store32(t + 12, c)
  return t
}

# The n characters at p as a text.
fn from(p, n) {
  if n <= 0 {
    return ""
  }
  if n == 1 {
    return one(load32(p))
  }
  t = new(n)
  mem_copy(t + 12, p, 4 * n)
  return t
}

# n characters of t from the i-th on, counted from 0.
fn part(t, i, n) {
  if i == 0 and n == size(t) {
    return t
  }
  if n > LONG {
    # A view on the characters of t: they never change.
    place = t
    if load32(t) == kinds.VIEW {
      place = load(t + 24)
    }
    return view(place, chars(t) + 4 * i, n)
  }
  return from(chars(t) + 4 * i, n)
}

# The same text with its characters right after its first 12 bytes, as the
# functions of core.os need it.
fn plain(t) {
  if load32(t) == kinds.TEXT {
    return t
  }
  r = new(size(t))
  mem_copy(r + 12, load(t + 16), 4 * size(t))
  return r
}

fn same_chars(p, q, n) {
  end = p + 4 * n
  while p + 8 <= end {
    if load(p) != load(q) {
      return false
    }
    p += 8
    q += 8
  }
  if p < end {
    return load32(p) == load32(q)
  }
  return true
}

fn equal(a, b) {
  if a == b {
    return true
  }
  n = size(a)
  if n != size(b) {
    return false
  }
  x = load32(a + 8)
  y = load32(b + 8)
  if x != y and x != 0 and y != 0 {
    return false
  }
  return same_chars(chars(a), chars(b), n)
}

# -1, 0 or 1.
fn compare(a, b) {
  na = size(a)
  nb = size(b)
  p = chars(a)
  q = chars(b)
  n = core.least(na, nb)
  end = p + 4 * n
  while p < end {
    x = load32(p)
    y = load32(q)
    if x != y {
      if x < y {
        return -1
      }
      return 1
    }
    p += 4
    q += 4
  }
  if na == nb {
    return 0
  }
  if na < nb {
    return -1
  }
  return 1
}

# The hash of a text, never 0: the same as core.hash.
fn hash(t) {
  h = load32(t + 8)
  if h != 0 {
    return h
  }
  h = 2166136261
  p = chars(t)
  end = p + 4 * size(t)
  while p < end {
    h = bit_and(bit_xor(h, load32(p)) * 16777619, 4294967295)
    p += 4
  }
  if h == 0 {
    h = 1
  }
  store32(t + 8, h)
  return h
}

fn join2(a, b) {
  na = size(a)
  nb = size(b)
  if na == 0 {
    return b
  }
  if nb == 0 {
    return a
  }
  n = na + nb
  if n < LONG {
    t = new(n)
    mem_copy(t + 12, chars(a), 4 * na)
    mem_copy(t + 12 + 4 * na, chars(b), 4 * nb)
    return t
  }
  p = chars(a)
  if load32(a) == kinds.VIEW {
    # A text there starts with an odd number, which is no address.
    buffer = load(a + 24)
    end = p + 4 * na
    if load(buffer) == end {
      if end + 4 * nb <= load(buffer + 8) {
        mem_copy(end, chars(b), 4 * nb)
        store(buffer, end + 4 * nb)
        return view(buffer, p, n)
      }
    }
  } else if na < 4 * nb {
    # Not the way a text grows in a loop.
    t = new(n)
    mem_copy(t + 12, p, 4 * na)
    mem_copy(t + 12 + 4 * na, chars(b), 4 * nb)
    return t
  }
  buffer = core.alloc_plain(16 + 8 * n)
  mem_copy(buffer + 16, p, 4 * na)
  mem_copy(buffer + 16 + 4 * na, chars(b), 4 * nb)
  store(buffer, buffer + 16 + 4 * n)
  store(buffer + 8, buffer + 16 + 8 * n)
  return view(buffer, buffer + 16, n)
}

fn view(buffer, p, n) {
  v = core.alloc(32)
  store32(v, kinds.VIEW)
  store32(v + 4, n)
  store32(v + 8, 0)
  store(v + 16, p)
  store(v + 24, buffer)
  return v
}

fn repeat_text(t, k) {
  n = size(t)
  if k <= 0 or n == 0 {
    return ""
  }
  if k == 1 {
    return t
  }
  r = new(n * k)
  core.mem_repeat(r + 12, chars(t), 4 * n, k)
  return r
}

# ---------------------------------------------------------------- building

# Adds a text to one that is being built (core.sb_new).
fn add(b, t) {
  core.sb_chars(b, chars(t), size(t))
}

# The first k characters of what is being built, and it is done.
fn done(b) {
  n = load(b + 8)
  if n == 0 {
    core.sb_chars(b, 0, 0)
  }
  if n == 1 {
    c = load32(load(b))
    store(b + 8, core.IDLE)
    core.IDLE = b
    return one(c)
  }
  return core.sb_done(b)
}

# ---------------------------------------------------------------- output

fn out(t) {
  p = chars(t)
  end = p + 4 * size(t)
  while p < end {
    c = load32(p)
    if c < 128 {
      core.out_byte(c)
    } else {
      core.out_char(c)
    }
    p += 4
  }
}

# ---------------------------------------------------------------- finding

# Where the n characters at q are first in those from p to end, or 0.
fn find_chars(p, end, q, n) {
  if n == 0 {
    if p <= end {
      return p
    }
    return 0
  }
  last = end - 4 * n
  first = load32(q)
  while p <= last {
    if load32(p) == first {
      if same_chars(p, q, n) {
        return p
      }
    }
    p += 4
  }
  return 0
}

fn find_last(p, end, q, n) {
  x = end - 4 * n
  while x >= p {
    if same_chars(x, q, n) {
      return x
    }
    x -= 4
  }
  return 0
}

fn contains(t, s) {
  p = chars(t)
  return find_chars(p, p + 4 * size(t), chars(s), size(s)) != 0
}
