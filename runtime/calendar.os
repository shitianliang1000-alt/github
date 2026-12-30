# raw
# Days, clocks and time zones, for programs in Osumium, Python and C alike. Days
# are counted from January 1, 1970, and moments in seconds from the start of
# that day in Greenwich.

import "core"

let DAY = 86400

# A moment in parts is what C calls a struct tm: numbers of 32 bits (second,
# minute, hour, day, month from 0, year since 1900, day of the week from Sunday
# as 0, day of the year from 0, summer time), then at +40 how many seconds the
# clock is ahead, and at +48 the name of the zone.
let TM_SIZE = 56

# ---------------------------------------------------------------- days

fn is_leap(year) {
  if year mod 4 != 0 {
    return 0
  }
  return year mod 100 != 0 or year mod 400 == 0
}

# The number of the day; the month counts from 0.
fn day_number(year, month, day) {
  year += core.floor_div(month, 12)
  month -= 12 * core.floor_div(month, 12)
  # Years that begin in March have their extra day at the end.
  month -= 2
  if month < 0 {
    month += 12
    year -= 1
  }
  era = core.floor_div(year, 400)
  y = year - 400 * era
  of_year = (153 * month + 2) / 5
  return era * 146097 + 365 * y + y / 4 - y / 100 + of_year + day - 1 - 719468
}

# The date of a day in one number: 512 * year + 32 * month + day. Here the
# month counts from 1.
fn date_of(days) {
  n = days + 719468
  era = core.floor_div(n, 146097)
  n -= era * 146097
  y = (n - n / 1460 + n / 36524 - n / 146096) / 365
  n -= 365 * y + y / 4 - y / 100
  m = (5 * n + 2) / 153
  day = n - (153 * m + 2) / 5 + 1
  year = y + 400 * era
  month = m + 3
  if month > 12 {
    month -= 12
    year += 1
  }
  return 512 * year + 32 * month + day
}

# How many days a month has, which counts from 1.
fn days_in(year, month) {
  return day_number(year, month, 1) - day_number(year, month - 1, 1)
}

# ---------------------------------------------------------------- the dates of Osumium

# What a program calls a date (T_DATE in core.os) has the number of a day,
# from January 1 of year 1 to December 31 of year 9999.

# These stand for a text that is no date, and for a date that does not exist.
let NO_DATE = 100000000
let NO_DAY = 100000001

# What the number just read was, and where the date just read ends.
var NUMBER = 0
var READ_TO = 0

fn char_at(t, i) {
  if i >= core.tlen(t) {
    return 0
  }
  return core.usual_char(core.tchar(t, i))
}

# Reads up to `most` digits from i on; the result is where they end.
fn read_digits(t, i, most) {
  NUMBER = 0
  stop = i + most
  while i < stop and core.is_digit(char_at(t, i)) {
    NUMBER = 10 * NUMBER + char_at(t, i) - 48
    i += 1
  }
  return i
}

fn past_spaces(t, i) {
  while i < core.tlen(t) and core.is_space(core.tchar(t, i)) {
    i += 1
  }
  return i
}

# The day of the date at i in a text: 2026-12-29, 2026/12/29, 2026.12.29 or
# 2026年12月29日. A month and a day may have one digit.
fn read_date(t, i) {
  stop = read_digits(t, i, 5)
  if stop != i + 4 {
    return NO_DATE
  }
  year = NUMBER
  second = char_at(t, stop)
  third = 0
  if second == 24180 {
    second = 26376
    third = 26085
  } else if second == 45380 {
    second = 50900
    third = 51068
  } else if second < 45 or second > 47 {
    return NO_DATE
  }
  i = stop + 1
  if third != 0 {
    i = past_spaces(t, i)
  }
  stop = read_digits(t, i, 3)
  if stop == i or stop > i + 2 or char_at(t, stop) != second {
    return NO_DATE
  }
  month = NUMBER
  i = stop + 1
  if third != 0 {
    i = past_spaces(t, i)
  }
  stop = read_digits(t, i, 3)
  if stop == i or stop > i + 2 {
    return NO_DATE
  }
  if third != 0 {
    if char_at(t, stop) != third {
      return NO_DATE
    }
    stop += 1
  }
  READ_TO = stop
  return day_or_none(year, month, NUMBER)
}

