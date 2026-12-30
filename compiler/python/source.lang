# Reading a program written in Python: its tokens.
#
# A token is a map:
#   k     its kind: name, num, str, bytes; newline, indent, dedent, end; for
#         words of the language and signs the word or sign itself; bad for the
#         place where something is wrong. An f-string is several tokens:
#         fstart, then text (ftext) and { … }, then fend.
#   v     its text; for str, bytes and ftext what is between the quotes
#   line, col, end_line, end_col
#         where it is: lines from 1, columns from 0, the end is after it
#   more  for str, bytes and fstart {raw, quotes: 1 or 3}, otherwise nil
#   level how many brackets are open after it
#
# The state `s` is shared by all parts of the Python compiler:
#   path, name    the file, and what messages call it
#   lines         the text of each line
#   notes, noted  warnings that are still to be shown, and all of them
#   speak         the language of the explanations
#   tell          what writes the messages

import "../../language/letters"
import "messages"

let WORDS = {
  False: "False", None: "None", True: "True", "and": "and", "as": "as",
  "assert": "assert", "async": "async", "await": "await", "break": "break",
  "class": "class", "continue": "continue", "def": "def", "del": "del",
  "elif": "elif", "else": "else", "except": "except", "finally": "finally",
  "for": "for", "from": "from", "global": "global", "if": "if",
  "import": "import", "in": "in", "is": "is", "lambda": "lambda",
  "nonlocal": "nonlocal", "not": "not", "or": "or", "pass": "pass",
  "raise": "raise", "return": "return", "try": "try", "while": "while",
  "with": "with", "yield": "yield"
}
let SIGNS = {
  "(": "(", ")": ")", "[": "[", "]": "]", "\{": "\{", "}": "}", ":": ":",
  ",": ",", ";": ";", "+": "+", "-": "-", "*": "*", "/": "/", "|": "|",
  "&": "&", "<": "<", ">": ">", "=": "=", ".": ".", "%": "%", "~": "~",
  "^": "^", "@": "@", "!": "!", "==": "==", "!=": "!=", "<=": "<=",
  ">=": ">=", "<<": "<<", ">>": ">>", "**": "**", "+=": "+=", "-=": "-=",
  "*=": "*=", "/=": "/=", "%=": "%=", "&=": "&=", "|=": "|=", "^=": "^=",
  "//": "//", "@=": "@=", "->": "->", ":=": ":=",
  "<<=": "<<=", ">>=": ">>=", "**=": "**=", "//=": "//=", "...": "..."
}
let CLOSES = {"(": ")", "[": "]", "\{": "}"}

fn new_state(path, name) {
  return {path: path, name: name, lines: [], notes: [], noted: {}, speak: "en", tell: print}
}

# ---------------------------------------------------------------- problems

# Something is wrong with the program from one place to another: shows it
# the way Python does, and ends.
fn wrong(s, kind, text, line, col, end_line, end_col) {
  messages.show(s, {
    kind: kind, text: text, line: line, col: col, end_line: end_line, end_col: end_col
  })
  exit(1)
}

# The same for a token.
fn wrong_at(s, t, text) {
  wrong(s, "SyntaxError", text, t.line, t.col, t.end_line, t.end_col)
}

# Something that Python warns of. It is told when the program was read, or
# when something is wrong after it: `at` is the number of the token.
fn note(s, at, line, text) {
  if not has(s.noted, line + text) {
    s.noted[line + text] = true
    push(s.notes, {at: at, line: line, text: text})
  }
}

# Tells the notes about what is in front of the token `at`.
fn tell_notes(s, at) {
  tell = s.tell
  for x in sorted(s.notes, x => x.line * 1000000 + x.at) {
    if x.at <= at {
      tell(s.name + ":" + x.line + ": SyntaxWarning: " + x.text + "\n  " + trim(s.lines[x.line]))
    }
  }
  s.notes = []
}

# ---------------------------------------------------------------- tokens

fn is_digit(c) {
  return c >= 48 and c <= 57
}

fn starts_name(c) {
  if c < 128 {
    return c >= 97 and c <= 122 or c >= 65 and c <= 90 or c == 95
  }
  return letters.is_letter(c) or is_wide(c) or c == 0x2118 or c == 0x212E
}

