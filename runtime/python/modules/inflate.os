# raw
# Unpacks what deflate.os and other programs have packed (the hidden module
# _zlib): RFC 1951, inside of RFC 1950 (zlib) or RFC 1952 (gzip). What is
# wrong with the bytes is said in the words of zlib, as in Python.
#
# What waits between two calls is a bytes object: the fields below, tables,
# and the last bytes that were given out. A step (a head, the tables of a
# block, one symbol) is only taken when all its bits are there; the caller
# keeps the bytes that are left and gives them again.

import "../../core"
import "../bytes"
import "../errors"
import "../files"
import "../kinds"
import "../texts"
import "deflate"
import "digests"
import "hashes"

# What comes next: 0 the head, 1 a block, 2 stored bytes, 3 symbols, 4 the
# checks at the end; 5: nothing more.
let NEXT = 0
# 0: nothing around the blocks, 1: zlib, 2: gzip, 3: one of the two.
let WRAP = 8
let WIDTH = 16
let IS_LAST = 24
let LEFT = 32
let HELD = 40
let COUNT = 48
let CHECK = 56
let TOTAL = 64
# What could not be given out: a length and its distance, or a byte (distance
# 0).
let REST = 72
let REST_FAR = 80
let REST_BYTE = 88
let HISTORY = 96
let IS_FIXED = 104
let DICTIONARY = 112
let L_TABLE = 128
let D_TABLE = 8320
let PAST = 12416
let ROOM = 45184

let L_ROOT = 10
let D_ROOT = 9

# What an entry of a table is: bits 0-7 how many bits the code has, 8-15 what
# it means, 16-31 a value.
let LITERAL = 0
let WITH_EXTRA = 16
let END = 32
let WRONG = 64
let GOES_ON = 128

var FIXED_L = 0
var FIXED_D = 0
var OFFSETS = 0
var SORTED = 0
var NUMBERS = 0
var SIZES = 0

# Where the reader is.
var AT = 0
var STOP = 0
var BITS = 0
var MANY = 0
# What is given out; the first bytes of it are those from before.
var OUT = 0
var OUT_AT = 0
var OUT_ROOM = 0

var MESSAGE = 0

fn prepare() {
  deflate.prepare()
  if FIXED_L == 0 {
    OFFSETS = core.alloc_plain(64)
    SORTED = core.alloc_plain(1280)
    NUMBERS = core.alloc_plain(64)
    SIZES = core.alloc_plain(1280)
    p = core.alloc_plain(8192)
    build(p, deflate.FIXED_SIZES, 288, 0, L_ROOT)
    FIXED_D = core.alloc_plain(4096)
    for i in 0..<32 {
      store32(SIZES + 4 * i, 5)
    }
    build(FIXED_D, SIZES, 32, 1, D_ROOT)
    FIXED_L = p
  }
}

