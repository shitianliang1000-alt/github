# raw
# Texts as bytes and bytes as texts: UTF-8, UTF-16, UTF-32, ASCII and
# Latin-1. The others are in charsets.os.

import "../core"
import "charsets"
import "errors"
import "kinds"
import "ops"
import "show"
import "texts"
import "types"

let UTF_8 = 1
let ASCII = 2
let LATIN_1 = 3
let UTF_8_SIG = 4
let UTF_16 = 5
let UTF_16_LE = 6
let UTF_16_BE = 7
let UTF_32 = 8
let UTF_32_LE = 9
let UTF_32_BE = 10
let UNICODE_ESCAPE = 11
let RAW_UNICODE_ESCAPE = 12
# Higher numbers are the addresses of records in charsets.os. The compiler
# makes this 1 when the program may use one of those, or an escape.
let MORE = 0

# What to do with what cannot be read or written.
let STRICT = 0
let IGNORE = 1
let REPLACE = 2
let BACKSLASH = 3
let ESCAPE = 4
let XML = 5
let PASS = 6

# The number of an encoding.
fn number_of(name) {
  if name == kinds.MISSING or name == kinds.NONE {
    return UTF_8
  }
  # Only its letters and digits count.
  sb = core.sb_new()
  for i in 0..<texts.size(name) {
    c = texts.at(name, i)
    if c >= 65 and c <= 90 {
      c += 32
    }
    if c >= 97 and c <= 122 or c >= 48 and c <= 57 {
      core.sb_char(sb, c)
    }
  }
  t = texts.done(sb)
  if texts.equal(t, "utf8") or texts.equal(t, "u8") or texts.equal(t, "utf") or texts.equal(t, "cp65001") {
    return UTF_8
  }
  if texts.equal(t, "ascii") or texts.equal(t, "usascii") or texts.equal(t, "646") {
    return ASCII
  }
  if texts.equal(t, "latin1") or texts.equal(t, "iso88591") or texts.equal(t, "latin") or texts.equal(t, "l1") or texts.equal(t, "88591") or texts.equal(t, "cp819") {
    return LATIN_1
  }
  if texts.equal(t, "utf8sig") {
    return UTF_8_SIG
  }
  if texts.equal(t, "utf16") or texts.equal(t, "u16") {
    return UTF_16
  }
  if texts.equal(t, "utf16le") {
    return UTF_16_LE
  }
  if texts.equal(t, "utf16be") {
    return UTF_16_BE
  }
  if texts.equal(t, "utf32") or texts.equal(t, "u32") {
    return UTF_32
  }
  if texts.equal(t, "utf32le") {
    return UTF_32_LE
  }
  if texts.equal(t, "utf32be") {
    return UTF_32_BE
  }
  if MORE == 1 {
    r = charsets.find(t)
    if r != 0 {
      return r
    }
    if texts.equal(t, "unicodeescape") {
      return UNICODE_ESCAPE
    }
    if texts.equal(t, "rawunicodeescape") {
      return RAW_UNICODE_ESCAPE
    }
  }
  if LEFT_OUT != 0 {
    if texts.contains(LEFT_OUT, texts.join2(" ", texts.join2(t, " "))) {
      errors.fail3(kinds.LOOKUP_ERROR, "unknown encoding: ", name, " (Osumium takes in only the encodings whose names the program writes)")
    }
  }
  errors.fail3(kinds.LOOKUP_ERROR, "unknown encoding: ", name, "")
}

# The names of encodings that Osumium has and the program does not, or 0.
var LEFT_OUT = 0

# The name that Python itself gives an encoding.
fn real_name(name) {
  code = number_of(name)
  if code == UTF_8_SIG {
    return "utf-8-sig"
  }
  if code == LATIN_1 {
    return "iso8859-1"
  }
  if code == UTF_16 {
    return "utf-16"
  }
  if code == UTF_32 {
    return "utf-32"
  }
  if MORE == 1 {
    if code > RAW_UNICODE_ESCAPE {
      return load(code + 56)
    }
    if code == UNICODE_ESCAPE {
      return "unicode-escape"
    }
    if code == RAW_UNICODE_ESCAPE {
      return "raw-unicode-escape"
    }
  }
  return shown_name(code)
}

fn way_of(name) {
  if name == kinds.MISSING or name == kinds.NONE {
    return STRICT
  }
  if texts.equal(name, "strict") {
    return STRICT
  }
  if texts.equal(name, "ignore") {
    return IGNORE
  }
  if texts.equal(name, "replace") {
    return REPLACE
  }
  if texts.equal(name, "backslashreplace") {
    return BACKSLASH
  }
  if texts.equal(name, "surrogateescape") {
    return ESCAPE
  }
  if texts.equal(name, "xmlcharrefreplace") {
    return XML
  }
  if texts.equal(name, "surrogatepass") {
    return PASS
  }
  errors.fail3(kinds.LOOKUP_ERROR, "unknown error handler name '", name, "'")
}

