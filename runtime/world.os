# raw
# What a program gets from the world around it: what somebody types, chance,
# the time, and names of files. A program that uses none of this does not have
# this file. A WebAssembly module asks its host for the same things as an
# executable asks Linux, with the same numbers (host.os).

import "calendar"
import "core"
import "encodings"
import "numbers"
import "prelude"

let READ = 0
let SLEEP = 35
let CLOCK = 228
let CHANCE = 318
# Only hosts have these: ../host/osumium.mjs says what they do.
let NAMES = 1007
let APPEND = 1008

# ---------------------------------------------------------------- what somebody types

# What has been read: the part from NEXT to END is still to be used.
let TYPED_SIZE = 65536
var TYPED = 0
var NEXT = 0
var END = 0

# Reads on when all of it has been used. Returns whether there is more.
fn read_on() {
  if NEXT < END {
    return true
  }
  if TYPED == 0 {
    TYPED = core.alloc(TYPED_SIZE)
  }
  many = TYPED_SIZE
  if SESSION == 1 {
    # What comes after this line is for the next inputs.
    many = 1
  }
  n = system(READ, 0, real(TYPED), many)
  if n < 0 {
    n = 0
  }
  NEXT = TYPED
  END = TYPED + n
  return n > 0
}

# The next line, without its end; nil when there is none.
fn b_input() {
  core.out_flush()
  if not read_on() {
    return core.NIL
  }
  line = 0
  size = 0
  goes_on = 1
  while goes_on == 1 and read_on() {
    p = NEXT
    while p < END and load8(p) != 10 {
      p += 1
    }
    n = p - NEXT
    longer = core.alloc(size + n)
    mem_copy(longer, line, size)
    mem_copy(longer + size, NEXT, n)
    line = longer
    size += n
    NEXT = p
    if p < END {
      NEXT = p + 1
      goes_on = 0
    }
  }
  while size > 0 and load8(line + size - 1) == 13 {
    size -= 1
  }
  return encodings.line_of(line, size)
}

fn b_input_after(question) {
  core.out_text(core.show(question))
  return b_input()
}

# ---------------------------------------------------------------- chance

# The random numbers are others in each run.
var SEED = 0
var HAS_SEED = 0

fn next_random() {
  if HAS_SEED == 0 {
    HAS_SEED = 1
    p = core.alloc(8)
    system(CHANCE, real(p), 8, 0)
    SEED = load(p)
  }
  SEED += numbers.SEED_STEP
  return numbers.scrambled(SEED)
}

# A whole number from 0 up, below n: each is as likely as any other.
fn random_below(n) {
  # How many numbers of 64 bits are left when all others are dealt out evenly:
  # these do not count.
  left = remainder_u(0 - n, n)
  x = next_random()
  while below(x, left) {
    x = next_random()
  }
  return remainder_u(x, n)
}

fn b_random() {
  return core.pack(numbers.part_of_one(next_random()))
}

fn b_random_int(first, last) {
  a = core.want_int(first, 1, named("random_int"))
  b = core.want_int(last, 2, named("random_int"))
  if b < a {
    t = said("the range of \{} is reversed (\{} > \{})")
    t = core.say3(t, named("random_int"), core.int_text(a), core.int_text(b))
    core.fail(said("type"), t, 0)
  }
  return core.small(a + random_below(b - a + 1))
}

fn b_choice(xs) {
  if not (core.is_text(xs) or core.is_obj(xs, core.T_RANGE)) {
    core.want_list(core.as_list(xs), 1, named("choice"))
  }
  n = core.untag(core.b_len(xs))
  if n == 0 {
    core.fail(said("index"), said("cannot choose from an empty list"), 0)
  }
  return core.op_index(xs, core.small(random_below(n) + 1))
}

fn b_shuffle(xs) {
  core.want_list(xs, 1, named("shuffle"))
  n = core.llen(xs)
  while n > 1 {
    i = random_below(n)
    n -= 1
    v = core.lget(xs, n)
    core.lset(xs, n, core.lget(xs, i))
    core.lset(xs, i, v)
  }
  return core.NIL
}

# ---------------------------------------------------------------- the time

# Waits so many seconds, or as long as an amount of time says; never longer
# than a day.
fn b_sleep(time) {
  seconds = time
  if AMOUNTS == 1 {
    if core.is_amount(time) {
      seconds = amounts.in_seconds(time)
    }
  }
  if not core.is_number(seconds) {
    core.fail_arg(1, named("sleep"), said("a duration"), time)
  }
  core.out_flush()
  b = numbers.bits_of(seconds)
  if numbers.is_finite(b) and b > 0 {
    x = as_float(b)
    if x > to_float(calendar.DAY) {
      x = to_float(calendar.DAY)
    }
    p = core.alloc(16)
    n = truncate(x)
    store(p, n)
    store(p + 8, truncate((x - to_float(n)) * 1e9))
    # A signal ends it early: what is left is then at p.
    while system(SLEEP, real(p), real(p)) == -4 {
    }
  }
  return core.NIL
}

# The local time now: a list with the year, month, day, hour, minute and
# second, and the day of the week from 1 for Sunday.
fn rt_now() {
  p = core.alloc(calendar.TM_SIZE)
  system(CLOCK, 0, real(p))
  t = load(p)
  zone = 0
  if NATIVE == 1 {
    zone = linux.environment("TZ=")
  }
  calendar.local_offset(t, zone)
  calendar.split_time(t, calendar.AHEAD, calendar.IS_SUMMER, calendar.ZONE, p)
  l = core.list_new(7)
  core.lpush(l, core.small(load32(p + 20) + 1900))
  core.lpush(l, core.small(load32(p + 16) + 1))
  core.lpush(l, core.small(load32(p + 12)))
  core.lpush(l, core.small(load32(p + 8)))
  core.lpush(l, core.small(load32(p + 4)))
  core.lpush(l, core.small(load32(p)))
  core.lpush(l, core.small(load32(p + 24) + 1))
  return l
}

# ---------------------------------------------------------------- files

# The other functions for files are in core.os.
fn b_append_text(path, v) {
  core.want_text(path, 1, named("append_text"))
  data = core.utf8_encode(core.show(v))
  size = core.BYTES
  p = core.utf8_encode(path)
  if NATIVE == 1 {
    failed = linux.file_append(p, core.BYTES, data, size)
  } else {
    failed = system(APPEND, p, core.BYTES, data, size)
  }
  if failed < 0 {
    core.fail_file(path, failed, 2)
  }
  return core.NIL
}

fn b_list_files() {
  return b_list_files_in(".")
}

# The names of what is in a folder.
fn b_list_files_in(path) {
  core.want_text(path, 1, named("list_files"))
  p = core.utf8_encode(path)
  n = core.BYTES
  found = core.list_new(16)
  if NATIVE == 1 {
    failed = linux.names_in(p, n, found)
  } else {
    size = 65536
    room = core.alloc(size)
    failed = system(NAMES, p, n, room, size)
    if failed > size {
      size = failed
      room = core.alloc(size)
      failed = system(NAMES, p, n, room, size)
    }
    # Each has a 0 after it.
    at = room
    while at < room + failed {
      n = core.c_size(at)
      core.lpush(found, core.utf8_decode(at, n, 0))
      at += n + 1
    }
  }
  if failed < 0 {
    core.fail_file(path, failed, 1)
  }
  return prelude.sorted(found)
}
