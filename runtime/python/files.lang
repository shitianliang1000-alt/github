# raw
# Files, and what works like one: standard input and output, StringIO and
# BytesIO.
#
#   +4    the number of its type
#   +8    flags, +16 its number in the system
#   +24   name, +32 mode
#   +40   encoding, +48 what to do with characters that do not fit (codecs)
#   +56   what was read, +64 where the part that is still to come starts,
#         +72 where it ends, +152 room there
#   +80   what is to be written, +88 how much
#   +96   newline, as open() got it
#   +104  what a StringIO (characters) or BytesIO has, +112 how much, +120
#         room, +128 the place in it
#   +136  attributes that the program has set (a dict, or 0)
#   +144  the encoding as it was asked for
#   +160  the next file that is open for writing

import "../core"
import "../errnos"
import "bytes"
import "codecs"
import "dicts"
import "errors"
import "kinds"
import "lists"
import "loops"
import "ops"
import "show"
import "signals"
import "texts"
import "types"

let READS = 1
let WRITES = 2
let BINARY = 4
let CLOSED = 8
let APPENDS = 16
let MEMORY = 32
# Standard output: what it gets goes where print writes.
let STD = 64
let TTY = 128
let BY_LINE = 256
# Nothing was read yet.
let FRESH = 512
# Text with \r\n or \r at the end of a line gets \n.
let TRANSLATES = 1024
# Which ends of lines there were.
let WITH_CR = 2048
let WITH_LF = 4096
let WITH_BOTH = 8192
let GIVEN = 16384

let SIZE = 168
let ROOM = 65536
let MANY = 65536

var STDIN = 0
var STDOUT = 0
var STDERR = 0
# The standard output that the program has started with.
var OUTPUT = 0
var OPEN = 0

fn new(type, flags, fd, name, mode) {
  f = core.alloc(SIZE)
  mem_fill(f, 0, SIZE)
  store32(f, kinds.FILE)
  store32(f + 4, type)
  store(f + 8, flags)
  store(f + 16, fd)
  store(f + 24, name)
  store(f + 32, mode)
  store(f + 40, codecs.UTF_8)
  store(f + 96, kinds.NONE)
  store(f + 144, "utf-8")
  return f
}

fn begin() {
  STDIN = new(kinds.FILE_TYPE, READS + TRANSLATES + FRESH, 0, "<stdin>", "r")
  STDOUT = new(kinds.FILE_TYPE, WRITES + STD, 1, "<stdout>", "w")
  STDERR = new(kinds.FILE_TYPE, WRITES + BY_LINE, 2, "<stderr>", "w")
  store(STDERR + 48, codecs.BACKSLASH)
  OUTPUT = STDOUT
  OPEN = STDERR
}

fn has(f, flag) {
  return bit_and(load(f + 8), flag) != 0
}

fn give(f, flag) {
  store(f + 8, bit_or(load(f + 8), flag))
}

fn drop(f, flag) {
  store(f + 8, bit_and(load(f + 8), bit_xor(flag, -1)))
}

fn is_plain_output() {
  return STDOUT == OUTPUT
}

fn set_output(f) {
  STDOUT = f
}

fn set_input(f) {
  STDIN = f
}

fn set_error_output(f) {
  STDERR = f
}

fn flush_output() {
  if STDOUT == OUTPUT {
    core.out_flush()
  } else if types.kind(STDOUT) == kinds.FILE {
    flush(STDOUT)
  }
}

# ---------------------------------------------------------------- errors

fn tuple3(a, b, c) {
  t = errors.tuple(3)
  store(t + 8, a)
  store(t + 16, b)
  store(t + 24, c)
  return t
}

fn text_of_error(n) {
  t = errnos.text(n)
  if t != 0 {
    return t
  }
  sb = core.sb_new()
  texts.add(sb, "Unknown error ")
  core.sb_int(sb, n)
  return texts.done(sb)
}

# The system answered with an error: n is what it gave, below 0.
fn fail(n, name) {
  n = 0 - n
  args = 0
  if name == kinds.MISSING {
    args = errors.tuple2(core.small(n), text_of_error(n))
  } else {
    args = tuple3(core.small(n), text_of_error(n), name)
  }
  e = errors.make(errors.type_of_number(n), args)
  errors.raise(errors.prepare(e, args))
}

fn fail_two(n, name, other) {
  n = 0 - n
  args = errors.tuple(5)
  store(args + 8, core.small(n))
  store(args + 16, text_of_error(n))
  store(args + 24, name)
  store(args + 32, kinds.NONE)
  store(args + 40, other)
  e = errors.make(errors.type_of_number(n), args)
  errors.raise(errors.prepare(e, args))
}

fn unsupported(text) {
  errors.fail(kinds.UNSUPPORTED_OPERATION, text)
}

fn check_open(f) {
  if has(f, CLOSED) {
    if has(f, MEMORY) or has(f, BINARY) {
      if has(f, MEMORY) {
        errors.value_error("I/O operation on closed file")
      }
      if has(f, READS) {
        errors.value_error("read of closed file")
      }
      errors.value_error("write to closed file")
    }
    errors.value_error("I/O operation on closed file.")
  }
}

