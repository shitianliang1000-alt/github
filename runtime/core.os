# raw
# The runtime of compiled programs: memory, text, lists, maps, showing
# values, errors and the built-in functions. prelude.os has the built-in
# functions that are written in ordinary Osumium, and big.os the whole
# numbers too large for 63 bits.
#
# This file is compiled in raw mode (its first line says so): every value is
# a plain 64-bit number, + - * / mod and the comparisons are the machine's
# own (mod keeps the sign of the number divided), and load and store read
# and write memory. The functions called by compiled programs take and
# return Osumium values:
#
#   a whole number n     2n + 1 (always odd), for n from -2^62 to 2^62 - 1
#   nil, false, true     0, 2 and 4
#   most approximate     64 bits, the lowest two of them 1 and 0 (see pack)
#   numbers
#   anything else        the address of an object, a multiple of 8
#
# An object starts with its kind (4 bytes) and a count (4 bytes):
#
#   text      +4 how many characters, +8 its hash (0: not worked out yet),
#             +12 the characters (4 bytes each)
#   list      +4 how many items, +8 room for how many, +16 where the items
#             are (8 bytes each)
#   map       +4 how many keys, +8 room for how many, +16 where the entries
#             are (a key and a value, 8 bytes each, in the order they were
#             added), +24 the index (4 bytes a slot: an entry's number + 1,
#             or 0), +12 how many slots (a power of 2). A map with few keys
#             has no index: +12 is 0. +32 is another map that is asked for
#             keys that this one does not have, or 0.
#   function  +4 how many variables of the functions around it it has with
#             it, +8 the address of what is known about it (below), +16 those
#             variables (cells, 8 bytes each)
#   range     +8 the first number, +16 the last (both Osumium values)
#   big       a whole number too large for 2n + 1; see big.os
#   cell      a variable that several functions share: +4 whether it is a
#             constant now, +8 its value. No program sees one.
#   fraction, float  see numbers.os
#   matrix    see matrix.os. Most programs have none: where this file asks
#             for MATRICES == 1, the compiler leaves out what is only for
#             programs with matrices.
#   error     what a program throws that catches errors (CATCHES == 1): +8 its
#             kind, or 0 for exit(code), +16 the message, or 0, +24 the hint,
#             or 0, +32 the LINE, +40 the value that was thrown, or MISSING,
#             and +48 the calls that led to it (trace.os), or 0
#   object    what a class makes: +4 how many fields it has, +8 the class, from
#             +16 their values. CLASSES == 1 is for programs that have classes.
#   amount    a number with a unit: +4 1 if it is a percentage, +8 the number,
#             +16 the unit (see amounts.os). AMOUNTS == 1 is for programs
#             that use units.
#
# What is known about a function is made by the compiler: +0 how many
# arguments it is given one by one (255: it gets them all as one list), +4
# its place in the table, +8 1 if it is built in, 2 for a method and 4 for a
# class, +12 how many arguments it needs, +16 how many it can take, +24 its
# name (or 0), +32 how messages show it: f(a, b = 2), +40 the names of its
# parameters (a list). A parameter that is not given is MISSING, and the
# function gives it its default value. The first parameter of a method is the
# object. For a class, whose parameters are its fields: +20 how many have no
# default value (+12 is how many of them come first), and +48 the class. +56
# to +71 are only there in the interactive mode: see keeping.os.
#
# A class: +0 its name, +8 the class it is made from, or 0, +16 how many
# fields it has (4 bytes), +20 in the interactive mode what is known about the
# function that makes its objects, +24 the names of its fields and then of its
# methods (a list), +32 the method that says how to show an object, or 0, and
# from +40, 4 bytes for each number that gen.os gave to the name of a member
# of any class: 0 when this class has none, 8i + 1 for its field i (from 0),
# 8i + 3 when that is constant, and for a method the function + 2.
#
# Memory that nothing in the program can reach any more is taken back: see
# heap.os.

import "big"
import "errnos"
import "numbers"

let NIL = 0
let FALSE = 2
let TRUE = 4
let MISSING = 6

let T_TEXT = 1
let T_LIST = 2
let T_MAP = 3
let T_FUNC = 4
let T_RANGE = 5
let T_BIG = 6
let T_CELL = 7
let T_FRACTION = 8
let T_FLOAT = 9
let T_MATRIX = 10
let T_AMOUNT = 11
let T_ERROR = 12
let T_OBJECT = 13
let T_DATE = 14

let MAX_SMALL = 4611686018427387903
let MIN_SMALL = -4611686018427387904
let ALL_AS_LIST = 255
# A map with up to so many keys has no index.
let FEW_KEYS = 8
# A function with more parameters than this gets a list (gen.os knows too).
let MOST_DIRECT = 8
let OUT_SIZE = 65536
let MAX_SHIFT = 100000
# How long a text or a list may get by repeating one.
let MAX_REPEAT = 100000000
let TWO_60 = 1152921504606846976

# The compiler sets these: where the program's data ends and where free memory
# starts; the program's files (a list with three things for each, see
# show_place); what the program may use (a list with three things for each
# need, see may); and the place in the program that runs now:
# file * 2^20 + line.
var DATA_END = 0
var HEAP_START = 0
var FILES = 0
var NEEDS = 0
var LINE = 0
# 1 while something in the program would catch an error.
var CATCHING = 0
# The amounts that are written in the program (a list with two things for each:
# where it is, and the key of its unit).
var WRITTEN = 0
# The function value being called: a function finds its cells through it.
var SELF = 0
# In executables, where the program goes when something is thrown (see
# compiler/native.os).
var HANDLER = 0

# The free piece of memory that new things are put in, and a map of what is in
# use (see heap.os).
var HEAP = 0
var HEAP_END = 0
var MAP = 0
# What the map says about the place where something starts: a block of memory
# with anything in it, one without addresses, a list or a map, which says
# itself how much of its room it uses, or the numbers of a matrix. After a gap
# nothing is in use up to the next one of these.
let BLOCK = 1
let PLAIN = 3
let LISTED = 5
let NUMBERS = 7
let GAP = 32
# The tests set this to a number n: then every n-th new thing starts a
# collection.
let ALWAYS = 0
var OUT = 0
var OUT_LEN = 0
var OUT_FD = 1
# Where it is kept while it does not go out (tests.os), or 0: how much room
# there is, how much of it is used, and at +16 the bytes.
var KEPT = 0
# Whether every line is shown at once, for somebody who is watching. It is
# faster to collect them.
var BY_LINE = 0
var CHARS = 0
var IDLE = 0
var BYTES = 0
var SLICE_N = 0

# ---------------------------------------------------------------- memory

# Memory for something new, at a multiple of 16. There may be anything in it.
# It is in use as long as its address, or one inside of it, is in a variable,
# on the stack, or in something else that is in use.
fn alloc(size) {
  if COLLECTS == 1 {
    if ALWAYS > 0 {
      heap.now_and_then()
    }
    if size == 0 {
      # The last 8 bytes of nothing would be those of what is before it.
      size = 16
    }
    size = bit_and(size + 15, -16)
    p = HEAP
    HEAP = p + size
    if HEAP > HEAP_END {
      p = more(p, size, BLOCK)
    } else {
      store8(MAP + shift_right(p, 4), BLOCK)
    }
    # An amount needs 24 bytes and has 32. An old address in the rest would
    # keep what was there before, and that again what was there before it.
    store(p + size - 8, 0)
    return p
  }
  p = HEAP
  HEAP = p + bit_and(size + 15, -16)
  if HEAP > HEAP_END {
    return more(p, size, BLOCK)
  }
  return p
}

# The same for something in which there will be no addresses, like the
# characters of a text: nothing is looked for there.
fn alloc_plain(size) {
  if COLLECTS == 1 {
    if ALWAYS > 0 {
      heap.now_and_then()
    }
  }
  p = HEAP
  HEAP = p + bit_and(size + 15, -16)
  if HEAP > HEAP_END {
    return more(p, size, PLAIN)
  }
  if COLLECTS == 1 {
    store8(MAP + shift_right(p, 4), PLAIN)
  }
  return p
}

# The same for a list or a map: only those of its items are looked at that it
# says it has.
fn alloc_listed(size) {
  if COLLECTS == 1 {
    if ALWAYS > 0 {
      heap.now_and_then()
    }
  }
  p = HEAP
  HEAP = p + bit_and(size + 15, -16)
  if HEAP > HEAP_END {
    return more(p, size, LISTED)
  }
  if COLLECTS == 1 {
    store8(MAP + shift_right(p, 4), LISTED)
  }
  return p
}

# The same for a matrix, at a multiple of `step`, which is a power of 2 up to
# 1024. Only the address of its beginning says that it is in use.
fn alloc_numbers(size, step) {
  if COLLECTS == 1 {
    if ALWAYS > 0 {
      heap.now_and_then()
    }
  }
  skip = bit_and(-HEAP, step - 1)
  p = HEAP + skip
  if p + bit_and(size + 15, -16) > HEAP_END {
    size += step - 16
    p = HEAP
    HEAP += bit_and(size + 15, -16)
    return bit_and(more(p, size, NUMBERS) + step - 1, -step)
  }
  if COLLECTS == 1 {
    if skip > 0 {
      store8(MAP + shift_right(HEAP, 4), GAP)
    }
    store8(MAP + shift_right(p, 4), NUMBERS)
  }
  HEAP = p + bit_and(size + 15, -16)
  return p
}

fn more(p, size, what) {
  if COLLECTS == 1 {
    return heap.more(p, size, what)
  }
  if HEAP > HEAP_END {
    want(HEAP)
    HEAP_END = memory_pages() * 65536
  }
  return p
}

# Gets memory up to p: 1, or 0 when there is none.
fn up_to(p) {
  have = memory_pages()
  need = shift_right(p + 65535, 16) - have
  if need > 0 {
    n = shift_right(have, 1)
    if need > n {
      n = need
    }
    if memory_grow(n) < 0 {
      if memory_grow(need) < 0 {
        return 0
      }
    }
  }
  return 1
}

fn want(p) {
  if up_to(p) == 0 {
    no_more_memory()
  }
}

# Where new things are put now. give_back(here()) says later that nothing that
# was made since then is needed any more. That is only a hint: when they were put
# somewhere else in between, `collect` finds them.
fn here() {
  if COLLECTS == 1 {
    return HEAP + shift_left(bit_and(heap.MOVES, 262143), 44)
  }
  return HEAP
}

fn give_back(place) {
  if COLLECTS == 1 {
    if shift_right(place, 44) != bit_and(heap.MOVES, 262143) {
      return 0
    }
    heap.go_back(bit_and(place, 17592186044415))
    return 0
  }
  HEAP = place
}

# How often there was no memory: the second time is when there is not even
# enough to say it.
var OUT_OF_MEMORY = 0
# For programs written in Python: up to where in memory the functions that run
# may have their records (0 when somebody has to look at SIGNALS first), and
# the signals that came from outside, one bit for each.
var ROOM_FOR_CALLS = 0
var SIGNALS = 0

# Ends the program. No `catch` gets this: everything that the program has is
# in use, so it could do nothing about it.
fn no_more_memory() {
  if COLLECTS == 1 {
    OUT_OF_MEMORY += 1
    if OUT_OF_MEMORY <= 2 and heap.last_room() == 1 {
      # The second time without the calls that led to it.
      CATCHING = OUT_OF_MEMORY - 1
      e = new_error(said("memory"), said("the program ran out of memory"),
        said("is there a list or a text that grows without end?"), NO_CATCH)
      if TESTING == 1 {
        if OUT_OF_MEMORY == 1 {
          tests.rt_out_of_memory(e)
        }
        KEPT = 0
      }
      show_thrown(e)
      host_exit(1)
      unreachable()
    }
  }
  out_flush()
  OUT_FD = 2
  out_text("error[memory]: the program ran out of memory\n")
  out_flush()
  host_exit(1)
  unreachable()
}

# k copies of the size bytes at `from`, one after the other.
fn mem_repeat(place, from, size, k) {
  all = size * k
  if all == 0 {
    return 0
  }
  mem_copy(place, from, size)
  done = size
  while done < all {
    more = least(done, all - done)
    mem_copy(place + done, place, more)
    done += more
  }
}

fn least(a, b) {
  if a < b {
    return a
  }
  return b
}

# Memory and output: all that a program in another language needs first.
fn rt_memory() {
  HEAP = HEAP_START
  if SESSION == 1 {
    HEAP = keeping.bring_back()
  }
  if COLLECTS == 1 {
    heap.begin(HEAP)
  } else {
    HEAP = bit_and(HEAP + 15, -16)
    HEAP_END = memory_pages() * 65536
  }
  OUT = alloc_plain(OUT_SIZE)
  return NIL
}

fn rt_start() {
  rt_memory()
  big.ready()
  # The texts of one character from 0 to 255, made once.
  CHARS = alloc_plain(16 * 256)
  for c in 0..255 {
    p = CHARS + 16 * c
    store32(p, T_TEXT)
    store32(p + 4, 1)
    store32(p + 8, 0)
    store32(p + 12, c)
  }
  return NIL
}

fn rt_finish() {
  out_flush()
  return NIL
}

# The host calls this before the start if somebody is watching.
fn rt_by_line() {
  BY_LINE = 1
  return NIL
}

# ---------------------------------------------------------------- output

fn out_flush() {
  if OUT_LEN > 0 {
    k = 0
    if KEPT == 0 {
      k = host_write(OUT_FD, OUT, OUT_LEN)
    } else {
      keep_out()
    }
    OUT_LEN = 0
    if k < 0 and OUT_FD == 1 {
      out_lost(k)
    }
  }
}

# The disk is full, or something like that. A program whose output is lost
# must not end as if all was well.
fn out_lost(error) {
  if error == -104 or error == -32 {
    # Nobody reads it any more, or part of it was never read. That is no
    # mistake: the program ends as it does when a pipe is closed (SIGPIPE).
    host_exit(128 + 13)
  }
  LINE = 0
  show_error(said("file"), say1(said("could not write the output: \{}"), os_text(error)), 0, 0)
  out_flush()
  host_exit(1)
  unreachable()
}

# What an error of the system means: "No space left on device (os error 28)".
fn os_text(error) {
  return say2("\{} (os error \{})", errnos.text(0 - error), int_text(0 - error))
}

fn keep_out() {
  used = load(KEPT + 8)
  if used + OUT_LEN > load(KEPT) {
    more = keeping_room(2 * (used + OUT_LEN))
    mem_copy(more + 16, KEPT + 16, used)
    KEPT = more
  }
  mem_copy(KEPT + 16 + used, OUT, OUT_LEN)
  store(KEPT + 8, used + OUT_LEN)
}

fn keeping_room(size) {
  p = alloc_plain(size + 16)
  store(p, size)
  store(p + 8, 0)
  return p
}

# From now on, what is written goes to this file: 1 is the output, and 2 is
# for errors.
fn out_to(fd) {
  if fd != OUT_FD {
    out_flush()
    OUT_FD = fd
  }
}

fn out_byte(b) {
  store8(OUT + OUT_LEN, b)
  OUT_LEN += 1
  if OUT_LEN == OUT_SIZE {
    out_flush()
  }
}

fn out_char(c) {
  if c < 128 {
    out_byte(c)
  } else if c < 2048 {
    out_byte(192 + shift_right(c, 6))
    out_byte(128 + bit_and(c, 63))
  } else if c < 65536 {
    out_byte(224 + shift_right(c, 12))
    out_byte(128 + bit_and(shift_right(c, 6), 63))
    out_byte(128 + bit_and(c, 63))
  } else {
    out_byte(240 + shift_right(c, 18))
    out_byte(128 + bit_and(shift_right(c, 12), 63))
    out_byte(128 + bit_and(shift_right(c, 6), 63))
    out_byte(128 + bit_and(c, 63))
  }
}

fn out_text(t) {
  n = tlen(t)
  for i in 0..<n {
    out_char(tchar(t, i))
  }
}

fn out_int(n) {
  if n >= 10 {
    out_int(n / 10)
  }
  out_byte(48 + n mod 10)
}

# ---------------------------------------------------------------- values

fn small(n) {
  return shift_left(n, 1) + 1
}

fn untag(v) {
  return shift_right(v, 1)
}

# Whether v is an object of the kind t. (nil and true are addresses where
# there is no kind.)
fn is_obj(v, t) {
  return bit_and(v, 3) == 0 and load32(v) == t
}

fn is_text(v) {
  return is_obj(v, T_TEXT)
}

fn is_list(v) {
  return is_obj(v, T_LIST)
}

fn is_map(v) {
  return is_obj(v, T_MAP)
}

# Whether v is a whole number.
fn is_whole(v) {
  return bit_and(v, 1) == 1 or is_obj(v, T_BIG)
}

fn is_number(v) {
  if bit_and(v, 1) == 1 or is_packed(v) {
    return true
  }
  return bit_and(v, 3) == 0 and is_number_kind(load32(v))
}

fn is_number_kind(t) {
  return t == T_BIG or t == T_FRACTION or t == T_FLOAT
}

# Approximate numbers (see numbers.os) from about 2^-255 to 2^257 are kept
# in the value itself. The bits after the sign say which power of 2 it is;
# in all of these numbers, the first three of them are 011 or 100. With one
# more they are 100 or 101. Turned by three places, the number has 1 and 0 as
# its lowest bits, after its sign; false and MISSING have them too, but are
# no such numbers.
fn is_packed(v) {
  return bit_and(v, 3) == 2 and below(MISSING, v)
}

# The approximate number in a value.
fn unpacked(v) {
  return as_float(rotate_right(v, 3) - TWO_60)
}

# The value for an approximate number of these 64 bits.
fn pack(b) {
  v = rotate_left(b + TWO_60, 3)
  if is_packed(v) {
    return v
  }
  p = alloc_plain(16)
  store32(p, T_FLOAT)
  store32(p + 4, 0)
  store(p + 8, b)
  return p
}

fn is_float(v) {
  return is_packed(v) or is_obj(v, T_FLOAT)
}

# Any 64-bit number as an Osumium value.
fn number(n) {
  if n >= MIN_SMALL and n <= MAX_SMALL {
    return small(n)
  }
  return big.from_i64(n)
}

