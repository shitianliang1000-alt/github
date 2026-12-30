# raw
# Texts whose letters have 4 bytes each: wchar.h, wctype.h, and the
# functions of stdlib.h that change one kind of text into the other. Bytes
# above 127 are UTF-8.

import "../core"
import "memory"
import "print"
import "start"
import "stream"

fn c_wcslen(p) {
  n = 0
  while load32(p + 4 * n) != 0 {
    n += 1
  }
  return n
}

fn c_wcscpy(into, from) {
  mem_copy(into, from, 4 * c_wcslen(from) + 4)
  return into
}

fn c_wcsncpy(into, from, n) {
  i = 0
  while i < n and load32(from + 4 * i) != 0 {
    store32(into + 4 * i, load32(from + 4 * i))
    i += 1
  }
  while i < n {
    store32(into + 4 * i, 0)
    i += 1
  }
  return into
}

fn c_wcscat(into, from) {
  c_wcscpy(into + 4 * c_wcslen(into), from)
  return into
}

fn c_wcscmp(a, b) {
  return c_wcsncmp(a, b, -1)
}

fn c_wcsncmp(a, b, n) {
  while n != 0 {
    x = load32_s(a)
    y = load32_s(b)
    if x != y {
      return (x > y) - (x < y)
    }
    if x == 0 {
      return 0
    }
    a += 4
    b += 4
    n -= 1
  }
  return 0
}

fn c_wcschr(p, c) {
  while load32_s(p) != c {
    if load32(p) == 0 {
      return 0
    }
    p += 4
  }
  return p
}

# ---------------------------------------------------------------- UTF-8

# The letter at p, of which there are at most n bytes; SIZE is how many it
# takes, or -1 when it is no letter.
var SIZE = 0

fn letter_at(p, n) {
  c = load8(p)
  if c < 128 {
    SIZE = 1
    return c
  }
  if c < 194 or c > 244 {
    SIZE = -1
    return 0
  }
  k = 2 + (c >= 224) + (c >= 240)
  if k > n {
    SIZE = -1
    return 0
  }
  v = bit_and(c, shift_right(127, k))
  for i in 1..<k {
    c = load8(p + i)
    if bit_and(c, 192) != 128 {
      SIZE = -1
      return 0
    }
    v = 64 * v + bit_and(c, 63)
  }
  SIZE = k
  return v
}

fn put_letter(p, c) {
  if c < 128 {
    store8(p, c)
    return 1
  }
  k = print.utf8_size(c)
  i = k - 1
  while i > 0 {
    store8(p + i, 128 + bit_and(c, 63))
    c = shift_right(c, 6)
    i -= 1
  }
  store8(p, bit_and(65280 / shift_left(1, k), 255) + c)
  return k
}

fn c_mblen(p, n) {
  return c_mbtowc(0, p, n)
}

fn c_mbtowc(into, p, n) {
  if p == 0 or n == 0 {
    return 0
  }
  c = letter_at(p, n)
  if SIZE < 0 {
    store32(start.ERRNO, 84)
    return -1
  }
  if into != 0 {
    store32(into, c)
  }
  if c == 0 {
    return 0
  }
  return SIZE
}

fn c_wctomb(into, c) {
  if into == 0 {
    return 0
  }
  return put_letter(into, bit_and(c, 4294967295))
}

fn c_mbstowcs(into, p, n) {
  count = 0
  while into == 0 or count < n {
    c = letter_at(p, 4)
    if SIZE < 0 {
      store32(start.ERRNO, 84)
      return -1
    }
    if into != 0 {
      store32(into + 4 * count, c)
    }
    if c == 0 {
      return count
    }
    count += 1
    p += SIZE
  }
  return count
}

fn c_wcstombs(into, p, n) {
  count = 0
  while true {
    c = load32(p)
    k = print.utf8_size(c)
    if into != 0 and count + k > n {
      return count
    }
    if into != 0 {
      put_letter(into + count, c)
    }
    if c == 0 {
      return count
    }
    count += k
    p += 4
  }
}

fn c_btowc(c) {
  if below(c, 128) {
    return c
  }
  return 4294967295
}

# ---------------------------------------------------------------- output

# A format with letters of 4 bytes, as UTF-8.
fn narrow(p) {
  n = c_wcstombs(0, p, 0)
  q = memory.c_malloc(n + 1)
  c_wcstombs(q, p, n + 1)
  return q
}

fn c_wprintf(p, list) {
  return c_fwprintf(2, p, list)
}

fn c_fwprintf(f, p, list) {
  q = narrow(p)
  n = print.c_fprintf(f, q, list)
  memory.c_free(q)
  return n
}

fn c_swprintf(into, size, p, list) {
  q = narrow(p)
  n = print.c_snprintf(0, 0, q, list)
  r = memory.c_malloc(n + 1)
  print.c_snprintf(r, n + 1, q, list)
  count = c_mbstowcs(0, r, 0)
  if count >= size {
    count = -1
  } else {
    c_mbstowcs(into, r, size)
  }
  memory.c_free(q)
  memory.c_free(r)
  return count
}

fn c_putwchar(c) {
  stream.write_to(2)
  core.out_char(bit_and(c, 4294967295))
  if c == 10 {
    stream.line_ends()
  }
  stream.written(2)
  return bit_and(c, 4294967295)
}

fn c_fputws(p, f) {
  stream.write_to(f)
  while load32(p) != 0 {
    if load32(p) == 10 {
      stream.line_ends()
    }
    core.out_char(load32(p))
    p += 4
  }
  stream.written(f)
  return 1
}

# ---------------------------------------------------------------- kinds of letters

fn c_iswalpha(c) {
  return core.is_letter(c)
}

fn c_iswdigit(c) {
  return below(c - 48, 10)
}

fn c_iswalnum(c) {
  return core.is_letter(c) or c_iswdigit(c)
}

fn c_iswspace(c) {
  return core.is_space(c)
}

fn c_iswupper(c) {
  return core.lower_of(c) != c
}

fn c_iswlower(c) {
  return core.upper_of(c) != c
}

fn c_iswpunct(c) {
  return c > 32 and c != 127 and c_iswalnum(c) == 0
}

fn c_towupper(c) {
  return core.upper_of(c)
}

fn c_towlower(c) {
  return core.lower_of(c)
}
