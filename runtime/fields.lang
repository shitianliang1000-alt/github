# What people type, as values, and values as people read them. A field has a
# value from the start, and that says what can be typed: next to 12000円 a
# number of yen, and next to 5 any number.

import "core"
import "numbers"
import "page"
import "world"

# What kind of field a value needs.
fn kind_of(value, name) {
  t = type(value)
  if value == nil {
    return "text"
  }
  if t == "date" {
    return "date"
  }
  if t == "string" {
    if contains(value, "\n") {
      return "long"
    }
    return "text"
  }
  if t == "bool" {
    return "check"
  }
  if t == "number" {
    return "number"
  }
  if core.rt_is_amount(value) {
    return "amount"
  }
  core.rt_bad_arg(2, name, said("a text, a number or an amount"), value)
}

# What stands between the thousands for people who would read 1,250 as 1.25:
# the rules of their languages ask for a space. No line ends there.
let SPACE = "\u{a0}"

fn grouped(x) {
  if writes_commas() {
    return replace(format(x), ",", SPACE)
  }
  return format(x)
}

# A plain number for people: 12,500 and 0.3333…, but 2026.
fn plain(x) {
  text = str(x)
  if len(text) <= 4 {
    return text
  }
  if x <= -10000 or x >= 10000 {
    text = grouped(x)
  }
  point = index_of(text, ".")
  if point != nil and len(text) > point + 4 and not contains(text, "e") {
    text = text[1..point + 4]
    if not ends_with(text, "…") {
      text += "…"
    }
  }
  return text
}

# The same for the number of an amount, where 1,200 is never a year.
fn of_amount(x) {
  text = grouped(x)
  if len(text) <= 4 {
    return text
  }
  point = index_of(text, ".")
  if point != nil and len(text) > point + 4 {
    text = text[1..point + 4] + "…"
  }
  return text
}

# What stands before and after the number of an amount: ["$", ""], ["", "kg"].
# `n` is the number that it stands next to, if there is only one: 1 day, but 2
# days.
fn marks_of(value, n = 2) {
  if not core.rt_is_amount(value) {
    return ["", ""]
  }
  unit = core.rt_unit_of(value)
  # A number that is like n, and short.
  sample = 2
  if abs(n) == 1 {
    sample = 1
  } else if abs(n) < 2 and not unit.cents {
    sample = 1.5
  }
  written = format(core.rt_amount(sample, unit))
  i = index_of(written, str(sample))
  end = i + len(str(sample))
  after = ""
  if end <= len(written) {
    after = trim(written[end..len(written)])
  }
  before = ""
  if i > 1 {
    before = written[1..i - 1]
  }
  return [before, after]
}

# The number in a value as people read it, without its unit.
# `cents` is whether an amount of money has them although they are 0.
fn number_text(value, cents = false) {
  if core.rt_is_amount(value) {
    text = of_amount(core.rt_number_of(value))
    if core.rt_unit_of(value).cents {
      if len(text) > 2 and text[-2] == "." {
        text += "0"
      } else if cents and not contains(text, ".") {
        text += ".00"
      }
    }
    return text
  }
  return plain(value)
}

# A value as it is shown in a table, for example.
fn shown(value, cents = false) {
  if value == nil {
    return ""
  }
  if core.rt_is_amount(value) {
    marks = marks_of(value, core.rt_number_of(value))
    text = number_text(value, cents)
    if marks[1] != "" {
      if starts_with(text, "-") {
        return "-" + marks[1] + text[2..len(text)] + marks[2]
      }
      return marks[1] + text + marks[2]
    }
    return text + apart(marks[2]) + marks[2]
  }
  if type(value) == "number" {
    return plain(value)
  }
  return str(value)
}

# Most units have a space before them: 5 kg and 36 €, but 1,200円 and 10%.
fn apart(unit) {
  if unit == "" or core.rt_is_tight(unit) {
    return ""
  }
  return " "
}

# What the field for a value has in it when nobody has typed yet.
fn text_of(value) {
  if value == nil {
    return ""
  }
  if type(value) in ["string", "date"] {
    return str(value)
  }
  # Nobody types that space.
  return replace(number_text(value), SPACE, "")
}

# Whether the person who reads writes 1.250,5 for 1250.5.
fn writes_commas() {
  return said("en") in ["es", "fr", "pt"]
}

# The number in a typed text: \{value\}, which is nil if there is none, or
# \{problem\}. `commas` is whether 3,20 can be 3.2, because people write it so
# or their keys have no point.
fn number_in(text, commas) {
  value = numbers.rt_in_text(text)
  if not commas {
    return {value: value}
  }
  other = numbers.rt_with_commas(text)
  if value == nil or other == nil or value == other {
    if value == nil {
      value = other
    }
    return {value: value}
  }
  if contains(text, ",") and not writes_commas() {
    # The field itself has such numbers: 12,000.
    return {value: value}
  }
  return {problem: core.say2(said("this can be \{} or \{}: write one of them"), clear(other), clear(value))}
}

# A number that can be read in one way only: 1.2340 for 1.234.
fn clear(value) {
  if core.rt_is_amount(value) {
    value = core.rt_number_of(value)
  }
  text = str(value)
  if len(text) > 4 and text[-4] == "." {
    text += "0"
  }
  return text
}

# Reads what somebody typed in a field of this kind, where `sample` is the
# value it had at the start: \{value\} or \{problem\}. `commas` is whether the
# keys for numbers have a comma for the decimals.
fn read(text, kind, sample, commas = false) {
  if kind in ["text", "long"] {
    return {value: text}
  }
  text = trim(text)
  if kind == "date" {
    value = core.rt_read_date(text)
    if value == nil {
      return {problem: said("write a date here, such as 2026-12-29")}
    }
    return {value: value}
  }
  if text == "" {
    return {problem: said("write a number here")}
  }
  typed = number_in(core.rt_usual(text), commas or writes_commas())
  if has(typed, "problem") {
    return typed
  }
  value = typed["value"]
  if value == nil {
    return {problem: said("this is not a number")}
  }
  if kind == "number" {
    if core.rt_is_amount(value) {
      return {problem: said("write only the number, without a unit")}
    }
    return {value: value}
  }
  if not core.rt_is_amount(value) {
    return {value: core.rt_amount(value, core.rt_unit_of(sample))}
  }
  value = page.rt_in_unit(value, core.rt_amount(1, core.rt_unit_of(sample)))
  if value == nil {
    marks = marks_of(sample)
    return {problem: core.say1(said("write an amount in \{} here"), marks[1] + marks[2])}
  }
  return {value: value}
}

# ---------------------------------------------------------------- in the terminal

# input("Total", 12000円) without a window: an empty line, or no more input,
# gives the value.
fn b_input_or(question, value) {
  kind = kind_of(value, named("input"))
  if kind == "check" {
    return yes_or_no(question, value)
  }
  hint = ""
  if value != nil and value != "" {
    hint = " [" + shown(value) + "]"
  }
  while true {
    text = world.b_input_after(str(question) + hint + ": ")
    if text == nil or trim(text) == "" {
      return value
    }
    found = read(text, kind, value)
    if has(found, "value") {
      return found.value
    }
    print(found.problem)
  }
}

fn yes_or_no(question, value) {
  hint = " [y/N]: "
  if value {
    hint = " [Y/n]: "
  }
  text = world.b_input_after(str(question) + hint)
  if text == nil or trim(text) == "" {
    return value
  }
  return lower(trim(text))[1] in ["y", "はい"[1], "是", "네"[1], "s", "o", "1"]
}
