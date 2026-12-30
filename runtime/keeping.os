# raw
# What an input of the interactive mode leaves for the next one. Each of them
# is a program of its own: it starts with a copy of the values that the inputs
# before it left, and leaves such a copy itself (compiler/session.os).
#
# The copy is an image: a piece of memory which the next program has at the
# start of its heap (`image`). That is the same place in all of them, so an
# address in it of something that is in the image, too, needs no change. Functions, classes
# and units are not in the image, but somewhere else in each program. The image
# has the number of a name there instead, in the lower 4 bytes, and in the
# upper ones where the next such place is (in 8 bytes from the start; 0: there
# is none). The names are texts:
#
#   f, i, c  and what the compiler calls the function (see `key_of` in
#            compiler/gen.os): the value of a function that has no variables
#            with it, what is known about a function that has, and a class
#   u        and the key of a unit (amounts.os)
#
# An image starts with HEAD bytes: +8 where the first such place is, +16 and
# +24 world.SEED and world.HAS_SEED, +32 matrix.SEED, and +40 a list with the
# values. After them come the objects, one after the other, each in one piece.

import "core"
import "slots"
import "world"

let HEAD = 64
# The kind of an object that has been taken into the new image. Its bytes from
# +8 to +11 say where it will be, divided by 8.
let TAKEN = 99
# What a name is of: the value of a function, what is known about a function,
# a class, or a unit.
let VALUE = 0
let KNOWN = 1
let CLASS = 2
let UNIT = 3
let MOST_NAMES = 1048576

# The compiler sets this: a list with what each name of the image means here,
# a unit as the address of the text with its key + 1.
var MEANT = 0

# Where the new image is, and how much further on its things will be in the
# next program.
var FROM = 0
var FURTHER = 0
# The last place with a number of a name, as the image has it.
var LAST = 0
# What the numbers mean: the address of what is known about a function, or of a
# unit, plus VALUE, KNOWN, CLASS or UNIT.
var FOUND = 0
var COUNT = 0

# ---------------------------------------------------------------- at the start

# Where the image is. Before it there may be what a module gives its host
# (host.os).
fn image() {
  return core.HEAP_START + 64
}

# Before anything else is in the heap (core.rt_memory). Returns the place after
# the image.
fn bring_back() {
  n = slots.size(slots.IMAGE)
  core.want(image() + n)
  if n > 0 {
    slots.copy(slots.IMAGE, image())
  }
  return image() + n
}

# When the program knows its units.
fn rt_ready() {
  if slots.size(slots.IMAGE) == 0 {
    return core.NIL
  }
  start = image()
  next = load(start + 8)
  while next != 0 {
    place = start + 8 * next
    next = load32(place + 4)
    store(place, meaning(load32(place) - 1))
  }
  world.SEED = load(start + 16)
  world.HAS_SEED = load(start + 24)
  if MATRICES == 1 {
    # The image may have some.
    matrix.begin()
    matrix.SEED = load(start + 32)
  }
  return core.NIL
}

fn meaning(i) {
  v = core.lget(MEANT, i)
  if bit_and(v, 1) == 1 {
    if AMOUNTS == 1 {
      v = amounts.unit_for(v - 1)
      core.lset(MEANT, i, v)
    }
  }
  return v
}

# The i-th of the values, from 0.
fn rt_kept(i) {
  return core.lget(load(image() + 40), i)
}

# ---------------------------------------------------------------- at the end

# Nothing in the program caught e.
fn rt_failed(e) {
  if load(e + 8) == 0 {
    core.out_flush()
    code = core.untag(load(e + 40))
    slots.put_text(slots.RESULT, core.text_join2("exit ", core.int_text(code)))
    core.rt_uncaught(e)
  }
  core.show_thrown(e)
  core.out_to(1)
  return core.NIL
}

