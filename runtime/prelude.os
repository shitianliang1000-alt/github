# The built-in functions that are written in Osumium itself. The compiler
# puts this file in every program; core.os has the other built-in
# functions. Errors here point at the line that called the function.

import "core"
import "numbers"

fn want_items(xs, name) {
  t = type(xs)
  if t != "list" and t != "string" and not core.rt_is_matrix(xs) {
    core.rt_bad_arg(1, name, said("a list"), xs)
  }
}

fn want_number(n, i, name) {
  if type(n) != "number" {
    core.rt_bad_arg(i, name, said("a number"), n)
  }
}

fn split_lines(text) {
  if type(text) != "string" {
    core.rt_bad_arg(1, named("split_lines"), said("a string"), text)
  }
  lines = split(text, "\n")
  if lines[-1] == "" {
    pop(lines)
  }
  for i, line in lines {
    if ends_with(line, "\r") {
      lines[i] = line[1..-2]
    }
  }
  return lines
}

fn replace(text, old, new) {
  if type(text) != "string" {
    core.rt_bad_arg(1, named("replace"), said("a string"), text)
  }
  if type(old) != "string" {
    core.rt_bad_arg(2, named("replace"), said("a string"), old)
  }
  if old == "" {
    return text
  }
  return join(split(text, old), str(new))
}

fn first(xs) {
  want_items(xs, named("first"))
  if len(xs) == 0 {
    return nil
  }
  return xs[1]
}

fn last(xs) {
  want_items(xs, named("last"))
  if len(xs) == 0 {
    return nil
  }
  return xs[-1]
}

fn first_n(xs, n) {
  if type(xs) == "map" {
    return in_this_order(xs, first_n(keys(xs), n))
  }
  want_items(xs, named("first"))
  core.rt_want_int(n, 2, named("first"))
  if n <= 0 {
    return xs[1..0]
  }
  return as_list(xs[1..n])
}

fn last_n(xs, n) {
  if type(xs) == "map" {
    return in_this_order(xs, last_n(keys(xs), n))
  }
  want_items(xs, named("last"))
  core.rt_want_int(n, 2, named("last"))
  if n <= 0 {
    return xs[1..0]
  }
  return as_list(xs[-n..-1])
}

# A map with these keys of another one.
fn in_this_order(m, names) {
  out = {}
  for name in names {
    out[name] = m[name]
  }
  return out
}

# What a function makes of each value of a map, and its key.
fn of_values(m, f) {
  out = []
  for key, value in m {
    push(out, core.call_back(f, value, key))
  }
  return out
}

# The numbers of a range as a list; a list or a text as it is.
fn as_list(xs) {
  if type(xs) == "string" {
    return xs
  }
  out = []
  for x in xs {
    push(out, x)
  }
  return out
}

# ---------------------------------------------------------------- numbers

fn abs(n) {
  if not core.rt_is_amount(n) {
    want_number(n, 1, named("abs"))
  }
  if n < 0 {
    return -n
  }
  return n
}

fn steps(a, b, step) {
  want_number(a, 1, named("steps"))
  want_number(b, 2, named("steps"))
  want_number(step, 3, named("steps"))
  if step == 0 {
    core.fail(said("type"), core.say1(said("the step of \{} cannot be 0"), named("steps")), nil)
  }
  out = []
  while (step > 0 and a <= b) or (step < 0 and a >= b) {
    push(out, a)
    a += step
  }
  return out
}

fn gcd(ns) {
  if len(ns) == 0 {
    core.rt_bad_count(named("gcd"), 1, nil, ns)
  }
  out = 0
  for i, n in ns {
    out = gcd_of(out, abs(numbers.rt_whole(n, i, named("gcd"))))
  }
  return out
}

fn gcd_of(a, b) {
  while b != 0 {
    rest = a mod b
    a = b
    b = rest
  }
  return a
}

fn lcm(ns) {
  if len(ns) == 0 {
    core.rt_bad_count(named("lcm"), 1, nil, ns)
  }
  out = 1
  for i, n in ns {
    n = numbers.rt_whole(n, i, named("lcm"))
    if n == 0 {
      out = 0
    } else if out != 0 {
      out = out / gcd_of(out, abs(n)) * abs(n)
    }
  }
  return out
}

fn factorial(n) {
  core.rt_want_int(n, 1, named("factorial"))
  if n < 0 {
    core.fail(said("math"), said("this calculation has no defined result (e.g. square root of a negative number)"), nil)
  }
  if n > 10000 {
    core.rt_too_large()
  }
  out = 1
  for i in 2..n {
    out = out * i
  }
  return out
}

