# raw
# Reads dates and times: time.strptime and datetime.strptime. The format is
# followed from left to right; where a number may have one digit or two, two
# are tried first.

import "../../c/time" as ctime
import "../../calendar"
import "../../core"
import "../errors"
import "../functions"
import "../kinds"
import "../letters"
import "../show"
import "../texts"

let NOT_GIVEN = -1000000

# What was found. WEEKDAY counts from Monday, 0; YDAY is the day of the
# year from 1; SUMMER is -1 when nothing says it; AHEAD is the zone's offset
# in seconds, or NOT_GIVEN, with MORE millionths; ZONE its name or 0.
var YEAR = 0
var MONTH = 0
var DAY = 0
var HOUR = 0
var MINUTE = 0
var SECOND = 0
var FRACTION = 0
var WEEKDAY = 0
var YDAY = 0
var SUMMER = 0
var AHEAD = 0
var MORE = 0
var ZONE = 0
var HALF_OF_DAY = 0
var WEEK = 0
var WEEK_FROM = 0
var ISO_WEEK = 0
var ISO_YEAR = 0

var TEXT = 0
var FORMAT = 0
var END = 0

fn c_at(t, i) {
  if i < texts.size(t) {
    return texts.at(t, i)
  }
  return 0
}

fn is_digit(c) {
  return c >= 48 and c <= 57
}

# The number of n digits at i, or -1.
fn number(i, n) {
  x = 0
  for j in 0..<n {
    c = c_at(TEXT, i + j)
    if not is_digit(c) {
      return -1
    }
    x = 10 * x + c - 48
  }
  return x
}

fn read(t, format) {
  TEXT = t
  FORMAT = expand(format)
  YEAR = NOT_GIVEN
  MONTH = 1
  DAY = 1
  HOUR = 0
  MINUTE = 0
  SECOND = 0
  FRACTION = 0
  WEEKDAY = NOT_GIVEN
  YDAY = NOT_GIVEN
  SUMMER = -1
  AHEAD = NOT_GIVEN
  MORE = 0
  ZONE = 0
  HALF_OF_DAY = 0
  WEEK = NOT_GIVEN
  ISO_WEEK = NOT_GIVEN
  ISO_YEAR = NOT_GIVEN
  check(FORMAT, format)
  if not fits(0, 0) {
    fail2("time data ", t, " does not match format ", format)
  }
  if END != texts.size(t) {
    errors.fail3(kinds.VALUE_ERROR, "unconverted data remains: ", texts.part(t, END, texts.size(t) - END), "")
  }
  finish()
}

fn fail2(a, t, b, u) {
  sb = core.sb_new()
  texts.add(sb, a)
  show.add_repr(sb, t)
  texts.add(sb, b)
  show.add_repr(sb, u)
  errors.value_error(texts.done(sb))
}

# %c, %x, %X and some others stand for more than one part.
fn expand(format) {
  sb = core.sb_new()
  i = 0
  n = texts.size(format)
  while i < n {
    c = texts.at(format, i)
    if c == 37 and i + 1 < n {
      d = texts.at(format, i + 1)
      i += 2
      if d == 99 {
        texts.add(sb, "%a %b %d %H:%M:%S %Y")
      } else if d == 120 {
        texts.add(sb, "%m/%d/%y")
      } else if d == 88 {
        texts.add(sb, "%H:%M:%S")
      } else {
        core.sb_char(sb, 37)
        core.sb_char(sb, d)
      }
    } else {
      core.sb_char(sb, c)
      i += 1
    }
  }
  return texts.done(sb)
}

# Whether all parts of the format are known.
fn check(f, format) {
  n = texts.size(f)
  i = 0
  while i < n {
    if texts.at(f, i) == 37 {
      i += 1
      if i >= n {
        errors.fail5(kinds.VALUE_ERROR, "stray % in format '", format, "'", "", "")
      }
      if core.text_find("AabBdfGHIjmMpSuUVwWyYzZ%", core.char_text(texts.at(f, i)), 0) < 0 {
        sb = core.sb_new()
        core.sb_char(sb, 39)
        core.sb_char(sb, texts.at(f, i))
        texts.add(sb, "' is a bad directive in format '")
        texts.add(sb, format)
        core.sb_char(sb, 39)
        errors.value_error(texts.done(sb))
      }
    }
    i += 1
  }
}

