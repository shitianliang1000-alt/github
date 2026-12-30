# raw
# scanf and everything else that reads text, for programs written in C.

import "../core"
import "memory"
import "number"
import "start"
import "stream"

# Where the text comes from: a file, or the address of the next byte.
var FILE = 0
var FROM = 0
# How many bytes were read.
var READ = 0
# Room for the letters of a number.
var WORD = 0
let WORD_SIZE = 512

fn next() {
  READ += 1
  if FILE != 0 {
    return stream.next(FILE)
  }
  b = load8(FROM)
  if b == 0 {
    return -1
  }
  FROM += 1
  return b
}

fn back(c) {
  READ -= 1
  if c >= 0 {
    if FILE != 0 {
      stream.back(FILE, c)
    } else {
      FROM -= 1
    }
  }
}

fn skip_space() {
  c = next()
  while number.is_space(c) {
    c = next()
  }
  back(c)
  return c
}

# Reads what the text at p says; `list` is where the addresses are.
fn scan(p, list) {
  READ = 0
  if WORD == 0 {
    WORD = core.alloc(WORD_SIZE)
  }
  done = 0
  while true {
    b = load8(p)
    p += 1
    if b == 0 {
      return done
    }
    if number.is_space(b) {
      skip_space()
    } else if b != 37 or load8(p) == 37 {
      if b == 37 {
        p += 1
        skip_space()
      }
      c = next()
      if c != b {
        back(c)
        if c < 0 and done == 0 {
          return -1
        }
        return done
      }
    } else {
      keep = 1
      if load8(p) == 42 {
        keep = 0
        p += 1
      }
      width = 0
      while number.is_digit(load8(p)) {
        width = 10 * width + load8(p) - 48
        p += 1
      }
      size = 4
      own = 0
      b = load8(p)
      if b == 109 {
        own = 1
        p += 1
        b = load8(p)
      }
      if b == 104 {
        size = 2
        p += 1
        if load8(p) == 104 {
          size = 1
          p += 1
        }
      } else {
        # l ll L q j z t
        while b == 108 or b == 76 or b == 113 or b == 106 or b == 122 or b == 116 {
          size = 8
          p += 1
          b = load8(p)
        }
      }
      b = load8(p)
      p += 1
      into = 0
      if keep == 1 {
        into = load(list)
        list += 8
      }
      if b == 110 {
        put_whole(into, size, READ)
      } else {
        result = 0
        if b == 100 or b == 105 or b == 117 or b == 120 or b == 88 or b == 111 or b == 112 {
          if b == 112 {
            size = 8
          }
          result = whole(b, width, size, into)
        } else if b == 102 or b == 70 or b == 101 or b == 69 or b == 103 or b == 71 or b == 97 or b == 65 {
          result = point(width, size, into)
        } else if b == 115 {
          result = word(width, into, own, size == 8)
        } else if b == 99 {
          result = letters(width, into, own)
        } else if b == 91 {
          # [abc], [^abc], [a-z]: the set ends at the next ].
          set = p
          if load8(p) == 94 {
            p += 1
          }
          if load8(p) == 93 {
            p += 1
          }
          while load8(p) != 93 and load8(p) != 0 {
            p += 1
          }
          result = members(set, p, width, into, own)
          if load8(p) == 93 {
            p += 1
          }
        } else {
          return done
        }
        if result < 0 {
          if done == 0 {
            return -1
          }
          return done
        }
        if result == 0 {
          return done
        }
        done += keep
      }
    }
  }
}

fn put_whole(into, size, n) {
  if into == 0 {
    return 0
  }
  if size == 8 {
    store(into, n)
  } else if size == 4 {
    store32(into, n)
  } else if size == 2 {
    store16(into, n)
  } else {
    store8(into, n)
  }
}

