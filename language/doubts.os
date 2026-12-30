# What can be read in two ways: 2026/12/28 looks like a date and is a
# subtraction, and "5" looks like a number and is a text. Such a program would
# run and give something that nobody meant, so it is a mistake, or at least a
# warning where one of the two is likely.

import "days"
import "habits"
import "languages"
import "messages"
import "tree"
import "../runtime/units"

# The doubts about a program: [{level, about, message, hint, start, end,
# fixes}, …]. `meant` gives the English name of the built-in function that a
# name stands for, or nil.
fn doubts_in(src, program, meant) {
  d = {
    src: src, meant: meant, found: [], typed: {}, texts: {}, dates: {}, spans: {}, pairs: {}, inside: {}, told: {},
    exact: {}
  }
  d.typed = always(program, e => is_typed(d, e))
  d.texts = always(program, is_text_date)
  d.dates = always(program, e => is_dated(d, e))
  if len(d.dates) > 0 {
    # end = start + 30 days
    d.dates = always(program, e => is_dated(d, e))
  }
  d.spans = always(program, e => is_span(d, e))
  d.pairs = always(program, e => is_pairs(d, e))
  tree.walk(program, node => look_at(d, node))
  # What somebody types is told about once, and where it cannot work first.
  for place in keys(d.told) {
    if not (d.told[place] in d.found) {
      push(d.found, d.told[place])
    }
  }
  return d.found
}

fn note(d, level, about, node, message, hint, fixes) {
  push(d.found, doubt(level, about, node, message, hint, fixes))
}

fn doubt(level, about, node, message, hint, fixes) {
  return {
    level: level, about: about, message: message, hint: hint,
    start: node.start, end: node.end, fixes: fixes
  }
}

fn look_at(d, node) {
  k = node.k
  if k == "bin" {
    if is_date(d, node) {
      note_date(d, node)
    } else if not look_at_function(d, node) and not look_for_milliseconds(d, node) and
        not not_called(d, node.a, false) and not not_called(d, node.b, false) {
      if not (node.op in ["+", "-"]) or
          not ((is_time(node.b) or is_dated(d, node.b)) and look_for_text_date(d, node, node.a) or
            is_dated(d, node.a) and node.op == "-" and look_for_text_date(d, node, node.b)) {
        look_at_typed(d, node, node.op, node.a, node.b)
      }
    }
  } else if k == "cmp" {
    for i, op in node.ops {
      a = node.items[i]
      b = node.items[i + 1]
      if op in ["==", "!="] {
        note_exact(d, [a, b])
      }
      # The two are functions where a program looks which one it has.
      if not not_called(d, a, op in ["==", "!="]) and not not_called(d, b, op in ["==", "!="]) and
          not (is_dated(d, b) and look_for_text_date(d, node, a)) and
          not (is_dated(d, a) and look_for_text_date(d, node, b)) {
        look_at_typed(d, node, op, a, b)
      }
    }
  } else if k == "num" {
    look_at_hour(d, node)
    look_at_money(d, node)
  } else if k == "call" {
    if node.f.k == "num" {
      note_product(d, node)
    }
    if len(node.args) > 1 {
      look_for_comma(d, node.args)
    }
    if node.f.k == "name" {
      called = d.meant(node.f.name)
      if called in ROUND {
        note_exact(d, node.args)
      }
      if called == "print" and len(node.args) == 1 {
        note_table(d, node, node.args[1])
      }
      if called != nil {
        for arg in node.args {
          not_called(d, arg, not (called in TAKE_VALUES))
        }
      }
    }
  } else if k == "list" {
    look_for_comma(d, node.items)
    for item in node.items {
      not_called(d, item, true)
    }
  } else if k == "index" {
    look_at_position(d, node)
  } else if k == "for" {
    look_at_pairs(d, node)
  } else if k == "interp" {
    for part in node.parts {
      if has(part, "code") {
        not_called(d, part.code, false)
      }
    }
  } else if k in ["field", "method"] {
    # What Python writes as random.randint(1, 6) has an answer of its own.
    of_random = node.a.k == "name" and d.meant(node.a.name) == "random"
    if not of_random and not_called(d, node.a, true) {
      return nil
    }
    if node.name in days.PARTS {
      look_for_text_date(d, node, node.a)
    } else if has(SPANS, node.name) and is_span(d, node.a) {
      note_span(d, node)
    }
  } else if k == "map" {
    for value in node.values {
      not_called(d, value, true)
    }
  } else if k in ["assign", "let"] and node.value != nil {
    not_called(d, node.value, true)
    if k == "assign" {
      look_at_sign(d, node)
    }
  }
}

