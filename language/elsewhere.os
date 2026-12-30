# What people write who know another language or a spreadsheet, where the whole
# call has another form in Osumium and it is sure which: Counter(xs) is
# group(xs, x => x, len), and IF(x > 3, "big", "small") is
# if x > 3 then "big" else "small". habits.os has the rest: single words, and
# what does not even parse.

import "habits"
import "languages"
import "messages"
import "positions"
import "tree"

# Functions that do something with each item.
let EACH = ["forEach", "each", "for_each", "foreach"]
# Functions that change a list and give nothing back.
let CHANGE_ONLY = ["push", "insert", "sort", "shuffle"]
# What only stands in the place of a missing value: m["b"] or 0
let VALUES = ["num", "text", "interp", "money", "percent", "date", "list", "map"]
# A name for how often something is there.
let TIMES = {ja: "回数", zh: "次数", ko: "횟수", es: "veces", fr: "fois", pt: "vezes"}

# What to write in the place of a node, or of a part of it, or nil:
# {text, start, end, message, sure}. The message is nil where the function has
# no such name in Osumium, and `sure` tells whether `text` can take the place as it
# is. `c` has the program, src, and functions: english(node) gives the
# name of the built-in function that a call means, or nil; is_map(node) tells
# whether a value is surely a map, is_free(name) whether the program leaves a
# name to others, and member_end(node) where the name after a point ends.
fn answer(c, node) {
  found = default_value(c, node)
  if found == nil and node.k == "assign" and node.target.k == "name" and node.value.k == "call" and
      node.value.f.k == "name" and node.value.f.name == "defaultdict" and c.is_free("defaultdict") {
    found = with_defaults(c, node.target.name, node.value)
  }
  if found == nil {
    found = used_for_nothing(c, node)
  }
  if found == nil and node.k == "call" and node.f.k == "name" and c.is_free(node.f.name) {
    found = other_call(c, node, node.f.name)
  }
  if found == nil and node.k == "method" and c.is_free(node.name) {
    found = other_method(c, node)
  }
  if found == nil and node.k in ["call", "method"] {
    found = order_of(c, node)
    if found == nil {
      found = pairs_of(c, node)
    }
  }
  if found == nil and node.k == "expr" and node.e.k == "method" and node.e.name in EACH and
      c.is_free(node.e.name) and len(node.e.args) == 1 {
    found = loop_of(c, node, node.e)
  }
  return found
}

# xs.forEach((x, i) => { … }), whose numbers are counted from 0
fn loop_of(c, node, call) {
  f = call.args[1]
  if f.k == "name" {
    # xs.forEach(print)
    return whole(node, habits.loop_head("x", code(c, call.a)) + " \{ " + f.name + "(x) \}")
  }
  if f.k != "lambda" or not (len(f.params) in 1..2) {
    return nil
  }
  text = code(c, f)
  arrow = index_of(text, "=>")
  brace = index_of(text, "\{")
  begin = f.start
  if arrow != nil and (brace == nil or arrow < brace) {
    begin += arrow + 1
  } else if brace != nil {
    begin += brace - 1
  }
  while c.src[begin + 1] in [" ", "\n"] {
    begin += 1
  }
  changes = []
  sure = true
  tree.walk(f.body, e => {
    if e.k == "return" {
      sure = false
    }
  })
  words = f.params[1]
  if len(f.params) == 2 {
    words = f.params[2] + ", " + words
    if c.is_map(call.a) {
      # A map gives its values and their keys.
    } else {
      changes = positions.uses(c.src, f.body, f.params[2])
      if changes == nil {
        changes = []
        sure = false
      }
    }
  }
  body = positions.with_changes(c.src, begin, f.end, changes)
  if c.src[begin + 1] != "\{" {
    body = "\{ " + body + " \}"
  }
  return whole(node, habits.loop_head(words, code(c, call.a)) + " " + body, nil, sure)
}

# sorted(m.items()) is sorted(m), and len(m.items()) len(m).
fn pairs_of(c, node) {
  items = arguments(node)
  if node.k == "call" and len(items) == 2 and c.english(node) in ["map", "filter"] and
      (items[1].k == "lambda" or items[1].k == "name" and
        items[1].name in habits.WHOLE + ["float", "str", "len"]) and
      items[2].k != "lambda" and (items[1].k == "lambda" or items[2].k != "name") {
    # map(int, xs): the function comes last here.
    return whole(node, node.f.name + "(" + code(c, items[2]) + ", " + code(c, items[1]) + ")",
      messages.say("argument \{\} of \{\} must be \{\} (got \{\})",
        ["1", node.f.name, messages.say("a list"), messages.say("function")]))
  }
  if len(items) == 0 {
    return nil
  }
  given = items[1]
  if given.k != "method" or len(given.args) > 0 or not (given.name in ["items", "entries", "iteritems"]) or
      not c.is_free(given.name) or not (c.english(node) in ["sorted", "len"]) {
    return nil
  }
  return {
    text: code(c, given.a), start: given.start, end: given.end,
    message: messages.say("there is no function named '\{\}'", [given.name]), sure: true, answers: given.end
  }
}

