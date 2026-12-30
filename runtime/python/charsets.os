# raw
# Encodings that have a table (Shift_JIS, GBK, Windows-1252 and others), and
# unicode_escape. The compiler puts a record into the program for each one
# whose name the program writes (compiler/python/encodings.os):
#   +0 its names, with a space before and after each    +8 what messages say
#   +16 KIND (32 bits)   +24 its table in short   +56 the name of Python
# and here, when it is used for the first time, come
#   +32 the characters by their codes   +40 the codes by the characters
#   +48 the third table of EUC-JP and of GB 18030

import "../core"
import "codecs"
import "errors"
import "kinds"
import "show"
import "texts"

let ONE = 1
# As Windows has it (cp932), and as the standard has it.
let SHIFT_JIS = 2
let PLAIN_SHIFT_JIS = 9
let GBK = 3
let BIG5 = 4
let KOREAN = 5
let EUC_JP = 6
let GB_18030 = 7
let EUC_KR = 8

# The records and how many there are.
var LIST = 0
var MANY = 0

# The record of the encoding with this name, or 0. Only the letters and
# digits of the name are there, and small ones.
fn find(name) {
  t = texts.join2(" ", texts.join2(name, " "))
  for i in 0..<MANY {
    r = LIST + 64 * i
    if texts.contains(load(r), t) {
      return r
    }
  }
  return 0
}

fn is_one(r) {
  return load32(r + 16) == ONE
}

# ---------------------------------------------------------------- the tables

# The code after this one.
fn next_code(kind, code) {
  b = bit_and(code, 255)
  if code < 256 {
    return code + 1
  }
  if kind == KOREAN or kind == EUC_KR {
    if b == 90 {
      return code + 7
    }
    if b == 122 {
      return code + 7
    }
    if b == 254 {
      return code + 67
    }
    return code + 1
  }
  if b == 126 {
    if kind == BIG5 {
      return code + 35
    }
    return code + 2
  }
  if b == 252 and (kind == SHIFT_JIS or kind == PLAIN_SHIFT_JIS or kind == EUC_JP) or b == 254 {
    return code - b + 320
  }
  return code + 1
}

fn build(r) {
  kind = load32(r + 16)
  reader = zeros(131072)
  writer = zeros(131072)
  store(r + 40, writer)
  if kind == ONE {
    for b in 128..255 {
      store16(reader + 2 * b, b)
    }
  }
  if kind == EUC_JP {
    store(r + 48, zeros(262144))
  }
  p = load(r + 24)
  way = load16(p)
  while way != 0 {
    if way == 1 {
      p = take_run(kind, reader, writer, p)
    } else if way == 2 {
      p = take_fill(kind, reader, writer, p)
    } else if way == 3 {
      # Characters that are only written, or written in another way.
      n = load16(p + 2)
      p += 4
      for i in 0..<n {
        store16(writer + 2 * load16(p + 2), load16(p))
        p += 4
      }
    } else if way == 4 {
      n = load16(p + 2)
      p += 4
      for i in 0..<n {
        store16(writer + 2 * load16(p), 0)
        p += 2
      }
    } else {
      # JIS X 0212.
      third = load(r + 48)
      code = load16(p + 2)
      n = load16(p + 4)
      p += 6
      for i in 0..<n {
        ch = load16(p)
        store16(third + 2 * code, ch)
        store16(third + 131072 + 2 * ch, code)
        p += 2
        code += 1
        if bit_and(code, 255) == 255 {
          code += 162
        }
      }
    }
    way = load16(p)
  }
  if kind == ONE {
    b = 255
    while b >= 128 {
      ch = load16(reader + 2 * b)
      if ch != 0 {
        store16(writer + 2 * ch, b)
      }
      b -= 1
    }
  }
  store(r + 32, reader)
}

fn zeros(n) {
  p = core.alloc(n)
  mem_fill(p, 0, n)
  return p
}