fn check_reads(f) {
  check_open(f)
  if not has(f, READS) {
    if has(f, BINARY) {
      unsupported("read")
    }
    unsupported("not readable")
  }
}

fn check_writes(f) {
  check_open(f)
  if not has(f, WRITES) {
    if has(f, BINARY) {
      unsupported("write")
    }
    unsupported("not writable")
  }
}

# ---------------------------------------------------------------- opening

# The name of a file as bytes with a 0 at the end.
fn path_of(name) {
  v = as_path(name)
  p = 0
  n = 0
  if texts.is_text(v) {
    p = codecs.encode(v, codecs.UTF_8, codecs.ESCAPE)
    n = codecs.SIZE
  } else {
    p = load(v + 16)
    n = load32(v + 4)
  }
  q = core.alloc_plain(n + 8)
  mem_copy(q, p, n)
  store8(q + n, 0)
  for i in 0..<n {
    if load8(q + i) == 0 {
      errors.value_error("embedded null byte")
    }
  }
  return q
}

# A text or bytes for what names a file.
fn as_path(name) {
  v = types.inside(name)
  if texts.is_text(v) or types.kind(v) == kinds.BYTES {
    return v
  }
  f = types.special(name, "__fspath__")
  if f != kinds.MISSING {
    v = types.inside(ops.call_own0(f, name))
    if texts.is_text(v) or types.kind(v) == kinds.BYTES {
      return v
    }
  }
  errors.fail_for("expected str, bytes or os.PathLike object, not ", name, "")
}

fn fail_mode(mode) {
  errors.value_error(texts.join2("invalid mode: ", show.repr(mode)))
}

# How open() opens it.
let CREATE = 64
let ONLY_NEW = 128
let EMPTY = 512
let AT_END = 1024
let CLOSE_AT_START = 524288

fn want_text_or_none(v, place, what) {
  if v == kinds.MISSING or v == kinds.NONE {
    return kinds.NONE
  }
  x = types.inside(v)
  if not texts.is_text(x) {
    errors.fail5(kinds.TYPE_ERROR, "open() argument '", what, "' must be str or None, not ", types.name_of(v), "")
  }
  return x
}

fn b_open(name, mode, buffering, encoding, how, newline, closefd, opener) {
  if mode == kinds.MISSING {
    mode = "r"
  }
  mode = types.inside(mode)
  if not texts.is_text(mode) {
    errors.fail_for("open() argument 'mode' must be str, not ", mode, "")
  }
  path = 0
  v = types.inside(name)
  number = ops.index_or(v)
  if number == kinds.MISSING {
    # From here on a Path is its text.
    v = as_path(name)
    name = v
  }
  room = -1
  if buffering != kinds.MISSING {
    room = ops.plain(ops.index(buffering))
  }
  encoding = want_text_or_none(encoding, 4, "encoding")
  how = want_text_or_none(how, 5, "errors")
  newline = want_text_or_none(newline, 6, "newline")
  flags = 0
  ways = 0
  plus = false
  text = false
  new_one = false
  for i in 0..<texts.size(mode) {
    c = texts.at(mode, i)
    for j in 0..<i {
      if texts.at(mode, j) == c {
        fail_mode(mode)
      }
    }
    if c == 114 {
      ways += 1
      flags = bit_or(flags, READS)
    } else if c == 119 {
      ways += 1
      flags = bit_or(flags, WRITES)
    } else if c == 97 {
      ways += 1
      flags = bit_or(flags, WRITES + APPENDS)
    } else if c == 120 {
      ways += 1
      new_one = true
      flags = bit_or(flags, WRITES)
    } else if c == 43 {
      plus = true
    } else if c == 98 {
      flags = bit_or(flags, BINARY)
    } else if c == 116 {
      text = true
    } else {
      fail_mode(mode)
    }
  }
  binary = bit_and(flags, BINARY) != 0
  if text and binary {
    errors.value_error("can't have text and binary mode at once")
  }
  if ways > 1 {
    errors.value_error("must have exactly one of create/read/write/append mode")
  }
  if ways == 0 {
    errors.value_error("Must have exactly one of create/read/write/append mode and at most one plus")
  }
  if binary and encoding != kinds.NONE {
    errors.value_error("binary mode doesn't take an encoding argument")
  }
  if binary and how != kinds.NONE {
    errors.value_error("binary mode doesn't take an errors argument")
  }
  if binary and newline != kinds.NONE {
    errors.value_error("binary mode doesn't take a newline argument")
  }
  if room == 0 and not binary {
    errors.value_error("can't have unbuffered text I/O")
  }
  if newline != kinds.NONE {
    if not (texts.equal(newline, "") or texts.equal(newline, "\n") or texts.equal(newline, "\r") or texts.equal(newline, "\r\n")) {
      errors.value_error(texts.join2("illegal newline value: ", show.repr(newline)))
    }
  }
  start = flags
  if plus {
    flags = bit_or(flags, READS + WRITES)
  }
  # What was written before may be what is read now.
  flush_all()
  fd = 0
  if number != kinds.MISSING {
    fd = ops.plain(number)
    if fd < 0 {
      errors.value_error("negative file descriptor")
    }
    flags = bit_or(flags, GIVEN)
    about = core.alloc(160)
    n = system(5, fd, real(about))
    if n < 0 {
      fail(n, kinds.MISSING)
    }
  } else {
    if closefd != kinds.MISSING {
      if not ops.truth(closefd) {
        errors.value_error("Cannot use closefd=False with file name")
      }
    }
    o = 0
    if plus {
      o = 2
    } else if bit_and(flags, WRITES) != 0 {
      o = 1
    }
    if bit_and(start, APPENDS) != 0 {
      o += CREATE + AT_END
    } else if new_one {
      o += CREATE + ONLY_NEW
    } else if bit_and(start, WRITES) != 0 {
      o += CREATE + EMPTY
    }
    path = path_of(v)
    fd = system(2, real(path), o + CLOSE_AT_START, 438)
    if fd < 0 {
      fail(fd, v)
    }
    about = core.alloc(160)
    n = system(5, fd, real(about))
    if n >= 0 and bit_and(load32(about + 24), 61440) == 16384 {
      system(3, fd)
      fail(-21, v)
    }
  }
  type = kinds.FILE_TYPE
  if binary {
    type = kinds.BUFFERED_READER_TYPE
    if plus {
      type = kinds.BUFFERED_RANDOM_TYPE
    } else if bit_and(flags, WRITES) != 0 {
      type = kinds.BUFFERED_WRITER_TYPE
    }
    if room == 0 {
      type = kinds.FILE_IO_TYPE
    }
  }
  if closefd != kinds.MISSING {
    if not ops.truth(closefd) {
      flags = bit_or(flags, GIVEN)
    }
  }
  f = new(type, bit_or(flags, FRESH), fd, name, mode)
  if binary {
    store(f + 32, mode_of_binary(mode, plus, flags, new_one))
    if room == 0 {
      give(f, BY_LINE)
    }
  } else {
    if encoding != kinds.NONE {
      if not texts.equal(encoding, "locale") {
        store(f + 144, encoding)
      }
    }
    code = codecs.number_of(load(f + 144))
    store(f + 40, code)
    store(f + 48, codecs.way_of(how))
    store(f + 96, newline)
    if newline == kinds.NONE {
      give(f, TRANSLATES)
    }
    if room == 1 or is_terminal(fd) and bit_and(flags, WRITES) != 0 {
      give(f, BY_LINE)
    }
  }
  if bit_and(flags, WRITES) != 0 {
    if bit_and(flags, APPENDS) != 0 {
      system(8, fd, 0, 2)
    }
    store(f + 160, OPEN)
    OPEN = f
  }
  return f
}

