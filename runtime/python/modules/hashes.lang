# raw
# Digests for hashlib, zlib and binascii (the hidden module _digests): MD5,
# SHA-1, SHA-2, SHA-3 and BLAKE2, and the checksums CRC-32 and Adler-32. What
# they do is written in RFC 1321, FIPS 180-4, FIPS 202 and RFC 7693.
#
# What has been read so far is a bytes object with
#   +0   which digest, +8 how many bytes, +16 how many of them wait in the
#        block at +224
#   +24  numbers of the state: 25 of 64 bits
#   +224 a block that is not full yet: 168 bytes

import "../../core"
import "../../math"
import "../bytes"
import "../errors"
import "../kinds"
import "../texts"
import "../types"
import "digests"

let ROOM = 392

let MD5 = 1
let SHA1 = 2
let SHA224 = 3
let SHA256 = 4
let SHA384 = 5
let SHA512 = 6
# SHA-3 with 224, 256, 384 and 512 bits, SHAKE with 128 and 256.
let SHA3 = 7
let SHAKE = 8
let BLAKE2B = 9
let BLAKE2S = 10

let LOW = 4294967295

# Numbers from the sine, for MD5.
var SINES = 0
# For SHA-3: where each number goes, and how far it is turned.
var MOVES = 0
# Words of a block, and a digest before it is given out.
var W = 0
var RESULT = 0
# For BLAKE2: in which order each round takes the words.
var ORDERS = 0
var CRC = 0

fn turn_left(x, n) {
  return bit_and(bit_or(shift_left(x, n), shift_right_u(x, 32 - n)), LOW)
}

fn turn_right(x, n) {
  return bit_and(bit_or(shift_right_u(x, n), shift_left(x, 32 - n)), LOW)
}

fn load_32(p) {
  return load8(p) * 16777216 + load8(p + 1) * 65536 + load8(p + 2) * 256 + load8(p + 3)
}

fn store_32(p, x) {
  store8(p, bit_and(shift_right_u(x, 24), 255))
  store8(p + 1, bit_and(shift_right_u(x, 16), 255))
  store8(p + 2, bit_and(shift_right_u(x, 8), 255))
  store8(p + 3, bit_and(x, 255))
}

fn prepare() {
  digests.prepare()
  if W == 0 {
    W = core.alloc(1280)
    RESULT = core.alloc(64)
    MOVES = core.alloc(384)
    x = 1
    y = 0
    for i in 0..<24 {
      z = (2 * x + 3 * y) mod 5
      x = y
      y = z
      store(MOVES + 16 * i, 8 * x + 40 * y)
      store(MOVES + 16 * i + 8, 64 - bit_and((i + 1) * (i + 2) / 2, 63))
    }
    SINES = core.alloc(512)
    for i in 0..<64 {
      v = as_float(math.sin(bits(to_float(i + 1))))
      if v < 0.0 {
        v = 0.0 - v
      }
      store(SINES + 8 * i, truncate(v * 4294967296.0))
    }
  }
}

# ---------------------------------------------------------------- blocks

fn md5_block(h, p) {
  a = load(h)
  b = load(h + 8)
  c = load(h + 16)
  d = load(h + 24)
  for i in 0..<64 {
    f = 0
    g = 0
    s = 0
    k = bit_and(i, 3)
    if i < 16 {
      f = bit_or(bit_and(b, c), bit_and(bit_xor(b, LOW), d))
      g = i
      s = 7 + 5 * k
    } else if i < 32 {
      f = bit_or(bit_and(d, b), bit_and(bit_xor(d, LOW), c))
      g = bit_and(5 * i + 1, 15)
      s = 5 + 4 * k + k * (k - 1) / 2
    } else if i < 48 {
      f = bit_xor(bit_xor(b, c), d)
      g = bit_and(3 * i + 5, 15)
      s = 4 + 7 * k
      if k > 1 {
        s = 2 + 7 * k
      }
    } else {
      f = bit_xor(c, bit_or(b, bit_xor(d, LOW)))
      g = bit_and(7 * i, 15)
      s = 6 + 4 * k + k * (k - 1) / 2
    }
    f = bit_and(f + a + load(SINES + 8 * i) + load32(p + 4 * g), LOW)
    a = d
    d = c
    c = b
    b = bit_and(b + turn_left(f, s), LOW)
  }
  store(h, bit_and(load(h) + a, LOW))
  store(h + 8, bit_and(load(h + 8) + b, LOW))
  store(h + 16, bit_and(load(h + 16) + c, LOW))
  store(h + 24, bit_and(load(h + 24) + d, LOW))
}

