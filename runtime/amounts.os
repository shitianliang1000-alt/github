# Numbers with a unit: 5 km, 3万円, 20 °C, 10%. units.os knows the units;
# this file calculates with amounts, compares them and shows them. Only
# programs that use units have it: where core.os asks for AMOUNTS == 1, the
# compiler leaves out what is only for them.
#
# An amount is its number and its unit (see core.os). Units that are equal
# are one and the same map:
#
#   terms              what it is made of (see units.os): km/h is km to the
#                      power of 1 and h to the power of -1
#   key                the same as a text: "km 1 h -1"
#   dimension, scale   of all of it
#   part               whether it is a percentage, such as 10% or 3割
#   on_scale           whether it is a temperature: a place on a scale
#   shown              how it is written: "km/h"
#   money              the money of a price or an amount of money, or nil
#   sign, rest         $ and /kWh of $0.17/kWh; "" for a unit that has no
#                      sign to go before the number
#   cents              whether there are two digits after the point: $5.50
#   tight              whether there is no space before it: 5円
#   plain              for 万円 the unit 円, or nil
#   rates, products, quotients, powers
#                      what was worked out with it, by the keys of the others

import "core"
import "numbers"
import "units"

# The units that the program has used so far, by their keys.
let UNITS = {}
# The money that has no cents, or none that anybody uses.
let NO_CENTS = ["¤JPY", "¤KRW", "¤VND", "¤CLP"]
# How many degrees one radian is.
let DEGREES = 57.29577951308232
let LARGEST_POWER = 64
# The hands of a clock, with their seconds.
let HANDS = [["h", 3600], ["m", 60], ["s", 1]]
# What stands after hours, minutes and seconds in words.
let HAND_WORDS = ["時时点點시h", "分분m", "秒초s"]
# The two halves of the day, on a clock with 12 hours.
let HALVES = [["am", "a.m.", "午前", "上午", "오전"], ["pm", "p.m.", "午後", "下午", "오후"]]

# ------------------------------------------------------------------ units

fn unit_of(terms) {
  key = join(map(terms, term => term[1].name + " " + term[2]), " ")
  if not has(UNITS, key) {
    UNITS[key] = new_unit(key, terms)
  }
  return UNITS[key]
}

# The unit of a key: this is how the compiler writes the units of a program.
fn unit_for(key) {
  if has(UNITS, key) {
    return UNITS[key]
  }
  words = split(key, " ")
  terms = []
  for i in steps(1, len(words), 2) {
    power = num(words[i + 1])
    for term in units.meant(words[i], 1).terms {
      push(terms, [term[1], term[2] * power])
    }
  }
  return unit_of(terms)
}

fn new_unit(key, terms) {
  u = {
    key: key, terms: terms, dimension: units.dimension_of(terms),
    scale: units.scale_of(terms), part: false, on_scale: false,
    shown: written(terms), money: nil, sign: "", rest: "", cents: false,
    tight: false, plain: nil, forms: nil, rates: {}, products: {}, quotients: {},
    powers: {}
  }
  above = filter(terms, term => term[2] > 0)
  if len(terms) == 1 and terms[1][2] == 1 {
    only = terms[1][1]
    u.part = only.kind == "part"
    u.on_scale = only.kind == "temperature"
    u.plain = plain_unit(only.name)
    u.forms = units.forms(only.name)
  }
  if len(above) == 1 and above[1][2] == 1 and above[1][1].kind == "money" {
    money = above[1][1]
    u.money = money
    u.cents = u.plain == nil and not (keys(money.dimension)[1] in NO_CENTS)
    if money.name in units.SIGNS {
      u.sign = money.name
      u.rest = after(u.shown, len(money.name))
      if u.sign == "R$" {
        # R$ 5, as it is written in Brazil.
        u.sign = "R$ "
      }
    }
  }
  if len(above) > 0 {
    u.tight = core.rt_is_tight(above[1][1].name)
  }
  return u
}

# 円 for 万円, or nil for a unit that does not start with such a word.
fn plain_unit(name) {
  rest = name
  while rest != "" and rest[1] in units.STARTS {
    rest = after(rest, 1)
  }
  if rest == "" or len(rest) == len(name) {
    return nil
  }
  return unit_of(units.meant(rest, 1).terms)
}

