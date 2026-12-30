# raw
# read_csv and write_csv: tables in files, as spreadsheets and other programs
# write and read them. The specification says which cells are numbers.

import "core"
import "encodings"
import "numbers"

# ---------------------------------------------------------------- reading

# What the rows of the file are: lists of texts; the line that each begins in;
# and what is between their cells: a comma, a semicolon or a tab.
var ROWS = 0
var LINES = 0
var BETWEEN = 44

fn b_read_csv(path) {
  return table_in(path, 0)
}

# read_csv("sales.csv", ","): the program says that a comma is before the
# decimals.
fn b_read_csv_with(path, sign) {
  return table_in(path, numbers.decimal_sign(sign, 2, named("read_csv")))
}

fn table_in(path, sign) {
  DECIMAL = sign
  read_rows(encodings.text_in(path, named("read_csv")))
  if sign == 0 {
    look_at_signs()
  }
  count = core.llen(ROWS)
  table = core.list_new(count)
  if count == 0 {
    return table
  }
  titles = titles_of(core.lget(ROWS, 0))
  for i in 1..<count {
    want_short(core.lget(ROWS, i), i, core.llen(titles), path)
    core.lpush(table, core.map_new())
  }
  for k in 0..<core.llen(titles) {
    fill_column(table, core.lget(titles, k), k, path)
  }
  return table
}

# ------------------------------------------- the sign before the decimals

# In many countries 1250.5 is written 1.250,5, and there 1.250 is 1250. A
# number that can be read in one way only is read in that way. For the others
# the rest of the file shows it, or the program says it.

# What the program says: 46 for a point, 44 for a comma, or 0 for nothing.
var DECIMAL = 0
# Whether there are numbers in the file that must have a point before the
# decimals, and such that must have a comma.
var POINTS = 0
var COMMAS = 0

# How a cell is written, besides 46 and 44 for the sign that must stand before
# its decimals:
# 1250, which has no such signs
let PLAIN = 0
# 1.250 and 1,250
let EITHER = 1
# 12,14 and 1.250.000, which may also be a list and a version
let MAYBE_COMMA = 2
# 1 250, which may also be a telephone number
let SPACED = 3
# 192.168.100.200, which is no number
let ADDRESS = 4

fn look_at_signs() {
  POINTS = 0
  COMMAS = 0
  for i in 1..<core.llen(ROWS) {
    row = core.lget(ROWS, i)
    for k in 0..<core.llen(row) {
      cell = core.lget(row, k)
      writing = writing_of(cell)
      if writing == 46 and POINTS == 0 {
        POINTS = not core.is_text(cell_value(cell, 46))
      } else if (writing == 44 or writing == MAYBE_COMMA) and COMMAS == 0 {
        COMMAS = has_comma(cell, writing)
      }
    }
  }
}

# Whether such a cell is a number with a comma before its decimals.
fn has_comma(cell, writing) {
  v = cell_value(cell, 44)
  return not core.is_text(v) and (writing == 44 or BETWEEN == 59 or core.is_amount(v))
}

