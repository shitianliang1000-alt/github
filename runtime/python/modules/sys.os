# raw
# Python's module sys.

import "../../core"
import "../arith"
import "../dicts"
import "../errors"
import "../fields"
import "../files"
import "../imports"
import "../kinds"
import "../lists"
import "../ops"
import "../sets"
import "../show"
import "../signals"
import "../texts"
import "../trace"
import "../types"
import "records"

let TWO_61 = 2305843009213693951

# ---------------------------------------------------------------- what is made when the program starts

# The name that the program was started with, and what came after it.
fn argv() {
  l = lists.new(4)
  core.lpush(l, own_name())
  for i in 0..<host_arg_count() {
    core.lpush(l, argument(i))
  }
  return l
}

fn own_name() {
  if NATIVE == 1 {
    return argument(-1)
  }
  return trace.main_path()
}

fn argument(i) {
  n = host_arg_size(i)
  p = core.alloc(n + 8)
  host_arg_copy(i, p)
  return core.utf8_decode(p, n, false)
}

# Where modules are looked for: next to the program.
fn path() {
  l = lists.new(1)
  main = trace.main_path()
  n = imports.last_slash(main, texts.size(main))
  if n == 0 {
    n = 1
  }
  core.lpush(l, texts.plain(texts.part(main, 0, n)))
  return l
}

fn modules() {
  return imports.loaded()
}

fn version() {
  return "3.13.18 (main) [Osumium]"
}

fn five(a, b, c, d, e) {
  t = errors.tuple(5)
  store(t + 8, a)
  store(t + 16, b)
  store(t + 24, c)
  store(t + 32, d)
  store(t + 40, e)
  return t
}

fn version_info() {
  t = five(core.small(3), core.small(13), core.small(18), "final", core.small(0))
  return records.make(kinds.VERSION_INFO_TYPE, t)
}

fn float_info() {
  t = errors.tuple(11)
  store(t + 8, core.pack(0x7FEFFFFFFFFFFFFF))
  store(t + 16, core.small(1024))
  store(t + 24, core.small(308))
  store(t + 32, core.pack(0x0010000000000000))
  store(t + 40, core.small(-1021))
  store(t + 48, core.small(-307))
  store(t + 56, core.small(15))
  store(t + 64, core.small(53))
  store(t + 72, core.pack(0x3CB0000000000000))
  store(t + 80, core.small(2))
  store(t + 88, core.small(1))
  return records.make(kinds.FLOAT_INFO_TYPE, t)
}

fn int_info() {
  t = errors.tuple(4)
  store(t + 8, core.small(30))
  store(t + 16, core.small(4))
  store(t + 24, core.small(4300))
  store(t + 32, core.small(640))
  return records.make(kinds.INT_INFO_TYPE, t)
}

fn hash_info() {
  t = errors.tuple(9)
  store(t + 8, core.small(64))
  store(t + 16, core.small(TWO_61))
  store(t + 24, core.small(314159))
  store(t + 32, core.small(0))
  store(t + 40, core.small(1000003))
  store(t + 48, "fnv")
  store(t + 56, core.small(64))
  store(t + 64, core.small(0))
  store(t + 72, core.small(0))
  return records.make(kinds.HASH_INFO_TYPE, t)
}

fn flags() {
  t = errors.tuple(18)
  for i in 0..<18 {
    store(t + 8 + 8 * i, core.small(0))
  }
  # hash_randomization, dev_mode, utf8_mode, safe_path, int_max_str_digits
  store(t + 8 + 8 * 13, kinds.FALSE)
  store(t + 8 + 8 * 14, core.small(1))
  store(t + 8 + 8 * 16, kinds.FALSE)
  store(t + 8 + 8 * 17, core.small(4300))
  return records.make(kinds.FLAGS_TYPE, t)
}

fn nothing() {
  return lists.new(0)
}

# There is no other program that runs this one.
fn executable() {
  if NATIVE == 1 {
    name = argument(-1)
    if texts.size(name) > 0 {
      if texts.at(name, 0) == 47 {
        return name
      }
    }
  }
  return ""
}

fn platform() {
  if NATIVE == 0 {
    n = system(1019)
    if n == 1 {
      return "win32"
    }
    if n == 2 {
      return "darwin"
    }
  }
  return "linux"
}

fn stdin() {
  return files.STDIN
}

fn stdout() {
  return files.OUTPUT
}

fn stderr() {
  return files.STDERR
}

# ---------------------------------------------------------------- functions

fn getrecursionlimit() {
  return core.small(errors.DEPTH)
}

fn setrecursionlimit(limit) {
  v = ops.index(limit)
  n = ops.plain(v)
  if n < 1 {
    errors.value_error("recursion limit must be greater or equal than 1")
  }
  if n > 2147483647 {
    errors.fail(kinds.OVERFLOW_ERROR, "Python int too large to convert to C int")
  }
  errors.allow(n)
  return kinds.NONE
}