fn mode_of_binary(mode, plus, flags, new_one) {
  if new_one {
    if plus {
      return "xb+"
    }
    return "xb"
  }
  if bit_and(flags, APPENDS) != 0 {
    if plus {
      return "ab+"
    }
    return "ab"
  }
  if plus {
    return "rb+"
  }
  if bit_and(flags, WRITES) != 0 {
    return "wb"
  }
  return "rb"
}

fn is_terminal(fd) {
  about = core.alloc(64)
  return system(16, fd, 21505, real(about)) == 0
}

# ---------------------------------------------------------------- reading

# Gets more behind what is there. Answers how many bytes: 0 at the end.
fn fill(f) {
  room = load(f + 152)
  if room == 0 {
    room = ROOM
    p = core.alloc_plain(room)
    store(f + 56, p)
    store(f + 64, p)
    store(f + 72, p)
    store(f + 152, room)
  }
  first = load(f + 56)
  next = load(f + 64)
  left = load(f + 72) - next
  if left * 2 > room {
    # A line longer than that.
    p = core.alloc_plain(room * 4)
    mem_copy(p, next, left)
    store(f + 56, p)
    store(f + 152, room * 4)
    first = p
    room *= 4
  } else if next > first {
    mem_copy(first, next, left)
  }
  store(f + 64, first)
  store(f + 72, first + left)
  if has(f, WRITES) {
    flush(f)
  }
  signals.before_reading(load(f + 16))
  n = system(0, load(f + 16), real(first + left), room - left)
  while n == -4 {
    signals.look()
    n = system(0, load(f + 16), real(first + left), room - left)
  }
  if n < 0 {
    fail(n, kinds.MISSING)
  }
  store(f + 72, first + left + n)
  if has(f, FRESH) and not has(f, BINARY) {
    drop(f, FRESH)
    code = load(f + 40)
    if code == codecs.UTF_8_SIG {
      while load(f + 72) - load(f + 64) < 3 {
        if fill(f) == 0 {
          break
        }
      }
      p = load(f + 64)
      if load(f + 72) - p >= 3 {
        if load8(p) == 239 and load8(p + 1) == 187 and load8(p + 2) == 191 {
          store(f + 64, p + 3)
        }
      }
      return load(f + 72) - load(f + 64)
    }
    if code >= codecs.UTF_16 {
      # All of it, as UTF-8 from now on.
      if n > 0 {
        while fill(f) > 0 {
          n = 1
        }
      }
      p = load(f + 64)
      t = codecs.decode(p, load(f + 72) - p, code, load(f + 48))
      q = codecs.encode(t, codecs.UTF_8, codecs.PASS)
      store(f + 56, q)
      store(f + 64, q)
      store(f + 72, q + codecs.SIZE)
      store(f + 152, codecs.SIZE)
      return codecs.SIZE
    }
  }
  return n
}

