# raw
# What a program written in Python shows when an exception ends it: the
# traceback, in the form of Python 3.13.
#
# The compiler writes down what the numbers of places stand for: 20 bytes
# for each, with
#   +0   where the expression or statement starts, +4 where it ends
#   +8, +12  the part between two marks ^: an operator, or the brackets of a
#        call; 0 when there is none, and +8 is 1 when no marks are shown
#   +16  which of the FILES it is in, from 0
# The first four are a line (from 1) times 4096 plus a column (from 0).
# FILES has 32 bytes for each file: its path, where its text is and its size,
# and the dict with its variables. A module that Python brings has no text
# here, and is not seen in a traceback, as most of them are written in C
# there.
#
# What eval runs has no places: the number of one is the line, and what FILES
# has for other files is behind the record of the function (calls.MADE).

import "../core"
import "calls"
import "dicts"
import "errors"
import "imports"
import "kinds"
import "letters"
import "ops"
import "show"
import "suggest"
import "texts"
import "types"

var PLACES = 0
var FILES = 0
# The names of all built-in functions, and names of modules that the program
# uses without importing them (tuples).
var BUILTINS = 0
var MODULES = 0
# For each built-in type all names that it can have, with spaces between
# them (bytes), or 0.
var ALL_NAMES = 0
# Explanations in the language of the reader: MANY_HINTS times the number of
# a type, a part of the message (or 0) and the explanation. EXPLAINS is what
# is written in front.
var HINTS = 0
var MANY_HINTS = 0
var EXPLAINS = 0

let SAME_LINES = 3

# The lines of the frame that is shown: (address, count of characters).
var LINES = 0
var MANY_LINES = 0
# What is being written.
var SB = 0

fn write(t) {
  texts.add(SB, t)
}

fn number(n) {
  core.sb_int(SB, n)
}

fn end_line() {
  core.sb_char(SB, 10)
}

# ---------------------------------------------------------------- the whole

# The text for an exception with those that came before it.
fn text_of(e) {
  old = SB
  SB = core.sb_new()
  add_error(e, 0, true)
  t = texts.done(SB)
  SB = old
  return t
}

# The part for one frame.
fn text_of_frame(info, place) {
  old = SB
  SB = core.sb_new()
  add_frame(info, place, line_of(info, place))
  t = texts.done(SB)
  SB = old
  return t
}

# The same with one line of the program and no marks.
fn short_text(info, place) {
  old = SB
  SB = core.sb_new()
  file = file_of(info, place)
  line = line_of(info, place)
  add_frame_line(info, file, line)
  read_lines(file, line, line)
  if MANY_LINES > 0 {
    cut = spaces_at_start(0)
    write("    ")
    p = load(LINES) + 4 * cut
    core.sb_chars(SB, p, load(LINES + 8) - cut)
    end_line()
  }
  t = texts.done(SB)
  SB = old
  return t
}

# The type of an exception, its message and its notes.
fn text_of_last(e) {
  old = SB
  SB = core.sb_new()
  add_last(e)
  t = texts.done(SB)
  SB = old
  return t
}

# Shows exceptions with what caused them first. SEEN are those that were
# shown already.
var SEEN = 0

fn is_seen(e) {
  p = SEEN
  while p != 0 {
    if load(p) == e {
      return true
    }
    p = load(p + 8)
  }
  return false
}

fn see(e) {
  p = core.alloc(16)
  store(p, e)
  store(p + 8, SEEN)
  SEEN = p
}

fn add_error(e, depth, chain) {
  if depth == 0 {
    SEEN = 0
  }
  see(e)
  r = errors.record_of(e)
  if chain {
    cause = load(r + 24)
    context = load(r + 32)
    if cause != 0 and not is_seen(cause) {
      add_error(cause, depth + 1, true)
      write("\nThe above exception was the direct cause of the following exception:\n\n")
    } else if cause == 0 and load32(r + 4) == 0 and context != 0 {
      if not is_seen(context) {
        add_error(context, depth + 1, true)
        write("\nDuring handling of the above exception, another exception occurred:\n\n")
      }
    }
  }
  if types.is_a(e, kinds.BASE_EXCEPTION_GROUP) {
    add_group(e)
    return 0
  }
  if load(r + 16) != 0 {
    write("Traceback (most recent call last):\n")
    add_frames(load(r + 16))
  }
  add_last(e)
}