# A text without its first n characters.
fn after(text, n) {
  if len(text) <= n {
    return ""
  }
  return text[n + 1..len(text)]
}

# km/h, m², $·kg/(m·s), 1/h
fn written(terms) {
  above = []
  below = []
  for term in terms {
    power = abs(term[2])
    name = units.shown_name(term[1].name)
    if term[2] < 0 and units.forms(name) != nil {
      # 10 kWh/day, also for 300 kWh / 30 days
      name = units.forms(name).one
    }
    if power > 1 {
      name += units.superscript(power)
    }
    if term[2] > 0 {
      push(above, name)
    } else {
      push(below, name)
    }
  }
  if len(above) == 0 {
    above = ["1"]
  }
  if len(below) == 0 {
    return join(above, "·")
  } else if len(below) == 1 {
    return join(above, "·") + "/" + below[1]
  }
  return join(above, "·") + "/(" + join(below, "·") + ")"
}

# The number x in one unit as a number in another one; nil if they measure
# different things.
fn turned(x, from, target) {
  if from.key == target.key {
    return x
  }
  if from.on_scale and target.on_scale {
    a = from.terms[1][1]
    b = target.terms[1][1]
    return (x + a.offset) * a.scale * (1 / b.scale) - b.offset
  }
  if not has(from.rates, target.key) {
    rate = nil
    if from.dimension == target.dimension {
      rate = from.scale / target.scale
    }
    from.rates[target.key] = rate
  }
  if from.rates[target.key] == nil {
    return nil
  }
  return x * from.rates[target.key]
}

# x of a unit; a plain number when nothing is left of the unit.
fn amount_of(x, terms) {
  if len(terms) == 0 {
    return x
  }
  return core.rt_amount(x, unit_of(terms))
}

# ------------------------------------------------------------- arithmetic

# At least one of a and b is an amount, here and below. What core.rt_number_of
# gives is nil for a value that is no number at all.
fn add(a, b) {
  return together(a, b, 1)
}

fn subtract(a, b) {
  return together(a, b, -1)
}

fn together(a, b, sign) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  x = core.rt_number_of(a)
  y = core.rt_number_of(b)
  if x == nil or y == nil {
    if sign > 0 {
      core.fail_pair(said("\{} and \{} cannot be added"), a, b)
    }
    core.fail_pair(said("\{} and \{} cannot be subtracted"), a, b)
  }
  if v != nil and v.part and (u == nil or not u.part) {
    # 1000円 + 10% is 1100円.
    return core.rt_like(a, x * (1 + sign * (y * v.scale)))
  }
  if u != nil and v != nil {
    want_one_scale(a, u, b, v)
    z = turned(y, v, u)
    if z == nil {
      fail_units(a, u, b, v, sign)
    }
    return core.rt_like(a, x + sign * z)
  }
  # 0 is 0 in any unit.
  if v == nil {
    if y == 0 {
      return a
    }
    fail_plain(a, u, a, b, sign)
  }
  if x == 0 {
    return core.rt_like(b, sign * y)
  }
  fail_plain(b, v, a, b, sign)
}

fn multiply(a, b) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  x = core.rt_number_of(a)
  y = core.rt_number_of(b)
  if x == nil or y == nil {
    core.fail_pair(said("\{} and \{} cannot be multiplied"), a, b)
  }
  # 10% of something is the same kind of thing.
  if u != nil and u.part {
    return core.rt_like(b, y * (x * u.scale))
  }
  if v != nil and v.part {
    return core.rt_like(a, x * (y * v.scale))
  }
  if v == nil {
    return core.rt_like(a, x * y)
  }
  if u == nil {
    return core.rt_like(b, x * y)
  }
  if not has(u.products, v.key) {
    u.products[v.key] = units.combine(u.terms, v.terms, 1)
  }
  all = u.products[v.key]
  return amount_of(x * y * all.number, all.terms)
}

