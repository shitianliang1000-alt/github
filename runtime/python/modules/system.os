# raw
# What os and other modules of ../library ask the system for (the hidden
# module _os). The numbers of the calls are those of Linux; where a program
# does not run on Linux itself, ../../../host/system.mjs answers them.

import "../../core"
import "../../linux"
import "../arith"
import "../bytes"
import "../codecs"
import "../errors"
import "../files"
import "../kinds"
import "../lists"
import "../ops"
import "../signals"
import "../texts"
import "../types"

let ROOM = 32768
# How a folder is opened: to read it, and not for programs that this one
# starts.
let FOLDER = 589824

# ---------------------------------------------------------------- calls

fn number(v) {
  return ops.plain(ops.index(v))
}

# A whole number of 64 bits without a sign.
fn whole(n) {
  if n >= 0 and n < core.MAX_SMALL {
    return core.small(n)
  }
  high = arith.mul(core.small(shift_right_u(n, 32)), core.small(4294967296))
  return arith.add(high, core.small(bit_and(n, 4294967295)))
}

# The name of a file with a 0 at its end; `who` is the function that wants it.
fn path_for(who, v) {
  x = types.inside(v)
  if not texts.is_text(x) and types.kind(x) != kinds.BYTES {
    if types.special(v, "__fspath__") == kinds.MISSING {
      sb = core.sb_new()
      texts.add(sb, who)
      texts.add(sb, ": path should be string, bytes")
      if texts.equal(who, "stat") {
        texts.add(sb, ", os.PathLike or integer, not ")
      } else if texts.equal(who, "listdir") or texts.equal(who, "scandir") {
        texts.add(sb, ", os.PathLike, integer or None, not ")
      } else {
        texts.add(sb, " or os.PathLike, not ")
      }
      texts.add(sb, types.name_of(v))
      errors.type_error(texts.done(sb))
    }
  }
  return files.path_of(v)
}

# The text or the bytes of what names a file.
fn fspath(v) {
  x = types.inside(v)
  if texts.is_text(x) or types.kind(x) == kinds.BYTES {
    return v
  }
  f = types.special(v, "__fspath__")
  if f == kinds.MISSING {
    errors.fail_for("expected str, bytes or os.PathLike object, not ", v, "")
  }
  r = ops.call_own0(f, v)
  x = types.inside(r)
  if texts.is_text(x) or types.kind(x) == kinds.BYTES {
    return r
  }
  errors.fail5(kinds.TYPE_ERROR, "expected ", types.name_of(v), ".__fspath__() to return str or bytes, not ", types.name_of(r), "")
}

# What an error shows as the name.
fn shown(name) {
  return files.as_path(name)
}

# Call n for a file with this name, and up to two numbers.
fn act(who, n, name, a, b) {
  p = path_for(who, name)
  r = system(core.untag(n), real(p), number(a), number(b))
  if r < 0 {
    files.fail(r, shown(name))
  }
  return core.small(r)
}

# Whether it works, without an error.
fn works(who, n, name, a) {
  return core.truth(system(core.untag(n), real(path_for(who, name)), number(a), 0) >= 0)
}

# Call n for two names.
fn act_two(who, n, name, other) {
  p = path_for(who, name)
  q = path_for(who, other)
  r = system(core.untag(n), real(p), real(q), 0)
  if r < 0 {
    files.fail_two(r, shown(name), shown(other))
  }
  return core.small(r)
}

# Call n for up to three numbers; the first one can be that of an open file.
fn act_number(n, a, b, c) {
  core.out_flush()
  if NATIVE == 0 {
    if n == core.small(62) and b != core.small(0) {
      # The host cannot call the program while that runs.
      if number(a) == system(39) and signals.answer(number(b)) == 1 {
        return core.small(0)
      }
    }
  }
  r = system(core.untag(n), number(a), number(b), number(c))
  if core.ROOM_FOR_CALLS == 0 {
    # It has sent itself a signal.
    signals.look()
  }
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  return core.small(r)
}

# ---------------------------------------------------------------- about files

fn time_at(p) {
  return core.small(load(p) * 1000000000 + load(p + 8))
}

# What stat (4), fstat (5) or lstat (6) says: mode, inode, device, links, the
# numbers of the owner and the group, size, three times in nanoseconds, the
# size of a block, how many blocks, and the device that it is.
fn about(n, what) {
  room = core.alloc(160)
  if n == core.small(5) {
    r = system(5, number(what), real(room))
    if r < 0 {
      files.fail(r, kinds.MISSING)
    }
  } else {
    r = system(core.untag(n), real(path_for("stat", what)), real(room))
    if r < 0 {
      files.fail(r, shown(what))
    }
  }
  return told(room)
}