# The exceptions of a group are shown with a frame of lines.
fn add_group(e) {
  old = SB
  SB = core.sb_new()
  r = errors.record_of(e)
  if load(r + 16) != 0 {
    write("Exception Group Traceback (most recent call last):\n")
    add_frames(load(r + 16))
  }
  add_last(e)
  t = texts.done(SB)
  SB = old
  add_with_margin(t, 1)
  add_members(e, 1)
}

var MARGIN_FIRST = 0

fn add_with_margin(t, depth) {
  p = texts.chars(t)
  end = p + 4 * texts.size(t)
  first = true
  while p < end {
    repeat 2 * depth {
      core.sb_char(SB, 32)
    }
    if first and depth == 1 and MARGIN_FIRST == 0 {
      write("+ ")
      MARGIN_FIRST = 1
    } else {
      write("| ")
    }
    first = false
    while p < end {
      c = load32(p)
      core.sb_char(SB, c)
      p += 4
      if c == 10 {
        break
      }
    }
  }
}

fn add_members(e, depth) {
  args = load(errors.record_of(e) + 8)
  l = load(args + 16)
  n = ops.length(l)
  for i in 0..<n {
    x = ops.item(l, core.small(i))
    repeat 2 * depth {
      core.sb_char(SB, 32)
    }
    if i == 0 {
      write("+-")
    } else {
      write("  ")
    }
    write("+---------------- ")
    number(i + 1)
    write(" ----------------\n")
    old = SB
    SB = core.sb_new()
    r = errors.record_of(x)
    group = types.is_a(x, kinds.BASE_EXCEPTION_GROUP)
    if load(r + 16) != 0 {
      if group {
        write("Exception Group ")
      }
      write("Traceback (most recent call last):\n")
      add_frames(load(r + 16))
    }
    add_last(x)
    t = texts.done(SB)
    SB = old
    add_with_margin(t, depth + 1)
    if group {
      add_members(x, depth + 1)
    } else if i == n - 1 {
      repeat 2 * depth + 2 {
        core.sb_char(SB, 32)
      }
      write("+------------------------------------\n")
    }
  }
}

# ---------------------------------------------------------------- the last line

# The name of the type with its module, and the message.
fn add_last(e) {
  if types.is_a(e, kinds.SYNTAX_ERROR) {
    add_mistake(e)
  } else {
    add_type(SB, types.of(e))
    t = message(e)
    if texts.size(t) > 0 {
      write(": ")
      write(t)
    }
  }
  add_suggestion(e)
  end_line()
  notes = load(errors.record_of(e) + 40)
  if notes != 0 {
    if types.kind(notes) == kinds.LIST {
      for i in 0..<load32(notes + 4) {
        write(show.text(load(load(notes + 16) + 8 * i)))
        end_line()
      }
    }
  }
}

# A SyntaxError shows where the mistake is in the text that was read.
fn add_mistake(e) {
  r = errors.record_of(e)
  place = load(r + 56)
  file = load(place + 8)
  line = load(place + 16)
  if line != kinds.NONE {
    write("  File \"")
    if ops.truth(file) {
      show.add_text(SB, file)
    } else {
      write("<string>")
    }
    write("\", line ")
    show.add_text(SB, line)
    end_line()
  }
  t = load(place + 32)
  if texts.is_text(t) {
    add_mistake_line(t, load(place + 24), line, load(place + 40), load(place + 48))
  }
  add_type(SB, types.of(e))
  write(": ")
  if ops.truth(load(r + 48)) {
    show.add_text(SB, load(r + 48))
  } else {
    write("<no detail available>")
  }
  if line == kinds.NONE and file != kinds.NONE {
    write(" (")
    show.add_text(SB, file)
    core.sb_char(SB, 41)
  }
}