let ROUND = ["round", "floor", "ceil", "format"]
# Functions that need nothing between their parentheses.
let NEED_NOTHING = ["today", "now", "random"]
# Functions that do something with values, and nothing with a function.
let TAKE_VALUES = [
  "print", "str", "format", "len", "num", "abs", "round", "floor", "ceil", "sqrt", "upper", "lower", "trim",
  "date", "time", "years_between", "months_between", "show_big", "heading"
]

# print(today) and "\{sum\}": the name of a function where only what it gives
# makes sense. `may_be` is whether another function could be meant to stand
# there, and only one that needs nothing is a mistake. Tells whether it noted
# something.
fn not_called(d, e, may_be) {
  if e.k != "name" {
    return false
  }
  english = d.meant(e.name)
  if english == nil or may_be and not (english in NEED_NOTHING) {
    return false
  }
  message = messages.say("'\{\}' is a function, and it is not called here", [e.name])
  if english in NEED_NOTHING {
    text = e.name + "()"
    note(d, "error", "name", e, message, messages.say("write \{\}", [text]),
      [{start: e.start, end: e.end, text: text}])
    return true
  }
  sample = first(filter(languages.FUNCTIONS, row => row.names[1] == english))
  hint = messages.say("it is called like this: \{\}",
    [replace(sample.example, english + "(", e.name + "(")])
  note(d, "error", "name", e, message, hint, [])
  return true
}

# x =- 1, which is not x -= 1.
fn look_at_sign(d, node) {
  before = d.src[node.target.end + 1..node.value.start]
  after = d.src[node.value.start + 1..node.value.end]
  sign = nil
  if node.value.k == "neg" and trim(before) == "=" and ends_with(before, "=") and len(after) > 1 and
      after[2] == " " {
    sign = "-"
  } else if trim(before) == "=+" and ends_with(before, " ") {
    sign = "+"
  }
  if sign == nil {
    return nil
  }
  value = trim(replace(after, "-", ""))
  shown = value
  if sign == "-" {
    shown = "-" + value
  }
  target = written(d, node.target)
  text = target + " " + sign + "= " + value
  note(d, "warning", "value", node,
    messages.say("\{0\} is not \{1\}: this gives \{2\} the value \{3\}", ["=" + sign, sign + "=", target, shown]),
    messages.say("did you mean '\{\}'?", [text]), [{start: node.target.start, end: node.value.end, text: text}])
}

# xs[len(xs) - 1], which is the last one where positions start at 0.
fn look_at_position(d, node) {
  b = node.b
  if b.k != "bin" or b.op != "-" or b.b.k != "num" or written(d, b.b) != "1" {
    return nil
  }
  list = nil
  if b.a.k == "call" and len(b.a.args) == 1 and b.a.f.k == "name" and d.meant(b.a.f.name) == "len" {
    list = b.a.args[1]
  } else if b.a.k == "method" and len(b.a.args) == 0 or b.a.k == "field" {
    if d.meant(b.a.name) == "len" {
      list = b.a.a
    }
  }
  if list != nil and written(d, list) == written(d, node.a) {
    text = written(d, node.a) + "[-1]"
    note(d, "warning", "value", node,
      messages.say("positions start at 1, so this is not the last one"),
      messages.say("did you mean '\{\}'?", [text]), [{start: node.start, end: node.end, text: text}])
  }
}