# The same, or None when there is no such file.
fn about_or_none(n, what) {
  room = core.alloc(160)
  r = 0
  if n == core.small(5) {
    r = system(5, number(what), real(room))
  } else {
    r = system(core.untag(n), real(path_for("stat", what)), real(room))
  }
  if r < 0 {
    return kinds.NONE
  }
  return told(room)
}

fn told(room) {
  t = errors.tuple(13)
  store(t + 8, core.small(load32(room + 24)))
  store(t + 16, whole(load(room + 8)))
  store(t + 24, whole(load(room)))
  store(t + 32, whole(load(room + 16)))
  store(t + 40, core.small(load32(room + 28)))
  store(t + 48, core.small(load32(room + 32)))
  store(t + 56, whole(load(room + 48)))
  store(t + 64, time_at(room + 72))
  store(t + 72, time_at(room + 88))
  store(t + 80, time_at(room + 104))
  store(t + 88, whole(load(room + 56)))
  store(t + 96, whole(load(room + 64)))
  store(t + 104, whole(load(room + 40)))
  return t
}

# About the disk with this file: the size of a part, how many there are, how
# many are free, and how many of these everybody can have; then the same for
# files, and how long names can be.
fn about_disk(name) {
  room = core.alloc(128)
  mem_fill(room, 0, 128)
  r = system(137, real(path_for("statvfs", name)), real(room))
  if r < 0 {
    files.fail(r, shown(name))
  }
  t = errors.tuple(8)
  store(t + 8, whole(load(room + 8)))
  store(t + 16, whole(load(room + 72)))
  store(t + 24, whole(load(room + 16)))
  store(t + 32, whole(load(room + 24)))
  store(t + 40, whole(load(room + 32)))
  store(t + 48, whole(load(room + 40)))
  store(t + 56, whole(load(room + 48)))
  store(t + 64, whole(load(room + 64)))
  return t
}

# The names in a folder: texts, or bytes when its own name is bytes; with
# `all` tuples of the name, the kind (4 a folder, 8 a file, 10 a link, 0
# unknown) and the inode.
fn names_in(who, name, all) {
  fd = system(2, real(path_for(who, name)), FOLDER, 0)
  given = shown(name)
  if fd < 0 {
    files.fail(fd, given)
  }
  l = lists.new(16)
  room = core.alloc(ROOM)
  n = system(217, fd, real(room), ROOM)
  while n > 0 {
    at = 0
    while at < n {
      p = room + at
      q = p + 19
      size = 0
      while load8(q + size) != 0 {
        size += 1
      }
      dots = size < 3 and load8(q) == 46
      if dots and size == 2 {
        dots = load8(q + 1) == 46
      }
      if not dots {
        v = 0
        if texts.is_text(given) {
          v = codecs.decode(q, size, codecs.UTF_8, codecs.ESCAPE)
        } else {
          v = bytes.of(kinds.BYTES, q, size)
        }
        if all == kinds.TRUE {
          v = files.tuple3(v, core.small(load8(p + 18)), whole(load(p)))
        }
        core.lpush(l, v)
      }
      at += load8(p + 16) + 256 * load8(p + 17)
    }
    n = system(217, fd, real(room), ROOM)
  }
  system(3, fd)
  if n < 0 {
    files.fail(n, given)
  }
  return l
}

fn text_at(p, n) {
  return codecs.decode(p, n, codecs.UTF_8, codecs.ESCAPE)
}

fn getcwd() {
  room = core.alloc(4104)
  n = system(79, real(room), 4096)
  if n < 0 {
    files.fail(n, kinds.MISSING)
  }
  return text_at(room, n - 1)
}

fn readlink(name) {
  room = core.alloc(4104)
  n = system(89, real(path_for("readlink", name)), real(room), 4096)
  if n < 0 {
    files.fail(n, shown(name))
  }
  if texts.is_text(shown(name)) {
    return text_at(room, n)
  }
  return bytes.of(kinds.BYTES, room, n)
}

# Sets the times of a file, in nanoseconds; the last argument says whether a
# link stands for the file that it leads to.
fn utime(name, a, b, follow) {
  p = path_for("utime", name)
  t = core.alloc(32)
  a = number(a)
  b = number(b)
  store(t, core.floor_div(a, 1000000000))
  store(t + 8, a - load(t) * 1000000000)
  store(t + 16, core.floor_div(b, 1000000000))
  store(t + 24, b - load(t + 16) * 1000000000)
  how = 0
  if follow == kinds.FALSE {
    how = 256
  }
  r = system(280, -100, real(p), real(t), how)
  if r < 0 {
    files.fail(r, shown(name))
  }
  return kinds.NONE
}