fn sha1_block(h, p) {
  for i in 0..<16 {
    store(W + 8 * i, load_32(p + 4 * i))
  }
  for i in 16..<80 {
    x = bit_xor(load(W + 8 * i - 24), load(W + 8 * i - 64))
    x = bit_xor(x, bit_xor(load(W + 8 * i - 112), load(W + 8 * i - 128)))
    store(W + 8 * i, turn_left(x, 1))
  }
  a = load(h)
  b = load(h + 8)
  c = load(h + 16)
  d = load(h + 24)
  e = load(h + 32)
  for i in 0..<80 {
    f = 0
    if i < 20 {
      f = bit_or(bit_and(b, c), bit_and(bit_xor(b, LOW), d)) + 1518500249
    } else if i < 40 {
      f = bit_xor(bit_xor(b, c), d) + 1859775393
    } else if i < 60 {
      f = bit_or(bit_or(bit_and(b, c), bit_and(b, d)), bit_and(c, d)) + 2400959708
    } else {
      f = bit_xor(bit_xor(b, c), d) + 3395469782
    }
    f = bit_and(turn_left(a, 5) + f + e + load(W + 8 * i), LOW)
    e = d
    d = c
    c = turn_left(b, 30)
    b = a
    a = f
  }
  store(h, bit_and(load(h) + a, LOW))
  store(h + 8, bit_and(load(h + 8) + b, LOW))
  store(h + 16, bit_and(load(h + 16) + c, LOW))
  store(h + 24, bit_and(load(h + 24) + d, LOW))
  store(h + 32, bit_and(load(h + 32) + e, LOW))
}

fn sha256_block(h, p) {
  for i in 0..<16 {
    store(W + 8 * i, load_32(p + 4 * i))
  }
  for i in 16..<64 {
    x = load(W + 8 * i - 120)
    y = load(W + 8 * i - 16)
    s = bit_xor(bit_xor(turn_right(x, 7), turn_right(x, 18)), shift_right_u(x, 3))
    t = bit_xor(bit_xor(turn_right(y, 17), turn_right(y, 19)), shift_right_u(y, 10))
    store(W + 8 * i, bit_and(load(W + 8 * i - 128) + s + load(W + 8 * i - 56) + t, LOW))
  }
  a = load(h)
  b = load(h + 8)
  c = load(h + 16)
  d = load(h + 24)
  e = load(h + 32)
  f = load(h + 40)
  g = load(h + 48)
  z = load(h + 56)
  for i in 0..<64 {
    s = bit_xor(bit_xor(turn_right(e, 6), turn_right(e, 11)), turn_right(e, 25))
    # The numbers are the upper halves of those of SHA-512.
    one = z + s + bit_xor(bit_and(e, f), bit_and(bit_xor(e, LOW), g))
    one += shift_right_u(load(digests.CUBES + 8 * i), 32) + load(W + 8 * i)
    s = bit_xor(bit_xor(turn_right(a, 2), turn_right(a, 13)), turn_right(a, 22))
    two = s + bit_xor(bit_xor(bit_and(a, b), bit_and(a, c)), bit_and(b, c))
    z = g
    g = f
    f = e
    e = bit_and(d + one, LOW)
    d = c
    c = b
    b = a
    a = bit_and(one + two, LOW)
  }
  store(h, bit_and(load(h) + a, LOW))
  store(h + 8, bit_and(load(h + 8) + b, LOW))
  store(h + 16, bit_and(load(h + 16) + c, LOW))
  store(h + 24, bit_and(load(h + 24) + d, LOW))
  store(h + 32, bit_and(load(h + 32) + e, LOW))
  store(h + 40, bit_and(load(h + 40) + f, LOW))
  store(h + 48, bit_and(load(h + 48) + g, LOW))
  store(h + 56, bit_and(load(h + 56) + z, LOW))
}

