# Reads programs written in Osumium, in any of its seven languages, for gen.os.
# ../language has the parser and finds their mistakes, which are shown here in
# the language of the person who reads them. The tree of a program without
# mistakes is written anew in the way that gen.os knows:
#
# - A built-in function keeps the name that the program has for it. `called`
#   says which one each such name is: {"長さ": "len", "見せる": "print"}.
# - A verb made of one of the program's own names, like 挨拶する, becomes the
#   name.
# - Where something is, `line`, is its place in the text (see `at`), or only
#   its line for a program that does not have its text with it.

import "../language/check"
import "../language/languages"
import "../language/messages"
import "../language/parser" as syntax
import "../language/permissions" as permissions
import "../language/tree"
import "names"
import "problems"

# A place is this times the number of characters before something, and how many
# characters it has.
let LENGTHS = 65536
# The words for an order that sort knows (prelude.os), smallest first and
# largest first, for each language.
let ORDERS = {
  asc: ["asc", "昇順", "升序", "오름차순", "ascendente", "croissant", "crescente"],
  desc: ["desc", "降順", "降序", "내림차순", "descendente", "décroissant", "decrescente"]
}

# What ends the look at a program when it has mistakes and the command goes on
# (see `found` below).
let STOP = "(stop)"

# What gen.compile takes as `front`: a map with the functions it calls.
#   asked   the language for messages that the user wants, or nil
#   system  the language of the system, for programs that do not tell theirs
#   whole   whether the program has its text with it when it runs, so that
#           messages can show the line that they are about
# These can be changed afterwards:
#   given    texts that are not in files, by the paths that they are read by
#   answers  whether the program shows the value of its last statement
#   tests    whether the program runs its tests, and not only its statements
#   found    for `osumium check`: counts what is wrong and goes on with the next
#            program (see checking.os). Otherwise the command ends
#   session  for the interactive mode: what gen.what_is_kept returns, with
#              path    what is given to gen.compile
#              shown   how messages call the inputs, as soon as they are read
#              inputs  all that count (see check.look_at_inputs)
#              part    how many there are
fn new_reader(asked, system, whole) {
  s = {
    asked: asked, system: system, whole: whole, writer: nil, texts: {},
    said: said, own_word: messages.in_own_words, named: languages.named, word: written,
    zero_is_one: false, given: {}, answers: false, tests: false, found: nil,
    session: nil
  }
  s.read = path => read(s, path)
  s.refuse = (path, line, kind, message, values) =>
    refuse(s, path, line, kind, message, values)
  return s
}

# A file of the program: {stmts, called, text}, where `text` is nil unless the
# program has it with it. The first file is the program itself: its language is
# that of all messages.
fn read(s, path) {
  if s.session != nil and path == s.session.path {
    return read_inputs(s, path)
  }
  text = get(s.given, path)
  if text == nil {
    text = text_or_nil(path)
  }
  if text == nil {
    problems.no_text(path)
  }
  s.texts[path] = text
  imported = s.writer != nil
  asked = s.asked
  if imported {
    asked = languages.NOW.reader
  }
  c = check.look_at(text, s.system, asked)
  found = c.problems
  if imported {
    # What it may use, the program itself has to say.
    found = filter(found, p => p.about != "permission")
  } else {
    s.writer = languages.NOW.writer
    s.zero_is_one = languages.NOW.reader == "fr"
  }
  if s.found != nil {
    note_problems(s.found, found, path, text)
    if not imported {
      for p in sorted(c.warnings, w => w.start) {
        problems.show(p, path, text)
      }
      s.found.warnings += len(c.warnings)
    }
    if len(found) > 0 {
      error(STOP)
    }
  } else if len(found) > 0 {
    for p in found {
      problems.show(p, path, text)
    }
    if c.mistake == nil {
      problems.not_run(len(found))
    }
    exit(1)
  }
  u = writer_of(c, text, s.whole, s.tests and not imported)
  stmts = statements(u, c.tree)
  if s.answers and not imported and len(stmts) > 0 {
    show_value(stmts[-1], "(answer)")
  }
  languages.written_in(s.writer)
  kept = nil
  if s.whole {
    kept = text
  }
  return {stmts: stmts, called: u.called, text: kept}
}