fn goes_on(c) {
  if c < 128 {
    return c >= 97 and c <= 122 or c >= 65 and c <= 90 or c == 95 or is_digit(c)
  }
  return (starts_name(c) or letters.is_number(c) and c < 0xFF00 or c >= 0xFF10 and c <= 0xFF19
    or is_mark(c) or c == 0xB7 or c == 0x387 or c == 0x203F or c == 0x2040 or c == 0xFF3F)
}

# Letters of the wide kind (ａ), which are the same as the usual ones in a
# name.
fn is_wide(c) {
  return c >= 0xFF21 and c <= 0xFF3A or c >= 0xFF41 and c <= 0xFF5A
}

# Signs that belong to the letter before them.
fn is_mark(c) {
  return (c >= 0x300 and c <= 0x36F or c >= 0x483 and c <= 0x487 or c >= 0x591 and c <= 0x5C7
    or c >= 0x610 and c <= 0x61A or c >= 0x64B and c <= 0x669 or c == 0x670
    or c >= 0x900 and c <= 0xDFF and not letters.is_letter(c) and not letters.is_number(c)
    or c >= 0xE31 and c <= 0xE4E or c >= 0xEB1 and c <= 0xECD
    or c >= 0x102B and c <= 0x103E or c >= 0x17B4 and c <= 0x17D3
    or c >= 0x1AB0 and c <= 0x1AFF or c >= 0x1DC0 and c <= 0x1DFF
    or c >= 0x20D0 and c <= 0x20F0 or c == 0x3099 or c == 0x309A
    or c >= 0xFE00 and c <= 0xFE0F or c >= 0xFE20 and c <= 0xFE2F
    or c >= 0xE0100 and c <= 0xE01EF)
}

fn new_token(k, v, line, col, end_line, end_col) {
  return {
    k: k, v: v, line: line, col: col, end_line: end_line, end_col: end_col, more: nil, level: 0
  }
}

# The tokens of the program. The last one is of kind end, or bad: then
# something is wrong there that has nothing to do with the grammar, and
# x.bad says what.
fn tokens(s, text) {
  if contains(text, "\r") {
    text = replace(replace(text, "\r\n", "\n"), "\r", "\n")
  }
  s.lines = split(text, "\n")
  cs = []
  for ch in text {
    push(cs, code_point(ch))
  }
  x = {
    s: s, text: text, cs: cs, size: len(cs), found: [], bad: nil,
    # Where this is: the character, its line, the one before the line's first,
    # and the one before the first that Python has in its hands: it takes the
    # next line to them as long as it is in a token.
    i: 1, line: 1, base: 0, held: 0,
    # The brackets that are open: {sign, line, col}, the f-strings that this
    # is inside of: {quote, quotes}, and how far the open blocks are moved in.
    open: [], inside: [], marks: [0], tabs: [0]
  }
  repeat 4 {
    push(cs, 0)
  }
  lex(x, nil)
  return x
}

# Adds a token that starts at character `from` of this line and goes to the
# one before x.i.
fn add(x, k, v, from) {
  t = new_token(k, v, x.line, from - x.base - 1, x.line, x.i - x.base - 1)
  t.level = len(x.open)
  push(x.found, t)
  return t
}

# Something is wrong that the grammar cannot tell. The first one counts. If
# there is also something in front of it that does not fit the grammar, it
# is said when `wins` is "always" and not when it is "weak" or "never" (in
# an f-string).
fn stop(x, kind, text, line, col, weak = false) {
  if x.bad == nil {
    wins = "always"
    if len(x.inside) > 0 {
      wins = "never"
    } else if weak {
      wins = "weak"
    }
    x.bad = {
      kind: kind, text: text, line: line, col: col, end_line: line, end_col: col + 1, wins: wins
    }
  }
  push(x.found, new_token("bad", "", line, col, line, col + 1))
  x.i = x.size + 1
}

# At the character before x.i.
fn stop_here(x, text) {
  stop(x, "SyntaxError", text, x.line, x.i - x.base - 2)
}