fn written(d, node) {
  return d.src[node.start + 1..node.end]
}

# [3 -1]: with a space before the - and none after it, that may be two values.
fn look_for_comma(d, items) {
  for e in items {
    if e.k == "bin" and e.op == "-" {
      gap = d.src[e.a.end + 1..e.b.start]
      if starts_with(gap, " ") and ends_with(gap, "-") {
        text = written(d, e)
        note(d, "warning", "value", e,
          messages.say("without a comma, \{\} is one value: a subtraction", [text]),
          messages.say("for two values write \{\}",
            [d.src[e.start + 1..e.a.end] + ", " + d.src[e.b.start..e.end]]),
          [{start: e.a.end, end: e.a.end, text: ","}])
      }
    }
  }
}

# ------------------------------------------------------------------- dates

# 2026/12/28, 12/28/2026 and 2026-1-5, without spaces.
fn is_date(d, node) {
  if not (node.op in ["-", "/"]) or node.a.k != "bin" or node.end - node.start > 10 {
    return false
  }
  return days.as_calculation(written(d, node)) != nil
}

fn note_date(d, node) {
  found = days.as_calculation(written(d, node))
  fixes = []
  if found.meant != nil {
    fixes = [{start: node.start, end: node.end, text: found.meant}]
  }
  note(d, "error", "value", node, found.message, found.hint, fixes)
}

# "2026-12-29" is a text, and "2026-12-29" + 3 days would only write the two
# next to each other. Tells whether it noted something.
fn look_for_text_date(d, node, e) {
  texts = []
  if is_text_date(e) {
    texts = [e]
  } else if e.k == "name" {
    texts = get(d.texts, e.name, [])
  }
  if len(texts) == 0 {
    return false
  }
  fixes = map(texts, t => {start: t.start, end: t.end, text: days.found_in(t.v)})
  if not any(d.found, f => f.fixes == fixes) {
    note(d, "error", "type", node,
      messages.say("\{\} is a text here, not a date", [d.src[texts[1].start + 1..texts[1].end]]),
      messages.say("write the date without quotes: \{\}", [fixes[1].text]), fixes)
  }
  return true
}

fn is_text_date(e) {
  return e.k == "text" and days.found_in(e.v) != nil
}

# Whether a value is surely a date, or a time to be added to one.
fn is_dated(d, e) {
  if e.k == "date" or e.k == "name" and has(d.dates, e.name) {
    return true
  }
  if e.k == "bin" and e.op in ["+", "-"] {
    return is_dated(d, e.a) and is_time(e.b)
  }
  return e.k == "call" and e.f.k == "name" and d.meant(e.f.name) in ["today", "date"]
}

fn is_time(e) {
  return e.k == "num" and e.unit != nil and units.dimension_of(e.unit) == {T: 1}
}

# 9時, which would be nine of something called 時.
fn look_at_hour(d, node) {
  if node.unit != nil and len(node.unit) == 1 and node.unit[1][1].name in ["時", "时", "시"] and
      node.unit[1][2] == 1 and contains("0123456789", d.src[node.start + 1]) {
    text = written(d, node)
    call = languages.named("time") + "(\"" + text + "\")"
    note(d, "error", "unit", node, messages.say("'\{\}' is not a number", [text]),
      messages.say("write a time of day as \{\}", [call]), [{start: node.start, end: node.end, text: call}])
  }
}

# Amounts of money that are meant to have more than two decimals: a result
# that is compared, or one to be rounded.
fn note_exact(d, items) {
  for e in items {
    d.exact[str(e.start)] = true
  }
}