# Whether the text from i on fits the format from f on.
fn fits(f, i) {
  if f >= texts.size(FORMAT) {
    END = i
    return true
  }
  c = texts.at(FORMAT, f)
  if c != 37 {
    if letters.is_space(c) {
      # As much space as there is, and at least some.
      while letters.is_space(c_at(FORMAT, f)) and f < texts.size(FORMAT) {
        f += 1
      }
      j = i
      while j < texts.size(TEXT) and letters.is_space(c_at(TEXT, j)) {
        j += 1
      }
      while j > i {
        if fits(f, j) {
          return true
        }
        j -= 1
      }
      return false
    }
    if i < texts.size(TEXT) and small(c_at(TEXT, i)) == small(c) {
      return fits(f + 1, i + 1)
    }
    return false
  }
  c = texts.at(FORMAT, f + 1)
  f += 2
  if c == 37 {
    return c_at(TEXT, i) == 37 and fits(f, i + 1)
  }
  if c == 65 or c == 97 or c == 66 or c == 98 {
    return name_of(c, f, i)
  }
  if c == 112 {
    a = small(c_at(TEXT, i))
    if (a == 97 or a == 112) and small(c_at(TEXT, i + 1)) == 109 {
      HALF_OF_DAY = a
      return fits(f, i + 2)
    }
    return false
  }
  if c == 90 {
    return zone_name(f, i)
  }
  if c == 122 {
    return offset(f, i)
  }
  if c == 102 {
    n = 0
    while n < 6 and is_digit(c_at(TEXT, i + n)) {
      n += 1
    }
    while n > 0 {
      if fits(f, i + n) {
        FRACTION = number(i, n)
        for k in n..<6 {
          FRACTION = FRACTION * 10
        }
        return true
      }
      n -= 1
    }
    return false
  }
  # How many digits at most and at least, and which numbers are right.
  most = 2
  least = 1
  low = 0
  high = 99
  if c == 100 {
    low = 1
    high = 31
  } else if c == 72 {
    high = 23
  } else if c == 73 {
    low = 1
    high = 12
  } else if c == 106 {
    most = 3
    low = 1
    high = 366
  } else if c == 109 {
    low = 1
    high = 12
  } else if c == 77 {
    high = 59
  } else if c == 83 {
    high = 61
  } else if c == 85 or c == 87 or c == 86 {
    high = 53
  } else if c == 119 {
    most = 1
    high = 6
  } else if c == 117 {
    most = 1
    low = 1
    high = 7
  } else if c == 121 {
    least = 2
  } else {
    most = 4
    least = 4
    high = 9999
  }
  n = most
  while n >= least {
    x = number(i, n)
    if x >= low and x <= high {
      if fits(f, i + n) {
        give(c, x)
        return true
      }
    }
    n -= 1
  }
  if (c == 100 or c == 73) and c_at(TEXT, i) == 32 {
    # A space in place of the first digit.
    x = number(i + 1, 1)
    if x >= 1 {
      if fits(f, i + 2) {
        give(c, x)
        return true
      }
    }
  }
  return false
}

fn small(c) {
  if c >= 65 and c <= 90 {
    return c + 32
  }
  return c
}

fn give(c, x) {
  if c == 100 {
    DAY = x
  } else if c == 72 {
    HOUR = x
  } else if c == 73 {
    HOUR = x + 100
  } else if c == 106 {
    YDAY = x
  } else if c == 109 {
    MONTH = x
  } else if c == 77 {
    MINUTE = x
  } else if c == 83 {
    SECOND = x
  } else if c == 85 or c == 87 {
    WEEK = x
    WEEK_FROM = c
  } else if c == 86 {
    ISO_WEEK = x
  } else if c == 119 {
    WEEKDAY = (x + 6) mod 7
  } else if c == 117 {
    WEEKDAY = x - 1
  } else if c == 121 {
    YEAR = 1900 + x
    if x <= 68 {
      YEAR = 2000 + x
    }
  } else if c == 71 {
    ISO_YEAR = x
  } else {
    YEAR = x
  }
}