fn code(c, node) {
  return c.src[node.start + 1..node.end]
}

fn whole(node, text, message = nil, sure = true) {
  return {text: text, start: node.start, end: node.end, message: message, sure: sure}
}

fn largest_first() {
  return "\"" + get(habits.DOWN, languages.NOW.writer, "desc") + "\""
}

# The program of a node, with each `name` in it written as `other`.
fn with_name(c, node, name, other) {
  text = ""
  at = node.start
  tree.walk([node], e => {
    if e.k == "name" and e.name == name and e.start >= at {
      text += c.src[at + 1..e.start] + other
      at = e.end
    }
  })
  return text + c.src[at + 1..node.end]
}

# m["b"] or 0, m.get("b") or 0: a value for what is missing.
fn default_value(c, node) {
  if node.k != "or" or not (node.b.k in VALUES) {
    return nil
  }
  message = messages.say("a condition must be true or false, but got \{\} (\{\})",
    [code(c, node.b), messages.say(kind_of(node.b))])
  a = node.a
  if a.k == "index" and (c.is_map(a.a) or a.b.k == "text") {
    return whole(node, languages.named("get") + "(" + code(c, a.a) + ", " + code(c, a.b) + ", " + code(c, node.b) + ")",
      message)
  }
  if a.k in ["call", "method"] and c.english(a) == "get" {
    items = arguments(a)
    if len(items) == 2 {
      return whole(node, languages.named("get") + "(" + code(c, items[1]) + ", " + code(c, items[2]) + ", " +
        code(c, node.b) + ")", message)
    }
  }
  text = habits.choice(code(c, a) + " == " + languages.spelled("nil"), code(c, node.b), code(c, a))
  return whole(node, text, message, false)
}

fn kind_of(node) {
  if node.k in ["text", "interp"] {
    return "string"
  }
  if node.k in ["list", "map", "percent", "date"] {
    return node.k
  }
  return "number"
}

# What a call gets, with what stands before the point of a method.
fn arguments(node) {
  if node.k == "method" {
    return [node.a] + node.args
  }
  return node.args
}

# ys = xs.sort(), xs = push(xs, 1): these change the list and give nothing.
fn used_for_nothing(c, node) {
  for value in values_used(node) {
    if value.k in ["call", "method"] {
      english = c.english(value)
      # print(push(xs, 1)) only shows nil, but whoever writes print(sort(xs))
      # wants to see the list.
      if english != nil and english in CHANGE_ONLY and not (node.k == "call" and english in ["push", "insert"]) {
        return without_value(c, node, value, english)
      }
    }
  }
  return nil
}

# The parts of a node that it does something with.
fn values_used(node) {
  k = node.k
  if k == "assign" or k == "let" {
    return tree.given([node.value])
  }
  if k in ["call", "list", "cmp", "map", "bin", "interp", "method", "index", "field", "neg", "convert", "named"] {
    return tree.parts_of(node)
  }
  if k == "for" {
    return [node.iter]
  }
  return []
}

fn without_value(c, node, value, english) {
  message = messages.say("'\{\}' gives no value, so nothing can be calculated with it", [languages.named(english)])
  items = arguments(value)
  if len(items) == 0 {
    return nil
  }
  if english == "sort" {
    # The name is all that differs.
    if value.k == "call" {
      return {text: languages.named("sorted"), start: value.f.start, end: value.f.end, message: message, sure: true}
    }
    end = c.member_end(value)
    return {text: languages.named("sorted"), start: end - len(value.name), end: end, message: message, sure: true}
  }
  if node.k == "assign" and node.op == nil and code(c, node.target) == code(c, items[1]) {
    return whole(node, code(c, value), message)
  }
  if english == "push" and len(items) == 2 {
    return whole(value, code(c, items[1]) + " + [" + code(c, items[2]) + "]", message)
  }
  return whole(value, code(c, value), message, false)
}