# The bytes from p to q as the file gives them.
fn piece(f, p, q) {
  if has(f, BINARY) {
    return bytes.of(kinds.BYTES, p, q - p)
  }
  code = load(f + 40)
  if code == codecs.UTF_8_SIG or code >= codecs.UTF_16 {
    code = codecs.UTF_8
  }
  return codecs.decode(p, q - p, code, load(f + 48))
}

# The next line with its end, or MISSING.
fn next_line(f) {
  if types.kind(f) != kinds.FILE {
    # An object of the program that stands for a file.
    t = types.inside(calls_readline(f))
    if texts.size(t) == 0 {
      return kinds.MISSING
    }
    return t
  }
  check_reads(f)
  if has(f, MEMORY) {
    return memory_line(f, -1)
  }
  return line(f, -1)
}

fn calls_readline(f) {
  return ops.call_own0(types.find(types.of(f), "readline"), f)
}

fn line(f, most) {
  only_lf = has(f, BINARY) or not has(f, TRANSLATES) and load(f + 96) != kinds.NONE and texts.size(load(f + 96)) > 0
  i = 0
  while true {
    p = load(f + 64)
    end = load(f + 72)
    q = p + i
    c = 0
    if only_lf {
      while q < end {
        if load8(q) == 10 {
          c = 10
          break
        }
        q += 1
      }
    } else {
      # Eight at a time while there is nothing below 14.
      while true {
        while q + 8 <= end {
          x = load(q)
          if bit_and(bit_and(x - 0x0E0E0E0E0E0E0E0E, bit_xor(x, -1)), -9187201950435737472) != 0 {
            break
          }
          q += 8
        }
        stop = q + 8
        while q < end and q < stop {
          c = load8(q)
          if c == 10 or c == 13 {
            break
          }
          c = 0
          q += 1
        }
        if c != 0 or q >= end {
          break
        }
      }
    }
    if most >= 0 and has(f, BINARY) and q - p >= most {
      # No more than so many.
      if c == 0 or q - p >= most {
        store(f + 64, p + most)
        return piece(f, p, p + most)
      }
    }
    if c == 10 {
      give(f, WITH_LF)
      store(f + 64, q + 1)
      return piece(f, p, q + 1)
    }
    if c == 13 {
      i = q - p
      if q + 1 == end {
        if fill(f) > 0 {
          continue
        }
        p = load(f + 64)
        q = p + i
        end = load(f + 72)
      }
      two = false
      if q + 1 < end {
        two = load8(q + 1) == 10
      }
      size = 1
      if two {
        size = 2
        give(f, WITH_BOTH)
      } else {
        give(f, WITH_CR)
      }
      store(f + 64, q + size)
      if has(f, TRANSLATES) {
        store8(q, 10)
        return piece(f, p, q + 1)
      }
      return piece(f, p, q + size)
    }
    i = end - p
    if fill(f) == 0 {
      p = load(f + 64)
      end = load(f + 72)
      if p == end {
        return kinds.MISSING
      }
      store(f + 64, end)
      return piece(f, p, end)
    }
  }
}

# From p to end with \n for \r\n and \r: where it ends now.
fn translated(f, p, end) {
  q = p
  while p < end {
    c = load8(p)
    p += 1
    if c == 13 {
      c = 10
      two = false
      if p < end {
        two = load8(p) == 10
      }
      if two {
        p += 1
        give(f, WITH_BOTH)
      } else {
        give(f, WITH_CR)
      }
    } else if c == 10 {
      give(f, WITH_LF)
    }
    store8(q, c)
    q += 1
  }
  return q
}

fn read_all(f) {
  if has(f, FRESH) and has(f, BINARY) or load(f + 152) == 0 {
    # Room for all of it at once.
    about = core.alloc(160)
    if system(5, load(f + 16), real(about)) == 0 {
      size = load(about + 48)
      if size > ROOM and size < 1099511627776 and load(f + 152) == 0 {
        p = core.alloc_plain(size + 64)
        store(f + 56, p)
        store(f + 64, p)
        store(f + 72, p)
        store(f + 152, size + 64)
      }
    }
  }
  while true {
    # `fill` makes more room when half of it is used: here only when all is.
    left = load(f + 152) - (load(f + 72) - load(f + 56))
    if left < 16 or has(f, FRESH) or load(f + 152) == 0 {
      if fill(f) == 0 {
        break
      }
    } else {
      signals.before_reading(load(f + 16))
      n = system(0, load(f + 16), real(load(f + 72)), left)
      if n < 0 {
        if n != -4 {
          fail(n, kinds.MISSING)
        }
        signals.look()
      }
      if n == 0 {
        break
      }
      if n > 0 {
        store(f + 72, load(f + 72) + n)
      }
    }
  }
  p = load(f + 64)
  end = load(f + 72)
  store(f + 64, end)
  if has(f, TRANSLATES) {
    end = translated(f, p, end)
  }
  return piece(f, p, end)
}