fn day_or_none(year, month, day) {
  if year < 1 or year > 9999 or month < 1 or month > 12 or day < 1 {
    return NO_DAY
  }
  if day > days_in(year, month) {
    return NO_DAY
  }
  return day_number(year, month - 1, day)
}

# The date that a text shows: nil when it shows none, and false when there is
# no such day. When it may be `timed`, a time of day can follow, which does not
# count: 2026-12-29T17:45.
fn rt_in_text(t, timed) {
  i = past_spaces(t, 0)
  day = read_date(t, i)
  if day == NO_DATE {
    return core.NIL
  }
  i = READ_TO
  after = past_spaces(t, i)
  if after < core.tlen(t) {
    if timed != core.TRUE {
      return core.NIL
    }
    if after == i and char_at(t, i) == 84 {
      after += 1
    } else if after == i {
      return core.NIL
    }
    if not core.is_digit(char_at(t, after)) {
      return core.NIL
    }
  }
  if day == NO_DAY {
    return core.FALSE
  }
  return core.rt_date(core.small(day))
}

# The date in a cell of a table from i on, or 0. 2026.12.29 can be the number of
# a version there.
fn in_cell(t, i) {
  if core.tlen(t) < i + 8 or char_at(t, i + 4) == 46 {
    return 0
  }
  day = read_date(t, i)
  if day >= NO_DATE or past_spaces(t, READ_TO) < core.tlen(t) {
    return 0
  }
  return core.rt_date(core.small(day))
}

# The number of a day, or nil when there is no such day.
fn rt_day(year, month, day) {
  n = day_or_none(core.untag(year), core.untag(month), core.untag(day))
  if n == NO_DAY {
    return core.NIL
  }
  return core.small(n)
}

fn rt_days_in(year, month) {
  return core.small(days_in(core.untag(year), core.untag(month)))
}

# The year, the month, the day and the day of the week (from Sunday as 1) of a
# date.
fn rt_parts(v) {
  days = core.untag(load(v + 8))
  d = date_of(days)
  l = core.list_new(4)
  core.lpush(l, core.small(core.floor_div(d, 512)))
  core.lpush(l, core.small(bit_and(shift_right(d, 5), 15)))
  core.lpush(l, core.small(bit_and(d, 31)))
  weekday = (days + 4) mod 7
  if weekday < 0 {
    weekday += 7
  }
  core.lpush(l, core.small(weekday + 1))
  return l
}

fn sb_date(b, v) {
  d = date_of(core.untag(load(v + 8)))
  sb_digits(b, core.floor_div(d, 512), 1000)
  core.sb_char(b, 45)
  sb_digits(b, bit_and(shift_right(d, 5), 15), 10)
  core.sb_char(b, 45)
  sb_digits(b, bit_and(d, 31), 10)
}

fn sb_digits(b, n, place) {
  while place > 0 {
    core.sb_char(b, 48 + n / place mod 10)
    place = place / 10
  }
}

# Fills in the parts of a moment; `ahead` is what the clock there adds.
fn split_time(t, ahead, is_summer, zone, into) {
  t += ahead
  days = core.floor_div(t, DAY)
  rest = t - DAY * days
  store32(into, rest mod 60)
  store32(into + 4, rest / 60 mod 60)
  store32(into + 8, rest / 3600)
  weekday = (days + 4) mod 7
  if weekday < 0 {
    weekday += 7
  }
  d = date_of(days)
  year = core.floor_div(d, 512)
  store32(into + 12, bit_and(d, 31))
  store32(into + 16, bit_and(shift_right(d, 5), 15) - 1)
  store32(into + 20, year - 1900)
  store32(into + 24, weekday)
  store32(into + 28, days - day_number(year, 0, 1))
  store32(into + 32, is_summer)
  store(into + 40, ahead)
  store(into + 48, zone)
  return into
}

