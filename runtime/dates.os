# Dates: 2026-12-29. A date is a day without a time of day. How far two of them
# are apart is an amount of days, and months and years are counted as in a
# calendar. Only programs that use dates have this file (see gen.os); how a
# date is kept, read and shown is in calendar.os.

import "amounts"
import "calendar"
import "clock"
import "core"

# The month as a text, "2026-12": rows of one month have the same.
let YEAR_MONTH = ["year_month", "年月", "年月", "연월", "año_mes", "année_mois", "ano_mes"]
# How many seconds the units have that a calendar counts in its own way (see
# units.os).
let MONTH = 2628000
let YEAR = 31536000
let DAY = 86400
# The numbers of 0001-01-01 and 9999-12-31.
let FIRST = -719162
let LAST = 2932896
# The letters for the parts of a date in the languages that have others:
# dd/mm/aaaa, jj/mm/aaaa, 年月日.
let LETTERS = {
  y: "y", a: "y", "年": "y", "년": "y", m: "m", "月": "m", "월": "m",
  d: "d", j: "d", "日": "d", "일": "d"
}

# ---------------------------------------------------------------- making one

# date("2026/12/29"), date(20261229), or a date as it is.
fn date(x) {
  if core.rt_is_date(x) {
    return x
  }
  if type(x) == "number" {
    # What a table has as 20261229 is a number there.
    if x == floor(x) and x >= 1000000 and x <= 99991231 {
      return made(floor(x / 10000), floor(x / 100) mod 100, x mod 100, str(x))
    }
  }
  if type(x) != "string" {
    core.rt_bad_arg(1, named("date"), said("a string"), x)
  }
  found = calendar.rt_in_text(x, true)
  if found == false {
    fail_day(x)
  }
  if found == nil {
    digits = trim(core.rt_usual(x))
    if len(digits) == 8 and all(chars(digits), c => c >= "0" and c <= "9") {
      return date(num(digits))
    }
    fail_text(x)
  }
  return found
}

fn fail_text(x) {
  core.fail(said("type"), core.say1(said("cannot read '\{}' as a date"), x), core.say2(
    said("write the year first, as in 2026-12-29 or 2026/12/29, or say what comes first: \{}(\"29/12/2026\", \"\{}\")"),
    named("date"), said("d/m/y")))
}

fn fail_day(x) {
  core.fail(said("type"), core.say1(said("there is no such day: \{}"), x), nil)
}

fn made(year, month, day, shown) {
  if year < 1 or year > 9999 or month < 1 or month > 12 {
    fail_day(shown)
  }
  n = calendar.rt_day(year, month, day)
  if n == nil {
    last = calendar.rt_days_in(year, month)
    core.fail(said("type"), core.say1(said("there is no such day: \{}"), shown),
      core.say3(said("month \{1} of \{0} has \{2} days"), str(year), str(month), str(last)))
  }
  return core.rt_date(n)
}

# date(2026, 12, 29)
fn date_from(year, month, day) {
  for i, x in [year, month, day] {
    if type(x) != "number" or x != floor(x) {
      core.rt_bad_arg(i, named("date"), said("a whole number"), x)
    }
  }
  shown = clock.in_digits(year, 4) + "-" + clock.in_digits(month, 2) + "-" + clock.in_digits(day, 2)
  return made(year, month, day, shown)
}

# date("29/12/2026", "d/m/y"): the order says what comes first. Only its
# letters count: "dd.mm.yyyy" and "%d/%m/%Y" say the same.
fn date_in_order(x, order) {
  if core.rt_is_date(x) {
    return x
  }
  if type(x) == "number" and x == floor(x) {
    x = str(x)
  }
  if type(x) != "string" {
    core.rt_bad_arg(1, named("date"), said("a string"), x)
  }
  if type(order) != "string" {
    core.rt_bad_arg(2, named("date"), said("a string"), order)
  }
  kinds = []
  word = ""
  for c in chars(lower(order)) + [""] {
    if is_ascii_letter(c) {
      word += c
      continue
    }
    for kind in kinds_in(word) + [get(LETTERS, c)] {
      if kind != nil and not (kind in kinds) and len(kinds) < 3 {
        push(kinds, kind)
      }
    }
    word = ""
  }
  if len(kinds) < 3 {
    core.fail(said("type"), core.say1(said("'\{}' does not say the order of day, month and year"), order),
      core.say1(said("write it as in \"\{}\""), said("d/m/y")))
  }
  groups = digits_in(core.rt_usual(x))
  if len(groups) > 0 and len(groups[1]) == 8 {
    # 29122026
    groups = apart(groups[1], kinds)
  }
  if len(groups) < 3 {
    fail_text(x)
  }
  parts = {}
  for i, kind in kinds {
    parts[kind] = groups[i]
  }
  if len(parts.y) != 4 {
    core.fail(said("type"), core.say1(said("cannot read '\{}' as a date"), x),
      said("the year needs four digits"))
  }
  return made(num(parts.y), num(parts.m), num(parts.d), x)
}

