# raw
# The functions of strings.h.

import "text"

fn c_strcasecmp(a, b) {
  return c_strncasecmp(a, b, -1)
}

fn c_strncasecmp(a, b, n) {
  while n != 0 {
    x = text.small_letter(load8(a))
    y = text.small_letter(load8(b))
    if x != y {
      return x - y
    }
    if x == 0 {
      return 0
    }
    a += 1
    b += 1
    n -= 1
  }
  return 0
}

fn c_bzero(p, n) {
  mem_fill(p, 0, n)
}

fn c_bcopy(from, into, n) {
  mem_copy(into, from, n)
}

fn c_bcmp(a, b, n) {
  return text.c_memcmp(a, b, n)
}

fn c_index(p, c) {
  return text.c_strchr(p, c)
}

fn c_rindex(p, c) {
  return text.c_strrchr(p, c)
}

fn c_ffs(n) {
  return c_ffsl(bit_and(n, 4294967295))
}

# The place of the lowest bit that is set, from 1 on.
fn c_ffsl(n) {
  if n == 0 {
    return 0
  }
  return 64 - leading_zeros(bit_and(n, 0 - n))
}

fn c_ffsll(n) {
  return c_ffsl(n)
}
