# raw
# Matrices and vectors: numbers with a point, side by side in memory, so that
# vectors.os can work on several at once. A program has this part only if
# it uses them (see gen.os).
#
# A matrix is 64 bytes that describe it, and then its numbers, row by row
# without gaps:
#   +0   what kind of object this is, and +4 how many dimensions it has: 2,
#        or 1 for a vector, which is one row
#   +8   how many rows, and +16 how many columns
#   +24  the address of the first number
#   +32  for a row of a matrix, m[i]: that matrix, which has the numbers;
#        for others 1
#   +40  when nothing uses it any more, the next one like that, +48 the size of
#        all this

import "core"
import "linux"
import "math"
import "numbers"
import "vectors"

let T_MATRIX = 10
let HEADER = 64
# The most numbers in a matrix.
let MOST_NUMBERS = 100000000000

# Room for vectors.os (2048 bytes), and for two numbers that stand for a
# matrix with the same number everywhere: a description, and 8 of the number.
var ROOM = 0
var LEFT = 0
var RIGHT = 0

fn is_matrix(v) {
  return core.is_obj(v, T_MATRIX)
}

fn one_of(x, y) {
  return is_matrix(x) or is_matrix(y)
}

fn rows_of(m) {
  return load(m + 8)
}

fn columns_of(m) {
  return load(m + 16)
}

fn count_of(m) {
  return load(m + 8) * load(m + 16)
}

fn numbers_of(m) {
  return load(m + 24)
}

fn is_vector(m) {
  return load32(m + 4) == 1
}

fn type_name(m) {
  if is_vector(m) {
    return "vector"
  }
  return "matrix"
}

fn kind_name(m) {
  if is_vector(m) {
    return said("vector")
  }
  return said("matrix")
}

# How many items it has as a list: rows, or for a vector numbers.
fn length(m) {
  if is_vector(m) {
    return columns_of(m)
  }
  return rows_of(m)
}

# ---------------------------------------------------------------- memory

# By size, places of matrices that nothing uses any more.
var FREE = 0
let SIZES = 256

fn begin() {
  ROOM = bit_and(core.alloc_plain(2048 + 256 + 8 * SIZES + 64) + 63, -64)
  LEFT = ROOM + 2048
  RIGHT = LEFT + 128
  store32(LEFT, 0)
  store32(RIGHT, 0)
  FREE = RIGHT + 128
  mem_fill(FREE, 0, 8 * SIZES)
  choose_width()
}

# The places that nothing uses are for anything from now on (see heap.os).
fn forget() {
  if ROOM != 0 {
    mem_fill(FREE, 0, 8 * SIZES)
  }
}

# A new matrix. There may be anything in it.
fn make(dimensions, rows, columns) {
  if columns > 0 and rows > MOST_NUMBERS / columns {
    core.fail(said("limit"), said("the matrix would be too large"), 0)
  }
  m = take(HEADER + 8 * rows * columns)
  store32(m + 4, dimensions)
  store(m + 8, rows)
  store(m + 16, columns)
  store(m + 24, m + HEADER)
  return m
}

# The same one with a 0 everywhere.
fn make_zeros(dimensions, rows, columns) {
  m = make(dimensions, rows, columns)
  mem_fill(m + HEADER, 0, 8 * rows * columns)
  return m
}

fn take(size) {
  if ROOM == 0 {
    begin()
  }
  # Sizes grow by a quarter: 4, 5, 6 and 7 times a power of 2, times 64.
  units = shift_right(size + 63, 6)
  step = 0
  if units >= 8 {
    step = 61 - leading_zeros(units - 1)
    units = shift_right(units + shift_left(1, step) - 1, step)
  }
  size = shift_left(units, step + 6)
  place = place_for(size)
  m = load(place)
  if m == 0 {
    # A processor compares only the last 12 bits of addresses when it looks
    # whether a number that it reads has just been written. So a vector must
    # not lie a little after another one there: all large ones start at a
    # multiple of 1024.
    step = 64
    if size >= 1024 {
      step = 1024
    }
    m = core.alloc_numbers(size, step)
  } else {
    store(place, load(m + 40))
  }
  store32(m, T_MATRIX)
  store(m + 32, 1)
  store(m + 48, size)
  return m
}

# Whether it has its numbers itself.
fn is_whole(m) {
  return bit_and(load(m + 32), 1) == 1
}

# The program does not need v any more. If it is a matrix, its place can be
# used again at once: it is probably still in the processor's cache.
fn leave(v) {
  if not is_matrix(v) {
    return 0
  }
  if not is_whole(v) {
    return 0
  }
  size = load(v + 48)
  store32(v, 0)
  if core.ALWAYS > 0 {
    # What uses it all the same should notice.
    mem_fill(v + HEADER, 255, size - HEADER)
  }
  place = place_for(size)
  store(v + 40, load(place))
  store(place, v)
}

# Where the list of free matrices of this size starts.
fn place_for(size) {
  step = 0
  if size >= 512 {
    step = 55 - leading_zeros(size)
  }
  return FREE + 8 * (4 * step + shift_right(size, step + 6))
}

fn greatest(x, y) {
  if x > y {
    return x
  }
  return y
}

# ---------------------------------------------------------------- making them

# The number n of a size, from 0 up, as a plain one.
fn want_size(v) {
  n = numbers.as_whole(v)
  if bit_and(n, 1) == 0 or n < 0 {
    t = said("the size of a matrix must be a whole number ≥ 0 (not \{})")
    core.fail(said("type"), core.say1(t, core.repr(v)), 0)
  }
  return core.untag(n)
}

# The bits of an item of a matrix.
fn want_number(v) {
  if core.is_packed(v) {
    return bits(core.unpacked(v))
  }
  if not core.is_number(v) {
    core.fail_kind(said("a matrix holds numbers (not a \{})"), v)
  }
  return numbers.bits_of(v)
}

# A list as a matrix or a vector: of rows if its first item is one.
fn from_list(l) {
  if core.is_obj(l, core.T_RANGE) {
    first = core.untag(load(l + 8))
    n = core.range_len(l)
    v = make(1, 1, n)
    for i in 0..<n {
      store_float(v + HEADER + 8 * i, to_float(first + i))
    }
    return v
  }
  n = core.llen(l)
  if n == 0 or not is_row(core.lget(l, 0)) {
    v = make(1, 1, n)
    put_items(v + HEADER, l)
    return v
  }
  columns = row_length(core.lget(l, 0))
  m = make(2, n, columns)
  for i in 0..<n {
    row = core.lget(l, i)
    if not is_row(row) or row_length(row) != columns {
      core.fail(said("type"), said("all rows of a matrix must have the same length"), 0)
    }
    put_row(m + HEADER + 8 * columns * i, row)
  }
  return m
}

