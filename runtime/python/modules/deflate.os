# raw
# Packs bytes for zlib, gzip and zipfile (the hidden module _zlib): the format
# of RFC 1951, inside of that of RFC 1950 (zlib) or RFC 1952 (gzip).
#
# The format leaves open which repetitions are used and where a block ends.
# Here this is decided as the library zlib by Jean-loup Gailly and Mark Adler
# describes it (its algorithm.txt), with the same limits, so that the result
# has the same size, and nearly always the same bytes, as Python's: chains of
# places with the same three bytes, a look at the next place before a
# repetition is taken, blocks of 16383 symbols, and trees made with a heap.
#
# What waits between two calls is a bytes object: the fields below, tables,
# and a window with the last bytes.

import "../../core"
import "../bytes"
import "../errors"
import "../kinds"
import "digests"
import "hashes"

let LEVEL = 0
# 0: nothing around the blocks, 1: zlib, 2: gzip.
let WRAP = 8
let WIDTH = 16
let HASH_BITS = 24
let MOST = 32
let STRATEGY = 40
# 0: nothing has been written, 1: the head has, 2: all has.
let STATUS = 48
# Where the next string starts, how many bytes are known from there on, and
# where the block starts (below 0 when the window has moved over it).
let START = 56
let AHEAD = 64
let BLOCK = 72
let LENGTH = 80
let FOUND = 88
let LAST_LENGTH = 96
let WAITS = 104
let HASH = 112
let INSERT = 120
let BITS = 128
let COUNT = 136
let SYMBOLS = 144
let CHECK = 152
let TOTAL = 160
# Bits that the block needs with trees of its own, and with the fixed ones.
let OWN = 168
let FIXED = 176
let HAS_DICTIONARY = 184
let L_TOP = 192
let D_TOP = 200
# The numbers of times or codes, and the lengths or parents, for literals and
# lengths, distances, and lengths of codes.
let L_CODES = 256
let L_SIZES = 2552
let D_CODES = 4848
let D_SIZES = 5096
let B_CODES = 5344
let B_SIZES = 5504
let HEAP = 5664
let DEPTH = 7960
let TABLES = 8536

# How far back a repetition may be: the window without this.
let MIN_AHEAD = 262
let HEAP_SIZE = 573

# The number of a length and of a distance, and what these begin with.
var LENGTH_CODE = 0
var LENGTH_BASE = 0
var DISTANCE_CODE = 0
var DISTANCE_BASE = 0
var FIXED_CODES = 0
var FIXED_SIZES = 0
var FIXED_FAR = 0
var ORDER = 0
var PER_SIZE = 0

# What is given out, and the bytes that come in.
var OUT = 0
var OUT_SIZE = 0
var OUT_ROOM = 0
var FROM = 0
var LEFT = 0

fn length_extra(c) {
  if c < 8 or c == 28 {
    return 0
  }
  return shift_right(c, 2) - 1
}

fn distance_extra(c) {
  if c < 4 {
    return 0
  }
  return shift_right(c, 1) - 1
}

fn prepare() {
  if ORDER != 0 {
    return 0
  }
  LENGTH_CODE = core.alloc_plain(256)
  LENGTH_BASE = core.alloc_plain(120)
  DISTANCE_CODE = core.alloc_plain(512)
  DISTANCE_BASE = core.alloc_plain(120)
  FIXED_CODES = core.alloc_plain(1152)
  FIXED_SIZES = core.alloc_plain(1152)
  FIXED_FAR = core.alloc_plain(120)
  PER_SIZE = core.alloc_plain(64)
  at = 0
  for c in 0..<28 {
    store32(LENGTH_BASE + 4 * c, at)
    for i in 0..<shift_left(1, length_extra(c)) {
      store8(LENGTH_CODE + at, c)
      at += 1
    }
  }
  store8(LENGTH_CODE + 255, 28)
  store32(LENGTH_BASE + 112, 0)
  at = 0
  for c in 0..<16 {
    store32(DISTANCE_BASE + 4 * c, at)
    for i in 0..<shift_left(1, distance_extra(c)) {
      store8(DISTANCE_CODE + at, c)
      at += 1
    }
  }
  at = shift_right(at, 7)
  for c in 16..<30 {
    store32(DISTANCE_BASE + 4 * c, shift_left(at, 7))
    for i in 0..<shift_left(1, distance_extra(c) - 7) {
      store8(DISTANCE_CODE + 256 + at, c)
      at += 1
    }
  }
  mem_fill(PER_SIZE, 0, 64)
  for i in 0..<288 {
    n = 8
    if i > 143 and i < 256 {
      n = 9
    } else if i > 255 and i < 280 {
      n = 7
    }
    store32(FIXED_SIZES + 4 * i, n)
    store32(PER_SIZE + 4 * n, load32(PER_SIZE + 4 * n) + 1)
  }
  make_codes(FIXED_CODES, FIXED_SIZES, 287)
  for i in 0..<30 {
    store32(FIXED_FAR + 4 * i, turned(i, 5))
  }
  order = core.alloc_plain(24)
  store(order, 434886569960280336)
  store(order + 8, 147777712915416330)
  store(order + 16, 983310)
  ORDER = order
  return 0
}