fn divide(a, b) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  x = core.rt_number_of(a)
  y = core.rt_number_of(b)
  if x == nil or y == nil {
    core.fail_pair(said("\{} and \{} cannot be divided"), a, b)
  }
  if v == nil {
    return core.rt_like(a, x / y)
  }
  share = u != nil and u.part
  if share {
    x = x * u.scale
  }
  if v.part {
    y = y * v.scale
    if share {
      return x / y
    }
    return core.rt_like(a, x / y)
  }
  if u == nil or share {
    return amount_of(x / y, to_the(v, -1))
  }
  want_one_scale(a, u, b, v)
  if not has(u.quotients, v.key) {
    u.quotients[v.key] = units.combine(u.terms, v.terms, -1)
  }
  all = u.quotients[v.key]
  return amount_of(x / y * all.number, all.terms)
}

fn rest_of(a, b) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  x = core.rt_number_of(a)
  y = core.rt_number_of(b)
  if u == nil or y == nil {
    core.fail_pair(said("\{} and \{} cannot be used with mod"), a, b)
  }
  if v != nil {
    want_one_scale(a, u, b, v)
    y = turned(y, v, u)
    if y == nil {
      fail_units(a, u, b, v, 0)
    }
  }
  return core.rt_like(a, x mod y)
}

fn to_power(a, b) {
  if core.rt_is_amount(b) {
    core.fail(said("unit"), said("an exponent (right of ^) cannot have a unit"), nil)
  }
  u = core.rt_unit_of(a)
  x = core.rt_number_of(a)
  if type(b) != "number" {
    core.fail_pair(said("\{} and \{} cannot be raised to a power"), a, b)
  }
  if u.part {
    return (x * u.scale) ^ b
  }
  if b != floor(b) or abs(b) > LARGEST_POWER {
    core.fail(said("unit"),
      said("a quantity can only be raised to a whole-number power (e.g. (3 m)^2)"), nil)
  }
  return amount_of(x ^ b, to_the(u, b))
}

# The terms of a unit to a power.
fn to_the(u, power) {
  if not has(u.powers, power) {
    raised = map(u.terms, term => [term[1], term[2] * power])
    u.powers[power] = filter(raised, term => term[2] != 0)
  }
  return u.powers[power]
}

# v -> unit, where `sample` is 1 of the unit.
fn convert(v, sample) {
  target = on_the_side_of(core.rt_unit_of(sample), core.rt_unit_of(v))
  x = core.rt_number_of(v)
  if x == nil {
    core.fail_kind(said("a \{} cannot be converted to a unit"), v)
  }
  u = core.rt_unit_of(v)
  from = u
  if u == nil {
    from = unit_of([])
  }
  y = turned(x, from, target)
  if y == nil and u == nil and x == 0 {
    # A sum that has nothing in it is 0 km too.
    y = x
  }
  if y == nil {
    if u == nil {
      hint = core.say2(
        said("give the number a unit first (e.g. 5 km -> m); to attach a unit write \{} * 1\{}"),
        str(x), trim(attached(target, 2, "")))
    } else {
      hint = why(u, target)
    }
    t = said("\{} (\{}) cannot be converted to \{} (\{})")
    core.fail(said("unit"),
      core.say4(t, str(v), measures(from), target.shown, measures(target)), hint)
  }
  return core.rt_amount(y, target)
}

# x% for a number that is worked out: (1 + 2)%.
# x -> €/kWh: the sign stays on the side where x has it.
fn on_the_side_of(target, u) {
  if u == nil or u.money == nil or target.money == nil or u.money.name == target.money.name or
      units.shown_name(u.money.name) != units.shown_name(target.money.name) {
    return target
  }
  terms = []
  for term in target.terms {
    if term[1].name == target.money.name {
      push(terms, [u.money, term[2]])
    } else {
      push(terms, term)
    }
  }
  return unit_of(terms)
}

fn percent(x) {
  if type(x) != "number" {
    t = said("% can only follow a number (not a \{})")
    hint = core.say1(said("for the remainder write 10 \{} 3"), word("mod"))
    core.fail(said("type"), core.say1(t, core.kind_name(x)), hint)
  }
  return core.rt_amount(x, unit_for("% 1"))
}

# 20 °C + 68 °F: is 68 °F a temperature, or how much warmer it gets?
fn want_one_scale(a, u, b, v) {
  if not (u.on_scale and v.on_scale) or u.terms[1][1].offset == v.terms[1][1].offset {
    return nil
  }
  shown = str(b)
  t = said("\{} and \{} are on different temperature scales")
  hint = core.say1(said("convert one of them first: (\{})"), shown + " -> " + u.shown)
  core.fail(said("unit"), core.say2(t, str(a), shown), hint)
}