# Makes a table for codes of these sizes (kind 0: literals and lengths, 1:
# distances, 2: sizes). Returns false when they do not fit together.
fn build(table, sizes, n, kind, root) {
  mem_fill(NUMBERS, 0, 64)
  for i in 0..<n {
    p = NUMBERS + 4 * load32(sizes + 4 * i)
    store32(p, load32(p) + 1)
  }
  longest = 15
  while longest > 0 and load32(NUMBERS + 4 * longest) == 0 {
    longest -= 1
  }
  if longest == 0 {
    # No codes: whoever uses one is told then.
    for i in 0..<shift_left(1, root) {
      store32(table + 4 * i, 256 * WRONG + 1)
    }
    return true
  }
  free = 1
  for size in 1..<16 {
    free = 2 * free - load32(NUMBERS + 4 * size)
    if free < 0 {
      return false
    }
  }
  if free > 0 and (kind == 2 or longest != 1) {
    return false
  }
  store32(OFFSETS + 4, 0)
  for size in 1..<15 {
    store32(OFFSETS + 4 * size + 4, load32(OFFSETS + 4 * size) + load32(NUMBERS + 4 * size))
  }
  used = 0
  for i in 0..<n {
    size = load32(sizes + 4 * i)
    if size != 0 {
      p = OFFSETS + 4 * size
      store32(SORTED + 4 * load32(p), i)
      store32(p, load32(p) + 1)
      used += 1
    }
  }
  for i in 0..<shift_left(1, root) {
    store32(table + 4 * i, 256 * WRONG + 1)
  }
  next = shift_left(1, root)
  code = 0
  at = 0
  sub = 0
  low = -1
  wide = 0
  for size in 1..<longest + 1 {
    code = shift_left(code, 1)
    many = load32(NUMBERS + 4 * size)
    left = many
    while left > 0 {
      symbol = load32(SORTED + 4 * at)
      at += 1
      entry = entry_of(kind, symbol)
      back = deflate.turned(code, size)
      code += 1
      if size <= root {
        entry += size
        i = back
        while i < shift_left(1, root) {
          store32(table + 4 * i, entry)
          i += shift_left(1, size)
        }
      } else {
        if bit_and(back, shift_left(1, root) - 1) != low {
          low = bit_and(back, shift_left(1, root) - 1)
          sub = next
          # As many bits as the codes that begin like this one need.
          wide = size - root
          room = shift_left(1, wide) - left
          while wide + root < longest and room > 0 {
            wide += 1
            room = 2 * room - load32(NUMBERS + 4 * (wide + root))
          }
          next += shift_left(1, wide)
          for j in 0..<shift_left(1, wide) {
            store32(table + 4 * (sub + j), 256 * WRONG + 1)
          }
          store32(table + 4 * low, 65536 * sub + 256 * (GOES_ON + wide) + root)
        }
        entry += size - root
        i = shift_right(back, root)
        while i < shift_left(1, wide) {
          store32(table + 4 * (sub + i), entry)
          i += shift_left(1, size - root)
        }
      }
      left -= 1
    }
  }
  return true
}

fn entry_of(kind, n) {
  if kind == 2 {
    return 65536 * n
  }
  if kind == 1 {
    if n > 29 {
      return 256 * WRONG
    }
    if n < 4 {
      return 65536 * (n + 1) + 256 * WITH_EXTRA
    }
    more = shift_right(n, 1) - 1
    return 65536 * (shift_left(2 + bit_and(n, 1), more) + 1) + 256 * (WITH_EXTRA + more)
  }
  if n < 256 {
    return 65536 * n
  }
  if n == 256 {
    return 256 * END
  }
  if n > 285 {
    return 256 * WRONG
  }
  c = n - 257
  if c < 8 {
    return 65536 * (c + 3) + 256 * WITH_EXTRA
  }
  if c == 28 {
    return 65536 * 258 + 256 * WITH_EXTRA
  }
  more = shift_right(c, 2) - 1
  return 65536 * (shift_left(4 + bit_and(c, 3), more) + 3) + 256 * (WITH_EXTRA + more)
}

# ---------------------------------------------------------------- reading

# Whether n bits are there (up to 32); they are in BITS then.
fn has(n) {
  while MANY < n {
    if AT == STOP {
      return false
    }
    BITS = bit_or(BITS, shift_left(load8(AT), MANY))
    AT += 1
    MANY += 8
  }
  return true
}

fn low(n) {
  return bit_and(BITS, shift_left(1, n) - 1)
}

fn drop(n) {
  BITS = shift_right_u(BITS, n)
  MANY -= n
}

fn take(n) {
  x = low(n)
  drop(n)
  return x
}

# Bytes that are not needed yet go back.
fn give_back() {
  while MANY >= 8 {
    AT -= 1
    MANY -= 8
  }
  BITS = low(MANY)
}

fn need(n) {
  if OUT_AT + n > OUT_ROOM {
    room = 2 * OUT_ROOM + n
    more = core.alloc_plain(room)
    mem_copy(more, OUT, OUT_AT)
    OUT = more
    OUT_ROOM = room
  }
}

let FINE = 0
let NEEDS_MORE = 1
let IS_FULL = 2
let IS_WRONG = 3

fn wrong(text) {
  MESSAGE = text
  return IS_WRONG
}

