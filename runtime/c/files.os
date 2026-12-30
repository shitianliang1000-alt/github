# raw
# Files, for programs written in C: opening, closing, and reading and
# writing blocks.

import "../core"
import "memory"
import "start"
import "stream"
import "text"

let CREATE = 64
let ONLY_NEW = 128
let EMPTY = 512
let AT_END = 1024

# The way a file is opened: "r", "w+", "ab" and so on. `HOW` is what the
# system gets, and the result what the stream can do.
var HOW = 0

fn way(mode) {
  first = load8(mode)
  both = 0
  new = 0
  p = mode + 1
  while load8(p) != 0 {
    if load8(p) == 43 {
      both = 1
    } else if load8(p) == 120 {
      new = ONLY_NEW
    }
    p += 1
  }
  if first == 114 {
    HOW = 2 * both
    return stream.CAN_READ + stream.CAN_WRITE * both
  }
  if first == 119 {
    HOW = 1 + both + CREATE + EMPTY + new
    return stream.CAN_WRITE + stream.CAN_READ * both
  }
  if first == 97 {
    HOW = 1 + both + CREATE + AT_END + new
    return stream.CAN_WRITE + stream.CAN_READ * both + stream.AT_END
  }
  store32(start.ERRNO, 22)
  return 0
}

fn failed(n) {
  store32(start.ERRNO, 0 - n)
  return 0
}

# Files that are open still have to be closed at the end of the program.
fn remember(f) {
  store(f + 32, stream.FIRST)
  stream.set_first(f)
}

fn new_file(fd, flags) {
  f = memory.c_malloc(stream.SIZE)
  mem_fill(f, 0, stream.SIZE)
  store32(f, fd)
  store32(f + 4, flags)
  remember(f)
  return f
}

fn c_fopen(path, mode) {
  flags = way(mode)
  if flags == 0 {
    return 0
  }
  fd = system(2, real(path), HOW, 438)
  if fd < 0 {
    return failed(fd)
  }
  if stream.is_folder(fd) and bit_and(flags, stream.CAN_WRITE) != 0 {
    system(3, fd)
    return failed(-21)
  }
  return new_file(fd, flags)
}

fn c_fdopen(fd, mode) {
  flags = way(mode)
  if flags == 0 {
    return 0
  }
  return new_file(fd, flags)
}

fn c_freopen(path, mode, f) {
  c_fflush(f)
  g = stream.about(f)
  flags = way(mode)
  if flags == 0 {
    return 0
  }
  fd = load32(g)
  new = system(2, real(path), HOW, 438)
  if new < 0 {
    return failed(new)
  }
  # The stream keeps its place; the system's number is another one.
  if fd > 2 {
    system(3, fd)
  }
  store32(g, new)
  store32(g + 4, flags)
  store(g + 16, load(g + 8))
  store(g + 24, load(g + 8))
  return f
}

fn c_fclose(f) {
  c_fflush(f)
  g = stream.about(f)
  fd = load32(g)
  core.out_flush()
  if load(g + 16) < load(g + 24) {
    stream.forget(g)
  }
  result = system(3, fd)
  if load(g + 40) != 0 {
    # A file that tmpfile made.
    system(87, real(load(g + 40)))
  }
  store32(g, -1)
  store32(g + 4, 0)
  if below(3, f) {
    # Out of the list of those that are open.
    if stream.FIRST == g {
      stream.set_first(load(g + 32))
    } else {
      p = stream.FIRST
      while p != 0 and load(p + 32) != g {
        p = load(p + 32)
      }
      if p != 0 {
        store(p + 32, load(g + 32))
      }
    }
    memory.c_free(g)
  }
  if result < 0 {
    failed(result)
    return -1
  }
  return 0
}

fn c_fflush(f) {
  core.out_flush()
  return 0
}

fn c_fread(into, size, count, f) {
  f = stream.about(f)
  want = size * count
  n = 0
  while n < want {
    have = load(f + 24) - load(f + 16)
    if have == 0 {
      have = stream.refill(f)
      if have == 0 {
        break
      }
    }
    if have > want - n {
      have = want - n
    }
    mem_copy(into + n, load(f + 16), have)
    store(f + 16, load(f + 16) + have)
    n += have
  }
  if size == 0 {
    return 0
  }
  return n / size
}