# 1.250 € is how many countries write 1250 €.
fn look_at_money(d, node) {
  if node.unit == nil or len(node.unit) != 1 or node.unit[1][2] != 1 or
      node.unit[1][1].kind != "money" or has(d.exact, str(node.start)) {
    return nil
  }
  parts = split(node.text, ".")
  if len(parts) != 2 or len(parts[1]) > 3 or len(parts[2]) != 3 or parts[1] == "0" {
    return nil
  }
  decimals = parts[2]
  while ends_with(decimals, "0") {
    decimals = decimals[1..-2]
  }
  value = parts[1]
  if len(decimals) == 1 {
    decimals += "0"
  }
  if decimals != "" {
    value += "." + decimals
  }
  text = written(d, node)
  meant = replace(text, node.text, parts[1] + parts[2])
  note(d, "warning", "value", node,
    messages.say("in a program a point stands before the decimals, so this is \{\}", [replace(text, node.text, value)]),
    messages.say("did you mean '\{\}'?", [meant]), [{start: node.start, end: node.end, text: meant}])
}

# The time from one date to another.
fn is_span(d, e) {
  return e.k == "name" and has(d.spans, e.name) or
    e.k == "bin" and e.op == "-" and is_dated(d, e.a) and is_dated(d, e.b)
}

# (end - start).days, as in Python: the unit for value.
let SPANS = {days: "days", total_seconds: "s"}

fn note_span(d, node) {
  note_number_of(d, node, SPANS[node.name])
}

# `node` takes the number of a time, node.a, in another way than Osumium.
fn note_number_of(d, node, unit) {
  text = "." + languages.named("value") + "(\"" + unit + "\")"
  note(d, "error", "name", node,
    messages.say("the difference of two dates is a time with its unit, such as 28 days"),
    messages.say("for the number alone, write \{\}", [written(d, node.a) + text]),
    [{start: node.a.end, end: node.end, text: text}])
}

# (end - start) / (1000 * 60 * 60 * 24), where programs elsewhere count the
# milliseconds of a day.
fn look_for_milliseconds(d, node) {
  if node.op != "/" or node.a.k != "bin" or node.a.op != "-" or
      not is_dated(d, node.a.a) or not is_dated(d, node.a.b) or not (product(node.b) in [86400000, 86400]) {
    return false
  }
  note_number_of(d, node, "days")
  return true
}

# What numbers that are multiplied give, or nil.
fn product(e) {
  if e.k == "num" and e.unit == nil {
    return num(e.text) * e.number
  }
  if e.k == "bin" and e.op == "*" {
    a = product(e.a)
    b = product(e.b)
    if a != nil and b != nil {
      return a * b
    }
  }
  return nil
}

# --------------------------------------------------------------- functions

# print (1 + 2) * 3 and print -5: is the rest printed too? Tells whether it
# noted something.
fn look_at_function(d, node) {
  first = node.a
  while first.k == "bin" {
    first = first.a
  }
  if first.k == "name" {
    english = d.meant(first.name)
    if english == nil or written(d, first) != first.name {
      return false
    }
    if first == node.a {
      rest = trim(d.src[first.end + 1..node.end])
      note(d, "error", "type", node,
        messages.say("'\{\}' is a function, so nothing can be calculated with it", [first.name]),
        messages.say("did you mean '\{\}'?", [first.name + "(" + rest + ")"]),
        [
          {start: first.end, end: node.end - len(rest), text: "("},
          {start: node.end, end: node.end, text: ")"}
        ])
    }
    return true
  }
  if first.k == "call" and first.f.k == "name" and d.meant(first.f.name) == "print" {
    place = str(first.start)
    if not has(d.inside, place) {
      d.inside[place] = true
      name = first.f.name
      rest = trim(d.src[first.f.end + 1..node.end])
      note(d, "error", "type", node,
        messages.say("'\{\}' gives no value, so nothing can be calculated with it", [name]),
        messages.say("to show the result of all of it, write \{\}", [name + "(" + rest + ")"]),
        [
          {start: first.f.end, end: node.end - len(rest), text: "("},
          {start: node.end, end: node.end, text: ")"}
        ])
    }
    return true
  }
  return false
}

# 2(1 + 2)
fn note_product(d, node) {
  number = written(d, node.f)
  rest = trim(d.src[node.f.end + 1..node.end])
  note(d, "error", "type", node,
    messages.say("\{\} is a number and cannot be called", [number]),
    messages.say("did you mean '\{\}'?", [number + " * " + rest]),
    [{start: node.f.end, end: node.end - len(rest), text: " * "}])
}