# ---------------------------------------------------------------- lists

fn union(xs, ys) {
  want_two_lists(xs, ys, named("union"))
  return unique(as_list(xs) + as_list(ys))
}

fn intersection(xs, ys) {
  want_two_lists(xs, ys, named("intersection"))
  return filter(unique(xs), x => x in ys)
}

fn difference(xs, ys) {
  want_two_lists(xs, ys, named("difference"))
  return filter(unique(xs), x => not (x in ys))
}

fn want_two_lists(xs, ys, name) {
  if type(xs) != "list" {
    core.rt_bad_arg(1, name, said("a list"), xs)
  }
  if type(ys) != "list" {
    core.rt_bad_arg(2, name, said("a list"), ys)
  }
}

# ---------------------------------------------------------------- functions given a function

# A class is a function that makes objects.
fn is_function(f) {
  return type(f) in ["function", "class"]
}

fn want_function(f, i, name) {
  if not is_function(f) {
    core.rt_bad_arg(i, name, said("a function"), f)
  }
}

# map and filter give the function each item and its position (from 1), or
# for a map each value and its key; it gets as many of the two as it takes.
fn map(xs, f) {
  want_function(f, 2, named("map"))
  if type(xs) == "map" {
    out = {}
    for key, value in xs {
      out[key] = core.call_back(f, value, key)
    }
    return out
  }
  want_items(xs, named("map"))
  out = []
  i = 0
  for x in xs {
    i += 1
    push(out, core.call_back(f, x, i))
  }
  return out
}

fn filter(xs, f) {
  want_function(f, 2, named("filter"))
  if type(xs) == "map" {
    out = {}
    for key, value in xs {
      if core.call_back(f, value, key) {
        out[key] = value
      }
    }
    return out
  }
  want_items(xs, named("filter"))
  out = []
  i = 0
  for x in xs {
    i += 1
    if core.call_back(f, x, i) {
      push(out, x)
    }
  }
  return out
}

fn reduce(xs, f) {
  want_items(xs, named("reduce"))
  want_function(f, 2, named("reduce"))
  if len(xs) == 0 {
    core.fail(said("index"), said("cannot reduce an empty list without a start value"), nil)
  }
  result = xs[1]
  for i in 2..len(xs) {
    result = f(result, xs[i])
  }
  return result
}

fn reduce_from(xs, f, start) {
  want_items(xs, named("reduce"))
  want_function(f, 2, named("reduce"))
  result = start
  for x in xs {
    result = f(result, x)
  }
  return result
}

fn any_true(xs) {
  if type(xs) == "map" {
    return any_true(values(xs))
  }
  want_items(xs, named("any"))
  for x in xs {
    if x {
      return true
    }
  }
  return false
}

fn all_true(xs) {
  if type(xs) == "map" {
    return all_true(values(xs))
  }
  want_items(xs, named("all"))
  for x in xs {
    if not x {
      return false
    }
  }
  return true
}

fn any(xs, f) {
  if type(xs) == "map" {
    want_function(f, 2, named("any"))
    return any_true(of_values(xs, f))
  }
  want_items(xs, named("any"))
  for x in xs {
    want_function(f, 2, named("any"))
    if core.call_back1(f, x) {
      return true
    }
  }
  return false
}

fn all(xs, f) {
  if type(xs) == "map" {
    want_function(f, 2, named("all"))
    return all_true(of_values(xs, f))
  }
  want_items(xs, named("all"))
  for x in xs {
    want_function(f, 2, named("all"))
    if not core.call_back1(f, x) {
      return false
    }
  }
  return true
}

fn count(xs) {
  if type(xs) == "map" {
    return len(xs)
  }
  want_items(xs, named("count"))
  return len(xs)
}

# How many times text or an item is there, or how many items f is true for.
fn count_of(xs, what) {
  if type(xs) == "string" and type(what) == "string" {
    if what == "" {
      return 0
    }
    return len(split(xs, what)) - 1
  }
  if type(xs) == "map" {
    if is_function(what) {
      return count_of(of_values(xs, what), x => x)
    }
    return count_of(values(xs), what)
  }
  want_items(xs, named("count"))
  n = 0
  by_function = is_function(what)
  for x in xs {
    if by_function {
      if core.call_back1(what, x) {
        n += 1
      }
    } else if x == what {
      n += 1
    }
  }
  return n
}