fn is_row(v) {
  return core.is_list(v) or core.is_obj(v, core.T_RANGE) or is_matrix(v) and is_vector(v)
}

fn row_length(v) {
  if core.is_list(v) {
    return core.llen(v)
  }
  if core.is_obj(v, core.T_RANGE) {
    return core.range_len(v)
  }
  return columns_of(v)
}

# Puts the numbers of a list, a range or a vector one after the other.
fn put_row(place, v) {
  if core.is_list(v) {
    put_items(place, v)
  } else if is_matrix(v) {
    mem_copy(place, numbers_of(v), 8 * count_of(v))
  } else {
    for i in 0..<core.range_len(v) {
      store_float(place + 8 * i, to_float(core.untag(load(v + 8)) + i))
    }
  }
}

fn put_items(place, l) {
  for i in 0..<core.llen(l) {
    store(place + 8 * i, want_number(core.lget(l, i)))
  }
}

# v as a matrix or vector if it is a list or one of them; otherwise 0.
fn as_matrix(v) {
  if is_matrix(v) {
    return v
  }
  if core.is_list(v) or core.is_obj(v, core.T_RANGE) {
    return from_list(v)
  }
  return 0
}

fn want_matrix(v, i, name) {
  m = as_matrix(v)
  if m == 0 {
    core.fail_arg(i, name, said("a matrix or a vector"), v)
  }
  return m
}

# matrix(rows): a new one. The numbers of a vector are one row.
fn b_matrix(v) {
  m = want_new(v, named("matrix"), said("a list of rows"))
  store32(m + 4, 2)
  return m
}

# vector(items). A matrix gives all its numbers, row by row.
fn b_vector(v) {
  m = want_new(v, named("vector"), said("a list of numbers"))
  n = count_of(m)
  store32(m + 4, 1)
  store(m + 8, 1)
  store(m + 16, n)
  return m
}

fn want_new(v, name, what) {
  if is_matrix(v) {
    return copy_of(v)
  }
  m = as_matrix(v)
  if m == 0 {
    core.fail_arg(1, name, what, v)
  }
  return m
}

fn copy_of(m) {
  c = make(load32(m + 4), rows_of(m), columns_of(m))
  mem_copy(c + HEADER, numbers_of(m), 8 * count_of(m))
  return c
}

fn b_zeros(n) {
  return make_zeros(1, 1, want_size(n))
}

fn b_zeros_2(rows, columns) {
  rows = want_size(rows)
  return make_zeros(2, rows, want_size(columns))
}

fn b_ones(n) {
  return filled(make(1, 1, want_size(n)))
}

fn b_ones_2(rows, columns) {
  rows = want_size(rows)
  return filled(make(2, rows, want_size(columns)))
}

fn filled(m) {
  vectors.set_ones(m + HEADER, count_of(m))
  return m
}

# 1 where the row and the column have the same number, and 0 elsewhere.
fn b_identity(n) {
  n = want_size(n)
  m = make_zeros(2, n, n)
  for i in 0..<n {
    store_float(m + HEADER + 8 * i * (n + 1), to_float(1))
  }
  return m
}

# ---------------------------------------------------------------- random numbers

# The generator goes on from the last number. It starts from the same place
# in every run, so that a program always gives the same results.
var SEED = 0

# The bits of a number from 0 up, less than 1.
fn random_bits() {
  SEED += numbers.SEED_STEP
  return numbers.part_of_one(numbers.scrambled(SEED))
}

# Numbers from 0 to 1.
fn b_random_matrix(rows, columns) {
  rows = want_size(rows)
  m = make(2, rows, want_size(columns))
  for i in 0..<count_of(m) {
    store(m + HEADER + 8 * i, random_bits())
  }
  return m
}

fn b_random_from(rows, columns, seed) {
  SEED = core.want_bits(seed, 3, named("random_matrix"))
  return b_random_matrix(rows, columns)
}

# Numbers around 0 that are more seldom the larger they are (the normal
# distribution with a standard deviation of 1).
fn b_normal_matrix(rows, columns) {
  rows = want_size(rows)
  m = make(2, rows, want_size(columns))
  p = m + HEADER
  stop = p + 8 * count_of(m)
  while p < stop {
    # A point in a circle: its distance from the middle and its direction.
    r = math.log(bits(1 - as_float(random_bits())))
    size = square_root(as_float(r) * -2)
    angle = bits(as_float(random_bits()) * 6.283185307179586)
    x = math.cos(angle)
    store_float(p, size * as_float(x))
    if p + 8 < stop {
      y = math.sin(angle)
      store_float(p + 8, size * as_float(y))
    }
    p += 16
  }
  return m
}

fn b_normal_from(rows, columns, seed) {
  SEED = core.want_bits(seed, 3, named("normal_matrix"))
  return b_normal_matrix(rows, columns)
}

# ---------------------------------------------------------------- arithmetic

fn add(x, y) {
  return operate(vectors.ADD, x, y, 0)
}

fn subtract(x, y) {
  return operate(vectors.SUBTRACT, x, y, 0)
}

fn multiply(x, y) {
  return operate(vectors.TIMES, x, y, 0)
}

fn divide(x, y) {
  return operate(vectors.DIVIDE, x, y, 0)
}

# The compiler calls these where nothing else needs x (1), y (2) or both (3).
fn add_again(x, y, again) {
  if one_of(x, y) and not core.is_text(x) and not core.is_text(y) {
    return operate(vectors.ADD, x, y, core.untag(again))
  }
  return core.op_add(x, y)
}

fn subtract_again(x, y, again) {
  if one_of(x, y) {
    return operate(vectors.SUBTRACT, x, y, core.untag(again))
  }
  return core.op_sub(x, y)
}

fn multiply_again(x, y, again) {
  if one_of(x, y) {
    return operate(vectors.TIMES, x, y, core.untag(again))
  }
  return core.op_mul(x, y)
}

fn divide_again(x, y, again) {
  if one_of(x, y) {
    return operate(vectors.DIVIDE, x, y, core.untag(again))
  }
  return core.op_div(x, y)
}