# n characters (or bytes).
fn read_some(f, n) {
  if has(f, BINARY) {
    while load(f + 72) - load(f + 64) < n {
      if fill(f) == 0 {
        break
      }
    }
    p = load(f + 64)
    end = load(f + 72)
    if end - p > n {
      end = p + n
    }
    store(f + 64, end)
    return piece(f, p, end)
  }
  # How many bytes that is.
  i = 0
  k = 0
  code = load(f + 40)
  one_byte = code == codecs.ASCII or code == codecs.LATIN_1
  while k < n {
    if load(f + 64) + i + 4 > load(f + 72) {
      fill(f)
    }
    p = load(f + 64)
    end = load(f + 72)
    if p + i >= end {
      break
    }
    c = load8(p + i)
    size = 1
    if not one_byte {
      if c >= 240 {
        size = 4
      } else if c >= 224 {
        size = 3
      } else if c >= 192 {
        size = 2
      }
    }
    if c == 13 and has(f, TRANSLATES) and p + i + 1 < end {
      if load8(p + i + 1) == 10 {
        size = 2
      }
    }
    i += size
    if p + i > end {
      i = end - p
    }
    k += 1
  }
  p = load(f + 64)
  end = p + i
  store(f + 64, end)
  if has(f, TRANSLATES) {
    end = translated(f, p, end)
  }
  return piece(f, p, end)
}

fn how_many(v) {
  if v == kinds.MISSING or v == kinds.NONE {
    return -1
  }
  n = ops.index_or(v)
  if n == kinds.MISSING {
    errors.fail_for("argument should be integer or None, not '", v, "'")
  }
  return ops.plain(n)
}

fn m_read(f, size) {
  check_reads(f)
  n = how_many(size)
  if has(f, MEMORY) {
    return memory_read(f, n)
  }
  if n < 0 {
    return read_all(f)
  }
  return read_some(f, n)
}

fn m_readline(f, size) {
  check_reads(f)
  n = how_many(size)
  r = 0
  if has(f, MEMORY) {
    r = memory_line(f, n)
  } else {
    r = line(f, n)
    if n >= 0 and r != kinds.MISSING and not has(f, BINARY) {
      if texts.size(r) > n {
        # The rest is still to come.
        code = load(f + 40)
        rest = texts.part(r, n, texts.size(r) - n)
        q = codecs.encode(rest, codecs.UTF_8, codecs.PASS)
        store(f + 64, load(f + 64) - codecs.SIZE)
        mem_copy(load(f + 64), q, codecs.SIZE)
        r = texts.part(r, 0, n)
      }
    }
  }
  if r == kinds.MISSING {
    if has(f, BINARY) {
      return bytes.new(kinds.BYTES, 0)
    }
    return ""
  }
  return r
}

fn m_readlines(f, hint) {
  check_reads(f)
  most = how_many(hint)
  l = core.list_new(16)
  size = 0
  while true {
    t = next_line(f)
    if t == kinds.MISSING {
      break
    }
    core.lpush(l, t)
    size += load32(t + 4)
    if most > 0 and size >= most {
      break
    }
  }
  return l
}

fn m_next(f) {
  r = next_line(f)
  if r == kinds.MISSING {
    errors.stop_iteration(kinds.NONE)
  }
  return r
}

fn m_iter(f) {
  check_open(f)
  return f
}

fn m_peek(f, size) {
  check_reads(f)
  if load(f + 64) == load(f + 72) {
    fill(f)
  }
  return piece(f, load(f + 64), load(f + 72))
}

fn m_readinto(f, b) {
  check_reads(f)
  x = bytes.want(b)
  r = 0
  if has(f, MEMORY) {
    r = memory_read(f, load32(x + 4))
  } else {
    r = read_some(f, load32(x + 4))
  }
  mem_copy(load(x + 16), load(r + 16), load32(r + 4))
  return core.small(load32(r + 4))
}

# ---------------------------------------------------------------- writing

# The n bytes at p.
fn put(f, p, n) {
  if has(f, STD) {
    for i in 0..<n {
      core.out_byte(load8(p + i))
    }
    return 0
  }
  if load(f + 64) != load(f + 72) {
    # What was read ahead does not count.
    system(8, load(f + 16), load(f + 64) - load(f + 72), 1)
    store(f + 64, load(f + 72))
  }
  if load(f + 80) == 0 {
    store(f + 80, core.alloc_plain(MANY))
  }
  used = load(f + 88)
  if used + n > MANY {
    flush(f)
    used = 0
    if n >= MANY {
      put_now(f, p, n)
      return 0
    }
  }
  mem_copy(load(f + 80) + used, p, n)
  store(f + 88, used + n)
}

fn put_now(f, p, n) {
  while n > 0 {
    k = system(1, load(f + 16), real(p), n)
    if k < 0 {
      if k == -4 {
        signals.look()
        continue
      }
      store(f + 88, 0)
      fail(k, kinds.MISSING)
    }
    p += k
    n -= k
  }
}

fn flush(f) {
  if has(f, STD) {
    core.out_flush()
    return 0
  }
  n = load(f + 88)
  if n > 0 {
    store(f + 88, 0)
    put_now(f, load(f + 80), n)
  }
}

# All files that are open: at the end of the program, and before others see
# what is in them.
fn flush_all() {
  f = OPEN
  while f != 0 {
    if load(f + 88) > 0 and not has(f, CLOSED) {
      flush(f)
    }
    f = load(f + 160)
  }
}

