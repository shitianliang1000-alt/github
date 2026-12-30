# raw
# printf and everything else that writes text, for programs written in C.
# See start.os for how these files work.

import "../core"
import "../decimal"
import "memory"
import "start"
import "stream"

# Where the text goes: INTO is 0 for the runtime's output, or an address with
# room for LEFT more bytes. LENGTH is how long the text is so far.
var INTO = 0
var LEFT = 0
var LENGTH = 0

# What stands between % and the letter.
var TO_LEFT = 0
var SIGN = 0
var OTHER = 0
var ZEROS = 0
var WIDTH = 0
var PLACES = 0
var SIZE = 0

# Room for the digits of a whole number: they are written from its end.
var NUMBER = 0
let NUMBER_SIZE = 88

fn put(b) {
  LENGTH += 1
  if INTO == 0 {
    core.out_byte(b)
  } else if LEFT > 0 {
    store8(INTO, b)
    INTO += 1
    LEFT -= 1
  }
}

fn repeated(b, n) {
  while n > 0 {
    put(b)
    n -= 1
  }
}

fn bytes(p, n) {
  while n > 0 {
    put(load8(p))
    p += 1
    n -= 1
  }
}

# ---------------------------------------------------------------- the format

# Writes the text at p; `list` is where the arguments are, 8 bytes each.
fn format(p, list) {
  LENGTH = 0
  if NUMBER == 0 {
    NUMBER = core.alloc(NUMBER_SIZE)
  }
  while true {
    b = load8(p)
    p += 1
    if b != 37 {
      if b == 0 {
        return LENGTH
      }
      if b == 10 {
        stream.line_ends()
      }
      put(b)
    } else {
      here = p
      TO_LEFT = 0
      SIGN = 0
      OTHER = 0
      ZEROS = 0
      WIDTH = 0
      PLACES = -1
      SIZE = 0
      b = load8(p)
      # - + space # 0 '
      while b == 45 or b == 43 or b == 32 or b == 35 or b == 48 or b == 39 {
        if b == 45 {
          TO_LEFT = 1
        } else if b == 43 {
          SIGN = 43
        } else if b == 32 {
          if SIGN == 0 {
            SIGN = 32
          }
        } else if b == 35 {
          OTHER = 1
        } else if b == 48 {
          ZEROS = 1
        }
        p += 1
        b = load8(p)
      }
      if b == 42 {
        WIDTH = extend32(load(list))
        list += 8
        if WIDTH < 0 {
          TO_LEFT = 1
          WIDTH = 0 - WIDTH
        }
        p += 1
      } else {
        while is_digit(b) {
          WIDTH = 10 * WIDTH + b - 48
          p += 1
          b = load8(p)
        }
      }
      if load8(p) == 46 {
        p += 1
        b = load8(p)
        PLACES = 0
        if b == 42 {
          PLACES = extend32(load(list))
          list += 8
          p += 1
        } else {
          while is_digit(b) {
            PLACES = 10 * PLACES + b - 48
            p += 1
            b = load8(p)
          }
        }
      }
      # How large the argument is: 1, 2, 4 (as usual) or 8 bytes.
      b = load8(p)
      SIZE = 4
      if b == 104 {
        SIZE = 2
        p += 1
        if load8(p) == 104 {
          SIZE = 1
          p += 1
        }
      } else {
        # l ll L q j z t
        while b == 108 or b == 76 or b == 113 or b == 106 or b == 122 or b == 116 {
          SIZE = 8
          p += 1
          b = load8(p)
        }
      }
      b = load8(p)
      p += 1
      if b == 100 or b == 105 {
        signed(load(list))
        list += 8
      } else if b == 115 {
        if SIZE == 8 {
          wide_text(load(list))
        } else {
          text(load(list))
        }
        list += 8
      } else if b == 99 or b == 67 {
        one(load(list), SIZE == 8 or b == 67)
        list += 8
      } else if b == 117 or b == 120 or b == 88 or b == 111 {
        unsigned(cut(load(list)), b)
        list += 8
      } else if b == 102 or b == 70 or b == 101 or b == 69 or b == 103 or b == 71 or b == 97 or b == 65 {
        point(load(list), b)
        list += 8
      } else if b == 112 {
        address(load(list))
        list += 8
      } else if b == 37 {
        put(37)
      } else if b == 110 {
        store32(load(list), LENGTH)
        list += 8
      } else if b == 109 {
        core_text(start.error_text(load32(start.ERRNO)))
      } else if b == 83 {
        wide_text(load(list))
        list += 8
      } else {
        # Nobody knows what this means: it is shown as it is.
        put(37)
        if b == 0 {
          return LENGTH
        }
        p = here
      }
    }
  }
}