# --------------------------------------------------------------- comparing

# -1, 0 or 1 when a is less than, equal to or more than b, and nil when they
# cannot be compared: a unit is missing or wrong.
fn compared(a, b) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  x = core.rt_number_of(a)
  y = core.rt_number_of(b)
  if u != nil and v != nil {
    y = turned(y, v, u)
  } else if u != nil and u.part {
    x = x * u.scale
  } else if v != nil and v.part {
    y = y * v.scale
  } else if x != 0 and u == nil or y != 0 and v == nil {
    return nil
  }
  if y == nil {
    return nil
  } else if x < y {
    return -1
  } else if x > y {
    return 1
  }
  return 0
}

# The number of x, for x in 1..10, where `end` is one of the ends.
fn in_range(x, end) {
  u = core.rt_unit_of(x)
  if u.part {
    return core.rt_number_of(x) * u.scale
  }
  if compared(x, end) == nil {
    fail_compare(x, end)
  }
  return core.rt_number_of(x)
}

# Two numbers, at least one of them with a unit, that cannot be compared.
fn fail_compare(a, b) {
  u = core.rt_unit_of(a)
  v = core.rt_unit_of(b)
  if u != nil and v != nil {
    t = said("cannot compare \{} (\{}) with \{} (\{})")
    core.fail(said("unit"),
      core.say4(t, str(a), measures(u), str(b), measures(v)), why(u, v))
  }
  t = said("cannot compare a quantity with a plain number: \{} and \{}")
  if u == nil {
    core.fail(said("unit"), core.say2(t, str(a), str(b)), with_unit(v, a))
  }
  core.fail(said("unit"), core.say2(t, str(a), str(b)), with_unit(u, b))
}

# --------------------------------------------------------------- mistakes

# A unit in words: "length", "money (USD)".
fn measures(u) {
  return units.described(u.dimension, in_words)
}

# The name of a dimension in the language of the person who runs the program.
fn in_words(name, values) {
  if len(values) > 0 {
    return core.say1(said("money (\{})"), values[1])
  }
  names = {
    "plain number": said("plain number"),
    length: said("length"),
    area: said("area"),
    volume: said("volume"),
    mass: said("mass"),
    time: said("time"),
    temperature: said("temperature"),
    speed: said("speed"),
    energy: said("energy"),
    power: said("power"),
    "electric current": said("electric current"),
    "electric charge": said("electric charge"),
    voltage: said("voltage"),
    frequency: said("frequency"),
    pressure: said("pressure"),
    "data size": said("data size"),
    "data rate": said("data rate"),
    angle: said("angle")
  }
  return names[name]
}

# a + b, a - b (`sign` is -1) or a mod b (0) with units that do not match.
fn fail_units(a, u, b, v, sign) {
  if sign > 0 {
    t = said("units do not match: \{} (\{}) and \{} (\{}) cannot be added")
  } else if sign < 0 {
    t = said("units do not match: \{} (\{}) and \{} (\{}) cannot be subtracted")
  } else {
    t = said("units do not match: \{} (\{}) and \{} (\{}) cannot be used with mod")
  }
  hint = why(u, v)
  if u.part and sign != 0 {
    hint = percentage_last(a, b, sign)
  }
  core.fail(said("unit"), core.say4(t, str(a), measures(u), str(b), measures(v)), hint)
}

# The amount q of the unit u and a plain number, which are a and b.
fn fail_plain(q, u, a, b, sign) {
  if sign > 0 {
    t = said("a quantity (\{}) and a plain number cannot be added")
  } else {
    t = said("a quantity (\{}) and a plain number cannot be subtracted")
  }
  if core.rt_is_amount(a) and u.part {
    hint = percentage_last(a, b, sign)
  } else if core.rt_is_amount(a) {
    hint = with_unit(u, b)
  } else {
    hint = with_unit(u, a)
  }
  core.fail(said("unit"), core.say1(t, str(q)), hint)
}

fn with_unit(u, x) {
  return core.say1(said("give the number a unit too (e.g. \{})"), str(core.rt_amount(x, u)))
}