# The permutation of SHA-3: 25 numbers at a, the one in column x and row y at
# x + 5 * y.
fn keccak(a) {
  c = W
  # Bits of the numbers that make the rounds different come from a register.
  r = 1
  for round in 0..<24 {
    c0 = bit_xor(bit_xor(load(a), load(a + 40)), bit_xor(bit_xor(load(a + 80), load(a + 120)), load(a + 160)))
    c1 = bit_xor(bit_xor(load(a + 8), load(a + 48)), bit_xor(bit_xor(load(a + 88), load(a + 128)), load(a + 168)))
    c2 = bit_xor(bit_xor(load(a + 16), load(a + 56)), bit_xor(bit_xor(load(a + 96), load(a + 136)), load(a + 176)))
    c3 = bit_xor(bit_xor(load(a + 24), load(a + 64)), bit_xor(bit_xor(load(a + 104), load(a + 144)), load(a + 184)))
    c4 = bit_xor(bit_xor(load(a + 32), load(a + 72)), bit_xor(bit_xor(load(a + 112), load(a + 152)), load(a + 192)))
    d0 = bit_xor(c4, rotate_right(c1, 63))
    d1 = bit_xor(c0, rotate_right(c2, 63))
    d2 = bit_xor(c1, rotate_right(c3, 63))
    d3 = bit_xor(c2, rotate_right(c4, 63))
    d4 = bit_xor(c3, rotate_right(c0, 63))
    q = a
    while q < a + 200 {
      store(q, bit_xor(load(q), d0))
      store(q + 8, bit_xor(load(q + 8), d1))
      store(q + 16, bit_xor(load(q + 16), d2))
      store(q + 24, bit_xor(load(q + 24), d3))
      store(q + 32, bit_xor(load(q + 32), d4))
      q += 40
    }
    # Turned, and moved to other places.
    v = load(a + 8)
    m = MOVES
    while m < MOVES + 384 {
      q = a + load(m)
      other = load(q)
      store(q, rotate_right(v, load(m + 8)))
      v = other
      m += 16
    }
    q = a
    while q < a + 200 {
      c0 = load(q)
      c1 = load(q + 8)
      c2 = load(q + 16)
      c3 = load(q + 24)
      c4 = load(q + 32)
      store(q, bit_xor(c0, bit_and(bit_xor(c1, -1), c2)))
      store(q + 8, bit_xor(c1, bit_and(bit_xor(c2, -1), c3)))
      store(q + 16, bit_xor(c2, bit_and(bit_xor(c3, -1), c4)))
      store(q + 24, bit_xor(c3, bit_and(bit_xor(c4, -1), c0)))
      store(q + 32, bit_xor(c4, bit_and(bit_xor(c0, -1), c1)))
      q += 40
    }
    v = load(a)
    for j in 0..<7 {
      if bit_and(r, 1) == 1 {
        v = bit_xor(v, shift_left(1, shift_left(1, j) - 1))
      }
      r = 2 * r
      if r > 255 {
        r = bit_xor(r, 369)
      }
    }
    store(a, v)
  }
}

# In which order the rounds of BLAKE2 take the 16 words.
fn orders() {
  if ORDERS == 0 {
    ORDERS = core.alloc(160)
    t = "0123456789ABCDEFEA489FD61C02B753B8C052FDAE3671947931DCBE265A40F8905724AFE1BC683D2C6A0B834D75FE19C51FED4A0763928BDB7EC13950F4862A6FE9B308C2D714A5A2847615FB9E3CD0"
    for i in 0..<160 {
      c = texts.at(t, i)
      if c > 57 {
        c -= 7
      }
      store8(ORDERS + i, c - 48)
    }
  }
}