fn is_digit(b) {
  return b >= 48 and b <= 57
}

# A number of the size that the format says, without a sign.
fn cut(n) {
  if SIZE == 8 {
    return n
  }
  if SIZE == 4 {
    return bit_and(n, 4294967295)
  }
  if SIZE == 2 {
    return bit_and(n, 65535)
  }
  return bit_and(n, 255)
}

fn signed(n) {
  if SIZE == 4 {
    n = extend32(n)
  } else if SIZE == 2 {
    n = extend16(n)
  } else if SIZE == 1 {
    n = extend8(n)
  }
  sign = SIGN
  if n < 0 {
    sign = 45
    n = 0 - n
  }
  whole(n, 10, 0, sign, 0)
}

fn unsigned(n, letter) {
  if letter == 117 {
    whole(n, 10, 0, 0, 0)
  } else if letter == 111 {
    whole(n, 8, 0, 0, 0)
  } else {
    before = 0
    if OTHER == 1 and n != 0 {
      before = letter
    }
    whole(n, 16, letter - 33, 0, before)
  }
}

# A whole number without a sign: `letters` is what to add to a digit from 10
# on (87 for a: 87 + 10 = 97), `sign` comes before it, or 0 and the letter `before`.
fn whole(n, base, letters, sign, before) {
  end = NUMBER + NUMBER_SIZE
  p = end
  if n < 0 {
    # It is above 2^63: once with the slower division.
    p -= 1
    digit = remainder_u(n, base)
    if digit > 9 {
      digit += letters - 48
    }
    store8(p, 48 + digit)
    n = divide_u(n, base)
  }
  while n > 0 {
    p -= 1
    if base == 10 {
      next = n / 10
      digit = n - 10 * next
      n = next
    } else {
      digit = bit_and(n, base - 1)
      if digit > 9 {
        digit += letters - 48
      }
      n = shift_right(n, 3 + (base == 16))
    }
    store8(p, 48 + digit)
  }
  size = end - p
  # At least so many digits: one, or as many as the format says.
  least = PLACES
  if least < 0 {
    least = 1
  }
  if base == 8 and OTHER == 1 and size >= least {
    least = size + 1
    if size == 0 {
      least = 1
    }
  }
  zeros = 0
  if least > size {
    zeros = least - size
  }
  all = size + zeros + (sign != 0) + 2 * (before != 0)
  if ZEROS == 1 and TO_LEFT == 0 and PLACES < 0 and WIDTH > all {
    zeros += WIDTH - all
    all = WIDTH
  }
  if TO_LEFT == 0 {
    repeated(32, WIDTH - all)
  }
  if sign != 0 {
    put(sign)
  }
  if before != 0 {
    put(48)
    put(before)
  }
  repeated(48, zeros)
  bytes(p, size)
  if TO_LEFT == 1 {
    repeated(32, WIDTH - all)
  }
}

fn text(p) {
  if p == 0 {
    # What glibc shows.
    if PLACES >= 0 and PLACES < 6 {
      padded(0, 0)
      return 0
    }
    shown = "(null)"
    if TO_LEFT == 0 {
      repeated(32, WIDTH - 6)
    }
    core_text(shown)
    if TO_LEFT == 1 {
      repeated(32, WIDTH - 6)
    }
    return 0
  }
  n = 0
  while n != PLACES and load8(p + n) != 0 {
    if load8(p + n) == 10 {
      stream.line_ends()
    }
    n += 1
  }
  padded(p, n)
}