# Leaves these values. `names` are the names of the variables that have them.
# One that ends in # is a file, and its value says how far that got: to its end
# (2), or not even to its start (0). When it stopped somewhere in between, this
# input does not count. The next one can import the file again then, which may
# have been mended.
fn rt_keep(values, names) {
  core.out_flush()
  sb = core.sb_new()
  for i in 0..<core.llen(names) {
    if i > 0 {
      core.sb_char(sb, 31)
    }
    name = core.lget(names, i)
    core.sb_text(sb, name)
    if core.tchar(name, core.tlen(name) - 1) == 35 {
      if core.lget(values, i) == 1 {
        return core.NIL
      }
      core.sb_int(sb, core.lget(values, i))
    }
  }
  core.sb_char(sb, 30)
  told = core.sb_done(sb)
  FOUND = core.alloc(8 * MOST_NAMES)
  COUNT = 0
  LAST = 0
  # From here on, one thing comes right after the other.
  if COLLECTS == 1 {
    FROM = heap.in_order(4096)
  } else {
    FROM = bit_and(core.HEAP + 4095, -4096)
    core.HEAP = FROM
  }
  FURTHER = image() - FROM
  core.alloc(HEAD)
  mem_fill(FROM, 0, HEAD)
  store(FROM + 16, world.SEED)
  store(FROM + 24, world.HAS_SEED)
  if MATRICES == 1 {
    store(FROM + 32, matrix.SEED)
  } else if slots.size(slots.IMAGE) > 0 {
    store(FROM + 32, load(image() + 32))
  }
  store(FROM + 40, values)
  bring(FROM + 40)
  p = FROM + HEAD
  while p < core.HEAP {
    p += bit_and(look_over(p) + 15, -16)
  }
  store(FROM + 8, LAST)
  done = slots.put(slots.NEXT_IMAGE, FROM, core.HEAP - FROM)
  sb = core.sb_new()
  core.sb_text(sb, told)
  for i in 0..<COUNT {
    if i > 0 {
      core.sb_char(sb, 31)
    }
    what = load(FOUND + 8 * i)
    put_name(sb, what, bit_and(what, 7))
  }
  if done and slots.put_text(slots.NEXT_NAMES, core.sb_done(sb)) {
    slots.put_text(slots.RESULT, "done")
  }
  return core.NIL
}

fn put_name(sb, what, of) {
  if of == UNIT {
    core.sb_char(sb, 117)
    # The first thing in the map of a unit is its key.
    core.sb_text(sb, core.mvalue(what - of, 0))
    return 0
  }
  if of == VALUE {
    core.sb_char(sb, 102)
  } else if of == KNOWN {
    core.sb_char(sb, 105)
  } else {
    core.sb_char(sb, 99)
  }
  core.sb_text(sb, load32(what - of + 56))
}

# The place p in the new image has a value from this program. What it is comes
# into the image too, and p gets the address there.
fn bring(p) {
  v = load(p)
  if bit_and(v, 7) != 0 or v == 0 {
    return 0
  }
  if load32(v) == core.T_FUNC and load32(v + 4) == 0 {
    note_function(p, load(v + 8), VALUE)
  } else {
    store(p, take(v))
  }
}

fn bring_all(p, n) {
  for i in 0..<n {
    bring(p + 8 * i)
  }
}

# How many bytes an object of this kind has that is in one piece.
fn size_of(kind, n) {
  if kind == core.T_TEXT {
    return 12 + 4 * n
  }
  if kind == core.T_BIG {
    return 16 + 4 * n
  }
  if kind == core.T_FUNC or kind == core.T_OBJECT {
    return 16 + 8 * n
  }
  if kind == core.T_FLOAT or kind == core.T_DATE {
    return 16
  }
  return 24
}

# Copies an object into the image, unless it is there already. Returns its
# address in the next program.
fn take(v) {
  kind = load32(v)
  n = load32(v + 4)
  if kind == TAKEN {
    return 8 * load32(v + 8)
  }
  if kind == core.T_MATRIX {
    if MATRICES == 1 {
      return take_matrix(v)
    }
  }
  if kind == core.T_LIST {
    new = core.alloc(24 + 8 * n)
    store32(new + 8, n)
    store(new + 16, new + 24 + FURTHER)
    mem_copy(new + 24, load(v + 16), 8 * n)
  } else if kind == core.T_MAP {
    slots_here = load32(v + 12)
    new = core.alloc(40 + 16 * n + 4 * slots_here)
    index = new + 40 + 16 * n
    store32(new + 8, n)
    store32(new + 12, slots_here)
    store(new + 16, new + 40 + FURTHER)
    store(new + 24, index + FURTHER)
    store(new + 32, load(v + 32))
    mem_copy(new + 40, load(v + 16), 16 * n)
    if slots_here > 0 {
      mem_copy(index, load(v + 24), 4 * slots_here)
    }
  } else {
    size = size_of(kind, n)
    new = core.alloc(size)
    mem_copy(new, v, size)
    if kind == core.T_CELL {
      # A cell of a file is 24 bytes, too; see cell_kept.
      store(new + 16, 0)
    }
  }
  store32(new, kind)
  store32(new + 4, n)
  return taken_to(v, new)
}