# ---------------------------------------------------------------- the local time

# What `local_offset` finds: how many seconds the clock is ahead, whether it
# is summer time, and the name of the zone.
var AHEAD = 0
var IS_SUMMER = 0
var ZONE = 0
# The file about the zone (as Linux keeps them), or 0.
var RULES = 0
var RULES_SIZE = 0
# When there is no such file, the rule that the zone's name is, such as
# JST-9, between two line ends, or 0.
var RULE = 0
var RULE_SIZE = 0
var KNOWN = 0
# The zone's name when that was read.
var ZONE_NAME = 0

# A number of the file, whose highest byte comes first.
fn number_at(p, n) {
  v = 0
  for i in 0..<n {
    v = shift_left(v, 8) + load8(p + i)
  }
  return v
}

# Finds the rules of a zone: `name` is where the value of the variable TZ is,
# or 0 for the zone of the computer.
fn read_zone(name) {
  if NATIVE == 1 {
    if KNOWN == 1 and name == ZONE_NAME {
      return 0
    }
    KNOWN = 1
    ZONE_NAME = name
    RULES = 0
    RULE = 0
    path = core.c_text("/etc/localtime")
    if name != 0 {
      if load8(name) == 58 {
        name += 1
      }
      if load8(name) == 0 {
        return 0
      }
      path = name
      if load8(name) != 47 {
        folder = core.c_text("/usr/share/zoneinfo/")
        size = core.c_size(name)
        path = core.alloc(size + 21)
        mem_copy(path, folder, 20)
        mem_copy(path + 20, name, size + 1)
      }
    }
    fd = system(2, real(path), 524288, 0)
    if fd < 0 {
      if name != 0 {
        note_rule(name)
      }
      return 0
    }
    room = core.alloc(65536)
    size = system(0, fd, real(room), 65536)
    system(3, fd)
    # "TZif", version 2 or later.
    if size > 44 and load32(room) == 1718180436 and load8(room + 4) >= 50 {
      RULES = room
      RULES_SIZE = size
    }
  }
}

# A rule starts with the name of the zone: at least three letters, or <…>.
fn note_rule(name) {
  n = 0
  while below(bit_or(load8(name + n), 32) - 97, 26) {
    n += 1
  }
  size = core.c_size(name)
  if load8(name) == 60 {
    n = 1
    while n < size and load8(name + n) != 62 {
      n += 1
    }
    if n == size {
      return 0
    }
  }
  if n >= 3 {
    RULE = core.alloc(size + 3)
    RULE_SIZE = size + 2
    store8(RULE, 10)
    mem_copy(RULE + 1, name, size)
    store8(RULE + size + 1, 10)
    store8(RULE + size + 2, 0)
  }
}

# Sets AHEAD, IS_SUMMER and ZONE for a moment; `name` as for read_zone.
fn local_offset(t, name) {
  if NATIVE == 0 {
    if ZONE == 0 {
      ZONE = core.alloc(64)
    }
    AHEAD = system(1003, t, ZONE, 64)
    IS_SUMMER = 0
    return 0
  }
  if NATIVE == 1 {
    read_zone(name)
    AHEAD = 0
    IS_SUMMER = 0
    ZONE = core.c_text("UTC")
    if RULES == 0 {
      if RULE != 0 {
        use_rule(RULE, RULE + RULE_SIZE, t)
      }
      return 0
    }
    # The second part of the file has times of 64 bits.
    h = RULES
    h += 44 + part_size(h, 4)
    count = number_at(h + 32, 4)
    kinds = number_at(h + 36, 4)
    times = h + 44
    which = times + 8 * count
    about = which + count
    names = about + 6 * kinds
    # The last change before t.
    low = 0
    high = count
    while low < high {
      middle = (low + high) / 2
      if number_at(times + 8 * middle, 8) <= t {
        low = middle + 1
      } else {
        high = middle
      }
    }
    kind = 0
    if low > 0 {
      kind = load8(which + low - 1)
      if low == count {
        # After the last change, a rule says how it goes on.
        if use_rule(h + 44 + part_size(h, 8), RULES + RULES_SIZE, t) == 1 {
          return 0
        }
      }
    }
    p = about + 6 * kind
    AHEAD = extend32(number_at(p, 4))
    IS_SUMMER = load8(p + 4)
    ZONE = names + load8(p + 5)
  }
}