# These return 1 when they found something, 0 when it was something else,
# and -1 at the end.
fn whole(letter, width, size, into) {
  c = skip_space()
  if c < 0 {
    return -1
  }
  if width == 0 or width > WORD_SIZE - 2 {
    width = WORD_SIZE - 2
  }
  base = 10
  if letter == 120 or letter == 88 or letter == 112 {
    base = 16
  } else if letter == 111 {
    base = 8
  } else if letter == 105 {
    base = 0
  }
  n = 0
  c = next()
  if c == 45 or c == 43 {
    store8(WORD, c)
    n = 1
    c = next()
  }
  digits = 0
  if c == 48 and n < width and (base == 0 or base == 16) {
    store8(WORD + n, c)
    n += 1
    digits = 1
    c = next()
    if bit_or(c, 32) == 120 and n < width {
      store8(WORD + n, c)
      n += 1
      base = 16
      digits = 0
      c = next()
    } else if base == 0 {
      base = 8
    }
  }
  if base == 0 {
    base = 10
  }
  while n < width and c >= 0 and number.digit_value(c) < base {
    store8(WORD + n, c)
    n += 1
    digits += 1
    c = next()
  }
  back(c)
  if digits == 0 {
    return 0
  }
  store8(WORD + n, 0)
  signed = letter == 100 or letter == 105
  value = number.read_whole(WORD, base, signed)
  put_whole(into, size, value)
  return 1
}

fn point(width, size, into) {
  c = skip_space()
  if c < 0 {
    return -1
  }
  if width == 0 or width > WORD_SIZE - 2 {
    width = WORD_SIZE - 2
  }
  n = 0
  c = next()
  if c == 45 or c == 43 {
    store8(WORD, c)
    n = 1
    c = next()
  }
  small = bit_or(c, 32)
  if small == 105 or small == 110 {
    # inf, infinity or nan
    while n < width and c >= 0 and below(bit_or(c, 32) - 97, 26) {
      store8(WORD + n, c)
      n += 1
      c = next()
    }
  } else {
    # Digits with at most one point, and an exponent.
    seen = 0
    base = 10
    digits = 0
    while n < width and c >= 0 {
      if number.digit_value(c) < base and (base == 16 or number.is_digit(c)) {
        digits += 1
      } else if c == 46 and seen == 0 {
        seen = 1
      } else if bit_or(c, 32) == 120 and digits == 1 and seen == 0 and load8(WORD + n - 1) == 48 {
        base = 16
        digits = 0
      } else if digits > 0 and seen < 2 and (bit_or(c, 32) == 101 and base == 10 or bit_or(c, 32) == 112 and base == 16) {
        seen = 2
        base = 10
      } else if (c == 45 or c == 43) and seen == 2 and number.is_digit(load8(WORD + n - 1)) == 0 {
        seen = 2
      } else {
        break
      }
      store8(WORD + n, c)
      n += 1
      c = next()
    }
  }
  back(c)
  store8(WORD + n, 0)
  b = number.read_point(WORD)
  if number.END == 0 {
    return 0
  }
  if into != 0 {
    if size == 8 {
      store(into, b)
    } else {
      store32(into, number.to_single(b))
    }
  }
  return 1
}

# A place for letters: the program's own, or a new one that grows. The
# address of the text in it is at `into` then.
var PLACE = 0
var ROOM = 0
var OWN = 0
var COUNT = 0

fn start_letters(into, own) {
  COUNT = 0
  OWN = own
  PLACE = into
  if own == 1 and into != 0 {
    ROOM = 64
    PLACE = memory.c_malloc(ROOM)
  }
}

fn put_letter(c) {
  if PLACE != 0 {
    if OWN == 1 and COUNT == ROOM {
      ROOM = 2 * ROOM
      PLACE = memory.c_realloc(PLACE, ROOM)
    }
    store8(PLACE + COUNT, c)
  }
  COUNT += 1
}

fn end_letters(into) {
  put_letter(0)
  if OWN == 1 and into != 0 {
    store(into, PLACE)
  }
}