# One block of BLAKE2 with words of `bits_of` bits; `count` bytes were read,
# and `last` says whether this is the end.
fn blake_block(h, p, count, last, wide) {
  orders()
  v = W + 128
  for i in 0..<8 {
    store(v + 8 * i, load(h + 8 * i))
    x = digests.root_bits(i)
    if not wide {
      x = shift_right_u(x, 32)
    }
    store(v + 64 + 8 * i, x)
  }
  rounds = 12
  if wide {
    store(v + 96, bit_xor(load(v + 96), count))
    if last {
      store(v + 112, bit_xor(load(v + 112), -1))
    }
    for i in 0..<16 {
      store(W + 8 * i, load(p + 8 * i))
    }
  } else {
    rounds = 10
    store(v + 96, bit_xor(load(v + 96), bit_and(count, LOW)))
    store(v + 104, bit_xor(load(v + 104), shift_right_u(count, 32)))
    if last {
      store(v + 112, bit_xor(load(v + 112), LOW))
    }
    for i in 0..<16 {
      store(W + 8 * i, load32(p + 4 * i))
    }
  }
  for i in 0..<rounds {
    s = ORDERS + 16 * (i mod 10)
    for j in 0..<8 {
      a = j mod 4
      b = 4 + a
      c = 8 + a
      d = 12 + a
      if j > 3 {
        b = 4 + (a + 1) mod 4
        c = 8 + (a + 2) mod 4
        d = 12 + (a + 3) mod 4
      }
      blake_mix(v + 8 * a, v + 8 * b, v + 8 * c, v + 8 * d, load(W + 8 * load8(s + 2 * j)), load(W + 8 * load8(s + 2 * j + 1)), wide)
    }
  }
  for i in 0..<8 {
    store(h + 8 * i, bit_xor(load(h + 8 * i), bit_xor(load(v + 8 * i), load(v + 64 + 8 * i))))
  }
}

fn blake_mix(a, b, c, d, x, y, wide) {
  if wide {
    store(a, load(a) + load(b) + x)
    store(d, rotate_right(bit_xor(load(d), load(a)), 32))
    store(c, load(c) + load(d))
    store(b, rotate_right(bit_xor(load(b), load(c)), 24))
    store(a, load(a) + load(b) + y)
    store(d, rotate_right(bit_xor(load(d), load(a)), 16))
    store(c, load(c) + load(d))
    store(b, rotate_right(bit_xor(load(b), load(c)), 63))
    return 0
  }
  store(a, bit_and(load(a) + load(b) + x, LOW))
  store(d, turn_right(bit_xor(load(d), load(a)), 16))
  store(c, bit_and(load(c) + load(d), LOW))
  store(b, turn_right(bit_xor(load(b), load(c)), 12))
  store(a, bit_and(load(a) + load(b) + y, LOW))
  store(d, turn_right(bit_xor(load(d), load(a)), 8))
  store(c, bit_and(load(c) + load(d), LOW))
  store(b, turn_right(bit_xor(load(b), load(c)), 7))
}

# ---------------------------------------------------------------- what hashlib calls

# How many bytes a block has: which digest, and the size of its result.
fn block_size(k, size) {
  if k == SHA3 {
    return 200 - 2 * size
  }
  if k == SHAKE {
    return 200 - 2 * size
  }
  if k == SHA384 or k == SHA512 or k == BLAKE2B {
    return 128
  }
  return 64
}

# A new state. For BLAKE2 the parameters are 64 (or 32) bytes, else None.
fn new(which, size, parameters) {
  prepare()
  k = core.untag(which)
  n = core.untag(size)
  b = bytes.new(kinds.BYTES, ROOM)
  s = load(b + 16)
  mem_fill(s, 0, ROOM)
  store(s, k)
  # The size of the result stands beside the count of what waits.
  store32(s + 16, 0)
  store32(s + 20, n)
  h = s + 24
  if k == MD5 or k == SHA1 {
    store(h, 1732584193)
    store(h + 8, 4023233417)
    store(h + 16, 2562383102)
    store(h + 24, 271733878)
    store(h + 32, 3285377520)
  }
  if k >= SHA224 and k <= SHA512 {
    for i in 0..<8 {
      x = 0
      if k == SHA256 or k == SHA512 {
        x = digests.root_bits(i)
      } else {
        x = digests.root_bits(i + 8)
      }
      if k == SHA256 {
        x = shift_right_u(x, 32)
      }
      if k == SHA224 {
        x = bit_and(x, LOW)
      }
      store(h + 8 * i, x)
    }
  }
  if k == BLAKE2B or k == BLAKE2S {
    p = load(parameters + 16)
    for i in 0..<8 {
      if k == BLAKE2B {
        store(h + 8 * i, bit_xor(digests.root_bits(i), load(p + 8 * i)))
      } else {
        store(h + 8 * i, bit_xor(shift_right_u(digests.root_bits(i), 32), load32(p + 4 * i)))
      }
    }
  }
  return b
}