fn power_again(x, y, again) {
  if one_of(x, y) {
    return power(x, y, core.untag(again))
  }
  return core.op_pow(x, y)
}

fn negate_again(x, again) {
  if is_matrix(x) {
    return negate(x, core.untag(again))
  }
  return core.op_neg(x)
}

fn larger(x, y) {
  return operate(vectors.LARGER, x, y, 0)
}

fn smaller(x, y) {
  return operate(vectors.SMALLER, x, y, 0)
}

# x + y and so on, where one of them is a matrix. The other can also be a
# number or a list. What only one of them has, a row or a column, is used
# again and again. `again`: 1 if nothing else needs x, and 2 if nothing else
# needs y, so that the result can take its place.
fn operate(what, x, y, again) {
  a = operand(x, LEFT)
  b = operand(y, RIGHT)
  if a == 0 or b == 0 {
    fail_kinds(what, x, y)
  }
  rows = joined(rows_of(a), rows_of(b))
  columns = joined(columns_of(a), columns_of(b))
  if rows < 0 or columns < 0 {
    fail_sizes(a, b)
  }
  dimensions = core.least(load32(a + 4), load32(b + 4))
  dimensions = load32(a + 4) + load32(b + 4) - dimensions
  out = 0
  if bit_and(again, 1) != 0 and is_same_size(a, dimensions, rows, columns) {
    out = a
  } else if bit_and(again, 2) != 0 and is_same_size(b, dimensions, rows, columns) {
    out = b
  }
  if out == 0 or out == b and what == vectors.DIVIDE {
    # After a division by zero, the numbers of b show it.
    out = make(dimensions, rows, columns)
  }
  if combine(what, numbers_of(out), a, b, rows, columns) != 0 {
    for i in 0..<count_of(b) {
      if load_float(numbers_of(b) + 8 * i) == to_float(0) {
        core.fail(said("math"), said("division by zero"), 0)
      }
    }
    check(out)
  }
  leave_both(x, y, a, b, out, again)
  return out
}

# After an operation: x and y, if nothing else needs them, and the matrices
# a and b that were made of them if they were lists.
fn leave_both(x, y, a, b, out, again) {
  if a != out {
    if a != x or bit_and(again, 1) != 0 {
      leave(a)
    }
  }
  if b != out {
    if b != y or bit_and(again, 2) != 0 {
      leave(b)
    }
  }
}

# The numbers of a with those of b, for a result with so many rows and
# columns. Returns what `pairs` does.
fn combine(what, out, a, b, rows, columns) {
  dx = step_of(a, columns)
  dy = step_of(b, columns)
  if is_even(a, rows, columns) and is_even(b, rows, columns) {
    return pairs(what, out, numbers_of(a), dx, numbers_of(b), dy, rows * columns)
  }
  if NATIVE == 1 {
    if columns < 2 * LONG and is_long(rows * columns) {
      return or_all(in_rows(what, out, a, b, rows, columns))
    }
  }
  bad = 0
  for i in 0..<rows {
    p = row_for(a, i, columns, LEFT + HEADER)
    q = row_for(b, i, columns, RIGHT + HEADER)
    bad = bit_or(bad, pairs(what, out + 8 * columns * i, p, dx, q, dy, columns))
  }
  return bad
}

# A matrix for v; for a number one with this number everywhere, which is
# made at `place`; 0 for anything else.
fn operand(v, place) {
  if core.is_number(v) {
    store32(place + 4, 0)
    store(place + 8, 1)
    store(place + 16, 1)
    store(place + 24, place + HEADER)
    fill_8(place + HEADER, numbers.bits_of(v))
    return place
  }
  return as_matrix(v)
}

fn fill_8(place, b) {
  for i in 0..<8 {
    store(place + 8 * i, b)
  }
}

# How many rows (or columns) the result has, or -1.
fn joined(a, b) {
  if a == b or b == 1 {
    return a
  }
  if a == 1 {
    return b
  }
  return -1
}

fn is_same_size(m, dimensions, rows, columns) {
  return load32(m + 4) == dimensions and rows_of(m) == rows and columns_of(m) == columns
}

# Whether all of it can be done at once: it has all numbers, or 8 of the
# only one.
fn is_even(m, rows, columns) {
  return load32(m + 4) == 0 or rows_of(m) == rows and columns_of(m) == columns
}

fn step_of(m, columns) {
  if load32(m + 4) == 0 or columns_of(m) == 1 and columns != 1 {
    return 0
  }
  return 8
}

# Where the numbers for row i of the result are. If there is only one, it
# goes to `place`, 8 times.
fn row_for(m, i, columns, place) {
  p = numbers_of(m)
  if load32(m + 4) == 0 {
    return p
  }
  if rows_of(m) != 1 {
    p += 8 * columns_of(m) * i
  }
  if columns_of(m) == 1 and columns != 1 {
    fill_8(place, load(p))
    return place
  }
  return p
}

# An error if one of the numbers is none, or too large.
fn check(m) {
  for i in 0..<count_of(m) {
    numbers.checked(load(numbers_of(m) + 8 * i))
  }
}

fn fail_kinds(what, x, y) {
  if what == vectors.ADD {
    core.fail_pair(said("\{} and \{} cannot be added"), x, y)
  }
  if what == vectors.SUBTRACT {
    core.fail_pair(said("\{} and \{} cannot be subtracted"), x, y)
  }
  if what == vectors.TIMES {
    core.fail_pair(said("\{} and \{} cannot be multiplied"), x, y)
  }
  if what == vectors.DIVIDE {
    core.fail_pair(said("\{} and \{} cannot be divided"), x, y)
  }
  core.fail_pair(said("\{} and \{} cannot be compared"), x, y)
}

# "the sizes 2 × 3 and 4 × 5 do not fit together"
fn fail_sizes(a, b) {
  t = said("the sizes \{} and \{} do not fit together")
  core.fail(said("type"), core.say2(t, size_text(a), size_text(b)), 0)
}

fn size_text(m) {
  sb = core.sb_new()
  if not is_vector(m) {
    core.sb_int(sb, rows_of(m))
    core.sb_text(sb, " × ")
  }
  core.sb_int(sb, columns_of(m))
  return core.sb_done(sb)
}

fn rest_of(x, y) {
  return with_care(vectors.REST, x, y, 0)
}