fn write_text(f, t) {
  if load(f + 8) == WRITES + STD {
    p = texts.chars(t)
    n = texts.size(t)
    for i in 0..<n {
      if bit_and(load32(p + 4 * i), -2048) == 0xD800 {
        codecs.encode(t, codecs.UTF_8, codecs.STRICT)
      }
    }
    texts.out(t)
    if core.BY_LINE == 1 {
      if texts.find_chars(p, p + 4 * n, texts.chars("\n"), 1) != 0 {
        core.out_flush()
      }
    }
    return 0
  }
  check_writes(f)
  if has(f, BINARY) {
    errors.type_error("a bytes-like object is required, not 'str'")
  }
  if has(f, MEMORY) {
    memory_write(f, translate_for_memory(f, t))
    return 0
  }
  s = t
  newline = load(f + 96)
  if newline != kinds.NONE and newline != "\n" {
    if texts.size(newline) > 0 {
      s = with_ends(t, newline)
    }
  }
  code = load(f + 40)
  if code == codecs.UTF_16 or code == codecs.UTF_32 or code == codecs.UTF_8_SIG {
    # The mark only once.
    if not has(f, FRESH) {
      if code == codecs.UTF_16 {
        code = codecs.UTF_16_LE
      } else if code == codecs.UTF_32 {
        code = codecs.UTF_32_LE
      } else {
        code = codecs.UTF_8
      }
    }
  }
  drop(f, FRESH)
  p = codecs.encode(s, code, load(f + 48))
  put(f, p, codecs.SIZE)
  if has(f, BY_LINE) {
    q = texts.chars(t)
    if texts.find_chars(q, q + 4 * texts.size(t), texts.chars("\n"), 1) != 0 {
      flush(f)
    }
  }
}

fn with_ends(t, newline) {
  sb = core.sb_new()
  p = texts.chars(t)
  for i in 0..<texts.size(t) {
    c = load32(p + 4 * i)
    if c == 10 {
      texts.add(sb, newline)
    } else {
      core.sb_char(sb, c)
    }
  }
  return texts.done(sb)
}

fn m_write(f, v) {
  x = types.inside(v)
  check_writes(f)
  if has(f, BINARY) {
    b = bytes.want(v)
    if has(f, MEMORY) {
      memory_write(f, b)
    } else {
      put(f, load(b + 16), load32(b + 4))
      if has(f, BY_LINE) {
        flush(f)
      }
    }
    return core.small(load32(b + 4))
  }
  if not texts.is_text(x) {
    if has(f, MEMORY) {
      errors.fail_for("string argument expected, got '", v, "'")
    }
    errors.fail_for("write() argument must be str, not ", v, "")
  }
  write_text(f, x)
  return core.small(texts.size(x))
}

fn m_writelines(f, v) {
  check_writes(f)
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      break
    }
    m_write(f, x)
  }
  return kinds.NONE
}

fn m_flush(f) {
  check_open(f)
  flush(f)
  return kinds.NONE
}

fn m_close(f) {
  if has(f, CLOSED) {
    return kinds.NONE
  }
  if has(f, MEMORY) {
    give(f, CLOSED)
    return kinds.NONE
  }
  flush(f)
  give(f, CLOSED)
  if not has(f, GIVEN) or load(f + 16) > 2 {
    if not has(f, STD) {
      system(3, load(f + 16))
    }
  }
  # Off the list of those that are open.
  at = OPEN
  if at == f {
    OPEN = load(f + 160)
  } else {
    while at != 0 {
      if load(at + 160) == f {
        store(at + 160, load(f + 160))
        break
      }
      at = load(at + 160)
    }
  }
  return kinds.NONE
}

fn m_enter(f) {
  check_open(f)
  return f
}

fn m_exit(f, a, b, c) {
  m_close(f)
  return kinds.NONE
}

# ---------------------------------------------------------------- the place in a file

fn m_tell(f) {
  check_open(f)
  if has(f, MEMORY) {
    return core.small(load(f + 128))
  }
  n = system(8, load(f + 16), 0, 1)
  if n < 0 {
    fail(n, kinds.MISSING)
  }
  return core.small(n - (load(f + 72) - load(f + 64)) + load(f + 88))
}