fn add_mistake_line(t, offset, line, last, last_offset) {
  n = texts.size(t)
  while n > 0 {
    if texts.at(t, n - 1) != 10 {
      break
    }
    n -= 1
  }
  cut = 0
  while cut < n {
    c = texts.at(t, cut)
    if c != 32 and c != 10 and c != 12 {
      break
    }
    cut += 1
  }
  write("    ")
  write(texts.part(t, cut, n - cut))
  end_line()
  if bit_and(offset, 1) == 0 {
    return 0
  }
  a = core.untag(offset)
  z = a
  if line == last {
    if bit_and(last_offset, 1) == 1 and last_offset != 1 {
      z = core.untag(last_offset)
    }
  } else {
    z = n + 1
  }
  if texts.size(t) > 0 {
    if a > texts.size(t) {
      a = n + 1
    }
    if z > texts.size(t) {
      z = n + 1
    }
  }
  if a >= z or z < 0 {
    z = a + 1
  }
  if a - 1 < cut {
    return 0
  }
  write("    ")
  i = cut
  while i < a - 1 and i < n {
    c = texts.at(t, i)
    if not letters.is_space(c) {
      c = 32
    }
    core.sb_char(SB, c)
    i += 1
  }
  for i in a..<z {
    core.sb_char(SB, 94)
  }
  end_line()
}

fn add_type(sb, t) {
  module = load(t + 72)
  if texts.is_text(module) {
    if not texts.equal(module, "__main__") and not texts.equal(module, "builtins") {
      texts.add(sb, module)
      core.sb_char(sb, 46)
    }
  }
  texts.add(sb, load(t + 80))
}

fn message(e) {
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return show.text(e)
  } catch x {
    errors.back_to(frame, handling)
  }
  return "<exception str() failed>"
}

# ---------------------------------------------------------------- suggestions

fn add_suggestion(e) {
  r = errors.record_of(e)
  name = load(r + 56)
  is_import = types.is_a(e, kinds.IMPORT_ERROR)
  if is_import {
    # The name of the module, and what was to come from it.
    module = name
    name = load(r + 72)
  }
  if name == 0 or not texts.is_text(name) {
    return 0
  }
  is_name = types.is_a(e, kinds.NAME_ERROR)
  if not is_name and not is_import and not types.is_a(e, kinds.ATTRIBUTE_ERROR) {
    return 0
  }
  suggest.start()
  own = 0
  found = 0
  last = load(r + 16)
  if last != 0 {
    if is_name {
      last = last_shown(last)
    }
    while load(last + 8) != 0 and not is_name {
      last = load(last + 8)
    }
  }
  if is_name {
    if last == 0 {
      return 0
    }
    info = load(last + 16)
    names = load(info + 104)
    if names != 0 {
      suggest.look(name, names + 8, load32(names + 4))
    }
    file = file_of(info, load32(last + 4))
    look_in_dict(name, load(file + 24))
    if BUILTINS != 0 and (not is_made(info) or load(file + 16) != 0) {
      suggest.look(name, BUILTINS + 8, load32(BUILTINS + 4))
    }
  } else if is_import {
    look_in_object(name, imports.find(module), last)
  } else {
    look_in_object(name, load(r + 64), last)
  }
  found = suggest.BEST
  if found != 0 {
    write(". Did you mean: '")
    write(found)
    write("'?")
  }
  if is_name and MODULES != 0 {
    for i in 0..<load32(MODULES + 4) {
      if texts.equal(load(MODULES + 8 + 8 * i), name) {
        if found != 0 {
          write(" Or did you forget to import '")
        } else {
          write(". Did you forget to import '")
        }
        write(name)
        write("'?")
      }
    }
  }
}

# The last step of a traceback that is seen in it, or 0.
fn last_shown(t) {
  found = 0
  while t != 0 {
    if load(file_of(load(t + 16), load32(t + 4)) + 8) != 0 {
      found = t
    }
    t = load(t + 8)
  }
  return found
}

fn look_in_dict(name, d) {
  if types.kind(d) != kinds.DICT {
    return 0
  }
  hidden = is_hidden(name)
  p = dicts.first(d)
  while p != 0 {
    if texts.is_text(load(p + 8)) {
      suggest.look(name, p + 8, 1)
    }
    p = dicts.next(d, p)
  }
}

fn is_hidden(name) {
  return texts.at(name, 0) == 95
}