# The name of a day or a month: the longest one that fits.
fn name_of(c, f, i) {
  is_day = c == 65 or c == 97
  count = 12
  if is_day {
    count = 7
  }
  for k in 0..<count {
    name = 0
    if is_day {
      name = ctime.day_name((k + 1) mod 7)
    } else {
      name = ctime.month_name(k)
    }
    n = core.tlen(name)
    if c == 97 or c == 98 {
      n = 3
    }
    if is_there(name, n, i) {
      if fits(f, i + n) {
        if is_day {
          WEEKDAY = k
        } else {
          MONTH = k + 1
        }
        return true
      }
    }
  }
  return false
}

fn is_there(name, n, i) {
  for j in 0..<n {
    if small(core.tchar(name, j)) != small(c_at(TEXT, i + j)) {
      return false
    }
  }
  return true
}

fn zone_name(f, i) {
  for k in 0..<2 {
    name = "UTC"
    if k == 1 {
      name = "GMT"
    }
    if is_there(name, 3, i) {
      if fits(f, i + 3) {
        ZONE = texts.plain(texts.part(TEXT, i, 3))
        SUMMER = 0
        return true
      }
    }
  }
  # The zone of this computer.
  ctime.local_offset(0)
  n = 0
  while load8(calendar.ZONE + n) != 0 {
    if small(load8(calendar.ZONE + n)) != small(c_at(TEXT, i + n)) {
      return false
    }
    n += 1
  }
  if fits(f, i + n) {
    ZONE = texts.plain(texts.part(TEXT, i, n))
    SUMMER = 0
    return true
  }
  return false
}

# +0900, +09:00, +09:00:30.5 or Z
fn offset(f, i) {
  if c_at(TEXT, i) == 90 {
    if fits(f, i + 1) {
      AHEAD = 0
      return true
    }
    return false
  }
  sign = c_at(TEXT, i)
  if sign != 43 and sign != 45 {
    return false
  }
  hours = number(i + 1, 2)
  j = i + 3
  with_colon = c_at(TEXT, j) == 58
  if with_colon {
    j += 1
  }
  minutes = number(j, 2)
  if hours < 0 or minutes < 0 or minutes > 59 {
    return false
  }
  j += 2
  x = 3600 * hours + 60 * minutes
  # Seconds, and a part of one.
  k = j
  if c_at(TEXT, k) == 58 {
    k += 1
  }
  seconds = number(k, 2)
  if seconds >= 0 and seconds <= 59 {
    if (k > j) != with_colon {
      errors.fail3(kinds.VALUE_ERROR, "Inconsistent use of : in ", texts.part(TEXT, i, k + 2 - i), "")
    }
    k += 2
    part = 0
    if c_at(TEXT, k) == 46 and is_digit(c_at(TEXT, k + 1)) {
      n = 1
      while n <= 6 and is_digit(c_at(TEXT, k + n)) {
        part = 10 * part + c_at(TEXT, k + n) - 48
        n += 1
      }
      k += n
      while n <= 6 {
        part = 10 * part
        n += 1
      }
    }
    if fits(f, k) {
      AHEAD = x + seconds
      MORE = part
      if sign == 45 {
        AHEAD = 0 - AHEAD
        MORE = 0 - MORE
      }
      return true
    }
  }
  if fits(f, j) {
    AHEAD = x
    if sign == 45 {
      AHEAD = 0 - x
    }
    return true
  }
  return false
}

# ---------------------------------------------------------------- the whole date

