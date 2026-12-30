# The lexer: turns the text of a program into tokens.
#
# The tokens are kept in lists side by side, one place per token:
#   kinds  "int", "num", "text", "name", "kw", "op", "nl" (end of a line) or
#          "eof"
#   vals   the number, the name or the operator; for "num", a number that is
#          not whole, [n, d] stands for n / d; for "text", its parts:
#          ["lit", text] and ["code", source, line, col] for each {…}
#   lines, cols  where the token starts
#   starts, ends the places of its first and last characters in the text

let KEYWORDS = {
  "let": true, "var": true, "fn": true, "function": true, "return": true,
  "if": true, "else": true, "while": true, "repeat": true, "for": true,
  "in": true, "break": true, "continue": true, "true": true, "false": true,
  "nil": true, "null": true, "and": true, "or": true, "not": true,
  "needs": true, "import": true, "as": true, "mod": true, "test": true,
  "expect": true, "to": true, "then": true, "class": true, "self": true,
  "this": true, "match": true, "try": true, "catch": true, "throw": true,
  "finally": true
}

# Longest first, so that "..<" wins over "..".
let OPS3 = ["..<"]
let OPS2 = ["..", "=>", "->", "==", "!=", "<=", ">=", "+=", "-=", "*=", "/=", "&&", "||"]
let OPS1 = "+-*/^%=<>()[]\{\},.:;!@"
# Those that no longer operator starts with.
let ALONE = "()[]\{\},:;^%@"
# The usual letters of names, as the keys of a map. Others are not in ASCII.
let LETTERS = {}
for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_" {
  LETTERS[c] = true
}
# The letters after 0 for numbers in base 16, 8 and 2.
let BASES = {x: 16, X: 16, o: 8, O: 8, b: 2, B: 2}
# The largest number after the e of 1e9.
let MOST_POWER = 20000
# Some editors write it at the start of a file.
let BYTE_ORDER_MARK = 65279

fn new_tokens(file) {
  return {kinds: [], vals: [], lines: [], cols: [], starts: [], ends: [], file: file}
}

fn add(toks, kind, val, line, col, start, end) {
  push(toks.kinds, kind)
  push(toks.vals, val)
  push(toks.lines, line)
  push(toks.cols, col)
  push(toks.starts, start)
  push(toks.ends, end)
}

fn fail(file, line, message) {
  print("error[syntax]: " + message)
  print("  --> " + file + ":" + line)
  exit(1)
}

fn is_digit(c) {
  return c >= "0" and c <= "9"
}

fn is_name_start(c) {
  return has(LETTERS, c) or code_point(c) >= 128
}

fn is_name_char(c) {
  return is_name_start(c) or is_digit(c)
}

fn digit_value(c) {
  if is_digit(c) {
    return code_point(c) - 48
  }
  if c >= "a" and c <= "f" {
    return code_point(c) - 87
  }
  if c >= "A" and c <= "F" {
    return code_point(c) - 55
  }
  return 99
}