# The n lowest bits of x, the other way round.
fn turned(x, n) {
  r = 0
  for i in 0..<n {
    r = 2 * r + bit_and(x, 1)
    x = shift_right(x, 1)
  }
  return r
}

# ---------------------------------------------------------------- bits

fn need(n) {
  if OUT_SIZE + n > OUT_ROOM {
    room = 2 * OUT_ROOM + n
    more = core.alloc_plain(room)
    mem_copy(more, OUT, OUT_SIZE)
    OUT = more
    OUT_ROOM = room
  }
  return 0
}

# There is room for them.
fn send(s, value, n) {
  count = load(s + COUNT)
  held = bit_or(load(s + BITS), shift_left(value, count))
  count += n
  if count >= 32 {
    store32(OUT + OUT_SIZE, held)
    OUT_SIZE += 4
    held = shift_right_u(held, 32)
    count -= 32
  }
  store(s + BITS, held)
  store(s + COUNT, count)
}

# Gives out all whole bytes, and with `all` also the last bits.
fn flush_bits(s, all) {
  need(16)
  held = load(s + BITS)
  count = load(s + COUNT)
  while count >= 8 or all and count > 0 {
    store8(OUT + OUT_SIZE, bit_and(held, 255))
    OUT_SIZE += 1
    held = shift_right_u(held, 8)
    count -= 8
  }
  if count < 0 {
    count = 0
  }
  store(s + BITS, held)
  store(s + COUNT, count)
}

fn put(b) {
  store8(OUT + OUT_SIZE, bit_and(b, 255))
  OUT_SIZE += 1
}

# ---------------------------------------------------------------- trees

# Codes for symbols of these sizes: those of the same size follow each other.
fn make_codes(codes, sizes, top) {
  next = core.alloc_plain(64)
  code = 0
  store32(next, 0)
  for n in 1..<16 {
    before = 0
    if n > 1 {
      before = load32(PER_SIZE + 4 * n - 4)
    }
    code = shift_left(code + before, 1)
    store32(next + 4 * n, code)
  }
  for i in 0..<top + 1 {
    n = load32(sizes + 4 * i)
    if n > 0 {
      code = load32(next + 4 * n)
      store32(next + 4 * n, code + 1)
      store32(codes + 4 * i, turned(code, n))
    }
  }
}

# Whether a comes out of the heap before b.
fn is_less(s, codes, a, b) {
  x = load32(codes + 4 * a)
  y = load32(codes + 4 * b)
  return x < y or x == y and load8(s + DEPTH + a) <= load8(s + DEPTH + b)
}

fn sink(s, codes, k, count) {
  heap = s + HEAP
  v = load32(heap + 4 * k)
  j = 2 * k
  while j <= count {
    if j < count {
      if is_less(s, codes, load32(heap + 4 * j + 4), load32(heap + 4 * j)) {
        j += 1
      }
    }
    if is_less(s, codes, v, load32(heap + 4 * j)) {
      break
    }
    store32(heap + 4 * k, load32(heap + 4 * j))
    k = j
    j = 2 * j
  }
  store32(heap + 4 * k, v)
}

# Bits after the code of symbol n of a tree (0: literals and lengths, 1:
# distances, 2: lengths of codes), and its size in the fixed trees.
fn extra_of(kind, n) {
  if kind == 0 {
    if n < 257 {
      return 0
    }
    return length_extra(n - 257)
  }
  if kind == 1 {
    return distance_extra(n)
  }
  if n < 16 {
    return 0
  }
  if n == 18 {
    return 7
  }
  return n - 14
}

fn fixed_of(kind, n) {
  if kind == 0 {
    return load32(FIXED_SIZES + 4 * n)
  }
  if kind == 1 {
    return 5
  }
  return 0
}

