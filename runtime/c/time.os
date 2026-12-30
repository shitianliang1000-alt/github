# raw
# The functions of time.h; ../calendar.os knows the days and the time zones.

import "../calendar"
import "../core"
import "ends"
import "start"
import "text"

var ANSWER = 0
var SHOWN = 0
var UTC = 0

fn c_time(into) {
  t = core.alloc(16)
  system(228, 0, real(t))
  n = load(t)
  core.give_back(t)
  if into != 0 {
    store(into, n)
  }
  return n
}

fn c_clock() {
  t = core.alloc(16)
  system(228, 2, real(t))
  n = load(t) * 1000000 + load(t + 8) / 1000
  core.give_back(t)
  return n
}

fn c_difftime(a, b) {
  return bits(to_float(a - b))
}

fn c_clock_gettime(which, into) {
  n = system(228, which, real(into))
  if n < 0 {
    store32(start.ERRNO, 0 - n)
    return -1
  }
  return 0
}

fn c_clock_getres(which, into) {
  if into != 0 {
    store(into, 0)
    store(into + 8, 1)
  }
  return 0
}

fn c_nanosleep(t, rest) {
  core.out_flush()
  n = system(35, real(t), 0)
  if n < 0 {
    store32(start.ERRNO, 0 - n)
    return -1
  }
  return 0
}

fn c_tzset() {
  if NATIVE == 1 {
    calendar.read_zone(ends.c_getenv(start.c_text("TZ")))
  }
}

# Finds the local time at a moment: AHEAD, IS_SUMMER and ZONE of the calendar.
fn local_offset(t) {
  name = 0
  if NATIVE == 1 {
    name = ends.c_getenv(start.c_text("TZ"))
  }
  calendar.local_offset(t, name)
}

fn c_gmtime_r(t, into) {
  if UTC == 0 {
    UTC = start.c_text("GMT")
  }
  return calendar.split_time(load(t), 0, 0, UTC, into)
}

fn answer() {
  if ANSWER == 0 {
    ANSWER = core.alloc(calendar.TM_SIZE)
  }
  return ANSWER
}

fn c_gmtime(t) {
  return c_gmtime_r(t, answer())
}

fn c_localtime_r(t, into) {
  local_offset(load(t))
  return calendar.split_time(load(t), calendar.AHEAD, calendar.IS_SUMMER, calendar.ZONE, into)
}

fn c_localtime(t) {
  return c_localtime_r(t, answer())
}

fn tm_seconds(p) {
  days = calendar.day_number(extend32(load32(p + 20)) + 1900, extend32(load32(p + 16)), extend32(load32(p + 12)))
  return days * calendar.DAY + extend32(load32(p + 8)) * 3600 + extend32(load32(p + 4)) * 60 + extend32(load32(p))
}

fn c_timegm(p) {
  t = tm_seconds(p)
  calendar.split_time(t, 0, 0, load(p + 48), p)
  return t
}

fn c_mktime(p) {
  want = tm_seconds(p)
  # The offset at a moment close by, and then at the moment itself.
  local_offset(want)
  t = want - calendar.AHEAD
  local_offset(t)
  t = want - calendar.AHEAD
  local_offset(t)
  calendar.split_time(t, calendar.AHEAD, calendar.IS_SUMMER, calendar.ZONE, p)
  return t
}

# ---------------------------------------------------------------- shown as text

fn day_name(n) {
  if n == 0 {
    return "Sunday"
  }
  if n == 1 {
    return "Monday"
  }
  if n == 2 {
    return "Tuesday"
  }
  if n == 3 {
    return "Wednesday"
  }
  if n == 4 {
    return "Thursday"
  }
  if n == 5 {
    return "Friday"
  }
  if n == 6 {
    return "Saturday"
  }
  return "?"
}

fn month_name(n) {
  if n == 0 {
    return "January"
  }
  if n == 1 {
    return "February"
  }
  if n == 2 {
    return "March"
  }
  if n == 3 {
    return "April"
  }
  if n == 4 {
    return "May"
  }
  if n == 5 {
    return "June"
  }
  if n == 6 {
    return "July"
  }
  if n == 7 {
    return "August"
  }
  if n == 8 {
    return "September"
  }
  if n == 9 {
    return "October"
  }
  if n == 10 {
    return "November"
  }
  if n == 11 {
    return "December"
  }
  return "?"
}