# Reads tokens to the end of the program, or inside of an f-string to the
# end of the part in \{ }: `field` is how many brackets are open there, with
# this one.
fn lex(x, field) {
  cs = x.cs
  # Whether a line starts here, and where the comment before its end is.
  fresh = field == nil
  comment = 0
  while x.bad == nil {
    if fresh {
      fresh = false
      comment = 0
      if not indent(x) {
        break
      }
    }
    i = x.i
    c = cs[i]
    while c == 32 or c == 9 or c == 12 {
      i += 1
      c = cs[i]
    }
    x.i = i
    if i > x.size {
      finish(x, field, comment)
      break
    }
    if starts_name(c) {
      i += 1
      while goes_on(cs[i]) {
        i += 1
      }
      if cs[i] == 34 or cs[i] == 39 {
        prefix = lower(x.text[x.i..i - 1])
        if prefix in ["r", "u", "b", "f", "br", "rb", "fr", "rf"] {
          string(x, i, prefix)
          continue
        }
      }
      name = x.text[x.i..i - 1]
      from = x.i
      x.i = i
      word = get(WORDS, name)
      if word != nil {
        add(x, word, word, from)
      } else {
        if c > 127 or not is_plain(cs, from, i) {
          name = usual_letters(name)
        }
        add(x, "name", name, from)
      }
      continue
    }
    if is_digit(c) or c == 46 and is_digit(cs[i + 1]) {
      number(x)
      continue
    }
    if c == 34 or c == 39 {
      string(x, i, "")
      continue
    }
    if c == 10 {
      if len(x.open) > 0 or field != nil {
        comment = 0
        next_line(x, i)
        continue
      }
      n = len(x.found)
      if n > 0 and not (x.found[n].k in ["newline", "indent", "dedent"]) {
        # A comment in front of it belongs to it.
        if comment == 0 {
          comment = i
        }
        x.i = i + 1
        add(x, "newline", "", comment)
      }
      next_line(x, i)
      fresh = true
      continue
    }
    if c == 35 {
      comment = i
      while i <= x.size and cs[i] != 10 {
        i += 1
      }
      x.i = i
      continue
    }
    if c == 92 {
      x.i = i + 1
      if cs[i + 1] == 10 {
        x.i = i + 2
        x.line += 1
        x.base = i + 1
        if x.i > x.size {
          if len(x.open) > 0 {
            finish(x, field, 0)
            break
          }
          line = x.s.lines[x.line - 1]
          col = len(line)
          if trim(line) == "\\" and is_new(x) {
            # Nowhere.
            col = -1
          }
          stop(x, "SyntaxError", "unexpected EOF while parsing", x.line - 1, col, true)
        }
        continue
      }
      if i + 1 > x.size {
        if len(x.open) > 0 {
          finish(x, field, 0)
          break
        }
        col = i - x.base
        if trim(x.s.lines[x.line]) == "\\" and is_new(x) {
          col = -1
        }
        stop(x, "SyntaxError", "unexpected EOF while parsing", x.line, col, true)
        continue
      }
      stop(x, "SyntaxError", "unexpected character after line continuation character", x.line, i - x.held, true)
      continue
    }
    # A sign.
    n = 1
    if has(SIGNS, x.text[i..least(i + 2, x.size)]) and i + 2 <= x.size {
      n = 3
    } else if has(SIGNS, x.text[i..least(i + 1, x.size)]) and i + 1 <= x.size {
      n = 2
    }
    sign = get(SIGNS, x.text[i..i + n - 1])
    if sign == nil {
      x.i = i + 1
      if c == 36 or c == 63 or c == 96 {
        # $ ? and ` are signs that nothing has a use for.
        add(x, "?", x.text[i], i)
        continue
      }
      if c < 32 or c == 127 or not is_shown(c) {
        stop_here(x, "invalid non-printable character U+" + hex(c, 4))
      } else {
        stop_here(x, "invalid character '" + x.text[i] + "' (U+" + hex(c, 4) + ")")
      }
      continue
    }
    if field != nil and len(x.open) == field {
      # The end of the expression in an f-string.
      if sign == "}" or n == 1 and (sign == ":" or sign == "!") or sign == ":=" {
        if sign == ":=" {
          n = 1
          sign = ":"
        }
        x.i = i + n
        if sign == "}" {
          pop(x.open)
        }
        add(x, sign, sign, i)
        return nil
      }
    }
    if sign == "(" or sign == "[" or sign == "\{" {
      if len(x.open) >= 200 {
        x.i = i + 1
        stop_here(x, "too many nested parentheses")
        continue
      }
      push(x.open, {sign: sign, line: x.line, col: i - x.base - 1})
    } else if sign == ")" or sign == "]" or sign == "}" {
      x.i = i + 1
      last = pop_open(x, field)
      if last == nil {
        if field != nil {
          stop_here(x, "f-string: unmatched '" + sign + "'")
        } else {
          stop_here(x, "unmatched '" + sign + "'")
        }
        continue
      }
      if CLOSES[last.sign] != sign {
        text = "closing parenthesis '" + sign + "' does not match opening parenthesis '" + last.sign + "'"
        if last.line != x.line {
          text += " on line " + last.line
        }
        stop_here(x, text)
        continue
      }
    }
    x.i = i + n
    add(x, sign, sign, i)
  }
}

