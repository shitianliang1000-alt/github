# raw
# malloc and free, for programs written in C.
#
# Every block has 16 bytes before it: +0 how much room it has, +8 a mark
# that says whether it is in use, +12 how much the program asked for (for
# small ones). Blocks come in sizes: up to 1024 bytes every 16 bytes, and
# after that four between a power of 2 and the next. A block that was given
# back goes to the list of its size, with the address of the next one in its
# first 8 bytes; a new one of that size takes it from there.

import "../core"
import "start"

let IN_USE = 0x4C616E67
let GIVEN_BACK = 0x46726565
# The lists: 64 for small sizes, and 4 for each power of 2 after that.
let LISTS = 320
var FREE = 0

# The number of the size that n bytes need.
fn size_number(n) {
  if n <= 1024 {
    return shift_right(n + 15, 4)
  }
  # The highest bit of n - 1, and the two after it.
  k = 63 - leading_zeros(n - 1)
  return 65 + 4 * (k - 10) + bit_and(shift_right(n - 1, k - 2), 3)
}

# How many bytes blocks of a size have.
fn room_of(i) {
  if i <= 64 {
    return 16 * i
  }
  i -= 65
  return shift_left(5 + bit_and(i, 3), shift_right(i, 2) + 8)
}

fn c_malloc(n) {
  if n < 0 or n > 1099511627776 {
    store32(start.ERRNO, 12)
    return 0
  }
  if n == 0 {
    n = 1
  }
  if FREE == 0 {
    FREE = core.alloc(8 * LISTS)
    mem_fill(FREE, 0, 8 * LISTS)
  }
  i = size_number(n)
  p = load(FREE + 8 * i)
  if p != 0 {
    store(FREE + 8 * i, load(p))
  } else {
    room = room_of(i)
    p = core.alloc(room + 24)
    # Addresses that can be divided by 16.
    p = bit_and(p + 15, -16) + 16
    store(p - 16, room)
  }
  store32(p - 8, IN_USE)
  store32(p - 4, n)
  return p
}

fn c_calloc(n, size) {
  if n > 0 and size > 0 and n > 1099511627776 / size {
    store32(start.ERRNO, 12)
    return 0
  }
  p = c_malloc(n * size)
  if p != 0 {
    mem_fill(p, 0, n * size)
  }
  return p
}

# Says so when p is no block of memory, or was given back already.
fn check(p, name) {
  if bit_and(p, 15) == 0 and p >= 4096 {
    mark = load32(p - 8)
    if mark == IN_USE {
      return 0
    }
    if mark == GIVEN_BACK {
      core.out_flush()
      if name == 0 {
        start.wrong_somewhere("free(): double free detected", start.FREE_TWICE, 134)
      }
      start.wrong_somewhere("realloc(): this memory was given back already", start.FREE_TWICE, 134)
    }
  }
  if name == 0 {
    start.wrong_somewhere("free(): invalid pointer", start.FREE_WRONG, 134)
  }
  start.wrong_somewhere("realloc(): invalid pointer", start.FREE_WRONG, 134)
}

fn c_free(p) {
  if p == 0 {
    return 0
  }
  check(p, 0)
  store32(p - 8, GIVEN_BACK)
  i = size_number(load(p - 16))
  store(p, load(FREE + 8 * i))
  store(FREE + 8 * i, p)
}

fn c_realloc(p, n) {
  if p == 0 {
    return c_malloc(n)
  }
  check(p, 1)
  if n == 0 {
    c_free(p)
    return 0
  }
  room = load(p - 16)
  if n <= room and n > shift_right(room, 2) {
    store32(p - 4, n)
    return p
  }
  new = c_malloc(n)
  if new == 0 {
    return 0
  }
  if room > n {
    room = n
  }
  mem_copy(new, p, room)
  c_free(p)
  return new
}

fn c_reallocarray(p, n, size) {
  if n > 0 and size > 0 and n > 1099511627776 / size {
    store32(start.ERRNO, 12)
    return 0
  }
  return c_realloc(p, n * size)
}

fn c_aligned_alloc(alignment, n) {
  if alignment <= 16 {
    return c_malloc(n)
  }
  # A block with room for moving its start. It cannot be used again.
  p = c_malloc(n + alignment + 16)
  if p == 0 {
    return 0
  }
  at = bit_and(p + alignment + 15, 0 - alignment)
  store(at - 16, load(p - 16) - (at - p))
  store32(at - 8, IN_USE)
  store32(at - 4, n)
  return at
}

fn c_posix_memalign(into, alignment, n) {
  p = c_aligned_alloc(alignment, n)
  if p == 0 {
    return 12
  }
  store(into, p)
  return 0
}

fn c_malloc_usable_size(p) {
  if p == 0 {
    return 0
  }
  return load(p - 16)
}