# Where the text goes, with room for LEFT more bytes.
var INTO = 0
var LEFT = 0
var LENGTH = 0

fn put(b) {
  LENGTH += 1
  if LEFT > 0 {
    store8(INTO, b)
    INTO += 1
    LEFT -= 1
  }
}

# The first n letters of a text of the runtime.
fn put_text(t, n) {
  if n > core.tlen(t) {
    n = core.tlen(t)
  }
  for i in 0..<n {
    put(core.tchar(t, i))
  }
}

fn put_string(p) {
  while p != 0 and load8(p) != 0 {
    put(load8(p))
    p += 1
  }
}

# A number with at least n digits; `space` comes first instead of zeros.
fn put_number(n, digits, space) {
  if n < 0 {
    put(45)
    n = 0 - n
  }
  ten = 1
  k = 1
  while k < digits or n >= 10 * ten {
    ten = ten * 10
    k += 1
  }
  first = 1
  while ten > 0 {
    d = n / ten mod 10
    if d == 0 and first == 1 and ten > 1 {
      put(space)
    } else {
      first = 0
      put(48 + d)
    }
    ten = ten / 10
  }
}

fn c_asctime_r(t, into) {
  INTO = into
  LEFT = 200
  put_text(day_name(load32(t + 24)), 3)
  put(32)
  put_text(month_name(load32(t + 16)), 3)
  put_number(load32(t + 12), 3, 32)
  put(32)
  put_clock(t)
  put(32)
  put_number(extend32(load32(t + 20)) + 1900, 1, 32)
  put(10)
  put(0)
  return into
}

fn put_clock(t) {
  put_number(load32(t + 8), 2, 48)
  put(58)
  put_number(load32(t + 4), 2, 48)
  put(58)
  put_number(load32(t), 2, 48)
}

fn c_asctime(t) {
  if SHOWN == 0 {
    SHOWN = core.alloc(256)
  }
  return c_asctime_r(t, SHOWN)
}

fn c_ctime(t) {
  return c_asctime(c_localtime(t))
}

fn c_ctime_r(t, into) {
  about = core.alloc(calendar.TM_SIZE)
  c_localtime_r(t, about)
  c_asctime_r(about, into)
  core.give_back(about)
  return into
}

# The year and week that ISO 8601 counts: weeks begin on Monday, and the
# first one has the first Thursday.
var WEEK_YEAR = 0

fn iso_week(t) {
  year = extend32(load32(t + 20)) + 1900
  # The Thursday of this week.
  day = load32(t + 28) + 3 - (load32(t + 24) + 6) mod 7
  if day < 0 {
    year -= 1
    day += 365 + calendar.is_leap(year)
  } else if day >= 365 + calendar.is_leap(year) {
    day -= 365 + calendar.is_leap(year)
    year += 1
  }
  WEEK_YEAR = year
  return day / 7 + 1
}

fn c_strftime(into, size, p, t) {
  INTO = into
  LEFT = size
  LENGTH = 0
  format(p, t)
  if LENGTH >= size {
    return 0
  }
  store8(INTO, 0)
  return LENGTH
}

fn format(p, t) {
  while load8(p) != 0 {
    b = load8(p)
    p += 1
    if b != 37 {
      put(b)
    } else {
      # What comes before a number: 0 as usual, - for nothing, _ for spaces.
      space = 48
      digits = 2
      b = load8(p)
      p += 1
      if b == 45 or b == 95 or b == 48 or b == 94 or b == 69 or b == 79 {
        if b == 45 {
          digits = 1
        } else if b == 95 {
          space = 32
        }
        b = load8(p)
        p += 1
      }
      one_part(b, t, digits, space)
      if b == 0 {
        return 0
      }
    }
  }
}