# Whether a statement starts here.
fn is_new(x) {
  n = len(x.found)
  return n == 0 or x.found[n].k in ["newline", "indent", "dedent"]
}

# The line ends at character i, and not in a token.
fn next_line(x, i) {
  x.i = i + 1
  x.line += 1
  x.base = i
  if len(x.inside) == 0 {
    x.held = i
  }
}

fn pop_open(x, field) {
  if len(x.open) == 0 or field != nil and len(x.open) <= field {
    return nil
  }
  return pop(x.open)
}

fn least(a, b) {
  if a < b {
    return a
  }
  return b
}

fn is_plain(cs, from, i) {
  j = from
  while j < i {
    if cs[j] > 127 {
      return false
    }
    j += 1
  }
  return true
}

fn usual_letters(name) {
  out = []
  for ch in name {
    c = code_point(ch)
    if is_wide(c) or c >= 0xFF10 and c <= 0xFF19 or c == 0xFF3F {
      push(out, from_code_point(c - 0xFEE0))
    } else {
      push(out, ch)
    }
  }
  return join(out, "")
}

# Whether a character can be seen.
fn is_shown(c) {
  return not (c >= 0x80 and c <= 0xA0 or c == 0xAD or c >= 0x2000 and c <= 0x200F
    or c >= 0x2028 and c <= 0x202F or c >= 0x205F and c <= 0x206F or c == 0x3000
    or c == 0xFEFF or c == 0x1680 or c >= 0xD800 and c <= 0xF8FF or c >= 0xFFF0 and c <= 0xFFFB)
}

fn hex(n, least_digits) {
  out = ""
  while n > 0 or len(out) < least_digits {
    d = n mod 16
    out = "0123456789ABCDEF"[d + 1] + out
    n = (n - d) / 16
  }
  return out
}

# At the start of a line: how far it is moved in, and the tokens that come
# from that. Lines with nothing or only a comment do not count.
fn indent(x) {
  cs = x.cs
  while true {
    i = x.i
    col = 0
    # The same with tabs that are one place wide: if the two ways to count
    # disagree about a line, it is not clear what it belongs to.
    other = 0
    # Where a \ is among these spaces, the first one says how far.
    held = 0
    while true {
      c = cs[i]
      if c == 32 {
        col += 1
        other += 1
      } else if c == 9 {
        col = (floor(col / 8) + 1) * 8
        other += 1
      } else if c == 12 {
        col = 0
        other = 0
      } else if c == 92 {
        if held == 0 {
          held = col
        }
        if cs[i + 1] != 10 or i + 1 >= x.size {
          # The reader of tokens says what is wrong with it.
          x.i = i
          return true
        }
        i += 1
        x.line += 1
        x.base = i
        x.held = i
      } else {
        break
      }
      i += 1
    }
    if held > 0 {
      col = held
      other = held
    }
    if c == 35 {
      while i <= x.size and cs[i] != 10 {
        i += 1
      }
      c = cs[i]
    }
    if i > x.size {
      # What is left has no meaning: the end comes as if on a line of its own.
      if i > x.i {
        x.i = i
      }
      return true
    }
    if c != 10 {
      break
    }
    next_line(x, i)
  }
  x.i = i
  n = len(x.marks)
  if col == x.marks[n] {
    if other != x.tabs[n] {
      mixed(x)
      return false
    }
    return true
  }
  if col > x.marks[n] {
    if other <= x.tabs[n] {
      mixed(x)
      return false
    }
    if n >= 100 {
      stop(x, "IndentationError", "too many levels of indentation", x.line, 0, true)
      return false
    }
    push(x.marks, col)
    push(x.tabs, other)
    push(x.found, new_token("indent", "", x.line, 0, x.line, i - x.base - 1))
    return true
  }
  while col < x.marks[n] {
    n -= 1
  }
  if col != x.marks[n] {
    line = x.s.lines[x.line]
    stop(x, "IndentationError", "unindent does not match any outer indentation level", x.line, len(line), true)
    return false
  }
  if other != x.tabs[n] {
    mixed(x)
    return false
  }
  while len(x.marks) > n {
    pop(x.marks)
    pop(x.tabs)
    push(x.found, new_token("dedent", "", x.line, i - x.base - 2, x.line, -1))
  }
  return true
}

