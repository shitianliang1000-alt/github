# raw
# The functions of ctype.h. Those that ask return the numbers that programs
# see on Linux, where every kind has a bit of its own.

fn is_upper(c) {
  return below(c - 65, 26)
}

fn is_lower(c) {
  return below(c - 97, 26)
}

fn is_digit(c) {
  return below(c - 48, 10)
}

fn is_letter(c) {
  return below(bit_or(c, 32) - 97, 26)
}

fn c_isupper(c) {
  return 256 * is_upper(c)
}

fn c_islower(c) {
  return 512 * is_lower(c)
}

fn c_isalpha(c) {
  return 1024 * is_letter(c)
}

fn c_isdigit(c) {
  return 2048 * is_digit(c)
}

fn c_isxdigit(c) {
  return 4096 * (is_digit(c) or below(bit_or(c, 32) - 97, 6))
}

fn c_isspace(c) {
  return 8192 * (c == 32 or below(c - 9, 5))
}

fn c_isprint(c) {
  return 16384 * below(c - 32, 95)
}

fn c_isgraph(c) {
  return 32768 * below(c - 33, 94)
}

fn c_isblank(c) {
  return c == 32 or c == 9
}

fn c_iscntrl(c) {
  return 2 * (below(c, 32) or c == 127)
}

fn c_ispunct(c) {
  if below(c - 33, 94) and is_digit(c) == 0 and is_letter(c) == 0 {
    return 4
  }
  return 0
}

fn c_isalnum(c) {
  return 8 * (is_digit(c) or is_letter(c))
}

fn c_isascii(c) {
  return below(c, 128)
}

fn c_toupper(c) {
  if is_lower(c) {
    return c - 32
  }
  return c
}

fn c_tolower(c) {
  if is_upper(c) {
    return c + 32
  }
  return c
}

fn c_toascii(c) {
  return bit_and(c, 127)
}