fn head(s) {
  wrap = load(s + WRAP)
  if not has(16) {
    return NEEDS_MORE
  }
  if wrap >= 2 and low(16) == 35615 {
    return gzip_head(s)
  }
  x = low(16)
  if wrap == 2 or (bit_and(x, 255) * 256 + shift_right(x, 8)) mod 31 != 0 {
    return wrong("incorrect header check")
  }
  if bit_and(x, 15) != 8 {
    return wrong("unknown compression method")
  }
  width = bit_and(shift_right(x, 4), 15) + 8
  if load(s + WIDTH) == 0 {
    store(s + WIDTH, width)
  }
  if width > 15 or width > load(s + WIDTH) {
    return wrong("invalid window size")
  }
  if bit_and(x, 8192) != 0 {
    # A dictionary has to be known: its sum follows.
    if not has(48) {
      return NEEDS_MORE
    }
    sum = 0
    drop(16)
    for i in 0..<4 {
      sum = 256 * sum + take(8)
    }
    if load(s + DICTIONARY) != sum {
      MESSAGE = ""
      return IS_WRONG
    }
  } else {
    drop(16)
  }
  store(s + WRAP, 1)
  store(s + CHECK, 1)
  store(s + NEXT, 1)
  return FINE
}

# What stands before the blocks of a file of gzip. Where its last byte is not
# there yet nothing of it is taken.
fn gzip_head(s) {
  p = AT - 2
  size = STOP - p
  if size < 10 {
    if size > 2 and load8(p + 2) != 8 {
      return wrong("unknown compression method")
    }
    if size > 3 and bit_and(load8(p + 3), 224) != 0 {
      return wrong("unknown header flags set")
    }
    return NEEDS_MORE
  }
  if load8(p + 2) != 8 {
    return wrong("unknown compression method")
  }
  flags = load8(p + 3)
  if bit_and(flags, 224) != 0 {
    return wrong("unknown header flags set")
  }
  n = 10
  if bit_and(flags, 4) != 0 {
    if size < n + 2 {
      return NEEDS_MORE
    }
    n += 2 + load16(p + n)
  }
  for which in 0..<2 {
    if bit_and(flags, 8 + 8 * which) != 0 {
      while n < size and load8(p + n) != 0 {
        n += 1
      }
      n += 1
    }
  }
  if bit_and(flags, 2) != 0 {
    if n + 2 > size {
      return NEEDS_MORE
    }
    if load16(p + n) != bit_and(hashes.crc_of(p, n, 0), 65535) {
      return wrong("header crc mismatch")
    }
    n += 2
  }
  if n > size {
    return NEEDS_MORE
  }
  AT = p + n
  BITS = 0
  MANY = 0
  store(s + WRAP, 2)
  store(s + CHECK, 0)
  store(s + NEXT, 1)
  return FINE
}

fn block(s) {
  if load(s + IS_LAST) != 0 {
    drop(bit_and(MANY, 7))
    store(s + NEXT, 4)
    return FINE
  }
  if not has(3) {
    return NEEDS_MORE
  }
  kind = bit_and(shift_right(BITS, 1), 3)
  last = low(1)
  if kind == 3 {
    return wrong("invalid block type")
  }
  if kind == 0 {
    # The two lengths begin with a new byte.
    skip = 3 + bit_and(MANY - 3, 7)
    if not has(skip + 32) {
      return NEEDS_MORE
    }
    drop(skip)
    n = take(16)
    if take(16) != 65535 - n {
      return wrong("invalid stored block lengths")
    }
    store(s + LEFT, n)
    store(s + NEXT, 2)
  } else if kind == 1 {
    drop(3)
    store(s + IS_FIXED, 1)
    store(s + NEXT, 3)
  } else {
    r = tables(s)
    if r != FINE {
      return r
    }
    store(s + IS_FIXED, 0)
    store(s + NEXT, 3)
  }
  store(s + IS_LAST, last)
  return FINE
}