# A whole number that fits in 64 bits as a plain one.
fn plain_whole(v) {
  if bit_and(v, 1) == 1 {
    return untag(v)
  }
  return big.plain(v)
}

# a / b for a b above 0, rounded down.
fn floor_div(a, b) {
  if a mod b < 0 {
    return a / b - 1
  }
  return a / b
}

# true or false, for a comparison's 1 or 0.
fn truth(c) {
  return FALSE + 2 * c
}

# What type(v) gives: the same in every language.
fn type_name(v) {
  if is_number(v) {
    return "number"
  }
  if v == NIL {
    return "nil"
  }
  if v == TRUE or v == FALSE {
    return "bool"
  }
  t = load32(v)
  if t == T_TEXT {
    return "string"
  }
  if t == T_LIST or t == T_RANGE {
    return "list"
  }
  if t == T_MAP {
    return "map"
  }
  if DATES == 1 {
    if t == T_DATE {
      return "date"
    }
  }
  if MATRICES == 1 {
    if t == T_MATRIX {
      return matrix.type_name(v)
    }
  }
  if AMOUNTS == 1 {
    if t == T_AMOUNT {
      if load32(v + 4) == 1 {
        return "percent"
      }
      return "quantity"
    }
  }
  if CLASSES == 1 {
    if t == T_OBJECT {
      return load(load(v + 8))
    }
    if t == T_FUNC and class_of(v) != 0 {
      return "class"
    }
  }
  return "function"
}

# The same for messages, in the reader's language.
fn kind_name(v) {
  if is_number(v) {
    return said("number")
  }
  if v == NIL {
    return said("nil")
  }
  if v == TRUE or v == FALSE {
    return said("bool")
  }
  t = load32(v)
  if t == T_TEXT {
    return said("string")
  }
  if t == T_LIST or t == T_RANGE {
    return said("list")
  }
  if t == T_MAP {
    return said("map")
  }
  if DATES == 1 {
    if t == T_DATE {
      return said("date")
    }
  }
  if MATRICES == 1 {
    if t == T_MATRIX {
      return matrix.kind_name(v)
    }
  }
  if AMOUNTS == 1 {
    if t == T_AMOUNT {
      return amounts.kind(v)
    }
  }
  if CLASSES == 1 {
    if t == T_OBJECT {
      return load(load(v + 8))
    }
    if t == T_FUNC and class_of(v) != 0 {
      return said("class")
    }
  }
  return said("function")
}

# ---------------------------------------------------------------- text

fn text_new(n) {
  t = alloc_plain(12 + 4 * n)
  store32(t, T_TEXT)
  store32(t + 4, n)
  store32(t + 8, 0)
  return t
}

fn tlen(t) {
  return load32(t + 4)
}

# Where the i-th character of a text is (counting from 0).
fn chars_at(t, i) {
  return t + 12 + 4 * i
}

fn tchar(t, i) {
  return load32(t + 12 + 4 * i)
}

fn tset(t, i, c) {
  store32(t + 12 + 4 * i, c)
}

fn char_text(c) {
  if c < 256 {
    return CHARS + 16 * c
  }
  t = text_new(1)
  tset(t, 0, c)
  return t
}

# n characters of t from the i-th (counting from 0).
fn text_part(t, i, n) {
  if n <= 0 {
    return ""
  }
  if n == 1 {
    return char_text(tchar(t, i))
  }
  if i == 0 and n == tlen(t) {
    return t
  }
  r = text_new(n)
  mem_copy(chars_at(r, 0), chars_at(t, i), 4 * n)
  return r
}

fn text_eq(a, b) {
  if a == b {
    return true
  }
  n = tlen(a)
  if n != tlen(b) {
    return false
  }
  i = 0
  while i < n {
    if tchar(a, i) != tchar(b, i) {
      return false
    }
    i += 1
  }
  return true
}

# -1, 0 or 1, comparing the numbers of the characters.
fn text_cmp(a, b) {
  na = tlen(a)
  nb = tlen(b)
  i = 0
  while i < na and i < nb {
    x = tchar(a, i)
    y = tchar(b, i)
    if x != y {
      if x < y {
        return -1
      }
      return 1
    }
    i += 1
  }
  if na == nb {
    return 0
  }
  if na < nb {
    return -1
  }
  return 1
}

fn text_join2(a, b) {
  na = tlen(a)
  nb = tlen(b)
  if na == 0 {
    return b
  }
  if nb == 0 {
    return a
  }
  t = text_new(na + nb)
  mem_copy(chars_at(t, 0), chars_at(a, 0), 4 * na)
  mem_copy(chars_at(t, na), chars_at(b, 0), 4 * nb)
  return t
}

fn text_repeat(t, k) {
  n = tlen(t)
  if k <= 0 or n == 0 {
    return ""
  }
  if k > MAX_REPEAT / n {
    fail(said("limit"), said("the string would be too long"), 0)
  }
  r = text_new(n * k)
  mem_repeat(chars_at(r, 0), chars_at(t, 0), 4 * n, k)
  return r
}

# Whether s is in t at i.
fn text_at(t, i, s) {
  n = tlen(s)
  if i < 0 or i + n > tlen(t) {
    return false
  }
  j = 0
  while j < n {
    if tchar(t, i + j) != tchar(s, j) {
      return false
    }
    j += 1
  }
  return true
}

# Where s is first in t from i on, or -1.
fn text_find(t, s, i) {
  last = tlen(t) - tlen(s)
  while i <= last {
    if text_at(t, i, s) {
      return i
    }
    i += 1
  }
  return -1
}

fn is_space(c) {
  if c == 32 or (c >= 9 and c <= 13) {
    return true
  }
  if c < 133 {
    return false
  }
  return c == 133 or c == 160 or c == 5760 or (c >= 8192 and c <= 8202) or c == 8232 or c == 8233 or c == 8239 or c == 8287 or c == 12288
}

fn is_digit(c) {
  return c >= 48 and c <= 57
}

fn is_letter(c) {
  if (c >= 65 and c <= 90) or (c >= 97 and c <= 122) {
    return true
  }
  if c < 128 or is_space(c) {
    return false
  }
  # Signs and punctuation that are not letters.
  if c < 192 {
    return c == 170 or c == 181 or c == 186
  }
  if c == 215 or c == 247 {
    return false
  }
  if (c >= 8192 and c <= 11263) or (c >= 12288 and c <= 12292) or (c >= 12296 and c <= 12320) {
    return false
  }
  if (c >= 65280 and c <= 65295) or (c >= 65306 and c <= 65312) or (c >= 65339 and c <= 65344) or (c >= 65371 and c <= 65381) {
    return false
  }
  return true
}

fn upper_of(c) {
  if c < 97 {
    return c
  }
  if c <= 122 {
    return c - 32
  }
  if c < 224 {
    if c == 181 {
      return 924
    }
    return c
  }
  if c <= 254 and c != 247 {
    return c - 32
  }
  if c == 255 {
    return 376
  }
  if c >= 256 and c <= 383 {
    if ((c <= 311 or (c >= 330 and c <= 375)) and bit_and(c, 1) == 1) or ((c >= 313 and c <= 328) or (c >= 377 and c <= 382)) and bit_and(c, 1) == 0 {
      return c - 1
    }
    return c
  }
  if c >= 945 and c <= 969 {
    if c == 962 {
      return 931
    }
    return c - 32
  }
  if c >= 1072 and c <= 1103 {
    return c - 32
  }
  if c >= 1104 and c <= 1119 {
    return c - 80
  }
  if c >= 65345 and c <= 65370 {
    return c - 32
  }
  return c
}

fn lower_of(c) {
  if c < 65 {
    return c
  }
  if c <= 90 {
    return c + 32
  }
  if c < 192 {
    return c
  }
  if c <= 222 and c != 215 {
    return c + 32
  }
  if c >= 256 and c <= 383 {
    if ((c <= 311 or (c >= 330 and c <= 375)) and bit_and(c, 1) == 0) or ((c >= 313 and c <= 328) or (c >= 377 and c <= 382)) and bit_and(c, 1) == 1 {
      return c + 1
    }
    if c == 376 {
      return 255
    }
    return c
  }
  if c >= 913 and c <= 937 and c != 930 {
    return c + 32
  }
  if c >= 1040 and c <= 1071 {
    return c + 32
  }
  if c >= 1024 and c <= 1039 {
    return c + 80
  }
  if c >= 65313 and c <= 65338 {
    return c + 32
  }
  return c
}

# ---------------------------------------------------------------- building text

# A builder makes a text a piece at a time: +0 where its characters are,
# +8 how many there are, +16 room for how many. One that is done is used
# again for the next text: IDLE is the last of these, and +8 of each is the
# one before it.
fn sb_new() {
  b = IDLE
  if b == 0 {
    b = alloc(24)
    store(b, 0)
    store(b, alloc_plain(256))
    store(b + 16, 64)
  } else {
    IDLE = load(b + 8)
  }
  store(b + 8, 0)
  return b
}

fn sb_room(b, more) {
  n = load(b + 8)
  cap = load(b + 16)
  if n + more > cap {
    while n + more > cap {
      cap = cap * 2
    }
    d = alloc_plain(4 * cap)
    mem_copy(d, load(b), 4 * n)
    store(b, d)
    store(b + 16, cap)
  }
}

# Whether n more characters fit without new memory.
fn sb_has_room(b, n) {
  return load(b + 8) + n <= load(b + 16)
}

# Adds the k characters at p.
fn sb_chars(b, p, k) {
  sb_room(b, k)
  n = load(b + 8)
  mem_copy(load(b) + 4 * n, p, 4 * k)
  store(b + 8, n + k)
}

fn sb_char(b, c) {
  sb_room(b, 1)
  n = load(b + 8)
  store32(load(b) + 4 * n, c)
  store(b + 8, n + 1)
}

fn sb_text(b, t) {
  sb_chars(b, chars_at(t, 0), tlen(t))
}

fn sb_done(b) {
  n = load(b + 8)
  t = text_new(n)
  mem_copy(chars_at(t, 0), load(b), 4 * n)
  store(b + 8, IDLE)
  IDLE = b
  return t
}

# A whole number as text.
fn int_text(n) {
  if n >= 0 and n < 10 {
    return char_text(48 + n)
  }
  m = n
  k = 0
  if n < 0 {
    m = 0 - n
    k = 1
  }
  rest = m
  while rest > 0 {
    rest = rest / 10
    k += 1
  }
  t = text_new(k)
  while m > 0 {
    k -= 1
    rest = m / 10
    tset(t, k, 48 + m - 10 * rest)
    m = rest
  }
  if n < 0 {
    tset(t, 0, 45)
  }
  return t
}

fn sb_int(b, n) {
  if n < 0 {
    sb_char(b, 45)
    n = 0 - n
  }
  if n >= 10 {
    sb_int(b, n / 10)
  }
  sb_char(b, 48 + n mod 10)
}

# ---------------------------------------------------------------- showing values

# How print shows a value: text as it is, anything else as in a list.
fn show(v) {
  v = own_words(v)
  if is_text(v) {
    return v
  }
  return repr(v)
}

# What is shown for v: what its method `str` gives, for an object that has one.
fn own_words(v) {
  if CLASSES == 1 {
    if is_obj(v, T_OBJECT) {
      method = load(load(v + 8) + 32)
      if method != 0 {
        return call_quietly(method, v)
      }
    }
  }
  return v
}

fn repr(v) {
  if bit_and(v, 1) == 1 {
    return int_text(untag(v))
  }
  b = sb_new()
  sb_repr(b, v, 0)
  return sb_done(b)
}

fn sb_show(b, v) {
  v = own_words(v)
  if is_text(v) {
    sb_text(b, v)
  } else {
    sb_repr(b, v, 0)
  }
}

fn sb_repr(b, v, depth) {
  if depth > 64 {
    sb_char(b, 8230)
    return 0
  }
  if bit_and(v, 1) == 1 {
    sb_int(b, untag(v))
    return 0
  }
  if v == NIL {
    sb_text(b, "nil")
    return 0
  }
  if v == TRUE {
    sb_text(b, "true")
    return 0
  }
  if v == FALSE {
    sb_text(b, "false")
    return 0
  }
  if is_float(v) {
    numbers.show_approx(b, numbers.bits_of(v))
    return 0
  }
  t = load32(v)
  if t == T_TEXT {
    sb_quote(b, v)
  } else if t == T_LIST {
    sb_char(b, 91)
    n = llen(v)
    for i in 0..<n {
      if i > 0 {
        sb_text(b, ", ")
      }
      sb_repr(b, lget(v, i), depth + 1)
    }
    sb_char(b, 93)
  } else if t == T_MAP {
    sb_char(b, 123)
    n = mcount(v)
    for i in 0..<n {
      if i > 0 {
        sb_text(b, ", ")
      }
      k = mkey(v, i)
      if is_name(k) {
        sb_text(b, k)
      } else {
        sb_quote(b, k)
      }
      sb_text(b, ": ")
      sb_repr(b, mvalue(v, i), depth + 1)
    }
    sb_char(b, 125)
  } else if t == T_RANGE {
    if DATES == 1 {
      if load32(v + 4) == 1 {
        calendar.sb_date(b, v)
        sb_text(b, "..")
        calendar.sb_date(b, v + 8)
        return 0
      }
    }
    sb_int(b, untag(load(v + 8)))
    sb_text(b, "..")
    sb_int(b, untag(load(v + 16)))
  } else if t == T_BIG {
    big.decimal(b, v)
  } else if t == T_FRACTION {
    numbers.show_fraction(b, v)
  } else if t == T_FUNC {
    what = load32(load(v + 8) + 8)
    sb_char(b, 60)
    if what == A_BUILT_IN {
      sb_text(b, said("builtin"))
    } else if what == A_CLASS {
      sb_text(b, word("class"))
    } else {
      sb_text(b, said("fn"))
    }
    name = load(load(v + 8) + 24)
    if name != 0 {
      sb_char(b, 32)
      sb_text(b, name)
    }
    sb_char(b, 62)
  } else {
    if CLASSES == 1 {
      if t == T_OBJECT {
        sb_object(b, v, depth)
      }
    }
    if MATRICES == 1 {
      if t == T_MATRIX {
        matrix.sb_matrix(b, v)
      }
    }
    if AMOUNTS == 1 {
      if t == T_AMOUNT {
        sb_text(b, amounts.show(v))
      }
    }
    if DATES == 1 {
      if t == T_DATE {
        calendar.sb_date(b, v)
      }
    }
  }
  return 0
}

fn sb_quote(b, t) {
  sb_char(b, 34)
  n = tlen(t)
  for i in 0..<n {
    c = tchar(t, i)
    if c == 34 {
      sb_text(b, "\\\"")
    } else if c == 92 {
      sb_text(b, "\\\\")
    } else if c == 10 {
      sb_text(b, "\\n")
    } else if c == 9 {
      sb_text(b, "\\t")
    } else if c == 123 {
      sb_text(b, "\\\{")
    } else if c == 125 {
      sb_text(b, "\\\}")
    } else {
      sb_char(b, c)
    }
  }
  sb_char(b, 34)
}

# Whether a map key is shown without quotes.
fn is_name(t) {
  n = tlen(t)
  if n == 0 {
    return false
  }
  for i in 0..<n {
    c = tchar(t, i)
    if not (is_letter(c) or c == 95 or (i > 0 and is_digit(c))) {
      return false
    }
  }
  return true
}

# "…\{x\}…": the text so far, with one value more, and when it is complete.
fn interp_new() {
  return sb_new()
}

fn interp_add(b, v) {
  sb_show(b, v)
  return b
}

fn interp_done(b) {
  return sb_done(b)
}

# ---------------------------------------------------------------- errors

# In files of the runtime said("…") is a message in the language of the person
# who runs the program, named("len") the name of a built-in function and
# word("in") a keyword, both as the program writes them: gen.os puts the
# texts there. In a message {} stands for the next value and {0}, {1} … for a
# given one; {{ and }} are braces.

# A message with its values, which are texts.
fn say4(t, a, b, c, d) {
  given = alloc(32)
  store(given, a)
  store(given + 8, b)
  store(given + 16, c)
  store(given + 24, d)
  out = sb_new()
  n = tlen(t)
  next = 0
  i = 0
  while i < n {
    ch = tchar(t, i)
    if ch != 123 and ch != 125 {
      sb_char(out, ch)
      i += 1
    } else if tchar(t, i + 1) == ch {
      sb_char(out, ch)
      i += 2
    } else if tchar(t, i + 1) == 125 {
      sb_text(out, load(given + 8 * next))
      next += 1
      i += 2
    } else {
      sb_text(out, load(given + 8 * (tchar(t, i + 1) - 48)))
      i += 3
    }
  }
  return sb_done(out)
}

fn say1(t, a) {
  return say4(t, a, 0, 0, 0)
}

fn say2(t, a, b) {
  return say4(t, a, b, 0, 0)
}

fn say3(t, a, b, c) {
  return say4(t, a, b, c, 0)
}

# Whether a number of things takes the singular: French counts zero as one.
fn is_one(n) {
  return n == 1 or (n == 0 and ZERO_IS_ONE == 1)
}

# Something is wrong: `kind` is what kind of error it is, and `hint` what to do
# about it, or 0. The program ends, unless it catches the error.
fn fail(kind, message, hint) {
  if CATCHES == 1 {
    throw new_error(kind, message, hint, MISSING)
  }
  show_error(kind, message, hint, calls_now())
  host_exit(1)
  unreachable()
}

# The calls that led to an error, if anybody will see it.
fn calls_now() {
  if TRACES == 1 {
    if CATCHING == 0 {
      return trace.now()
    }
  }
  return 0
}

fn new_error(kind, message, hint, value) {
  e = alloc(56)
  store32(e, T_ERROR)
  store(e + 8, kind)
  store(e + 16, message)
  store(e + 24, hint)
  store(e + 32, LINE)
  store(e + 40, value)
  store(e + 48, 0)
  if kind != 0 {
    store(e + 48, calls_now())
  }
  return e
}