# totals = defaultdict(int): a map that has a value for every key. Here each
# change says what is there at first: totals[k] = get(totals, k, 0) + x
fn with_defaults(c, name, value) {
  if len(value.args) != 1 {
    return nil
  }
  given = value.args[1]
  first = nil
  if given.k == "name" {
    first = get({int: "0", float: "0", str: "\"\"", list: "[]", set: "[]"}, given.name, nil)
  } else if given.k == "lambda" and len(given.params) == 0 and only_value(given) != nil {
    first = code(c, only_value(given))
  }
  if first == nil {
    return nil
  }
  more = []
  is_own = e => e.k == "index" and e.a.k == "name" and e.a.name == name
  before = e => languages.named("get") + "(" + name + ", " + code(c, e.b) + ", " + first + ")"
  tree.walk(c.nodes, node => {
    if node.k == "assign" and node.op != nil and is_own(node.target) {
      push(more, {
        start: node.start, end: node.end,
        text: code(c, node.target) + " = " + before(node.target) + " " + node.op + " " + operand(c, node.value)
      })
    } else if node.k == "expr" and node.e.k == "method" and node.e.name in ["append", "push", "add"] and
        len(node.e.args) == 1 and is_own(node.e.a) {
      text = before(node.e.a) + " + [" + code(c, node.e.args[1]) + "]"
      if node.e.name == "add" {
        text = languages.named("unique") + "(" + text + ")"
      }
      push(more, {start: node.start, end: node.end, text: code(c, node.e.a) + " = " + text})
    }
  })
  shown = name + "[k] = " + languages.named("get") + "(" + name + ", k, " + first + ") + x"
  return {
    text: "\{\}", start: value.start, end: value.end, message: messages.say("'\{\}' is never defined", ["defaultdict"]),
    sure: true, more: more, shown: shown, answers: value.end
  }
}

# ------------------------------------------------- calls of other functions

fn other_call(c, node, name) {
  if any(node.args, arg => arg.k == "named" and name != "dict") {
    return nil
  }
  n = len(node.args)
  if name in ["list", "tuple"] and n < 2 {
    return a_list(c, node, node.args)
  }
  if name in ["set", "frozenset", "Set"] and n < 2 {
    if n == 0 {
      return whole(node, "[]")
    }
    return whole(node, languages.named("unique") + "(" + code(c, node.args[1]) + ")")
  }
  if name in ["dict", "OrderedDict", "Map"] {
    if n > 0 and all(node.args, arg => arg.k == "named") {
      return whole(node, "\{" + join(map(node.args, arg => code(c, arg)), ", ") + "\}")
    }
    if n == 0 {
      return whole(node, "\{\}")
    }
    if n == 1 and c.is_map(node.args[1]) {
      return whole(node, code(c, node.args[1]))
    }
    return nil
  }
  if name in ["Counter", "countBy"] and n == 1 {
    return whole(node, counted(code(c, node.args[1])))
  }
  if name in ["IF", "SI", "SE"] and n == 3 {
    return whole(node, habits.choice(code(c, node.args[1]), code(c, node.args[2]), code(c, node.args[3])))
  }
  if name in ["MOD", "mod", "fmod"] and n == 2 {
    return whole(node, operand(c, node.args[1]) + " " + languages.spelled("mod") + " " + operand(c, node.args[2]))
  }
  if name in ["AND", "OR"] and n > 1 {
    return whole(node, join(map(node.args, arg => operand(c, arg)), " " + languages.spelled(lower(name)) + " "))
  }
  if name in ["CONCATENATE", "CONCAT"] and n > 0 {
    return whole(node, "\"" + join(map(node.args, arg => in_text(c, arg))) + "\"")
  }
  if name in ["INT", "ENT", "ENTERO"] and n == 1 {
    return whole(node, languages.named("floor") + "(" + code(c, node.args[1]) + ")")
  }
  if name == "TEXTJOIN" and n > 2 and node.args[2].k == "bool" {
    return whole(node, languages.named("join") + "([" + join(map(node.args[3..n], arg => code(c, arg)), ", ") + "], " +
      code(c, node.args[1]) + ")")
  }
  if name in ["LARGE", "SMALL"] and n == 2 {
    order = ""
    if name == "LARGE" {
      order = ", " + largest_first()
    }
    return whole(node, languages.named("sorted") + "(" + code(c, node.args[1]) + order + ")[" + code(c, node.args[2]) + "]")
  }
  if name == "MID" and n == 3 and node.args[2].k == "num" and node.args[3].k == "num" {
    first = node.args[2].number * num(node.args[2].text)
    return whole(node, code(c, node.args[1]) + "[" + str(first) + ".." +
      str(first + num(node.args[3].text) - 1) + "]")
  }
  if name in ["FIND", "SEARCH"] and n == 2 {
    return whole(node, languages.named("index_of") + "(" + code(c, node.args[2]) + ", " + code(c, node.args[1]) + ")")
  }
  if name in ["MATCH", "EQUIV", "COINCIDIR", "CORRESP"] and n in 2..3 {
    return whole(node, languages.named("index_of") + "(" + code(c, node.args[2]) + ", " + code(c, node.args[1]) + ")")
  }
  if name == "INDEX" and n == 2 {
    return whole(node, code(c, node.args[1]) + "[" + code(c, node.args[2]) + "]")
  }
  if name in ["ln", "LN"] and n == 1 {
    return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ")")
  }
  if name in ["log10", "LOG10"] and n == 1 {
    return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ", 10)")
  }
  if name in ["log2", "LOG2"] and n == 1 {
    return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ", 2)")
  }
  if name == "LOG" and n == 2 {
    return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ", " + code(c, node.args[2]) + ")")
  }
  if name == "LOG" and n == 1 {
    x = code(c, node.args[1])
    log = languages.named("log")
    return {
      text: log + "(" + x + ", 10)", start: node.start, end: node.end, message: nil, sure: false,
      hint: messages.say("\{\} is the natural logarithm; for base 10 (as in Excel's LOG), write \{\}",
        [log + "(" + x + ")", log + "(" + x + ", 10)"])
    }
  }
  if name == "ATAN2" and n == 2 {
    x = code(c, node.args[1])
    y = code(c, node.args[2])
    atan2 = languages.named("atan2")
    fixed = atan2 + "(" + y + ", " + x + ")"
    return {
      text: fixed, start: node.start, end: node.end, message: nil, sure: true,
      hint: messages.say("\{\} takes y first, the reverse of Excel's ATAN2(x, y): write \{\}",
        [atan2 + "(y, x)", fixed])
    }
  }
  return nil
}