fn tables(s) {
  if not has(17) {
    return NEEDS_MORE
  }
  drop(3)
  l_count = take(5) + 257
  d_count = take(5) + 1
  few = take(4) + 4
  if l_count > 286 or d_count > 30 {
    return wrong("too many length or distance symbols")
  }
  mem_fill(SIZES, 0, 76)
  for i in 0..<few {
    if not has(3) {
      return NEEDS_MORE
    }
    store32(SIZES + 4 * load8(deflate.ORDER + i), take(3))
  }
  table = s + L_TABLE
  if not build(table, SIZES, 19, 2, 7) {
    return wrong("invalid code lengths set")
  }
  n = 0
  all = l_count + d_count
  while n < all {
    # The code is known as soon as its own bits are there.
    e = load32(table + 4 * low(7))
    while bit_and(e, 255) > MANY {
      if not has(MANY + 1) {
        return NEEDS_MORE
      }
      e = load32(table + 4 * low(7))
    }
    symbol = shift_right(e, 16)
    size = bit_and(e, 255)
    if symbol < 16 {
      drop(size)
      store32(SIZES + 4 * n, symbol)
      n += 1
      continue
    }
    value = 0
    times = 0
    if symbol == 16 {
      if not has(size + 2) {
        return NEEDS_MORE
      }
      drop(size)
      if n == 0 {
        return wrong("invalid bit length repeat")
      }
      value = load32(SIZES + 4 * n - 4)
      times = 3 + take(2)
    } else if symbol == 17 {
      if not has(size + 3) {
        return NEEDS_MORE
      }
      drop(size)
      times = 3 + take(3)
    } else {
      if not has(size + 7) {
        return NEEDS_MORE
      }
      drop(size)
      times = 11 + take(7)
    }
    if n + times > all {
      return wrong("invalid bit length repeat")
    }
    for i in 0..<times {
      store32(SIZES + 4 * n, value)
      n += 1
    }
  }
  if load32(SIZES + 1024) == 0 {
    return wrong("invalid code -- missing end-of-block")
  }
  if not build(s + L_TABLE, SIZES, l_count, 0, L_ROOT) {
    return wrong("invalid literal/lengths set")
  }
  if not build(s + D_TABLE, SIZES + 4 * l_count, d_count, 1, D_ROOT) {
    return wrong("invalid distances set")
  }
  return FINE
}

# Gives out what did not fit before.
fn rest(s, limit) {
  n = load(s + REST)
  if n == 0 {
    return FINE
  }
  if limit >= 0 and n > limit - OUT_AT {
    n = limit - OUT_AT
  }
  need(n)
  far = load(s + REST_FAR)
  if far == 0 {
    if n > 0 {
      store8(OUT + OUT_AT, load(s + REST_BYTE))
    }
  } else {
    for i in 0..<n {
      store8(OUT + OUT_AT + i, load8(OUT + OUT_AT + i - far))
    }
  }
  OUT_AT += n
  n = load(s + REST) - n
  store(s + REST, n)
  if n > 0 {
    return IS_FULL
  }
  return FINE
}

fn stored(s, limit) {
  while load(s + LEFT) > 0 {
    n = load(s + LEFT)
    # Whole bytes may be in BITS.
    if MANY > 0 {
      if limit >= 0 and OUT_AT >= limit {
        return IS_FULL
      }
      need(1)
      store8(OUT + OUT_AT, take(8))
      OUT_AT += 1
      store(s + LEFT, n - 1)
      continue
    }
    if n > STOP - AT {
      n = STOP - AT
    }
    if n == 0 {
      return NEEDS_MORE
    }
    if limit >= 0 and n > limit - OUT_AT {
      n = limit - OUT_AT
      if n == 0 {
        return IS_FULL
      }
    }
    need(n)
    mem_copy(OUT + OUT_AT, AT, n)
    AT += n
    OUT_AT += n
    store(s + LEFT, load(s + LEFT) - n)
  }
  store(s + NEXT, 1)
  return FINE
}