# x ^ y and x mod y, number by number.
fn with_care(what, x, y, again) {
  a = operand(x, LEFT)
  b = operand(y, RIGHT)
  if a == 0 or b == 0 {
    if what == vectors.POWER {
      core.fail_pair(said("\{} and \{} cannot be raised to a power"), x, y)
    }
    core.fail_pair(said("\{} and \{} cannot be used with mod"), x, y)
  }
  rows = joined(rows_of(a), rows_of(b))
  columns = joined(columns_of(a), columns_of(b))
  if rows < 0 or columns < 0 {
    fail_sizes(a, b)
  }
  dimensions = core.least(load32(a + 4), load32(b + 4))
  out = make(load32(a + 4) + load32(b + 4) - dimensions, rows, columns)
  if combine(what, out + HEADER, a, b, rows, columns) == 0 {
    leave_both(x, y, a, b, out, again)
    return out
  }
  # Some of the numbers are not usual ones: one after the other.
  for i in 0..<rows {
    p = row_for(a, i, columns, LEFT + HEADER)
    q = row_for(b, i, columns, RIGHT + HEADER)
    into = out + HEADER + 8 * columns * i
    for j in 0..<columns {
      v = core.pack(load(p + step_of(a, columns) * j))
      w = core.pack(load(q + step_of(b, columns) * j))
      if what == vectors.POWER {
        v = numbers.power(v, w)
      } else {
        v = numbers.rest_of(v, w)
      }
      store(into + 8 * j, numbers.bits_of(v))
    }
  }
  leave_both(x, y, a, b, out, again)
  return out
}

fn power(x, y, again) {
  if is_matrix(x) and bit_and(y, 1) == 1 {
    n = core.untag(y)
    if n == 2 {
      return operate(vectors.TIMES, x, x, bit_and(again, 1))
    }
    if n == 3 {
      square = operate(vectors.TIMES, x, x, 0)
      return operate(vectors.TIMES, square, x, 1 + 2 * bit_and(again, 1))
    }
    if n == 4 {
      square = operate(vectors.TIMES, x, x, bit_and(again, 1))
      return operate(vectors.TIMES, square, square, 1)
    }
  }
  if is_matrix(x) and core.is_number(y) {
    b = numbers.bits_of(y)
    if b == bits(0.5) {
      return apply(vectors.ROOT, x, bit_and(again, 1))
    }
    if b == bits(-1) {
      return operate(vectors.DIVIDE, 3, x, bit_and(again, 1) * 2)
    }
  }
  return with_care(vectors.POWER, x, y, again)
}

fn negate(m, again) {
  return operate(vectors.TIMES, m, core.small(-1), again)
}

# ---------------------------------------------------------------- functions of every number

# `careful` is the function of numbers.os that does the same for one
# number: for numbers that are too special for vectors.os.
fn apply(what, m, again) {
  out = m
  if bit_and(again, 1) == 0 or what == vectors.LOG {
    out = make(load32(m + 4), rows_of(m), columns_of(m))
  }
  n = count_of(m)
  if each(what, numbers_of(out), numbers_of(m), n) != 0 {
    if what == vectors.LOG {
      for i in 0..<n {
        v = numbers.b_log(core.pack(load(numbers_of(m) + 8 * i)))
        store(numbers_of(out) + 8 * i, numbers.bits_of(v))
      }
    } else if what == vectors.EXP {
      core.rt_too_large()
    } else {
      check(out)
    }
  }
  if m != out and bit_and(again, 1) != 0 {
    leave(m)
  }
  return out
}

# The same for a value that nothing else needs. `what` is from vectors.os.
fn each_again(v, what) {
  what = core.untag(what)
  if is_matrix(v) {
    return apply(what, v, 1)
  }
  if what == vectors.EXP {
    return numbers.b_exp(v)
  }
  if what == vectors.LOG {
    return numbers.b_log(v)
  }
  if what == vectors.ROOT {
    return numbers.b_sqrt(v)
  }

  if what == vectors.TANH {
    return b_tanh(v)
  }
  if what == vectors.SIGMOID {
    return b_sigmoid(v)
  }
  return b_relu(v)
}

fn b_exp(v) {
  if is_matrix(v) {
    return apply(vectors.EXP, v, 0)
  }
  return numbers.b_exp(v)
}

fn b_log(v) {
  if is_matrix(v) {
    return apply(vectors.LOG, v, 0)
  }
  return numbers.b_log(v)
}

fn b_log_base(v, base) {
  if is_matrix(v) {
    # This checks the base.
    numbers.b_log_base(core.small(1), base)
    return operate(vectors.DIVIDE, apply(vectors.LOG, v, 0), numbers.b_log(base), 1)
  }
  return numbers.b_log_base(v, base)
}

fn b_sqrt(v) {
  if is_matrix(v) {
    return apply(vectors.ROOT, v, 0)
  }
  return numbers.b_sqrt(v)
}

fn sizes(v) {
  return apply(vectors.SIZE, v, 0)
}

# tanh, sigmoid and relu are for single numbers too.
fn b_tanh(v) {
  return single(vectors.TANH, v, named("tanh"))
}

fn b_sigmoid(v) {
  return single(vectors.SIGMOID, v, named("sigmoid"))
}

fn b_relu(v) {
  return single(vectors.RELU, v, named("relu"))
}

fn single(what, v, name) {
  if core.is_number(v) {
    if ROOM == 0 {
      begin()
    }
    a = operand(v, LEFT)
    each(what, RIGHT + HEADER, a + HEADER, 1)
    return core.pack(load(RIGHT + HEADER))
  }
  m = as_matrix(v)
  if m == 0 {
    core.fail_arg(1, name, said("a number, a vector or a matrix"), v)
  }
  return apply(what, m, m != v)
}

fn b_sin(v) {
  if is_matrix(v) {
    return waves(v, vectors.SINE)
  }
  return numbers.b_sin(v)
}

fn b_cos(v) {
  if is_matrix(v) {
    return waves(v, vectors.COSINE)
  }
  return numbers.b_cos(v)
}

fn waves(m, what) {
  out = make(load32(m + 4), rows_of(m), columns_of(m))
  n = count_of(m)
  if each(what, out + HEADER, numbers_of(m), n) != 0 {
    # Large angles need more digits of pi.
    limit = bits(to_float(math.LARGE))
    for i in 0..<n {
      b = load(numbers_of(m) + 8 * i)
      if bit_and(b, vectors.ALL_BUT_SIGN) >= limit {
        if what == vectors.SINE {
          b = math.sin(b)
        } else {
          b = math.cos(b)
        }
        numbers.defined(b)
        store(out + HEADER + 8 * i, b)
      }
    }
  }
  return out
}