# Characters one after the other.
fn take_run(kind, reader, writer, p) {
  code = load16(p + 2)
  n = load16(p + 4)
  p += 6
  for i in 0..<n {
    ch = load16(p)
    p += 2
    if ch == 65533 {
      ch = 0
    }
    store16(reader + 2 * code, ch)
    if kind != ONE {
      if load16(writer + 2 * ch) == 0 {
        store16(writer + 2 * ch, code)
      }
    }
    code = next_code(kind, code)
  }
  return p
}

# Those characters of a range that have no code yet get the free codes of
# another, in order.
fn take_fill(kind, reader, writer, p) {
  from = load16(p + 2)
  last = load16(p + 4)
  ch = load16(p + 6)
  end = load16(p + 8)
  low = bit_and(from, 255)
  high = bit_and(last, 255)
  code = from
  while code <= last and ch <= end {
    b = bit_and(code, 255)
    if is_second(kind, b) and load16(reader + 2 * code) == 0 {
      while ch <= end {
        if load16(writer + 2 * ch) == 0 {
          break
        }
        ch += 1
      }
      if ch <= end {
        store16(reader + 2 * code, ch)
        store16(writer + 2 * ch, code)
        ch += 1
      }
    }
    if b == high {
      code += 256 - b + low
    } else {
      code += 1
    }
  }
  return p + 10
}

# Can this be the second byte of a character?
fn is_second(kind, b) {
  if kind == KOREAN {
    return b >= 65 and b <= 90 or b >= 97 and b <= 122 or b > 128
  }
  return b != 127
}

# GB 18030 writes with four bytes what has no code of two: these characters
# in their order.
fn fourth(r) {
  if load(r + 48) == 0 {
    p = zeros(131072)
    writer = load(r + 40)
    n = 0
    for ch in 128..65535 {
      if ch < 0xD800 or ch > 0xDFFF {
        if load16(writer + 2 * ch) == 0 {
          store16(p + 2 * n, ch)
          n += 1
        }
      }
    }
    store(r + 48, p)
    store32(r + 20, n)
  }
  return load(r + 48)
}

# ---------------------------------------------------------------- from bytes

# The text of the n bytes at p.
fn decode(p, n, r, way) {
  if load(r + 32) == 0 {
    build(r)
  }
  reader = load(r + 32)
  kind = load32(r + 16)
  sb = core.sb_new()
  i = 0
  while i < n {
    b = load8(p + i)
    if b < 128 {
      core.sb_char(sb, b)
      i += 1
      continue
    }
    ch = 0
    if kind != EUC_JP {
      ch = load16(reader + 2 * b)
    }
    size = 1
    if ch == 0 {
      if kind == ONE {
        i += codecs.bad_byte(sb, p, i, 1, r, way, "character maps to <undefined>")
        continue
      }
      size = size_at(kind, p + i, n - i)
      if size == 0 {
        i += codecs.bad_byte(sb, p, i, 1, r, way, "illegal multibyte sequence")
        continue
      }
      if i + size > n {
        i += codecs.bad_byte(sb, p, i, n - i, r, way, "incomplete multibyte sequence")
        continue
      }
      ch = character_at(r, kind, p + i, size)
    }
    if ch == 0 {
      i += codecs.bad_byte(sb, p, i, 1, r, way, "illegal multibyte sequence")
    } else {
      core.sb_char(sb, ch)
      i += size
    }
  }
  return texts.done(sb)
}

# How many bytes the character has that begins at p, where n are left: 0 when
# none begins so.
fn size_at(kind, p, n) {
  b = load8(p)
  if kind == SHIFT_JIS {
    if b >= 129 and b <= 159 or b >= 224 and b <= 252 {
      return 2
    }
    return 0
  }
  if kind == PLAIN_SHIFT_JIS {
    if b >= 129 and b <= 159 or b >= 224 and b <= 234 {
      return 2
    }
    return 0
  }
  if kind == EUC_JP and b == 143 {
    return 3
  }
  if n >= 2 {
    if kind == GB_18030 {
      if load8(p + 1) >= 48 and load8(p + 1) <= 57 {
        return 4
      }
    } else if kind == EUC_KR and b == 164 {
      if load8(p + 1) == 212 {
        return 8
      }
    }
  }
  return 2
}