# How the first number in a cell is written.
fn writing_of(cell) {
  n = core.tlen(cell)
  i = 0
  while i < n and not is_digit(core.tchar(cell, i)) {
    i += 1
  }
  if i == n {
    return PLAIN
  }
  first = core.tchar(cell, i)
  points = 0
  commas = 0
  gaps = 0
  # Spaces that hold a number together, as programs for tables write them.
  firm = 0
  last = 0
  # How many digits there are before the first sign, and after the last one.
  before = 0
  digits = 0
  # Whether every part so far may be one of an address in a network.
  parts = 1
  part = 0
  while i < n {
    c = core.usual_char(core.tchar(cell, i))
    if core.is_digit(c) {
      digits += 1
      part = 10 * part + c - 48
      if part > 255 or digits > 1 and part < 10 {
        parts = 0
      }
    } else if (c == 46 or c == 44 or numbers.is_gap(c)) and i + 1 < n and is_digit(core.tchar(cell, i + 1)) {
      if last == 0 {
        before = digits
      }
      points += c == 46
      commas += c == 44
      gaps += numbers.is_gap(c)
      firm += c > 32 and numbers.is_gap(c)
      last = c
      digits = 0
      part = 0
    } else {
      n = i
    }
    i += 1
  }
  if last == 0 {
    return PLAIN
  }
  if points + commas == 0 {
    if firm == gaps {
      return 44
    }
    return SPACED
  }
  if points + commas == 1 and gaps == 0 {
    if digits == 3 and before < 4 and first != 48 {
      return EITHER
    }
    if last == 44 {
      return MAYBE_COMMA
    }
    return 46
  }
  if points == 3 and commas + gaps == 0 and parts == 1 {
    return ADDRESS
  }
  if commas == 0 and points > 1 {
    return MAYBE_COMMA
  }
  if points == 0 and commas > 1 {
    return 46
  }
  return last
}

# The value of a cell in line i of the file.
fn value_in(cell, i, path) {
  if DECIMAL != 0 {
    return cell_value(cell, DECIMAL)
  }
  writing = writing_of(cell)
  if writing == PLAIN {
    return cell_value(cell, 46)
  }
  if writing == ADDRESS {
    return cell
  }
  if writing == SPACED {
    v = cell_value(cell, 44)
    if core.is_number(v) {
      return cell
    }
    return v
  }
  if writing == 44 or COMMAS == 1 and POINTS == 0 {
    return cell_value(cell, 44)
  }
  if writing == MAYBE_COMMA {
    if has_comma(cell, writing) {
      return cell_value(cell, 44)
    }
    return cell
  }
  v = cell_value(cell, 46)
  if writing == EITHER and not core.is_text(v) and nobody_knows(cell, v) {
    t = said("'\{}' in line \{} can be \{} or \{}")
    line = core.show(core.lget(LINES, i))
    t = core.say4(t, core.b_trim(cell), line, core.show(cell_value(cell, 44)), core.show(v))
    hint = said("write \{} if the comma stands before the decimals in this file, or \{} if the point does")
    core.fail(said("file"), t, core.say2(hint, call_with(path, ","), call_with(path, ".")))
  }
  return v
}

# read_csv("sales.csv", ","), as a program writes it.
fn call_with(path, sign) {
  return core.say3("\{}(\{}, \"\{}\")", named("read_csv"), core.repr(path), sign)
}

# Whether 1.250 or 1,250 can be both. In a file with commas between its cells
# the point stands before the decimals, unless something else shows a comma
# there. Only money has rarely three of them: 1.250 € looks like 1250 €.
fn nobody_knows(cell, v) {
  if COMMAS == POINTS {
    if COMMAS == 1 or BETWEEN == 59 {
      return true
    }
    if AMOUNTS == 1 {
      if core.is_amount(v) and has_point(cell) {
        return amounts.rt_is_money(v) == core.TRUE
      }
    }
  }
  return false
}

fn has_point(cell) {
  for i in 0..<core.tlen(cell) {
    if core.usual_char(core.tchar(cell, i)) == 46 {
      return true
    }
  }
  return false
}