# Makes the sizes and codes of a tree from the numbers of times, and returns
# the last symbol that has one.
fn build(s, kind, codes, sizes, symbols, longest) {
  heap = s + HEAP
  depth = s + DEPTH
  top = -1
  count = 0
  end = HEAP_SIZE
  for n in 0..<symbols {
    if load32(codes + 4 * n) != 0 {
      count += 1
      store32(heap + 4 * count, n)
      top = n
      store8(depth + n, 0)
    } else {
      store32(sizes + 4 * n, 0)
    }
  }
  own = load(s + OWN)
  fixed = load(s + FIXED)
  # There are always two codes, also when the block needs none.
  while count < 2 {
    node = 0
    if top < 2 {
      top += 1
      node = top
    }
    count += 1
    store32(heap + 4 * count, node)
    store32(codes + 4 * node, 1)
    store8(depth + node, 0)
    own -= 1
    fixed -= fixed_of(kind, node)
  }
  k = count / 2
  while k >= 1 {
    sink(s, codes, k, count)
    k -= 1
  }
  node = symbols
  while true {
    a = load32(heap + 4)
    store32(heap + 4, load32(heap + 4 * count))
    count -= 1
    sink(s, codes, 1, count)
    b = load32(heap + 4)
    end -= 2
    store32(heap + 4 * end + 4, a)
    store32(heap + 4 * end, b)
    store32(codes + 4 * node, load32(codes + 4 * a) + load32(codes + 4 * b))
    d = load8(depth + a)
    if load8(depth + b) > d {
      d = load8(depth + b)
    }
    store8(depth + node, d + 1)
    store32(sizes + 4 * a, node)
    store32(sizes + 4 * b, node)
    store32(heap + 4, node)
    node += 1
    sink(s, codes, 1, count)
    if count < 2 {
      break
    }
  }
  end -= 1
  store32(heap + 4 * end, load32(heap + 4))
  # The sizes, from the root down.
  mem_fill(PER_SIZE, 0, 64)
  store32(sizes + 4 * load32(heap + 4 * end), 0)
  over = 0
  h = end + 1
  while h < HEAP_SIZE {
    n = load32(heap + 4 * h)
    size = load32(sizes + 4 * load32(sizes + 4 * n)) + 1
    if size > longest {
      size = longest
      over += 1
    }
    store32(sizes + 4 * n, size)
    h += 1
    if n > top {
      continue
    }
    store32(PER_SIZE + 4 * size, load32(PER_SIZE + 4 * size) + 1)
    extra = extra_of(kind, n)
    times = load32(codes + 4 * n)
    own += times * (size + extra)
    if kind < 2 {
      fixed += times * (fixed_of(kind, n) + extra)
    }
  }
  if over > 0 {
    while over > 0 {
      size = longest - 1
      while load32(PER_SIZE + 4 * size) == 0 {
        size -= 1
      }
      store32(PER_SIZE + 4 * size, load32(PER_SIZE + 4 * size) - 1)
      store32(PER_SIZE + 4 * size + 4, load32(PER_SIZE + 4 * size + 4) + 2)
      store32(PER_SIZE + 4 * longest, load32(PER_SIZE + 4 * longest) - 1)
      over -= 2
    }
    size = longest
    while size > 0 {
      n = load32(PER_SIZE + 4 * size)
      while n != 0 {
        h -= 1
        m = load32(heap + 4 * h)
        if m <= top {
          if load32(sizes + 4 * m) != size {
            own += (size - load32(sizes + 4 * m)) * load32(codes + 4 * m)
            store32(sizes + 4 * m, size)
          }
          n -= 1
        }
      }
      size -= 1
    }
  }
  store(s + OWN, own)
  store(s + FIXED, fixed)
  make_codes(codes, sizes, top)
  return top
}

# The sizes of a tree as symbols: 16 repeats the last one 3 to 6 times, 17
# and 18 are zeros. They are counted, or written.
fn sizes_as_symbols(s, sizes, top, writes) {
  before = -1
  next = load32(sizes)
  count = 0
  most = 7
  least = 4
  if next == 0 {
    most = 138
    least = 3
  }
  for n in 0..<top + 1 {
    now = next
    next = -1
    if n < top {
      next = load32(sizes + 4 * n + 4)
    }
    count += 1
    if count < most and now == next {
      continue
    }
    if count < least {
      for i in 0..<count {
        one_size(s, now, 0, 0, writes)
      }
    } else if now != 0 {
      if now != before {
        one_size(s, now, 0, 0, writes)
        count -= 1
      }
      one_size(s, 16, count - 3, 2, writes)
    } else if count <= 10 {
      one_size(s, 17, count - 3, 3, writes)
    } else {
      one_size(s, 18, count - 11, 7, writes)
    }
    count = 0
    before = now
    if next == 0 {
      most = 138
      least = 3
    } else if now == next {
      most = 6
      least = 3
    } else {
      most = 7
      least = 4
    }
  }
}

fn one_size(s, symbol, more, n, writes) {
  at = s + B_CODES + 4 * symbol
  if writes == 0 {
    store32(at, load32(at) + 1)
    return 0
  }
  send(s, load32(at), load32(s + B_SIZES + 4 * symbol))
  if n > 0 {
    send(s, more, n)
  }
  return 0
}

fn begin_block(s) {
  mem_fill(s + L_CODES, 0, 1144)
  mem_fill(s + D_CODES, 0, 120)
  mem_fill(s + B_CODES, 0, 76)
  store32(s + L_CODES + 1024, 1)
  store(s + OWN, 0)
  store(s + FIXED, 0)
  store(s + SYMBOLS, 0)
}