fn shown_name(code) {
  if code == ASCII {
    return "ascii"
  }
  if code == LATIN_1 {
    return "latin-1"
  }
  if code == UTF_16 or code == UTF_16_LE {
    return "utf-16-le"
  }
  if code == UTF_16_BE {
    return "utf-16-be"
  }
  if code == UTF_32 or code == UTF_32_LE {
    return "utf-32-le"
  }
  if code == UTF_32_BE {
    return "utf-32-be"
  }
  if MORE == 1 {
    if code > RAW_UNICODE_ESCAPE {
      return load(code + 8)
    }
    if code == UNICODE_ESCAPE {
      return "unicodeescape"
    }
    if code == RAW_UNICODE_ESCAPE {
      return "rawunicodeescape"
    }
  }
  return "utf-8"
}

# ---------------------------------------------------------------- from bytes

# What is being read or written now: a mistake in it shows it.
var START = 0
var HOW_MANY = 0
# How str.encode or bytes.decode was told to do it, when the message says so
# too, or 0.
var ASKED = 0

# A mistake. The exception has the encoding, all that was to be read or
# written, where it is wrong, and why.
fn fail(type, code, i, j, reason) {
  args = errors.tuple(5)
  store(args + 8, shown_name(code))
  if type == kinds.UNICODE_DECODE_ERROR {
    b = core.alloc(32)
    store(b, kinds.BYTES + shift_left(HOW_MANY, 32))
    store(b + 8, 0)
    store(b + 16, core.alloc_plain(HOW_MANY + 8))
    store(b + 24, HOW_MANY)
    mem_copy(load(b + 16), START, HOW_MANY)
    store(args + 16, b)
  } else {
    store(args + 16, texts.from(START, HOW_MANY))
  }
  store(args + 24, core.small(i))
  store(args + 32, core.small(j))
  store(args + 40, reason)
  e = errors.prepare(errors.make(type, args), args)
  if ASKED != 0 {
    word = "encoding with '"
    if type == kinds.UNICODE_DECODE_ERROR {
      word = "decoding with '"
    }
    note = texts.join2(texts.join2(word, ASKED), "' codec failed")
    ASKED = 0
    list = core.list_new(1)
    core.lpush(list, note)
    store(errors.record_of(e) + 40, list)
  }
  errors.raise(e)
}

# What str gives for such an exception.
fn add_message(m, args, decoding) {
  i = core.untag(load(args + 24))
  j = core.untag(load(args + 32))
  texts.add(m, "'")
  texts.add(m, load(args + 8))
  o = load(args + 16)
  if decoding {
    if j == i + 1 {
      texts.add(m, "' codec can't decode byte 0x")
      show.add_hex(m, load8(load(o + 16) + i), 2)
      texts.add(m, " in position ")
      core.sb_int(m, i)
    } else {
      texts.add(m, "' codec can't decode bytes in position ")
      core.sb_int(m, i)
      texts.add(m, "-")
      core.sb_int(m, j - 1)
    }
  } else if j == i + 1 {
    texts.add(m, "' codec can't encode character '")
    show.add_code(m, texts.at(o, i))
    texts.add(m, "' in position ")
    core.sb_int(m, i)
  } else {
    texts.add(m, "' codec can't encode characters in position ")
    core.sb_int(m, i)
    texts.add(m, "-")
    core.sb_int(m, j - 1)
  }
  texts.add(m, ": ")
  texts.add(m, load(args + 40))
}