# For every row: numbers from 0 to 1 that add up to 1, the larger the larger
# the number was.
fn b_softmax(v) {
  m = want_matrix(v, 1, named("softmax"))
  out = make(load32(m + 4), rows_of(m), columns_of(m))
  n = columns_of(m)
  if n == 0 {
    return out
  }
  if NATIVE == 1 {
    if n < 2 * LONG and is_long(rows_of(m) * n) {
      in_rows(SOFTMAX, out + HEADER, m, 0, rows_of(m), n)
      return out
    }
  }
  for i in 0..<rows_of(m) {
    x = numbers_of(m) + 8 * n * i
    into = out + HEADER + 8 * n * i
    # Less the largest one, e^x is never too large.
    fill_8(RIGHT + HEADER, extreme(vectors.LARGER, x, n))
    pairs(vectors.SUBTRACT, into, x, 8, RIGHT + HEADER, 0, n)
    each(vectors.EXP, into, into, n)
    fill_8(RIGHT + HEADER, total(into, n))
    pairs(vectors.DIVIDE, into, into, 8, RIGHT + HEADER, 0, n)
  }
  return out
}

# The same for one row, for a thread that has this `room`.
fn softmax_row(into, x, n, room) {
  same = room + 256
  fill_8(same, vectors.extreme(vectors.LARGER, x, n, room))
  vectors.pairs(vectors.SUBTRACT, into, x, 8, same, 0, n, room)
  vectors.each(vectors.EXP, into, into, n, room)
  fill_8(same, vectors.total(into, n, room))
  vectors.pairs(vectors.DIVIDE, into, into, 8, same, 0, n, room)
}

# ---------------------------------------------------------------- one number for many

fn sum(m) {
  return core.pack(total(numbers_of(m), count_of(m)))
}

fn average(m) {
  n = count_of(m)
  if n == 0 {
    core.fail(said("math"), said("cannot average an empty list"), 0)
  }
  s = total(numbers_of(m), n)
  return core.pack(bits(as_float(s) / to_float(n)))
}

fn largest(m) {
  if count_of(m) == 0 {
    core.fail(said("index"), said("cannot take the maximum of an empty list"), 0)
  }
  return core.pack(extreme(vectors.LARGER, numbers_of(m), count_of(m)))
}

fn smallest(m) {
  if count_of(m) == 0 {
    core.fail(said("index"), said("cannot take the minimum of an empty list"), 0)
  }
  return core.pack(extreme(vectors.SMALLER, numbers_of(m), count_of(m)))
}

fn b_row_sums(v) {
  m = want_matrix(v, 1, named("row_sums"))
  n = columns_of(m)
  out = make(1, 1, rows_of(m))
  for i in 0..<rows_of(m) {
    store(out + HEADER + 8 * i, total(numbers_of(m) + 8 * n * i, n))
  }
  return out
}

fn b_column_sums(v) {
  m = want_matrix(v, 1, named("column_sums"))
  n = columns_of(m)
  out = make_zeros(1, 1, n)
  for i in 0..<rows_of(m) {
    pairs(vectors.ADD, out + HEADER, out + HEADER, 8, numbers_of(m) + 8 * n * i, 8, n)
  }
  return out
}

# Where the largest number is, from 1; for a matrix, in every row.
fn b_index_of_max(v) {
  m = want_matrix(v, 1, named("index_of_max"))
  n = columns_of(m)
  if n == 0 {
    core.fail(said("index"), said("cannot take the maximum of an empty list"), 0)
  }
  if is_vector(m) {
    return core.small(place_of_max(numbers_of(m), n))
  }
  l = core.list_new(rows_of(m))
  for i in 0..<rows_of(m) {
    core.lpush(l, core.small(place_of_max(numbers_of(m) + 8 * n * i, n)))
  }
  return l
}

fn place_of_max(p, n) {
  best = extreme(vectors.LARGER, p, n)
  for i in 0..<n {
    if load_float(p + 8 * i) == as_float(best) {
      return i + 1
    }
  }
  return 1
}

# ---------------------------------------------------------------- shapes

# [rows, columns], or [n] for a vector.
fn b_shape(v) {
  m = want_matrix(v, 1, named("shape"))
  l = core.list_new(2)
  if not is_vector(m) {
    core.lpush(l, core.small(rows_of(m)))
  }
  core.lpush(l, core.small(columns_of(m)))
  return l
}

fn b_reshape(v, rows, columns) {
  m = want_matrix(v, 1, named("reshape"))
  rows = want_size(rows)
  columns = want_size(columns)
  if rows * columns != count_of(m) {
    t = said("a matrix with \{} numbers cannot become one of \{} × \{}")
    many = core.int_text(count_of(m))
    core.fail(said("type"), core.say3(t, many, core.int_text(rows), core.int_text(columns)), 0)
  }
  out = make(2, rows, columns)
  mem_copy(out + HEADER, numbers_of(m), 8 * rows * columns)
  return out
}

# Rows become columns. A vector becomes a matrix with one column.
fn b_transpose(v) {
  m = want_matrix(v, 1, named("transpose"))
  rows = rows_of(m)
  columns = columns_of(m)
  out = make(2, columns, rows)
  into = out + HEADER
  from = numbers_of(m)
  # In squares of 8 by 8: they stay in the processor's cache.
  i = 0
  while i < rows {
    i_stop = core.least(i + 8, rows)
    j = 0
    while j < columns {
      j_stop = core.least(j + 8, columns)
      for k in i..<i_stop {
        p = from + 8 * (columns * k + j)
        q = into + 8 * (rows * j + k)
        for l in j..<j_stop {
          store(q, load(p))
          p += 8
          q += 8 * rows
        }
      }
      j = j_stop
    }
    i = i_stop
  }
  return out
}

fn b_column(v, j) {
  m = want_matrix(v, 1, named("column"))
  k = core.position(j, columns_of(m))
  out = make(1, 1, rows_of(m))
  for i in 0..<rows_of(m) {
    store(out + HEADER + 8 * i, load(numbers_of(m) + 8 * (columns_of(m) * i + k)))
  }
  return out
}

# ---------------------------------------------------------------- products