# The size of a part of the file, whose times have so many bytes.
fn part_size(h, size) {
  count = number_at(h + 32, 4)
  return count * (size + 1) + 6 * number_at(h + 36, 4) + number_at(h + 40, 4) + (size + 4) * number_at(h + 28, 4) + number_at(h + 24, 4) + number_at(h + 20, 4)
}

# ---- rules such as CET-1CEST,M3.5.0,M10.5.0/3

var AT = 0

fn rule_name() {
  p = AT
  if load8(AT) == 60 {
    p += 1
    while load8(AT) != 62 {
      AT += 1
    }
    n = AT - p
    AT += 1
  } else {
    while below(bit_or(load8(AT), 32) - 97, 26) {
      AT += 1
    }
    n = AT - p
  }
  name = core.alloc(n + 1)
  mem_copy(name, p, n)
  store8(name + n, 0)
  return name
}

fn rule_number() {
  n = 0
  while below(load8(AT) - 48, 10) {
    n = 10 * n + load8(AT) - 48
    AT += 1
  }
  return n
}

# 2, -9 or 5:30 as seconds.
fn rule_time() {
  sign = 1
  if load8(AT) == 45 {
    sign = -1
    AT += 1
  } else if load8(AT) == 43 {
    AT += 1
  }
  n = 3600 * rule_number()
  if load8(AT) == 58 {
    AT += 1
    n += 60 * rule_number()
    if load8(AT) == 58 {
      AT += 1
      n += rule_number()
    }
  }
  return sign * n
}

# The moment of ,M3.5.0/2 in this year, in the time of the clock.
fn rule_moment(year) {
  AT += 1
  days = 0
  if load8(AT) == 77 {
    AT += 1
    month = rule_number() - 1
    AT += 1
    week = rule_number()
    AT += 1
    weekday = rule_number()
    first = day_number(year, month, 1)
    skip = (weekday - (first + 4) mod 7 + 7) mod 7
    days = first + skip + 7 * (week - 1)
    if days >= day_number(year, month + 1, 1) {
      days -= 7
    }
  } else {
    fixed = 0
    if load8(AT) == 74 {
      AT += 1
      fixed = 1
    }
    n = rule_number()
    days = day_number(year, 0, 1) + n - fixed
    if fixed == 1 and is_leap(year) and n >= 60 {
      days += 1
    }
  }
  time_there = 7200
  if load8(AT) == 47 {
    AT += 1
    time_there = rule_time()
  }
  return days * DAY + time_there
}

# What the rule at p says about the moment t. It stands between two line ends,
# before `stop`. Returns whether there is one.
fn use_rule(p, stop, t) {
  if p >= stop or load8(p) != 10 or load8(p + 1) == 10 {
    return 0
  }
  AT = p + 1
  name = rule_name()
  ahead = 0 - rule_time()
  ZONE = name
  AHEAD = ahead
  IS_SUMMER = 0
  if load8(AT) == 10 {
    return 1
  }
  summer_name = rule_name()
  summer = ahead + 3600
  if load8(AT) != 44 and load8(AT) != 10 {
    summer = 0 - rule_time()
  }
  if load8(AT) != 44 {
    return 1
  }
  # The year of t there.
  into = core.alloc(TM_SIZE)
  split_time(t, ahead, 0, 0, into)
  year = extend32(load32(into + 20)) + 1900
  start_at = rule_moment(year) - ahead
  end_at = rule_moment(year) - summer
  if start_at < end_at {
    is_on = t >= start_at and t < end_at
  } else {
    is_on = t >= start_at or t < end_at
  }
  if is_on {
    ZONE = summer_name
    AHEAD = summer
    IS_SUMMER = 1
  }
  return 1
}