fn getswitchinterval() {
  return core.pack(bits(0.000001 * to_float(signals.INTERVAL)))
}

fn setswitchinterval(interval) {
  n = arith.number(interval)
  if n == kinds.MISSING {
    errors.fail_for("must be real number, not ", interval, "")
  }
  x = as_float(arith.point(n))
  if not (x > 0.0) {
    errors.value_error("switch interval must be strictly positive")
  }
  signals.INTERVAL = 1000000000
  if x < 1000 {
    signals.INTERVAL = truncate(1000000 * x)
  }
  if signals.INTERVAL < 1 {
    signals.INTERVAL = 1
  }
  return kinds.NONE
}

# How many bytes Python needs for an object.
fn getsizeof(v, otherwise) {
  x = types.inside(v)
  k = types.kind(x)
  n = 48
  if x == kinds.NONE {
    n = 16
  } else if x == kinds.TRUE or x == kinds.FALSE {
    n = 28
  } else if arith.is_whole(x) {
    n = 24 + 4 * ((arith.length(x) + 29) / 30)
    if n < 28 {
      n = 28
    }
  } else if core.is_float(x) {
    n = 24
  } else if k == kinds.COMPLEX {
    n = 32
  } else if texts.is_text(x) {
    n = size_of_text(x)
  } else if k == kinds.BYTES {
    n = 33 + load32(x + 4)
  } else if k == kinds.BYTEARRAY {
    n = 57 + load32(x + 4)
  } else if k == kinds.LIST {
    n = 56 + 8 * load32(x + 4)
  } else if k == kinds.TUPLE {
    n = 40 + 8 * load32(x + 4)
  } else if k == kinds.DICT {
    n = 64
    many = dicts.count(x)
    if many > 0 {
      slots = 8
      while 2 * slots / 3 < many {
        slots = 2 * slots
      }
      size = 16
      e = dicts.first(x)
      while e != 0 {
        if not texts.is_text(load(e + 8)) {
          size = 24
        }
        e = dicts.next(x, e)
      }
      n = 96 + slots + size * (2 * slots / 3)
      if slots > 128 {
        n += slots
      }
    }
  } else if k == kinds.SET or k == kinds.FROZENSET {
    n = 216
    many = sets.count(x)
    slots = 8
    while 3 * slots / 5 < many {
      slots = 4 * slots
    }
    if slots > 8 {
      n += 16 * slots
    }
  } else if k == kinds.FUNCTION {
    n = 160
  } else if k == kinds.TYPE {
    n = 1688
  }
  if v != x {
    n += 24
  }
  return core.small(n)
}

fn size_of_text(t) {
  most = 0
  n = texts.size(t)
  p = texts.chars(t)
  for i in 0..<n {
    c = load32(p + 4 * i)
    if c > most {
      most = c
    }
  }
  if most < 128 {
    return 41 + n
  }
  if most < 256 {
    return 57 + n
  }
  if most < 65536 {
    return 58 + 2 * n
  }
  return 60 + 4 * n
}

fn utf_8() {
  return "utf-8"
}

fn exc_info() {
  t = errors.tuple(3)
  e = errors.HANDLING
  if e == 0 {
    mem_fill(t + 8, 0, 24)
    return t
  }
  store(t + 8, types.of(e))
  store(t + 16, e)
  store(t + 24, fields.e_traceback(e))
  return t
}

fn exception() {
  return errors.HANDLING
}

fn intern(t) {
  if not texts.is_text(t) {
    errors.fail_for("intern() argument must be str, not ", t, "")
  }
  return types.intern(t)
}

fn getrefcount(v) {
  return core.small(2)
}

fn set_int_max_str_digits(most) {
  n = ops.plain(ops.index(most))
  if n != 0 and n < 640 {
    errors.value_error("maxdigits must be 0 or larger than 640")
  }
  show.MOST_DIGITS = n
  return kinds.NONE
}

fn get_int_max_str_digits() {
  return core.small(show.MOST_DIGITS)
}

fn ignore_one(v) {
  return kinds.NONE
}

fn nothing_there() {
  return kinds.NONE
}

fn no_frame(depth) {
  n = 0
  if depth != kinds.MISSING {
    n = ops.plain(ops.index(depth))
  }
  p = errors.FRAME - 8 * n
  if n < 0 or p <= errors.FRAMES {
    errors.value_error("call stack is not deep enough")
  }
  return fields.frame_at(p)
}

fn excepthook(type, v, tb) {
  files.flush_output()
  if errors.is_error(v) {
    if tb != kinds.NONE {
      fields.set_e_traceback(v, tb)
    }
    files.write_text(files.STDERR, trace.text_of(v))
  }
  return kinds.NONE
}

fn displayhook(v) {
  if v != kinds.NONE {
    files.write_text(files.STDOUT, texts.join2(show.repr(v), "\n"))
  }
  return kinds.NONE
}
