# raw
# json_parse and json_text. Numbers are read exactly: 0.1 is one tenth.

import "core"
import "numbers"

# How many lists and maps may be inside each other.
let MOST_DEPTH = 512

# ---------------------------------------------------------------- reading

# The text that is read, how long it is, how far it has been read, and in how
# many lists and maps this is.
var TEXT = 0
var SIZE = 0
var AT = 0
var DEPTH = 0

fn b_json_parse(text) {
  core.want_text(text, 1, named("json_parse"))
  TEXT = text
  SIZE = core.tlen(text)
  AT = 0
  DEPTH = 0
  # A byte order mark.
  if next() == 65279 {
    AT = 1
  }
  v = value()
  if after_spaces() != 0 {
    wrong(AT, said("extra characters after the value"))
  }
  return v
}

fn wrong(i, why) {
  t = said("invalid JSON (near character \{}): \{}")
  core.fail(said("type"), core.say2(t, core.int_text(i + 1), why), 0)
}

# The next character, or 0 at the end.
fn next() {
  if AT < SIZE {
    return core.tchar(TEXT, AT)
  }
  return 0
}

fn after_spaces() {
  c = next()
  while c == 32 or c == 10 or c == 13 or c == 9 {
    AT += 1
    c = next()
  }
  return c
}

fn value() {
  c = after_spaces()
  if DEPTH > MOST_DEPTH {
    wrong(AT, said("nesting too deep"))
  }
  if c == 34 {
    return text_value()
  } else if c == 123 {
    return map_value()
  } else if c == 91 {
    return list_value()
  } else if c == 45 or core.is_digit(c) {
    return number_value()
  } else if c == 116 {
    return word_value("true", core.TRUE)
  } else if c == 102 {
    return word_value("false", core.FALSE)
  } else if c == 110 {
    return word_value("null", core.NIL)
  } else if AT == SIZE {
    wrong(AT, said("unexpected end"))
  }
  wrong(AT, said("unexpected character"))
}

fn word_value(word, v) {
  for i in 0..<core.tlen(word) {
    if AT + i >= SIZE or core.tchar(TEXT, AT + i) != core.tchar(word, i) {
      wrong(AT, said("unexpected word"))
    }
  }
  AT += core.tlen(word)
  return v
}

fn list_value() {
  l = core.list_new(4)
  AT += 1
  if after_spaces() == 93 {
    AT += 1
    return l
  }
  DEPTH += 1
  while true {
    core.lpush(l, value())
    c = after_spaces()
    AT += 1
    if c == 93 {
      DEPTH -= 1
      return l
    }
    if c != 44 {
      wrong(AT - 1, said("expected ',' or ']'"))
    }
  }
}

fn map_value() {
  m = core.map_new()
  AT += 1
  if after_spaces() == 125 {
    AT += 1
    return m
  }
  DEPTH += 1
  while true {
    if after_spaces() != 34 {
      wrong(AT, said("expected a string key"))
    }
    key = text_value()
    if after_spaces() != 58 {
      wrong(AT, said("expected ':'"))
    }
    AT += 1
    core.map_set(m, key, value())
    c = after_spaces()
    AT += 1
    if c == 125 {
      DEPTH -= 1
      return m
    }
    if c != 44 {
      # Messages write a } twice.
      wrong(AT - 1, core.say1(said("expected ',' or '\}\}'"), 0))
    }
  }
}

fn text_value() {
  AT += 1
  start = AT
  c = to_mark()
  if c == 34 {
    AT += 1
    return core.text_part(TEXT, start, AT - 1 - start)
  }
  sb = core.sb_new()
  while true {
    core.sb_chars(sb, core.chars_at(TEXT, start), AT - start)
    if AT == SIZE {
      wrong(AT, said("unterminated string"))
    }
    AT += 1
    if c == 34 {
      return core.sb_done(sb)
    }
    core.sb_char(sb, escaped())
    start = AT
    c = to_mark()
  }
}

# Goes on to the next " or \, which is returned, or to the end.
fn to_mark() {
  while AT < SIZE {
    c = core.tchar(TEXT, AT)
    if c == 34 or c == 92 {
      return c
    }
    AT += 1
  }
  return 0
}

# The character that is written after a \.
fn escaped() {
  c = next()
  AT += 1
  if c == 34 or c == 92 or c == 47 {
    return c
  } else if c == 110 {
    return 10
  } else if c == 116 {
    return 9
  } else if c == 114 {
    return 13
  } else if c == 98 {
    return 8
  } else if c == 102 {
    return 12
  } else if c == 117 {
    return character()
  } else if AT > SIZE {
    wrong(SIZE, said("unexpected end"))
  }
  wrong(AT - 1, said("invalid escape"))
}

# The one with the number after \u. Numbers above 65535 are written as two,
# from 0xD800 and from 0xDC00; one of them alone means nothing.
fn character() {
  n = four_digits()
  if n < 55296 or n > 57343 {
    return n
  }
  if n < 56320 and next() == 92 and AT + 1 < SIZE and core.tchar(TEXT, AT + 1) == 117 {
    before = AT
    AT += 2
    more = four_digits()
    if more >= 56320 and more <= 57343 {
      return 65536 + 1024 * (n - 55296) + more - 56320
    }
    AT = before
  }
  return 65533
}