# 10% + 1000: 10 percent more than what?
fn percentage_last(p, x, sign) {
  between = " + "
  if sign < 0 {
    between = " - "
  }
  return core.say1(said("the percentage comes after the amount: \{}"), str(x) + between + str(p))
}

# Why two units do not go together, when that is not plain to see: one of them
# is no unit that Osumium knows, or they are two currencies. Or nil.
fn why(u, v) {
  for term in u.terms + v.terms {
    if term[1].kind == "own" {
      name = term[1].name
      known = units.near(name, closest, distance)
      if known != nil {
        return core.say1(said("did you mean '\{}'?"), known)
      }
      return core.say1(
        said("'\{}' is not a unit that Osumium knows, so it goes only with itself"), name)
    }
  }
  if has_money(u) and has_money(v) {
    return said("different currencies: multiply by an exchange rate (e.g. $5 * 150円/$)")
  }
}

fn has_money(u) {
  return any(u.terms, term => term[1].kind == "money")
}

# The name that is most like this one, or nil.
fn closest(name, names) {
  best = nil
  for other in names {
    best = core.nearer(name, other, best)
  }
  return best
}

# How many letters differ between two names.
fn distance(a, b) {
  return core.rt_letters_between(a, b)
}

# ---------------------------------------------------------------- showing

# An amount as a text: 5 km, 300円, -$3, $5.50.
fn show(v) {
  return as_text(v, false)
}

# The same with all digits, as other programs read it (numbers.os).
# Whether an amount is money and not a price for something: 5 €, but not
# 5 €/kg. Money such as yen, which has no cents, does not count.
fn rt_is_money(v) {
  u = core.rt_unit_of(v)
  return u.cents and len(u.terms) == 1
}

fn for_files(v) {
  return as_text(v, true)
}

fn as_text(v, all_digits) {
  u = core.rt_unit_of(v)
  x = core.rt_number_of(v)
  if u.plain != nil and (abs(x) < 1 or x * 10 != floor(x * 10)) {
    # 0.75万円 is hard to read: 7500円.
    x = turned(x, u, u.plain)
    u = u.plain
  }
  text = str(x)
  if all_digits {
    text = numbers.rt_for_files(x)
  }
  if u.cents and len(text) > 2 and text[-2] == "." {
    text += "0"
  }
  return attached(u, x, text)
}

# The text of the number x with its unit.
fn attached(u, x, text) {
  if u.sign != "" {
    if starts_with(text, "-") {
      return "-" + u.sign + after(text, 1) + u.rest
    }
    return u.sign + text + u.rest
  } else if u.tight {
    return text + u.shown
  }
  return text + " " + name_for(u, x)
}

# 1 day, but 28 days, whatever the program calls the unit.
fn name_for(u, x) {
  if u.forms == nil {
    return u.shown
  }
  x = abs(x)
  if x == 1 or u.forms.late and x < 2 {
    return u.forms.one
  }
  return u.forms.more
}

# What messages call the kind of an amount.
fn kind(v) {
  u = core.rt_unit_of(v)
  if u.part {
    return said("percent")
  }
  return said("quantity") + " (" + u.shown + ")"
}

fn formatted(v) {
  x = core.rt_number_of(v)
  return attached(core.rt_unit_of(v), x, format(x))
}

fn formatted_to(v, places) {
  if type(places) == "string" {
    return as_time(v, places)
  }
  x = core.rt_number_of(v)
  return attached(core.rt_unit_of(v), x, format(x, places))
}

# format(8.75 h, "h:mm") is 8:45. h, m and s stand for hours, minutes and
# seconds, and two letters for two digits. The largest one has all that there
# is, so that "m:ss" can say 525:00.
fn as_time(v, pattern) {
  seconds = in_seconds(v)
  if seconds == nil {
    core.rt_bad_arg(2, named("format"), said("a whole number"), pattern)
  }
  pieces = time_pieces(pattern)
  shown = filter(HANDS, hand => any(pieces, piece => piece.hand == hand[1]))
  if len(shown) == 0 {
    core.fail(said("type"), core.say1(said("'\{}' does not say how to write a time"), pattern),
      core.say1(said("h, m and s stand for hours, minutes and seconds, as in \"\{}\""), "h:mm"))
  }
  least = shown[-1][2]
  all = round(abs(seconds) / least) * least
  out = ""
  for piece in pieces {
    if piece.hand == "" {
      out += piece.text
      continue
    }
    rest = all
    for hand in shown {
      n = floor(rest / hand[2])
      if hand[1] == piece.hand {
        text = str(n)
        if len(text) < len(piece.text) {
          text = "0" + text
        }
        out += text
        break
      }
      rest = rest - n * hand[2]
    }
  }
  if seconds < 0 and all > 0 {
    return "-" + out
  }
  return out
}