# The tokens of src. Lines and columns start at line and col (a {…}
# inside a string is read with the place where it starts).
fn tokenize(src, file, line, col) {
  toks = new_tokens(file)
  i = 1
  n = len(src)
  # The end of a line ends nothing inside ( ) and [ ], but does again inside
  # the { } of a function there. `outer` has the depths outside each {.
  depth = 0
  outer = []
  while i <= n {
    c = src[i]
    if has(LETTERS, c) or (code_point(c) >= 128 and code_point(c) != BYTE_ORDER_MARK) {
      start = i
      while i <= n and is_name_char(src[i]) {
        i += 1
      }
      word = src[start..i - 1]
      if has(KEYWORDS, word) {
        add(toks, "kw", word, line, col, start, i - 1)
      } else {
        add(toks, "name", word, line, col, start, i - 1)
      }
      col += i - start
    } else if c == "\n" {
      if depth == 0 {
        add(toks, "nl", nil, line, col, i, i)
      }
      i += 1
      line += 1
      col = 1
    } else if c == " " or c == "\t" or c == "\r" or code_point(c) == BYTE_ORDER_MARK {
      i += 1
      col += 1
    } else if c == "#" {
      while i <= n and src[i] != "\n" {
        i += 1
      }
    } else if c == "/" and i < n and src[i + 1] == "/" {
      # Not a comment: 7 // 2 must not quietly become 7.
      fail(file, line, "// is not used in Osumium")
    } else if is_digit(c) {
      start = i
      value = 0
      base = 10
      if c == "0" and i + 1 < n {
        # 0x only when such digits follow: 0x alone is 0 and a name.
        other = get(BASES, src[i + 1], 0)
        if digit_value(src[i + 2]) < other {
          base = other
          i += 2
        }
      }
      while i <= n and (src[i] == "_" or digit_value(src[i]) < base) {
        if src[i] != "_" {
          value = value * base + digit_value(src[i])
        }
        i += 1
      }
      # What the digits are divided by: 100 in 1.25.
      below = 1
      if base == 10 {
        if i < n and src[i] == "." and is_digit(src[i + 1]) {
          i += 1
          while i <= n and (src[i] == "_" or is_digit(src[i])) {
            if src[i] != "_" {
              value = value * 10 + digit_value(src[i])
              below = below * 10
            }
            i += 1
          }
        }
        # 1.5e9: only when digits follow, so that 2e is 2 and a unit.
        if i < n and (src[i] == "e" or src[i] == "E") {
          j = i + 1
          down = false
          if j < n and (src[j] == "+" or src[j] == "-") {
            down = src[j] == "-"
            j += 1
          }
          if is_digit(src[j]) {
            power = 0
            while j <= n and is_digit(src[j]) {
              power = power * 10 + digit_value(src[j])
              if power > MOST_POWER {
                fail(file, line, "the number is too large")
              }
              j += 1
            }
            if down {
              below = below * ten_to(power)
            } else {
              value = value * ten_to(power)
            }
            i = j
          }
        }
      }
      r = lowest(value, below)
      if r[2] == 1 {
        add(toks, "int", r[1], line, col, start, i - 1)
      } else {
        add(toks, "num", r, line, col, start, i - 1)
      }
      col += i - start
    } else if c == "`" {
      # `si`: a name, here for the sake of languages with a keyword si.
      start = i
      i += 1
      while i <= n and is_name_char(src[i]) {
        i += 1
      }
      if i > n or i == start + 1 or src[i] != "`" or is_digit(src[start + 1]) {
        fail(file, line, "unexpected character '`'")
      }
      add(toks, "name", src[start + 1..i - 1], line, col, start, i)
      i += 1
      col += i - start
    } else if c == "\"" or c == "'" {
      r = read_string(src, i, line, col, file)
      add(toks, "text", r.parts, line, col, i, r.i - 1)
      i = r.i
      line = r.line
      col = r.col
    } else {
      op = ""
      if c in ALONE {
        op = c
      } else if i + 2 <= n and src[i..i + 2] in OPS3 {
        op = src[i..i + 2]
      } else if i + 1 <= n and src[i..i + 1] in OPS2 {
        op = src[i..i + 1]
      } else if c in OPS1 {
        op = c
      } else {
        fail(file, line, "unexpected character '" + c + "'")
      }
      if op == "(" or op == "[" {
        depth += 1
      } else if (op == ")" or op == "]") and depth > 0 {
        depth -= 1
      } else if op == "\{" {
        push(outer, depth)
        depth = 0
      } else if op == "\}" and len(outer) > 0 {
        depth = pop(outer)
      }
      add(toks, "op", op, line, col, i, i + len(op) - 1)
      i += len(op)
      col += len(op)
    }
  }
  add(toks, "nl", nil, line, col, i, i)
  add(toks, "eof", nil, line, col, i, i)
  return toks
}