fn send_symbols(s, l_codes, l_sizes, d_codes, fixed) {
  p = s + symbols_at(s)
  end = p + 4 * load(s + SYMBOLS)
  held = load(s + BITS)
  count = load(s + COUNT)
  out = OUT + OUT_SIZE
  while p < end {
    x = load32(p)
    p += 4
    far = shift_right(x, 8)
    c = bit_and(x, 255)
    extra = 0
    if far > 0 {
      k = load8(LENGTH_CODE + c)
      extra = length_extra(k)
      x = c - load32(LENGTH_BASE + 4 * k)
      c = k + 257
    }
    held = bit_or(held, shift_left(load32(l_codes + 4 * c), count))
    count += load32(l_sizes + 4 * c)
    if extra > 0 {
      held = bit_or(held, shift_left(x, count))
      count += extra
    }
    if count >= 32 {
      store32(out, held)
      out += 4
      held = shift_right_u(held, 32)
      count -= 32
    }
    if far > 0 {
      far -= 1
      if far < 256 {
        k = load8(DISTANCE_CODE + far)
      } else {
        k = load8(DISTANCE_CODE + 256 + shift_right(far, 7))
      }
      held = bit_or(held, shift_left(load32(d_codes + 4 * k), count))
      if fixed {
        count += 5
      } else {
        count += load32(s + D_SIZES + 4 * k)
      }
      extra = distance_extra(k)
      if extra > 0 {
        held = bit_or(held, shift_left(far - load32(DISTANCE_BASE + 4 * k), count))
        count += extra
      }
      if count >= 32 {
        store32(out, held)
        out += 4
        held = shift_right_u(held, 32)
        count -= 32
      }
    }
  }
  OUT_SIZE = out - OUT
  store(s + BITS, held)
  store(s + COUNT, count)
  send(s, load32(l_codes + 1024), load32(l_sizes + 1024))
}

# A block as it is: n bytes from p on.
fn stored_block(s, p, n, last) {
  need(n + 32)
  send(s, last, 3)
  flush_bits(s, true)
  put(n)
  put(shift_right(n, 8))
  put(bit_xor(n, 255))
  put(bit_xor(shift_right(n, 8), 255))
  mem_copy(OUT + OUT_SIZE, p, n)
  OUT_SIZE += n
}

# Ends the block before the byte at START.
fn end_block(s, last) {
  from = load(s + BLOCK)
  n = load(s + START) - from
  l_top = build(s, 0, s + L_CODES, s + L_SIZES, 286, 15)
  d_top = build(s, 1, s + D_CODES, s + D_SIZES, 30, 15)
  sizes_as_symbols(s, s + L_SIZES, l_top, 0)
  sizes_as_symbols(s, s + D_SIZES, d_top, 0)
  build(s, 2, s + B_CODES, s + B_SIZES, 19, 7)
  few = 18
  while few >= 3 {
    if load32(s + B_SIZES + 4 * load8(ORDER + few)) != 0 {
      break
    }
    few -= 1
  }
  own = shift_right(load(s + OWN) + 3 * (few + 1) + 14 + 10, 3)
  fixed = shift_right(load(s + FIXED) + 10, 3)
  if fixed <= own or load(s + STRATEGY) == 4 {
    own = fixed
  }
  need(own + 400)
  if n + 4 <= own and from >= 0 {
    stored_block(s, s + window_at(s) + from, n, last)
  } else if fixed == own {
    send(s, 2 + last, 3)
    send_symbols(s, FIXED_CODES, FIXED_SIZES, FIXED_FAR, true)
  } else {
    send(s, 4 + last, 3)
    send(s, l_top - 256, 5)
    send(s, d_top, 5)
    send(s, few - 3, 4)
    for i in 0..<few + 1 {
      send(s, load32(s + B_SIZES + 4 * load8(ORDER + i)), 3)
    }
    sizes_as_symbols(s, s + L_SIZES, l_top, 1)
    sizes_as_symbols(s, s + D_SIZES, d_top, 1)
    send_symbols(s, s + L_CODES, s + L_SIZES, s + D_CODES, false)
  }
  begin_block(s)
  flush_bits(s, last == 1)
  store(s + BLOCK, load(s + START))
}

# ---------------------------------------------------------------- the window

# The tables behind the fields: the place before each with the same three
# bytes, the last place for each hash, symbols of the block, and the window.
fn heads_at(s) {
  return TABLES + 2 * shift_left(1, load(s + WIDTH))
}

fn symbols_at(s) {
  return heads_at(s) + 2 * shift_left(1, load(s + HASH_BITS))
}

fn window_at(s) {
  return symbols_at(s) + 4 * (load(s + MOST) + 1)
}