fn padded(p, n) {
  if TO_LEFT == 0 {
    repeated(32, WIDTH - n)
  }
  bytes(p, n)
  if TO_LEFT == 1 {
    repeated(32, WIDTH - n)
  }
}

# A text of the runtime.
fn core_text(t) {
  for i in 0..<core.tlen(t) {
    put(core.tchar(t, i))
  }
}

fn one(c, is_wide) {
  n = 1
  if is_wide {
    n = utf8_size(c)
  }
  if TO_LEFT == 0 {
    repeated(32, WIDTH - n)
  }
  if is_wide {
    utf8(c)
  } else {
    if bit_and(c, 255) == 10 {
      stream.line_ends()
    }
    put(bit_and(c, 255))
  }
  if TO_LEFT == 1 {
    repeated(32, WIDTH - n)
  }
}

fn utf8_size(c) {
  if c < 128 {
    return 1
  }
  if c < 2048 {
    return 2
  }
  if c < 65536 {
    return 3
  }
  return 4
}

fn utf8(c) {
  if c < 128 {
    put(c)
  } else if c < 2048 {
    put(192 + shift_right(c, 6))
    put(128 + bit_and(c, 63))
  } else if c < 65536 {
    put(224 + shift_right(c, 12))
    put(128 + bit_and(shift_right(c, 6), 63))
    put(128 + bit_and(c, 63))
  } else {
    put(240 + shift_right(c, 18))
    put(128 + bit_and(shift_right(c, 12), 63))
    put(128 + bit_and(shift_right(c, 6), 63))
    put(128 + bit_and(c, 63))
  }
}

# A text of letters with 4 bytes each.
fn wide_text(p) {
  if p == 0 {
    text(0)
    return 0
  }
  n = 0
  count = 0
  while load32(p + 4 * count) != 0 and (PLACES < 0 or n + utf8_size(load32(p + 4 * count)) <= PLACES) {
    n += utf8_size(load32(p + 4 * count))
    count += 1
  }
  if TO_LEFT == 0 {
    repeated(32, WIDTH - n)
  }
  for i in 0..<count {
    utf8(load32(p + 4 * i))
  }
  if TO_LEFT == 1 {
    repeated(32, WIDTH - n)
  }
}

fn address(p) {
  if p == 0 {
    if TO_LEFT == 0 {
      repeated(32, WIDTH - 5)
    }
    core_text("(nil)")
    if TO_LEFT == 1 {
      repeated(32, WIDTH - 5)
    }
    return 0
  }
  whole(p, 16, 87, SIGN, 120)
}

# ---------------------------------------------------------------- numbers with a point

let ALL_BUT_SIGN = 0x7FFFFFFFFFFFFFFF
let INFINITE = 0x7FF0000000000000
let TWO_52 = 4503599627370496

fn point(b, letter) {
  sign = SIGN
  if b < 0 {
    sign = 45
    b = bit_and(b, ALL_BUT_SIGN)
  }
  capital = letter < 97
  kind = bit_or(letter, 32)
  if b >= INFINITE {
    n = 3 + (sign != 0)
    if TO_LEFT == 0 {
      repeated(32, WIDTH - n)
    }
    if sign != 0 {
      put(sign)
    }
    if b > INFINITE {
      if capital {
        core_text("NAN")
      } else {
        core_text("nan")
      }
    } else if capital {
      core_text("INF")
    } else {
      core_text("inf")
    }
    if TO_LEFT == 1 {
      repeated(32, WIDTH - n)
    }
    return 0
  }
  if kind == 97 {
    in_base_16(b, sign, letter)
    return 0
  }
  places = PLACES
  if places < 0 {
    places = 6
  }
  if kind == 102 {
    known = places
    if known > 1080 {
      known = 1080
    }
    decimal.fixed(b, known)
    fixed(sign, places)
  } else if kind == 101 {
    known = places
    if known > 1080 {
      known = 1080
    }
    decimal.exact(b, known + 1)
    with_power(sign, places, letter)
  } else {
    # %g: the shorter way, without the zeros at the end.
    if places == 0 {
      places = 1
    }
    known = places
    if known > 1080 {
      known = 1080
    }
    decimal.exact(b, known)
    power = decimal.POINT - 1
    if b == 0 {
      power = 0
    }
    if OTHER == 0 {
      # Only the digits up to the last one that is not 0.
      n = decimal.COUNT
      while n > 0 and decimal.digit(n - 1) == 0 {
        n -= 1
      }
      if n == 0 {
        n = 1
      }
      if places > n {
        places = n
      }
      if power >= -4 and power < g_places() {
        if places <= power {
          places = power + 1
        }
        fixed(sign, places - 1 - power)
      } else {
        with_power(sign, places - 1, letter - 2)
      }
    } else if power >= -4 and power < places {
      fixed(sign, places - 1 - power)
    } else {
      with_power(sign, places - 1, letter - 2)
    }
  }
}