# The text of the n bytes at p.
fn decode(p, n, code, way) {
  START = p
  HOW_MANY = n
  if code == UTF_8_SIG {
    if n >= 3 {
      if load8(p) == 239 and load8(p + 1) == 187 and load8(p + 2) == 191 {
        p += 3
        n -= 3
      }
    }
    code = UTF_8
  }
  if MORE == 1 {
    if code > RAW_UNICODE_ESCAPE {
      return charsets.decode(p, n, code, way)
    }
    if code > UTF_32_BE {
      return charsets.unescaped(p, n, code == RAW_UNICODE_ESCAPE, way)
    }
  }
  if code >= UTF_16 {
    return decode_wide(p, n, code, way)
  }
  # Most texts have only ASCII.
  i = 0
  while i + 8 <= n {
    if bit_and(load(p + i), -9187201950435737472) != 0 {
      break
    }
    i += 8
  }
  while i < n {
    if load8(p + i) >= 128 {
      break
    }
    i += 1
  }
  if i == n or code == LATIN_1 {
    if n == 1 {
      return texts.one(load8(p))
    }
    t = texts.new(n)
    q = texts.chars(t)
    for j in 0..<n {
      store32(q + 4 * j, load8(p + j))
    }
    return t
  }
  sb = core.sb_new()
  for j in 0..<i {
    core.sb_char(sb, load8(p + j))
  }
  while i < n {
    c = load8(p + i)
    if c < 128 {
      core.sb_char(sb, c)
      i += 1
      continue
    }
    if code == ASCII {
      bad_byte(sb, p, i, 1, code, way, "ordinal not in range(128)")
      i += 1
      continue
    }
    size = 0
    low = 128
    high = 191
    if c >= 194 and c <= 223 {
      size = 2
    } else if c >= 224 and c <= 239 {
      size = 3
      if c == 224 {
        low = 160
      } else if c == 237 and way != PASS {
        high = 159
      }
    } else if c >= 240 and c <= 244 {
      size = 4
      if c == 240 {
        low = 144
      } else if c == 244 {
        high = 143
      }
    }
    if size == 0 {
      bad_byte(sb, p, i, 1, code, way, "invalid start byte")
      i += 1
      continue
    }
    x = bit_and(c, shift_right(127, size))
    k = 1
    while k < size {
      if i + k >= n {
        break
      }
      d = load8(p + i + k)
      if d < low or d > high {
        break
      }
      low = 128
      high = 191
      x = 64 * x + bit_and(d, 63)
      k += 1
    }
    if k == size {
      core.sb_char(sb, x)
    } else if i + k >= n {
      bad_byte(sb, p, i, k, code, way, "unexpected end of data")
    } else {
      bad_byte(sb, p, i, k, code, way, "invalid continuation byte")
    }
    i += k
  }
  return texts.done(sb)
}

# k bytes from the i-th on make no character. Answers how many of them have
# been dealt with.
fn bad_byte(sb, p, i, k, code, way, reason) {
  if way == IGNORE {
    return k
  }
  if way == REPLACE {
    core.sb_char(sb, 65533)
    return k
  }
  if way == BACKSLASH {
    for j in 0..<k {
      texts.add(sb, "\\x")
      show.add_hex(sb, load8(p + i + j), 2)
    }
    return k
  }
  if way == ESCAPE {
    j = 0
    while j < k and j < 4 {
      b = load8(p + i + j)
      if b < 128 {
        break
      }
      core.sb_char(sb, 0xDC00 + b)
      j += 1
    }
    if j > 0 {
      return j
    }
  }
  fail(kinds.UNICODE_DECODE_ERROR, code, i, i + k, reason)
}

fn decode_wide(p, n, code, way) {
  turned = code == UTF_16_BE or code == UTF_32_BE
  size = 2
  if code >= UTF_32 {
    size = 4
  }
  i = 0
  if code == UTF_16 and n >= 2 {
    if load16(p) == 0xFEFF {
      i = 2
    } else if load16(p) == 0xFFFE {
      i = 2
      turned = true
    }
  } else if code == UTF_32 and n >= 4 {
    if load32(p) == 0xFEFF {
      i = 4
    } else if load32(p) == 0xFFFE0000 {
      i = 4
      turned = true
    }
  }
  sb = core.sb_new()
  while i < n {
    if i + size > n {
      i += bad_byte(sb, p, i, n - i, code, way, "truncated data")
      continue
    }
    c = wide_at(p + i, size, turned)
    if size == 2 and c >= 0xD800 and c < 0xE000 {
      if c < 0xDC00 and i + 4 <= n {
        d = wide_at(p + i + 2, 2, turned)
        if d >= 0xDC00 and d < 0xE000 {
          core.sb_char(sb, 0x10000 + (c - 0xD800) * 1024 + d - 0xDC00)
          i += 4
          continue
        }
      }
      if way == PASS {
        core.sb_char(sb, c)
        i += 2
      } else if c < 0xDC00 and i + 4 > n {
        i += bad_byte(sb, p, i, n - i, code, way, "unexpected end of data")
      } else {
        i += bad_byte(sb, p, i, 2, code, way, "illegal encoding")
      }
      continue
    }
    if size == 4 and (c > 0x10FFFF or c >= 0xD800 and c < 0xE000) {
      i += bad_byte(sb, p, i, 4, code, way, "code point not in range(0x110000)")
      continue
    }
    core.sb_char(sb, c)
    i += size
  }
  return texts.done(sb)
}

fn wide_at(p, size, turned) {
  if size == 2 {
    if turned {
      return load8(p) * 256 + load8(p + 1)
    }
    return load16(p)
  }
  if turned {
    return shift_left(load8(p), 24) + load8(p + 1) * 65536 + load8(p + 2) * 256 + load8(p + 3)
  }
  return load32(p)
}

# ---------------------------------------------------------------- to bytes

# How many bytes `encode` has made.
var SIZE = 0