fn m_seek(f, offset, from) {
  check_open(f)
  n = ops.plain(ops.index(offset))
  how = 0
  if from != kinds.MISSING {
    how = ops.plain(ops.index(from))
  }
  if not below(how, 3) {
    sb = core.sb_new()
    if has(f, MEMORY) or has(f, BINARY) {
      texts.add(sb, "invalid whence (")
      show.add_whole(sb, core.small(how))
      texts.add(sb, ", should be 0, 1 or 2)")
    } else {
      texts.add(sb, "invalid whence (")
      show.add_whole(sb, core.small(how))
      texts.add(sb, ", should be 0, 1 or 2)")
    }
    errors.value_error(texts.done(sb))
  }
  if not has(f, BINARY) and n != 0 {
    if how == 1 {
      unsupported("can't do nonzero cur-relative seeks")
    }
    if how == 2 {
      unsupported("can't do nonzero end-relative seeks")
    }
  }
  if how == 0 and n < 0 {
    sb = core.sb_new()
    if has(f, MEMORY) {
      texts.add(sb, "Negative seek position ")
      if has(f, BINARY) {
        sb = core.sb_new()
        texts.add(sb, "negative seek value ")
      }
    } else {
      texts.add(sb, "negative seek position ")
    }
    show.add_whole(sb, core.small(n))
    errors.value_error(texts.done(sb))
  }
  if has(f, MEMORY) {
    if how == 1 {
      n += load(f + 128)
    } else if how == 2 {
      n += load(f + 112)
    }
    if n < 0 {
      n = 0
    }
    store(f + 128, n)
    return core.small(n)
  }
  flush(f)
  if how == 1 {
    n -= load(f + 72) - load(f + 64)
  }
  store(f + 64, load(f + 72))
  r = system(8, load(f + 16), n, how)
  if r < 0 {
    if r == -29 {
      unsupported("underlying stream is not seekable")
    }
    fail(r, kinds.MISSING)
  }
  if r == 0 {
    give(f, FRESH)
  }
  return core.small(r)
}

fn m_truncate(f, size) {
  check_writes(f)
  n = how_many(size)
  if n < 0 {
    n = core.untag(m_tell(f))
  }
  if has(f, MEMORY) {
    if n < load(f + 112) {
      store(f + 112, n)
    }
    return core.small(n)
  }
  flush(f)
  r = system(77, load(f + 16), n)
  if r < 0 {
    fail(r, kinds.MISSING)
  }
  return core.small(n)
}

fn m_fileno(f) {
  check_open(f)
  if has(f, MEMORY) {
    unsupported("fileno")
  }
  return core.small(load(f + 16))
}

fn m_isatty(f) {
  check_open(f)
  if has(f, MEMORY) {
    return kinds.FALSE
  }
  return core.truth(is_terminal(load(f + 16)))
}

fn m_readable(f) {
  check_open(f)
  return core.truth(has(f, READS))
}

fn m_writable(f) {
  check_open(f)
  return core.truth(has(f, WRITES))
}

fn m_seekable(f) {
  check_open(f)
  if has(f, MEMORY) {
    return kinds.TRUE
  }
  return core.truth(system(8, load(f + 16), 0, 1) >= 0)
}

# sys.stdout.reconfigure(…)
fn m_reconfigure(f, encoding, how, newline, by_line, through) {
  if encoding != kinds.MISSING and encoding != kinds.NONE {
    store(f + 40, codecs.number_of(encoding))
    store(f + 144, encoding)
  }
  if how != kinds.MISSING and how != kinds.NONE {
    store(f + 48, codecs.way_of(how))
  }
  if newline != kinds.MISSING {
    store(f + 96, newline)
  }
  if by_line != kinds.MISSING and by_line != kinds.NONE {
    if ops.truth(by_line) {
      if has(f, STD) {
        core.rt_by_line()
      } else {
        give(f, BY_LINE)
      }
    }
  }
  return kinds.NONE
}

# ---------------------------------------------------------------- attributes

fn a_name(f) {
  return load(f + 24)
}

fn a_mode(f) {
  return load(f + 32)
}

fn a_encoding(f) {
  if has(f, MEMORY) {
    return kinds.NONE
  }
  return load(f + 144)
}

fn a_errors(f) {
  if has(f, MEMORY) {
    return kinds.NONE
  }
  way = load(f + 48)
  if way == codecs.IGNORE {
    return "ignore"
  }
  if way == codecs.REPLACE {
    return "replace"
  }
  if way == codecs.BACKSLASH {
    return "backslashreplace"
  }
  if way == codecs.ESCAPE {
    return "surrogateescape"
  }
  if way == codecs.XML {
    return "xmlcharrefreplace"
  }
  return "strict"
}

fn a_closed(f) {
  return core.truth(has(f, CLOSED))
}

fn a_line_buffering(f) {
  if has(f, STD) {
    return core.truth(core.BY_LINE == 1)
  }
  return core.truth(has(f, BY_LINE))
}

fn a_newlines(f) {
  l = core.list_new(3)
  if has(f, WITH_CR) {
    core.lpush(l, "\r")
  }
  if has(f, WITH_LF) {
    core.lpush(l, "\n")
  }
  if has(f, WITH_BOTH) {
    core.lpush(l, "\r\n")
  }
  if load32(l + 4) == 0 {
    return kinds.NONE
  }
  if load32(l + 4) == 1 {
    return load(load(l + 16))
  }
  return lists.to_tuple(l)
}

# The same file for bytes.
fn a_buffer(f) {
  if has(f, MEMORY) or has(f, BINARY) {
    return f
  }
  type = kinds.BUFFERED_READER_TYPE
  if has(f, WRITES) {
    type = kinds.BUFFERED_WRITER_TYPE
    if has(f, READS) {
      type = kinds.BUFFERED_RANDOM_TYPE
    }
  }
  flush(f)
  g = new(type, bit_or(bit_and(load(f + 8), READS + WRITES + STD + BY_LINE + GIVEN), BINARY), load(f + 16), load(f + 24), load(f + 32))
  store(g + 56, load(f + 56))
  store(g + 64, load(f + 64))
  store(g + 72, load(f + 72))
  store(g + 152, load(f + 152))
  if has(f, WRITES) and not has(f, STD) {
    store(g + 160, OPEN)
    OPEN = g
  }
  return g
}