# Each different item once, where it is first.
fn unique(xs) {
  want_items(xs, named("unique"))
  out = []
  # Numbers, texts, true, false and nil are looked up by what they show;
  # lists and maps are compared with every item found so far.
  seen = {}
  for x in xs {
    kind = type(x)
    if kind == "number" or kind == "string" or kind == "bool" or kind == "nil" {
      key = kind + ":" + str(x)
      if not has(seen, key) {
        seen[key] = true
        push(out, x)
      }
    } else if not (x in out) {
      push(out, x)
    }
  }
  return out
}

# zip([1, 2], ["a", "b"]) is [[1, "a"], [2, "b"]], as long as the shortest.
# The items with the same f(item) together: a map from what f gives to the list
# of these items. The first one of each decides the order.
fn group(xs, f) {
  want_items(xs, named("group"))
  want_function(f, 2, named("group"))
  found = {}
  for x in xs {
    key = group_key(f(x))
    if has(found, key) {
      push(found[key], x)
    } else {
      found[key] = [x]
    }
  }
  return found
}

# The same with into(items) in the place of the items.
fn group_into(xs, f, into) {
  want_function(into, 3, named("group"))
  found = group(xs, f)
  for key in keys(found) {
    found[key] = into(found[key])
  }
  return found
}

# The keys of a map are texts: 12 stands for "12", and nil for an empty one.
fn group_key(value) {
  kind = type(value)
  if kind == "string" {
    return value
  }
  if kind == "nil" {
    return ""
  }
  if kind == "list" or kind == "map" or kind == "function" {
    core.fail_kind(said("map keys must be strings (not a \{})"), value)
  }
  return str(value)
}

# A list, a map or an object of its own with the same values in it. These stay
# what they are. Other values never change, so they are their own copies.
fn copy(x) {
  if core.rt_is_matrix(x) {
    return map(x, y => y)
  }
  kind = type(x)
  if kind == "list" {
    return map(x, y => y)
  }
  if kind == "map" {
    made = {}
    for key, value in x {
      made[key] = value
    }
    return made
  }
  return core.rt_copied(x)
}

fn zip(lists) {
  if len(lists) < 2 {
    core.rt_bad_count(named("zip"), 2, nil, lists)
  }
  shortest = nil
  for i, xs in lists {
    t = type(xs)
    if t != "list" and t != "string" and not core.rt_is_matrix(xs) {
      core.rt_bad_arg(i, named("zip"), said("a list"), xs)
    }
    if shortest == nil or len(xs) < shortest {
      shortest = len(xs)
    }
  }
  out = []
  for i in 1..shortest {
    row = []
    for xs in lists {
      push(row, xs[i])
    }
    push(out, row)
  }
  return out
}

# ---------------------------------------------------------------- sum, min, max and avg

# They take a list, a list and a function that makes a value of each item,
# or the values themselves: sum(xs), sum(xs, x => x.price), sum(1, 2). Of a
# map they take the values.
fn given_list(items, name) {
  if len(items) == 0 {
    core.rt_bad_count(name, 1, nil, items)
  }
  if len(items) > 2 {
    return false
  }
  kind = type(items[1])
  return kind == "list" or kind == "map"
}

fn given_items(items, name) {
  if given_list(items, name) {
    if type(items[1]) == "map" {
      return values(items[1])
    }
    return items[1]
  }
  return items
}

fn given_values(items, name) {
  if given_list(items, name) and len(items) == 2 {
    f = items[2]
    want_function(f, 2, name)
    if type(items[1]) == "map" {
      return of_values(items[1], f)
    }
    found = []
    i = 0
    for x in items[1] {
      i += 1
      push(found, core.call_back(f, x, i))
    }
    return found
  }
  return given_items(items, name)
}

# The sum of numbers. Texts are not stuck together: 100 + "" + 200 would look
# like a number.
fn total(xs, name) {
  core.rt_want_numbers(xs, name)
  if len(xs) == 0 {
    return 0
  }
  result = xs[1]
  for i in 2..len(xs) {
    result = result + xs[i]
  }
  return result
}

fn sum(items) {
  return total(given_values(items, named("sum")), named("sum"))
}

fn avg(items) {
  xs = given_values(items, named("avg"))
  if len(xs) == 0 {
    core.fail(said("math"), said("cannot average an empty list"), nil)
  }
  return total(core.rt_on_one_scale(xs), named("avg")) / len(xs)
}