fn one_block(s, p) {
  k = load(s)
  h = s + 24
  if k == MD5 {
    md5_block(h, p)
  } else if k == SHA1 {
    sha1_block(h, p)
  } else if k == SHA224 or k == SHA256 {
    sha256_block(h, p)
  } else if k == SHA384 or k == SHA512 {
    digests.sha512_block(h, p, W)
  } else if k == SHA3 or k == SHAKE {
    n = block_size(k, load32(s + 20))
    for i in 0..<n / 8 {
      store(h + 8 * i, bit_xor(load(h + 8 * i), load(p + 8 * i)))
    }
    keccak(h)
  } else {
    blake_block(h, p, load(s + 8), false, k == BLAKE2B)
  }
}

# Reads n bytes more.
fn feed(s, p, n) {
  k = load(s)
  size = block_size(k, load32(s + 20))
  # The last block of BLAKE2 is different: it always waits for more.
  spare = 0
  if k == BLAKE2B or k == BLAKE2S {
    spare = 1
  }
  have = load32(s + 16)
  if have > 0 {
    if have == size and n > 0 {
      one_block(s, s + 224)
      have = 0
    }
    take = size - have
    if take > n {
      take = n
    }
    mem_copy(s + 224 + have, p, take)
    have += take
    p += take
    n -= take
    store(s + 8, load(s + 8) + take)
    if have == size and n >= spare {
      one_block(s, s + 224)
      have = 0
    }
    store32(s + 16, have)
  }
  while n >= size + spare {
    store(s + 8, load(s + 8) + size)
    one_block(s, p)
    p += size
    n -= size
  }
  if n > 0 {
    mem_copy(s + 224, p, n)
    store32(s + 16, n)
    store(s + 8, load(s + 8) + n)
  }
}

# Writes n bytes of the digest to q; nothing more can be read then.
fn finish(s, q, n) {
  k = load(s)
  block = block_size(k, load32(s + 20))
  have = load32(s + 16)
  count = load(s + 8)
  h = s + 24
  w = s + 224
  if k == SHA3 or k == SHAKE {
    mem_fill(w + have, 0, block - have)
    if k == SHA3 {
      store8(w + have, 6)
    } else {
      store8(w + have, 31)
    }
    store8(w + block - 1, bit_or(load8(w + block - 1), 128))
    one_block(s, w)
    at = 0
    while true {
      take = n - at
      if take > block {
        take = block
      }
      mem_copy(q + at, h, take)
      at += take
      if at >= n {
        break
      }
      keccak(h)
    }
    return 0
  }
  if k == BLAKE2B or k == BLAKE2S {
    mem_fill(w + have, 0, block - have)
    blake_block(h, w, count, true, k == BLAKE2B)
    for i in 0..<8 {
      if k == BLAKE2B {
        store(RESULT + 8 * i, load(h + 8 * i))
      } else {
        store32(RESULT + 4 * i, load(h + 8 * i))
      }
    }
    mem_copy(q, RESULT, n)
    return 0
  }
  store8(w + have, 128)
  have += 1
  tail = 8
  if block == 128 {
    tail = 16
  }
  if have > block - tail {
    mem_fill(w + have, 0, block - have)
    one_block(s, w)
    have = 0
  }
  mem_fill(w + have, 0, block - have)
  if k == MD5 {
    store(w + 56, 8 * count)
  } else {
    digests.store_64(w + block - 8, 8 * count)
  }
  one_block(s, w)
  for i in 0..<8 {
    if k == MD5 {
      store32(RESULT + 4 * i, load(h + 8 * i))
    } else if block == 128 {
      digests.store_64(RESULT + 8 * i, load(h + 8 * i))
    } else {
      store_32(RESULT + 4 * i, load(h + 8 * i))
    }
  }
  mem_copy(q, RESULT, n)
}