# What a word of an order stands for: "ddmmyyyy" and "dma" for several parts,
# "day" and "año" only for one.
fn kinds_in(word) {
  kinds = map(runs_of(word), run => get(LETTERS, run[1]))
  if nil in kinds or len(unique(kinds)) < len(kinds) {
    return kinds[1..1]
  }
  return kinds
}

# The same letters next to each other: "yyyymmdd" is "yyyy", "mm" and "dd".
fn runs_of(word) {
  runs = []
  for c in chars(word) {
    if len(runs) > 0 and runs[-1][1] == c {
      runs[-1] += c
    } else {
      push(runs, c)
    }
  }
  return runs
}

# The numbers in a text, as texts.
fn digits_in(text) {
  groups = []
  before = false
  for c in chars(text) {
    if c >= "0" and c <= "9" {
      if before {
        groups[-1] += c
      } else {
        push(groups, c)
      }
      before = true
    } else {
      before = false
    }
  }
  return groups
}

fn apart(digits, kinds) {
  groups = []
  for kind in kinds {
    size = 2
    if kind == "y" {
      size = 4
    }
    push(groups, digits[1..size])
    if len(digits) > size {
      digits = digits[size + 1..len(digits)]
    }
  }
  return groups
}

# ---------------------------------------------------------------- its parts

# What d.year, d.月 and so on are, or nil when a date has no such part.
fn part(d, name) {
  for i, names in clock.PARTS {
    k = index_of(names, name)
    if k != nil and (i <= 3 or i == clock.WEEKDAY) {
      parts = calendar.rt_parts(d)
      if i <= 3 {
        return parts[i]
      }
      return clock.DAYS[parts[4]][k]
    }
  }
  if name in YEAR_MONTH {
    parts = calendar.rt_parts(d)
    return clock.in_digits(parts[1], 4) + "-" + clock.in_digits(parts[2], 2)
  }
  return nil
}

# ------------------------------------------------------------ working with them

# 2026-12-29 + 30 days, and also 30 days + 2026-12-29.
fn add(a, b) {
  if not core.rt_is_date(a) {
    return moved(b, a, 1, a, b)
  }
  return moved(a, b, 1, a, b)
}

fn subtract(a, b) {
  if core.rt_is_date(b) {
    return days(core.rt_day_of(a) - core.rt_day_of(b))
  }
  return moved(a, b, -1, a, b)
}

fn days(n) {
  return core.rt_amount(n, amounts.unit_for(own_word("days") + " 1"))
}

# The date that is an amount of time after d, or before it. a and b are what
# the program adds or subtracts, for messages.
fn moved(d, x, sign, a, b) {
  seconds = nil
  if core.rt_is_amount(x) {
    seconds = amounts.in_seconds(x)
  }
  if seconds == nil {
    if type(x) == "number" {
      core.fail(said("type"), core.say2(cannot(sign), core.rt_kind_name(a), core.rt_kind_name(b)),
        core.say1(said("write a unit after the number, as in \{}"), str(days(x))))
    }
    core.fail_pair(cannot(sign), a, b)
  }
  scale = core.rt_unit_of(x).scale
  if scale == MONTH or scale == YEAR {
    months = core.rt_number_of(x) * (scale / MONTH)
    if months != floor(months) {
      core.fail(said("type"), core.say1(said("only whole months can be added to a date (not \{})"), str(x)), nil)
    }
    return months_later(d, sign * months)
  }
  count = seconds / DAY
  if count != floor(count) {
    core.fail(said("type"), core.say1(said("a date has no time of day, so only whole days can be added to it (not \{})"), str(x)), nil)
  }
  return at_day(core.rt_day_of(d) + sign * count)
}

fn cannot(sign) {
  if sign > 0 {
    return said("\{} and \{} cannot be added")
  }
  return said("\{} and \{} cannot be subtracted")
}