# print(table(rows)), where a table shows itself
fn note_table(d, node, e) {
  if e.k != "call" or e.f.k != "name" or d.meant(e.f.name) != "table" {
    return nil
  }
  note(d, "error", "value", node,
    messages.say("'\{\}' shows the table by itself, without '\{\}'",
      [languages.named("table"), languages.named("print")]),
    habits.written_so(d.src[e.start + 1..e.end]),
    [{start: node.start, end: e.start, text: ""}, {start: e.end, end: node.end, text: ""}])
}

# for name, price in [["tea", 3], ["coffee", 4.5]]: elsewhere each name gets a
# part of the item, and in Osumium the first one its number.
fn look_at_pairs(d, node) {
  if node.b == nil or not is_pairs(d, node.iter) {
    return nil
  }
  # What the program does with the two: whether it knows what they are, and
  # whether it takes the second one for a single value.
  uses = {known: false, single: false}
  tree.walk(node.body, e => note_use(d, node, e, uses))
  if uses.known {
    return nil
  }
  level = "warning"
  if uses.single {
    level = "error"
  }
  item = d.src[node.iter.start + 1..node.iter.end]
  if node.iter.k == "name" {
    pairs = d.pairs[node.iter.name][1]
    if pairs.k == "list" {
      item = d.src[pairs.items[1].start + 1..pairs.items[1].end]
    }
  } else if node.iter.k == "list" {
    item = d.src[node.iter.items[1].start + 1..node.iter.items[1].end]
  }
  brace = node.iter.end
  while brace < len(d.src) and d.src[brace + 1] != "\{" {
    brace += 1
  }
  meant = habits.loop_over_lists(d.src, node.start, brace, [node.a, node.b],
    d.src[node.iter.start + 1..node.iter.end], nil)
  head = {start: node.start, end: node.iter.end}
  note(d, level, "value", head,
    messages.say("'\{\}' is the number 1, 2, 3, … here, and '\{\}' the whole item, such as \{\}",
      [node.a, node.b, item]),
    habits.written_so(meant.text), meant.fixes)
}

fn is_named(e, name) {
  return e != nil and e.k == "name" and e.name == name
}

fn note_use(d, node, e, uses) {
  k = e.k
  if k == "index" or k == "field" or k == "method" {
    if is_named(e.a, node.b) {
      uses.known = true
    }
  } else if k == "for" {
    if is_named(e.iter, node.b) {
      uses.known = true
    }
  } else if k in ["assign", "let", "return"] {
    if is_named(get(e, "value"), node.b) {
      uses.known = true
    }
    if k == "assign" and e.op != nil and is_named(e.value, node.b) {
      uses.known = false
      uses.single = true
    }
  } else if k == "bin" {
    if is_named(e.a, node.a) or is_named(e.b, node.a) {
      uses.known = true
    } else if is_named(e.a, node.b) or is_named(e.b, node.b) {
      uses.single = true
    }
  } else if k == "cmp" {
    if any(e.items, one => is_named(one, node.a)) and any(e.items, is_a_number) {
      uses.known = true
    } else if any(e.items, one => is_named(one, node.b)) and any(e.items, is_a_number) {
      uses.single = true
    }
  } else if k == "call" and any(e.args, arg => is_named(arg, node.b)) {
    called = nil
    if e.f.k == "name" {
      called = d.meant(e.f.name)
    }
    if called == nil or called == "len" or not (called in TAKE_VALUES) {
      uses.known = true
    } else if not (called in ["print", "str"]) {
      uses.single = true
    }
  }
}