# ---------------------------------------------------------------- open files by their numbers

fn read(fd, n) {
  n = number(n)
  if n < 0 {
    files.fail(-22, kinds.MISSING)
  }
  core.out_flush()
  b = bytes.new(kinds.BYTES, n)
  r = system(0, number(fd), real(load(b + 16)), n)
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  store32(b + 4, r)
  return b
}

fn write(fd, data) {
  b = bytes.want(data)
  core.out_flush()
  r = system(1, number(fd), real(load(b + 16)), load32(b + 4))
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  return core.small(r)
}

fn isatty(fd) {
  room = core.alloc(64)
  return core.truth(system(16, number(fd), 21505, real(room)) == 0)
}

# How many characters fit in a line of a terminal, and how many lines it has.
fn terminal_size(fd) {
  room = core.alloc(16)
  store(room, 0)
  r = system(16, number(fd), 21523, real(room))
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  lines = load32(room) mod 65536
  columns = load32(room) / 65536
  return errors.tuple2(core.small(columns), core.small(lines))
}

# ---------------------------------------------------------------- the system and other programs

fn urandom(n) {
  n = number(n)
  if n < 0 {
    errors.value_error("negative argument not allowed")
  }
  b = bytes.new(kinds.BYTES, n)
  p = load(b + 16)
  while n > 0 {
    k = system(318, real(p), core.least(n, 256), 0)
    if k <= 0 {
      errors.fail(kinds.NOT_IMPLEMENTED_ERROR, "the system gives no random numbers")
    }
    p += k
    n -= k
  }
  return b
}

fn length_at(p) {
  n = 0
  while load8(p + n) != 0 {
    n += 1
  }
  return n
}

# The variables of the environment: texts like "NAME=value".
fn variables() {
  l = lists.new(32)
  if NATIVE == 1 {
    p = linux.ARGUMENTS + 8 * load(linux.ARGUMENTS) + 16
    while load(p) != 0 {
      q = load(p) - real(0)
      core.lpush(l, text_at(q, length_at(q)))
      p += 8
    }
  }
  if NATIVE == 0 {
    n = system(1001)
    for i in 0..<n {
      size = system(1002, i, 0, 0)
      p = core.alloc_plain(size + 1)
      system(1002, i, p, size)
      core.lpush(l, text_at(p, size))
    }
  }
  return l
}

# The addresses of texts with a 0 at the end, and a 0 after them.
fn addresses(l) {
  n = load32(l + 4)
  p = core.alloc(16 * n + 8)
  mem_fill(p, 0, 16 * n + 8)
  for i in 0..<n {
    q = files.path_of(core.lget(l, i))
    store(p + 8 * i, real(q))
    # What the system knows it by would not keep it (../../heap.os).
    store(p + 8 * n + 8 + 8 * i, q)
  }
  return p
}

# Runs a command of the shell with these variables and waits for its end:
# what the system says about it.
fn shell(command, variables) {
  p = path_for("system", command)
  names = addresses(variables)
  core.out_flush()
  if NATIVE == 0 {
    return core.small(system(1004, p, names))
  }
  if NATIVE == 1 {
    words = core.alloc(32)
    sh = files.path_of("/bin/sh")
    name = files.path_of("sh")
    way = files.path_of("-c")
    store(words, real(name))
    store(words + 8, real(way))
    store(words + 16, real(p))
    store(words + 24, 0)
    child = system(57)
    if child == 0 {
      system(59, real(sh), real(words), real(names))
      system(231, 127)
    }
    if child < 0 {
      files.fail(child, kinds.MISSING)
    }
    store(words, 0)
    signals.before_the_end(child)
    while system(61, child, real(words), 0, 0) == -4 {
    }
    return core.small(load32(words))
  }
}

fn processors() {
  if NATIVE == 1 {
    return core.small(linux.count_processors())
  }
  n = system(1018)
  if n < 1 {
    n = 1
  }
  return core.small(n)
}

# The name of the system, that of the computer, the version, more about it,
# and what kind of processor there is.
fn uname() {
  room = core.alloc(400)
  r = system(63, real(room))
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  t = errors.tuple(5)
  for i in 0..<5 {
    p = room + 65 * i
    store(t + 8 + 8 * i, text_at(p, length_at(p)))
  }
  return t
}

fn strerror(code) {
  return files.text_of_error(number(code))
}

# The end of the program at once.
fn leave(code) {
  host_exit(bit_and(number(code), 255))
  unreachable()
}