# Takes more bytes into the window, whose upper half becomes the lower one
# when it is full.
fn fill(s) {
  width = shift_left(1, load(s + WIDTH))
  window = s + window_at(s)
  prev = s + TABLES
  heads = s + heads_at(s)
  mask = shift_left(1, load(s + HASH_BITS)) - 1
  turn = (load(s + HASH_BITS) + 2) / 3
  while true {
    start = load(s + START)
    ahead = load(s + AHEAD)
    more = 2 * width - ahead - start
    if start >= 2 * width - MIN_AHEAD {
      mem_copy(window, window + width, width)
      start -= width
      store(s + START, start)
      store(s + FOUND, load(s + FOUND) - width)
      store(s + BLOCK, load(s + BLOCK) - width)
      if load(s + INSERT) > start {
        store(s + INSERT, start)
      }
      move(heads, mask + 1, width)
      move(prev, width, width)
      more += width
    }
    if LEFT == 0 {
      break
    }
    if more > LEFT {
      more = LEFT
    }
    mem_copy(window + start + ahead, FROM, more)
    FROM += more
    LEFT -= more
    ahead += more
    store(s + AHEAD, ahead)
    insert = load(s + INSERT)
    if ahead + insert >= 3 {
      at = start - insert
      hash = bit_and(bit_xor(shift_left(load8(window + at), turn), load8(window + at + 1)), mask)
      while insert > 0 {
        hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + at + 2)), mask)
        store16(prev + 2 * bit_and(at, width - 1), load16(heads + 2 * hash))
        store16(heads + 2 * hash, at)
        at += 1
        insert -= 1
        if ahead + insert < 3 {
          break
        }
      }
      store(s + HASH, hash)
      store(s + INSERT, insert)
    }
    if ahead >= MIN_AHEAD or LEFT == 0 {
      break
    }
  }
}

fn move(p, n, width) {
  for i in 0..<n {
    x = load16(p + 2 * i) - width
    if x < 0 {
      x = 0
    }
    store16(p + 2 * i, x)
  }
}

var WHERE = 0

# How long the string at `start` is somewhere before: `at` is the last place
# with the same three bytes. Only a longer one than `best` counts; WHERE gets
# its place.
fn longest(window, prev, mask, at, start, ahead, best, chain, nice) {
  limit = start - (mask + 1 - MIN_AHEAD)
  if limit < 0 {
    limit = 0
  }
  if nice > ahead {
    nice = ahead
  }
  scan = window + start
  two = load16(scan + best - 1)
  first = load16(scan)
  while true {
    p = window + at
    if load16(p + best - 1) == two and load16(p) == first {
      n = 2
      while n < 258 and load(scan + n) == load(p + n) {
        n += 8
      }
      while n < 258 and load8(scan + n) == load8(p + n) {
        n += 1
      }
      if n > 258 {
        n = 258
      }
      if n > best {
        WHERE = at
        best = n
        if n >= nice {
          break
        }
        two = load16(scan + best - 1)
      }
    }
    at = load16(prev + 2 * bit_and(at, mask))
    chain -= 1
    if at <= limit or chain == 0 {
      break
    }
  }
  if best > ahead {
    return ahead
  }
  return best
}

# ---------------------------------------------------------------- packing

fn good_of(level) {
  if level < 5 {
    return 4
  }
  if level < 8 {
    return 8
  }
  return 32
}

fn lazy_of(level) {
  if level < 4 {
    return level + 3
  }
  if level == 4 {
    return 4
  }
  if level < 7 {
    return 16
  }
  if level == 7 {
    return 32
  }
  if level == 8 {
    return 128
  }
  return 258
}

fn nice_of(level) {
  if level < 4 {
    return shift_left(4, level)
  }
  if level == 4 {
    return 16
  }
  if level == 5 {
    return 32
  }
  if level < 8 {
    return 128
  }
  return 258
}

fn chain_of(level) {
  if level < 3 {
    return 4 * level
  }
  if level == 4 {
    return 16
  }
  if level < 6 {
    return 32
  }
  if level < 8 {
    return 128 * (level - 5)
  }
  if level == 8 {
    return 1024
  }
  return 4096
}