fn mixed(x) {
  stop(x, "TabError", "inconsistent use of tabs and spaces in indentation", x.line, 0, true)
}

# The end of the program: `comment` is where the one in the last line is.
fn finish(x, field, comment) {
  if len(x.open) > 0 {
    if x.bad == nil {
      x.bad = never_closed(x)
    }
    push(x.found, new_token("bad", "", x.line, 0, x.line, 0))
    return nil
  }
  n = len(x.found)
  if n > 0 and not (x.found[n].k in ["newline", "dedent", "indent"]) {
    # The last line has no end of line.
    from = x.size
    if comment > 0 {
      from = comment - 1
    }
    t = new_token("newline", "", x.line, from - x.base, x.line, x.size - x.base + 1)
    push(x.found, t)
  } else if x.line > 1 and x.size == x.base {
    x.line -= 1
  }
  # These are nowhere in the last line.
  repeat len(x.marks) - 1 {
    push(x.found, new_token("dedent", "", x.line, -1, x.line, -1))
  }
  push(x.found, new_token("end", "", x.line, -1, x.line, -1))
}

fn never_closed(x) {
  b = x.open[len(x.open)]
  wins = "later"
  if len(x.inside) > 0 {
    wins = "never"
  }
  return {
    kind: "SyntaxError", text: "'" + b.sign + "' was never closed", line: b.line, col: b.col,
    end_line: b.line, end_col: b.col + 1, wins: wins
  }
}

# ---------------------------------------------------------------- numbers

fn number(x) {
  cs = x.cs
  i = x.i
  from = i
  c = cs[i]
  if c == 48 and cs[i + 1] in [120, 88, 111, 79, 98, 66] {
    kind = lower(x.text[i + 1])
    base = {x: 16, o: 8, b: 2}[kind]
    name = {x: "hexadecimal", o: "octal", b: "binary"}[kind]
    i += 2
    while true {
      if cs[i] == 95 {
        i += 1
      }
      d = digit_of(cs[i])
      if d >= base {
        x.i = i + 1
        if is_digit(cs[i]) {
          stop_here(x, "invalid digit '" + x.text[i] + "' in " + name + " literal")
        } else {
          x.i = i
          if i > x.size or not goes_on(cs[i]) {
            x.i = i
          }
          stop_here(x, "invalid " + name + " literal")
        }
        return nil
      }
      while digit_of(cs[i]) < base {
        i += 1
      }
      if cs[i] != 95 {
        break
      }
    }
    if is_digit(cs[i]) {
      x.i = i + 1
      stop_here(x, "invalid digit '" + x.text[i] + "' in " + name + " literal")
      return nil
    }
    x.i = i
    if not number_ends(x, name) {
      return nil
    }
    add(x, "num", x.text[from..x.i - 1], from)
    return nil
  }
  has_point = false
  if c != 46 {
    i = digits(x, i)
    if i == 0 {
      return nil
    }
  }
  whole = i
  if cs[i] == 46 {
    has_point = true
    i += 1
    if is_digit(cs[i]) {
      i = digits(x, i)
      if i == 0 {
        return nil
      }
    }
  }
  if cs[i] == 101 or cs[i] == 69 {
    j = i + 1
    if cs[j] == 43 or cs[j] == 45 {
      j += 1
      if not is_digit(cs[j]) {
        x.i = j
        stop_here(x, "invalid decimal literal")
        return nil
      }
    }
    if is_digit(cs[j]) {
      has_point = true
      i = digits(x, j)
      if i == 0 {
        return nil
      }
    }
  }
  if cs[i] == 106 or cs[i] == 74 {
    x.i = i + 1
    if not number_ends(x, "imaginary") {
      return nil
    }
    add(x, "num", x.text[from..x.i - 1], from)
    return nil
  }
  if not has_point and c == 48 and whole > from + 1 and cs[i] != 101 and cs[i] != 69 {
    # 007: zeros in front are only for the number 0.
    j = from
    while cs[j] == 48 or cs[j] == 95 {
      j += 1
    }
    if j < whole {
      x.i = from + 1
      stop(x, "SyntaxError", "leading zeros in decimal integer literals are not permitted; use an 0o prefix for octal integers",
        x.line, from - x.base - 1)
      x.bad.end_col = j - x.base - 1
      return nil
    }
  }
  x.i = i
  if not number_ends(x, "decimal") {
    return nil
  }
  add(x, "num", x.text[from..x.i - 1], from)
}