# The value of a mistake that nothing in the program can catch.
let NO_CATCH = 8

# Whether nothing in the program can catch e, 1 or 0: what exit(code) throws,
# and calls that were nested too deeply when that is thrown (tests.os).
fn rt_is_end(e) {
  if load(e + 8) == 0 or load(e + 40) == NO_CATCH {
    return 1
  }
  return 0
}

# What catch gets: the value that was thrown, or the message of a mistake.
fn rt_caught(e) {
  if load(e + 40) != MISSING {
    return load(e + 40)
  }
  return load(e + 16)
}

# Nothing in the program caught e.
fn rt_uncaught(e) {
  if load(e + 8) == 0 {
    out_flush()
    host_exit(untag(load(e + 40)))
    unreachable()
  }
  show_thrown(e)
  host_exit(1)
  unreachable()
}

# Shows what was thrown, and where in the program that was.
fn show_thrown(e) {
  LINE = load(e + 32)
  message = load(e + 16)
  if message == 0 {
    message = show(load(e + 40))
  }
  show_error(load(e + 8), message, load(e + 24), load(e + 48))
}

# Where errors are shown: among the errors (2), or as output (1).
var ERRORS_ON = 2
# Whether they are shown in colors.
var PAINTS = 0

# Whether what goes to this file (1 or 2) may have colors: somebody sees it in
# a terminal, or wants it (see linux.os and ../host/system.mjs).
fn has_colors(file) {
  return host_calls(2, file, 0) == 1
}

# What follows looks like this: "1;31" is bold and red, "0" as usual again.
fn paint(how) {
  if PAINTS == 1 {
    out_byte(27)
    out_byte(91)
    out_text(how)
    out_byte(109)
  }
}

# Shows what is wrong, where in the program, and which calls led there (or 0).
fn show_error(kind, message, hint, calls) {
  out_flush()
  OUT_FD = 2
  PAINTS = has_colors(ERRORS_ON)
  paint("1;31")
  out_text(said("error"))
  out_byte(91)
  out_text(kind)
  out_byte(93)
  paint("0;1")
  out_text(": ")
  out_text(message)
  paint("0")
  out_byte(10)
  if LINE != 0 {
    show_place(LINE)
  }
  if hint != 0 {
    out_text("  = ")
    paint("1;36")
    out_text(said("hint"))
    paint("0")
    out_text(": ")
    out_text(hint)
    out_byte(10)
  }
  if TRACES == 1 {
    if calls != 0 {
      trace.show(calls)
    }
  }
  out_flush()
  return 0
}

# The file and the line of a place (see LINE), and when the program has its
# text with it, the line itself with a mark under what is meant.
fn show_place(place) {
  file = 3 * shift_right(place, 20)
  k = bit_and(place, 1048575)
  source = lget(FILES, file + 1)
  if source == 0 {
    out_text("  ")
    out_blue("-->")
    out_byte(32)
    out_text(lget(FILES, file))
    out_byte(58)
    out_int(k)
    out_byte(10)
    return 0
  }
  at_place = lget(FILES, file + 2) + 8 * k
  t = utf8_decode(source + 8, load(source), 0)
  show_source(lget(FILES, file), t, load32(at_place), load32(at_place + 4))
}

# Where `size` characters of the program's text t are, from the one after
# `start` others: PLACE_LINE is the number of their line, which goes from
# PLACE_FROM up to before PLACE_UNTIL in t, and the returned number is where
# they end in it.
var PLACE_LINE = 0
var PLACE_FROM = 0
var PLACE_UNTIL = 0

fn find_place(t, start, size) {
  line = 1
  from = 0
  for i in 0..<start {
    c = tchar(t, i)
    if c == 10 {
      line += 1
      from = i + 1
    }
    if SESSION == 1 {
      # Here the next input starts, with a line 1 of its own.
      if c == 30 {
        line = 1
        from = i + 1
      }
    }
  }
  until = from
  while until < tlen(t) and tchar(t, until) != 10 and tchar(t, until) != 30 {
    until += 1
  }
  while until > from and tchar(t, until - 1) == 13 {
    until -= 1
  }
  PLACE_LINE = line
  PLACE_FROM = from
  PLACE_UNTIL = until
  if start + size > until {
    return until
  }
  return start + size
}

# Puts a place that the code notes into a list: the name of the file, the
# number of the line, and the line in three parts, of which the second is the
# place. The parts are nil when the program has no text with it.
fn put_place(found, place) {
  file = 3 * shift_right(place, 20)
  k = bit_and(place, 1048575)
  lpush(found, lget(FILES, file))
  source = lget(FILES, file + 1)
  if source == 0 or place == 0 {
    lpush(found, small(k))
    repeat 3 {
      lpush(found, NIL)
    }
    return 0
  }
  at_place = lget(FILES, file + 2) + 8 * k
  t = utf8_decode(source + 8, load(source), 0)
  start = load32(at_place)
  end = find_place(t, start, load32(at_place + 4))
  if start > end {
    start = end
  }
  lpush(found, small(PLACE_LINE))
  lpush(found, text_part(t, PLACE_FROM, start - PLACE_FROM))
  lpush(found, text_part(t, start, end - start))
  lpush(found, text_part(t, end, PLACE_UNTIL - end))
}

# `size` characters of the program's text t, from the one after `start` others.
fn show_source(name, t, start, size) {
  end = find_place(t, start, size)
  line = PLACE_LINE
  from = PLACE_FROM
  until = PLACE_UNTIL
  if start > end {
    start = end
  }
  # The numbers of the lines are as wide as this one.
  gutter = tlen(int_text(line))
  out_many(32, gutter + 1)
  out_blue("-->")
  out_byte(32)
  out_text(name)
  out_byte(58)
  out_int(line)
  out_byte(58)
  out_int(start - from + 1)
  out_byte(10)
  out_many(32, gutter + 1)
  out_blue("|")
  out_byte(10)
  paint("34")
  out_int(line)
  out_text(" |")
  paint("0")
  out_byte(32)
  for i in from..<until {
    c = tchar(t, i)
    if c == 9 {
      out_many(32, 4)
    } else {
      out_char(c)
    }
  }
  out_byte(10)
  out_many(32, gutter + 1)
  out_blue("|")
  out_many(32, 1 + width_of(t, from, start))
  marks = width_of(t, start, end)
  if marks == 0 {
    marks = 1
  }
  paint("1;31")
  out_many(94, marks)
  paint("0")
  out_byte(10)
}

# The frame around a line of the program.
fn out_blue(t) {
  paint("34")
  out_text(t)
  paint("0")
}

fn out_many(b, n) {
  repeat n {
    out_byte(b)
  }
}

# How many columns of a terminal the characters of t from i up to before n
# take: those of East Asia take two.
fn width_of(t, i, n) {
  columns = 0
  while i < n {
    c = tchar(t, i)
    columns += 1
    if c == 9 {
      columns += 3
    } else if c >= 4352 and is_wide(c) {
      columns += 1
    }
    i += 1
  }
  return columns
}

fn is_wide(c) {
  if c < 65040 {
    return (c <= 4447 or (c >= 11904 and c <= 42191) or (c >= 44032 and c <= 55203)
      or (c >= 63744 and c <= 64255))
  }
  return ((c >= 65072 and c <= 65103) or (c >= 65280 and c <= 65376)
    or (c >= 65504 and c <= 65510) or (c >= 127744 and c <= 129791)
    or (c >= 131072 and c <= 262141))
}

# A message about a value: how it is shown, and its kind.
fn fail_value(t, v, hint) {
  fail(said("type"), say2(t, repr(v), kind_name(v)), hint)
}

# A message about the kind of a value.
fn fail_kind(t, v) {
  fail(said("type"), say1(t, kind_name(v)), 0)
}

# "number and nil cannot be added"
fn fail_pair(t, a, b) {
  hint = no_number(a)
  if hint == 0 {
    hint = no_number(b)
  }
  if DATES == 1 {
    if hint == 0 {
      hint = no_date(a, b) + no_date(b, a)
    }
  }
  if hint == 0 {
    # "17:45" - "9:00"
    hint = rt_no_text(a)
    if hint == 0 {
      hint = rt_no_text(b)
    }
  }
  fail(said("type"), say2(t, kind_name(a), kind_name(b)), hint)
}

# What helps when a calculation meets this value, or 0: nil, since a table may
# have empty cells, or a text with a number in it.
fn no_number(v) {
  if v == NIL {
    return say1(said("nil means that there is no value, as in an empty cell of a table; check with x != \{} first"), word("nil"))
  }
  if is_text(v) {
    if numbers.rt_in_text(v) != NIL {
      shown = repr(v)
      return say2(said("\{} is text; \{} makes a number of it"), shown, say2("\{}(\{})", named("num"), shown))
    }
  }
  return 0
}

# "argument 1 of upper must be a string (got number)"
fn fail_arg(i, name, what, v) {
  t = said("argument \{} of \{} must be \{} (got \{})")
  hint = 0
  if v == NIL or equal(what, said("a number")) or equal(what, said("a whole number")) or equal(what, said("an angle or a number")) {
    hint = no_number(v)
  }
  if is_map(v) and equal(what, said("a list")) {
    hint = say2(said("\{}(…) gives the values of a map as a list, and \{}(…) its keys"), named("values"), named("keys"))
  }
  if DATES == 1 {
    if is_date(v) and equal(what, said("a string")) {
      hint = parts_of_date()
    }
  }
  fail(said("type"), say4(t, int_text(i), name, what, kind_name(v)), hint)
}

# The same, for prelude.os: i is an Osumium number.
fn rt_bad_arg(i, name, what, v) {
  fail_arg(untag(i), name, what, v)
}

# sum and avg, for prelude.os: there must be nothing else than numbers (and
# matrices) in the list.
fn rt_want_numbers(xs, name) {
  if not is_obj(xs, T_LIST) {
    return NIL
  }
  for i in 0..<llen(xs) {
    v = lget(xs, i)
    if not is_number(v) {
      if rt_is_matrix(v) == FALSE and rt_is_amount(v) == FALSE {
        t = said("\{} needs numbers, but one of the values is \{}")
        fail(said("type"), say2(t, name, repr(v)), no_number(v))
      }
    }
  }
  return NIL
}

# "pop takes 1 to 2 arguments (0 given)": `least` and `most` are numbers of the
# language, and most is nil when there may be any number more.
fn rt_bad_count(name, least, most, items) {
  t = said("\{} takes \{} to \{} arguments (\{} given)")
  given = int_text(llen(items))
  if most != NIL and most != least {
    fail(said("type"), say4(t, name, repr(least), repr(most), given), 0)
  }
  if most == NIL {
    t = said("\{} takes at least \{} arguments (\{} given)")
    if is_one(untag(least)) {
      t = said("\{} takes at least \{} argument (\{} given)")
    }
  } else {
    t = said("\{} takes \{} arguments (\{} given)")
    if is_one(untag(least)) {
      t = said("\{} takes \{} argument (\{} given)")
    }
  }
  fail(said("type"), say3(t, name, repr(least), given), 0)
}

# The map has no such key.
fn fail_key(m, k) {
  fail(said("name"), say1(said("the map has no key '\{}'"), k), hint_for_key(m, k))
}

# One of its keys that is written almost the same, or else how to ask for a
# key that may be missing.
fn hint_for_key(m, k) {
  near = 0
  for i in 0..<mcount(m) {
    near = nearer(k, mkey(m, i), near)
  }
  if near != 0 {
    return say1(said("did you mean '\{}'?"), near)
  }
  t = said("use \{}(map, \"key\", default) for keys that may be missing")
  return say1(t, named("get"))
}

# The better one of two suggestions for a name, `other` and `best` (0: there is
# none so far): the one that differs in fewer letters, then the one that is
# closest in length, then the first one in the order of the alphabet.
fn nearer(name, other, best) {
  if text_eq(name, other) {
    return best
  }
  n = tlen(name)
  most = 3
  if n <= 2 {
    # Any other short name is close: only one with a letter of it counts.
    most = 1
    if not has_letter_of(name, other) {
      return best
    }
  } else if n <= 5 {
    most = 2
  }
  away = letters_between(name, other)
  if away > most {
    return best
  }
  if best == 0 {
    return other
  }
  d = away - letters_between(name, best)
  if d == 0 {
    d = distance(tlen(other), n) - distance(tlen(best), n)
  }
  if d == 0 {
    d = text_cmp(other, best)
  }
  if d < 0 {
    return other
  }
  return best
}

fn distance(a, b) {
  if a < b {
    return b - a
  }
  return a - b
}

fn has_letter_of(name, other) {
  for i in 0..<tlen(other) {
    for j in 0..<tlen(name) {
      if tchar(name, j) == tchar(other, i) {
        return true
      }
    }
  }
  return false
}

# How many letters have to be put in, taken away or changed to make one text
# of the other.
fn letters_between(a, b) {
  n = tlen(b)
  row = alloc_plain(8 * n + 8)
  for j in 0..n {
    store(row + 8 * j, j)
  }
  for i in 1..tlen(a) {
    # What was at the place before, in the row above.
    above = load(row)
    store(row, i)
    for j in 1..n {
      cost = above
      if tchar(a, i - 1) != tchar(b, j - 1) {
        cost += 1
      }
      above = load(row + 8 * j)
      cost = least(cost, least(above, load(row + 8 * j - 8)) + 1)
      store(row + 8 * j, cost)
    }
  }
  return load(row + 8 * n)
}

fn want_text(v, i, name) {
  if not is_text(v) {
    fail_arg(i, name, said("a string"), v)
  }
  return v
}

fn want_list(v, i, name) {
  if not is_list(v) {
    fail_arg(i, name, said("a list"), v)
  }
  return v
}

fn want_map(v, i, name) {
  if not is_map(v) {
    fail_arg(i, name, said("a map"), v)
  }
  return v
}

# A whole number as a plain one.
fn want_int(v, i, name) {
  if bit_and(v, 1) == 0 {
    n = numbers.as_whole(v)
    if bit_and(n, 1) == 0 {
      fail_arg(i, name, said("a whole number"), v)
    }
    v = n
  }
  return untag(v)
}

fn rt_want_int(v, i, name) {
  want_int(v, untag(i), name)
  return NIL
}

fn rt_want_list(v, name) {
  want_list(v, 1, name)
  return NIL
}

# The same for functions on the 64 bits of a number.
fn want_whole(v, i, name) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 0 and not is_obj(n, T_BIG) {
    fail_arg(i, name, said("a whole number"), v)
  }
  return n
}

fn want_bits(v, i, name) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 1 {
    return untag(n)
  }
  if not (is_obj(n, T_BIG) and big.fits(n)) {
    fail_arg(i, name, said("a whole number"), v)
  }
  return big.plain(n)
}

# ---------------------------------------------------------------- lists

# An empty list with room for cap items.
fn list_new(cap) {
  l = alloc_listed(24 + 8 * cap)
  store32(l, T_LIST)
  store32(l + 4, 0)
  store32(l + 8, cap)
  store(l + 16, l + 24)
  return l
}

fn llen(l) {
  return load32(l + 4)
}

fn lget(l, i) {
  return load(load(l + 16) + 8 * i)
}

fn lset(l, i, v) {
  store(load(l + 16) + 8 * i, v)
}

fn lpush(l, v) {
  n = load32(l + 4)
  if n == load32(l + 8) {
    cap = 2 * n
    if cap < 4 {
      cap = 4
    }
    items = alloc(8 * cap)
    if n > 0 {
      mem_copy(items, load(l + 16), 8 * n)
    }
    store(l + 16, items)
    store32(l + 8, cap)
  }
  store(load(l + 16) + 8 * n, v)
  store32(l + 4, n + 1)
}

# [a, b, …]: a list with n items, nil for now, right after its first 24
# bytes; the program puts the values there.
fn list_of(n) {
  l = alloc_listed(24 + 8 * n)
  store32(l, T_LIST)
  store32(l + 4, n)
  store32(l + 8, n)
  store(l + 16, l + 24)
  mem_fill(l + 24, 0, 8 * n)
  return l
}

# Push, and leave the list.
fn list_add(l, v) {
  lpush(l, v)
  return l
}

# For the compiler: how many items, and the i-th (from 0).
fn list_len(l) {
  return load32(l + 4)
}

fn list_get(l, i) {
  return load(load(l + 16) + 8 * i)
}

# For for loops: the address of the first item, and that of the end.
fn list_start(l) {
  return load(l + 16)
}

fn list_end(l) {
  return load(l + 16) + 8 * load32(l + 4)
}

# Take out the i-th item (from 0).
fn ltake(l, i) {
  n = llen(l)
  items = load(l + 16)
  v = load(items + 8 * i)
  mem_copy(items + 8 * i, items + 8 * i + 8, 8 * (n - 1 - i))
  store32(l + 4, n - 1)
  return v
}

# Put v before the i-th item (from 0); i may be the length.
fn lput(l, i, v) {
  lpush(l, NIL)
  n = llen(l)
  items = load(l + 16)
  mem_copy(items + 8 * i + 8, items + 8 * i, 8 * (n - 1 - i))
  store(items + 8 * i, v)
}

# A new list of n items of l from the i-th.
fn list_part(l, i, n) {
  if n <= 0 {
    return list_new(0)
  }
  r = list_new(n)
  mem_copy(load(r + 16), load(l + 16) + 8 * i, 8 * n)
  store32(r + 4, n)
  return r
}

fn pair(a, b) {
  l = list_new(2)
  lpush(l, a)
  lpush(l, b)
  return l
}

# ---------------------------------------------------------------- maps

fn map_new() {
  m = alloc_listed(40)
  store32(m, T_MAP)
  store32(m + 4, 0)
  store32(m + 8, 0)
  store32(m + 12, 0)
  store(m + 16, m + 40)
  store(m + 32, 0)
  return m
}

# Gives a map more names: when it has no such key, `others` is asked for it.
fn rt_more_names(m, others) {
  store(m + 32, others)
  return m
}