# The character of two or more bytes, or 0.
fn character_at(r, kind, p, size) {
  b = load8(p)
  d = load8(p + 1)
  if size == 8 {
    return syllable_at(p)
  }
  if size == 4 {
    return four_bytes(r, p)
  }
  if size == 3 {
    if d < 161 or load8(p + 2) < 161 {
      return 0
    }
    return load16(load(r + 48) + 2 * (256 * d + load8(p + 2)))
  }
  if kind == EUC_JP {
    if b == 142 {
      if d < 161 or d > 223 {
        return 0
      }
      return d + 0xFEC0
    }
    if b < 161 or d < 161 or b == 255 or d == 255 {
      return 0
    }
    return load16(load(r + 32) + 2 * shifted(b, d))
  }
  return load16(load(r + 32) + 2 * (256 * b + d))
}

# The code of Shift_JIS for two bytes of EUC-JP, and the other way round.
fn shifted(b, d) {
  row = b - 161
  first = 129 + row / 2
  if first > 159 {
    first += 64
  }
  if bit_and(row, 1) == 1 {
    return 256 * first + d - 2
  }
  if d - 161 >= 63 {
    return 256 * first + d - 96
  }
  return 256 * first + d - 97
}

fn unshifted(code) {
  first = shift_right(code, 8)
  second = bit_and(code, 255)
  if first > 159 {
    first -= 64
  }
  row = 2 * (first - 129)
  if second >= 159 {
    return 256 * (row + 162) + second + 2
  }
  if second > 127 {
    second -= 1
  }
  return 256 * (row + 161) + second + 97
}

fn four_bytes(r, p) {
  if load8(p) < 129 or load8(p + 2) < 129 or load8(p + 2) > 254 {
    return 0
  }
  if load8(p + 3) < 48 or load8(p + 3) > 57 or load8(p) == 255 {
    return 0
  }
  n = (load8(p) - 129) * 12600 + (load8(p + 1) - 48) * 1260 + (load8(p + 2) - 129) * 10 + load8(p + 3) - 48
  if n >= 189000 {
    if n - 189000 < 0x100000 {
      return n - 189000 + 65536
    }
    return 0
  }
  list = fourth(r)
  if n < load32(r + 20) {
    return load16(list + 2 * n)
  }
  return 0
}

# ---------------------------------------------------------------- Korean syllables

# EUC-KR has codes for 2,350 of the 11,172 syllables. Each other one is a sign
# for an empty place and its three letters.
fn syllable_at(p) {
  if load8(p + 2) != 164 or load8(p + 4) != 164 or load8(p + 6) != 164 {
    return 0
  }
  first = letter_place("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ", load8(p + 3))
  middle = load8(p + 5) - 191
  last = 0
  if load8(p + 7) != 212 {
    last = letter_place("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ", load8(p + 7)) + 1
    if last == 0 {
      return 0
    }
  }
  if first < 0 or middle < 0 or middle > 20 {
    return 0
  }
  return 0xAC00 + 588 * first + 28 * middle + last
}

fn letter_place(letters, b) {
  for i in 0..<texts.size(letters) {
    if texts.at(letters, i) == b - 161 + 0x3131 {
      return i
    }
  }
  return -1
}

fn put_syllable(out, ch) {
  n = ch - 0xAC00
  store16(out, 0xD4A4)
  store8(out + 2, 164)
  store8(out + 3, texts.at("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ", n / 588) - 0x3131 + 161)
  store8(out + 4, 164)
  store8(out + 5, 191 + (n mod 588) / 28)
  store8(out + 6, 164)
  last = n mod 28
  if last == 0 {
    store8(out + 7, 212)
  } else {
    store8(out + 7, texts.at("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ", last - 1) - 0x3131 + 161)
  }
  return 8
}

# ---------------------------------------------------------------- to bytes