fn ten_to(power) {
  n = 1
  repeat power {
    n = n * 10
  }
  return n
}

# n / d in lowest terms: [n, d].
fn lowest(n, d) {
  a = n
  b = d
  while b != 0 {
    r = a mod b
    a = b
    b = r
  }
  if a == 1 or a == 0 {
    return [n, d]
  }
  return [n / a, d / a]
}

fn escape(e) {
  if e == "n" {
    return "\n"
  }
  if e == "t" {
    return "\t"
  }
  if e == "r" {
    return "\r"
  }
  if e == "0" {
    return from_code_point(0)
  }
  if e == "\\" or e == "\"" or e == "'" or e == "\{" or e == "\}" {
    return e
  }
  return nil
}

# The number of a character, from its digits in base 16; nil if there is no
# such character.
fn character(digits) {
  value = 0
  for d in digits {
    if digit_value(d) > 15 or value > 1114111 {
      return nil
    }
    value = value * 16 + digit_value(d)
  }
  if digits == "" or value > 1114111 or (value >= 55296 and value <= 57343) {
    return nil
  }
  return value
}

# A string from src[i] (its opening quote) to its closing quote.
# Returns {parts, i, line, col}, with i just after the closing quote.
fn read_string(src, i, line, col, file) {
  close = src[i]
  start_line = line
  n = len(src)
  i += 1
  col += 1
  parts = []
  buf = []
  done = false
  while not done {
    if i > n {
      fail(file, start_line, "unterminated string (missing " + close + ")")
    }
    c = src[i]
    if c == "\\" {
      e = ""
      if i < n {
        e = src[i + 1]
      }
      x = escape(e)
      if x != nil {
        push(buf, x)
        i += 2
        col += 2
      } else if e == "u" and i + 2 <= n and src[i + 2] == "\{" {
        j = i + 3
        while j <= n and src[j] != "\}" {
          j += 1
        }
        digits = src[i + 3..j - 1]
        value = character(digits)
        if value == nil {
          fail(file, start_line, "\\u\{" + digits + "\} is not a valid character code")
        }
        push(buf, from_code_point(value))
        col += j + 1 - i
        i = j + 1
      } else {
        push(buf, "\\" + e)
        i += 2
        col += 2
      }
    } else if c == close {
      i += 1
      col += 1
      done = true
    } else if c == "\{" and i < n and src[i + 1] == "\{" {
      push(buf, "\{")
      i += 2
      col += 2
    } else if c == "\{" {
      j = i + 1
      d = 0
      found = false
      while not found {
        if j > n {
          fail(file, line, "a \{ inside a string is never closed with \}")
        }
        ch = src[j]
        if ch == "\{" {
          d += 1
        } else if ch == "\}" {
          if d == 0 {
            found = true
          } else {
            d -= 1
          }
        } else if ch == "\"" or ch == "'" {
          j += 1
          while j <= n and src[j] != ch {
            if src[j] == "\\" {
              j += 1
            }
            j += 1
          }
        }
        if not found {
          j += 1
        }
      }
      if len(buf) > 0 {
        push(parts, ["lit", join(buf)])
        buf = []
      }
      if trim(src[i + 1..j - 1]) == "" {
        fail(file, line, "empty \{ \} in a string")
      }
      push(parts, ["code", src[i + 1..j - 1], line, col + 1])
      k = i
      while k <= j {
        if src[k] == "\n" {
          line += 1
          col = 1
        } else {
          col += 1
        }
        k += 1
      }
      i = j + 1
    } else if c == "\}" and i < n and src[i + 1] == "\}" {
      push(buf, "\}")
      i += 2
      col += 2
    } else {
      push(buf, c)
      i += 1
      if c == "\n" {
        line += 1
        col = 1
      } else {
        col += 1
      }
    }
  }
  if len(buf) > 0 or len(parts) == 0 {
    push(parts, ["lit", join(buf)])
  }
  return {parts: parts, i: i, line: line, col: col}
}