# The groups of the same items, and how many there are of each.
fn counted(list) {
  return languages.named("group") + "(" + list + ", x => x, " + languages.named("len") + ")"
}

# list(xs): a list that can be changed without changing xs.
fn a_list(c, node, args) {
  if len(args) == 0 {
    return whole(node, "[]")
  }
  given = args[1]
  if given.k == "text" {
    return whole(node, languages.named("chars") + "(" + code(c, given) + ")")
  }
  if given.k == "range" {
    return whole(node, "(" + code(c, given) + ")")
  }
  if given.k in ["call", "method", "list"] {
    return whole(node, code(c, given))
  }
  return whole(node, languages.named("copy") + "(" + code(c, given) + ")")
}

# A part of an expression, in ( ) where it is one of several.
fn operand(c, node) {
  if node.k in ["bin", "or", "and", "range", "convert", "neg", "if"] {
    return "(" + code(c, node) + ")"
  }
  return code(c, node)
}

# A value inside a text: " yen", or \{price\}
fn in_text(c, node) {
  if node.k == "text" {
    return c.src[node.start + 2..node.end - 1]
  }
  return "\{" + code(c, node) + "\}"
}

fn other_method(c, node) {
  a = code(c, node.a)
  if node.name == "most_common" and len(node.args) < 2 {
    times = get(TIMES, languages.NOW.writer, "times")
    text = languages.named("sorted") + "(" + a + ", " + times + " => " + times + ", " + largest_first() + ")"
    if len(node.args) == 1 {
      text = languages.named("first") + "(" + text + ", " + code(c, node.args[1]) + ")"
    }
    return whole(node, text)
  }
  if node.a.k == "name" and node.a.name == "Array" and node.name == "from" and len(node.args) == 1 and
      c.is_free("Array") {
    return a_list(c, node, node.args)
  }
  if node.a.k == "name" and node.a.name in habits.NUMBERS and c.is_free(node.a.name) and len(node.args) == 1 {
    if node.name == "log10" {
      return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ", 10)")
    }
    if node.name == "log2" {
      return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ", 2)")
    }
    if node.name == "ln" {
      return whole(node, languages.named("log") + "(" + code(c, node.args[1]) + ")")
    }
  }
  return nil
}

# -------------------------------------------------------------- the order