fn at_day(n) {
  if n < FIRST or n > LAST {
    core.fail(said("limit"), said("dates go from 0001-01-01 to 9999-12-31"), nil)
  }
  return core.rt_date(n)
}

# The same day n months later. Where the month is too short, its last day:
# a month after January 31 is February 28, or 29.
fn months_later(d, n) {
  parts = calendar.rt_parts(d)
  months = 12 * parts[1] + parts[2] - 1 + n
  year = floor(months / 12)
  month = months mod 12 + 1
  if year < 1 or year > 9999 {
    at_day(LAST + 1)
  }
  day = min(parts[3], calendar.rt_days_in(year, month))
  return core.rt_date(calendar.rt_day(year, month, day))
}

# How many whole months lie between two dates, below 0 when b is before a: the
# largest n for which a + n months is not after b.
fn months_between(a, b) {
  want_dates(a, b, named("months_between"))
  return whole_months(a, b)
}

# In the same way, how many whole years: how old somebody is.
fn years_between(a, b) {
  want_dates(a, b, named("years_between"))
  n = whole_months(a, b)
  if n < 0 {
    return -floor(-n / 12)
  }
  return floor(n / 12)
}

fn whole_months(a, b) {
  if a > b {
    return -whole_months(b, a)
  }
  p = calendar.rt_parts(a)
  q = calendar.rt_parts(b)
  n = 12 * (q[1] - p[1]) + q[2] - p[2]
  if months_later(a, n) > b {
    return n - 1
  }
  return n
}

fn want_dates(a, b, name) {
  for i, x in [a, b] {
    if not core.rt_is_date(x) {
      core.rt_want_date(i, name, x)
    }
  }
}

# ---------------------------------------------------------------- as a text

# format(d, "yyyy/mm/dd"): y, m and d stand for the parts of the date, and two
# letters for two digits. Everything else stays as it is.
fn formatted(d, pattern) {
  if type(pattern) != "string" {
    core.rt_bad_arg(2, named("format"), said("a string"), pattern)
  }
  parts = calendar.rt_parts(d)
  if contains(pattern, "%") {
    pattern = without_percent(pattern)
  }
  out = ""
  word = ""
  filled = 0
  for c in chars(pattern) + [""] {
    if is_ascii_letter(c) {
      word += c
      continue
    }
    if word != "" {
      shown = in_letters(parts, word)
      if shown != nil {
        filled += 1
      } else {
        shown = word
      }
      out += shown
      word = ""
    }
    out += c
  }
  if filled == 0 {
    fail_pattern(pattern)
  }
  return out
}

# "%d/%m/%Y", as many other languages write it.
let PERCENT = {Y: "yyyy", y: "yy", m: "mm", d: "dd", e: "d", "-m": "m", "-d": "d", F: "yyyy-mm-dd"}

fn without_percent(pattern) {
  pieces = split(pattern, "%")
  out = pieces[1]
  for piece in pieces[2..len(pieces)] {
    size = 1
    if starts_with(piece, "-") {
      size = 2
    }
    if len(piece) < size or not has(PERCENT, piece[1..size]) {
      fail_pattern(pattern)
    }
    out += PERCENT[piece[1..size]] + piece[size + 1..len(piece)]
  }
  return out
}

fn fail_pattern(pattern) {
  core.fail(said("type"), core.say1(said("'\{}' does not say how to write a date"), pattern),
    core.say1(said("y, m and d stand for its parts, as in \"\{}\""), said("yyyy-mm-dd")))
}

fn is_ascii_letter(c) {
  c = lower(c)
  return c >= "a" and c <= "z"
}

# What a word of a pattern stands for: yyyy, mm or yyyymmdd. Other words, such
# as the "de" of "d de m de yyyy", are nil.
fn in_letters(parts, word) {
  out = ""
  for run in runs_of(lower(word)) {
    c = run[1]
    if c == "y" or run == "aaaa" or run == "aa" {
      year = clock.in_digits(parts[1], 4)
      if len(run) == 2 {
        year = year[3..4]
      }
      out += year
    } else if c == "m" and len(run) <= 2 {
      out += clock.in_digits(parts[2], len(run))
    } else if (c == "d" or c == "j") and len(run) <= 2 {
      out += clock.in_digits(parts[3], len(run))
    } else {
      return nil
    }
  }
  return out
}
