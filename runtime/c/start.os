# raw
# What every program written in C needs: how it starts and ends, what is
# said when something goes wrong, and a few things that are more than one
# instruction. The compiler (compiler/c/code.os) calls these functions;
# the ones that a C program can call are named c_… in the other files here.
#
# A text of a C program is the address of its bytes, with a 0 after them.

import "../core"
import "../errnos"

# The compiler sets these. SP is where the stack of variables with an
# address ends now. For each file of the program, FILES has two texts: its
# name, and all its lines, with spaces instead of tabs. WORDS has the texts
# that explain what can go wrong anywhere, in the order below.
var SP = 0
var FILES = 0
var WORDS = 0
# In an executable: the places where it uses a pointer (see place_of_fault).
var PLACES = 0
var MOST_PLACES = 0
let DEEP = 0
let CRASH = 1
let ARITHMETIC = 2
let ABORT = 3
let NULL_POINTER = 4
let FREE_TWICE = 5
let FREE_WRONG = 6
let ASSERT = 7

# The arguments of the program, with its name first.
var ARGC = 0
var ARGV = 0
# Where errno is.
var ERRNO = 0
# Functions that the program wants to be called at its end: their places in
# the table, ENDS of them at END_LIST. CLOSE is the one that writes what is
# still waiting for its file.
var ENDS = 0
var END_LIST = 0
var CLOSE_FILES = 0
let MOST_ENDS = 256

fn begin() {
  ERRNO = core.alloc(8)
  store(ERRNO, 0)
  if NATIVE == 1 {
    # Nobody can read or write what a NULL points to.
    system(10, real(0), 4096, 0)
  }
  n = host_arg_count()
  ARGC = n + 1
  ARGV = core.alloc(8 * n + 24)
  store(ARGV, own_name())
  for i in 0..<n {
    size = host_arg_size(i)
    p = core.alloc(size + 1)
    host_arg_copy(i, p)
    store8(p + size, 0)
    store(ARGV + 8 * i + 8, p)
  }
  store(ARGV + 8 * n + 8, 0)
}

# Where Linux has put the arguments and, after them, the environment.
fn arguments() {
  if NATIVE == 1 {
    return linux.ARGUMENTS
  }
  return 0
}

fn processors() {
  if NATIVE == 1 {
    return linux.count_processors()
  }
  return 1
}

# The name that the program was started with.
fn own_name() {
  if NATIVE == 1 {
    return linux.argument(-1)
  }
  return load(FILES + 16)
}

# The end of the program: what atexit was given, the last one first.
fn leave(code) {
  while ENDS > 0 {
    ENDS -= 1
    call_table(load(END_LIST + 8 * ENDS))
  }
  leave_now(code)
}

fn leave_now(code) {
  if CLOSE_FILES != 0 {
    call_table(CLOSE_FILES)
  }
  core.out_flush()
  host_exit(bit_and(code, 255))
  unreachable()
}

# The end without the functions of atexit.
fn leave_quickly(code) {
  core.out_flush()
  host_exit(bit_and(code, 255))
  unreachable()
}

fn at_end(place) {
  if END_LIST == 0 {
    END_LIST = core.alloc(8 * MOST_ENDS)
  }
  if ENDS == MOST_ENDS {
    return -1
  }
  store(END_LIST + 8 * ENDS, place)
  ENDS += 1
  return 0
}

# ---------------------------------------------------------------- something went wrong

# Writes a text as it is.
fn out_string(p) {
  while load8(p) != 0 {
    core.out_byte(load8(p))
    p += 1
  }
}

fn out_number(n) {
  if n < 0 {
    core.out_byte(45)
    # The smallest number has no positive one.
    if n == -9223372036854775807 - 1 {
      core.out_text("9223372036854775808")
      return 0
    }
    n = 0 - n
  }
  core.out_int(n)
}