fn one_part(b, t, digits, space) {
  year = extend32(load32(t + 20)) + 1900
  hour = load32(t + 8)
  if b == 89 {
    put_number(year, 1, space)
  } else if b == 109 {
    put_number(load32(t + 16) + 1, digits, space)
  } else if b == 100 {
    put_number(load32(t + 12), digits, space)
  } else if b == 72 {
    put_number(hour, digits, space)
  } else if b == 77 {
    put_number(load32(t + 4), digits, space)
  } else if b == 83 {
    put_number(load32(t), digits, space)
  } else if b == 97 {
    put_text(day_name(load32(t + 24)), 3)
  } else if b == 65 {
    put_text(day_name(load32(t + 24)), 99)
  } else if b == 98 or b == 104 {
    put_text(month_name(load32(t + 16)), 3)
  } else if b == 66 {
    put_text(month_name(load32(t + 16)), 99)
  } else if b == 121 {
    put_number(year mod 100, digits, space)
  } else if b == 67 {
    put_number(year / 100, digits, space)
  } else if b == 101 {
    if digits == 2 {
      space = 32
    }
    put_number(load32(t + 12), digits, space)
  } else if b == 73 {
    put_number((hour + 11) mod 12 + 1, digits, space)
  } else if b == 108 {
    put_number((hour + 11) mod 12 + 1, digits, 32)
  } else if b == 107 {
    put_number(hour, digits, 32)
  } else if b == 112 {
    if hour >= 12 {
      put_text("PM", 2)
    } else {
      put_text("AM", 2)
    }
  } else if b == 80 {
    if hour >= 12 {
      put_text("pm", 2)
    } else {
      put_text("am", 2)
    }
  } else if b == 106 {
    put_number(load32(t + 28) + 1, 3, 48)
  } else if b == 117 {
    put_number((load32(t + 24) + 6) mod 7 + 1, 1, 48)
  } else if b == 119 {
    put_number(load32(t + 24), 1, 48)
  } else if b == 85 {
    put_number((load32(t + 28) + 7 - load32(t + 24)) / 7, digits, space)
  } else if b == 87 {
    put_number((load32(t + 28) + 7 - (load32(t + 24) + 6) mod 7) / 7, digits, space)
  } else if b == 86 {
    put_number(iso_week(t), digits, space)
  } else if b == 71 {
    iso_week(t)
    put_number(WEEK_YEAR, 1, space)
  } else if b == 103 {
    iso_week(t)
    put_number(WEEK_YEAR mod 100, digits, space)
  } else if b == 70 {
    put_number(year, 1, 48)
    put(45)
    put_number(load32(t + 16) + 1, 2, 48)
    put(45)
    put_number(load32(t + 12), 2, 48)
  } else if b == 84 or b == 88 {
    put_clock(t)
  } else if b == 82 {
    put_number(hour, 2, 48)
    put(58)
    put_number(load32(t + 4), 2, 48)
  } else if b == 68 or b == 120 {
    put_number(load32(t + 16) + 1, 2, 48)
    put(47)
    put_number(load32(t + 12), 2, 48)
    put(47)
    put_number(year mod 100, 2, 48)
  } else if b == 99 {
    one_part(97, t, 2, 48)
    put(32)
    one_part(98, t, 2, 48)
    put(32)
    put_number(load32(t + 12), 2, 32)
    put(32)
    put_clock(t)
    put(32)
    put_number(year, 1, 48)
  } else if b == 114 {
    one_part(73, t, 2, 48)
    put(58)
    put_number(load32(t + 4), 2, 48)
    put(58)
    put_number(load32(t), 2, 48)
    put(32)
    one_part(112, t, 2, 48)
  } else if b == 115 {
    about = core.alloc(calendar.TM_SIZE)
    mem_copy(about, t, calendar.TM_SIZE)
    n = c_mktime(about)
    put_number(n, 1, 48)
  } else if b == 122 {
    ahead = load(t + 40)
    sign = 43
    if ahead < 0 {
      sign = 45
      ahead = 0 - ahead
    }
    put(sign)
    put_number(ahead / 3600, 2, 48)
    put_number(ahead / 60 mod 60, 2, 48)
  } else if b == 90 {
    put_string(load(t + 48))
  } else if b == 110 {
    put(10)
  } else if b == 116 {
    put(9)
  } else if b == 37 {
    put(37)
  } else {
    put(37)
    if b != 0 {
      put(b)
    }
  }
}