fn g_places() {
  if PLACES < 0 {
    return 6
  }
  if PLACES == 0 {
    return 1
  }
  return PLACES
}

# The digits of decimal.os as 123.45
fn fixed(sign, places) {
  before = decimal.POINT
  if before < 1 or decimal.COUNT == 0 {
    before = 1
  }
  n = before + places + (places > 0 or OTHER == 1) + (sign != 0)
  zeros = start_number(n, sign)
  if decimal.POINT < 1 or decimal.COUNT == 0 {
    put(48)
  } else {
    for i in 0..<before {
      put(48 + decimal.digit(i))
    }
  }
  if places > 0 or OTHER == 1 {
    put(46)
  }
  for i in 0..<places {
    put(48 + decimal.digit(decimal.POINT + i))
  }
  end_number(n)
}

# The same as 1.2345e+02
fn with_power(sign, places, letter) {
  power = decimal.POINT - 1
  if decimal.COUNT == 0 {
    power = 0
  }
  power_sign = 43
  if power < 0 {
    power_sign = 45
    power = 0 - power
  }
  n = 1 + places + (places > 0 or OTHER == 1) + (sign != 0) + 4 + (power > 99)
  start_number(n, sign)
  put(48 + decimal.digit(0))
  if places > 0 or OTHER == 1 {
    put(46)
  }
  for i in 1..places {
    put(48 + decimal.digit(i))
  }
  put(letter)
  put(power_sign)
  if power > 99 {
    put(48 + power / 100)
    power = power mod 100
  }
  put(48 + power / 10)
  put(48 + power mod 10)
  end_number(n)
}

# What comes before a number that takes n places, with its sign.
fn start_number(n, sign) {
  if TO_LEFT == 0 and ZEROS == 0 {
    repeated(32, WIDTH - n)
  }
  if sign != 0 {
    put(sign)
  }
  if TO_LEFT == 0 and ZEROS == 1 {
    repeated(48, WIDTH - n)
  }
}

fn end_number(n) {
  if TO_LEFT == 1 {
    repeated(32, WIDTH - n)
  }
}

