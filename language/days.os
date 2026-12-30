# Dates as programs write them: 2026-12-29 and 2026年12月29日. Days are counted
# as the runtime does (see ../runtime/calendar.os), from January 1, 1970.

import "messages"

# What stands after the year, the month and the day.
let MARKS = {"-": ["-", ""], "年": ["月", "日"], "년": ["월", "일"]}

# The parts of a date that a program asks for: day.year.
let PARTS = split(
  "year month day weekday year_month 年 月 日 曜日 年月 星期 년 월 일 요일 연월 año mes día " +
  "día_semana año_mes année mois jour jour_semaine année_mois ano mês dia dia_semana ano_mês", " "
)

fn is_leap(year) {
  return year mod 4 == 0 and (year mod 100 != 0 or year mod 400 == 0)
}

fn days_in(year, month) {
  if month == 2 {
    if is_leap(year) {
      return 29
    }
    return 28
  }
  if month in [4, 6, 9, 11] {
    return 30
  }
  return 31
}

fn is_day(year, month, day) {
  return year >= 1 and month >= 1 and month <= 12 and day >= 1 and day <= days_in(year, month)
}

# The number of the day of a date such as "2026-12-29".
fn number_of(text) {
  year = num(text[1..4])
  month = num(text[6..7])
  # Years that begin in March have their extra day at the end.
  month -= 2
  if month <= 0 {
    month += 12
    year -= 1
  }
  years = 365 * year + floor(year / 4) - floor(year / 100) + floor(year / 400)
  return years + floor((153 * (month - 1) + 2) / 5) + num(text[9..10]) - 1 - 719468
}

# 2026-12-29, from its parts as numbers.
fn written(year, month, day) {
  return digits(year, 4) + "-" + digits(month, 2) + "-" + digits(day, 2)
}

fn digits(n, size) {
  text = str(n)
  while len(text) < size {
    text = "0" + text
  }
  return text
}

# What a text such as 12/28/2026 can mean as a date: none, one or two dates.
fn meanings(parts) {
  sizes = map(parts, part => len(part))
  numbers = map(parts, part => num(part))
  if sizes[1] == 4 {
    ways = [[1, 2, 3]]
  } else if sizes[3] == 4 {
    ways = [[3, 1, 2], [3, 2, 1]]
  } else {
    return []
  }
  if max(sizes) != 4 or min(sizes) < 1 or len(filter(sizes, size => size > 2)) != 1 {
    return []
  }
  found = []
  for way in ways {
    year = numbers[way[1]]
    month = numbers[way[2]]
    day = numbers[way[3]]
    if is_day(year, month, day) and not (written(year, month, day) in found) {
      push(found, written(year, month, day))
    }
  }
  return found
}

# The date that a text is, or nil.
fn found_in(text) {
  for ways in [["-", "-", ""], ["/", "/", ""], ["年", "月", "日"], ["년", "월", "일"]] {
    parts = parts_of(text, ways)
    if parts != nil and len(parts[1]) == 4 {
      return get(meanings(parts), 1)
    }
  }
  return nil
}

# The three numbers of a date as texts, each with the sign that follows it, or
# nil: ["2026", "1", "5"] for 2026年1月5日.
fn parts_of(text, signs) {
  parts = []
  rest = text
  for sign in signs {
    part = rest
    if sign != "" {
      i = index_of(rest, sign)
      if i == nil {
        return nil
      }
      part = rest[1..i - 1]
      rest = rest[i + 1..len(rest)]
    }
    part = trim(part)
    if part == "" or not all(chars(part), c => c >= "0" and c <= "9") {
      return nil
    }
    push(parts, part)
  }
  if signs[3] != "" and rest != "" {
    return nil
  }
  return parts
}

# A date that is written as a calculation, such as 2026/12/28: {message, hint,
# meant}, where `meant` is the date if only one can be meant; nil for a text
# that is no date.
fn as_calculation(text) {
  sign = "/"
  if contains(text, "-") {
    sign = "-"
  }
  parts = parts_of(text, [sign, sign, ""])
  if parts == nil {
    return nil
  }
  found = meanings(parts)
  if len(found) == 0 {
    return nil
  }
  # The parts of it are no dates of their own.
  spread = join(map(parts, part => str(num(part))), " " + sign + " ")
  made = {
    message: messages.say("\{\} is not a date here, but a calculation", [text]),
    hint: messages.say("write the date as \{\}; to calculate, use spaces: \{\}", [found[1], spread]),
    meant: found[1]
  }
  if len(found) > 1 {
    made.hint = messages.say(
      "write the date as \{\} or \{\}; to calculate, use spaces: \{\}", found + [spread])
    made.meant = nil
  }
  return made
}