fn symbols(s, limit) {
  l_table = s + L_TABLE
  d_table = s + D_TABLE
  if load(s + IS_FIXED) != 0 {
    l_table = FIXED_L
    d_table = FIXED_D
  }
  held = BITS
  count = MANY
  p = AT
  end = STOP
  out = OUT + OUT_AT
  most = OUT + OUT_ROOM - 272
  full = 0
  if limit >= 0 {
    full = OUT + limit
  }
  answer = FINE
  while true {
    if out > most {
      OUT_AT = out - OUT
      need(OUT_AT + 1024)
      out = OUT + OUT_AT
      most = OUT + OUT_ROOM - 272
      if limit >= 0 {
        full = OUT + limit
      }
    }
    if count < 48 {
      if end - p >= 8 {
        held = bit_or(held, shift_left(load(p), count))
        n = shift_right(63 - count, 3)
        p += n
        count += 8 * n
        # Of the last byte only a part may be in.
        held = bit_and(held, shift_left(1, count) - 1)
      } else {
        while count < 48 and p < end {
          held = bit_or(held, shift_left(load8(p), count))
          p += 1
          count += 8
        }
      }
    }
    e = load32(l_table + 4 * bit_and(held, 1023))
    size = bit_and(e, 255)
    kind = bit_and(shift_right(e, 8), 255)
    if kind >= GOES_ON {
      e = load32(l_table + 4 * (shift_right(e, 16) + bit_and(shift_right(held, 10), shift_left(1, kind - GOES_ON) - 1)))
      size = 10 + bit_and(e, 255)
      kind = bit_and(shift_right(e, 8), 255)
    }
    if size > count {
      answer = NEEDS_MORE
      break
    }
    if kind == LITERAL {
      held = shift_right_u(held, size)
      count -= size
      if limit >= 0 and out == full {
        store(s + REST, 1)
        store(s + REST_FAR, 0)
        store(s + REST_BYTE, shift_right(e, 16))
        answer = IS_FULL
        break
      }
      store8(out, shift_right(e, 16))
      out += 1
      continue
    }
    if kind == END {
      held = shift_right_u(held, size)
      count -= size
      store(s + NEXT, 1)
      break
    }
    if kind == WRONG {
      answer = wrong("invalid literal/length code")
      break
    }
    more = kind - WITH_EXTRA
    length = shift_right(e, 16) + bit_and(shift_right_u(held, size), shift_left(1, more) - 1)
    size += more
    back = shift_right_u(held, size)
    e = load32(d_table + 4 * bit_and(back, 511))
    bits_there = bit_and(e, 255)
    kind = bit_and(shift_right(e, 8), 255)
    if kind >= GOES_ON {
      e = load32(d_table + 4 * (shift_right(e, 16) + bit_and(shift_right(back, 9), shift_left(1, kind - GOES_ON) - 1)))
      bits_there = 9 + bit_and(e, 255)
      kind = bit_and(shift_right(e, 8), 255)
    }
    size += bits_there
    if size > count {
      answer = NEEDS_MORE
      break
    }
    if kind == WRONG {
      answer = wrong("invalid distance code")
      break
    }
    more = kind - WITH_EXTRA
    far = shift_right(e, 16) + bit_and(shift_right_u(back, bits_there), shift_left(1, more) - 1)
    size += more
    if size > count {
      answer = NEEDS_MORE
      break
    }
    if far > out - OUT {
      answer = wrong("invalid distance too far back")
      break
    }
    held = shift_right_u(held, size)
    count -= size
    if limit >= 0 and length > full - out {
      n = full - out
      store(s + REST, length - n)
      store(s + REST_FAR, far)
      length = n
      answer = IS_FULL
    }
    from = out - far
    if far >= 8 {
      n = 0
      while n < length {
        store(out + n, load(from + n))
        n += 8
      }
    } else {
      for i in 0..<length {
        store8(out + i, load8(from + i))
      }
    }
    out += length
    if answer != FINE {
      break
    }
  }
  OUT_AT = out - OUT
  AT = p
  BITS = held
  MANY = count
  return answer
}

fn checks(s, from) {
  wrap = load(s + WRAP)
  if wrap == 0 {
    store(s + NEXT, 5)
    return FINE
  }
  note(s, from)
  if not has(32) {
    return NEEDS_MORE
  }
  sum = take(8)
  if wrap == 1 {
    for i in 0..<3 {
      sum = 256 * sum + take(8)
    }
    if sum != load(s + CHECK) {
      return wrong("incorrect data check")
    }
  } else {
    sum += 256 * take(24)
    if sum != load(s + CHECK) {
      return wrong("incorrect data check")
    }
    if not has(32) {
      return NEEDS_MORE
    }
    if take(32) != bit_and(load(s + TOTAL), 4294967295) {
      return wrong("incorrect length check")
    }
  }
  store(s + NEXT, 5)
  return FINE
}