fn data_of(v) {
  b = bytes.as_bytes(v)
  if b == kinds.MISSING {
    if texts.is_text(types.inside(v)) {
      errors.type_error("Strings must be encoded before hashing")
    }
    errors.type_error("object supporting the buffer API required")
  }
  return b
}

fn more(state, data) {
  b = data_of(data)
  prepare()
  feed(load(state + 16), load(b + 16), load32(b + 4))
  return kinds.NONE
}

fn copy(state) {
  b = bytes.new(kinds.BYTES, ROOM)
  mem_copy(load(b + 16), load(state + 16), ROOM)
  return b
}

# The digest of what was read: `size` bytes.
fn end(state, size) {
  prepare()
  n = core.untag(size)
  out = bytes.new(kinds.BYTES, n)
  finish(load(copy(state) + 16), load(out + 16), n)
  return out
}

# A key made from a password (PBKDF2 with HMAC, RFC 8018). `state` is a new
# state of the digest, `size` and `block` how large its results and blocks
# are.
fn stretch(state, size, block, password, salt, rounds, length) {
  prepare()
  n = core.untag(size)
  wide = core.untag(block)
  many = core.untag(length)
  key = bytes.want(password)
  salted = bytes.want(salt)
  first = load(state + 16)
  room = core.alloc_plain(4 * ROOM + 400)
  inner = room
  outer = room + ROOM
  s = room + 2 * ROOM
  pad = room + 3 * ROOM
  u = pad + 200
  t = u + 64
  mem_fill(pad, 0, wide)
  if load32(key + 4) > wide {
    mem_copy(s, first, ROOM)
    feed(s, load(key + 16), load32(key + 4))
    finish(s, pad, n)
  } else {
    mem_copy(pad, load(key + 16), load32(key + 4))
  }
  for i in 0..<wide {
    store8(pad + i, bit_xor(load8(pad + i), 54))
  }
  mem_copy(inner, first, ROOM)
  feed(inner, pad, wide)
  for i in 0..<wide {
    store8(pad + i, bit_xor(load8(pad + i), 106))
  }
  mem_copy(outer, first, ROOM)
  feed(outer, pad, wide)
  out = bytes.new(kinds.BYTES, many)
  at = 0
  part = 1
  count = core.untag(rounds)
  while at < many {
    mem_copy(s, inner, ROOM)
    feed(s, load(salted + 16), load32(salted + 4))
    store_32(u, part)
    feed(s, u, 4)
    finish(s, u, n)
    mem_copy(s, outer, ROOM)
    feed(s, u, n)
    finish(s, u, n)
    mem_copy(t, u, n)
    for i in 1..<count {
      mem_copy(s, inner, ROOM)
      feed(s, u, n)
      finish(s, u, n)
      mem_copy(s, outer, ROOM)
      feed(s, u, n)
      finish(s, u, n)
      for j in 0..<n {
        store8(t + j, bit_xor(load8(t + j), load8(u + j)))
      }
    }
    take = many - at
    if take > n {
      take = n
    }
    mem_copy(load(out + 16) + at, t, take)
    at += take
    part += 1
  }
  return out
}

# ---------------------------------------------------------------- base64

# The bytes as letters, digits, + and /, four for three.
fn to_64(data) {
  b = bytes.want(data)
  p = load(b + 16)
  n = load32(b + 4)
  out = bytes.new(kinds.BYTES, (n + 2) / 3 * 4)
  q = load(out + 16)
  i = 0
  while i < n {
    x = load8(p + i) * 65536
    if i + 1 < n {
      x += load8(p + i + 1) * 256
    }
    if i + 2 < n {
      x += load8(p + i + 2)
    }
    store8(q, sign_64(shift_right(x, 18)))
    store8(q + 1, sign_64(bit_and(shift_right(x, 12), 63)))
    store8(q + 2, sign_64(bit_and(shift_right(x, 6), 63)))
    store8(q + 3, sign_64(bit_and(x, 63)))
    if i + 1 >= n {
      store8(q + 2, 61)
    }
    if i + 2 >= n {
      store8(q + 3, 61)
    }
    q += 4
    i += 3
  }
  return out
}