# The rows of a text. A cell may stand in quotes, and has them inside twice
# then; what is in quotes may also have line breaks. A line with nothing in it
# is no row.
fn read_rows(text) {
  ROWS = core.list_new(64)
  LINES = core.list_new(64)
  BETWEEN = between_cells(text)
  n = core.tlen(text)
  row = core.list_new(8)
  line = 1
  first_line = 1
  i = 0
  while i < n {
    start = i
    c = core.tchar(text, i)
    while c != BETWEEN and c != 10 and c != 13 and c != 34 {
      i += 1
      c = 10
      if i < n {
        c = core.tchar(text, i)
      }
    }
    end = i
    if c == 13 and (i + 1 == n or core.tchar(text, i + 1) == 10) {
      i += 1
      c = 10
    }
    if c == BETWEEN or c == 10 {
      cell = core.text_part(text, start, end - start)
      has_quotes = 0
    } else {
      # The quotes are left out, and line ends of old computers.
      has_quotes = 1
      inside = 0
      sb = core.sb_new()
      core.sb_chars(sb, core.chars_at(text, start), end - start)
      while i < n and (inside == 1 or core.tchar(text, i) != BETWEEN and core.tchar(text, i) != 10) {
        c = core.tchar(text, i)
        i += 1
        if c == 34 {
          if inside == 1 and i < n and core.tchar(text, i) == 34 {
            core.sb_char(sb, 34)
            i += 1
          } else {
            inside = 1 - inside
          }
        } else if inside == 1 or c != 13 {
          core.sb_char(sb, c)
          if c == 10 {
            line += 1
          }
        }
      }
      cell = core.sb_done(sb)
      c = 10
      if i < n {
        c = core.tchar(text, i)
      }
    }
    core.lpush(row, cell)
    i += 1
    if c == BETWEEN {
      if i == n {
        core.lpush(row, "")
      }
    }
    if c == 10 or i >= n {
      if core.llen(row) > 1 or core.tlen(cell) > 0 or has_quotes == 1 {
        core.lpush(ROWS, row)
        core.lpush(LINES, core.small(first_line))
        row = core.list_new(core.llen(row))
      } else {
        row = core.list_new(8)
      }
      line += 1
      first_line = line
    }
  }
}

# What is between the cells is what the first line has most of, without what
# is in quotes there.
fn between_cells(text) {
  commas = 0
  semicolons = 0
  tabs = 0
  inside = 0
  i = 0
  while i < core.tlen(text) and core.tchar(text, i) != 10 {
    c = core.tchar(text, i)
    if c == 34 {
      inside = 1 - inside
    } else if inside == 0 {
      commas += c == 44
      semicolons += c == 59
      tabs += c == 9
    }
    i += 1
  }
  if tabs > commas and tabs >= semicolons {
    return 9
  }
  if semicolons > commas {
    return 59
  }
  return 44
}

# The names of the columns, for the cells of the first line. One without a name
# has its number, and a second one of the same name is called name2.
fn titles_of(first) {
  n = core.llen(first)
  titles = core.list_new(n)
  for i in 0..<n {
    core.lpush(titles, core.b_trim(core.lget(first, i)))
  }
  for i in 0..<n {
    title = core.lget(titles, i)
    if core.tlen(title) == 0 {
      core.lset(titles, i, core.int_text(i + 1))
    } else if place_of(titles, title, n) < i {
      k = 2
      other = core.text_join2(title, core.int_text(k))
      while place_of(titles, other, n) < n {
        k += 1
        other = core.text_join2(title, core.int_text(k))
      }
      core.lset(titles, i, other)
    }
  }
  return titles
}

# Where a text is in a list of n texts, or n.
fn place_of(l, text, n) {
  for i in 0..<n {
    if core.text_eq(core.lget(l, i), text) {
      return i
    }
  }
  return n
}

# A row has no more cells than there are columns, besides empty ones.
fn want_short(row, i, columns, path) {
  for k in columns..<core.llen(row) {
    if core.tlen(core.b_trim(core.lget(row, k))) > 0 {
      t = said("line \{} of '\{}' has \{} cells, but there are only \{} columns")
      line = core.show(core.lget(LINES, i))
      t = core.say4(t, line, path, core.int_text(core.llen(row)), core.int_text(columns))
      hint = 0
      if BETWEEN == 44 {
        hint = core.say1(said("a cell that has a comma in it needs quotes: \{}"), "\"1,500\"")
      }
      core.fail(said("file"), t, hint)
    }
  }
}