# Something went wrong at this place, which has the number of the file (from
# bit 36 on), the line (from bit 12 on) and the column. In the text, the
# byte 1 stands for the number `value`.
fn wrong(loc, text, hint, value) {
  core.out_to(2)
  file = FILES + 16 * shift_right(loc, 36)
  line = bit_and(shift_right(loc, 12), 16777215)
  column = bit_and(loc, 4095)
  out_string(load(file))
  core.out_byte(58)
  core.out_int(line)
  core.out_byte(58)
  core.out_int(column + 1)
  core.out_text(": runtime error: ")
  out_filled(text, value)
  core.out_byte(10)
  # The line of the program, with a mark below it.
  p = load(file + 8)
  n = line
  while n > 1 and load8(p) != 0 {
    if load8(p) == 10 {
      n -= 1
    }
    p += 1
  }
  k = 10000
  while k > line {
    core.out_byte(32)
    k = k / 10
  }
  core.out_int(line)
  core.out_text(" | ")
  while load8(p) != 0 and load8(p) != 10 {
    core.out_byte(load8(p))
    p += 1
  }
  core.out_text("\n      | ")
  repeat column {
    core.out_byte(32)
  }
  core.out_text("^\n")
  explain(hint)
  stop(1)
}

fn out_filled(text, value) {
  while load8(text) != 0 {
    if load8(text) == 1 {
      out_number(value)
    } else {
      core.out_byte(load8(text))
    }
    text += 1
  }
}

fn explain(hint) {
  if hint != 0 {
    if load8(hint) != 0 {
      core.out_text("      = ")
      out_string(hint)
      core.out_byte(10)
    }
  }
}

# Something went wrong, and nobody knows where.
fn wrong_somewhere(t, hint, code) {
  core.out_to(2)
  out_string(load(FILES + 16))
  core.out_text(": runtime error: ")
  core.out_text(t)
  core.out_byte(10)
  explain(load(WORDS + 8 * hint))
  stop(code)
}

# Ends the program without anything that it still wanted to do.
fn stop(code) {
  core.out_flush()
  host_exit(code)
  unreachable()
}

fn too_deep() {
  wrong_somewhere("stack overflow", DEEP, 139)
}

# A pointer to a function that is NULL.
fn no_function() {
  wrong_somewhere("call of null function pointer", NULL_POINTER, 139)
}

# The program did something invalid: `address` is the memory that it wanted
# to use, and `signal` what the system says.
fn fault(address, signal) {
  if NATIVE == 1 {
    if address >= linux.GUARD_AT and address < linux.GUARD_AT + linux.GUARD {
      too_deep()
    }
    address -= real(0)
  }
  if signal == 8 {
    wrong_somewhere("floating point exception", ARITHMETIC, 136)
  }
  wrong_somewhere("invalid memory access (segmentation fault)", CRASH, 139)
}

# A text of the runtime for the C program.
fn c_text(t) {
  n = core.tlen(t)
  p = core.alloc(n + 1)
  for i in 0..<n {
    store8(p + i, core.tchar(t, i))
  }
  store8(p + n, 0)
  return p
}

# What the number in errno means, as a text of the runtime.
fn error_text(n) {
  return errnos.text(n)
}

# ---------------------------------------------------------------- for the compiler

fn fill(place, byte, n) {
  mem_fill(place, byte, n)
}

fn copy(into, from, n) {
  mem_copy(into, from, n)
}

# A number with a point (its bits) as a whole number without a sign.
fn to_unsigned(b) {
  x = as_float(b)
  if x < 9223372036854775808 {
    return truncate(x)
  }
  return truncate(x - 9223372036854775808) + 9223372036854775807 + 1
}

# A whole number of 64 bits as one with a point, rounded once: `single` is
# whether it has only 32 bits then.
fn to_point(n, is_signed, single) {
  if is_signed == 1 and single == 0 {
    return bits(to_float(n))
  }
  sign = 0
  if is_signed == 1 and n < 0 {
    sign = -9223372036854775807 - 1
    n = 0 - n
  }
  if n == 0 {
    return 0
  }
  # The highest bit goes to the left end; then the bits after those that
  # fit say whether to round up.
  k = leading_zeros(n)
  n = shift_left(n, k)
  room = 11
  if single == 1 {
    room = 40
  }
  m = shift_right_u(n, room)
  rest = shift_left(n, 64 - room)
  half = -9223372036854775807 - 1
  if below(half, rest) or rest == half and bit_and(m, 1) == 1 {
    m += 1
  }
  # The bits of m, moved to where a number of 64 bits has them. When m has
  # become a power of 2, it is the next exponent.
  if single == 1 {
    m = shift_left(m, 29)
  }
  return bit_or(sign, shift_left(1023 + 63 - k - 1, 52) + m)
}
