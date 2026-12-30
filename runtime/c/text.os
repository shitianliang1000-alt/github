# raw
# The functions of string.h.

import "../core"
import "memory"
import "start"

# For looking at 8 bytes at a time: x - ONES has the highest bit of a byte
# set where x has a 0 there (or one above 128, which HIGHS and not x rules
# out).
let ONES = 0x0101010101010101
let HIGHS = -9187201950435737472

fn c_strlen(p) {
  q = p
  while bit_and(q, 7) != 0 {
    if load8(q) == 0 {
      return q - p
    }
    q += 1
  }
  x = load(q)
  while bit_and(bit_and(x - ONES, bit_xor(x, -1)), HIGHS) == 0 {
    q += 8
    x = load(q)
  }
  while load8(q) != 0 {
    q += 1
  }
  return q - p
}

fn c_strnlen(p, most) {
  n = 0
  while below(n, most) and load8(p + n) != 0 {
    n += 1
  }
  return n
}

fn c_strcpy(into, from) {
  mem_copy(into, from, c_strlen(from) + 1)
  return into
}

fn c_stpcpy(into, from) {
  n = c_strlen(from)
  mem_copy(into, from, n + 1)
  return into + n
}

fn c_strncpy(into, from, n) {
  c_stpncpy(into, from, n)
  return into
}

fn c_stpncpy(into, from, n) {
  k = c_strnlen(from, n)
  mem_copy(into, from, k)
  mem_fill(into + k, 0, n - k)
  return into + k
}

fn c_strcat(into, from) {
  c_strcpy(into + c_strlen(into), from)
  return into
}

fn c_strncat(into, from, n) {
  k = c_strnlen(from, n)
  end = into + c_strlen(into)
  mem_copy(end, from, k)
  store8(end + k, 0)
  return into
}

fn c_strlcpy(into, from, size) {
  n = c_strlen(from)
  if size > 0 {
    k = core.least(n, size - 1)
    mem_copy(into, from, k)
    store8(into + k, 0)
  }
  return n
}

fn c_strlcat(into, from, size) {
  n = c_strnlen(into, size)
  if n == size {
    return n + c_strlen(from)
  }
  return n + c_strlcpy(into + n, from, size - n)
}

fn c_strcmp(a, b) {
  while true {
    x = load8(a)
    y = load8(b)
    if x != y {
      return x - y
    }
    if x == 0 {
      return 0
    }
    a += 1
    b += 1
  }
}

