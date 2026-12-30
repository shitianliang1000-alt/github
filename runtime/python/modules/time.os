# raw
# Python's module time.

import "../../c/start" as cstart
import "../../c/time" as ctime
import "../../calendar"
import "../../core"
import "../arith"
import "../../big"
import "../codecs"
import "../errors"
import "../kinds"
import "../lists"
import "../ops"
import "../signals"
import "../texts"
import "../types"
import "records"
import "strptime" as reader

let BILLION = 1000000000

# What the clock number `which` shows, in billionths of a second.
fn clock(which) {
  if CLOCK == 0 {
    CLOCK = core.alloc(16)
    if cstart.ERRNO == 0 {
      cstart.ERRNO = core.alloc(8)
    }
  }
  system(228, which, real(CLOCK))
  return load(CLOCK) * BILLION + load(CLOCK + 8)
}

var CLOCK = 0

fn in_seconds(n) {
  return core.pack(bits(to_float(n) / 1000000000))
}

fn time() {
  return in_seconds(clock(0))
}

fn time_ns() {
  return core.small(clock(0))
}

fn perf_counter() {
  return in_seconds(clock(1))
}

fn perf_counter_ns() {
  return core.small(clock(1))
}

fn process_time() {
  return in_seconds(clock(2))
}

fn process_time_ns() {
  return core.small(clock(2))
}

fn sleep(seconds) {
  n = 0
  if core.is_float(seconds) {
    b = arith.point(seconds)
    if arith.is_nan(b) {
      errors.value_error("Invalid value NaN (not a number)")
    }
    x = as_float(b)
    if x > 9e9 {
      errors.fail(kinds.OVERFLOW_ERROR, "timestamp too large to convert to C PyTime_t")
    }
    n = truncate(x * 1000000000)
    if x > 0 and to_float(n) < x * 1000000000 {
      n += 1
    }
    if x < 0 {
      n = -1
    }
  } else {
    v = ops.index(seconds)
    if bit_and(v, 1) == 0 or core.untag(v) > 9000000000 {
      if arith.compare(v, kinds.ZERO) > 0 {
        errors.fail(kinds.OVERFLOW_ERROR, "timestamp too large to convert to C PyTime_t")
      }
    }
    if arith.compare(v, kinds.ZERO) < 0 {
      n = -1
    } else {
      n = core.untag(v) * BILLION
    }
  }
  if n < 0 {
    errors.value_error("sleep length must be non-negative")
  }
  core.out_flush()
  if signals.SLEEP != 0 {
    call_table(signals.SLEEP, n)
    return kinds.NONE
  }
  p = core.alloc(16)
  end = clock(1) + n
  while n > 0 {
    store(p, n / BILLION)
    store(p + 8, n mod BILLION)
    if system(35, real(p), 0) == 0 {
      break
    }
    # Something has come between.
    signals.look()
    n = end - clock(1)
  }
  return kinds.NONE
}

# ---------------------------------------------------------------- times with parts

# A struct_time from one of C (../../c/time.os).
fn from_c(p) {
  t = errors.tuple(11)
  store32(t + 4, 9)
  store(t + 8, core.small(load32_s(p + 20) + 1900))
  store(t + 16, core.small(load32(p + 16) + 1))
  store(t + 24, core.small(load32(p + 12)))
  store(t + 32, core.small(load32(p + 8)))
  store(t + 40, core.small(load32(p + 4)))
  store(t + 48, core.small(load32(p)))
  store(t + 56, core.small((load32(p + 24) + 6) mod 7))
  store(t + 64, core.small(load32(p + 28) + 1))
  store(t + 72, core.small(load32(p + 32)))
  store(t + 80, c_name(load(p + 48)))
  store(t + 88, core.small(load(p + 40)))
  return records.make(kinds.STRUCT_TIME_TYPE, t)
}

fn c_name(p) {
  if p == 0 {
    return kinds.NONE
  }
  n = 0
  while load8(p + n) != 0 {
    n += 1
  }
  return core.utf8_decode(p, n, false)
}

# The moment that an argument says, in seconds.
fn moment(v) {
  if v == kinds.MISSING or v == kinds.NONE {
    return core.floor_div(clock(0), BILLION)
  }
  n = 0
  if core.is_float(v) {
    b = arith.point(v)
    if arith.is_nan(b) {
      errors.value_error("Invalid value NaN (not a number)")
    }
    if arith.is_infinite(b) {
      out_of_range()
    }
    n = arith.floored(b)
  } else {
    n = ops.index(v)
  }
  if bit_and(n, 1) == 0 or core.untag(n) > 67767976233532799 or core.untag(n) < -67768040609740800 {
    out_of_range()
  }
  return core.untag(n)
}

fn out_of_range() {
  errors.fail(kinds.OVERFLOW_ERROR, "timestamp out of range for platform time_t")
}