fn word(width, into, own, wide) {
  c = skip_space()
  if c < 0 {
    return -1
  }
  start_letters(into, own)
  c = next()
  while c >= 0 and number.is_space(c) == 0 and (width == 0 or COUNT < width) {
    put_letter(c)
    c = next()
  }
  back(c)
  end_letters(into)
  return 1
}

fn letters(width, into, own) {
  if width == 0 {
    width = 1
  }
  start_letters(into, own)
  while COUNT < width {
    c = next()
    if c < 0 {
      READ -= 1
      if COUNT == 0 {
        return -1
      }
      return 0
    }
    put_letter(c)
  }
  if OWN == 1 and into != 0 {
    store(into, PLACE)
  }
  return 1
}

fn is_member(set, end, c) {
  p = set
  other = load8(p) == 94
  if other {
    p += 1
  }
  found = 0
  first = p
  while p < end {
    if load8(p) == 45 and p > first and p + 1 < end {
      if c >= load8(p - 1) and c <= load8(p + 1) {
        found = 1
      }
    } else if load8(p) == c {
      found = 1
    }
    p += 1
  }
  return found != other
}

fn members(set, end, width, into, own) {
  c = next()
  if c < 0 {
    READ -= 1
    return -1
  }
  start_letters(into, own)
  while c >= 0 and is_member(set, end, c) and (width == 0 or COUNT < width) {
    put_letter(c)
    c = next()
  }
  back(c)
  if COUNT == 0 {
    return 0
  }
  end_letters(into)
  return 1
}

# ---------------------------------------------------------------- the functions

fn c_fscanf(f, p, list) {
  FILE = stream.about(f)
  return scan(p, list)
}

fn c_scanf(p, list) {
  return c_fscanf(1, p, list)
}

fn c_sscanf(from, p, list) {
  FILE = 0
  FROM = from
  return scan(p, list)
}

fn c_vscanf(p, list) {
  return c_fscanf(1, p, load(list + 8))
}

fn c_vfscanf(f, p, list) {
  return c_fscanf(f, p, load(list + 8))
}

fn c_vsscanf(from, p, list) {
  return c_sscanf(from, p, load(list + 8))
}

fn c_getchar() {
  return stream.next(stream.about(1))
}

fn c_getchar_unlocked() {
  return c_getchar()
}

fn c_getc(f) {
  return stream.next(stream.about(f))
}

fn c_fgetc(f) {
  return stream.next(stream.about(f))
}

fn c_ungetc(c, f) {
  if c == -1 {
    return -1
  }
  return stream.back(stream.about(f), bit_and(c, 255))
}

fn c_fgets(into, size, f) {
  f = stream.about(f)
  n = 0
  while n < size - 1 {
    c = stream.next(f)
    if c < 0 {
      if n == 0 {
        return 0
      }
      break
    }
    store8(into + n, c)
    n += 1
    if c == 10 {
      break
    }
  }
  if size > 0 {
    store8(into + n, 0)
  }
  return into
}

fn c_gets(into) {
  f = stream.about(1)
  n = 0
  c = stream.next(f)
  if c < 0 {
    return 0
  }
  while c >= 0 and c != 10 {
    store8(into + n, c)
    n += 1
    c = stream.next(f)
  }
  store8(into + n, 0)
  return into
}

fn c_getdelim(place, room, end, f) {
  f = stream.about(f)
  p = load(place)
  size = load(room)
  if p == 0 {
    size = 0
  }
  n = 0
  while true {
    c = stream.next(f)
    if c < 0 {
      if n == 0 {
        return -1
      }
      break
    }
    if n + 2 > size {
      size = 2 * size
      if size < 120 {
        size = 120
      }
      p = memory.c_realloc(p, size)
      store(place, p)
      store(room, size)
    }
    store8(p + n, c)
    n += 1
    if c == end {
      break
    }
  }
  store8(p + n, 0)
  return n
}

fn c_getline(place, room, f) {
  return c_getdelim(place, room, 10, f)
}