# What the functions below know about the program whose tree they write anew.
fn writer_of(c, text, whole, tests) {
  return {
    text: text, whole: whole, names: c.names, called: {}, read_as: {}, matches: [],
    tests: tests,
    # For the number of a line: where each starts, and the one found last.
    starts: line_starts(text), line: 1
  }
}

# The same for the inputs of the interactive mode, which are one program. Each
# statement has the number of its input, `part`. The last one shows its value.
fn read_inputs(s, path) {
  c = check.look_at_inputs(s.session.inputs, s.system, s.asked)
  s.session.shown = messages.say("<input>")
  s.writer = languages.NOW.writer
  s.zero_is_one = languages.NOW.reader == "fr"
  if len(c.problems) > 0 {
    for p in c.problems {
      problems.show(p, s.session.shown, s.session.inputs[-1].text)
    }
    exit(1)
  }
  s.texts[path] = c.src
  s.session.start = c.start
  u = writer_of(c, c.src, true, false)
  stmts = statements(u, c.tree)
  for i, node in c.tree {
    stmts[i].part = node.part
  }
  show_value(stmts[-1], "(shown)")
  languages.written_in(s.writer)
  return {stmts: stmts, called: u.called, text: c.src}
}

# Shows the mistakes of a file unless that was done before, and counts them.
fn note_problems(found, problems_there, path, text) {
  if has(found.shown, path) {
    return nil
  }
  for p in problems_there {
    problems.show(p, path, text)
  }
  if len(problems_there) > 0 {
    found.shown[path] = true
    found.errors += len(problems_there)
  }
}

# The last statement of a program shows its value, with this function.
fn show_value(s, shows) {
  if s.k == "expr" {
    s.e = {
      k: "call", line: s.e.line, f: {k: "name", line: s.e.line, name: shows},
      args: [s.e], names: []
    }
  }
}

# Shows why a program cannot be compiled. `kind` is the kind of mistake, or
# nil, and the values stand for the \{} of the message.
fn refuse(s, path, line, kind, message, values) {
  text = s.texts[path]
  p = {
    level: "error", kind: nil, message: messages.say(message, values), hint: nil,
    start: 0, end: 0
  }
  if kind != nil {
    p.kind = messages.say(kind)
  }
  if s.whole {
    p.start = floor(line / LENGTHS)
    p.end = p.start + line mod LENGTHS
  } else {
    starts = line_starts(text)
    p.start = starts[line]
    p.end = p.start + len(problems.shown_line(text, p.start))
  }
  if s.found != nil {
    note_problems(s.found, [p], path, text)
    error(STOP)
  }
  if s.session != nil and path == s.session.path {
    # Only the last input can have one.
    p.start -= s.session.start
    p.end -= s.session.start
    path = s.session.shown
    text = s.session.inputs[-1].text
  }
  problems.show(p, path, text)
}

# A message of the runtime in the language of its reader, with places for its
# values.
fn said(text) {
  if text == "'\{}' is a constant (\{}) and cannot be changed" {
    text = messages.for_constants()
  }
  if text == ", " {
    # What stands between the things of a list: 、 in Japanese and Chinese.
    return messages.listed(["", ""])
  }
  return messages.template(text)
}

# A keyword the way the program writes it, or another piece of code that
# messages of the runtime have.
fn written(code) {
  if has(ORDERS, code) {
    return ORDERS[code][languages.place(languages.NOW.writer)]
  }
  if starts_with(code, "needs ") {
    return permissions.line_for(code[7..-1], languages.NOW.writer)
  }
  if starts_with(code, "while ") {
    return languages.while_example(messages.say("condition"))
  }
  return languages.spelled(code)
}

# ---------------------------------------------------------------- places

fn line_starts(text) {
  starts = [0]
  for line in split(text, "\n") {
    push(starts, starts[-1] + len(line) + 1)
  }
  return starts
}

# Where a node is.
fn at(u, node) {
  if u.whole {
    return node.start * LENGTHS + min(node.end - node.start, LENGTHS - 1)
  }
  # Most nodes are near the one before.
  while u.starts[u.line] > node.start {
    u.line -= 1
  }
  while u.line < len(u.starts) - 1 and u.starts[u.line + 1] <= node.start {
    u.line += 1
  }
  return u.line
}