var NOTED = 0

# Adds what was given out since the last time to the sum.
fn note(s, from) {
  if NOTED < from {
    NOTED = from
  }
  n = OUT_AT - NOTED
  if load(s + WRAP) == 1 {
    store(s + CHECK, hashes.adler_of(OUT + NOTED, n, load(s + CHECK)))
  } else if load(s + WRAP) == 2 {
    store(s + CHECK, hashes.crc_of(OUT + NOTED, n, load(s + CHECK)))
  }
  store(s + TOTAL, load(s + TOTAL) + n)
  NOTED = OUT_AT
}

# ---------------------------------------------------------------- the module

fn new(wbits, dictionary) {
  digests.prepare()
  prepare()
  b = bytes.new(kinds.BYTES, ROOM)
  s = load(b + 16)
  mem_fill(s, 0, 128)
  wbits = core.untag(wbits)
  wrap = 1
  if wbits < 0 {
    wrap = 0
    wbits = 0 - wbits
  } else if wbits > 47 {
    wrap = 3
    wbits = 15
  } else if wbits > 31 {
    wrap = 3
    wbits -= 32
  } else if wbits > 15 {
    wrap = 2
    wbits -= 16
  }
  store(s + WRAP, wrap)
  store(s + WIDTH, wbits)
  if wrap == 0 {
    store(s + NEXT, 1)
  }
  if dictionary != kinds.NONE {
    d = bytes.want(dictionary)
    p = load(d + 16)
    n = load32(d + 4)
    store(s + DICTIONARY, hashes.adler_of(p, n, 1))
    if n > 32768 {
      p += n - 32768
      n = 32768
    }
    mem_copy(s + PAST, p, n)
    store(s + HISTORY, n)
  }
  return b
}

# Unpacks more bytes, at most `most` of them (0: all). Returns a tuple: the
# bytes, how many of those in `data` are left, and 0 when all is done, 1 when
# more is needed, 2 when there was no room for more; or a text that says what
# is wrong.
fn unpack(state, data, most) {
  prepare()
  s = load(state + 16)
  d = bytes.want(data)
  AT = load(d + 16)
  STOP = AT + load32(d + 4)
  BITS = load(s + HELD)
  MANY = load(s + COUNT)
  from = load(s + HISTORY)
  most = core.untag(most)
  limit = -1
  OUT_ROOM = from + 1024 + 4 * load32(d + 4)
  if most > 0 {
    limit = from + most
    if OUT_ROOM > limit + 1024 {
      OUT_ROOM = limit + 1024
    }
  }
  OUT = core.alloc_plain(OUT_ROOM)
  mem_copy(OUT, s + PAST, from)
  OUT_AT = from
  NOTED = from
  answer = rest(s, limit)
  while answer == FINE and load(s + NEXT) < 5 {
    # Where to go on when a step cannot be taken yet.
    at = AT
    bits_there = BITS
    many = MANY
    next = load(s + NEXT)
    if next == 0 {
      answer = head(s)
    } else if next == 1 {
      answer = block(s)
    } else if next == 2 {
      answer = stored(s, limit)
    } else if next == 3 {
      answer = symbols(s, limit)
    } else {
      answer = checks(s, from)
    }
    if answer == NEEDS_MORE and next != 2 and next != 3 {
      AT = at
      BITS = bits_there
      MANY = many
    }
  }
  if answer == IS_WRONG {
    OUT = 0
    if MESSAGE == "" {
      return kinds.NONE
    }
    return MESSAGE
  }
  note(s, from)
  give_back()
  store(s + HELD, BITS)
  store(s + COUNT, MANY)
  keep = OUT_AT
  if keep > 32768 {
    keep = 32768
  }
  mem_copy(s + PAST, OUT + OUT_AT - keep, keep)
  store(s + HISTORY, keep)
  b = bytes.new(kinds.BYTES, OUT_AT - from)
  mem_copy(load(b + 16), OUT + from, OUT_AT - from)
  OUT = 0
  return files.tuple3(b, core.small(STOP - AT), core.small(answer))
}