# \{a: …, b: …\}: a map with a copy of these n entries right after its first 40
# bytes; the program puts the values there.
fn map_of(entries, n) {
  m = alloc_listed(40 + 16 * n)
  store32(m, T_MAP)
  store32(m + 4, n)
  store32(m + 8, n)
  store32(m + 12, 0)
  store(m + 16, m + 40)
  store(m + 32, 0)
  mem_copy(m + 40, entries, 16 * n)
  if n > FEW_KEYS {
    map_reindex(m)
  }
  return m
}

# Set, and leave the map, unless v has no value.
fn map_add_known(m, k, v) {
  if v != MISSING {
    map_set(m, k, v)
  }
  return m
}

fn mcount(m) {
  return load32(m + 4)
}

fn mkey(m, i) {
  return load(load(m + 16) + 16 * i)
}

fn mvalue(m, i) {
  return load(load(m + 16) + 16 * i + 8)
}

# Keys are text; any other value stands for how it is shown.
fn map_key(k) {
  if is_text(k) {
    return k
  }
  if is_number(k) {
    return show(k)
  }
  if DATES == 1 {
    if is_date(k) {
      return show(k)
    }
  }
  fail_kind(said("map keys must be strings (not a \{})"), k)
}

# A number from the characters of a text, never 0; the text keeps it.
fn hash(t) {
  h = load32(t + 8)
  if h != 0 {
    return h
  }
  h = 2166136261
  n = tlen(t)
  i = 0
  while i < n {
    h = bit_and(bit_xor(h, tchar(t, i)) * 16777619, 4294967295)
    i += 1
  }
  if h == 0 {
    h = 1
  }
  store32(t + 8, h)
  return h
}

# The number of the entry with this key (from 0), or -1.
fn map_find(m, key) {
  entries = load(m + 16)
  size = load32(m + 12)
  if size == 0 {
    # Few keys: look at each. Most are the very text that is looked for.
    n = mcount(m)
    i = 0
    while i < n {
      if load(entries + 16 * i) == key {
        return i
      }
      i += 1
    }
    h = hash(key)
    i = 0
    while i < n {
      k = load(entries + 16 * i)
      if hash(k) == h and text_eq(k, key) {
        return i
      }
      i += 1
    }
    return -1
  }
  mask = size - 1
  index = load(m + 24)
  h = hash(key)
  i = bit_and(h, mask)
  while true {
    slot = load32(index + 4 * i)
    if slot == 0 {
      return -1
    }
    k = load(entries + 16 * (slot - 1))
    if k == key or (load32(k + 8) == h and text_eq(k, key)) {
      return slot - 1
    }
    i = bit_and(i + 1, mask)
  }
}

# The address of the value of a key, or 0.
fn value_place(m, key) {
  p = load(m + 16)
  if load32(m + 12) == 0 {
    # The names of fields are the same texts everywhere in a program.
    stop = p + 16 * mcount(m)
    while p < stop {
      if load(p) == key {
        return p + 8
      }
      p += 16
    }
  }
  e = map_find(m, key)
  if e < 0 {
    if load(m + 32) != 0 {
      return value_place(load(m + 32), key)
    }
    return 0
  }
  return load(m + 16) + 16 * e + 8
}

fn map_get(m, key) {
  e = map_find(m, key)
  if e < 0 {
    if load(m + 32) != 0 {
      return map_get(load(m + 32), key)
    }
    return MISSING
  }
  return mvalue(m, e)
}

fn map_set(m, key, v) {
  e = map_find(m, key)
  if e >= 0 {
    store(load(m + 16) + 16 * e + 8, v)
    return 0
  }
  n = load32(m + 4)
  if n == load32(m + 8) {
    cap = 2 * n
    if cap < 4 {
      cap = 4
    }
    entries = alloc(16 * cap)
    if n > 0 {
      mem_copy(entries, load(m + 16), 16 * n)
    }
    store(m + 16, entries)
    store32(m + 8, cap)
  }
  entries = load(m + 16)
  store(entries + 16 * n, key)
  store(entries + 16 * n + 8, v)
  store32(m + 4, n + 1)
  if n >= FEW_KEYS {
    if 2 * (n + 1) > load32(m + 12) {
      map_reindex(m)
    } else {
      map_slot(m, key, n)
    }
  }
  return 0
}

fn map_slot(m, key, e) {
  mask = load32(m + 12) - 1
  index = load(m + 24)
  i = bit_and(hash(key), mask)
  while load32(index + 4 * i) != 0 {
    i = bit_and(i + 1, mask)
  }
  store32(index + 4 * i, e + 1)
}

fn map_reindex(m) {
  n = load32(m + 4)
  if n <= FEW_KEYS {
    store32(m + 12, 0)
    return 0
  }
  size = 8
  while size < 4 * n {
    size = size * 2
  }
  index = alloc_plain(4 * size)
  mem_fill(index, 0, 4 * size)
  store(m + 24, index)
  store32(m + 12, size)
  for e in 0..<n {
    map_slot(m, mkey(m, e), e)
  }
}

# Take out a key: its value, or MISSING.
fn map_remove(m, key) {
  e = map_find(m, key)
  if e < 0 {
    return MISSING
  }
  v = mvalue(m, e)
  n = load32(m + 4)
  entries = load(m + 16)
  mem_copy(entries + 16 * e, entries + 16 * e + 16, 16 * (n - 1 - e))
  store32(m + 4, n - 1)
  map_reindex(m)
  return v
}

# ---------------------------------------------------------------- sorting

# The items of a list in the order of their keys: `by` has the key of each,
# or is the same list. The smallest is first, or with `down` the largest;
# items with equal keys stay in the order they were in.
#
# The keys, each with its item after it if they are not the same, are put in
# order in groups of 8, then these are merged two by two, from one place in
# memory to another and back.
fn rt_sorted(items, by, down) {
  n = llen(items)
  size = 8
  if by != items {
    size = 16
  }
  from = alloc(size * n)
  if size == 8 {
    mem_copy(from, load(items + 16), 8 * n)
  } else {
    keys = load(by + 16)
    values = load(items + 16)
    for i in 0..<n {
      store(from + 16 * i, load(keys + 8 * i))
      store(from + 16 * i + 8, load(values + 8 * i))
    }
  }
  stop = from + size * n
  start = from
  while start < stop {
    sort_group(start, least(start + 8 * size, stop), size, down == TRUE)
    start += 8 * size
  }
  if n > 8 {
    other = alloc(size * n)
    width = 8 * size
    while width < size * n {
      start = 0
      while start < size * n {
        middle = least(start + width, size * n)
        merge(from + start, from + middle, from + least(middle + width, size * n), other + start, size, down == TRUE)
        start = middle + width
      }
      t = from
      from = other
      other = t
      width = 2 * width
    }
  }
  l = list_new(n)
  store32(l + 4, n)
  place = load(l + 16)
  if size == 8 {
    mem_copy(place, from, 8 * n)
  } else {
    for i in 0..<n {
      store(place + 8 * i, load(from + 16 * i + 8))
    }
  }
  return l
}

# Whether an item with the key x, which is after one with the key y, has to
# be before it.
fn goes_first(x, y, down) {
  if bit_and(bit_and(x, y), 1) == 1 {
    if down {
      return x > y
    }
    return x < y
  }
  if down {
    return order(x, y) > 0
  }
  return order(x, y) < 0
}

# Put a few keys, from start to stop, in order: each goes down to its place
# among those before it.
fn sort_group(start, stop, size, down) {
  p = start + size
  while p < stop {
    x = load(p)
    item = 0
    if size == 16 {
      item = load(p + 8)
    }
    q = p
    while q > start and goes_first(x, load(q - size), down) {
      store(q, load(q - size))
      if size == 16 {
        store(q + 8, load(q - 8))
      }
      q -= size
    }
    store(q, x)
    if size == 16 {
      store(q + 8, item)
    }
    p += size
  }
}

# Merge the keys from a to b and those from b to stop, both in order, to d.
fn merge(a, b, stop, d, size, down) {
  middle = b
  if b == stop or not goes_first(load(b), load(b - size), down) {
    # They are in order already.
    mem_copy(d, a, stop - a)
    return 0
  }
  x = load(a)
  y = load(b)
  while true {
    if goes_first(y, x, down) {
      store(d, y)
      if size == 16 {
        store(d + 8, load(b + 8))
      }
      b += size
      d += size
      if b == stop {
        mem_copy(d, a, middle - a)
        return 0
      }
      y = load(b)
    } else {
      store(d, x)
      if size == 16 {
        store(d + 8, load(a + 8))
      }
      a += size
      d += size
      if a == middle {
        mem_copy(d, b, stop - b)
        return 0
      }
      x = load(a)
    }
  }
}

# Give a list the items of another.
fn rt_take_items(l, others) {
  store32(l + 4, load32(others + 4))
  store32(l + 8, load32(others + 8))
  store(l + 16, load(others + 16))
  return NIL
}

# ---------------------------------------------------------------- ranges

# +4 is 1 for a range of dates, whose ends are the numbers of its days.
fn range_new(a, b) {
  r = alloc(24)
  store(r, T_RANGE)
  store(r + 8, a)
  store(r + 16, b)
  return r
}

fn range_len(r) {
  n = untag(load(r + 16)) - untag(load(r + 8)) + 1
  if n < 0 {
    return 0
  }
  return n
}

# The i-th number of a range (from 0).
fn range_at(r, i) {
  if DATES == 1 {
    if load32(r + 4) == 1 {
      return rt_date(load(r + 8) + 2 * i)
    }
  }
  return load(r + 8) + 2 * i
}

# The numbers of a range as a list.
fn range_list(r) {
  n = range_len(r)
  l = list_new(n)
  for i in 0..<n {
    lpush(l, range_at(r, i))
  }
  return l
}

# A range as the list of its numbers; anything else as it is.
fn as_list(v) {
  if is_obj(v, T_RANGE) {
    return range_list(v)
  }
  if MATRICES == 1 {
    if matrix.is_matrix(v) {
      return matrix.items(v)
    }
  }
  return v
}

fn op_range(a, b) {
  if DATES == 1 {
    if is_date(a) and is_date(b) {
      return range_of_days(load(a + 8), load(b + 8))
    }
  }
  return range_new(op_int(a), op_int(b))
}

fn op_range_below(a, b) {
  if DATES == 1 {
    if is_date(a) and is_date(b) {
      return range_of_days(load(a + 8), load(b + 8) - 2)
    }
  }
  return range_new(op_int(a), op_int(b) - 2)
}

fn range_of_days(a, b) {
  r = range_new(a, b)
  store32(r + 4, 1)
  return r
}

# An end of a range, which is on a line of its own.
fn op_end(v) {
  if DATES == 1 {
    if is_date(v) {
      return v
    }
  }
  return op_int(v)
}

# For a loop over a..b, which counts without making the range: 1 when it goes
# from one date to another. Then it counts the numbers of their days.
fn op_days(a, b) {
  if is_date(a) and is_date(b) {
    return 1
  }
  return 0
}

fn op_count_from(v, days) {
  if days == 1 {
    return load(v + 8)
  }
  return op_int(v)
}

fn op_counted(i, days) {
  if days == 1 {
    return rt_date(i)
  }
  return i
}

# ---------------------------------------------------------------- arithmetic

fn op_add(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return number(untag(a) + untag(b))
  }
  if is_packed(a) and is_packed(b) {
    return pack(bits(unpacked(a) + unpacked(b)))
  }
  if is_text(a) {
    if AMOUNTS == 1 {
      if is_amount(b) {
        if starts_with_digit(a) {
          # "2026-12-29" + 3 days
          amounts.want_no_time(a, b)
        }
      }
    }
    return text_join2(a, show(b))
  }
  if is_text(b) {
    return text_join2(show(a), b)
  }
  if is_number(a) and is_number(b) {
    if is_whole(a) and is_whole(b) {
      return big.add(a, b)
    }
    return numbers.add(a, b)
  }
  if DATES == 1 {
    if is_date(a) or is_date(b) {
      return dates.add(a, b)
    }
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.add(a, b)
    }
  }
  if AMOUNTS == 1 {
    if same_unit(a, b) {
      return rt_like(a, op_add(load(a + 8), load(b + 8)))
    }
    if is_amount(a) or is_amount(b) {
      return amounts.add(a, b)
    }
  }
  a = as_list(a)
  b = as_list(b)
  if is_list(a) and is_list(b) {
    na = llen(a)
    nb = llen(b)
    r = list_new(na + nb)
    if na > 0 {
      mem_copy(load(r + 16), load(a + 16), 8 * na)
    }
    if nb > 0 {
      mem_copy(load(r + 16) + 8 * na, load(b + 16), 8 * nb)
    }
    store32(r + 4, na + nb)
    return r
  }
  if is_map(a) and is_map(b) {
    # Both; where they have the same key, b's value.
    r = map_new()
    for i in 0..<mcount(a) {
      map_set(r, mkey(a, i), mvalue(a, i))
    }
    for i in 0..<mcount(b) {
      map_set(r, mkey(b, i), mvalue(b, i))
    }
    return r
  }
  fail_pair(said("\{} and \{} cannot be added"), a, b)
}

fn op_sub(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return number(untag(a) - untag(b))
  }
  if is_packed(a) and is_packed(b) {
    return pack(bits(unpacked(a) - unpacked(b)))
  }
  if is_number(a) and is_number(b) {
    if is_whole(a) and is_whole(b) {
      return big.sub(a, b)
    }
    return numbers.sub(a, b)
  }
  if DATES == 1 {
    if is_date(a) {
      return dates.subtract(a, b)
    }
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.subtract(a, b)
    }
  }
  if AMOUNTS == 1 {
    if same_unit(a, b) {
      return rt_like(a, op_sub(load(a + 8), load(b + 8)))
    }
    if is_amount(a) or is_amount(b) {
      return amounts.subtract(a, b)
    }
  }
  fail_pair(said("\{} and \{} cannot be subtracted"), a, b)
}

fn op_mul(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    x = untag(a)
    y = untag(b)
    # Two numbers with at most 61 bits together: the product fits.
    if bits_of(x) + bits_of(y) < 62 {
      return small(x * y)
    }
    if x == 0 or y == 0 {
      return 1
    }
    p = x * y
    if p / y == x and p >= MIN_SMALL and p <= MAX_SMALL {
      return small(p)
    }
    return big.mul(a, b)
  }
  if is_packed(a) and is_packed(b) {
    return pack(bits(unpacked(a) * unpacked(b)))
  }
  if is_number(a) and is_number(b) {
    if is_whole(a) and is_whole(b) {
      return big.mul(a, b)
    }
    return numbers.mul(a, b)
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.multiply(a, b)
    }
  }
  if AMOUNTS == 1 {
    if is_amount(a) or is_amount(b) {
      if is_number(b) and load32(a + 4) == 0 {
        return rt_like(a, op_mul(load(a + 8), b))
      }
      return amounts.multiply(a, b)
    }
  }
  if is_text(a) and is_number(b) {
    return text_repeat(a, want_times(b))
  }
  if is_text(b) and is_number(a) {
    return text_repeat(b, want_times(a))
  }
  a = as_list(a)
  if is_list(a) and is_number(b) {
    k = want_times(b)
    n = llen(a)
    if n > 0 and k > MAX_REPEAT / n {
      fail(said("limit"), said("the list would be too long"), 0)
    }
    r = list_new(n * k)
    mem_repeat(load(r + 16), load(a + 16), 8 * n, k)
    store32(r + 4, n * k)
    return r
  }
  fail_pair(said("\{} and \{} cannot be multiplied"), a, b)
}

# How many bits a number has, without its sign.
fn bits_of(x) {
  return 64 - leading_zeros(bit_xor(x, shift_right(x, 63)))
}

# How many times to repeat a text or a list.
fn want_times(v) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 0 or n < 0 {
    t = said("the repeat count must be a whole number ≥ 0 (not \{})")
    fail(said("type"), say1(t, repr(v)), 0)
  }
  return untag(n)
}

fn op_div(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    x = untag(a)
    y = untag(b)
    if y != 0 and x mod y == 0 {
      return number(x / y)
    }
    return numbers.div(a, b)
  }
  if is_packed(a) and is_packed(b) {
    return pack(bits(unpacked(a) / unpacked(b)))
  }
  if is_number(a) and is_number(b) {
    return numbers.div(a, b)
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.divide(a, b)
    }
  }
  if AMOUNTS == 1 {
    if same_unit(a, b) {
      return op_div(load(a + 8), load(b + 8))
    }
    if is_amount(a) or is_amount(b) {
      return amounts.divide(a, b)
    }
  }
  fail_pair(said("\{} and \{} cannot be divided"), a, b)
}

# The remainder has the sign of the number divided by.
fn op_mod(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    x = untag(a)
    y = untag(b)
    if y == 0 {
      fail(said("math"), said("division by zero"), 0)
    }
    r = x mod y
    if r != 0 and (r < 0) != (y < 0) {
      r += y
    }
    return small(r)
  }
  if is_number(a) and is_number(b) {
    if not (is_whole(a) and is_whole(b)) {
      return numbers.rest_of(a, b)
    }
    if b == 1 {
      fail(said("math"), said("division by zero"), 0)
    }
    big.divide(a, b)
    r = big.REM
    if r != 1 and sign_of(r) != sign_of(b) {
      r = op_add(r, b)
    }
    return r
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.rest_of(a, b)
    }
  }
  if AMOUNTS == 1 {
    if is_amount(a) or is_amount(b) {
      return amounts.rest_of(a, b)
    }
  }
  fail_pair(said("\{} and \{} cannot be used with mod"), a, b)
}

fn sign_of(v) {
  if bit_and(v, 1) == 1 {
    if v < 1 {
      return -1
    }
    if v > 1 {
      return 1
    }
    return 0
  }
  return big.sign(v)
}

fn op_pow(a, b) {
  if not (is_number(a) and is_number(b)) {
    if MATRICES == 1 {
      if matrix.one_of(a, b) {
        return matrix.power(a, b, 0)
      }
    }
    if AMOUNTS == 1 {
      if is_amount(a) or is_amount(b) {
        return amounts.to_power(a, b)
      }
    }
    fail_pair(said("\{} and \{} cannot be raised to a power"), a, b)
  }
  return numbers.power(a, b)
}