fn c_strncmp(a, b, n) {
  while n != 0 {
    x = load8(a)
    y = load8(b)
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

fn c_strcoll(a, b) {
  return c_strcmp(a, b)
}

fn c_strxfrm(into, from, n) {
  return c_strlcpy(into, from, n)
}

fn c_strchr(p, c) {
  p = c_strchrnul(p, c)
  if load8(p) == bit_and(c, 255) {
    return p
  }
  return 0
}

fn c_strchrnul(p, c) {
  c = bit_and(c, 255)
  b = load8(p)
  while b != c and b != 0 {
    p += 1
    b = load8(p)
  }
  return p
}

fn c_strrchr(p, c) {
  return c_memrchr(p, c, c_strlen(p) + 1)
}

fn c_strstr(p, part) {
  n = c_strlen(part)
  if n == 0 {
    return p
  }
  first = load8(part)
  while true {
    p = c_strchrnul(p, first)
    if load8(p) == 0 {
      return 0
    }
    i = 1
    while i < n and load8(p + i) == load8(part + i) {
      i += 1
    }
    if i == n {
      return p
    }
    p += 1
  }
}

fn small_letter(c) {
  if c >= 65 and c <= 90 {
    return c + 32
  }
  return c
}

fn c_strcasestr(p, part) {
  n = c_strlen(part)
  while true {
    i = 0
    while i < n and small_letter(load8(p + i)) == small_letter(load8(part + i)) {
      i += 1
    }
    if i == n {
      return p
    }
    if load8(p) == 0 {
      return 0
    }
    p += 1
  }
}

fn is_in(set, c) {
  while load8(set) != 0 {
    if load8(set) == c {
      return 1
    }
    set += 1
  }
  return 0
}

fn c_strspn(p, set) {
  n = 0
  while load8(p + n) != 0 and is_in(set, load8(p + n)) {
    n += 1
  }
  return n
}

fn c_strcspn(p, set) {
  n = 0
  while load8(p + n) != 0 and is_in(set, load8(p + n)) == 0 {
    n += 1
  }
  return n
}

fn c_strpbrk(p, set) {
  p += c_strcspn(p, set)
  if load8(p) == 0 {
    return 0
  }
  return p
}

# Where strtok goes on.
var REST = 0

fn c_strtok(p, set) {
  if REST == 0 {
    REST = core.alloc(8)
    store(REST, 0)
  }
  return c_strtok_r(p, set, REST)
}

fn c_strtok_r(p, set, rest) {
  if p == 0 {
    p = load(rest)
    if p == 0 {
      return 0
    }
  }
  p += c_strspn(p, set)
  if load8(p) == 0 {
    store(rest, p)
    return 0
  }
  end = p + c_strcspn(p, set)
  if load8(end) != 0 {
    store8(end, 0)
    end += 1
  }
  store(rest, end)
  return p
}

fn c_strsep(place, set) {
  p = load(place)
  if p == 0 {
    return 0
  }
  end = p + c_strcspn(p, set)
  if load8(end) == 0 {
    store(place, 0)
  } else {
    store8(end, 0)
    store(place, end + 1)
  }
  return p
}

fn c_strdup(p) {
  n = c_strlen(p) + 1
  new = memory.c_malloc(n)
  mem_copy(new, p, n)
  return new
}

fn c_strndup(p, n) {
  n = c_strnlen(p, n)
  new = memory.c_malloc(n + 1)
  mem_copy(new, p, n)
  store8(new + n, 0)
  return new
}

fn c_strerror(n) {
  t = start.error_text(n)
  if t != 0 {
    return start.c_text(t)
  }
  p = core.alloc(40)
  c_strcpy(p, start.c_text("Unknown error "))
  end = p + 14
  if n < 0 {
    store8(end, 45)
    end += 1
    n = 0 - n
  }
  ten = 1
  while n / ten >= 10 {
    ten = ten * 10
  }
  while ten > 0 {
    store8(end, 48 + n / ten mod 10)
    end += 1
    ten = ten / 10
  }
  store8(end, 0)
  return p
}

fn c_strerror_r(n, into, size) {
  c_strlcpy(into, c_strerror(n), size)
  return into
}

fn c_memcpy(into, from, n) {
  mem_copy(into, from, n)
  return into
}

fn c_memmove(into, from, n) {
  mem_copy(into, from, n)
  return into
}

fn c_mempcpy(into, from, n) {
  mem_copy(into, from, n)
  return into + n
}

fn c_memset(into, byte, n) {
  mem_fill(into, bit_and(byte, 255), n)
  return into
}

fn c_memcmp(a, b, n) {
  while n >= 8 and load(a) == load(b) {
    a += 8
    b += 8
    n -= 8
  }
  while n > 0 {
    if load8(a) != load8(b) {
      return load8(a) - load8(b)
    }
    a += 1
    b += 1
    n -= 1
  }
  return 0
}

fn c_memchr(p, byte, n) {
  byte = bit_and(byte, 255)
  while n != 0 {
    if load8(p) == byte {
      return p
    }
    p += 1
    n -= 1
  }
  return 0
}

fn c_memrchr(p, byte, n) {
  byte = bit_and(byte, 255)
  while n != 0 {
    n -= 1
    if load8(p + n) == byte {
      return p + n
    }
  }
  return 0
}

fn c_memmem(p, n, part, size) {
  while n >= size {
    if c_memcmp(p, part, size) == 0 {
      return p
    }
    p += 1
    n -= 1
  }
  return 0
}