fn text_of(u, node) {
  return u.text[node.start + 1..node.end]
}

# ---------------------------------------------------------------- names

# Notes which built-in function or constant a name is when nothing in the
# program has that name.
fn note(u, name) {
  if languages.is_constant(name) {
    english = "pi"
  } else {
    english = languages.canonical(name)
  }
  if english != nil and english != name {
    u.called[name] = english
  }
  return name
}

# The name that a word stands for where a function is called.
fn function_name(u, name) {
  if has(u.read_as, name) {
    return u.read_as[name]
  }
  meant = name
  reading = check.reading_of(u, name)
  if reading == nil {
    note(u, name)
  } else if reading.own {
    meant = note(u, reading.name)
  } else {
    u.called[name] = reading.name
  }
  u.read_as[name] = meant
  return meant
}

# x.name may be a function too: `means` is there when that has another name.
fn member(u, node, made) {
  meant = function_name(u, node.name)
  if meant != node.name {
    made.means = meant
  }
  return made
}

# ---------------------------------------------------------------- statements

fn statements(u, nodes) {
  return map(nodes, node => statement(u, node))
}

fn statements_or_nil(u, nodes) {
  if nodes == nil {
    return nil
  }
  return statements(u, nodes)
}

# `matches` are the expressions with match and if in it: they have statements
# that belong to the same function.
fn statement(u, s) {
  around = u.matches
  u.matches = []
  made = read_statement(u, s)
  if len(u.matches) > 0 {
    made.matches = u.matches
  }
  u.matches = around
  return made
}

fn read_statement(u, s) {
  k = s.k
  line = at(u, s)
  if k == "expr" {
    return {k: k, line: line, e: expression(u, s.e)}
  }
  if k == "assign" {
    target = expression(u, s.target)
    return {k: k, line: line, target: target, op: s.op, value: expression(u, s.value)}
  }
  if k == "let" {
    return {
      k: k, line: line, name: s.name, constant: s.constant,
      value: expression(u, s.value)
    }
  }
  if k == "if" {
    return {
      k: k, line: line, cond: expression(u, s.cond), then: statements(u, s.then),
      els: statements_or_nil(u, s.els)
    }
  }
  if k == "return" {
    return {k: k, line: line, value: expression_or_nil(u, s.value)}
  }
  if k == "fn" {
    made = function_parts(u, s, {k: k, line: line, name: s.name})
    return made
  }
  if k == "for" {
    iter = expression(u, s.iter)
    return {k: k, line: line, a: s.a, b: s.b, iter: iter, body: statements(u, s.body)}
  }
  if k == "while" {
    return {k: k, line: line, cond: expression(u, s.cond), body: statements(u, s.body)}
  }
  if k == "repeat" {
    if s.count == nil {
      return {k: "while", line: line, cond: yes(line), body: statements(u, s.body)}
    }
    count = expression(u, s.count)
    return {k: k, line: line, count: count, body: statements(u, s.body)}
  }
  if k == "expect" {
    return {k: k, line: line, e: expression(u, s.e), shown: text_of(u, s.e)}
  }
  if k == "throw" {
    return {k: k, line: line, value: expression(u, s.e)}
  }
  if k == "import" {
    return {k: k, line: line, path: s.path, alias: tree.import_name(s)}
  }
  if k == "needs" {
    return {k: k, line: line, what: permissions.known(s.permission), folder: s.folder}
  }
  if k == "block" {
    return {k: "if", line: line, cond: yes(line), then: statements(u, s.body), els: nil}
  }
  if k == "try" {
    return {
      k: k, line: line, body: statements(u, s.body), name: s.name,
      handler: statements_or_nil(u, s.handler),
      finally: statements_or_nil(u, s.finally)
    }
  }
  if k == "class" {
    return class_parts(u, s, line)
  }
  if k == "test" {
    if not u.tests {
      return {k: "pass", line: line}
    }
    # A call of a function that notes it for later (runtime/tests.os).
    body = {
      k: "lambda", line: line, params: [], defaults: [], needed: 0, shown: [],
      body: statements(u, s.body)
    }
    return {
      k: "expr", line: line, e: {
        k: "call", line: line, f: {k: "name", line: line, name: "(test)"},
        args: [{k: "text", line: line, v: s.name}, body], names: []
      }
    }
  }
  # break and continue.
  return {k: k, line: line}
}