fn op_neg(a) {
  if bit_and(a, 1) == 1 {
    return number(0 - untag(a))
  }
  if is_packed(a) {
    # The sign.
    return bit_xor(a, 4)
  }
  if is_obj(a, T_BIG) {
    return big.negate(a)
  }
  if is_number(a) {
    return numbers.negate(a)
  }
  if MATRICES == 1 {
    if matrix.is_matrix(a) {
      return matrix.negate(a, 0)
    }
  }
  if AMOUNTS == 1 {
    if is_amount(a) {
      return rt_like(a, op_neg(load(a + 8)))
    }
  }
  fail(said("type"), say1(said("cannot negate a \{}"), kind_name(a)), no_number(a))
}

# ---------------------------------------------------------------- dates

# Only programs that use dates have any: see dates.os. A date is +8 the
# number of its day (see calendar.os).

fn is_date(v) {
  return is_obj(v, T_DATE)
}

fn rt_is_date(v) {
  if DATES == 1 {
    return truth(is_date(v))
  }
  return FALSE
}

fn rt_date(day) {
  v = alloc_plain(16)
  store32(v, T_DATE)
  store(v + 8, day)
  return v
}

fn rt_day_of(v) {
  return load(v + 8)
}

# The date that somebody typed, or nil. A program without dates never asks.
fn rt_read_date(t) {
  if DATES == 1 {
    v = calendar.rt_in_text(t, FALSE)
    if v != FALSE {
      return v
    }
  }
  return NIL
}

# A hint about the text v next to a date, or 0.
fn no_date(v, other) {
  if is_date(other) {
    return rt_no_text(v)
  }
  return 0
}

fn starts_with_digit(t) {
  return tlen(t) > 0 and is_digit(calendar.char_at(t, 0))
}

# The hint for a text that shows a date or a time of day where something else
# is needed, or 0.
fn rt_no_text(v) {
  if is_text(v) {
    if AMOUNTS == 1 {
      return shown_by_text(v)
    }
    if looks_like_date(v) {
      return makes_date(v)
    }
  }
  return 0
}

fn makes_date(v) {
  shown = repr(v)
  return say2(said("\{} is text; \{} makes a date of it"), shown, say2("\{}(\{})", named("date"), shown))
}

# 2026-12-29 or 2026/12/29, as far as a program can tell that has no calendar.
fn looks_like_date(t) {
  if tlen(t) != 10 {
    return false
  }
  for i in 0..9 {
    c = tchar(t, i)
    if i == 4 or i == 7 {
      if c != 45 and c != 47 {
        return false
      }
    } else if not is_digit(c) {
      return false
    }
  }
  return true
}

fn shown_by_text(v) {
  if not starts_with_digit(v) {
    return 0
  }
  shown = repr(v)
  if shows_time(v) {
    return say2(said("\{} is text; \{} makes a time of day of it"), shown, say2("\{}(\{})", named("time"), shown))
  }
  found = calendar.rt_in_text(v, TRUE)
  if found != NIL and found != FALSE {
    return makes_date(v)
  }
  return 0
}

# Whether a text that starts with a digit is one such as 9:00 or 17:45.
fn shows_time(t) {
  i = 1
  if tlen(t) > 4 {
    if is_digit(calendar.char_at(t, 1)) {
      i = 2
    }
  }
  if tlen(t) != i + 3 {
    return 0
  }
  return calendar.char_at(t, i) == 58 and is_digit(calendar.char_at(t, i + 1)) and is_digit(calendar.char_at(t, i + 2))
}

# For argument i of a function that wants a date.
fn rt_want_date(i, name, v) {
  hint = 0
  if DATES == 1 {
    hint = no_date(v, rt_date(1))
  }
  t = said("argument \{} of \{} must be \{} (got \{})")
  fail(said("type"), say4(t, show(i), name, said("a date"), kind_name(v)), hint)
}

fn rt_kind_name(v) {
  return kind_name(v)
}

# How to get at what is in a date, for a function that wants a text.
fn parts_of_date() {
  return say1(said("\{}(…) gives the text of a date, and its parts are .year, .month, .day, .weekday and .year_month"), named("str"))
}

# ---------------------------------------------------------------- amounts

# Only programs that use units have any: see amounts.os, which works with
# the units themselves.

fn is_amount(v) {
  return is_obj(v, T_AMOUNT)
}

fn rt_is_amount(v) {
  if AMOUNTS == 1 {
    return truth(is_amount(v))
  }
  return FALSE
}

# x of this unit.
fn rt_amount(x, unit) {
  v = alloc(24)
  store32(v, T_AMOUNT)
  store32(v + 4, is_part(unit))
  store(v + 8, x)
  store(v + 16, unit)
  return v
}

fn is_part(unit) {
  if map_get(unit, "part") == TRUE {
    return 1
  }
  return 0
}

# The number x in the unit of v, or x itself when v is a plain number.
fn rt_like(v, x) {
  if not is_amount(v) {
    return x
  }
  r = alloc(24)
  store(r, load(v))
  store(r + 8, x)
  store(r + 16, load(v + 16))
  return r
}

# The unit of an amount, and nil for anything else.
fn rt_unit_of(v) {
  if is_amount(v) {
    return load(v + 16)
  }
  return NIL
}

# The number of an amount, or the number that v is; nil for anything else.
fn rt_number_of(v) {
  if is_amount(v) {
    return load(v + 8)
  }
  if is_number(v) {
    return v
  }
  return NIL
}

fn same_unit(a, b) {
  return is_amount(a) and is_amount(b) and load(a + 16) == load(b + 16)
}

fn b_value(v) {
  x = rt_number_of(v)
  if x == NIL {
    fail_arg(1, named("value"), said("a number"), v)
  }
  return x
}

fn b_unit(v) {
  if is_amount(v) {
    return map_get(load(v + 16), "shown")
  }
  if not is_number(v) {
    fail_arg(1, named("unit"), said("a number"), v)
  }
  return ""
}

# Whether both are numbers and at least one of them has a unit.
fn with_units(a, b) {
  return (is_amount(a) or is_amount(b)) and rt_number_of(a) != NIL and rt_number_of(b) != NIL
}

# For two such numbers: -1, 0 or 1 as an Osumium value, or nil when they cannot be
# compared.
fn order_of(a, b) {
  if same_unit(a, b) {
    return small(order(load(a + 8), load(b + 8)))
  }
  return amounts.compared(a, b)
}

# Before a == b: a unit that is missing or wrong is a mistake there too.
fn want_comparable(a, b) {
  if with_units(a, b) and order_of(a, b) == NIL {
    amounts.fail_compare(a, b)
  }
}

# Gives the amounts that are written in the program their units.
fn rt_name_units() {
  n = llen(WRITTEN)
  i = 0
  while i < n {
    v = lget(WRITTEN, i)
    unit = amounts.unit_for(lget(WRITTEN, i + 1))
    store32(v + 4, is_part(unit))
    store(v + 16, unit)
    i += 2
  }
  return NIL
}

# For amounts.os: whether a unit is written without a space before it.
fn rt_is_tight(name) {
  c = tchar(name, 0)
  return truth(c == 37 or c == 176 or c == 8240 or c == 8451 or c == 8457
    or c >= 12352 and c <= 12543 or c >= 13312 and c <= 40959
    or c >= 44032 and c <= 55215 or c >= 63744 and c <= 64255)
}

# Whether a word can be the name of a unit: letters, digits after the first
# one, and signs such as those of money and of degrees.
fn rt_is_unit_name(t) {
  n = tlen(t)
  if n == 0 {
    return FALSE
  }
  for i in 0..<n {
    c = tchar(t, i)
    if not (is_letter(c) or is_unit_sign(c) or i > 0 and (is_digit(c) or c == 95)) {
      return FALSE
    }
  }
  return TRUE
}

# % $ ° ¥ £ €  ₩ ₹ ℃ ℉ and the small digits of m².
fn is_unit_sign(c) {
  return (c == 37 or c == 36 or c == 176 or c == 165 or c == 163 or c == 8364
    or c == 8361 or c == 8377 or c == 8451 or c == 8457 or c == 178 or c == 179
    or c == 185 or c >= 8304 and c <= 8313)
}

# Temperatures of several scales as those of the first one, for avg.
fn rt_on_one_scale(xs) {
  if AMOUNTS == 1 {
    return amounts.on_one_scale(xs)
  }
  return xs
}

fn rt_letters_between(a, b) {
  return small(letters_between(a, b))
}

# A text with the usual signs, letters and digits in place of full-width ones.
fn rt_usual(t) {
  n = tlen(t)
  r = text_new(n)
  for i in 0..<n {
    c = tchar(t, i)
    if c == 160 or c == 12288 {
      c = 32
    } else if c == 215 {
      c = 42
    } else if c == 247 {
      c = 47
    } else if c == 65509 {
      c = 165
    } else {
      c = usual_char(c)
    }
    tset(r, i, c)
  }
  return r
}

# A text with the usual letters, digits, signs and spaces in place of
# full-width ones. Unlike rt_usual it keeps 、 and ×, which only a number means
# as a comma and a sign.
fn rt_half(t) {
  n = tlen(t)
  r = text_new(n)
  for i in 0..<n {
    c = tchar(t, i)
    if c == 160 or c == 12288 {
      c = 32
    } else if c == 65509 {
      c = 165
    } else if c != 12289 {
      c = usual_char(c)
    }
    tset(r, i, c)
  }
  return r
}

# ---------------------------------------------------------------- comparing

# Whether two objects have the same class and the same values.
fn same_object(a, b) {
  if load(a + 8) != load(b + 8) {
    return false
  }
  n = load32(a + 4)
  for i in 0..<n {
    if not equal(load(a + 16 + 8 * i), load(b + 16 + 8 * i)) {
      return false
    }
  }
  return true
}

fn equal(a, b) {
  if a == b {
    return true
  }
  if bit_and(bit_and(a, b), 1) == 1 {
    return false
  }
  if AMOUNTS == 1 {
    if is_amount(a) or is_amount(b) {
      return with_units(a, b) and order_of(a, b) == small(0)
    }
  }
  if bit_and(bit_or(a, b), 3) != 0 {
    # At least one is no address.
    return is_number(a) and is_number(b) and numbers.compare(a, b) == 0
  }
  t = load32(a)
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      return matrix.equal(a, b)
    }
  }
  if CLASSES == 1 {
    if t == T_OBJECT {
      return is_obj(b, T_OBJECT) and same_object(a, b)
    }
  }
  if t != load32(b) {
    # A range is the same as the list of its numbers.
    if t == T_RANGE and is_list(b) {
      return equal(range_list(a), b)
    }
    if t == T_LIST and is_obj(b, T_RANGE) {
      return equal(a, range_list(b))
    }
    return is_number(a) and is_number(b) and numbers.compare(a, b) == 0
  }
  if t == T_TEXT {
    return text_eq(a, b)
  }
  if t == T_LIST {
    n = llen(a)
    if n != llen(b) {
      return false
    }
    for i in 0..<n {
      if not equal(lget(a, i), lget(b, i)) {
        return false
      }
    }
    return true
  }
  if t == T_MAP {
    n = mcount(a)
    if n != mcount(b) {
      return false
    }
    for i in 0..<n {
      v = map_get(b, mkey(a, i))
      if v == MISSING or not equal(mvalue(a, i), v) {
        return false
      }
    }
    return true
  }
  if t == T_RANGE {
    return load(a) == load(b) and load(a + 8) == load(b + 8) and load(a + 16) == load(b + 16)
  }
  if DATES == 1 {
    if t == T_DATE {
      return load(a + 8) == load(b + 8)
    }
  }
  return is_number_kind(t) and numbers.compare(a, b) == 0
}

# -1, 0 or 1: numbers with numbers, text with text, lists with lists.
fn order(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    if a < b {
      return -1
    }
    if a > b {
      return 1
    }
    return 0
  }
  if is_number(a) and is_number(b) {
    return numbers.compare(a, b)
  }
  if is_text(a) and is_text(b) {
    return text_cmp(a, b)
  }
  if (a == TRUE or a == FALSE) and (b == TRUE or b == FALSE) {
    # false is before true.
    return shift_right(a - b, 1)
  }
  if DATES == 1 {
    if is_date(a) and is_date(b) {
      return order(load(a + 8), load(b + 8))
    }
  }
  if MATRICES == 1 {
    if matrix.one_of(a, b) {
      fail_order(a, b)
    }
  }
  if AMOUNTS == 1 {
    if with_units(a, b) {
      c = order_of(a, b)
      if c == NIL {
        amounts.fail_compare(a, b)
      }
      return untag(c)
    }
  }
  a = as_list(a)
  b = as_list(b)
  if is_list(a) and is_list(b) {
    na = llen(a)
    nb = llen(b)
    i = 0
    while i < na and i < nb {
      c = order(lget(a, i), lget(b, i))
      if c != 0 {
        return c
      }
      i += 1
    }
    if na == nb {
      return 0
    }
    if na < nb {
      return -1
    }
    return 1
  }
  fail_order(a, b)
}

# Whether v lies between two ends, for a pattern of match: nil stands for an
# end that is open. A value of another kind than the ends does not, but a unit
# that is missing or wrong is a mistake.
fn op_between(v, low, high, inclusive) {
  fits = true
  if low != NIL {
    fits = can_order(v, low, true) and order(v, low) >= 0
  }
  if high != NIL {
    if can_order(v, high, true) {
      c = order(v, high)
      fits = fits and (c < 0 or c == 0 and inclusive == TRUE)
    } else {
      fits = false
    }
  }
  return truth(fits)
}

# Whether a and b can be ordered. `alone`: a unit that does not fit is left
# for `order` to complain about; inside lists it only means no.
fn can_order(a, b, alone) {
  if is_number(a) and is_number(b) or is_text(a) and is_text(b) {
    return true
  }
  if (a == TRUE or a == FALSE) and (b == TRUE or b == FALSE) {
    return true
  }
  if DATES == 1 {
    if is_date(a) and is_date(b) {
      return true
    }
  }
  if AMOUNTS == 1 {
    if with_units(a, b) {
      return alone or order_of(a, b) != NIL
    }
  }
  a = as_list(a)
  b = as_list(b)
  if not is_list(a) or not is_list(b) {
    return false
  }
  i = 0
  while i < llen(a) and i < llen(b) {
    if not can_order(lget(a, i), lget(b, i), false) {
      return false
    }
    if order(lget(a, i), lget(b, i)) != 0 {
      return true
    }
    i += 1
  }
  return true
}

# Whether v fits a pattern that has to be worked out: a class wants one of its
# objects, a function says yes or no itself, and anything else has to be equal.
fn op_fits(v, pattern) {
  if is_obj(pattern, T_FUNC) {
    if CLASSES == 1 {
      k = class_of(pattern)
      if k != 0 {
        return truth(is_made_from(v, k))
      }
    }
    return truth(op_truth(call1(pattern, v)))
  }
  return op_eq(v, pattern)
}

fn fail_order(a, b) {
  fail_pair(said("cannot order a \{} and a \{}"), a, b)
}

fn op_lt(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return truth(a < b)
  }
  if is_packed(a) and is_packed(b) {
    return truth(unpacked(a) < unpacked(b))
  }
  return truth(order(a, b) < 0)
}

fn op_le(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return truth(a <= b)
  }
  if is_packed(a) and is_packed(b) {
    return truth(unpacked(a) <= unpacked(b))
  }
  return truth(order(a, b) <= 0)
}

fn op_gt(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return truth(a > b)
  }
  if is_packed(a) and is_packed(b) {
    return truth(unpacked(a) > unpacked(b))
  }
  return truth(order(a, b) > 0)
}

fn op_ge(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return truth(a >= b)
  }
  if is_packed(a) and is_packed(b) {
    return truth(unpacked(a) >= unpacked(b))
  }
  return truth(order(a, b) >= 0)
}

fn op_eq(a, b) {
  if AMOUNTS == 1 {
    want_comparable(a, b)
  }
  if equal(a, b) {
    return TRUE
  }
  want_one_kind(a, b)
  return FALSE
}

fn op_ne(a, b) {
  return truth(op_eq(a, b) == FALSE)
}

# "5" == 5 is false, but whoever sees both of them as 5 takes them for equal.
fn want_one_kind(a, b) {
  if is_text(a) {
    if is_number(b) or is_amount(b) {
      want_other_text(a, b)
    }
  } else if is_text(b) {
    if is_number(a) or is_amount(a) {
      want_other_text(b, a)
    }
  }
  if DATES == 1 {
    if is_date(a) {
      want_no_date(b, a)
    } else if is_date(b) {
      want_no_date(a, b)
    }
  }
}

fn want_no_date(t, d) {
  hint = no_date(t, d)
  if hint != 0 {
    fail(said("type"), say2(said("\{} is a text and \{} a date, and these are never equal"), repr(t), show(d)), hint)
  }
}

fn want_other_text(t, n) {
  v = numbers.rt_in_text(t)
  if v != NIL {
    if equal(v, n) {
      fail(said("type"), say2(said("\{} is a text and \{} a number, and these are never equal"), repr(t), b_str(n)),
        no_number(t))
    }
  }
}

fn op_in(x, c) {
  if is_list(c) {
    n = llen(c)
    for i in 0..<n {
      if equal(x, lget(c, i)) {
        return TRUE
      }
    }
    return FALSE
  }
  if is_text(c) {
    if not is_text(x) {
      fail_kind(said("can only look for a string inside a string (not a \{})"), x)
    }
    return truth(text_find(c, x, 0) >= 0)
  }
  if is_map(c) {
    if is_number(x) {
      # As in m[2], a number stands for its text.
      x = show(x)
    }
    if not is_text(x) {
      return FALSE
    }
    return truth(map_get(c, x) != MISSING)
  }
  if is_obj(c, T_RANGE) {
    if DATES == 1 {
      if load32(c + 4) == 1 {
        if is_date(x) {
          return truth(load(x + 8) >= load(c + 8) and load(x + 8) <= load(c + 16))
        }
        want_one_kind(x, range_at(c, 0))
        return FALSE
      }
    }
    if AMOUNTS == 1 {
      if is_amount(x) {
        # 5 km in 1..10 is the same mistake as 5 km < 10.
        end = load(c + 16)
        if end == small(0) {
          end = load(c + 8)
        }
        x = amounts.in_range(x, end)
      }
    }
    x = numbers.as_whole(x)
    if bit_and(x, 1) == 0 {
      return FALSE
    }
    return truth(x >= load(c + 8) and x <= load(c + 16))
  }
  if MATRICES == 1 {
    if matrix.is_matrix(c) {
      return truth(matrix.contains(c, x))
    }
  }
  t = said("cannot look inside a \{} ('\{}' works with lists, maps and strings)")
  fail(said("type"), say2(t, kind_name(c), word("in")), 0)
}