var PRODUCT_ROOM = 0
var PRODUCT_SIZE = 0
# What the threads of a product need to know: see make_product.
var WORK = 0
# A thread more for every so many steps (n m p) of a product. The tests also
# run with 1.
let WORTH = 1000000

# x @ y. `turned` has 1 for the transposed of x, and 2 for that of y.
# A vector is a row on the left and a column on the right.
fn op_product(x, y, turned) {
  turned = core.untag(turned)
  if bit_and(turned, 1) != 0 {
    want_matrix(x, 1, named("transpose"))
  }
  if bit_and(turned, 2) != 0 {
    want_matrix(y, 1, named("transpose"))
  }
  a = as_matrix(x)
  b = as_matrix(y)
  if a == 0 or b == 0 {
    core.fail_pair(said("\{} and \{} cannot be multiplied with @"), x, y)
  }
  # n × m times m × p.
  n = rows_of(a)
  m = columns_of(a)
  a_row = 8 * m
  a_next = 8
  if bit_and(turned, 1) != 0 {
    n = m
    m = rows_of(a)
    a_row = 8
    a_next = 8 * n
  }
  k = rows_of(b)
  p = columns_of(b)
  b_row = 8 * p
  b_next = 8
  is_row = is_vector(a) and bit_and(turned, 1) == 0
  is_column = is_vector(b) and bit_and(turned, 2) == 0
  if bit_and(turned, 2) != 0 or is_column {
    p = k
    k = columns_of(b)
    b_next = b_row
    b_row = 8
  }
  if m != k {
    fail_product(m, k)
  }
  # Whether nothing else needs x or y.
  again = shift_right(turned, 2)
  if is_row and is_column {
    out = core.pack(dot(numbers_of(a), numbers_of(b), m))
    leave_both(x, y, a, b, out, again)
    return out
  }
  out = 0
  if is_row or is_column {
    # One of n and p is 1.
    out = make(1, 1, n * p)
  } else {
    out = make(2, n, p)
  }
  if m == 0 {
    mem_fill(out + HEADER, 0, 8 * n * p)
  } else {
    make_product(n, m, p, numbers_of(a), a_row, a_next, numbers_of(b), b_row, b_next, out + HEADER)
  }
  leave_both(x, y, a, b, out, again)
  return out
}

# See vectors.product for what these numbers are.
fn product(n, m, p, a, a_row, a_next, b, b_row, b_next, c, c_row, room) {
  if p <= 8 and a_next == 8 and b_row == 8 {
    # Every number of the result by itself. The rows of A, and here also the
    # columns of B, have their numbers side by side.
    for i in 0..<n {
      for j in 0..<p {
        store(c + c_row * i + 8 * j, vectors.dot(a + a_row * i, b + b_next * j, m, room))
      }
    }
  } else if n < 4 and b_next == 8 {
    for i in 0..<n {
      mem_fill(c + c_row * i, 0, 8 * p)
      vectors.add_rows(c + c_row * i, p, a + a_row * i, a_next, b, b_row, m)
    }
  } else {
    vectors.product(n, m, p, a, a_row, a_next, b, b_row, b_next, c, c_row, room)
  }
}

# Large products are made by several threads. Each part is some columns of
# the result, or some rows if it has few columns.
fn make_product(n, m, p, a, a_row, a_next, b, b_row, b_next, c) {
  threads = 1
  if NATIVE == 1 {
    if n * m * p >= 2 * WORTH {
      threads = linux.threads(n * m * p / WORTH)
    }
  }
  size = bit_and(vectors.space_for(n, m, p, a_next != 8) + 63, -64)
  if threads == 1 {
    product_room(size)
    product(n, m, p, a, a_row, a_next, b, b_row, b_next, c, 8 * p, PRODUCT_ROOM)
    return 0
  }
  if NATIVE == 1 {
    product_room(size * linux.THREADS)
    # How many rows or columns belong together, how many such units there
    # are, and into how many parts they go: more than there are threads,
    # unless each part would have to copy the same large matrix.
    by_rows = 0
    unit = vectors.panel(p)
    units = (p + unit - 1) / unit
    parts = threads
    if units < 2 * threads and n > p {
      by_rows = 1
      unit = vectors.kernel_rows()
      units = (n + unit - 1) / unit
      if m * p <= vectors.SMALL {
        parts = 3 * threads
      }
    } else if a_next == 8 {
      parts = 3 * threads
    }
    parts = least(parts, units)
    make_work()
    store(WORK, n)
    store(WORK + 8, m)
    store(WORK + 16, p)
    store(WORK + 24, a)
    store(WORK + 32, a_row)
    store(WORK + 40, a_next)
    store(WORK + 48, b)
    store(WORK + 56, b_row)
    store(WORK + 64, b_next)
    store(WORK + 72, c)
    store(WORK + 80, parts)
    store(WORK + 88, size)
    store(WORK + 96, unit)
    store(WORK + 104, units)
    store(WORK + 112, by_rows)
    linux.together(place_in_table(product_part), parts, threads)
  }
  return 0
}

fn product_room(size) {
  if size > PRODUCT_SIZE {
    PRODUCT_SIZE = 2 * size
    PRODUCT_ROOM = bit_and(core.alloc_plain(PRODUCT_SIZE + 64) + 63, -64)
  }
}

fn product_part(i, k) {
  n = load(WORK)
  p = load(WORK + 16)
  a = load(WORK + 24)
  a_row = load(WORK + 32)
  b = load(WORK + 48)
  b_next = load(WORK + 64)
  c = load(WORK + 72)
  c_row = 8 * p
  parts = load(WORK + 80)
  # From which column or row to which.
  unit = load(WORK + 96)
  units = load(WORK + 104)
  start = units * i / parts * unit
  stop = units * (i + 1) / parts * unit
  if load(WORK + 112) == 1 {
    n = least(stop, n) - start
    a += a_row * start
    c += c_row * start
  } else {
    p = least(stop, p) - start
    b += b_next * start
    c += 8 * start
  }
  room = PRODUCT_ROOM + load(WORK + 88) * k
  product(n, load(WORK + 8), p, a, a_row, load(WORK + 40), b, load(WORK + 56), b_next, c, c_row, room)
}

# ---------------------------------------------------------------- long vectors

# The functions of vectors.os for a whole vector. Long ones are cut into
# pieces, and several threads work on them.
let PAIRS = 1
let EACH = 2
let TOTAL = 3
let DOT = 4
let EXTREME = 5
# In the place of one of the ways of vectors.pairs: see in_rows.
let SOFTMAX = 100
# A thread more for every so many numbers. The tests also run with 1.
let LONG = 16384
# The most pieces, and how many numbers a piece has at least.
let PIECES = 64
let PIECE = 4096