fn gmtime(v) {
  t = moment(v)
  return from_c(calendar.split_time(t, 0, 0, cstart.c_text("GMT"), core.alloc(calendar.TM_SIZE)))
}

fn localtime(v) {
  return from_c(local_parts(moment(v)))
}

fn local_parts(t) {
  ctime.local_offset(t)
  return calendar.split_time(t, calendar.AHEAD, calendar.IS_SUMMER, calendar.ZONE, core.alloc(calendar.TM_SIZE))
}

# The other way round: `name` is the function that wants it.
fn to_c(v, name) {
  x = types.inside(v)
  if types.kind(x) != kinds.TUPLE {
    errors.type_error("Tuple or struct_time argument required")
  }
  if load32(x + 4) != 9 {
    errors.fail3(kinds.TYPE_ERROR, name, "(): illegal time tuple argument", "")
  }
  p = core.alloc(calendar.TM_SIZE)
  store32(p + 20, part(x, 0) - 1900)
  store32(p + 16, part(x, 1) - 1)
  store32(p + 12, part(x, 2))
  store32(p + 8, part(x, 3))
  store32(p + 4, part(x, 4))
  store32(p, part(x, 5))
  store32(p + 24, (part(x, 6) + 1) mod 7)
  store32(p + 28, part(x, 7) - 1)
  store32(p + 32, part(x, 8))
  store(p + 40, 0)
  store(p + 48, 0)
  if types.is_a(v, kinds.STRUCT_TIME_TYPE) and load(x + 80) != kinds.NONE {
    # Its own zone.
    store(p + 48, cstart.c_text(texts.plain(load(x + 80))))
    if load(x + 88) != kinds.NONE {
      store(p + 40, ops.plain(load(x + 88)))
    }
  } else {
    ctime.local_offset(0)
    store(p + 40, calendar.AHEAD)
    store(p + 48, calendar.ZONE)
  }
  return p
}

fn part(t, i) {
  n = ops.plain(ops.index(load(t + 8 + 8 * i)))
  if n > 2147483647 {
    errors.fail(kinds.OVERFLOW_ERROR, "Python int too large to convert to C int")
  }
  if n < -2147483648 {
    errors.fail(kinds.OVERFLOW_ERROR, "Python int too small to convert to C int")
  }
  return n
}

fn mktime(v) {
  p = to_c(v, "mktime")
  return core.pack(bits(to_float(ctime.c_mktime(p))))
}

# Whether the parts are ones that can be written.
fn check(p) {
  if load32_s(p + 16) == -1 {
    store32(p + 16, 0)
  }
  if load32(p + 16) > 11 {
    errors.value_error("month out of range")
  }
  if load32_s(p + 12) == 0 {
    store32(p + 12, 1)
  }
  if load32(p + 12) > 31 {
    errors.value_error("day of month out of range")
  }
  if load32(p + 8) > 23 {
    errors.value_error("hour out of range")
  }
  if load32(p + 4) > 59 {
    errors.value_error("minute out of range")
  }
  if load32(p) > 61 {
    errors.value_error("seconds out of range")
  }
  if load32_s(p + 24) < 0 {
    errors.value_error("day of week out of range")
  }
  if load32_s(p + 28) == -1 {
    store32(p + 28, 0)
  }
  if load32(p + 28) > 365 {
    errors.value_error("day of year out of range")
  }
}

fn strftime(format, v) {
  if not texts.is_text(types.inside(format)) {
    errors.fail_for("strftime() argument 1 must be str, not ", format, "")
  }
  p = 0
  if v == kinds.MISSING or v == kinds.NONE {
    p = local_parts(moment(kinds.NONE))
  } else {
    p = to_c(v, "strftime")
    check(p)
  }
  return formatted(texts.plain(types.inside(format)), p)
}

# The text for a time of C.
fn formatted(format, p) {
  bytes = core.utf8_encode(format)
  n = core.BYTES
  f = core.alloc(n + 1)
  mem_copy(f, bytes, n)
  store8(f + n, 0)
  if n == 0 {
    return ""
  }
  size = 256 + 16 * n
  into = core.alloc(size)
  k = ctime.c_strftime(into, size, f, p)
  return core.utf8_decode(into, k, false)
}

fn asctime(v) {
  p = 0
  if v == kinds.MISSING or v == kinds.NONE {
    p = local_parts(moment(kinds.NONE))
  } else {
    p = to_c(v, "asctime")
    check(p)
  }
  return formatted("%a %b %e %H:%M:%S %Y", p)
}

fn b_ctime(v) {
  return formatted("%a %b %e %H:%M:%S %Y", local_parts(moment(v)))
}