fn yes(line) {
  return {k: "bool", line: line, v: true}
}

# The parameters and the body of a function: `needed` is how many must be
# given, and `shown` how messages show each of them.
fn function_parts(u, s, made) {
  around = u.matches
  u.matches = []
  made.params = s.params
  made.defaults = map(s.defaults, d => expression_or_nil(u, d))
  if len(u.matches) > 0 {
    made.matches = u.matches
  }
  u.matches = around
  made.needed = len(filter(s.defaults, d => d == nil))
  made.shown = []
  for i, name in s.params {
    d = s.defaults[i]
    if d == nil {
      push(made.shown, name)
    } else {
      push(made.shown, name + " = " + text_of(u, d))
    }
  }
  made.body = statements(u, s.body)
  return made
}

# See classes.os. The value of a field that is not given is worked out by a
# function without parameters.
fn class_parts(u, s, line) {
  made = {
    k: "class", line: line, name: s.name, parent: expression_or_nil(u, s.parent),
    fields: [], methods: []
  }
  for x in s.fields {
    field = {name: x.name, constant: x.constant, line: at(u, x), value: nil, shown: x.name}
    if x.value != nil {
      field.value = value_function(u, x)
      field.shown = x.name + " = " + text_of(u, x.value)
    }
    push(made.fields, field)
  }
  for x in s.methods {
    d = function_parts(u, x, {k: "fn", line: at(u, x), name: x.name, role: nil})
    d.params = [names.SELF] + d.params
    d.defaults = [nil] + d.defaults
    d.needed += 1
    if x.name in tree.INIT {
      d.role = "init"
    } else if languages.canonical(x.name) == "str" {
      d.role = "str"
    }
    push(made.methods, d)
  }
  return made
}

fn value_function(u, x) {
  around = u.matches
  u.matches = []
  e = expression(u, x.value)
  s = {k: "expr", line: e.line, e: e}
  if len(u.matches) > 0 {
    s.matches = u.matches
  }
  u.matches = around
  return {
    k: "fn", line: e.line, name: x.name, params: [], defaults: [], needed: 0,
    shown: [], body: [s]
  }
}

# ---------------------------------------------------------------- expressions

fn expressions(u, nodes) {
  return map(nodes, node => expression(u, node))
}

fn expression_or_nil(u, e) {
  if e == nil {
    return nil
  }
  return expression(u, e)
}

fn expression(u, e) {
  k = e.k
  line = at(u, e)
  if k == "name" {
    return {k: k, line: line, name: note(u, e.name)}
  }
  if k == "num" {
    return number(e, line)
  }
  if k == "text" or k == "bool" or k == "date" {
    return {k: k, line: line, v: e.v}
  }
  if k == "nil" {
    return {k: k, line: line}
  }
  if k == "self" {
    return {k: "name", line: line, name: names.SELF}
  }
  if k == "call" {
    f = expression(u, e.f)
    called = ""
    if e.f.k == "name" {
      f.name = function_name(u, e.f.name)
      if not has(u.names, f.name) {
        called = get(u.called, f.name, f.name)
      }
    }
    return block_after(e, with_arguments(u, e.args, {k: k, line: line, f: f}), called)
  }
  if k == "method" {
    a = expression(u, e.a)
    made = member(u, e, {k: k, line: line, a: a, name: e.name})
    return block_after(e, with_arguments(u, e.args, made), "")
  }
  if k == "field" {
    return member(u, e, {k: k, line: line, a: expression(u, e.a), name: e.name})
  }
  if k == "index" {
    a = expression(u, e.a)
    return {k: k, line: line, a: a, i: expression(u, e.b)}
  }
  if k == "bin" {
    a = expression(u, e.a)
    return {k: k, line: line, op: e.op, a: a, b: expression(u, e.b)}
  }
  if k == "cmp" {
    items = expressions(u, e.items)
    if len(items) == 2 {
      return {k: k, line: line, op: e.ops[1], a: items[1], b: items[2]}
    }
    return {k: "chain", line: line, items: items, ops: e.ops}
  }
  if k == "and" or k == "or" {
    a = expression(u, e.a)
    return {k: k, line: line, a: a, b: expression(u, e.b)}
  }
  if k == "neg" or k == "not" {
    return {k: k, line: line, a: expression(u, e.a)}
  }
  if k == "convert" {
    return {k: k, line: line, a: expression(u, e.a), unit: unit_key(e.unit)}
  }
  if k == "percent" {
    a = expression(u, e.a)
    if a.k == "int" or a.k == "num" {
      return {k: "amount", line: line, number: a, unit: "% 1"}
    }
    return {k: k, line: line, a: a}
  }
  if k == "interp" {
    return {k: k, line: line, parts: map(e.parts, part => piece(u, part))}
  }
  if k == "list" {
    return {k: k, line: line, items: expressions(u, e.items)}
  }
  if k == "map" {
    return {k: k, line: line, keys: e.keys, values: expressions(u, e.values)}
  }
  if k == "range" {
    a = expression(u, e.a)
    return {k: k, line: line, a: a, b: expression(u, e.b), inclusive: e.op == ".."}
  }
  if k == "lambda" {
    return function_parts(u, e, {k: k, line: line})
  }
  if k == "match" {
    a = expression(u, e.a)
    arms = map(e.arms, arm => {
      patterns: map(arm.patterns, p => pattern(u, p)), body: statements(u, arm.body)
    })
    made = {k: k, line: line, a: a, arms: arms}
    push(u.matches, made)
    return made
  }
  if k == "if" {
    made = {
      k: k, line: line, cond: expression(u, e.cond), then: statements(u, e.then),
      els: statements(u, tree.some(e.els))
    }
    # What is in them belongs to the function, as with the cases of match.
    ways = [{patterns: [], body: made.then}, {patterns: [], body: made.els}]
    push(u.matches, {a: made.cond, arms: ways})
    return made
  }
  # gen.os does not know the others yet.
  return {k: k, line: line}
}