# ---------------------------------------------------------------- conditions and loops

# A condition as a plain 1 or 0. nil counts as false.
fn op_truth(v) {
  if v == TRUE {
    return 1
  }
  if v == FALSE or v == NIL {
    return 0
  }
  fail_truth(v)
}

fn fail_truth(v) {
  t = said("use a comparison (e.g. x != 0, \{}(xs) > 0, name != \"\")")
  hint = say1(t, named("len"))
  fail_value(said("a condition must be true or false, but got \{} (\{})"), v, hint)
}

fn op_bool(v) {
  if v == TRUE or v == FALSE {
    return v
  }
  if v == NIL {
    return FALSE
  }
  fail_truth(v)
}

fn op_not(v) {
  if v == TRUE {
    return FALSE
  }
  if v == FALSE or v == NIL {
    return TRUE
  }

  fail_truth(v)
}

# How many times repeat goes round, as a plain number.
fn op_count(v) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 0 or n < 0 {
    hint = 0
    if v == TRUE or v == FALSE {
      example = word("while condition \{ … \}")
      hint = say1(said("to repeat while a condition holds, write \{}"), example)
    }
    t = said("the repeat count must be a whole number ≥ 0 (got \{})")
    fail(said("type"), say1(t, repr(v)), hint)
  }
  return untag(n)
}

fn op_int(v) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 1 {
    return n
  }
  if is_whole(n) {
    fail(said("limit"), said("the range is too large"), 0)
  }
  t = said("range ends must be whole numbers (not \{})")
  fail(said("type"), say1(t, repr(v)), 0)
}

# What a for loop goes through, as a new list.
fn op_iter(v) {
  if is_list(v) {
    return list_part(v, 0, llen(v))
  }
  if is_text(v) {
    return b_chars(v)
  }
  if is_map(v) {
    return b_keys(v)
  }
  if is_obj(v, T_RANGE) {
    return range_list(v)
  }
  if MATRICES == 1 {
    if matrix.is_matrix(v) {
      return matrix.items(v)
    }
  }
  if is_number(v) {
    t = say1(said("cannot loop over the number \{}"), repr(v))
    fail(said("type"), t, say1(said("write a range such as 1..\{}"), repr(v)))
  }
  fail_kind(said("cannot loop over a \{} (use a list, range, map or string)"), v)
}

# for a, b in v: a key and its value, again and again, for a map; a position
# and its item otherwise.
fn op_iter_pairs(v) {
  if is_map(v) {
    n = mcount(v)
    l = list_new(2 * n)
    mem_copy(load(l + 16), load(v + 16), 16 * n)
    store32(l + 4, 2 * n)
    return l
  }
  items = v
  if not is_list(v) {
    items = op_iter(v)
  }
  n = llen(items)
  l = list_new(2 * n)
  from = load(items + 16)
  to_place = load(l + 16)
  for i in 0..<n {
    store(to_place + 16 * i, small(i + 1))
    store(to_place + 16 * i + 8, load(from + 8 * i))
  }
  store32(l + 4, 2 * n)
  return l
}

# ---------------------------------------------------------------- parts of values

# Position i (an Osumium value, from 1, or from -1 at the end) among n, from 0;
# below 0 when there is no such position.
fn place_of(i, n) {
  if bit_and(i, 1) == 0 {
    i = numbers.as_whole(i)
    if bit_and(i, 1) == 0 {
      return -1
    }
  }
  k = untag(i)
  if k > 0 and k <= n {
    return k - 1
  }
  if k < 0 {
    return n + k
  }
  return -1
}

fn position(i, n) {
  k = place_of(i, n)
  if k < 0 {
    fail_position(i, n)
  }
  return k
}

fn fail_position(i, n) {
  k = numbers.as_whole(i)
  if not is_whole(k) {
    t = said("positions must be whole numbers (not \{})")
    fail(said("type"), say1(t, repr(i)), 0)
  }
  if k == 1 {
    hint = said("the first item is [1] and the last is [-1]")
    fail(said("index"), said("positions start at 1 (there is no [0])"), hint)
  }
  if n == 0 {
    t = said("it is empty, so there is no position \{}")
    fail(said("index"), say1(t, repr(k)), 0)
  }
  t = said("position \{} is out of range (there are \{} items)")
  if is_one(n) {
    t = said("position \{} is out of range (there is \{} item)")
  }
  fail(said("index"), say2(t, repr(k), int_text(n)), 0)
}

# Where a range takes a part of n things: the start (from 0), and in
# SLICE_N how many.
fn slice(r, n) {
  a = untag(load(r + 8))
  b = untag(load(r + 16))
  if a < 0 {
    a = n + a + 1
  }
  if b < 0 {
    b = n + b + 1
  }
  if a < 1 {
    a = 1
  }
  if b > n {
    b = n
  }
  if a > b {
    SLICE_N = 0
    return 0
  }
  SLICE_N = b - a + 1
  return a - 1
}

# The same where the item is a list or map that is changed: no column.
fn op_index_own(c, i) {
  if is_text(i) {
    if is_list(c) {
      no_column_to_set(c, i)
      position(i, llen(c))
    }
  }
  return op_index(c, i)
}

# rows["total"] = … for a list of maps.
fn no_column_to_set(rows, key) {
  if llen(rows) > 0 {
    if is_map(lget(rows, 0)) {
      if numbers.rt_in_text(key) == NIL {
        fail_set_field(rows, key)
      }
    }
  }
}

fn op_index(c, i) {
  if is_list(c) {
    if is_obj(i, T_RANGE) {
      start = slice(i, llen(c))
      return list_part(c, start, SLICE_N)
    }
    if is_text(i) {
      v = column_at(c, i)
      if v != MISSING {
        return v
      }
    }
    return lget(c, position(i, llen(c)))
  }
  if is_text(c) {
    if is_obj(i, T_RANGE) {
      start = slice(i, tlen(c))
      return text_part(c, start, SLICE_N)
    }
    return char_text(tchar(c, position(i, tlen(c))))
  }
  if is_map(c) {
    k = map_key(i)
    v = map_get(c, k)
    if v == MISSING {
      fail_key(c, k)
    }
    return v
  }
  if is_obj(c, T_RANGE) {
    if is_obj(i, T_RANGE) {
      start = slice(i, range_len(c))
      if SLICE_N == 0 {
        return list_new(0)
      }
      return op_range(range_at(c, start), range_at(c, start + SLICE_N - 1))
    }
    return range_at(c, position(i, range_len(c)))
  }
  if MATRICES == 1 {
    if matrix.is_matrix(c) {
      return matrix.index(c, i)
    }
  }
  if DATES == 1 {
    if is_date(c) {
      fail(said("type"), say1(said("cannot index a \{} with [ ]"), kind_name(c)), parts_of_date())
    }
  }
  fail_kind(said("cannot index a \{} with [ ]"), c)
}

fn op_set_index(c, i, v) {
  if is_list(c) {
    if is_text(i) {
      no_column_to_set(c, i)
    }
    lset(c, position(i, llen(c)), v)
    return NIL
  }
  if is_map(c) {
    map_set(c, map_key(i), v)
    return NIL
  }
  if is_text(c) {
    t = said("make a new string with \{}(s, \"old\", \"new\")")
    hint = say1(t, named("replace"))
    fail(said("type"), said("strings cannot be changed in place"), hint)
  }
  if MATRICES == 1 {
    if matrix.is_matrix(c) {
      matrix.set_index(c, i, v)
      return NIL
    }
  }
  fail_kind(said("cannot assign into a \{} with [ ]"), c)
}

fn op_field(o, name) {
  if is_map(o) {
    p = value_place(o, name)
    if p != 0 {
      return load(p)
    }
  }
  if DATES == 1 {
    if is_date(o) {
      v = dates.part(o, name)
      if v != NIL {
        return v
      }
    }
  }
  if is_list(o) {
    v = column_of(o, name)
    if v != MISSING {
      return v
    }
  }
  return no_part(o, name)
}

# The field, or MISSING.
fn op_field_try(o, name) {
  if is_map(o) {
    p = value_place(o, name)
    if p != 0 {
      return load(p)
    }
  }
  if DATES == 1 {
    if is_date(o) {
      v = dates.part(o, name)
      if v != NIL {
        return v
      }
    }
  }
  return MISSING
}

# The field where it is a list or map that is changed: no column.
fn op_field_own(o, name) {
  if is_list(o) {
    fail_set_field(o, name)
  }
  return op_field(o, name)
}

# x.name without parentheses: the field, or MISSING. A list of maps has a
# column of every key: rows.price.
fn op_part(o, name) {
  if is_list(o) {
    return column_of(o, name)
  }
  return op_field_try(o, name)
}

# What rows.name is: the values that all the maps in a list have there. It is
# MISSING when the first one has no such value.
fn column_of(rows, name) {
  if llen(rows) == 0 {
    return MISSING
  }
  v = op_field_try(lget(rows, 0), name)
  if v == MISSING {
    return MISSING
  }
  r = list_new(llen(rows))
  lpush(r, v)
  for i in 1..<llen(rows) {
    v = op_field_try(lget(rows, i), name)
    if v == MISSING {
      rt_no_field(lget(rows, i), name)
    }
    lpush(r, v)
  }
  return r
}

# The same for objects too, whose member called name has this number. A method
# of the program may run here, which is why there are two of them: a module has
# to store what it needs before that (see ../compiler/frames.os).
fn column_of_members(rows, name, number) {
  if llen(rows) == 0 {
    return MISSING
  }
  v = op_member_try(lget(rows, 0), name, number)
  if v == MISSING {
    return MISSING
  }
  r = list_new(llen(rows))
  lpush(r, v)
  i = 1
  while i < llen(rows) {
    v = op_member_try(lget(rows, i), name, number)
    if v == MISSING {
      rt_no_field(lget(rows, i), name)
    }
    lpush(r, v)
    i += 1
  }
  return r
}

# rows["price"] is rows.price, for a list of maps. A text with a number in it
# is no key here but a position that was typed: xs[input("Which? ")].
fn column_at(rows, key) {
  if numbers.rt_in_text(key) != NIL {
    return MISSING
  }
  if llen(rows) == 0 {
    return list_new(0)
  }
  if not is_map(lget(rows, 0)) {
    return MISSING
  }
  v = column_of(rows, key)
  if v == MISSING {
    fail_key(lget(rows, 0), key)
  }
  return v
}

# What x.name is when x has no part of that name and no function is meant: an
# empty list has an empty column.
fn no_part(o, name) {
  if is_list(o) {
    if llen(o) == 0 {
      return list_new(0)
    }
  }
  rt_no_field(o, name)
}

# The function in o's field called name, for o.name(…) when no function of
# that name could be meant.
fn op_method(o, name) {
  return op_method_there(op_field_try(o, name), o, name)
}

# v is the field of o called name, or MISSING: then it is what the function f
# makes of o. f is what the name means here, or MISSING.
fn op_field_or(v, o, name, f) {
  if v != MISSING {
    return v
  }
  if is_obj(f, T_FUNC) {
    return call1(f, o)
  }
  return no_part(o, name)
}

# The same where the value of o.name is changed: no column.
fn op_field_own_or(v, o, name, f) {
  if v == MISSING {
    if is_list(o) {
      if not is_obj(f, T_FUNC) {
        fail_set_field(o, name)
      }
    }
  }
  return op_field_or(v, o, name, f)
}

# For m.name += 1: the address of the field's value. Only maps have one.
fn op_field_place(o, name) {
  if not is_map(o) {
    fail_set_field(o, name)
  }
  p = value_place(o, name)
  if p == 0 {
    fail_key(o, name)
  }
  return p
}

# What x.name(…) calls when x has no such field: v, if it is a function.
# What a call means when a variable has the name of a built-in function: the
# variable, or that function where the variable holds none.
fn function_or(v, built_in) {
  if is_obj(v, T_FUNC) {
    return v
  }
  return built_in
}

fn rt_callable(v, name) {
  if not is_obj(v, T_FUNC) {
    rt_no_method(name)
  }
  return v
}

fn fail_name(t, name) {
  fail(said("name"), say1(t, name), 0)
}

fn rt_no_method(name) {
  fail_name(said("there is no function named '\{}'"), name)
}

fn rt_undefined(name) {
  hint = say1(said("give it a value first (e.g. \{} = 0)"), name)
  fail(said("name"), say1(said("'\{}' is not defined"), name), hint)
}

fn rt_constant(name) {
  t = said("'\{}' is a constant (\{}) and cannot be changed")
  hint = say2(said("declare it with \{} \{} = … to allow changes"), word("var"), name)
  fail(said("name"), say2(t, name, word("let")), hint)
}

fn rt_circular(path) {
  fail_name(said("circular import (\{})"), path)
}

fn rt_no_field(o, name) {
  if is_map(o) {
    fail_key(o, name)
  }
  if is_list(o) {
    if llen(o) > 0 {
      if is_map(lget(o, 0)) {
        fail_key(lget(o, 0), name)
      }
    }
  }
  if CLASSES == 1 {
    if is_obj(o, T_OBJECT) {
      fail_member(load(o + 8), said("\{} has no field or method named '\{}'"), name, false)
    }
  }
  t = said("a \{} has no field or function named '\{}'")
  hint = rt_no_text(o)
  if AMOUNTS == 1 {
    if is_amount(o) {
      hint = amounts.as_number(name)
    }
  }
  fail(said("name"), say2(t, kind_name(o), name), hint)
}

fn op_set_field(o, name, v) {
  if is_map(o) {
    p = value_place(o, name)
    if p != 0 {
      store(p, v)
    } else {
      map_set(o, name, v)
    }
    return NIL
  }
  fail_set_field(o, name)
}

fn fail_set_field(o, name) {
  if CLASSES == 1 {
    if is_obj(o, T_OBJECT) {
      fail_member(load(o + 8), said("\{} has no field named '\{}'"), name, true)
    }
  }
  t = said("only maps have fields to set (.\{} on a \{})")
  hint = 0
  if is_list(o) {
    hint = said("this is a column of the list; to change it, change its rows one by one in a loop")
  }
  fail(said("type"), say2(t, name, kind_name(o)), hint)
}

# ---------------------------------------------------------------- objects

# The class that a function value is, or 0.
fn class_of(f) {
  info = load(f + 8)
  if load32(info + 8) != A_CLASS {
    return 0
  }
  return load(info + 48)
}

# An object, which gets the values of its fields from the program.
fn object_new(class_here, size) {
  o = alloc(size)
  store32(o, T_OBJECT)
  store32(o + 4, shift_right(size, 3) - 2)
  store(o + 8, class_here)
  return o
}

# What the class of the object o says about the member with this number.
fn member(o, number) {
  return load32(load(o + 8) + 40 + 4 * number)
}

# The value of o's field called name, or what its method of that name gives
# without arguments, or MISSING. `number` is the one of the name.
fn op_member_try(o, name, number) {
  if not is_obj(o, T_OBJECT) {
    return op_field_try(o, name)
  }
  m = member(o, number)
  if bit_and(m, 1) == 1 {
    return load(o + 16 + bit_and(m, -8))
  }
  if m != 0 {
    return call1(m - 2, o)
  }
  return MISSING
}

# The same for x.name without parentheses: see op_part.
fn op_member_part(o, name, number) {
  if is_list(o) {
    return column_of_members(o, name, number)
  }
  return op_member_try(o, name, number)
}

# The same, when v is what that gave and nothing else can be meant.
fn op_field_there(v, o, name) {
  if v == MISSING {
    return no_part(o, name)
  }
  return v
}

fn op_field_own_there(v, o, name) {
  if v == MISSING {
    if is_list(o) {
      fail_set_field(o, name)
    }
  }
  return op_field_there(v, o, name)
}

fn op_method_there(v, o, name) {
  if v == MISSING {
    if is_obj(o, T_OBJECT) {
      rt_no_field(o, name)
    }
    rt_no_method(name)
  }
  return v
}

# The method of o with this number, or 0. Only with the name of a class,
# Parent.method(o), the program can say whose method it wants.
fn rt_method_of(o, name, number) {
  if is_obj(o, T_OBJECT) {
    m = member(o, number)
    if bit_and(m, 3) == 2 {
      return m - 2
    }
  } else if is_obj(o, T_FUNC) {
    k = class_of(o)
    if k != 0 {
      if bit_and(load32(k + 40 + 4 * number), 3) == 2 {
        fail_method(k, name)
      }
    }
  }
  return 0
}

fn op_set_member(o, name, v, number) {
  if not is_obj(o, T_OBJECT) {
    return op_set_field(o, name, v)
  }
  store(op_member_place(o, name, number), v)
  return NIL
}

# The address of the value of o's field called name, which is given another
# one.
fn op_member_place(o, name, number) {
  if not is_obj(o, T_OBJECT) {
    return op_field_place(o, name)
  }
  m = member(o, number)
  if bit_and(m, 3) == 3 {
    rt_constant(name)
  }
  if bit_and(m, 3) != 1 {
    fail_set_field(o, name)
  }
  return o + 16 + m - 1
}

# Parent.method(o, …) needs an object of that class.
fn rt_want_object(o, wanted, name) {
  if not is_made_from(o, wanted) {
    fail_method(wanted, name)
  }
  return NIL
}

# Whether v is an object of the class `wanted`, or of one made from it.
fn is_made_from(v, wanted) {
  if not is_obj(v, T_OBJECT) {
    return false
  }
  k = load(v + 8)
  while k != 0 and k != wanted {
    k = load(k + 8)
  }
  return k != 0
}

