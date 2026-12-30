# raw
# What the osumium command and the programs that it starts hand to each other in
# the interactive mode (compiler/session.os): pieces of memory that are still
# there when a program has ended. For executables they are files that are
# nowhere on the disk, open in all of these programs under the same numbers;
# the host of a module has them itself (host/system.mjs).

import "core"

# What is in each of them:
#   INPUTS  what has been typed: all inputs that count, and the new one
#   IMAGE   the values that the inputs before the new one left (keeping.os)
#   NAMES   the names of the variables that have them, and what they need
#   FILES   the files that have been imported, as they were then
#   NEXT_…  the same after the new input
#   RESULT  "done" when the new input counts from now on, "exit" and a number
#           when it ends the session, or nothing
let INPUTS = 0
let IMAGE = 1
let NAMES = 2
let FILES = 3
let NEXT_IMAGE = 4
let NEXT_NAMES = 5
let NEXT_FILES = 6
let RESULT = 7
let ALL = 8
# The number of the first file. Programs get the lowest ones that are free for
# files of their own.
let FIRST = 200

# Makes them, all empty. Whether that worked.
fn ready() {
  if NATIVE == 1 {
    for i in 0..<ALL {
      file = no_file()
      if file < 0 or system(33, file, FIRST + i) < 0 {
        return 1 == 0
      }
      system(3, file)
    }
  }
  return 1 == 1
}

# A new file without a name.
fn no_file() {
  if NATIVE == 1 {
    file = system(319, real(core.c_text("osumium")), 0)
    if file >= 0 {
      return file
    }
    name = core.c_text("/tmp/osumium-0000000000000000")
    system(318, real(name + 13), 16, 0)
    for i in 13..<29 {
      store8(name + i, 97 + bit_and(load8(name + i), 15))
    }
    # For reading and writing, new, and for nobody else.
    file = system(2, real(name), 194, 384)
    if file >= 0 {
      system(87, real(name))
    }
    return file
  }
  return -1
}

fn size(slot) {
  if NATIVE == 1 {
    n = system(8, FIRST + slot, 0, 2)
    if n < 0 {
      return 0
    }
    return n
  }
  return system(1013, slot)
}

# Puts these n bytes in place of what was there.
fn put(slot, p, n) {
  if NATIVE == 1 {
    system(77, FIRST + slot, 0)
    at = 0
    while at < n {
      k = system(18, FIRST + slot, real(p + at), n - at, at)
      if k == -4 {
        continue
      }
      if k <= 0 {
        return 1 == 0
      }
      at += k
    }
    return 1 == 1
  }
  return system(1012, slot, p, n) == 0
}

# Copies what is there to p, where there is room for it.
fn copy(slot, p) {
  if NATIVE == 1 {
    at = 0
    while true {
      k = system(17, FIRST + slot, real(p + at), 1073741824, at)
      if k == -4 {
        continue
      }
      if k <= 0 {
        return 0
      }
      at += k
    }
  }
  system(1014, slot, p)
  return 0
}

# Each has now what the other had.
fn swap(a, b) {
  if NATIVE == 1 {
    system(33, FIRST + a, FIRST + ALL)
    system(33, FIRST + b, FIRST + a)
    system(33, FIRST + ALL, FIRST + b)
    system(3, FIRST + ALL)
  } else {
    system(1015, a, b)
  }
}

fn put_text(slot, t) {
  p = core.utf8_encode(t)
  return put(slot, p, core.BYTES)
}

fn text_in(slot) {
  n = size(slot)
  p = core.alloc(n)
  copy(slot, p)
  return core.utf8_decode(p, n, 1 == 0)
}