# sorted, sort, min and max with a function as it is elsewhere: one that
# compares two items, or that gets the key of a map.
fn order_of(c, node) {
  english = c.english(node)
  if english == nil {
    return nil
  }
  items = arguments(node)
  if len(items) < 2 or items[2].k != "lambda" {
    return nil
  }
  given = items[1]
  f = items[2]
  if english in ["map", "filter", "any", "all", "count", "sum", "avg"] and len(f.params) == 1 and c.is_map(given) {
    return with_key(c, given, f)
  }
  if not (english in ["sort", "sorted", "min", "max"]) {
    return nil
  }
  e = only_value(f)
  if e == nil {
    return nil
  }
  # Object.entries(totals), and totals itself
  pairs = nil
  if positions.is_pairs(given) and len(given.args) == 1 {
    pairs = given.args[1]
  } else if c.is_map(given) {
    pairs = given
  }
  if len(f.params) == 2 and english in ["sort", "sorted"] {
    return by_difference(c, node, items, pairs, e)
  }
  if len(f.params) == 1 and pairs != nil and is_item_of(c, e, pairs, f.params[1]) {
    message = gets_value(node)
    if english in ["min", "max"] {
      # The key that has the largest value
      return {
        text: languages.named("keys") + "(" + code(c, given) + ")", start: given.start, end: given.end,
        message: message, sure: true
      }
    }
    return {text: habits.pair_function(1), start: f.start, end: f.end, message: message, sure: true}
  }
  return nil
}

# m[k], where m is the map itself or what it was made of: sorted(m)
fn is_item_of(c, e, map, key) {
  if e.k != "index" or code(c, e.b) != key {
    return false
  }
  while true {
    if code(c, e.a) == code(c, map) {
      return true
    }
    items = []
    if map.k in ["call", "method"] and c.is_map(map) {
      items = arguments(map)
    }
    if len(items) == 0 {
      return false
    }
    map = items[1]
  }
}

# map(sorted(m), k => m[k]): the function wants the key, which comes second.
fn with_key(c, given, f) {
  found = {yes: false}
  tree.walk(f.body, e => {
    if is_item_of(c, e, given, f.params[1]) {
      found.yes = true
    }
  })
  arrow = index_of(code(c, f), "=>")
  if not found.yes or arrow == nil {
    return nil
  }
  return {
    text: "(" + habits.pair_name(1) + ", " + f.params[1] + ") ", start: f.start, end: f.start + arrow - 1,
    message: gets_value(f), sure: true
  }
}

# What the function of a map gets.
fn gets_value(node) {
  return messages.say("the function gets the value of each key here, not the key")
}

# The one thing that a function gives: a - b in (a, b) => a - b
fn only_value(f) {
  if len(f.body) != 1 {
    return nil
  }
  e = f.body[1]
  if e.k == "expr" {
    return e.e
  }
  if e.k == "return" {
    return e.value
  }
  return nil
}

# rows.sort((a, b) => b.price - a.price) is rows.sort(b => b.price, "desc")
fn by_difference(c, node, items, pairs, e) {
  f = items[2]
  first = f.params[1]
  second = f.params[2]
  if e.k == "bin" and e.op == "-" {
    left = e.a
    right = e.b
  } else if e.k == "method" and e.name == "localeCompare" and len(e.args) == 1 {
    left = e.a
    right = e.args[1]
  } else {
    return nil
  }
  down = false
  item = first
  if with_name(c, left, first, second) != code(c, right) or code(c, left) == code(c, right) {
    if with_name(c, left, second, first) != code(c, right) or code(c, left) == code(c, right) {
      return nil
    }
    down = true
    item = second
  }
  message = messages.say("the function that \{\} gets says what to sort by, for one item at a time",
    [languages.named("sorted")])
  text = item + " => " + code(c, left)
  if code(c, left) == item {
    text = ""
  }
  if pairs != nil {
    # A pair of Object.entries: [0] is the key, and [1] the value.
    if left.k != "index" or code(c, left.a) != item or not (code(c, left.b) in ["0", "1"]) {
      return nil
    }
    text = habits.pair_function(1)
    if code(c, left.b) == "0" {
      text = ""
    }
  }
  parts = filter([text], part => part != "")
  if down {
    push(parts, largest_first())
  }
  if pairs != nil {
    return whole(node, languages.named("sorted") + "(" + join([code(c, pairs)] + parts, ", ") + ")", message)
  }
  start = f.start
  if len(parts) == 0 and node.k == "call" {
    # sorted(xs, (a, b) => a - b)
    start = items[1].end
  }
  return {text: join(parts, ", "), start: start, end: f.end, message: message, sure: true}
}