fn digit_of(c) {
  if is_digit(c) {
    return c - 48
  }
  if c >= 97 and c <= 102 {
    return c - 87
  }
  if c >= 65 and c <= 70 {
    return c - 55
  }
  return 99
}

# Digits with single _ between them: the place after them, or 0.
fn digits(x, i) {
  cs = x.cs
  while true {
    while is_digit(cs[i]) {
      i += 1
    }
    if cs[i] != 95 {
      return i
    }
    i += 1
    if not is_digit(cs[i]) {
      x.i = i
      stop_here(x, "invalid decimal literal")
      return 0
    }
  }
}

# A number may not run into a name, except for a word like in `1if x else 2`.
fn number_ends(x, name) {
  cs = x.cs
  i = x.i
  c = cs[i]
  if c > 127 or not goes_on(c) {
    return true
  }
  for w in ["if", "in", "is", "and", "else", "for", "not", "or"] {
    n = len(w)
    if i + n - 1 <= x.size and x.text[i..i + n - 1] == w {
      after = cs[i + n]
      if c == 105 or after < 128 and not goes_on(after) {
        note(x.s, len(x.found) + 1, x.line, "invalid " + name + " literal")
        return true
      }
    }
  }
  stop_here(x, "invalid " + name + " literal")
  return false
}

# ---------------------------------------------------------------- texts

# A text whose quotes start at character i, after what is before them.
fn string(x, i, prefix) {
  cs = x.cs
  quote = cs[i]
  quotes = 1
  if cs[i + 1] == quote and cs[i + 2] == quote {
    quotes = 3
  }
  more = {raw: contains(prefix, "r"), quotes: quotes}
  if contains(prefix, "f") {
    f_string(x, i, prefix, quote, more)
    return nil
  }
  from = x.i
  line = x.line
  base = x.base
  i += quotes
  start = i
  has_escaped = false
  while true {
    c = cs[i]
    if i > x.size or c == 10 and quotes == 1 {
      n = len(x.inside)
      if n > 0 and x.inside[n].quote == quote and x.inside[n].quotes == quotes {
        # These quotes were meant to end the f-string around it.
        stop(x, "SyntaxError", "f-string: expecting '}'", line, from - base - 1)
        return nil
      }
      ending = ""
      if has_escaped and quotes == 1 {
        ending = "; perhaps you escaped the end quote?"
      }
      never_ends(x, "", quotes, line, from - base - 1, ending)
      return nil
    }
    if c == quote and (quotes == 1 or cs[i + 1] == quote and cs[i + 2] == quote) {
      break
    }
    if c == 92 {
      i += 1
      if i > x.size {
        continue
      }
      c = cs[i]
      if c == quote {
        has_escaped = true
      }
    }
    if c == 10 {
      x.line += 1
      x.base = i
    }
    i += 1
  }
  k = "str"
  if contains(prefix, "b") {
    k = "bytes"
  }
  t = new_token(k, x.text[start..i - 1], line, from - base - 1, x.line, i + quotes - x.base - 1)
  t.more = more
  t.level = len(x.open)
  push(x.found, t)
  x.i = i + quotes
}