# h:mm as \{text, hand\}: hands of a clock, and what stands between them.
fn time_pieces(pattern) {
  pieces = []
  for c in chars(pattern) {
    hand = ""
    if lower(c) in ["h", "m", "s"] {
      hand = lower(c)
    }
    if len(pieces) > 0 and pieces[-1].hand == hand and (hand == "" or len(pieces[-1].text) < 2) {
      pieces[-1].text += c
    } else {
      push(pieces, {text: c, hand: hand})
    }
  }
  return pieces
}

# -------------------------------------------------------- built-in functions

fn root(v) {
  u = core.rt_unit_of(v)
  x = core.rt_number_of(v)
  if u.part {
    return sqrt(x * u.scale)
  }
  if any(u.terms, term => term[2] mod 2 != 0) {
    core.fail(said("unit"), core.say1(said("the square root of \{} has no unit"), str(v)), nil)
  }
  return amount_of(sqrt(x), map(u.terms, term => [term[1], term[2] / 2]))
}

# An angle in degrees, for the function called `name`.
fn in_degrees(v, name) {
  if core.rt_is_amount(v) {
    x = turned(core.rt_number_of(v), core.rt_unit_of(v), unit_for("° 1"))
    if x != nil {
      return x
    }
  } else if type(v) == "number" {
    return v
  }
  core.rt_bad_arg(1, name, said("an angle or a number"), v)
}

# The exact result for an angle that has a simple one: sin(30°) is 1/2.
# `results` has it for some whole numbers of degrees.
fn simple_result(x, results) {
  if numbers.rt_is_exact(x) and x == floor(x) {
    return get(results, str(x mod 360))
  }
}

fn sine(v) {
  x = in_degrees(v, named("sin"))
  known = simple_result(x, {
    "0": 0, "180": 0, "30": 1/2, "150": 1/2, "90": 1, "210": -1/2, "330": -1/2,
    "270": -1
  })
  if known == nil {
    return sin(radians(x))
  }
  return known
}

fn cosine(v) {
  x = in_degrees(v, named("cos"))
  known = simple_result(x, {
    "0": 1, "60": 1/2, "300": 1/2, "90": 0, "270": 0, "120": -1/2, "240": -1/2,
    "180": -1
  })
  if known == nil {
    return cos(radians(x))
  }
  return known
}

fn tangent(v) {
  x = in_degrees(v, named("tan"))
  known = simple_result(x, {
    "0": 0, "180": 0, "45": 1, "225": 1, "135": -1, "315": -1, "90": "none",
    "270": "none"
  })
  if known == nil {
    return tan(radians(x))
  } else if known == "none" {
    numbers.no_result()
  }
  return known
}

fn degrees(v) {
  if type(v) == "number" {
    x = approx(v) * DEGREES
  } else {
    x = in_degrees(v, named("degrees"))
  }
  return core.rt_amount(x, unit_for("° 1"))
}

# time("17:45") is 17.75 hours: how long after midnight that is, or how long
# something takes.
fn time_in_text(x) {
  if core.rt_is_amount(x) and in_seconds(x) != nil {
    return x
  }
  if type(x) != "string" {
    core.rt_bad_arg(1, named("time"), said("a string"), x)
  }
  hours = hours_in(lower(trim(core.rt_usual(x))))
  if hours == nil {
    core.fail(said("type"), core.say1(said("cannot read '\{}' as a time"), x),
      said("write hours and minutes, as in 17:45 or 5:45 pm"))
  }
  return in_hours(hours)
}

# time(17, 45)
fn time_from(hours, minutes) {
  for i, x in [hours, minutes] {
    if type(x) != "number" {
      core.rt_bad_arg(i, named("time"), said("a number"), x)
    }
  }
  return in_hours(hours + minutes / 60)
}