fn pairs(what, out, x, dx, y, dy, n) {
  if NATIVE == 1 {
    if is_long(n) {
      return or_all(in_pieces(PAIRS, what, out, x, dx, y, dy, n))
    }
  }
  return vectors.pairs(what, out, x, dx, y, dy, n, ROOM)
}

fn each(what, out, x, n) {
  if NATIVE == 1 {
    if is_long(n) {
      return or_all(in_pieces(EACH, what, out, x, 8, 0, 0, n))
    }
  }
  return vectors.each(what, out, x, n, ROOM)
}

fn total(x, n) {
  if NATIVE == 1 {
    if is_long(n) {
      return sum_all(in_pieces(TOTAL, 0, 0, x, 8, 0, 0, n))
    }
  }
  return vectors.total(x, n, ROOM)
}

fn dot(x, y, n) {
  if NATIVE == 1 {
    if is_long(n) {
      return sum_all(in_pieces(DOT, 0, 0, x, 8, y, 8, n))
    }
  }
  return vectors.dot(x, y, n, ROOM)
}

fn extreme(what, x, n) {
  if NATIVE == 1 {
    if is_long(n) {
      found = in_pieces(EXTREME, what, 0, x, 8, 0, 0, n)
      return vectors.extreme(what, RESULTS, found, ROOM)
    }
  }
  return vectors.extreme(what, x, n, ROOM)
}

# What the pieces of a long vector gave. And for each thread 512 bytes of
# memory of its own: 256 are the `room` of vectors.os, and then there is
# space for two numbers, 8 times each.
var RESULTS = 0
var ROOMS = 0

fn make_work() {
  if WORK == 0 {
    WORK = core.alloc(8 * 16)
    RESULTS = bit_and(core.alloc_plain(8 * PIECES + 64) + 63, -64)
    ROOMS = bit_and(core.alloc_plain(512 * linux.ROOM_FOR_THREADS + 64) + 63, -64)
  }
}

# Whether n numbers are enough for several threads.
fn is_long(n) {
  if n >= 2 * LONG and n > 2 * PIECE {
    return linux.threads(n / LONG) > 1
  }
  return false
}

# Does it, and returns how many results there are.
fn in_pieces(kind, what, out, x, dx, y, dy, n) {
  # Halves of halves: `depth` says how often it is cut.
  depth = 0
  pieces = 1
  while pieces < PIECES and shift_right(n, depth) > 2 * PIECE {
    depth += 1
    pieces += pieces
  }
  make_work()
  store(WORK, kind)
  store(WORK + 8, what)
  store(WORK + 16, out)
  store(WORK + 24, x)
  store(WORK + 32, dx)
  store(WORK + 40, y)
  store(WORK + 48, dy)
  store(WORK + 56, n)
  store(WORK + 64, depth)
  linux.together(place_in_table(some_piece), pieces, linux.threads(n / LONG))
  return pieces
}

fn some_piece(i, k) {
  kind = load(WORK)
  what = load(WORK + 8)
  out = load(WORK + 16)
  x = load(WORK + 24)
  dx = load(WORK + 32)
  y = load(WORK + 40)
  dy = load(WORK + 48)
  n = load(WORK + 56)
  room = ROOMS + 512 * k
  # vectors.total and vectors.dot add the sums of halves, and cut there. The
  # sum is the same to the last bit if these are the same halves.
  unit = 32
  if kind == TOTAL {
    unit = 16
  }
  start = 0
  level = load(WORK + 64)
  while level > 0 {
    level -= 1
    half = bit_and(shift_right(n, 1) + unit - 1, -unit)
    if bit_and(shift_right(i, level), 1) == 0 {
      n = half
    } else {
      start += half
      n -= half
    }
  }
  found = 0
  if kind == PAIRS {
    found = vectors.pairs(what, out + 8 * start, x + dx * start, dx, y + dy * start, dy, n, room)
  } else if kind == EACH {
    found = vectors.each(what, out + 8 * start, x + 8 * start, n, room)
  } else if kind == TOTAL {
    found = vectors.total(x + 8 * start, n, room)
  } else if kind == DOT {
    found = vectors.dot(x + 8 * start, y + 8 * start, n, room)
  } else {
    found = vectors.extreme(what, x + 8 * start, n, room)
  }
  store(RESULTS + 8 * i, found)
}

# The same for work that goes row by row: see `combine` and b_softmax.
fn in_rows(what, out, a, b, rows, columns) {
  parts = least(least(rows * columns / PIECE, rows), PIECES)
  make_work()
  store(WORK, what)
  store(WORK + 8, out)
  store(WORK + 16, a)
  store(WORK + 24, b)
  store(WORK + 32, rows)
  store(WORK + 40, columns)
  store(WORK + 48, parts)
  linux.together(place_in_table(some_rows), parts, linux.threads(rows * columns / LONG))
  return parts
}

fn some_rows(part, k) {
  what = load(WORK)
  a = load(WORK + 16)
  b = load(WORK + 24)
  rows = load(WORK + 32)
  columns = load(WORK + 40)
  parts = load(WORK + 48)
  room = ROOMS + 512 * k
  bad = 0
  for i in rows * part / parts..<rows * (part + 1) / parts {
    out = load(WORK + 8) + 8 * columns * i
    if what == SOFTMAX {
      softmax_row(out, numbers_of(a) + 8 * columns * i, columns, room)
    } else {
      p = row_for(a, i, columns, room + 256)
      q = row_for(b, i, columns, room + 320)
      dx = step_of(a, columns)
      dy = step_of(b, columns)
      bad = bit_or(bad, vectors.pairs(what, out, p, dx, q, dy, columns, room))
    }
  }
  store(RESULTS + 8 * part, bad)
}

# Whether one of n results is not 0.
fn or_all(n) {
  found = 0
  for i in 0..<n {
    found = bit_or(found, load(RESULTS + 8 * i))
  }
  return found
}

# The sum of the results: of each two neighbours first, then of these sums,
# and so on.
fn sum_all(n) {
  while n > 1 {
    n = shift_right(n, 1)
    for i in 0..<n {
      p = RESULTS + 16 * i
      store_float(RESULTS + 8 * i, load_float(p) + load_float(p + 8))
    }
  }
  return load(RESULTS)
}