fn taken_to(v, new) {
  store32(v, TAKEN)
  store32(v + 8, shift_right(new + FURTHER, 3))
  return new + FURTHER
}

# A matrix from an image is never given back (see `collect` in matrix.os).
fn take_matrix(m) {
  whole = matrix.is_whole(m)
  size = matrix.HEADER
  numbers = load(m + 24)
  if whole {
    # The next program may use its place again for one of this size.
    size = load(m + 48)
    # It starts at a multiple of 64. The room before it has kind 0.
    before = bit_and(-core.HEAP, 63)
    if before > 0 {
      mem_fill(core.alloc(before), 0, before)
    }
    new = core.alloc(size)
    mem_copy(new + matrix.HEADER, numbers, 8 * matrix.count_of(m))
    store(new + 24, new + matrix.HEADER + FURTHER)
    store(new + 32, 1)
  } else {
    owner = load(m + 32)
    there = take(owner)
    new = core.alloc(size)
    store(new + 24, numbers - load(owner + 24) + there + matrix.HEADER)
    store(new + 32, there)
  }
  mem_copy(new, m, 24)
  store(new + 40, 0)
  store(new + 48, size)
  store(new + 56, 0)
  return taken_to(m, new)
}

# Brings into the image what the object at p there has. Returns its size.
fn look_over(p) {
  kind = load32(p)
  n = load32(p + 4)
  if kind == 0 {
    return 16
  }
  if kind == core.T_LIST {
    bring_all(p + 24, n)
    return 24 + 8 * n
  }
  if kind == core.T_MAP {
    bring_all(p + 40, 2 * n)
    others = load(p + 32)
    if others != 0 {
      store(p + 32, take(others))
    }
    return 40 + 16 * n + 4 * load32(p + 12)
  }
  if kind == core.T_MATRIX {
    return load(p + 48)
  }
  if kind == core.T_FUNC {
    note_function(p + 8, load(p + 8), KNOWN)
    bring_all(p + 16, n)
  } else if kind == core.T_OBJECT {
    # A class knows what is known about the function that makes its objects.
    note_function(p + 8, load32(load(p + 8) + 20), CLASS)
    bring_all(p + 16, n)
  } else if kind == core.T_CELL {
    bring(p + 8)
  } else if kind == core.T_RANGE or kind == core.T_FRACTION {
    bring_all(p + 8, 2)
  } else if kind == core.T_AMOUNT {
    bring(p + 8)
    note(p + 16, number_of_unit(load(p + 16)))
  }
  return size_of(kind, n)
}

# The place p is for something that has this number.
fn note(p, number) {
  store32(p, number)
  store32(p + 4, LAST)
  LAST = shift_right(p - FROM, 3)
}

# What is known about a function has room for its numbers (info_data in
# compiler/gen.os).
fn note_function(p, info, of) {
  number = load32(info + 60 + 4 * of)
  if number == 0 {
    number = new_number(info + of)
    store32(info + 60 + 4 * of, number)
  }
  note(p, number)
}

fn number_of_unit(unit) {
  for i in 0..<COUNT {
    # There are few units, and the last ones are used again most often.
    if load(FOUND + 8 * (COUNT - 1 - i)) == unit + UNIT {
      return COUNT - i
    }
  }
  return new_number(unit + UNIT)
}

fn new_number(what) {
  if COUNT == MOST_NAMES {
    core.no_more_memory()
  }
  store(FOUND + 8 * COUNT, what)
  COUNT += 1
  return COUNT
}