# A list of lists with two items each, which are not both numbers as in a
# matrix, or what a function makes of such a list.
fn is_pairs(d, e) {
  if e.k == "list" {
    return len(e.items) > 0 and
      all(e.items, one => one.k == "list" and len(one.items) == 2 and not all(one.items, is_a_number))
  }
  if e.k == "name" {
    return has(d.pairs, e.name)
  }
  if e.k == "call" and e.f.k == "name" {
    called = d.meant(e.f.name)
    return called == "zip" and len(e.args) == 2 or
      called in ["sorted", "filter", "reverse", "unique"] and len(e.args) > 0 and is_pairs(d, e.args[1])
  }
  if e.k == "method" {
    return d.meant(e.name) in ["sorted", "filter", "reverse", "unique"] and is_pairs(d, e.a)
  }
  return false
}

# ------------------------------------------------------- what somebody types

# The variables that always have a value of one kind: {name: [the values]}.
fn always(program, is_one) {
  found = {}
  others = {}
  tree.walk(program, node => {
    for name in tree.names_of(node) {
      if node.k in ["assign", "let"] and node.value != nil and get(node, "op") == nil and is_one(node.value) {
        found[name] = get(found, name, []) + [node.value]
      } else {
        others[name] = true
      }
    }
    if node.k in ["fn", "lambda"] {
      for name in node.params {
        others[name] = true
      }
    }
  })
  return filter(found, (all, name) => not has(others, name))
}

# input("How many? "): a text. In a window, input("How many", 4) is a number.
fn is_typed(d, e) {
  return e.k == "call" and e.f.k == "name" and len(e.args) < 2 and d.meant(e.f.name) == "input" and
    all(e.args, a => a.k != "named")
}

# The calls of `input` that an operand comes from, or [].
fn sources(d, e) {
  if is_typed(d, e) {
    return [e]
  }
  if e.k == "name" {
    return get(d.typed, e.name, [])
  }
  return []
}

fn is_a_number(e) {
  return e.k == "num" or e.k == "percent" or e.k == "neg" and is_a_number(e.a)
}

fn look_at_typed(d, node, op, a, b) {
  left = sources(d, a)
  right = sources(d, b)
  if len(left) + len(right) == 0 {
    return nil
  }
  level = nil
  if op in ["-", "/", "mod", "^"] {
    level = "error"
  } else if op in ["+", "==", "!=", "<", "<=", ">", ">="] and
      (is_a_number(a) or is_a_number(b) or op != "+" and (is_dated(d, a) or is_dated(d, b))) {
    level = "error"
  } else if op == "*" or op == "+" and len(left) > 0 and len(right) > 0 {
    level = "warning"
  }
  if level == nil {
    return nil
  }
  shown = a
  calls = left
  if len(left) == 0 {
    shown = b
    calls = right
  } else if len(right) > 0 and right != left {
    calls = left + right
  }
  number = languages.named("num")
  other = b
  if len(left) == 0 {
    other = a
  }
  dated = is_dated(d, other) or is_time(other) and op in ["+", "-"]
  if dated {
    number = languages.named("date")
  }
  call = calls[1]
  fixes = []
  for one in calls {
    push(fixes, {start: one.start, end: one.start, text: number + "("})
    push(fixes, {start: one.end, end: one.end, text: ")"})
  }
  name = call.f.name
  message = messages.say("'\{\}' is a text: '\{\}' gives what somebody types as a text",
    [written(d, shown), name])
  if level == "warning" {
    message = messages.say("this calculates with texts, not with numbers: 5 \{\} 3 becomes \{\}",
      ["+", "53"])
    if op == "*" {
      message = messages.say("this calculates with texts, not with numbers: 5 \{\} 3 becomes \{\}",
        ["*", "555"])
    }
  }
  hint = messages.say("for a number, write \{\}", [number + "(" + name + "(…))"])
  if dated {
    hint = messages.say("for a date, write \{\}", [number + "(" + name + "(…))"])
  }
  one = doubt(level, "type", node, message, hint, fixes)
  places = map(calls, c => str(c.start))
  if any(places, p => has(d.told, p) and (d.told[p].level == "error" or level == "warning")) {
    return nil
  }
  for p in places {
    d.told[p] = one
  }
}
