# raw
# The files that a C program reads and writes. stdin, stdout and stderr are
# the numbers 1, 2 and 3 (see include/stdio.h); any other FILE * is the
# address of what is known about it:
#
#   +0   the number the system gave it, or -1 when it is closed
#   +4   1: it can be read, 2: written, 4: only at its end, 8: its end was
#        reached, 16: something went wrong
#   +8   where the bytes that were read already are, or 0
#   +16  the next one of them, +24 their end
#   +32  the next file that is open
#   +40  the name of a file that goes away when it is closed, or 0
#
# What is written waits in the runtime's buffer (core.OUT) until it is full
# or something else is written. So the parts always come out in order.

import "../core"
import "start"

let SIZE = 48
let CAN_READ = 1
let CAN_WRITE = 2
let AT_END = 4
let ENDED = 8
let FAILED = 16
let ROOM = 65536
# So many bytes can be put back before the first one.
let BEFORE = 16

let READ = 0
let INTERRUPTED = -4

var STANDARD = 0
# The files that are open, a list.
var FIRST = 0
# Whether a line has ended since the output was looked at last.
var LINES = 0
# Whether the program wants its output to be shown without waiting.
var AT_ONCE = 0

fn set_first(f) {
  FIRST = f
}

fn show_at_once() {
  AT_ONCE = 1
}

# Whether the system's file with this number is a folder.
fn is_folder(fd) {
  about_it = core.alloc(144)
  n = system(5, fd, real(about_it))
  mode = load32(about_it + 24)
  core.give_back(about_it)
  return n == 0 and bit_and(mode, 61440) == 16384
}

fn about(stream) {
  if below(3, stream) {
    return stream
  }
  if stream == 0 {
    start.wrong_somewhere("null pointer used as a FILE *", start.NULL_POINTER, 139)
  }
  if STANDARD == 0 {
    STANDARD = core.alloc(3 * SIZE)
    mem_fill(STANDARD, 0, 3 * SIZE)
    store32(STANDARD + 4, CAN_READ)
    store32(STANDARD + SIZE, 1)
    store32(STANDARD + SIZE + 4, CAN_WRITE)
    store32(STANDARD + 2 * SIZE, 2)
    store32(STANDARD + 2 * SIZE + 4, CAN_WRITE)
  }
  return STANDARD + SIZE * (stream - 1)
}

# What is written now goes to this file. Returns whether it can be written.
fn write_to(stream) {
  if stream == 2 and STANDARD == 0 {
    core.out_to(1)
    return 1
  }
  f = about(stream)
  if bit_and(load32(f + 4), CAN_WRITE) == 0 {
    store32(f + 4, bit_or(load32(f + 4), FAILED))
    store32(start.ERRNO, 9)
    return 0
  }
  if load(f + 16) < load(f + 24) {
    # It goes on where the program has read to, not where the system has.
    forget(f)
  }
  core.out_to(load32(f))
  return 1
}

fn line_ends() {
  LINES = 1
}

# After something was written: errors are shown at once, and so is every
# line when somebody is watching.
fn written(stream) {
  if stream == 3 or stream == 2 and (AT_ONCE == 1 or LINES == 1 and core.BY_LINE == 1) {
    core.out_flush()
  }
  LINES = 0
}

# ---------------------------------------------------------------- reading

# The next byte, or -1 at the end.
fn next(f) {
  p = load(f + 16)
  if p < load(f + 24) {
    store(f + 16, p + 1)
    return load8(p)
  }
  return next_part(f)
}

fn next_part(f) {
  if refill(f) == 0 {
    return -1
  }
  p = load(f + 16)
  store(f + 16, p + 1)
  return load8(p)
}

# Reads more. Returns how many bytes there are now.
fn refill(f) {
  flags = load32(f + 4)
  if bit_and(flags, CAN_READ) == 0 {
    store32(f + 4, bit_or(flags, FAILED))
    store32(start.ERRNO, 9)
    return 0
  }
  # What the program has written may be a question, or belong to this file.
  core.out_flush()
  p = load(f + 8)
  if p == 0 {
    p = core.alloc(ROOM + BEFORE) + BEFORE
    store(f + 8, p)
  }
  n = system(READ, load32(f), real(p), ROOM)
  while n == INTERRUPTED {
    n = system(READ, load32(f), real(p), ROOM)
  }
  store(f + 16, p)
  if n <= 0 {
    store(f + 24, p)
    if n < 0 {
      store32(start.ERRNO, 0 - n)
      store32(f + 4, bit_or(flags, FAILED))
    } else {
      store32(f + 4, bit_or(flags, ENDED))
    }
    return 0
  }
  store(f + 24, p + n)
  return n
}

# Puts a byte back, so that it is the next one again.
fn back(f, c) {
  if load(f + 8) == 0 {
    p = core.alloc(ROOM + BEFORE) + BEFORE
    store(f + 8, p)
    store(f + 16, p)
    store(f + 24, p)
  }
  p = load(f + 16) - 1
  if p < load(f + 8) - BEFORE {
    return -1
  }
  store8(p, c)
  store(f + 16, p)
  store32(f + 4, bit_and(load32(f + 4), -1 - ENDED))
  return c
}

# The system goes back to where the program has read to.
fn forget(f) {
  left = load(f + 24) - load(f + 16)
  if left > 0 {
    system(8, load32(f), 0 - left, 1)
  }
  store(f + 24, load(f + 16))
}