fn fail_method(k, name) {
  t = said("\{}.\{} is a method: call it on an object of the class \{}")
  fail(said("type"), say3(t, load(k), name, load(k)), 0)
}

fn rt_needs_value(shown, name) {
  fail(said("type"), say2(said("\{} needs a value for '\{}'"), shown, name), 0)
}

# A name that is no field (`only_fields`) or no member of the class k.
fn fail_member(k, message, name, only_fields) {
  names = load(k + 24)
  n = llen(names)
  if only_fields {
    n = load32(k + 16)
  }
  near = 0
  for i in 0..<n {
    near = nearer(name, lget(names, i), near)
  }
  if near != 0 {
    near = say1(said("did you mean '\{}'?"), near)
  }
  fail(said("name"), say2(message, load(k), name), near)
}

# Name(field: value, …)
# The fields of an object as a map.
fn object_fields(o) {
  k = load(o + 8)
  m = map_new()
  for i in 0..<load32(k + 16) {
    map_set(m, lget(load(k + 24), i), load(o + 16 + 8 * i))
  }
  return m
}

fn sb_object(b, o, depth) {
  k = load(o + 8)
  sb_text(b, load(k))
  sb_char(b, 40)
  for i in 0..<load32(k + 16) {
    if i > 0 {
      sb_text(b, ", ")
    }
    sb_text(b, lget(load(k + 24), i))
    sb_text(b, ": ")
    sb_repr(b, load(o + 16 + 8 * i), depth + 1)
  }
  sb_char(b, 41)
}

# The fields of an object as a map, for tables, or nil for another value.
fn rt_fields(o) {
  if not is_obj(o, T_OBJECT) {
    return NIL
  }
  k = load(o + 8)
  m = map_new()
  for i in 0..<load32(k + 16) {
    map_set(m, lget(load(k + 24), i), load(o + 16 + 8 * i))
  }
  return m
}

# ---------------------------------------------------------------- function values

# What a function value is (+8 of what is known about it).
let A_BUILT_IN = 1
let A_METHOD = 2
let A_CLASS = 4

fn cell_new(v) {
  c = alloc(16)
  store32(c, T_CELL)
  store32(c + 4, 0)
  store(c + 8, v)
  return c
}

# A cell for a variable that functions keep from a round of a loop. It knows the
# places in those functions where its address is, after its value: a list of
# how many there are, how many there is room for, and the places.
fn cell_kept(v) {
  c = alloc(24)
  store(c, T_CELL)
  store(c + 8, v)
  store(c + 16, 0)
  return c
}

# A function made in a round has the cell at this place.
fn cell_lend(c, place) {
  places = load(c + 16)
  n = 0
  room = 0
  if places != 0 {
    n = load32(places)
    room = load32(places + 4)
  }
  if n == room {
    more = alloc(8 + 8 * (2 * room + 2))
    mem_copy(more + 8, places + 8, 8 * n)
    store32(more + 4, 2 * room + 2)
    store(c + 16, more)
    places = more
  }
  store(places + 8 + 8 * n, place)
  store32(places, n + 1)
  return NIL
}

# The round is over: from now on, the functions made in it share a cell of
# their own, which has the same value.
fn cell_apart(c) {
  places = load(c + 16)
  if places == 0 {
    return NIL
  }
  n = load32(places)
  if n == 0 {
    return NIL
  }
  theirs = cell_kept(load(c + 8))
  store(theirs, load(c))
  for i in 0..<n {
    store(load(places + 8 + 8 * i), theirs)
  }
  store32(places, 0)
  return NIL
}

# A function with room for n cells, which the program then puts in.
fn closure_new(n, info) {
  f = alloc(16 + 8 * n)
  store32(f, T_FUNC)
  store32(f + 4, n)
  store(f + 8, info)
  return f
}

# Whether f can be called with exactly these n arguments one by one.
fn takes_directly(f, n) {
  return is_obj(f, T_FUNC) and load32(load(f + 8)) == n
}

fn table_place(f) {
  SELF = f
  return load32(load(f + 8) + 4)
}

# Calling f with 0 to 5 arguments. The function notes its own lines, so the
# line of the call is put back after it.
fn call0(f) {
  if not takes_directly(f, 0) {
    return call_list(f, list_new(0))
  }
  line = LINE
  r = call_table(table_place(f))
  LINE = line
  return r
}

fn call1(f, a) {
  if not takes_directly(f, 1) {
    l = list_new(1)
    lpush(l, a)
    return call_list(f, l)
  }
  line = LINE
  r = call_table(table_place(f), a)
  LINE = line
  return r
}

# The same for what the runtime calls while it is in the middle of something
# else: a module does not take back memory then (compiler/frames.os).
fn call_quietly(f, a) {
  if COLLECTS == 1 {
    if NATIVE == 0 {
      before = heap.BUSY
      heap.BUSY = before + 1
      r = call1(f, a)
      heap.BUSY = before
      return r
    }
  }
  return call1(f, a)
}

fn call2(f, a, b) {
  if not takes_directly(f, 2) {
    return call_list(f, pair(a, b))
  }
  line = LINE
  r = call_table(table_place(f), a, b)
  LINE = line
  return r
}

fn call3(f, a, b, c) {
  if not takes_directly(f, 3) {
    l = pair(a, b)
    lpush(l, c)
    return call_list(f, l)
  }
  line = LINE
  r = call_table(table_place(f), a, b, c)
  LINE = line
  return r
}

fn call4(f, a, b, c, d) {
  if not takes_directly(f, 4) {
    l = pair(a, b)
    lpush(l, c)
    lpush(l, d)
    return call_list(f, l)
  }
  line = LINE
  r = call_table(table_place(f), a, b, c, d)
  LINE = line
  return r
}

fn call5(f, a, b, c, d, e) {
  if not takes_directly(f, 5) {
    l = pair(a, b)
    lpush(l, c)
    lpush(l, d)
    lpush(l, e)
    return call_list(f, l)
  }
  line = LINE
  r = call_table(table_place(f), a, b, c, d, e)
  LINE = line
  return r
}

# What is known about f; an error if it is not a function.
fn info_of(f) {
  if not is_obj(f, T_FUNC) {
    fail_value(said("\{} (\{}) is not a function and cannot be called"), f, 0)
  }
  return load(f + 8)
}

# Calls f with the arguments in a list.
fn call_list(f, items) {
  info = info_of(f)
  n = llen(items)
  if load32(info + 8) != A_BUILT_IN and (n < load32(info + 12) or n > load32(info + 16)) {
    fail_count(info, n, items)
  }
  return call_full(f, info, items)
}

# The same, once it is known that f can take them.
fn call_full(f, info, items) {
  most = load32(info + 16)
  while llen(items) < most {
    lpush(items, MISSING)
  }
  line = LINE
  t = table_place(f)
  n = load32(info)
  r = NIL
  if n == ALL_AS_LIST {
    r = call_table(t, items)
  } else if n == 0 {
    r = call_table(t)
  } else {
    a = lget(items, 0)
    if n == 1 {
      r = call_table(t, a)
    } else {
      b = lget(items, 1)
      if n == 2 {
        r = call_table(t, a, b)
      } else {
        c = lget(items, 2)
        if n == 3 {
          r = call_table(t, a, b, c)
        } else {
          d = lget(items, 3)
          if n == 4 {
            r = call_table(t, a, b, c, d)
          } else {
            r = call_more(t, n, items)
          }
        }
      }
    }
  }
  LINE = line
  return r
}

fn call_more(t, n, items) {
  a = lget(items, 0)
  b = lget(items, 1)
  c = lget(items, 2)
  d = lget(items, 3)
  e = lget(items, 4)
  if n == 5 {
    return call_table(t, a, b, c, d, e)
  }
  g = lget(items, 5)
  if n == 6 {
    return call_table(t, a, b, c, d, e, g)
  }
  h = lget(items, 6)
  if n == 7 {
    return call_table(t, a, b, c, d, e, g, h)
  }
  return call_table(t, a, b, c, d, e, g, h, lget(items, 7))
}

# f(1, b: 2): items has all the arguments, and names, for each of the last
# ones, its name and the line where it is.
fn call_named(f, items, names) {
  info = info_of(f)
  what = load32(info + 8)
  if what == A_BUILT_IN {
    LINE = lget(names, 1)
    t = said("\{} does not take arguments by name (\{}: …)")
    hint = said("give them in order, without names")
    fail(said("type"), say2(t, load(info + 24), lget(names, 0)), hint)
  }
  most = load32(info + 16)
  k = llen(names) / 2
  plain = llen(items) - k
  if plain > most {
    fail_count(info, plain, items)
  }
  all = list_new(most)
  for i in 0..<most {
    if i < plain {
      lpush(all, lget(items, i))
    } else {
      lpush(all, MISSING)
    }
  }
  params = load(info + 40)
  for i in 0..<k {
    name = lget(names, 2 * i)
    p = 0
    while p < most and not text_eq(lget(params, p), name) {
      p += 1
    }
    if p == most {
      LINE = lget(names, 2 * i + 1)
      if what == A_CLASS {
        fail_member(load(info + 48), said("\{} has no field named '\{}'"), name, true)
      }
      near = 0
      for j in 0..<most {
        if j > 0 or what != A_METHOD {
          near = nearer(name, lget(params, j), near)
        }
      }
      if near != 0 {
        near = say1(said("did you mean '\{}'?"), near)
      }
      t = said("\{} has no parameter named '\{}'")
      fail(said("name"), say2(t, shown_call(info, items), name), near)
    }
    if lget(all, p) != MISSING {
      LINE = lget(names, 2 * i + 1)
      fail(said("type"), say1(said("'\{}' is given twice"), name), 0)
    }
    lset(all, p, lget(items, plain + i))
  }
  needed = load32(info + 12)
  for i in 0..<needed {
    if lget(all, i) == MISSING {
      rt_needs_value(shown_call(info, items), lget(params, i))
    }
  }
  return call_full(f, info, all)
}

# How messages show a function that gets these arguments: for a method, with
# the class of the object.
fn shown_call(info, items) {
  shown = load(info + 32)
  if load32(info + 8) != A_METHOD {
    return shown
  }
  b = sb_new()
  sb_text(b, load(load(lget(items, 0) + 8)))
  sb_char(b, 46)
  sb_text(b, shown)
  return sb_done(b)
}

# "f(a, b = 2) takes 1 to 2 arguments (0 given)"
fn fail_count(info, given, items) {
  shown = shown_call(info, items)
  needed = load32(info + 12)
  most = load32(info + 16)
  if given < needed and needed != load32(info + 20) {
    rt_needs_value(shown, lget(load(info + 40), given))
  }
  needed = load32(info + 20)
  if load32(info + 8) == A_METHOD {
    # Nobody counts the object.
    needed -= 1
    most -= 1
    given -= 1
  }
  given = int_text(given)
  if needed != most {
    t = said("\{} takes \{} to \{} arguments (\{} given)")
    fail(said("type"), say4(t, shown, int_text(needed), int_text(most), given), 0)
  }
  t = said("\{} takes \{} arguments (\{} given)")
  if is_one(most) {
    t = said("\{} takes \{} argument (\{} given)")
  }
  fail(said("type"), say3(t, shown, int_text(most), given), 0)
}

# How map, filter and the like call f: with an item and one thing more (its
# position, or its key), of which f gets as many as it takes. A built-in
# function and a class get the item only.
fn call_back(f, a, b) {
  if takes_directly(f, 1) {
    line = LINE
    r = call_table(table_place(f), a)
    LINE = line
    return r
  }
  info = info_of(f)
  if load32(info + 8) != 0 or load32(info + 16) == 1 {
    return call1(f, a)
  }
  if load32(info + 16) == 0 {
    return call0(f)
  }
  return call2(f, a, b)
}

# The same with the item only.
fn call_back1(f, a) {
  info = info_of(f)
  if load32(info + 8) == 0 and load32(info + 16) == 0 {
    return call0(f)
  }
  return call1(f, a)
}

# The host calls this when the calls are nested too deeply for it.
fn rt_too_deep() {
  if COLLECTS == 1 {
    if NATIVE == 0 {
      heap.alone()
    }
  }
  CATCHING = 0
  e = new_error(said("limit"), said("function calls nested too deeply"),
    said("is there a recursion that never stops? check the stopping condition"), NO_CATCH)
  if TESTING == 1 {
    tests.rt_too_deep(e)
  }
  show_thrown(e)
  host_exit(1)
  unreachable()
}

# ---------------------------------------------------------------- built-in functions

fn b_print(items) {
  n = llen(items)
  if WINDOWS == 1 {
    if windows.is_drawing() == TRUE {
      b = sb_new()
      for i in 0..<n {
        if i > 0 {
          sb_char(b, 32)
        }
        sb_show(b, lget(items, i))
      }
      return windows.print_text(sb_done(b))
    }
  }
  if CLASSES == 1 {
    # The text method of an object may fail, or print something itself. So the
    # line starts when all its parts are there.
    parts = list_new(n)
    for i in 0..<n {
      v = own_words(lget(items, i))
      if not is_text(v) {
        v = repr(v)
      }
      lpush(parts, v)
    }
    items = parts
  }
  for i in 0..<n {
    if i > 0 {
      out_byte(32)
    }
    v = own_words(lget(items, i))
    if is_text(v) {
      out_text(v)
    } else {
      out_text(repr(v))
    }
  }
  out_byte(10)
  if BY_LINE == 1 {
    out_flush()
  }
  return NIL
}

fn b_len(v) {
  if is_text(v) {
    return small(tlen(v))
  }
  if is_list(v) {
    return small(llen(v))
  }
  if is_map(v) {
    return small(mcount(v))
  }
  if is_obj(v, T_RANGE) {
    return small(range_len(v))
  }
  if MATRICES == 1 {
    if matrix.is_matrix(v) {
      return small(matrix.length(v))
    }
  }
  fail_arg(1, named("len"), said("a string, list or map"), v)
}

# Whether v is a matrix or a vector, for prelude.os.
fn rt_is_matrix(v) {
  if MATRICES == 1 {
    return truth(matrix.is_matrix(v))
  }
  return FALSE
}

fn b_str(v) {
  return show(v)
}

fn b_type(v) {
  return type_name(v)
}

# A full-width sign, letter or digit as the usual one; others as they are.
fn usual_char(c) {
  if c < 160 {
    return c
  }
  if c >= 65281 and c <= 65374 {
    return c - 65248
  }
  if c == 8722 or c == 8208 or c == 65123 {
    return 45
  }
  if c == 12289 {
    return 44
  }
  return c
}

fn b_push(l, v) {
  if is_list(l) {
    n = load32(l + 4)
    if n < load32(l + 8) {
      store(load(l + 16) + 8 * n, v)
      store32(l + 4, n + 1)
    } else {
      lpush(l, v)
    }
    return NIL
  }
  want_list(l, 1, named("push"))
}

# push(list, a, b, …)
fn b_push_all(items) {
  n = llen(items)
  if n < 2 {
    rt_bad_count(named("push"), small(2), NIL, items)
  }
  l = want_list(lget(items, 0), 1, named("push"))
  for i in 1..<n {
    lpush(l, lget(items, i))
  }
  return NIL
}

fn b_pop(l) {
  want_list(l, 1, named("pop"))
  n = llen(l)
  if n == 0 {
    fail(said("index"), said("cannot pop from an empty list"), 0)
  }
  return ltake(l, n - 1)
}

fn b_pop_at(l, i) {
  want_list(l, 1, named("pop"))
  if llen(l) == 0 {
    fail(said("index"), said("cannot pop from an empty list"), 0)
  }
  return ltake(l, position(i, llen(l)))
}

fn b_insert(l, i, v) {
  want_list(l, 1, named("insert"))
  n = llen(l)
  k = want_int(i, 2, named("insert"))
  if k >= 1 and k <= n + 1 {
    lput(l, k - 1, v)
    return NIL
  }
  t = said("cannot insert at position \{} (1 to \{})")
  fail(said("index"), say2(t, int_text(k), int_text(n + 1)), 0)
}

fn b_remove(c, k) {
  if is_map(c) {
    if is_number(k) {
      k = show(k)
    }
    v = map_remove(c, want_key(k, named("remove")))
    if v == MISSING {
      return NIL
    }
    return v
  }
  if not is_list(c) {
    fail_arg(1, named("remove"), said("a list or map"), c)
  }
  return ltake(c, position(k, llen(c)))
}

fn b_keys(m) {
  want_map(m, 1, named("keys"))
  n = mcount(m)
  l = list_new(n)
  for i in 0..<n {
    lpush(l, mkey(m, i))
  }
  return l
}

fn b_values(m) {
  want_map(m, 1, named("values"))
  n = mcount(m)
  l = list_new(n)
  for i in 0..<n {
    lpush(l, mvalue(m, i))
  }
  return l
}

# The key that argument 2 of a function stands for, as in m[k].
fn want_key(k, name) {
  if is_number(k) {
    return show(k)
  }
  if DATES == 1 {
    if is_date(k) {
      return show(k)
    }
  }
  return want_text(k, 2, name)
}

fn b_get(c, k) {
  return b_get_or(c, k, NIL)
}

# What is at k in a map, a list or a text; otherwise, when nothing is there.
fn b_get_or(c, k, otherwise) {
  if is_map(c) {
    v = map_get(c, want_key(k, named("get")))
    if v == MISSING {
      return otherwise
    }
    return v
  }
  n = 0
  if is_list(c) {
    n = llen(c)
  } else if is_text(c) {
    n = tlen(c)
  } else if is_obj(c, T_RANGE) {
    n = range_len(c)
  } else {
    fail_arg(1, named("get"), said("a map or list"), c)
  }
  if is_obj(k, T_RANGE) or place_of(k, n) >= 0 {
    return op_index(c, k)
  }
  return otherwise
}

fn b_join(l) {
  return b_join_with(l, "")
}

fn b_join_with(l, sep) {
  l = want_list(as_list(l), 1, named("join"))
  want_text(sep, 2, named("join"))
  b = sb_new()
  n = llen(l)
  for i in 0..<n {
    if i > 0 {
      sb_text(b, sep)
    }
    sb_show(b, lget(l, i))
  }
  return sb_done(b)
}