# The address of the bytes for the n characters at p; codecs.SIZE says how
# many.
fn encode(p, n, r, way) {
  if load(r + 32) == 0 {
    build(r)
  }
  kind = load32(r + 16)
  each = 8
  if way == codecs.BACKSLASH or way == codecs.XML {
    each = 10
  }
  out = core.alloc_plain(each * n + 8)
  k = 0
  for i in 0..<n {
    ch = load32(p + 4 * i)
    if ch < 128 {
      store8(out + k, ch)
      k += 1
      continue
    }
    size = put(out + k, ch, r, kind)
    if size > 0 {
      k += size
    } else if way == codecs.ESCAPE and all_escaped(p, i, n, r, kind) {
      store8(out + k, ch - 0xDC00)
      k += 1
    } else if way == codecs.IGNORE {
      k = k
    } else if way == codecs.REPLACE {
      store8(out + k, 63)
      k += 1
    } else if way == codecs.BACKSLASH or way == codecs.XML {
      k += put_text(out + k, codecs.described(ch, way))
    } else if kind == ONE {
      codecs.fail(kinds.UNICODE_ENCODE_ERROR, r, i, end_of_wrong(p, i, n, r), "character maps to <undefined>")
    } else {
      codecs.fail(kinds.UNICODE_ENCODE_ERROR, r, i, i + 1, "illegal multibyte sequence")
    }
  }
  codecs.SIZE = k
  return out
}

# Where the characters end that have no code, from the i-th on.
fn end_of_wrong(p, i, n, r) {
  j = i + 1
  while j < n {
    ch = load32(p + 4 * j)
    if ch < 128 {
      break
    }
    if ch < 65536 {
      if load16(load(r + 40) + 2 * ch) != 0 {
        break
      }
    }
    j += 1
  }
  return j
}

# Do these all stand for bytes that were no characters?
fn all_escaped(p, i, n, r, kind) {
  end = i + 1
  if kind == ONE {
    end = end_of_wrong(p, i, n, r)
  }
  for j in i..<end {
    ch = load32(p + 4 * j)
    if ch < 0xDC80 or ch > 0xDCFF {
      return false
    }
  }
  return true
}

fn put_text(out, t) {
  n = texts.size(t)
  for i in 0..<n {
    store8(out + i, texts.at(t, i))
  }
  return n
}

# Writes one character and answers how many bytes it takes: 0 when there is
# no code for it.
fn put(out, ch, r, kind) {
  code = 0
  if ch < 65536 {
    code = load16(load(r + 40) + 2 * ch)
  }
  if code == 0 {
    if kind == EUC_JP and ch < 65536 {
      code = load16(load(r + 48) + 131072 + 2 * ch)
      if code != 0 {
        store8(out, 143)
        store8(out + 1, shift_right(code, 8))
        store8(out + 2, bit_and(code, 255))
        return 3
      }
    } else if kind == EUC_KR and ch >= 0xAC00 and ch <= 0xD7A3 {
      return put_syllable(out, ch)
    } else if kind == GB_18030 {
      return put_four(out, ch, r)
    }
    return 0
  }
  if code < 256 {
    if kind == EUC_JP and code >= 128 {
      store8(out, 142)
      store8(out + 1, code)
      return 2
    }
    store8(out, code)
    return 1
  }
  if kind == EUC_JP {
    code = unshifted(code)
  }
  store8(out, shift_right(code, 8))
  store8(out + 1, bit_and(code, 255))
  return 2
}

fn put_four(out, ch, r) {
  n = ch - 65536 + 189000
  if ch < 65536 {
    if ch >= 0xD800 and ch <= 0xDFFF {
      return 0
    }
    list = fourth(r)
    low = 0
    high = load32(r + 20) - 1
    while low < high {
      half = (low + high) / 2
      if load16(list + 2 * half) < ch {
        low = half + 1
      } else {
        high = half
      }
    }
    n = low
  }
  store8(out + 3, 48 + n mod 10)
  n = n / 10
  store8(out + 2, 129 + n mod 126)
  n = n / 126
  store8(out + 1, 48 + n mod 10)
  store8(out, 129 + n / 10)
  return 4
}

# ---------------------------------------------------------------- unicode_escape