# Levels 4 to 9. Returns whether all bytes have been dealt with.
fn pack_well(s, flush) {
  level = load(s + LEVEL)
  good = good_of(level)
  lazy = lazy_of(level)
  nice = nice_of(level)
  most_chain = chain_of(level)
  filtered = load(s + STRATEGY) == 1
  width = shift_left(1, load(s + WIDTH))
  far = width - MIN_AHEAD
  window = s + window_at(s)
  prev = s + TABLES
  heads = s + heads_at(s)
  symbols = s + symbols_at(s)
  mask = shift_left(1, load(s + HASH_BITS)) - 1
  turn = (load(s + HASH_BITS) + 2) / 3
  most = load(s + MOST)
  start = load(s + START)
  ahead = load(s + AHEAD)
  hash = load(s + HASH)
  length = load(s + LENGTH)
  found = load(s + FOUND)
  waits = load(s + WAITS)
  count = load(s + SYMBOLS)
  while true {
    if ahead < MIN_AHEAD {
      store(s + START, start)
      store(s + AHEAD, ahead)
      store(s + HASH, hash)
      store(s + FOUND, found)
      fill(s)
      start = load(s + START)
      ahead = load(s + AHEAD)
      hash = load(s + HASH)
      found = load(s + FOUND)
      if ahead < MIN_AHEAD and flush == 0 {
        store(s + LENGTH, length)
        store(s + WAITS, waits)
        store(s + SYMBOLS, count)
        return false
      }
      if ahead == 0 {
        break
      }
    }
    at = 0
    if ahead >= 3 {
      hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + start + 2)), mask)
      at = load16(heads + 2 * hash)
      store16(prev + 2 * bit_and(start, width - 1), at)
      store16(heads + 2 * hash, start)
    }
    last_length = length
    last_found = found
    length = 2
    if at != 0 and last_length < lazy and start - at <= far {
      chain = most_chain
      if last_length >= good {
        chain = shift_right(chain, 2)
      }
      WHERE = found
      length = longest(window, prev, width - 1, at, start, ahead, last_length, chain, nice)
      found = WHERE
      if length <= 5 {
        if filtered or length == 3 and start - found > 4096 {
          length = 2
        }
      }
    }
    if last_length >= 3 and length <= last_length {
      top = start + ahead - 3
      far_back = start - 1 - last_found
      store32(symbols + 4 * count, shift_left(far_back, 8) + last_length - 3)
      count += 1
      note_length(s, last_length - 3, far_back - 1)
      ahead -= last_length - 1
      last_length -= 2
      while last_length != 0 {
        start += 1
        if start <= top {
          hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + start + 2)), mask)
          store16(prev + 2 * bit_and(start, width - 1), load16(heads + 2 * hash))
          store16(heads + 2 * hash, start)
        }
        last_length -= 1
      }
      waits = 0
      length = 2
      start += 1
      if count == most {
        store(s + START, start)
        store(s + SYMBOLS, count)
        end_block(s, 0)
        count = 0
      }
    } else if waits != 0 {
      c = load8(window + start - 1)
      store32(symbols + 4 * count, c)
      count += 1
      p = s + L_CODES + 4 * c
      store32(p, load32(p) + 1)
      if count == most {
        store(s + START, start)
        store(s + SYMBOLS, count)
        end_block(s, 0)
        count = 0
      }
      start += 1
      ahead -= 1
    } else {
      waits = 1
      start += 1
      ahead -= 1
    }
  }
  if waits != 0 {
    c = load8(window + start - 1)
    store32(symbols + 4 * count, c)
    count += 1
    p = s + L_CODES + 4 * c
    store32(p, load32(p) + 1)
    waits = 0
  }
  store(s + LENGTH, length)
  store(s + WAITS, 0)
  store(s + SYMBOLS, count)
  return true
}

fn note_length(s, length, far) {
  p = s + L_CODES + 1028 + 4 * load8(LENGTH_CODE + length)
  store32(p, load32(p) + 1)
  k = 0
  if far < 256 {
    k = load8(DISTANCE_CODE + far)
  } else {
    k = load8(DISTANCE_CODE + 256 + shift_right(far, 7))
  }
  p = s + D_CODES + 4 * k
  store32(p, load32(p) + 1)
}

# Levels 1 to 3: the first repetition is taken.
fn pack_fast(s, flush) {
  level = load(s + LEVEL)
  lazy = lazy_of(level)
  nice = nice_of(level)
  chain = chain_of(level)
  width = shift_left(1, load(s + WIDTH))
  window = s + window_at(s)
  prev = s + TABLES
  heads = s + heads_at(s)
  symbols = s + symbols_at(s)
  mask = shift_left(1, load(s + HASH_BITS)) - 1
  turn = (load(s + HASH_BITS) + 2) / 3
  while true {
    if load(s + AHEAD) < MIN_AHEAD {
      fill(s)
      if load(s + AHEAD) < MIN_AHEAD and flush == 0 {
        return false
      }
      if load(s + AHEAD) == 0 {
        break
      }
    }
    start = load(s + START)
    ahead = load(s + AHEAD)
    hash = load(s + HASH)
    at = 0
    if ahead >= 3 {
      hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + start + 2)), mask)
      at = load16(heads + 2 * hash)
      store16(prev + 2 * bit_and(start, width - 1), at)
      store16(heads + 2 * hash, start)
    }
    length = load(s + LENGTH)
    if at != 0 and start - at <= width - MIN_AHEAD {
      WHERE = load(s + FOUND)
      length = longest(window, prev, width - 1, at, start, ahead, 2, chain, nice)
      store(s + FOUND, WHERE)
    }
    count = load(s + SYMBOLS)
    if length >= 3 {
      far_back = start - load(s + FOUND)
      store32(symbols + 4 * count, shift_left(far_back, 8) + length - 3)
      note_length(s, length - 3, far_back - 1)
      ahead -= length
      if length <= lazy and ahead >= 3 {
        length -= 1
        while length != 0 {
          start += 1
          hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + start + 2)), mask)
          store16(prev + 2 * bit_and(start, width - 1), load16(heads + 2 * hash))
          store16(heads + 2 * hash, start)
          length -= 1
        }
        start += 1
      } else {
        start += length
        length = 0
        hash = bit_and(bit_xor(shift_left(load8(window + start), turn), load8(window + start + 1)), mask)
      }
    } else {
      c = load8(window + start)
      store32(symbols + 4 * count, c)
      p = s + L_CODES + 4 * c
      store32(p, load32(p) + 1)
      ahead -= 1
      start += 1
    }
    store(s + LENGTH, length)
    store(s + START, start)
    store(s + AHEAD, ahead)
    store(s + HASH, hash)
    store(s + SYMBOLS, count + 1)
    if count + 1 == load(s + MOST) {
      end_block(s, 0)
    }
  }
  return true
}