# The address of the bytes for a text.
fn encode(t, code, way) {
  p = texts.chars(t)
  n = texts.size(t)
  START = p
  HOW_MANY = n
  if MORE == 1 {
    if code > RAW_UNICODE_ESCAPE {
      return charsets.encode(p, n, code, way)
    }
    if code > UTF_32_BE {
      return charsets.escaped(p, n, code == RAW_UNICODE_ESCAPE)
    }
  }
  if code >= UTF_16 {
    return encode_wide(p, n, code, way)
  }
  out = core.alloc_plain(4 * n + 8)
  k = 0
  if code == UTF_8_SIG {
    store8(out, 239)
    store8(out + 1, 187)
    store8(out + 2, 191)
    k = 3
    code = UTF_8
  }
  for i in 0..<n {
    c = load32(p + 4 * i)
    if c < 128 {
      store8(out + k, c)
      k += 1
    } else if code == LATIN_1 and c < 256 {
      store8(out + k, c)
      k += 1
    } else if code == UTF_8 and (c < 0xD800 or c > 0xDFFF or way == PASS) {
      k = put_utf_8(out, k, c)
    } else if way == ESCAPE and c >= 0xDC80 and c <= 0xDCFF {
      store8(out + k, c - 0xDC00)
      k += 1
    } else if way == IGNORE {
      k = k
    } else if way == REPLACE {
      store8(out + k, 63)
      k += 1
    } else if way == BACKSLASH or way == XML {
      r = described(c, way)
      m = texts.size(r)
      more = core.alloc_plain(4 * (n - i) + k + 2 * m + 16)
      mem_copy(more, out, k)
      out = more
      for j in 0..<m {
        store8(out + k, texts.at(r, j))
        k += 1
      }
    } else {
      # Those after it that do not work either are in the same message.
      j = i + 1
      while j < n {
        d = load32(p + 4 * j)
        if code == LATIN_1 and d < 256 or code == ASCII and d < 128 or code == UTF_8 and (d < 0xD800 or d > 0xDFFF) {
          break
        }
        j += 1
      }
      fail_encode(p, i, j, code)
    }
  }
  SIZE = k
  return out
}

# A character in signs that every encoding has.
fn described(c, way) {
  sb = core.sb_new()
  if way == XML {
    texts.add(sb, "&#")
    core.sb_int(sb, c)
    texts.add(sb, ";")
  } else {
    show.add_code(sb, c)
  }
  return texts.done(sb)
}

fn put_utf_8(out, k, c) {
  if c < 2048 {
    store8(out + k, 192 + shift_right(c, 6))
    store8(out + k + 1, 128 + bit_and(c, 63))
    return k + 2
  }
  if c < 65536 {
    store8(out + k, 224 + shift_right(c, 12))
    store8(out + k + 1, 128 + bit_and(shift_right(c, 6), 63))
    store8(out + k + 2, 128 + bit_and(c, 63))
    return k + 3
  }
  store8(out + k, 240 + shift_right(c, 18))
  store8(out + k + 1, 128 + bit_and(shift_right(c, 12), 63))
  store8(out + k + 2, 128 + bit_and(shift_right(c, 6), 63))
  store8(out + k + 3, 128 + bit_and(c, 63))
  return k + 4
}

fn fail_encode(p, i, j, code) {
  reason = "surrogates not allowed"
  if code == LATIN_1 {
    reason = "ordinal not in range(256)"
  } else if code == ASCII {
    reason = "ordinal not in range(128)"
  }
  fail(kinds.UNICODE_ENCODE_ERROR, code, i, j, reason)
}

fn encode_wide(p, n, code, way) {
  turned = code == UTF_16_BE or code == UTF_32_BE
  size = 2
  if code >= UTF_32 {
    size = 4
  }
  out = core.alloc_plain(4 * n + 8)
  k = 0
  if code == UTF_16 or code == UTF_32 {
    k = put_wide(out, k, 0xFEFF, size, false)
  }
  for i in 0..<n {
    c = load32(p + 4 * i)
    if c >= 0xD800 and c < 0xE000 and way != PASS {
      if way == IGNORE {
        continue
      }
      if way != REPLACE {
        fail_encode(p, i, i + 1, code)
      }
      c = 63
    }
    if size == 2 and c > 0xFFFF {
      c -= 0x10000
      k = put_wide(out, k, 0xD800 + shift_right(c, 10), 2, turned)
      k = put_wide(out, k, 0xDC00 + bit_and(c, 1023), 2, turned)
    } else {
      k = put_wide(out, k, c, size, turned)
    }
  }
  SIZE = k
  return out
}

fn put_wide(out, k, c, size, turned) {
  for i in 0..<size {
    j = i
    if turned {
      j = size - 1 - i
    }
    store8(out + k + j, bit_and(shift_right(c, 8 * i), 255))
  }
  return k + size
}