# All names that dir(o) would have, but those that start with _ only when
# the name that was looked for does too.
fn look_in_object(name, o, last) {
  if o == 0 {
    return 0
  }
  names = all_names(o)
  p = names + 8
  n = load32(names + 4)
  if not is_hidden(name) {
    k = 0
    for i in 0..<n {
      x = load(p + 8 * i)
      if texts.size(x) > 0 {
        if not is_hidden(x) {
          store(p + 8 * k, x)
          k += 1
        }
      }
    }
    n = k
  }
  if n < suggest.MOST_NAMES {
    suggest.look(name, p, n)
  }
  # And those that were not taken in: see check_left_out in types.os.
  t = types.of(o)
  if types.kind(o) == kinds.TYPE {
    t = o
  }
  mro = load(t + 24)
  if mro == 0 {
    return 0
  }
  for i in 0..<load32(mro + 4) {
    out = dicts.get_name(load(load(mro + 8 + 8 * i) + 16), "__left_out__")
    if out != kinds.MISSING {
      for j in 0..<load32(out + 4) {
        if is_hidden(name) or not is_hidden(load(out + 8 + 8 * j)) {
          suggest.look(name, out + 8 + 8 * j, 1)
        }
      }
    }
  }
}

# The names of all attributes of a value, sorted: a tuple.
fn all_names(o) {
  d = dicts.new()
  k = types.kind(o)
  if k == kinds.MODULE {
    add_names(d, load(o + 16))
    add_words(d, load(o + 24))
    return sorted_names(d)
  }
  t = types.of(o)
  if k == kinds.TYPE {
    t = o
  }
  if k == kinds.INSTANCE {
    add_names(d, types.snapshot(o))
  }
  if k == kinds.FUNCTION {
    add_names(d, calls.function_dict(o))
  }
  mro = load(t + 24)
  i = load32(mro + 4) - 1
  while i >= 0 {
    u = load(mro + 8 + 8 * i)
    add_names(d, load(u + 16))
    if ALL_NAMES != 0 and bit_and(load32(u + 4), types.OWN) == 0 {
      add_words(d, load(ALL_NAMES + 8 * load32(u + 60)))
    }
    i -= 1
  }
  return sorted_names(d)
}

# The words in an object of bytes, or nothing for 0 and 1.
fn add_words(d, b) {
  if b < 16 {
    return 0
  }
  p = load(b + 16)
  end = p + load32(b + 4)
  while p < end {
    q = p
    while q < end and load8(q) != 32 {
      q += 1
    }
    if q > p {
      name = core.text_new(q - p)
      for i in 0..<q - p {
        store32(name + 12 + 4 * i, load8(p + i))
      }
      dicts.set_name(d, name, kinds.NONE)
    }
    p = q + 1
  }
}

fn add_names(d, from) {
  p = dicts.first(from)
  while p != 0 {
    if texts.is_text(load(p + 8)) and load(p + 16) != kinds.MISSING {
      dicts.set_name(d, load(p + 8), kinds.NONE)
    }
    p = dicts.next(from, p)
  }
}

fn sorted_names(d) {
  n = dicts.count(d)
  t = errors.tuple(n)
  p = dicts.first(d)
  i = 0
  while p != 0 {
    # Put it in its place among those that are there.
    x = load(p + 8)
    j = i
    while j > 0 {
      if texts.compare(load(t + 8 * j), x) <= 0 {
        break
      }
      store(t + 8 + 8 * j, load(t + 8 * j))
      j -= 1
    }
    store(t + 8 + 8 * j, x)
    i += 1
    p = dicts.next(d, p)
  }
  return t
}

# ---------------------------------------------------------------- frames

fn is_made(info) {
  return bit_and(load32(info + 68), calls.MADE) != 0
}

fn file_of(info, place) {
  if is_made(info) {
    return info + calls.INFO_SIZE
  }
  return FILES + 32 * load32(PLACES + 20 * place + 16)
}

# The line of a place.
fn line_of(info, place) {
  if is_made(info) {
    return place
  }
  return shift_right(load32(PLACES + 20 * place), 12)
}

# The path of the file that was started.
fn main_path() {
  return load(FILES)
}

fn add_frames(t) {
  last_info = 0
  last_line = -1
  count = 0
  while t != 0 {
    place = load32(t + 4)
    info = load(t + 16)
    if load(file_of(info, place) + 8) == 0 {
      t = load(t + 8)
      continue
    }
    line = line_of(info, place)
    if is_made(info) {
      # Each time it is another record.
      if is_like(info, last_info) {
        info = last_info
      }
    }
    if info != last_info or line != last_line {
      add_repeated(count)
      count = 0
      last_info = info
      last_line = line
    }
    count += 1
    if count <= SAME_LINES {
      add_frame(info, place, line)
    }
    t = load(t + 8)
  }
  add_repeated(count)
}