# Notes for names.os what it needs to know about the block after a call of the
# built-in function `called` (or ""): whether it shares the names of the place
# where it is written, and whether it is sure to run at once.
fn block_after(e, made, called) {
  if has(e, "block") {
    made.block = true
    block = names.block_of(made)
    # That of a window starts anew each time the window is drawn, so it has
    # variables of its own.
    block.shares = called != "window"
    block.now = called in ["row", "card"]
  }
  return made
}

# A pattern of match. An end that a range does not have is nil: ..<15
fn pattern(u, p) {
  if p.k != "range" {
    return expression(u, p)
  }
  line = at(u, p)
  ends = map([p.a, p.b], e => {
    if e == nil { {k: "nil", line: line} } else { expression(u, e) }
  })
  return {k: "range", line: line, a: ends[1], b: ends[2], inclusive: p.op == ".."}
}

# A piece of a text: {lit} or {code}.
fn piece(u, part) {
  if has(part, "lit") {
    return part
  }
  return {code: expression(u, part.code)}
}

# The arguments of a call. `names` are those of the last ones that have one.
fn with_arguments(u, args, made) {
  made.args = []
  made.names = []
  for a in args {
    if a.k == "named" {
      push(made.names, {name: a.name, line: at(u, a)})
      a = a.a
    }
    push(made.args, expression(u, a))
  }
  return made
}

# A whole number, or n / d in lowest terms; with a unit, an amount of it.
fn number(e, line) {
  if e.unit != nil {
    plain = number({text: e.text, number: e.number, unit: nil}, line)
    return {k: "amount", line: line, number: plain, unit: unit_key(e.unit)}
  }
  parts = fraction_of(syntax.number_of(e.text) * e.number)
  if parts[2] == 1 {
    return {k: "int", line: line, v: parts[1]}
  }
  return {k: "num", line: line, n: parts[1], d: parts[2]}
}

# A unit as a text (see `unit_for` in ../runtime/amounts.os): the name and
# the power of each unit in it, "km 1 h -1".
fn unit_key(terms) {
  return join(map(terms, term => term[1].name + " " + term[2]), " ")
}

# [n, d] of an exact number.
fn fraction_of(x) {
  whole = floor(x)
  if x == whole {
    return [x, 1]
  }
  # x - whole is below 1, so what is left gets smaller each time, as when a
  # greatest common divisor is looked for.
  rest = fraction_of(1 / (x - whole))
  return [whole * rest[1] + rest[2], rest[1]]
}