# The text that these bytes describe with \\n, \\xe9, \\u3042 and so on; raw
# knows only \\u and \\U.
fn unescaped(p, n, raw, way) {
  code = codecs.UNICODE_ESCAPE
  if raw {
    code = codecs.RAW_UNICODE_ESCAPE
  }
  sb = core.sb_new()
  i = 0
  while i < n {
    b = load8(p + i)
    if b != 92 {
      core.sb_char(sb, b)
      i += 1
      continue
    }
    if i + 1 >= n {
      if raw {
        core.sb_char(sb, 92)
      } else {
        codecs.bad_byte(sb, p, i, 1, code, way, "\\ at end of string")
      }
      break
    }
    c = load8(p + i + 1)
    digits = 0
    if c == 117 {
      digits = 4
    } else if c == 85 {
      digits = 8
    } else if c == 120 and not raw {
      digits = 2
    }
    if digits > 0 {
      x = 0
      k = 0
      while k < digits and i + 2 + k < n {
        d = hex_digit(load8(p + i + 2 + k))
        if d < 0 {
          break
        }
        x = 16 * x + d
        k += 1
      }
      if k < digits {
        reason = "truncated \\UXXXXXXXX escape"
        if digits == 4 {
          reason = "truncated \\uXXXX escape"
        } else if digits == 2 {
          reason = "truncated \\xXX escape"
        }
        i += codecs.bad_byte(sb, p, i, 2 + k, code, way, reason)
        continue
      }
      if x > 0x10FFFF {
        reason = "illegal Unicode character"
        if raw {
          reason = "\\Uxxxxxxxx out of range"
        }
        i += codecs.bad_byte(sb, p, i, 2 + k, code, way, reason)
        continue
      }
      core.sb_char(sb, x)
      i += 2 + k
      continue
    }
    if raw {
      core.sb_char(sb, 92)
      core.sb_char(sb, c)
      i += 2
      continue
    }
    if c >= 48 and c <= 55 {
      x = c - 48
      k = 2
      while k < 4 and i + k < n {
        d = load8(p + i + k)
        if d < 48 or d > 55 {
          break
        }
        x = 8 * x + d - 48
        k += 1
      }
      core.sb_char(sb, x)
      i += k
      continue
    }
    if c == 78 {
      i += codecs.bad_byte(sb, p, i, 2, code, way, "malformed \\N character escape")
      continue
    }
    x = plain_escape(c)
    if x == -1 {
      core.sb_char(sb, 92)
      core.sb_char(sb, c)
    } else if x > 0 {
      core.sb_char(sb, x)
    }
    i += 2
  }
  return texts.done(sb)
}

# What \\c means: 0 for nothing, -1 for no such escape.
fn plain_escape(c) {
  if c == 10 {
    return 0
  }
  if c == 92 or c == 39 or c == 34 {
    return c
  }
  if c == 97 {
    return 7
  }
  if c == 98 {
    return 8
  }
  if c == 102 {
    return 12
  }
  if c == 110 {
    return 10
  }
  if c == 114 {
    return 13
  }
  if c == 116 {
    return 9
  }
  if c == 118 {
    return 11
  }
  return -1
}

fn hex_digit(c) {
  if c >= 48 and c <= 57 {
    return c - 48
  }
  if c >= 97 and c <= 102 {
    return c - 87
  }
  if c >= 65 and c <= 70 {
    return c - 55
  }
  return -1
}

fn escaped(p, n, raw) {
  sb = core.sb_new()
  for i in 0..<n {
    ch = load32(p + 4 * i)
    if raw and ch < 256 {
      core.sb_char(sb, ch)
    } else if not raw and ch >= 32 and ch < 127 and ch != 92 {
      core.sb_char(sb, ch)
    } else if ch == 92 {
      texts.add(sb, "\\\\")
    } else if ch == 10 {
      texts.add(sb, "\\n")
    } else if ch == 13 {
      texts.add(sb, "\\r")
    } else if ch == 9 {
      texts.add(sb, "\\t")
    } else {
      show.add_code(sb, ch)
    }
  }
  t = texts.done(sb)
  size = texts.size(t)
  out = core.alloc_plain(size + 8)
  put_text(out, t)
  codecs.SIZE = size
  return out
}