# The program or the line ended inside of a text.
fn never_ends(x, kind, quotes, line, col, ending = "") {
  # The last line that has something.
  last = len(x.s.lines)
  if last > 1 and x.s.lines[last] == "" {
    last -= 1
  }
  text = "unterminated "
  if quotes == 3 {
    text += "triple-quoted "
  } else if x.line < last {
    last = x.line
  }
  stop(x, "SyntaxError", text + kind + "string literal (detected at line " + last + ")" + ending, line, col)
}

fn f_string(x, i, prefix, quote, more) {
  from = x.i
  line = x.line
  col = from - x.base - 1
  x.i = i + more.quotes
  t = add(x, "fstart", prefix, from)
  t.more = more
  push(x.inside, {quote: quote, quotes: more.quotes})
  f_text(x, quote, more, line, col, false)
  pop(x.inside)
  if x.bad != nil {
    return nil
  }
  from = x.i
  x.i += more.quotes
  add(x, "fend", "", from)
}

# The text of an f-string and the parts in \{ }, up to its end; or, for what
# comes after the : in one of these parts, up to the }.
fn f_text(x, quote, more, line, col, is_spec) {
  cs = x.cs
  from = x.i
  first = x.line
  base = x.base
  out = []
  # The start of what is not in `out` yet.
  start = from
  # For Python what comes after a part in \{ } is not in the \{ } any more.
  is_first = is_spec
  while true {
    i = x.i
    c = cs[i]
    if i > x.size or c == 10 and more.quotes == 1 {
      if is_first and more.quotes == 1 {
        stop(x, "SyntaxError", "f-string: newlines are not allowed in format specifiers for single quoted f-strings",
          x.line, i - x.base - 1)
        return nil
      }
      never_ends(x, "f-", more.quotes, line, col)
      return nil
    }
    if c == quote and (more.quotes == 1 or cs[i + 1] == quote and cs[i + 2] == quote) {
      break
    }
    if c == 92 {
      # The sign after \ belongs to it, but not { and }.
      if more.raw or not (cs[i + 1] == 123 or cs[i + 1] == 125) {
        if cs[i + 1] == 78 and cs[i + 2] == 123 and not more.raw {
          while i <= x.size and cs[i] != 125 and cs[i] != 10 and cs[i] != quote {
            i += 1
          }
          if cs[i] == 125 {
            i += 1
          }
          x.i = i
          continue
        }
        if not (cs[i + 1] == 123 or cs[i + 1] == 125) {
          i += 1
        }
      }
      if cs[i] == 10 {
        x.line += 1
        x.base = i
      }
      x.i = i + 1
      continue
    }
    if c == 10 {
      x.line += 1
      x.base = i
      x.i = i + 1
      continue
    }
    if (c == 123 and not is_first or c == 125 and not is_spec) and cs[i + 1] == c {
      # {{ is a {.
      push(out, x.text[start..i])
      x.i = i + 2
      start = x.i
      continue
    }
    if c == 125 {
      if is_spec {
        break
      }
      x.i = i + 1
      stop_here(x, "f-string: single '}' is not allowed")
      return nil
    }
    if c != 123 {
      x.i = i + 1
      continue
    }
    # A part in { }.
    if i > start or len(out) > 0 {
      push(out, x.text[start..i - 1])
      f_part(x, join(out, ""), first, from - base - 1, more)
    }
    x.i = i + 1
    push(x.open, {sign: "\{", line: x.line, col: i - x.base - 1})
    add(x, "\{", "\{", i)
    lex(x, len(x.open))
    while x.bad == nil and x.found[len(x.found)].k == "!" {
      # What comes next is a name, and then : or }.
      lex(x, len(x.open))
    }
    if x.bad != nil {
      return nil
    }
    last = x.found[len(x.found)]
    if last.k == ":" {
      f_text(x, quote, more, line, col, true)
      if x.bad != nil {
        return nil
      }
      if x.cs[x.i] == 125 {
        x.i += 1
        pop(x.open)
        add(x, "}", "}", x.i - 1)
      }
    }
    from = x.i
    first = x.line
    base = x.base
    out = []
    start = from
    is_first = false
  }
  if x.i > start or len(out) > 0 {
    push(out, x.text[start..x.i - 1])
    f_part(x, join(out, ""), first, from - base - 1, more)
  }
}

fn f_part(x, text, line, col, more) {
  t = new_token("ftext", text, line, col, x.line, x.i - x.base - 1)
  t.more = more
  push(x.found, t)
}