# Without repetitions (strategy 2), or only with those of the last byte (3).
fn pack_plain(s, flush) {
  window = s + window_at(s)
  symbols = s + symbols_at(s)
  runs = load(s + STRATEGY) == 3
  while true {
    if load(s + AHEAD) == 0 or runs and load(s + AHEAD) <= 258 {
      fill(s)
      ahead = load(s + AHEAD)
      if flush == 0 and (ahead == 0 or runs and ahead <= 258) {
        return false
      }
      if ahead == 0 {
        break
      }
    }
    start = load(s + START)
    ahead = load(s + AHEAD)
    count = load(s + SYMBOLS)
    c = load8(window + start)
    length = 0
    if runs and ahead >= 3 and start > 0 {
      before = load8(window + start - 1)
      while length < 258 and length < ahead and load8(window + start + length) == before {
        length += 1
      }
    }
    if length >= 3 {
      store32(symbols + 4 * count, 256 + length - 3)
      note_length(s, length - 3, 0)
    } else {
      length = 1
      store32(symbols + 4 * count, c)
      p = s + L_CODES + 4 * c
      store32(p, load32(p) + 1)
    }
    store(s + START, start + length)
    store(s + AHEAD, ahead - length)
    store(s + LENGTH, 0)
    store(s + SYMBOLS, count + 1)
    if count + 1 == load(s + MOST) {
      end_block(s, 0)
    }
  }
  return true
}

# Level 0: the bytes as they are.
fn pack_nothing(s, last) {
  while LEFT > 0 or last == 1 {
    n = LEFT
    if n > 65535 {
      n = 65535
    }
    ends = 0
    if last == 1 and n == LEFT {
      ends = 1
    }
    stored_block(s, FROM, n, ends)
    FROM += n
    LEFT -= n
    if ends == 1 {
      break
    }
  }
}

fn write_head(s) {
  need(32)
  level = load(s + LEVEL)
  if load(s + WRAP) == 2 {
    put(31)
    put(139)
    put(8)
    for i in 0..<5 {
      put(0)
    }
    if level == 9 {
      put(2)
    } else if load(s + STRATEGY) >= 2 or level < 2 {
      put(4)
    } else {
      put(0)
    }
    put(3)
  } else if load(s + WRAP) == 1 {
    how = 3
    if load(s + STRATEGY) >= 2 or level < 2 {
      how = 0
    } else if level < 6 {
      how = 1
    } else if level == 6 {
      how = 2
    }
    head = (8 + 16 * (load(s + WIDTH) - 8)) * 256 + 64 * how
    if load(s + HAS_DICTIONARY) != 0 {
      head += 32
    }
    head += 31 - head mod 31
    put(shift_right(head, 8))
    put(head)
    if load(s + HAS_DICTIONARY) != 0 {
      put_turned(load(s + CHECK))
      store(s + CHECK, 1)
    }
  }
}

fn put_turned(x) {
  put(shift_right(x, 24))
  put(shift_right(x, 16))
  put(shift_right(x, 8))
  put(x)
}

fn put_32(x) {
  put(x)
  put(shift_right(x, 8))
  put(shift_right(x, 16))
  put(shift_right(x, 24))
}

# ---------------------------------------------------------------- the module

# What waits between two calls. wbits as for zlib: below 0 without anything
# around the blocks, above 15 for gzip.
fn new(level, wbits, memory, strategy, dictionary) {
  digests.prepare()
  prepare()
  level = core.untag(level)
  if level < 0 {
    level = 6
  }
  wbits = core.untag(wbits)
  memory = core.untag(memory)
  wrap = 1
  if wbits < 0 {
    wrap = 0
    wbits = 0 - wbits
  } else if wbits > 15 {
    wrap = 2
    wbits -= 16
  }
  if wbits == 8 {
    wbits = 9
  }
  width = shift_left(1, wbits)
  hashes_there = shift_left(1, memory + 7)
  most = shift_left(1, memory + 6)
  size = TABLES + 2 * width + 2 * hashes_there + 4 * most + 2 * width + 272
  b = bytes.new(kinds.BYTES, size)
  s = load(b + 16)
  mem_fill(s, 0, size)
  store(s + LEVEL, level)
  store(s + WRAP, wrap)
  store(s + WIDTH, wbits)
  store(s + HASH_BITS, memory + 7)
  store(s + MOST, most - 1)
  store(s + STRATEGY, core.untag(strategy))
  store(s + LENGTH, 2)
  store(s + LAST_LENGTH, 2)
  if wrap == 1 {
    store(s + CHECK, 1)
  }
  begin_block(s)
  if dictionary != kinds.NONE {
    d = bytes.want(dictionary)
    p = load(d + 16)
    n = load32(d + 4)
    if wrap == 1 {
      store(s + CHECK, hashes.adler_of(p, n, 1))
      store(s + HAS_DICTIONARY, 1)
    }
    if n > width {
      p += n - width
      n = width
    }
    take_dictionary(s, p, n, width)
  }
  return b
}