# Puts the cells of column k into the maps of the table.
fn fill_column(table, title, k, path) {
  n = core.llen(table)
  cells = core.list_new(n)
  has_codes = 0
  for i in 1..n {
    row = core.lget(ROWS, i)
    cell = ""
    if k < core.llen(row) {
      cell = core.lget(row, k)
    }
    core.lpush(cells, cell)
    if has_codes == 0 and is_code(cell) {
      has_codes = 1
    }
  }
  has_numbers = 0
  for i in 0..<n {
    cell = core.lget(cells, i)
    if has_codes == 1 {
      cell = core.b_trim(cell)
    } else {
      cell = value_in(cell, i + 1, path)
      if not core.is_text(cell) {
        has_numbers = 1
      }
    }
    core.lset(cells, i, cell)
  }
  for i in 0..<n {
    cell = core.lget(cells, i)
    if has_numbers == 1 and core.is_text(cell) {
      if core.tlen(cell) == 0 {
        cell = core.NIL
      }
    }
    core.map_set(core.lget(table, i), title, cell)
  }
}

# Whether a cell has a code: digits after a 0, as in 007, a telephone number
# such as +81312345678, or digits with an E between them, as in 1E5. The digits
# may be wide ones, as in ００７.
fn is_code(cell) {
  n = core.tlen(cell)
  i = 0
  while i < n and core.is_space(core.tchar(cell, i)) {
    i += 1
  }
  while n > i and core.is_space(core.tchar(cell, n - 1)) {
    n -= 1
  }
  if i == n {
    return false
  }
  first = core.tchar(cell, i)
  if first == 43 or first == 65291 {
    return n - i > 7 and digits_end(cell, i + 1, n) == n
  }
  k = digits_end(cell, i, n)
  if k == n {
    return (first == 48 or first == 65296) and n - i > 1
  }
  if k == i or bit_or(core.tchar(cell, k), 32) != 101 {
    return false
  }
  return k + 1 < n and digits_end(cell, k + 1, n) == n
}

fn is_digit(ch) {
  return ch >= 48 and ch <= 57 or ch >= 65296 and ch <= 65305
}

# Where the digits from i on end.
fn digits_end(cell, i, n) {
  while i < n and is_digit(core.tchar(cell, i)) {
    i += 1
  }
  return i
}

# The number or the amount that a cell shows, or its text. 007円 is no
# amount, and 5人 and 3階 stay as they are, because the number would lose
# its word. `sign` is the one before the decimals.
fn cell_value(cell, sign) {
  n = core.tlen(cell)
  i = 0
  while i < n and core.is_space(core.tchar(cell, i)) {
    i += 1
  }
  if i == n {
    return ""
  }
  if DATES == 1 {
    date = calendar.in_cell(cell, i)
    if date != 0 {
      return date
    }
  }
  if i + 1 < n and core.tchar(cell, i) == 48 and core.is_digit(core.tchar(cell, i + 1)) {
    return cell
  }
  has_digits = 0
  has_letters = 0
  for k in i..<n {
    c = core.usual_char(core.tchar(cell, k))
    if core.is_digit(c) {
      has_digits = 1
    } else if core.is_letter(c) {
      has_letters = 1
    }
  }
  if has_digits == 0 {
    return cell
  }
  v = numbers.read_with(cell, sign)
  if v == core.NIL or has_letters == 1 and has_counter(cell, n) {
    return cell
  }
  return v
}

# Whether one of the words in a cell only says what is counted.
fn has_counter(cell, n) {
  i = 0
  while i < n {
    start = i
    while i < n and core.is_letter(core.tchar(cell, i)) {
      i += 1
    }
    if i > start {
      if units.only_counts(core.text_part(cell, start, i - start)) == core.TRUE {
        return true
      }
    }
    i += 1
  }
  return false
}

# ---------------------------------------------------------------- writing

# write_csv("sales.csv", rows, ","): with commas before the decimals, and
# semicolons between the cells, as programs for tables want it where people
# write 1.250,5.
fn b_write_csv_with(path, rows, sign) {
  sign = numbers.decimal_sign(sign, 3, named("write_csv"))
  between = 44
  if sign == 44 {
    between = 59
  }
  return write_table(path, rows, sign, between)
}