fn b_strptime(t, format) {
  if not texts.is_text(types.inside(t)) {
    wrong_kind(0, t)
  }
  if format == kinds.MISSING {
    format = "%a %b %d %H:%M:%S %Y"
  }
  if not texts.is_text(types.inside(format)) {
    wrong_kind(1, format)
  }
  reader.read(texts.plain(types.inside(t)), texts.plain(types.inside(format)))
  r = errors.tuple(11)
  store32(r + 4, 9)
  store(r + 8, core.small(reader.YEAR))
  store(r + 16, core.small(reader.MONTH))
  store(r + 24, core.small(reader.DAY))
  store(r + 32, core.small(reader.HOUR))
  store(r + 40, core.small(reader.MINUTE))
  store(r + 48, core.small(reader.SECOND))
  store(r + 56, core.small(reader.WEEKDAY))
  store(r + 64, core.small(reader.YDAY))
  store(r + 72, core.small(reader.SUMMER))
  store(r + 80, kinds.NONE)
  if reader.ZONE != 0 {
    store(r + 80, reader.ZONE)
  }
  store(r + 88, kinds.NONE)
  if reader.AHEAD != reader.NOT_GIVEN {
    store(r + 88, core.small(reader.AHEAD))
  }
  return records.make(kinds.STRUCT_TIME_TYPE, r)
}

# The parts that datetime.strptime needs: year to second, millionths, the
# offset of the zone in seconds and millionths, or None, and its name.
fn parts_of(t, format) {
  if not texts.is_text(types.inside(t)) {
    errors.fail_for("strptime() argument 1 must be str, not ", t, "")
  }
  if not texts.is_text(types.inside(format)) {
    errors.fail_for("strptime() argument 2 must be str, not ", format, "")
  }
  reader.read(texts.plain(types.inside(t)), texts.plain(types.inside(format)))
  r = errors.tuple(10)
  store(r + 8, core.small(reader.YEAR))
  store(r + 16, core.small(reader.MONTH))
  store(r + 24, core.small(reader.DAY))
  store(r + 32, core.small(reader.HOUR))
  store(r + 40, core.small(reader.MINUTE))
  store(r + 48, core.small(reader.SECOND))
  store(r + 56, core.small(reader.FRACTION))
  store(r + 64, kinds.NONE)
  store(r + 72, core.small(reader.MORE))
  if reader.AHEAD != reader.NOT_GIVEN {
    store(r + 64, core.small(reader.AHEAD))
  }
  store(r + 80, kinds.NONE)
  if reader.ZONE != 0 {
    store(r + 80, reader.ZONE)
  }
  return r
}

fn wrong_kind(i, v) {
  sb = core.sb_new()
  texts.add(sb, "strptime() argument ")
  core.sb_int(sb, i)
  texts.add(sb, " must be str, not <class '")
  texts.add(sb, types.name_of(v))
  texts.add(sb, "'>")
  errors.type_error(texts.done(sb))
}

# time.struct_time(…)
fn b_struct_time(v) {
  x = types.inside(v)
  if not (types.kind(x) == kinds.TUPLE or types.kind(x) == kinds.LIST) {
    if types.kind(v) == 0 {
      errors.type_error("constructor requires a sequence")
    }
    x = lists.to_tuple(v)
  }
  x = lists.to_tuple(x)
  n = load32(x + 4)
  if n < 9 or n > 11 {
    sb = core.sb_new()
    texts.add(sb, "time.struct_time() takes an at ")
    if n < 9 {
      texts.add(sb, "least 9")
    } else {
      texts.add(sb, "most 11")
    }
    texts.add(sb, "-sequence (")
    core.sb_int(sb, n)
    texts.add(sb, "-sequence given)")
    errors.type_error(texts.done(sb))
  }
  t = errors.tuple(11)
  store32(t + 4, 9)
  for i in 0..<11 {
    store(t + 8 + 8 * i, kinds.NONE)
    if i < n {
      store(t + 8 + 8 * i, load(x + 8 + 8 * i))
    }
  }
  return records.make(kinds.STRUCT_TIME_TYPE, t)
}

# ---------------------------------------------------------------- the zone

# The offsets in the middle of January and of July of this year.
fn zone(which) {
  now = core.floor_div(clock(0), BILLION)
  p = local_parts(now)
  year = load32_s(p + 20) + 1900
  t = calendar.day_number(year, 0, 15) * 86400
  if which == 1 {
    t = calendar.day_number(year, 6, 15) * 86400
  }
  ctime.local_offset(t)
  return calendar.AHEAD
}

fn timezone() {
  a = zone(0)
  b = zone(1)
  if b < a {
    a = b
  }
  return core.small(0 - a)
}

fn altzone() {
  a = zone(0)
  b = zone(1)
  if b > a {
    a = b
  }
  return core.small(0 - a)
}

fn daylight() {
  return core.small(zone(0) != zone(1))
}

fn tzname() {
  a = zone(0)
  first = c_name(calendar.ZONE)
  b = zone(1)
  second = c_name(calendar.ZONE)
  if b < a {
    return errors.tuple2(second, first)
  }
  return errors.tuple2(first, second)
}