fn finish() {
  if HOUR >= 100 {
    HOUR -= 100
    if HALF_OF_DAY == 112 {
      if HOUR != 12 {
        HOUR += 12
      }
    } else if HOUR == 12 {
      HOUR = 0
    }
  }
  if ISO_YEAR != NOT_GIVEN {
    if YDAY != NOT_GIVEN {
      errors.value_error("Day of the year directive '%j' is not compatible with ISO year directive '%G'. Use '%Y' instead.")
    }
    if ISO_WEEK == NOT_GIVEN or WEEKDAY == NOT_GIVEN {
      errors.value_error("ISO year directive '%G' must be used with the ISO week directive '%V' and a weekday directive ('%A', '%a', '%w', or '%u').")
    }
  } else if ISO_WEEK != NOT_GIVEN {
    if YEAR == NOT_GIVEN or WEEKDAY == NOT_GIVEN {
      errors.value_error("ISO week directive '%V' must be used with the ISO year directive '%G' and a weekday directive ('%A', '%a', '%w', or '%u').")
    }
    errors.value_error("ISO week directive '%V' is incompatible with the year directive '%Y'. Use the ISO year '%G' instead.")
  }
  no_year = false
  if YEAR == NOT_GIVEN {
    YEAR = 1900
    if MONTH == 2 and DAY == 29 {
      # There is one in this year.
      YEAR = 1904
      no_year = true
    }
  }
  if YDAY == NOT_GIVEN and WEEKDAY != NOT_GIVEN {
    if WEEK != NOT_GIVEN {
      first = weekday_of(calendar.day_number(YEAR, 0, 1))
      day = WEEKDAY
      if WEEK_FROM == 85 {
        # Weeks from Sunday on.
        first = (first + 1) mod 7
        day = (WEEKDAY + 1) mod 7
      }
      to_first = (7 - first) mod 7
      if WEEK == 0 {
        YDAY = 1 + day - first
      } else {
        YDAY = 1 + to_first + 7 * (WEEK - 1) + day
      }
    } else if ISO_YEAR != NOT_GIVEN {
      # The fourth of January is always in the first week.
      n = calendar.day_number(ISO_YEAR, 0, 4)
      n = n - weekday_of(n) + 7 * (ISO_WEEK - 1) + WEEKDAY
      if ISO_WEEK < 1 or ISO_WEEK == 53 and calendar.day_number(ISO_YEAR + 1, 0, 4) - weekday_of(calendar.day_number(ISO_YEAR + 1, 0, 4)) <= n {
        sb = core.sb_new()
        texts.add(sb, "Invalid week: ")
        core.sb_int(sb, ISO_WEEK)
        errors.value_error(texts.done(sb))
      }
      YEAR = ISO_YEAR
      YDAY = n - calendar.day_number(YEAR, 0, 1) + 1
      if YDAY > 365 + calendar.is_leap(YEAR) {
        YDAY -= 365 + calendar.is_leap(YEAR)
        YEAR += 1
      }
    }
    if YDAY != NOT_GIVEN and YDAY <= 0 {
      YEAR -= 1
      YDAY += 365 + calendar.is_leap(YEAR)
    }
  }
  if YDAY == NOT_GIVEN {
    if DAY > days_in(YEAR, MONTH) {
      errors.value_error("day is out of range for month")
    }
    YDAY = calendar.day_number(YEAR, MONTH - 1, DAY) - calendar.day_number(YEAR, 0, 1) + 1
  } else {
    MONTH = 1
    DAY = YDAY
    while DAY > days_in(YEAR, MONTH) {
      DAY -= days_in(YEAR, MONTH)
      MONTH += 1
      if MONTH > 12 {
        MONTH = 1
        YEAR += 1
      }
    }
  }
  if WEEKDAY == NOT_GIVEN {
    WEEKDAY = weekday_of(calendar.day_number(YEAR, MONTH - 1, DAY))
  }
  if no_year {
    YEAR = 1900
  }
}

# The day of the week, from Monday, of a day counted from 1970.
fn weekday_of(n) {
  w = (n + 3) mod 7
  if w < 0 {
    w += 7
  }
  return w
}

fn days_in(year, month) {
  if month == 2 {
    return 28 + calendar.is_leap(year)
  }
  if month == 4 or month == 6 or month == 9 or month == 11 {
    return 30
  }
  return 31
}