# Split at spaces.
fn b_split(s) {
  want_text(s, 1, named("split"))
  l = list_new(4)
  n = tlen(s)
  i = 0
  while i < n {
    while i < n and is_space(tchar(s, i)) {
      i += 1
    }
    if i < n {
      start = i
      while i < n and not is_space(tchar(s, i)) {
        i += 1
      }
      lpush(l, text_part(s, start, i - start))
    }
  }
  return l
}

fn b_split_at(s, sep) {
  want_text(s, 1, named("split"))
  want_text(sep, 2, named("split"))
  m = tlen(sep)
  if m == 0 {
    return b_chars(s)
  }
  l = list_new(4)
  n = tlen(s)
  start = 0
  i = 0
  while i + m <= n {
    if text_at(s, i, sep) {
      lpush(l, text_part(s, start, i - start))
      i += m
      start = i
    } else {
      i += 1
    }
  }
  lpush(l, text_part(s, start, n - start))
  return l
}

fn b_chars(s) {
  want_text(s, 1, named("chars"))
  n = tlen(s)
  l = list_new(n)
  for i in 0..<n {
    lpush(l, char_text(tchar(s, i)))
  }
  return l
}

fn b_code_point(s) {
  want_text(s, 1, named("code_point"))
  if tlen(s) != 1 {
    fail_arg(1, named("code_point"), said("a single character"), s)
  }
  return small(tchar(s, 0))
}

fn b_from_code_point(v) {
  n = want_int(v, 1, named("from_code_point"))
  if n < 0 or n > 1114111 or (n >= 55296 and n <= 57343) {
    t = said("\{} is not the number of a character")
    hint = said("characters are numbered from 0 to 1114111 (0x10FFFF), except 55296 to 57343")
    fail(said("math"), say1(t, repr(v)), hint)
  }
  return char_text(n)
}

fn b_contains(c, x) {
  return op_in(x, c)
}

fn b_index_of(c, x) {
  if is_text(c) and is_text(x) {
    k = text_find(c, x, 0)
    if k < 0 {
      return NIL
    }
    return small(k + 1)
  }
  c = want_list(as_list(c), 1, named("index_of"))
  n = llen(c)
  for i in 0..<n {
    if equal(x, lget(c, i)) {
      return small(i + 1)
    }
  }
  return NIL
}

fn b_starts_with(s, p) {
  want_text(s, 1, named("starts_with"))
  want_text(p, 2, named("starts_with"))
  return truth(text_at(s, 0, p))
}

fn b_ends_with(s, p) {
  want_text(s, 1, named("ends_with"))
  want_text(p, 2, named("ends_with"))
  return truth(text_at(s, tlen(s) - tlen(p), p))
}

fn b_upper(s) {
  want_text(s, 1, named("upper"))
  b = sb_new()
  n = tlen(s)
  for i in 0..<n {
    c = tchar(s, i)
    if c == 223 {
      # ß has no capital of its own: SS.
      sb_text(b, "SS")
    } else {
      sb_char(b, upper_of(c))
    }
  }
  return sb_done(b)
}

fn b_lower(s) {
  want_text(s, 1, named("lower"))
  n = tlen(s)
  t = text_new(n)
  for i in 0..<n {
    tset(t, i, lower_of(tchar(s, i)))
  }
  return t
}

fn b_trim(s) {
  want_text(s, 1, named("trim"))
  n = tlen(s)
  a = 0
  while a < n and is_space(tchar(s, a)) {
    a += 1
  }
  b = n
  while b > a and is_space(tchar(s, b - 1)) {
    b -= 1
  }
  return text_part(s, a, b - a)
}

fn b_reverse(v) {
  if is_text(v) {
    n = tlen(v)
    t = text_new(n)
    for i in 0..<n {
      tset(t, i, tchar(v, n - 1 - i))
    }
    return t
  }
  v = want_list(as_list(v), 1, named("reverse"))
  n = llen(v)
  l = list_new(n)
  i = n - 1
  while i >= 0 {
    lpush(l, lget(v, i))
    i -= 1
  }
  return l
}

# An object of its own that has the same values in its fields.
fn rt_copied(v) {
  if CLASSES == 1 {
    if is_obj(v, T_OBJECT) {
      size = (load32(v + 4) + 2) * 8
      o = object_new(load(v + 8), size)
      i = 16
      while i < size {
        store(o + i, load(v + i))
        i += 8
      }
      return o
    }
  }
  return v
}

fn b_bit_and(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return bit_and(a, b)
  }
  a = want_whole(a, 1, named("bit_and"))
  return big.bitwise(big.AND, a, want_whole(b, 2, named("bit_and")))
}

fn b_bit_or(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return bit_or(a, b)
  }
  a = want_whole(a, 1, named("bit_or"))
  return big.bitwise(big.OR, a, want_whole(b, 2, named("bit_or")))
}

fn b_bit_xor(a, b) {
  if bit_and(bit_and(a, b), 1) == 1 {
    return bit_xor(a, b) + 1
  }
  a = want_whole(a, 1, named("bit_xor"))
  return big.bitwise(big.XOR, a, want_whole(b, 2, named("bit_xor")))
}

fn b_bit_not(a) {
  a = want_whole(a, 1, named("bit_not"))
  if bit_and(a, 1) == 1 {
    return small(-1 - untag(a))
  }
  return op_sub(op_neg(a), small(1))
}

# How far to shift: from 0 to MAX_SHIFT.
fn want_shift(a, n, name) {
  if not is_number(a) {
    fail_arg(1, name, said("a whole number"), a)
  }
  k = want_int(n, 2, name)
  if k < 0 {
    fail_arg(2, name, said("a whole number"), n)
  }
  if k > MAX_SHIFT {
    rt_too_large()
  }
  return k
}

fn rt_too_large() {
  fail(said("math"), said("the number became too large"), 0)
}

fn b_shift_left(a, n) {
  k = want_shift(a, n, named("shift_left"))
  if bit_and(a, 1) == 1 and k < 62 {
    x = untag(a)
    r = shift_left(x, k)
    if shift_right(r, k) == x and r >= MIN_SMALL and r <= MAX_SMALL {
      return small(r)
    }
  }
  return big.shift_up(a, k)
}

fn b_shift_right(a, n) {
  k = want_shift(a, n, named("shift_right"))
  if bit_and(a, 1) == 1 {
    if k > 62 {
      k = 62
    }
    return small(shift_right(untag(a), k))
  }
  return big.shift_down(a, k)
}

fn b_args() {
  n = host_arg_count()
  l = list_new(n)
  for i in 0..<n {
    size = host_arg_size(i)
    buf = alloc_plain(size + 1)
    host_arg_copy(i, buf)
    lpush(l, utf8_decode(buf, size, 0))
  }
  return l
}

fn b_exit0() {
  return b_exit(1)
}

# Shows the value of what `osumium eval` was given, if it has one.
fn b_answer(v) {
  if v == NIL {
    return NIL
  }
  items = list_new(1)
  lpush(items, v)
  return b_print(items)
}

# The same in the interactive mode, where a text has its quotes.
fn b_shown(v) {
  if v != NIL {
    out_text(repr(v))
    out_byte(10)
  }
  return NIL
}

fn b_exit(code) {
  k = want_int(code, 1, named("exit"))
  if CATCHES == 1 {
    # Each `finally` still runs.
    throw new_error(0, 0, 0, small(k))
  }
  out_flush()
  host_exit(k)
  unreachable()
}

fn b_error(v) {
  if CATCHES == 1 {
    throw new_error(said("thrown"), 0, 0, v)
  }
  fail(said("thrown"), show(v), 0)
}

# expect, when the condition is not true: its text in the program.
fn rt_unexpected(source) {
  fail(said("test"), say1(said("expectation failed: \{}"), source), 0)
}

# The same for a comparison, with both sides.
fn rt_not_so(source, a, b) {
  t = said("expectation failed: \{}\n    left:  \{}\n    right: \{}")
  fail(said("test"), say3(t, source, repr(a), repr(b)), 0)
}

# ---------------------------------------------------------------- files

# Whether there were bytes that are not UTF-8.
var WRONG_BYTES = 0

# The characters of n bytes of UTF-8 at p. A byte that is not part of
# UTF-8 stands for U+FFFD, and WRONG_BYTES is 1 then; with skip_mark, a byte
# order mark at the start is left out.
fn utf8_decode(p, n, skip_mark) {
  WRONG_BYTES = 0
  t = text_new(n)
  i = 0
  k = 0
  if skip_mark and n >= 3 and load8(p) == 239 and load8(p + 1) == 187 and load8(p + 2) == 191 {
    i = 3
  }
  while i < n {
    c = load8(p + i)
    used = 1
    if c >= 128 {
      used = 0
      if c >= 194 and c <= 223 and i + 1 < n {
        c1 = load8(p + i + 1)
        if bit_and(c1, 192) == 128 {
          c = shift_left(c - 192, 6) + c1 - 128
          used = 2
        }
      } else if c >= 224 and c <= 239 and i + 2 < n {
        c1 = load8(p + i + 1)
        c2 = load8(p + i + 2)
        if bit_and(c1, 192) == 128 and bit_and(c2, 192) == 128 {
          x = shift_left(c - 224, 12) + shift_left(c1 - 128, 6) + c2 - 128
          if x >= 2048 and (x < 55296 or x > 57343) {
            c = x
            used = 3
          }
        }
      } else if c >= 240 and c <= 244 and i + 3 < n {
        c1 = load8(p + i + 1)
        c2 = load8(p + i + 2)
        c3 = load8(p + i + 3)
        if bit_and(c1, 192) == 128 and bit_and(c2, 192) == 128 and bit_and(c3, 192) == 128 {
          x = shift_left(c - 240, 18) + shift_left(c1 - 128, 12) + shift_left(c2 - 128, 6) + c3 - 128
          if x >= 65536 and x <= 1114111 {
            c = x
            used = 4
          }
        }
      }
      if used == 0 {
        c = 65533
        used = 1
        WRONG_BYTES = 1
      }
    }
    tset(t, k, c)
    k += 1
    i += used
  }
  store32(t + 4, k)
  return t
}

# The UTF-8 bytes of a text, in new memory; BYTES says how many.
fn utf8_encode(t) {
  n = tlen(t)
  p = alloc_plain(4 * n + 1)
  k = 0
  for i in 0..<n {
    c = tchar(t, i)
    if c < 128 {
      store8(p + k, c)
      k += 1
    } else if c < 2048 {
      store8(p + k, 192 + shift_right(c, 6))
      store8(p + k + 1, 128 + bit_and(c, 63))
      k += 2
    } else if c < 65536 {
      store8(p + k, 224 + shift_right(c, 12))
      store8(p + k + 1, 128 + bit_and(shift_right(c, 6), 63))
      store8(p + k + 2, 128 + bit_and(c, 63))
      k += 3
    } else {
      store8(p + k, 240 + shift_right(c, 18))
      store8(p + k + 1, 128 + bit_and(shift_right(c, 12), 63))
      store8(p + k + 2, 128 + bit_and(shift_right(c, 6), 63))
      store8(p + k + 3, 128 + bit_and(c, 63))
      k += 4
    }
  }
  BYTES = k
  return p
}

# The same with a 0 after them, as the system wants it.
fn c_text(t) {
  p = utf8_encode(t)
  q = alloc_plain(BYTES + 1)
  mem_copy(q, p, BYTES)
  store8(q + BYTES, 0)
  return q
}

# How many bytes there are before the 0.
fn c_size(p) {
  n = 0
  while load8(p + n) != 0 {
    n += 1
  }
  return n
}

# What a program may use is in NEEDS, with three items for each `needs` line:
# what it is (see USES in compiler/permissions.os), the folder, and the folder
# as messages show it.
let EVERYTHING = 5
# What the functions for files return when the program did not declare the
# folder. Other numbers below 0 are errors of the system: minus the number that
# Linux has for them.
let NOT_ALLOWED = -10000

# Whether a program declares something: 1 is reading files, 2 writing files and
# 3 reading the environment.
fn may(use) {
  for i in 0..<llen(NEEDS) / 3 {
    declared = untag(lget(NEEDS, 3 * i))
    if declared == use or declared == EVERYTHING {
      return 1
    }
  }
  return 0
}

# The program does something that it did not declare.
fn fail_need(use, path) {
  if use == 3 {
    t = said("this program has no permission to read environment variables")
    hint = say1(said("declare it at the top of the file: \{}"), word("needs env"))
    fail(said("permission"), t, hint)
  }
  about = said("read files")
  line = word("needs files.read")
  if use == 2 {
    about = said("write files")
    line = word("needs files.write")
  }
  if may(use) == 0 {
    t = say2(said("this program has no permission to \{} (\{})"), about, path)
    hint = said("declare it at the top of the file: \{} \"folder\"")
    fail(said("permission"), t, say1(hint, line))
  }
  folders = sb_new()
  count = 0
  for i in 0..<llen(NEEDS) / 3 {
    if untag(lget(NEEDS, 3 * i)) == use {
      if count > 0 {
        sb_text(folders, said(", "))
      }
      sb_text(folders, lget(NEEDS, 3 * i + 2))
      count += 1
    }
  }
  t = say2(said("'\{}' is outside the folders where this program may \{}"), path, about)
  hint = said("only \{} are allowed; to use another folder, add \{} \"folder\"")
  if count == 1 {
    hint = said("only \{} is allowed; to use another folder, add \{} \"folder\"")
  }
  fail(said("permission"), t, say2(hint, sb_done(folders), line))
}

# A file cannot be read (use 1) or written (2).
fn fail_file(path, error, use) {
  if error == NOT_ALLOWED {
    fail_need(use, path)
  }
  if error == -2 {
    why = said("not found")
  } else if error == -13 or error == -1 {
    why = said("permission denied")
  } else if error == -30 {
    why = said("nothing can be saved here")
  } else {
    why = os_text(error)
    for i in 0..<tlen(path) {
      if tchar(path, i) == 0 {
        why = "file name contained an unexpected NUL byte"
      }
    }
  }
  fail(said("file"), say2(said("file '\{}': \{}"), path, why), 0)
}

# The bytes of a file, in new memory; BYTES says how many.
# While the osumium command compiles, the files that it looks for: a list of
# names, each followed by what it has found (see watch_files in command.os).
var WATCHED = 0

fn watch(path, found) {
  if WATCHED != 0 {
    lpush(WATCHED, path)
    lpush(WATCHED, found)
  }
}

# A number for n bytes: when one of them changes, so does the number.
fn hash_bytes(p, n) {
  h = n
  while n >= 8 {
    h = hash_on(h, load(p))
    p += 8
    n -= 8
  }
  last = 0
  for i in 0..<n {
    last = shift_left(last, 8) + load8(p + i)
  }
  return bit_and(hash_on(h, last), 1152921504606846975)
}

fn hash_on(h, x) {
  x *= 7809847782465536322
  x = bit_xor(x, shift_right(x, 47)) * 5545529020109919103
  return bit_xor(h, x) * 7046029254386353131 + 1442695040888963407
}

fn read_file(path, name) {
  want_text(path, 1, name)
  p = utf8_encode(path)
  n = BYTES
  size = host_file_size(p, n)
  if size < 0 {
    fail_file(path, size, 1)
  }
  buf = alloc_plain(size + 1)
  got = host_file_read(p, n, buf, size)
  if got < 0 {
    fail_file(path, got, 1)
  }
  if WATCHED != 0 {
    watch(path, small(hash_bytes(buf, got)))
  }
  BYTES = got
  return buf
}

fn write_file(path, data, n, name) {
  want_text(path, 1, name)
  p = utf8_encode(path)
  failed = host_file_write(p, BYTES, data, n)
  if failed < 0 {
    fail_file(path, failed, 2)
  }
  return NIL
}

fn b_read_bytes(path) {
  buf = read_file(path, named("read_bytes"))
  n = BYTES
  if n > MAX_REPEAT {
    fail(said("limit"), say1(said("file '\{}' is too large to read as a list"), path), 0)
  }
  l = list_new(n)
  for i in 0..<n {
    lpush(l, small(load8(buf + i)))
  }
  return l
}

fn b_write_text(path, v) {
  data = utf8_encode(show(v))
  return write_file(path, data, BYTES, named("write_text"))
}

fn b_write_bytes(path, l) {
  want_list(l, 2, named("write_bytes"))
  n = llen(l)
  data = alloc_plain(n + 1)
  for i in 0..<n {
    v = lget(l, i)
    if bit_and(v, 1) == 0 or v < 1 or v > 511 {
      fail_arg(2, named("write_bytes"), said("a list of numbers from 0 to 255"), l)
    }
    store8(data + i, untag(v))
  }
  return write_file(path, data, n, named("write_bytes"))
}

fn b_file_exists(path) {
  want_text(path, 1, named("file_exists"))
  p = utf8_encode(path)
  found = host_file_exists(p, BYTES)
  if found < 0 {
    fail_file(path, found, 1)
  }
  watch(path, truth(found > 0))
  return truth(found > 0)
}

# Writes n bytes in base64: 4 letters for every 3 of them. Returns the place
# after the last one.
fn base64(p, n, into) {
  letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  table = alloc_plain(64)
  for i in 0..<64 {
    store8(table + i, tchar(letters, i))
  }
  while n > 0 {
    three = shift_left(load8(p), 16)
    if n > 1 {
      three += shift_left(load8(p + 1), 8)
    }
    if n > 2 {
      three += load8(p + 2)
    }
    store8(into, load8(table + shift_right(three, 18)))
    store8(into + 1, load8(table + bit_and(shift_right(three, 12), 63)))
    store8(into + 2, load8(table + bit_and(shift_right(three, 6), 63)))
    store8(into + 3, load8(table + bit_and(three, 63)))
    # What is missing at the end is =.
    if n < 3 {
      store8(into + 3, 61)
    }
    if n < 2 {
      store8(into + 2, 61)
    }
    p += 3
    n -= 3
    into += 4
  }
  return into
}
