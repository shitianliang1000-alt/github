# raw
# qsort and bsearch. Sorting merges halves, like the C library of Linux
# does: elements that are equal keep their order, and the function that
# compares is called for the same pairs.

import "../core"
import "memory"

# What the function gets besides the two elements, when there is that.
var MORE = 0
var HAS_MORE = 0

fn compare(f, a, b) {
  if HAS_MORE == 1 {
    return call_table(f, a, b, MORE)
  }
  return call_table(f, a, b)
}

fn c_qsort(base, n, size, f) {
  before = HAS_MORE
  HAS_MORE = 0
  sort(base, n, size, f)
  HAS_MORE = before
}

fn c_qsort_r(base, n, size, f, more) {
  before = HAS_MORE
  more_before = MORE
  HAS_MORE = 1
  MORE = more
  sort(base, n, size, f)
  HAS_MORE = before
  MORE = more_before
}

fn sort(base, n, size, f) {
  if n < 2 or size == 0 {
    return 0
  }
  room = memory.c_malloc(n * size)
  part(base, n, size, f, room)
  memory.c_free(room)
}

fn part(base, n, size, f, room) {
  if n < 2 {
    return 0
  }
  left = n / 2
  right = n - left
  a = base
  b = base + left * size
  part(a, left, size, f, room)
  part(b, right, size, f, room)
  into = room
  while left > 0 and right > 0 {
    if compare(f, a, b) <= 0 {
      move(into, a, size)
      a += size
      left -= 1
    } else {
      move(into, b, size)
      b += size
      right -= 1
    }
    into += size
  }
  if left > 0 {
    mem_copy(into, a, left * size)
  }
  mem_copy(base, room, (n - right) * size)
}

fn move(into, from, size) {
  if size == 8 {
    store(into, load(from))
  } else if size == 4 {
    store32(into, load32(from))
  } else {
    mem_copy(into, from, size)
  }
}

fn c_bsearch(key, base, n, size, f) {
  low = 0
  while low < n {
    middle = (low + n) / 2
    p = base + middle * size
    order = call_table(f, key, p)
    if order == 0 {
      return p
    }
    if order < 0 {
      n = middle
    } else {
      low = middle + 1
    }
  }
  return 0
}