# %a: 0x1.8p+1
fn in_base_16(b, sign, letter) {
  power = shift_right(b, 52) - 1023
  m = bit_and(b, TWO_52 - 1)
  first = 1
  if power == -1023 {
    first = 0
    power = -1022
    if m == 0 {
      power = 0
    }
  }
  places = PLACES
  if places < 0 {
    # As many as it needs.
    places = 13
    while places > 0 and bit_and(shift_right(m, 52 - 4 * places), 15) == 0 {
      places -= 1
    }
  } else if places < 13 {
    m += first * TWO_52
    cut_off = 52 - 4 * places
    rest = bit_and(m, shift_left(1, cut_off) - 1)
    half = shift_left(1, cut_off - 1)
    m = shift_right(m, cut_off)
    if rest > half or rest == half and bit_and(m, 1) == 1 {
      m += 1
    }
    m = shift_left(m, cut_off)
    first = shift_right(m, 52)
    m = bit_and(m, TWO_52 - 1)
  }
  power_sign = 43
  if power < 0 {
    power_sign = 45
    power = 0 - power
  }
  digits = 1 + (power > 9) + (power > 99) + (power > 999)
  n = 3 + places + (places > 0 or OTHER == 1) + (sign != 0) + 2 + digits
  if TO_LEFT == 0 and ZEROS == 0 {
    repeated(32, WIDTH - n)
  }
  if sign != 0 {
    put(sign)
  }
  put(48)
  put(letter + 23)
  if TO_LEFT == 0 and ZEROS == 1 {
    repeated(48, WIDTH - n)
  }
  put(48 + first)
  if places > 0 or OTHER == 1 {
    put(46)
  }
  for i in 1..places {
    digit = 0
    if i <= 13 {
      digit = bit_and(shift_right(m, 52 - 4 * i), 15)
    }
    if digit > 9 {
      put(letter + digit - 10)
    } else {
      put(48 + digit)
    }
  }
  put(letter + 15)
  put(power_sign)
  ten = 1
  repeat digits - 1 {
    ten = ten * 10
  }
  while ten > 0 {
    put(48 + power / ten mod 10)
    ten = ten / 10
  }
  end_number(n)
}

# ---------------------------------------------------------------- the functions

fn c_printf(p, list) {
  return c_fprintf(2, p, list)
}

fn c_fprintf(f, p, list) {
  if stream.write_to(f) == 0 {
    return -1
  }
  INTO = 0
  n = format(p, list)
  stream.written(f)
  return n
}

fn c_vprintf(p, list) {
  return c_fprintf(2, p, load(list + 8))
}

fn c_vfprintf(f, p, list) {
  return c_fprintf(f, p, load(list + 8))
}

fn c_sprintf(into, p, list) {
  return c_snprintf(into, 1152921504606846976, p, list)
}

fn c_vsprintf(into, p, list) {
  return c_snprintf(into, 1152921504606846976, p, load(list + 8))
}

fn c_snprintf(into, size, p, list) {
  if size == 0 {
    INTO = 1
    LEFT = 0
  } else {
    INTO = into
    LEFT = size - 1
  }
  n = format(p, list)
  if size != 0 {
    store8(INTO, 0)
  }
  INTO = 0
  return n
}

fn c_vsnprintf(into, size, p, list) {
  return c_snprintf(into, size, p, load(list + 8))
}

fn c_asprintf(into, p, list) {
  n = c_snprintf(0, 0, p, list)
  text_at = memory.c_malloc(n + 1)
  store(into, text_at)
  return c_snprintf(text_at, n + 1, p, list)
}

fn c_vasprintf(into, p, list) {
  return c_asprintf(into, p, load(list + 8))
}

fn c_dprintf(fd, p, list) {
  core.out_to(fd)
  INTO = 0
  n = format(p, list)
  core.out_flush()
  return n
}

fn c_puts(p) {
  if c_fputs(p, 2) < 0 {
    return -1
  }
  return c_fputc(10, 2)
}

fn c_fputs(p, f) {
  if stream.write_to(f) == 0 {
    return -1
  }
  b = load8(p)
  while b != 0 {
    if b == 10 {
      stream.line_ends()
    }
    core.out_byte(b)
    p += 1
    b = load8(p)
  }
  stream.written(f)
  return 1
}

fn c_putchar(c) {
  return c_fputc(c, 2)
}

fn c_putchar_unlocked(c) {
  return c_fputc(c, 2)
}

fn c_putc(c, f) {
  return c_fputc(c, f)
}

fn c_fputc(c, f) {
  if stream.write_to(f) == 0 {
    return -1
  }
  c = bit_and(c, 255)
  core.out_byte(c)
  if c == 10 {
    stream.line_ends()
  }
  stream.written(f)
  return c
}

fn c_perror(p) {
  number = load32(start.ERRNO)
  stream.write_to(3)
  if p != 0 and load8(p) != 0 {
    start.out_string(p)
    core.out_text(": ")
  }
  core.out_text(start.error_text(number))
  core.out_byte(10)
  stream.written(3)
}