fn is_like(info, other) {
  if other == 0 {
    return false
  }
  if not is_made(other) {
    return false
  }
  return texts.equal(load(info + 40), load(other + 40)) and texts.equal(load(info + 120), load(other + 120))
}

fn add_repeated(count) {
  if count > SAME_LINES {
    count -= SAME_LINES
    write("  [Previous line repeated ")
    number(count)
    write(" more time")
    if count > 1 {
      write("s")
    }
    write("]\n")
  }
}

fn add_frame_line(info, file, line) {
  write("  File \"")
  write(load(file))
  write("\", line ")
  number(line)
  write(", in ")
  write(load(info + 40))
  end_line()
}

fn add_frame(info, place, line) {
  file = file_of(info, place)
  add_frame_line(info, file, line)
  if is_made(info) {
    return 0
  }
  p = PLACES + 20 * place
  last = shift_right(load32(p + 4), 12)
  read_lines(file, line, last)
  if MANY_LINES > 0 {
    add_code(p, line)
  }
}

# Reads the lines from a to b of a file: 24 bytes for each, where its
# characters are, how many, without spaces at the end, and the text that they
# are in, so that it stays in memory.
fn read_lines(file, a, b) {
  p = load(file + 8)
  end = p + load(file + 16)
  n = 1
  while n < a and p < end {
    if load8(p) == 10 {
      n += 1
    }
    p += 1
  }
  LINES = core.alloc(24 * (b - a + 1))
  MANY_LINES = 0
  while n <= b and p <= end {
    q = p
    while q < end {
      if load8(q) == 10 {
        break
      }
      q += 1
    }
    t = core.utf8_decode(p, q - p, 0)
    size = texts.size(t)
    while size > 0 {
      if not letters.is_space(texts.at(t, size - 1)) {
        break
      }
      size -= 1
    }
    store(LINES + 24 * MANY_LINES, texts.chars(t))
    store(LINES + 24 * MANY_LINES + 8, size)
    store(LINES + 24 * MANY_LINES + 16, t)
    MANY_LINES += 1
    n += 1
    p = q + 1
  }
}

fn spaces_at_start(i) {
  p = load(LINES + 24 * i)
  n = load(LINES + 24 * i + 8)
  k = 0
  while k < n {
    c = load32(p + 4 * k)
    if c != 32 and c != 9 and c != 12 {
      break
    }
    k += 1
  }
  return k
}

# How many of the characters at the start are the same in all lines that are
# not empty.
fn margin() {
  k = -1
  first = 0
  for i in 0..<MANY_LINES {
    if load(LINES + 24 * i + 8) == 0 {
      continue
    }
    p = load(LINES + 24 * i)
    m = spaces_at_start(i)
    if k < 0 {
      k = m
      first = p
    } else {
      j = 0
      while j < k and j < m {
        if load32(p + 4 * j) != load32(first + 4 * j) {
          break
        }
        j += 1
      }
      k = j
    }
  }
  if k < 0 {
    return 0
  }
  return k
}

# How much room the first n characters of a line take on the screen.
fn width(i, n) {
  p = load(LINES + 24 * i)
  if n > load(LINES + 24 * i + 8) {
    n = load(LINES + 24 * i + 8)
  }
  w = 0
  for j in 0..<n {
    w += 1
    if letters.is_wide(load32(p + 4 * j)) {
      w += 1
    }
  }
  return w
}

fn column(at) {
  return bit_and(at, 4095)
}

# The marks: from the character FROM_COLUMN of the first line to TO_COLUMN of
# the last one, with ^ from the anchor's start to its end, and ~ around it.
var FROM_COLUMN = 0
var TO_COLUMN = 0
var MARKS = 0
var A_LINE = 0
var A_COLUMN = 0
var Z_LINE = 0
var Z_COLUMN = 0