# The one in the middle when they are in order, or what lies halfway between
# the two there.
fn median(items) {
  xs = in_order(given_values(items, named("median")), [], named("median"))
  if len(xs) == 0 {
    core.fail(said("math"), said("cannot take the median of an empty list"), nil)
  }
  core.rt_want_numbers(xs, named("median"))
  half = len(xs) - 1
  if half mod 2 == 0 {
    return xs[half / 2 + 1]
  }
  return avg([[xs[(half + 1) / 2], xs[(half + 3) / 2]]])
}

fn min(items) {
  xs = given_items(items, named("min"))
  by = given_values(items, named("min"))
  if len(xs) == 0 {
    core.fail(said("index"), said("cannot take the minimum of an empty list"), nil)
  }
  best = 1
  for i in 2..len(xs) {
    if by[i] < by[best] {
      best = i
    }
  }
  return xs[best]
}

fn max(items) {
  xs = given_items(items, named("max"))
  by = given_values(items, named("max"))
  if len(xs) == 0 {
    core.fail(said("index"), said("cannot take the maximum of an empty list"), nil)
  }
  best = 1
  for i in 2..len(xs) {
    if by[i] > by[best] {
      best = i
    }
  }
  return xs[best]
}

# ---------------------------------------------------------------- sorting

# sort changes the list, and sorted makes a new one. Both can also be given a
# function that makes of each item what to sort by, and an order: "desc" (or
# true) for the largest first. Equal items stay in the order they were in.
fn sort(xs) {
  sort_list(xs, [])
}

fn sort_by(xs, a) {
  sort_list(xs, [a])
}

fn sort_by_two(xs, a, b) {
  sort_list(xs, [a, b])
}

fn sort_list(xs, options) {
  core.rt_want_list(xs, named("sort"))
  core.rt_take_items(xs, in_order(xs, options, named("sort")))
  return nil
}

fn sorted(xs) {
  return sorted_list(xs, [])
}

fn sorted_by(xs, a) {
  return sorted_list(xs, [a])
}

fn sorted_by_two(xs, a, b) {
  return sorted_list(xs, [a, b])
}

# A map comes in the order of its keys, or of what the function makes of each
# value and key.
fn sorted_list(xs, options) {
  if type(xs) == "map" {
    order = order_in(options, named("sorted"))
    by = keys(xs)
    if order[1] != nil {
      by = of_values(xs, order[1])
    }
    return in_this_order(xs, core.rt_sorted(keys(xs), by, order[2]))
  }
  want_items(xs, named("sorted"))
  return in_order(xs, options, named("sorted"))
}

# What to sort by, a function or nil, and whether the largest comes first.
fn order_in(options, name) {
  by = nil
  down = false
  for i, a in options {
    kind = type(a)
    if is_function(a) {
      by = a
    } else if kind == "bool" {
      down = a
    } else if kind != "string" {
      core.rt_bad_arg(i + 1, name, said("a function or an order"), a)
    } else {
      down = largest_first(a)
    }
  }
  return [by, down]
}

fn in_order(xs, options, name) {
  order = order_in(options, name)
  by = order[1]
  down = order[2]
  ys = []
  for x in xs {
    push(ys, x)
  }
  if by == nil {
    return core.rt_sorted(ys, ys, down)
  }
  found = []
  for y in ys {
    push(found, core.call_back1(by, y))
  }
  return core.rt_sorted(ys, found, down)
}

# Whether the word for an order means the largest first.
fn largest_first(order) {
  if order in [
    "desc", "descending", "降順", "大きい順", "降序", "내림차순", "descendente",
    "décroissant", "decroissant", "decrescente"
  ] {
    return true
  }
  if not (order in [
    "asc", "ascending", "昇順", "小さい順", "升序", "오름차순", "ascendente",
    "croissant", "crescente"
  ]) {
    t = said("order must be \"\{}\" or \"\{}\" (not \"\{}\")")
    core.fail(said("type"), core.say3(t, word("asc"), word("desc"), order), nil)
  }
  return false
}

# ---------------------------------------------------------------- numbers and text

fn hex(n) {
  return with_base(n, 16, "0x", named("hex"))
}

fn oct(n) {
  return with_base(n, 8, "0o", named("oct"))
}

fn bin(n) {
  return with_base(n, 2, "0b", named("bin"))
}

fn with_base(n, base, prefix, name) {
  n = numbers.rt_whole(n, 1, name)
  if n < 0 {
    return "-" + with_base(-n, base, prefix, name)
  }
  if n == 0 {
    return prefix + "0"
  }
  digits = "0123456789abcdef"
  out = []
  while n > 0 {
    d = n mod base
    push(out, digits[d + 1])
    n = (n - d) / base
  }
  return prefix + join(reverse(out))
}