fn c_fwrite(from, size, count, f) {
  if stream.write_to(f) == 0 {
    return 0
  }
  n = size * count
  if n > 65536 {
    # Large blocks need no copy.
    core.out_flush()
    fd = load32(stream.about(f))
    while n > 0 {
      k = system(1, fd, real(from), n)
      if k < 0 and k != -4 {
        failed(k)
        return 0
      }
      if k > 0 {
        from += k
        n -= k
      }
    }
    return count
  }
  for i in 0..<n {
    b = load8(from + i)
    if b == 10 {
      stream.line_ends()
    }
    core.out_byte(b)
  }
  stream.written(f)
  return count
}

fn c_fseek(f, offset, from) {
  core.out_flush()
  g = stream.about(f)
  if from == 1 {
    # The system is ahead of the program by what was read already.
    offset -= load(g + 24) - load(g + 16)
  }
  n = system(8, load32(g), offset, from)
  if n < 0 {
    failed(n)
    return -1
  }
  store(g + 16, load(g + 24))
  store32(g + 4, bit_and(load32(g + 4), -1 - stream.ENDED))
  return 0
}

fn c_fseeko(f, offset, from) {
  return c_fseek(f, offset, from)
}

fn c_ftell(f) {
  core.out_flush()
  g = stream.about(f)
  n = system(8, load32(g), 0, 1)
  if n < 0 {
    failed(n)
    return -1
  }
  return n - (load(g + 24) - load(g + 16))
}

fn c_ftello(f) {
  return c_ftell(f)
}

fn c_rewind(f) {
  c_fseek(f, 0, 0)
  c_clearerr(f)
}

fn c_fgetpos(f, place) {
  n = c_ftell(f)
  if n < 0 {
    return -1
  }
  store(place, n)
  return 0
}

fn c_fsetpos(f, place) {
  return c_fseek(f, load(place), 0)
}

fn c_feof(f) {
  return bit_and(load32(stream.about(f) + 4), stream.ENDED) != 0
}

fn c_ferror(f) {
  return bit_and(load32(stream.about(f) + 4), stream.FAILED) != 0
}

fn c_clearerr(f) {
  g = stream.about(f)
  store32(g + 4, bit_and(load32(g + 4), -1 - stream.ENDED - stream.FAILED))
}

fn c_fileno(f) {
  return extend32(load32(stream.about(f)))
}

fn c_remove(path) {
  n = system(87, real(path))
  if n == -21 or n == -1 {
    # It is a folder.
    n = system(84, real(path))
  }
  if n < 0 {
    failed(n)
    return -1
  }
  return 0
}

fn c_rename(from, to_path) {
  core.out_flush()
  n = system(82, real(from), real(to_path))
  if n < 0 {
    failed(n)
    return -1
  }
  return 0
}

var NAMES = 0
var NAME = 0

fn c_tmpnam(into) {
  if into == 0 {
    if NAME == 0 {
      NAME = core.alloc(32)
    }
    into = NAME
  }
  text.c_strcpy(into, start.c_text("/tmp/file"))
  n = system(39) * 1000 + NAMES
  NAMES += 1
  p = into + 9
  repeat 9 {
    store8(p, 97 + n mod 26)
    n = n / 26
    p += 1
  }
  store8(p, 0)
  return into
}

fn c_tmpfile() {
  while true {
    name = c_tmpnam(0)
    fd = system(2, real(name), 2 + CREATE + ONLY_NEW, 384)
    if fd >= 0 {
      f = new_file(fd, stream.CAN_READ + stream.CAN_WRITE)
      store(f + 40, text.c_strdup(name))
      return f
    }
    if fd != -17 {
      return failed(fd)
    }
  }
}

fn c_setvbuf(f, buffer, mode, size) {
  if f == 2 {
    # What is written to the output is shown at once, if somebody wants it.
    if mode == 2 {
      stream.show_at_once()
    }
  }
  return 0
}

fn c_setbuf(f, buffer) {
  if buffer == 0 {
    c_setvbuf(f, 0, 2, 0)
  }
}