fn m_detach(f) {
  g = a_buffer(f)
  give(f, CLOSED)
  return g
}

fn add_repr(sb, f) {
  texts.add(sb, "<")
  texts.add(sb, load(types.of(f) + 8))
  if has(f, MEMORY) {
    texts.add(sb, " object at 0x")
    show.add_hex(sb, f, 12)
    texts.add(sb, ">")
    return 0
  }
  texts.add(sb, " name=")
  show.add_repr(sb, load(f + 24))
  if not has(f, BINARY) or load32(f + 4) == kinds.FILE_IO_TYPE {
    texts.add(sb, " mode=")
    show.add_repr(sb, load(f + 32))
    if has(f, BINARY) {
      texts.add(sb, " closefd=True>")
      return 0
    }
    texts.add(sb, " encoding=")
    show.add_repr(sb, load(f + 144))
  }
  texts.add(sb, ">")
}

# ---------------------------------------------------------------- in memory

fn b_string_io(v, newline) {
  f = new(kinds.STRING_IO_TYPE, READS + WRITES + MEMORY, -1, kinds.NONE, kinds.NONE)
  store(f + 96, "\n")
  if newline != kinds.MISSING {
    store(f + 96, newline)
    if newline == kinds.NONE {
      give(f, TRANSLATES)
    }
  }
  if v != kinds.MISSING and v != kinds.NONE {
    t = types.inside(v)
    if not texts.is_text(t) {
      errors.fail_for("initial_value must be str or None, not ", v, "")
    }
    memory_write(f, translate_for_memory(f, t))
    store(f + 128, 0)
  }
  return f
}

fn translate_for_memory(f, t) {
  if has(f, TRANSLATES) {
    p = texts.chars(t)
    n = texts.size(t)
    if texts.find_chars(p, p + 4 * n, texts.chars("\r"), 1) != 0 {
      sb = core.sb_new()
      i = 0
      while i < n {
        c = load32(p + 4 * i)
        i += 1
        if c == 13 {
          c = 10
          if i < n {
            if load32(p + 4 * i) == 10 {
              i += 1
            }
          }
        }
        core.sb_char(sb, c)
      }
      return texts.done(sb)
    }
    return t
  }
  newline = load(f + 96)
  if texts.size(newline) == 0 or texts.equal(newline, "\n") {
    return t
  }
  return with_ends(t, newline)
}

fn b_bytes_io(v) {
  f = new(kinds.BYTES_IO_TYPE, READS + WRITES + MEMORY + BINARY, -1, kinds.NONE, kinds.NONE)
  if v != kinds.MISSING and v != kinds.NONE {
    memory_write(f, bytes.want(v))
    store(f + 128, 0)
  }
  return f
}

# How many bytes one item has: a character, or a byte.
fn unit(f) {
  if has(f, BINARY) {
    return 1
  }
  return 4
}

fn memory_write(f, v) {
  u = unit(f)
  n = load32(v + 4)
  p = 0
  if u == 1 {
    p = load(v + 16)
  } else {
    p = texts.chars(v)
  }
  size = load(f + 112)
  at = load(f + 128)
  if at + n > load(f + 120) {
    room = 2 * (at + n) + 64
    q = core.alloc_plain(u * room)
    mem_copy(q, load(f + 104), u * size)
    store(f + 104, q)
    store(f + 120, room)
  }
  if at > size {
    mem_fill(load(f + 104) + u * size, 0, u * (at - size))
  }
  mem_copy(load(f + 104) + u * at, p, u * n)
  if at + n > size {
    store(f + 112, at + n)
  }
  store(f + 128, at + n)
}

# The items from i up to j.
fn memory_part(f, i, j) {
  u = unit(f)
  p = load(f + 104) + u * i
  if u == 1 {
    return bytes.of(kinds.BYTES, p, j - i)
  }
  return texts.from(p, j - i)
}

fn memory_read(f, n) {
  at = load(f + 128)
  size = load(f + 112)
  if at > size {
    at = size
  }
  end = size
  if n >= 0 and at + n < size {
    end = at + n
  }
  store(f + 128, end)
  return memory_part(f, at, end)
}

fn memory_line(f, most) {
  u = unit(f)
  at = load(f + 128)
  size = load(f + 112)
  if at >= size or most == 0 {
    return kinds.MISSING
  }
  p = load(f + 104)
  any = false
  if u == 4 {
    any = texts.size(load(f + 96)) == 0
    if load(f + 96) == kinds.NONE {
      any = false
    }
  }
  i = at
  while i < size {
    c = 0
    if u == 1 {
      c = load8(p + i)
    } else {
      c = load32(p + 4 * i)
    }
    i += 1
    if c == 10 or most > 0 and i - at >= most {
      break
    }
    if any and c == 13 {
      if i < size {
        if load32(p + 4 * i) == 10 {
          i += 1
        }
      }
      break
    }
  }
  store(f + 128, i)
  return memory_part(f, at, i)
}

fn m_getvalue(f) {
  if has(f, CLOSED) {
    errors.value_error("I/O operation on closed file")
  }
  return memory_part(f, 0, load(f + 112))
}