fn in_hours(n) {
  return core.rt_amount(n, unit_for(own_word("h") + " 1"))
}

# The hours of 17:45, 17:45:30, 5:45 pm or 午後5時45分, or nil.
fn hours_in(text) {
  half = 0
  for i, words in HALVES {
    for word in words {
      if starts_with(text, word) {
        half = i
        text = trim(after(text, len(word)))
      } else if ends_with(text, word) and len(text) > len(word) {
        half = i
        text = trim(text[1..len(text) - len(word)])
      }
    }
  }
  # 17h45min is 17h45m.
  text = replace(replace(text, "min", "m"), "mn", "m")
  groups = [""]
  # Whether words such as 時 stand after the numbers.
  worded = false
  for c in chars(text) {
    if c >= "0" and c <= "9" {
      groups[-1] += c
    } else if c == ":" and not worded {
      push(groups, "")
    } else if len(groups) <= 3 and contains(HAND_WORDS[len(groups)], c) {
      worded = true
      push(groups, "")
    } else if c in ["半", "반"] and worded and len(groups) == 2 and groups[2] == "" {
      groups[2] = "30"
    } else if c != " " or not worded {
      return nil
    }
  }
  if worded and groups[-1] == "" {
    groups = groups[1..len(groups) - 1]
  }
  if len(groups) > 3 or len(groups) == 1 and not worded and half == 0 {
    return nil
  }
  hours = 0
  for i, digits in groups {
    if digits == "" or len(digits) > 6 or i > 1 and not worded and len(digits) != 2 {
      return nil
    }
    n = num(digits)
    if i > 1 and n > 59 or half > 0 and i == 1 and n > 12 {
      return nil
    }
    hours += n / 60 ^ (i - 1)
  }
  if half > 0 and num(groups[1]) == 12 {
    hours -= 12
  }
  if half == 2 {
    hours += 12
  }
  return hours
}

# How many seconds an amount of time has, or nil for any other amount.
fn in_seconds(v) {
  return turned(core.rt_number_of(v), core.rt_unit_of(v), unit_for("s 1"))
}

# How long an amount is on a page, which has 96 points in an inch, or nil when
# it is no length. A point is what web pages call px.
fn in_points(v) {
  x = core.rt_number_of(v)
  if core.rt_unit_of(v).key == "px 1" {
    return x
  }
  x = turned(x, core.rt_unit_of(v), unit_for("cm 1"))
  if x == nil {
    return nil
  }
  return round(x * 4800 / 127, 2)
}

# value(1.5 km, "m") is 1500.
fn value_in(v, text) {
  if type(text) != "string" {
    core.rt_bad_arg(2, named("value"), said("a string"), text)
  }
  found = in_units(trim(text))
  if found == nil or found.number != 1 or len(found.terms) == 0 {
    core.fail(said("type"), core.say1(said("'\{}' is not a unit"), text), nil)
  }
  return value(convert(v, core.rt_amount(1, unit_of(found.terms))))
}

# Temperatures of several scales as those of the first one, for their average.
fn on_one_scale(xs) {
  if len(xs) == 0 or not core.rt_is_amount(xs[1]) {
    return xs
  }
  u = core.rt_unit_of(xs[1])
  if not u.on_scale {
    return xs
  }
  same = []
  for x in xs {
    if core.rt_is_amount(x) and core.rt_unit_of(x).on_scale {
      x = convert(x, xs[1])
    }
    push(same, x)
  }
  return same
}

# ---------------------------------------------------------------- in texts

# The amount that a text shows, such as 5 km, $5.50 or 1時間30分; nil for
# every other text. Only units that all programs know count.
fn in_text(text) {
  text = trim(core.rt_usual(text))
  if starts_with(text, "-") {
    # The minus of -1時間30分 and -$5 is for the whole amount.
    found = without_minus(after(text, 1))
    if found == nil or found < 0 {
      return nil
    }
    return -found
  } else if starts_with(text, "+") {
    return without_minus(after(text, 1))
  }
  return without_minus(text)
}