fn least(x, y) {
  if x < y {
    return x
  }
  return y
}

fn fail_product(m, k) {
  t = said("for @ the left side must have as many columns as the right side has rows (\{} and \{})")
  core.fail(said("type"), core.say2(t, core.int_text(m), core.int_text(k)), 0)
}

fn b_dot(x, y) {
  a = want_matrix(x, 1, named("dot"))
  b = want_matrix(y, 2, named("dot"))
  if count_of(a) != count_of(b) {
    fail_sizes(a, b)
  }
  return core.pack(dot(numbers_of(a), numbers_of(b), count_of(a)))
}

# ---------------------------------------------------------------- as a list

# The rows, or the numbers of a vector.
fn items(m) {
  n = length(m)
  l = core.list_new(n)
  for i in 0..<n {
    core.lpush(l, item(m, i))
  }
  return l
}

# Item i, from 0. A row is still part of the matrix.
fn item(m, i) {
  if is_vector(m) {
    return core.pack(load(numbers_of(m) + 8 * i))
  }
  v = core.alloc(HEADER)
  store32(v, T_MATRIX)
  store32(v + 4, 1)
  store(v + 8, 1)
  store(v + 16, columns_of(m))
  store(v + 24, numbers_of(m) + 8 * columns_of(m) * i)
  store(v + 32, owner(m))
  return v
}

fn owner(m) {
  if is_whole(m) {
    return m
  }
  return load(m + 32)
}

# m[i], or m[2..3]: a copy.
fn index(m, i) {
  if core.is_obj(i, core.T_RANGE) {
    start = core.slice(i, length(m))
    n = core.SLICE_N
    size = 1
    if is_vector(m) {
      out = make(1, 1, n)
    } else {
      size = columns_of(m)
      out = make(2, n, size)
    }
    mem_copy(out + HEADER, numbers_of(m) + 8 * size * start, 8 * size * n)
    return out
  }
  return item(m, core.position(i, length(m)))
}

# In m[i][j] and m[i][j] = v, what m[i] is for is only to stop if there is no
# row i.
fn look_at_row(m, i) {
  if not core.is_obj(i, core.T_RANGE) {
    core.position(i, length(m))
  }
  return core.MISSING
}

# m[i][j].
fn index_two(m, i, j) {
  if is_vector(m) {
    return core.op_index(index(m, i), j)
  }
  if core.is_obj(i, core.T_RANGE) or core.is_obj(j, core.T_RANGE) {
    return index(index(m, i), j)
  }
  i = core.position(i, rows_of(m))
  j = core.position(j, columns_of(m))
  return core.pack(load(numbers_of(m) + 8 * (columns_of(m) * i + j)))
}

fn set_index(m, i, v) {
  k = core.position(i, length(m))
  if is_vector(m) {
    store(numbers_of(m) + 8 * k, want_number(v))
    return 0
  }
  n = columns_of(m)
  if core.is_number(v) {
    into = numbers_of(m) + 8 * n * k
    for j in 0..<n {
      store(into + 8 * j, want_number(v))
    }
    return 0
  }
  row = as_matrix(v)
  if row == 0 {
    core.fail_kind(said("a matrix holds numbers (not a \{})"), v)
  }
  if count_of(row) != n {
    core.fail(said("type"), said("all rows of a matrix must have the same length"), 0)
  }
  mem_copy(numbers_of(m) + 8 * n * k, numbers_of(row), 8 * n)
  return 0
}

fn set_index_two(m, i, j, v) {
  if is_vector(m) or core.is_obj(i, core.T_RANGE) {
    core.op_set_index(index(m, i), j, v)
    return 0
  }
  i = core.position(i, rows_of(m))
  j = core.position(j, columns_of(m))
  store(numbers_of(m) + 8 * (columns_of(m) * i + j), want_number(v))
  return 0
}

fn contains(m, x) {
  if core.is_number(x) {
    b = numbers.bits_of(x)
    for i in 0..<count_of(m) {
      if load_float(numbers_of(m) + 8 * i) == as_float(b) {
        return true
      }
    }
  }
  return false
}

# Lists and matrices with the same numbers in the same places are equal.
fn equal(x, y) {
  if not (is_matrix(x) or core.is_list(x) or core.is_obj(x, core.T_RANGE)) {
    return false
  }
  if not (is_matrix(y) or core.is_list(y) or core.is_obj(y, core.T_RANGE)) {
    return false
  }
  if not is_matrix(x) {
    return core.equal(x, items(y))
  }
  if not is_matrix(y) {
    return core.equal(items(x), y)
  }
  if is_vector(x) != is_vector(y) or rows_of(x) != rows_of(y) or columns_of(x) != columns_of(y) {
    return false
  }
  for i in 0..<count_of(x) {
    if load_float(numbers_of(x) + 8 * i) != load_float(numbers_of(y) + 8 * i) {
      return false
    }
  }
  return true
}

# ---------------------------------------------------------------- showing them

# Like a list; of long ones only the ends.
let MOST_SHOWN = 1000
let SHOWN_AT_ENDS = 3

fn sb_matrix(sb, m) {
  if is_vector(m) {
    sb_row(sb, numbers_of(m), columns_of(m), columns_of(m) > MOST_SHOWN)
    return 0
  }
  is_long = count_of(m) > MOST_SHOWN
  core.sb_char(sb, 91)
  n = rows_of(m)
  i = 0
  while i < n {
    if i > 0 {
      core.sb_text(sb, ", ")
    }
    if is_long and i == SHOWN_AT_ENDS and n > 2 * SHOWN_AT_ENDS {
      core.sb_text(sb, "…, ")
      i = n - SHOWN_AT_ENDS
    }
    sb_row(sb, numbers_of(m) + 8 * columns_of(m) * i, columns_of(m), is_long)
    i += 1
  }
  core.sb_char(sb, 93)
}

fn sb_row(sb, p, n, is_long) {
  core.sb_char(sb, 91)
  i = 0
  while i < n {
    if i > 0 {
      core.sb_text(sb, ", ")
    }
    if is_long and i == SHOWN_AT_ENDS and n > 2 * SHOWN_AT_ENDS {
      core.sb_text(sb, "…, ")
      i = n - SHOWN_AT_ENDS
    }
    numbers.show_approx(sb, load(p + 8 * i))
    i += 1
  }
  core.sb_char(sb, 93)
}