fn four_digits() {
  n = 0
  for i in 0..<4 {
    c = bit_or(next(), 32)
    if core.is_digit(c) {
      n = 16 * n + c - 48
    } else if c >= 97 and c <= 102 {
      n = 16 * n + c - 87
    } else {
      wrong(AT - i, said("expected 4 hex digits"))
    }
    AT += 1
  }
  return n
}

fn number_value() {
  start = AT
  if next() == 45 {
    AT += 1
  }
  first = AT
  n = digits()
  good = AT > first and (AT == first + 1 or core.tchar(TEXT, first) != 48)
  c = next()
  if good and AT - first <= 18 and not in_number(c) {
    if first > start {
      n = 0 - n
    }
    return core.small(n)
  }
  if c == 46 {
    AT += 1
    first = AT
    digits()
    good = good and AT > first
    c = next()
  }
  if c == 101 or c == 69 {
    AT += 1
    if next() == 43 or next() == 45 {
      AT += 1
    }
    first = AT
    digits()
    good = good and AT > first
  }
  v = core.NIL
  if good and not in_number(next()) {
    v = numbers.rt_plain(core.text_part(TEXT, start, AT - start))
  }
  if v == core.NIL {
    wrong(start, said("invalid number"))
  }
  return v
}

# Goes on to the end of some digits. Returns their number, if it is not too
# large.
fn digits() {
  n = 0
  c = next()
  while core.is_digit(c) {
    n = 10 * n + c - 48
    AT += 1
    c = next()
  }
  return n
}

fn in_number(c) {
  return core.is_digit(c) or c == 46 or c == 101 or c == 69 or c == 43 or c == 45
}

# ---------------------------------------------------------------- writing

# How many spaces each level has before it, or -1 when all is on one line.
var INDENT = -1

fn b_json_text(v) {
  INDENT = -1
  return written(v)
}

# With line breaks: `indent` is how many spaces each level has, or true.
fn b_json_text_with(v, indent) {
  if indent == core.FALSE {
    INDENT = -1
  } else if indent == core.TRUE {
    INDENT = 2
  } else {
    INDENT = core.want_int(indent, 2, named("json_text"))
    if INDENT < 0 {
      INDENT = 0
    } else if INDENT > 16 {
      INDENT = 16
    }
  }
  return written(v)
}

fn written(v) {
  sb = core.sb_new()
  write(sb, v, 0)
  return core.sb_done(sb)
}

fn new_line(sb, level) {
  if INDENT >= 0 {
    core.sb_char(sb, 10)
    for i in 0..<INDENT * level {
      core.sb_char(sb, 32)
    }
  }
}

fn write(sb, v, level) {
  if level > MOST_DEPTH {
    core.fail(said("limit"), said("too deeply nested for JSON"), 0)
  }
  if core.is_text(v) {
    write_text(sb, v)
    return 0
  } else if core.is_number(v) {
    if core.is_float(v) and not numbers.is_finite(numbers.bits_of(v)) {
      core.sb_text(sb, "null")
    } else {
      core.sb_text(sb, numbers.rt_for_files(v))
    }
    return 0
  } else if v == core.NIL {
    core.sb_text(sb, "null")
    return 0
  } else if v == core.TRUE {
    core.sb_text(sb, "true")
    return 0
  } else if v == core.FALSE {
    core.sb_text(sb, "false")
    return 0
  }
  if AMOUNTS == 1 {
    if core.is_amount(v) {
      write_text(sb, amounts.for_files(v))
      return 0
    }
  }
  if DATES == 1 {
    if core.is_date(v) {
      write_text(sb, core.show(v))
      return 0
    }
  }
  if CLASSES == 1 {
    if core.is_obj(v, core.T_OBJECT) {
      v = core.object_fields(v)
    }
  }
  v = core.as_list(v)
  open = 91
  if core.is_map(v) {
    open = 123
  } else if not core.is_list(v) {
    core.fail(said("type"), said("functions cannot be turned into JSON"), 0)
  }
  core.sb_char(sb, open)
  n = load32(v + 4)
  for i in 0..<n {
    if i > 0 {
      core.sb_char(sb, 44)
    }
    new_line(sb, level + 1)
    if open == 91 {
      write(sb, core.lget(v, i), level + 1)
    } else {
      write_text(sb, core.mkey(v, i))
      core.sb_char(sb, 58)
      if INDENT >= 0 {
        core.sb_char(sb, 32)
      }
      write(sb, core.mvalue(v, i), level + 1)
    }
  }
  if n > 0 {
    new_line(sb, level)
  }
  # ] and } come two places after [ and {.
  core.sb_char(sb, open + 2)
  return 0
}

fn write_text(sb, t) {
  core.sb_char(sb, 34)
  for i in 0..<core.tlen(t) {
    c = core.tchar(t, i)
    if c == 34 or c == 92 {
      core.sb_char(sb, 92)
      core.sb_char(sb, c)
    } else if c >= 32 {
      core.sb_char(sb, c)
    } else if c == 10 {
      core.sb_text(sb, "\\n")
    } else if c == 13 {
      core.sb_text(sb, "\\r")
    } else if c == 9 {
      core.sb_text(sb, "\\t")
    } else {
      core.sb_text(sb, "\\u00")
      core.sb_char(sb, 48 + c / 16)
      core.sb_char(sb, digit(c mod 16))
    }
  }
  core.sb_char(sb, 34)
}

fn digit(n) {
  if n > 9 {
    return 87 + n
  }
  return 48 + n
}