fn without_minus(text) {
  if starts_with(text, "\\") {
    # The yen sign of files in Shift_JIS, which is a backslash elsewhere.
    text = "¥" + after(text, 1)
  }
  sign = ""
  for one in units.SIGNS {
    if starts_with(text, one) {
      sign = one
      text = trim(after(text, len(one)))
      break
    }
  }
  size = numbers.rt_size_in(text, sign != "")
  if size == 0 {
    return nil
  }
  x = numbers.rt_plain(text[1..size])
  if x == nil {
    return nil
  }
  rest = trim(after(text, size))
  if sign != "" {
    if rest != "" and not starts_with(rest, "/") {
      return nil
    }
    rest = sign + rest
  }
  if rest == "" {
    return x
  }
  if sign == "" {
    parts = units.parts_of(in_first(rest))
  } else {
    parts = nil
  }
  if parts != nil {
    return in_parts(x, parts, after(rest, len(in_first(rest))))
  }
  found = in_units(rest)
  if found == nil or any(found.terms, term => term[1].kind == "own") {
    return nil
  }
  if sign == "" {
    found.terms = units.after_number(found.terms)
  }
  return amount_of(x * found.number, found.terms)
}

# 1時間30分, 3万5000円 and 29円80銭/kWh: x is the first number, `parts` the
# words and the other numbers (see units.os), and `rest` what follows.
fn in_parts(x, parts, rest) {
  counted = [[x, parts[1][2]]]
  for part in parts[2..len(parts)] {
    y = numbers.rt_plain(part[1])
    if y == nil {
      return nil
    }
    push(counted, [y, part[2]])
  }
  all = units.amount(counted)
  if all.count < len(counted) {
    return nil
  }
  if rest == "" {
    return amount_of(all.number, all.terms)
  }
  more = in_units("1" + rest)
  if more == nil or any(more.terms, term => term[1].kind == "own") {
    return nil
  }
  both = units.combine(all.terms, more.terms, 1)
  return amount_of(all.number * more.number * both.number, both.terms)
}

# The part of a unit before the first / or *.
fn in_first(text) {
  return units.part_before(text, "/*·^")
}

# A unit in a text, such as km/h, 円/kWh or m/s^2, as a program would mean it:
# {number, terms} (see units.meant), or nil if it is none. After a 1 only the
# rest of a unit follows: 1/kWh.
fn in_units(text) {
  total = {number: 1, terms: []}
  if starts_with(text, "1/") {
    text = after(text, 1)
  } else {
    text = "*" + text
  }
  while text != "" {
    sign = 1
    if text[1] == "/" {
      sign = -1
    } else if not (text[1] in "*·") {
      return nil
    }
    text = after(text, 1)
    digits = ""
    if sign < 0 {
      # L/100km and L/100 km
      digits = join(units.take_while(chars(text), c => c >= "0" and c <= "9"))
      text = after(text, len(digits))
      if digits != "" and starts_with(text, " ") {
        text = after(text, 1)
      }
    }
    name = in_first(text)
    if not core.rt_is_unit_name(name) {
      return nil
    }
    text = after(text, len(name))
    if digits != "" {
      name = digits + name
      if units.count_in(name) == nil {
        return nil
      }
    }
    power = 1
    if starts_with(text, "^") {
      digits = units.part_before(after(text, 1), "/*·")
      text = after(text, len(digits) + 1)
      power = numbers.rt_plain(digits)
      if power == nil or power != floor(power) or abs(power) > LARGEST_POWER {
        return nil
      }
    }
    found = units.meant(name, power)
    all = units.combine(total.terms, found.terms, sign)
    total.number = total.number * found.number ^ sign * all.number
    total.terms = all.terms
  }
  return total
}

# "2026-12-29" + 3 days and "9:00" + 30 min would only write the two next to
# each other.
fn want_no_time(text, x) {
  if in_seconds(x) != nil {
    hint = core.rt_no_text(text)
    if hint != nil {
      core.fail(said("type"),
        core.say2(said("\{} and \{} cannot be added"), core.rt_kind_name(text), core.rt_kind_name(x)), hint)
    }
  }
}

# The hint for x.days, where x is an amount, or nil.
fn as_number(name) {
  if units.is_known(name) {
    return core.say1(said("for the number alone, write \{}"), "x." + named("value") + "(\"" + name + "\")")
  }
  return nil
}