fn b_write_csv(path, rows) {
  return write_table(path, rows, 46, 44)
}

# A row is a map or a list. The first line has all the keys of the maps.
fn write_table(path, rows, sign, between) {
  DECIMAL = sign
  BETWEEN = between
  core.want_text(path, 1, named("write_csv"))
  rows = core.want_list(core.as_list(rows), 2, named("write_csv"))
  n = core.llen(rows)
  # Programs for tables read letters like these right after a byte order mark.
  sb = core.sb_new()
  core.sb_char(sb, 65279)
  titles = core.map_new()
  maps = 0
  for i in 0..<n {
    row = core.lget(rows, i)
    if core.is_map(row) {
      maps += 1
      for k in 0..<core.mcount(row) {
        core.map_set(titles, core.mkey(row, k), core.NIL)
      }
    }
  }
  if n > 0 and maps == n {
    write_row(sb, core.b_keys(titles))
  }
  for i in 0..<n {
    row = core.lget(rows, i)
    cells = core.as_list(row)
    if maps == n {
      count = core.mcount(titles)
      cells = core.list_new(count)
      for k in 0..<count {
        core.lpush(cells, core.b_get(row, core.mkey(titles, k)))
      }
    } else if not core.is_list(cells) {
      cells = core.list_new(1)
      core.lpush(cells, row)
    }
    write_row(sb, cells)
  }
  text = core.sb_done(sb)
  data = core.utf8_encode(text)
  size = core.BYTES
  if size == core.tlen(text) + 2 {
    # Only the mark takes more than one byte: it is not needed.
    data += 3
    size -= 3
  }
  return core.write_file(path, data, size, named("write_csv"))
}

fn write_row(sb, cells) {
  for i in 0..<core.llen(cells) {
    if i > 0 {
      core.sb_char(sb, BETWEEN)
    }
    write_cell(sb, cell_text(core.lget(cells, i)))
  }
  core.sb_char(sb, 13)
  core.sb_char(sb, 10)
}

fn cell_text(v) {
  if v == core.NIL {
    return ""
  }
  if core.is_number(v) {
    t = numbers.rt_for_files(v)
    if DECIMAL == 44 {
      return with_sign(t)
    }
    return t
  }
  if AMOUNTS == 1 {
    if core.is_amount(v) {
      t = amounts.for_files(v)
      if DECIMAL == 44 or amounts.rt_is_money(v) == core.TRUE {
        return with_sign(t)
      }
      return t
    }
  }
  return core.show(v)
}

# A number with the sign that the file has before the decimals. Three decimals
# get a 0, so that nobody takes 1.125 € for 1125 €.
fn with_sign(t) {
  sb = core.sb_new()
  # How many decimals there are so far (-1: before them).
  after = -1
  for i in 0..<core.tlen(t) {
    c = core.tchar(t, i)
    if after >= 0 and core.is_digit(c) {
      after += 1
    } else {
      if after == 3 {
        core.sb_char(sb, 48)
      }
      after = -1
      if c == 46 {
        after = 0
        c = DECIMAL
      }
    }
    core.sb_char(sb, c)
  }
  if after == 3 {
    core.sb_char(sb, 48)
  }
  return core.sb_done(sb)
}

fn write_cell(sb, t) {
  n = core.tlen(t)
  needs_quotes = n > 0 and (core.tchar(t, 0) == 32 or core.tchar(t, n - 1) == 32)
  for i in 0..<n {
    c = core.tchar(t, i)
    if c == BETWEEN or c == 34 or c == 10 or c == 13 {
      needs_quotes = true
    }
  }
  if not needs_quotes {
    core.sb_text(sb, t)
    return 0
  }
  core.sb_char(sb, 34)
  for i in 0..<n {
    if core.tchar(t, i) == 34 {
      core.sb_char(sb, 34)
    }
    core.sb_char(sb, core.tchar(t, i))
  }
  core.sb_char(sb, 34)
}