fn add_code(p, line) {
  cut = margin()
  for i in 0..<MANY_LINES {
    if load(LINES + 24 * i + 8) > 0 {
      store(LINES + 24 * i, load(LINES + 24 * i) + 4 * cut)
      store(LINES + 24 * i + 8, load(LINES + 24 * i + 8) - cut)
    }
  }
  last = MANY_LINES - 1
  a = positive(column(load32(p)) - cut)
  z = positive(column(load32(p + 4)) - cut)
  FROM_COLUMN = width(0, a)
  TO_COLUMN = width(last, z)
  A_LINE = -1
  Z_LINE = -1
  from = load32(p + 8)
  if from > 1 {
    end = load32(p + 12)
    A_LINE = shift_right(from, 12) - line
    A_COLUMN = width(A_LINE, positive(column(from) - cut))
    Z_LINE = shift_right(end, 12) - line
    Z_COLUMN = width(Z_LINE, positive(column(end) - cut))
    MARKS = 1
  } else if from == 1 {
    MARKS = 0
  } else {
    # The whole line needs no marks.
    MARKS = 0
    if spaces_at_start(0) < a or not is_blank(last, z) {
      MARKS = 1
    }
  }
  before = -1
  for i in 0..<MANY_LINES {
    if is_shown(i) {
      if i - before == 2 {
        add_one_line(i - 1)
      } else if i - before > 2 {
        write("    ...<")
        number(i - before - 1)
        write(" lines>...\n")
      }
      add_one_line(i)
      before = i
    }
  }
}

fn positive(n) {
  if n < 0 {
    return 0
  }
  return n
}

fn is_blank(i, k) {
  p = load(LINES + 24 * i)
  n = load(LINES + 24 * i + 8)
  while k < n {
    if not letters.is_space(load32(p + 4 * k)) {
      return false
    }
    k += 1
  }
  return true
}

# Only the first line, the last one and those around the marks are shown.
fn is_shown(i) {
  if i == 0 or i == MANY_LINES - 1 {
    return true
  }
  if A_LINE < 0 {
    return false
  }
  return i >= A_LINE - 1 and i <= A_LINE + 1 or i >= Z_LINE - 1 and i <= Z_LINE + 1
}

# A warning about a place of the program, with its line.
fn warning(info, place, text) {
  SB = core.sb_new()
  file = file_of(info, place)
  line = line_of(info, place)
  write(load(file))
  write(":")
  number(line)
  write(": ")
  write(text)
  end_line()
  if load(file + 8) != 0 {
    read_lines(file, line, line)
    if MANY_LINES > 0 {
      cut = spaces_at_start(0)
      write("  ")
      core.sb_chars(SB, load(LINES) + 4 * cut, load(LINES + 8) - cut)
      end_line()
    }
  }
  return texts.done(SB)
}

fn add_one_line(i) {
  write("    ")
  n = load(LINES + 24 * i + 8)
  core.sb_chars(SB, load(LINES + 24 * i), n)
  end_line()
  if MARKS == 0 {
    return 0
  }
  write("    ")
  spaces = spaces_at_start(i)
  many = TO_COLUMN
  if i < MANY_LINES - 1 {
    many = width(i, n)
  }
  for c in 0..<many {
    if c < spaces or i == 0 and c < FROM_COLUMN {
      core.sb_char(SB, 32)
    } else if A_LINE < 0 {
      core.sb_char(SB, 94)
    } else if (i > A_LINE or i == A_LINE and c >= A_COLUMN) and (i < Z_LINE or i == Z_LINE and c < Z_COLUMN) {
      core.sb_char(SB, 94)
    } else {
      core.sb_char(SB, 126)
    }
  }
  end_line()
}

# ---------------------------------------------------------------- explanations

# What can be done about it, in the language of the reader, or 0.
fn explanation(e) {
  t = message(e)
  p = HINTS
  for i in 0..<MANY_HINTS {
    if types.is_a(e, load(p)) {
      if load(p + 8) == 0 {
        return load(p + 16)
      }
      if texts.contains(t, load(p + 8)) {
        return load(p + 16)
      }
    }
    p += 24
  }
  return 0
}

# The same with what is written in front and the end of the line, or "".
fn explanation_of(e) {
  t = explanation(e)
  if t == 0 {
    return ""
  }
  return texts.join2(texts.join2(EXPLAINS, t), "\n")
}