fn take_dictionary(s, p, n, width) {
  window = s + window_at(s)
  prev = s + TABLES
  heads = s + heads_at(s)
  mask = shift_left(1, load(s + HASH_BITS)) - 1
  turn = (load(s + HASH_BITS) + 2) / 3
  FROM = p
  LEFT = n
  fill(s)
  while load(s + AHEAD) >= 3 {
    at = load(s + START)
    hash = load(s + HASH)
    for i in 0..<load(s + AHEAD) - 2 {
      hash = bit_and(bit_xor(shift_left(hash, turn), load8(window + at + 2)), mask)
      store16(prev + 2 * bit_and(at, width - 1), load16(heads + 2 * hash))
      store16(heads + 2 * hash, at)
      at += 1
    }
    store(s + HASH, hash)
    store(s + START, at)
    store(s + AHEAD, 2)
    fill(s)
  }
  ahead = load(s + AHEAD)
  store(s + START, load(s + START) + ahead)
  store(s + BLOCK, load(s + START))
  store(s + INSERT, ahead)
  store(s + AHEAD, 0)
}

fn copy(state) {
  n = load32(state + 4)
  b = bytes.new(kinds.BYTES, n)
  mem_copy(load(b + 16), load(state + 16), n)
  return b
}

# Packs more bytes and returns what can be given out. flush: 0 none, 2 all
# that has come so far, 3 the same and nothing after it needs what was before,
# 4 the end.
fn pack(state, data, flush) {
  prepare()
  s = load(state + 16)
  d = bytes.want(data)
  n = load32(d + 4)
  FROM = load(d + 16)
  LEFT = n
  flush = core.untag(flush)
  OUT_ROOM = 256 + shift_right(n, 2)
  OUT = core.alloc_plain(OUT_ROOM)
  OUT_SIZE = 0
  if load(s + WRAP) == 1 and load(s + STATUS) == 0 {
    write_head(s)
  } else if load(s + STATUS) == 0 {
    write_head(s)
  }
  store(s + STATUS, 1)
  if load(s + WRAP) == 1 {
    store(s + CHECK, hashes.adler_of(FROM, n, load(s + CHECK)))
  } else if load(s + WRAP) == 2 {
    store(s + CHECK, hashes.crc_of(FROM, n, load(s + CHECK)))
  }
  store(s + TOTAL, load(s + TOTAL) + n)
  last = 0
  if flush == 4 {
    last = 1
  }
  level = load(s + LEVEL)
  strategy = load(s + STRATEGY)
  done = false
  if level == 0 {
    pack_nothing(s, last)
    done = flush != 0
  } else {
    if strategy == 2 or strategy == 3 {
      done = pack_plain(s, flush)
      store(s + INSERT, 0)
    } else if level < 4 {
      done = pack_fast(s, flush)
    } else {
      done = pack_well(s, flush)
    }
    if done {
      if strategy != 2 and strategy != 3 {
        insert = load(s + START)
        if insert > 2 {
          insert = 2
        }
        store(s + INSERT, insert)
      }
      if last == 1 or load(s + SYMBOLS) > 0 {
        end_block(s, last)
      }
    }
  }
  if done and last == 0 {
    if flush == 1 {
      need(32)
      send(s, 2, 3)
      send(s, 0, 7)
      flush_bits(s, false)
    } else {
      stored_block(s, 0, 0, 0)
      if flush == 3 {
        mem_fill(s + heads_at(s), 0, 2 * shift_left(1, load(s + HASH_BITS)))
        if load(s + AHEAD) == 0 {
          store(s + START, 0)
          store(s + BLOCK, 0)
          store(s + INSERT, 0)
        }
      }
    }
  }
  if last == 1 {
    need(16)
    if load(s + WRAP) == 1 {
      put_turned(load(s + CHECK))
    } else if load(s + WRAP) == 2 {
      put_32(load(s + CHECK))
      put_32(load(s + TOTAL))
    }
    store(s + STATUS, 2)
  }
  b = bytes.new(kinds.BYTES, OUT_SIZE)
  mem_copy(load(b + 16), OUT, OUT_SIZE)
  OUT = 0
  return b
}