fn sign_64(x) {
  if x < 26 {
    return 65 + x
  }
  if x < 52 {
    return 71 + x
  }
  if x < 62 {
    return x - 4
  }
  if x == 62 {
    return 43
  }
  return 47
}

fn value_64(c) {
  if c >= 97 and c <= 122 {
    return c - 71
  }
  if c >= 65 and c <= 90 {
    return c - 65
  }
  if c >= 48 and c <= 57 {
    return c + 4
  }
  if c == 43 {
    return 62
  }
  if c == 47 {
    return 63
  }
  return -1
}

# The way back. When something is wrong, the number of the mistake: 1 the
# start is =, 2 too many =, 3 more after the =, 4 other signs, 5 = between
# letters, 6 the end is missing, or -n: n signs, which cannot be.
fn from_64(data, strict) {
  b = bytes.want(data)
  p = load(b + 16)
  n = load32(b + 4)
  strict = strict == kinds.TRUE
  if strict and n > 0 {
    if load8(p) == 61 {
      return core.small(1)
    }
  }
  out = bytes.new(kinds.BYTES, (n + 3) / 4 * 3)
  start = load(out + 16)
  q = start
  # How many of four signs there are, and how many = after them. A = that
  # is not at the end means nothing.
  have = 0
  pads = 0
  x = 0
  for i in 0..<n {
    c = load8(p + i)
    if c == 61 {
      pads += 1
      if strict {
        if have == 1 {
          break
        }
        if have == 0 or have + pads > 4 {
          return core.small(2)
        }
      }
      continue
    }
    v = value_64(c)
    if v < 0 {
      if strict {
        return core.small(4)
      }
      continue
    }
    if strict and pads > 0 {
      if have + pads == 4 {
        return core.small(3)
      }
      return core.small(5)
    }
    pads = 0
    x = 64 * x + v
    have += 1
    if have == 2 {
      store8(q, bit_and(shift_right(x, 4), 255))
      q += 1
    }
    if have == 3 {
      store8(q, bit_and(shift_right(x, 2), 255))
      q += 1
    }
    if have == 4 {
      store8(q, bit_and(x, 255))
      q += 1
      have = 0
      x = 0
    }
  }
  if have == 1 {
    return core.small(0 - (q - start) / 3 * 4 - 1)
  }
  if have > 0 and have + pads < 4 {
    return core.small(6)
  }
  return bytes.of(kinds.BYTES, start, q - start)
}

# ---------------------------------------------------------------- checksums

fn crc_of(p, n, x) {
  if CRC == 0 {
    CRC = core.alloc(1024)
    for i in 0..<256 {
      c = i
      for j in 0..<8 {
        if bit_and(c, 1) == 1 {
          c = bit_xor(shift_right_u(c, 1), 3988292384)
        } else {
          c = shift_right_u(c, 1)
        }
      }
      store32(CRC + 4 * i, c)
    }
  }
  x = bit_xor(x, LOW)
  for i in 0..<n {
    x = bit_xor(load32(CRC + 4 * bit_and(bit_xor(x, load8(p + i)), 255)), shift_right_u(x, 8))
  }
  return bit_xor(x, LOW)
}

fn crc32(data, start) {
  b = bytes.want(data)
  return core.small(crc_of(load(b + 16), load32(b + 4), bit_and(core.untag(start), LOW)))
}

fn adler32(data, start) {
  b = bytes.want(data)
  return core.small(adler_of(load(b + 16), load32(b + 4), bit_and(core.untag(start), LOW)))
}

fn adler_of(p, n, x) {
  low = bit_and(x, 65535)
  high = shift_right_u(x, 16)
  at = 0
  while at < n {
    last = at + 5000
    if last > n {
      last = n
    }
    for i in at..<last {
      low += load8(p + i)
      high += low
    }
    low = low mod 65521
    high = high mod 65521
    at = last
  }
  return high * 65536 + low
}
