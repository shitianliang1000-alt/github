# The grammar of Python: from tokens to nodes.
#
# A node is a map: k is its kind, a the token where it starts and z the one
# where it ends (positions in messages come from these two).
#
# Expressions
#   name {id}   int {v}   float {bits}   imag {bits}   str {v}   bytes {v}
#   const {v}: None, True, False or ...
#   fstr {parts}: str nodes and fval {e, conv, spec}
#   tuple list set {items}   dict {ks, vs}: a key is nil for **
#   star {e}: *e
#   un {op, e}   bin {op, l, r}   and or {items}   cmp {l, ops, items}
#   ifexp {c, yes, no}   lambda {params, body}   walrus {l, r}
#   call {f, args, kws: {name (nil for **), e, a, z}}
#   attr {e, name}   index {e, i}   slice {lo, hi, step}
#   listcomp setcomp genexp {e, fors}   dictcomp {key, value, fors}
#     fors: {target, iter, ifs, wait (async)}
#   yield {e}   yieldfrom {e}   await {e}
# Statements
#   expr {e}   assign {targets, e}   aug {op, l, r}   ann {l, ann, e, plain}
#   if {c, body, els}   while {c, body, els}
#   for {target, iter, body, els, wait}   with {items: {e, l}, body, wait}
#   try {body, handlers: {type, name, body, a, z}, els, fin, star}
#   def {name, params, body, returns, marks, wait, types}   class {name,
#     bases, kws, body, marks, types}: marks are its decorators, types what
#     is in [T, U] after the name: {name, stars, bound, e, made}, with made
#     the expression that makes it
#   return {e}   raise {e, from}   assert {e, msg}   del {items}
#   global nonlocal {names}   import {names}   from {module, up, names}:
#     {name, id (after as, or nil)}
#   pass break continue   match {e, cases: {p, guard, body}}
# params: {plain: [param], before: how many are before /, rest: param after *
#   or nil, bare: whether there is a * alone, named: [param], others: param
#   after ** or nil}; param {name, ann, e (default), a, z}
# Patterns
#   value {e}   const {v}   any {name, p}: p as name   list {items}   star
#   {name}   dict {ks, ps, rest}   class {f, ps, names, nps}   or {items}
#
# A rule that does not fit sets p.failed to 1, and then the token is one
# that fits nowhere: so every rule comes to its end. When a statement does
# not fit the grammar, it is read again (p.again), and now the rules look for
# the usual mistakes: this is the order in which Python itself looks for
# them. One that is found sets p.failed to 2.

import "../floats"
import "messages"
import "source"

let STOP = {k: "stop", v: "", line: 0, col: 0, end_line: 0, end_col: 0, more: nil, level: 0}
let AUG = {
  "+=": "+", "-=": "-", "*=": "*", "/=": "/", "//=": "//", "%=": "%",
  "@=": "@", "&=": "&", "|=": "|", "^=": "^", "<<=": "<<", ">>=": ">>",
  "**=": "**"
}
# How tightly the operators with two sides hold.
let LEVELS = {
  "|": 1, "^": 2, "&": 3, "<<": 4, ">>": 4, "+": 5, "-": 5, "*": 6, "/": 6,
  "//": 6, "%": 6, "@": 6
}
# Words that are only special in some places.
let SOFT = {"match": true, "case": true, "type": true, "_": true}

fn parse(s, text) {
  x = source.tokens(s, text)
  toks = x.found
  push(toks, STOP)
  p = {
    s: s, x: x, toks: toks, n: len(toks), at: 1, t: toks[1],
    failed: 0, error: nil, again: false, second: false, memo: {},
    # The last token that was looked at.
    most: 1,
    # Where the statement starts that this is in.
    from: 1,
    # What [T] after a name and the statement type need of the module typing.
    helpers: {}
  }
  body = []
  while p.t.k != "end" and p.failed == 0 {
    statement(p, body)
  }
  if p.failed > 0 {
    explain(p)
  }
  source.tell_notes(s, p.n)
  if len(p.helpers) > 0 {
    body = with_helpers(p, body)
  }
  return {k: "module", body: body}
}

# The names of helpers start with a point, so no program has them.
fn helper(p, a, z, name, args, kws) {
  if not has(p.helpers, name) {
    p.helpers[name] = {name: name, id: "." + name, a: a, z: z}
  }
  return {k: "call", a: a, z: z, f: {k: "name", a: a, z: z, id: "." + name}, args: args, kws: kws}
}

fn with_helpers(p, body) {
  return with_names(body, "typing", values(p.helpers))
}

# The statements with an import statement in front of them, but behind what
# has to be the first in a file.
fn with_names(body, module, names) {
  n = 0
  for s in body {
    if s.k == "expr" and s.e.k == "str" and n == 0 or s.k == "from" and s.up == 0 and s.module == "__future__" {
      n += 1
    } else {
      break
    }
  }
  x = {k: "from", a: names[1].a, z: names[1].z, module: module, up: 0, names: names}
  return body[1..n] + [x] + body[n + 1..len(body)]
}

fn no_params() {
  return {plain: [], before: 0, rest: nil, bare: false, named: [], others: nil}
}

# T: int = str in brackets after a name: _type_parameter("T", 0, bound=lambda:
# int, default=lambda: str). These are worked out when somebody asks.
fn made_type(p, t) {
  kws = []
  if t.bound != nil {
    e = {k: "lambda", a: t.bound.a, z: t.bound.z, params: no_params(), body: t.bound}
    push(kws, {name: "bound", e: e, a: t.a, z: t.z})
  }
  if t.e != nil {
    e = {k: "lambda", a: t.e.a, z: t.e.z, params: no_params(), body: t.e}
    push(kws, {name: "default", e: e, a: t.a, z: t.z})
  }
  args = [{k: "str", a: t.z, z: t.z, v: t.name}, {k: "int", a: t.z, z: t.z, v: t.stars}]
  return helper(p, t.a, t.z, "_type_parameter", args, kws)
}

# type Pair[T] = tuple[T, T] stands for
# Pair = _type_alias("Pair", lambda T: tuple[T, T], _type_parameter("T", 0)).
fn alias_statement(p, a, name, types, e) {
  params = no_params()
  params.plain = map(types, t => {name: t.name, ann: nil, e: nil, a: t.a, z: t.z})
  value = {k: "lambda", a: e.a, z: e.z, params: params, body: e}
  text = {k: "str", a: name, z: name, v: name.v}
  made = helper(p, a, last(p), "_type_alias", [text, value] + map(types, t => t.made), [])
  return {k: "assign", a: a, z: last(p), targets: [{k: "name", a: name, z: name, id: name.v}], e: made}
}

# The names of [T, *U] as an expression: T, *U.
fn type_names(types) {
  names = []
  for t in types {
    e = {k: "name", a: t.z, z: t.z, id: t.name}
    if t.stars == 1 {
      e = {k: "star", a: t.a, z: t.z, e: e}
    }
    push(names, e)
  }
  return {k: "tuple", a: types[1].a, z: types[len(types)].z, items: names}
}

# Finds out what is wrong with the statement that does not fit, and ends.
fn explain(p) {
  s = p.s
  bad = p.x.bad
  far = p.most
  first = p.toks[p.from]
  if first.k == "name" and first.v == "match" and starts_expression(p.toks[p.from + 1]) {
    # Python has looked further, as this might be a match statement.
    p.failed = 0
    p.second = true
    go(p, p.from + 1)
    e = attempt(p, subject)
    if p.failed == 2 {
      messages_of(s, p.error)
    }
    if e != nil and accept(p, ":") and accept(p, "newline") {
      accept(p, "indent")
    }
    far = p.most
    p.failed = 1
  }
  source.tell_notes(s, far)
  if p.failed == 1 and p.toks[far].k != "bad" {
    p.failed = 0
    p.again = true
    p.second = true
    p.memo = {}
    go(p, p.from)
    statement(p, [])
  }
  if p.failed == 2 and bad != nil and p.error == bad {
    messages_of(s, bad)
  }
  t = p.toks[far]
  if p.failed != 2 and t.k == "indent" and p.toks[p.most].k != "bad" {
    source.wrong(s, "IndentationError", "unexpected indent", t.line, t.end_col - 1, t.line, -1)
  }
  if p.failed != 2 and t.k == "dedent" and p.toks[p.most].k != "bad" {
    source.wrong(s, "IndentationError", "unexpected unindent", t.line, t.col, t.line, -1)
  }
  # What is wrong with the tokens comes first: if it is weak, only when it
  # was reached, and a bracket that is open to the end of the program only
  # when it is on a line before this one.
  if bad != nil {
    t2 = p.toks[p.most]
    if t2.k == "bad" or bad.wins == "always" {
      messages_of(s, bad)
    }
    if bad.wins == "weak" and len(p.x.open) > 0 {
      bad = source.never_closed(p.x)
    }
    if bad.wins == "later" and t2.line > bad.line {
      messages_of(s, bad)
    }
  }
  if p.failed == 2 {
    messages_of(s, p.error)
  }
  source.wrong_at(s, t, "invalid syntax")
}

fn messages_of(s, e) {
  source.wrong(s, e.kind, e.text, e.line, e.col, e.end_line, e.end_col)
}

# ---------------------------------------------------------------- moving on

fn go(p, at) {
  if p.failed < 2 {
    p.at = at
    p.t = p.toks[at]
  }
}

fn advance(p) {
  if p.at >= p.n {
    return nil
  }
  p.at += 1
  p.t = p.toks[p.at]
  if p.at > p.most {
    p.most = p.at
  }
  if p.second and p.t.k == "bad" and p.failed == 0 {
    # Python reads a token when it needs one, and stops here.
    p.failed = 2
    p.error = p.x.bad
    p.at = p.n
    p.t = STOP
  }
}

fn next_kind(p) {
  if p.at + 1 > p.n {
    return "stop"
  }
  return p.toks[p.at + 1].k
}

# The last token of what was just read. The ends of lines and blocks do not
# count.
fn last(p) {
  i = p.at - 1
  while i > 1 and p.toks[i].k in ["newline", "dedent", "indent", "end"] {
    i -= 1
  }
  if i < 1 {
    i = 1
  }
  return p.toks[i]
}

# This token does not fit.
fn miss(p) {
  if p.failed == 0 {
    p.failed = 1
    p.at = p.n
    p.t = STOP
  }
  return {k: "bad", a: STOP, z: STOP}
}

# A mistake was found, from the token a to the token z.
fn found(p, a, z, text) {
  return found_kind(p, "SyntaxError", a, z, text)
}

fn found_kind(p, kind, a, z, text) {
  if p.failed == 0 {
    p.failed = 2
    p.error = {
      kind: kind, text: text, line: a.line, col: a.col, end_line: z.end_line, end_col: z.end_col
    }
    p.at = p.n
    p.t = STOP
  }
  return {k: "bad", a: STOP, z: STOP}
}

# The same at the last token that was seen.
fn found_there(p, text) {
  t = p.toks[p.most]
  return found(p, t, t, text)
}

# The same from the token a to where the reader is.
fn found_from(p, a, text) {
  t = p.toks[p.most]
  return found(p, a, {end_line: t.end_line, end_col: t.end_col - 1}, text)
}

fn need(p, k) {
  if p.t.k == k {
    advance(p)
    return true
  }
  miss(p)
  return false
}

fn accept(p, k) {
  if p.t.k == k {
    advance(p)
    return true
  }
  return false
}

# A sign that has to come here whatever else might be meant.
fn surely(p, k) {
  if p.t.k == k {
    advance(p)
  } else if p.t.k == "bad" {
    miss(p)
  } else {
    found(p, p.t, p.t, "expected '" + k + "'")
  }
}

# Tries a rule: what it returns, or nil when it does not fit; then this is
# where it was before.
fn attempt(p, rule) {
  at = p.at
  r = rule(p)
  if p.failed == 1 {
    p.failed = 0
    go(p, at)
    return nil
  }
  return r
}

# Tries a rule without looking for mistakes in it.
fn plainly(p, rule) {
  was = p.again
  p.again = false
  r = attempt(p, rule)
  p.again = was
  return r
}

# The same for something that Python does in another way: it is not
# remembered.
fn aside(p, rule) {
  memo = p.memo
  p.memo = {}
  r = plainly(p, rule)
  p.memo = memo
  return r
}

# Tries a rule, and when a part at its end does not fit, what is before it
# counts.
fn partly(p, rule) {
  was_second = p.second
  was_again = p.again
  p.second = true
  p.again = false
  r = attempt(p, rule)
  p.second = was_second
  p.again = was_again
  return r
}

# When a statement is read again, a part that does not fit is left out, and
# what is before it counts: whether that is so for the part from `at` on.
# Then this is there again.
fn back(p, at) {
  if p.failed == 1 and p.second {
    p.failed = 0
    go(p, at)
    return true
  }
  return false
}

# The rule at this place, from memory if it was read here before: also when
# that was without looking for mistakes, as Python does it.
fn remembered(p, name, rule) {
  key = name + p.at
  known = get(p.memo, key)
  if known != nil {
    if known.failed {
      return miss(p)
    }
    go(p, known.at)
    return known.r
  }
  r = rule(p)
  if p.failed < 2 {
    p.memo[key] = {r: r, at: p.at, failed: p.failed == 1}
  }
  return r
}

# ---------------------------------------------------------------- statements

fn statement(p, out) {
  outer = p.from
  p.from = p.at
  k = p.t.k
  if k == "if" {
    push(out, if_statement(p))
  } else if k == "for" {
    push(out, for_statement(p, p.t, false))
  } else if k == "while" {
    push(out, while_statement(p))
  } else if k == "def" {
    push(out, definition(p, p.t, [], false))
  } else if k == "class" {
    push(out, class_statement(p, []))
  } else if k == "try" {
    push(out, try_statement(p))
  } else if k == "with" {
    push(out, with_statement(p, p.t, false))
  } else if k == "@" {
    push(out, decorated(p))
  } else if k == "async" {
    a = p.t
    p.s.has_async = true
    advance(p)
    if p.t.k == "def" {
      push(out, definition(p, a, [], true))
    } else if p.t.k == "for" {
      push(out, for_statement(p, a, true))
    } else if p.t.k == "with" {
      push(out, with_statement(p, a, true))
    } else {
      miss(p)
    }
  } else if k == "name" and p.t.v == "match" and is_match(p) {
    push(out, match_statement(p))
  } else {
    if p.again and k == "name" and p.t.v == "match" {
      match_again(p)
    }
    if p.failed == 0 {
      simple_statements(p, out)
    }
  }
  if p.failed == 0 {
    p.from = outer
  }
}

fn simple_statements(p, out) {
  while true {
    push(out, simple(p))
    if p.failed > 0 {
      return nil
    }
    if not accept(p, ";") {
      break
    }
    if p.t.k == "newline" {
      break
    }
  }
  need(p, "newline")
}

# The statements after a : . `what` they belong to is for the message when
# they are missing.
fn block(p, what, t) {
  body = []
  if p.t.k != "newline" {
    simple_statements(p, body)
    return body
  }
  advance(p)
  if p.t.k != "indent" {
    if p.again {
      found_kind(p, "IndentationError", p.t, p.t, "expected an indented block after " + what + " on line " + t.line)
    }
    miss(p)
    return body
  }
  advance(p)
  while p.t.k != "dedent" and p.failed == 0 {
    if p.t.k == "end" {
      break
    }
    statement(p, body)
  }
  accept(p, "dedent")
  return body
}

# The : at the end of the first line of a statement.
fn colon(p) {
  if p.t.k == ":" {
    advance(p)
  } else if p.again and p.t.k == "newline" {
    found_there(p, "expected ':'")
  } else {
    miss(p)
  }
}

fn if_statement(p) {
  a = p.t
  what = "'" + a.k + "' statement"
  advance(p)
  c = named_expression(p)
  colon(p)
  body = block(p, what, a)
  els = nil
  if p.t.k == "elif" {
    els = [if_statement(p)]
  } else {
    els = else_block(p)
  }
  return {k: "if", a: a, z: last(p), c: c, body: body, els: els}
}

fn else_block(p) {
  if p.t.k != "else" {
    return []
  }
  t = p.t
  advance(p)
  surely(p, ":")
  return block(p, "'else' statement", t)
}

fn while_statement(p) {
  a = p.t
  advance(p)
  c = named_expression(p)
  colon(p)
  body = block(p, "'while' statement", a)
  els = else_block(p)
  return {k: "while", a: a, z: last(p), c: c, body: body, els: els}
}

fn for_statement(p, a, wait) {
  t = p.t
  advance(p)
  target = for_target(p)
  need(p, "in")
  iter = star_expressions(p)
  colon(p)
  body = block(p, "'for' statement", t)
  els = else_block(p)
  return {k: "for", a: a, z: last(p), target: target, iter: iter, body: body, els: els, wait: wait}
}

# What a for loop gives values to.
fn for_target(p) {
  at = p.at
  e = loop_places(p)
  if p.failed == 0 and is_place(e) and p.t.k == "in" {
    return e
  }
  if p.failed < 2 and p.again {
    p.failed = 0
    go(p, at)
    e = attempt(p, star_expressions)
    if p.failed == 0 and e != nil {
      bad = bad_target(e, true)
      if bad != nil {
        return found(p, bad.a, bad.z, "cannot assign to " + name_of(bad))
      }
    }
  }
  return miss(p)
}

# Things with commas between them, each without operators.
fn loop_places(p) {
  return several(p, primary)
}

# The same, each without `in` and the like.
fn target_list(p) {
  return several(p, bits_or)
}

fn several(p, rule) {
  a = p.t
  e = starred(p, rule)
  if p.t.k != "," {
    return e
  }
  items = [e]
  while accept(p, ",") {
    if not starts_expression(p.t) and p.t.k != "*" {
      break
    }
    at = p.at
    e = starred(p, rule)
    if back(p, at) {
      break
    }
    push(items, e)
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

fn with_statement(p, a, wait) {
  t = p.t
  advance(p)
  items = nil
  if p.t.k == "(" {
    # Either these are around all items, or they belong to the first one.
    at = p.at
    items = attempt(p, with_items_inside)
    if p.failed > 0 {
      return miss(p)
    }
    if items == nil {
      go(p, at)
    }
  }
  if items == nil {
    items = [with_item(p)]
    while p.t.k == "," {
      advance(p)
      push(items, with_item(p))
    }
  }
  colon(p)
  body = block(p, "'with' statement", t)
  return {k: "with", a: a, z: last(p), items: items, body: body, wait: wait}
}

fn with_items_inside(p) {
  advance(p)
  items = []
  while p.t.k != ")" {
    push(items, with_item(p))
    if not accept(p, ",") {
      break
    }
  }
  if len(items) == 0 {
    miss(p)
  }
  need(p, ")")
  if p.t.k != ":" {
    miss(p)
  }
  return items
}

fn with_item(p) {
  e = expression(p)
  l = nil
  if accept(p, "as") {
    at = p.at
    if p.again {
      l = attempt(p, expression)
      if p.failed == 0 and l != nil and p.t.k in [",", ")", ":"] and bad_target(l, false) != nil {
        bad = bad_target(l, false)
        return found(p, bad.a, bad.z, "cannot assign to " + name_of(bad))
      }
      if p.failed > 0 {
        return {e: e, l: l}
      }
      go(p, at)
    }
    l = starred(p, primary)
    if p.failed == 0 and not is_place(l) {
      go(p, at)
      miss(p)
    }
  }
  return {e: e, l: l}
}

fn try_statement(p) {
  a = p.t
  advance(p)
  surely(p, ":")
  body = nil
  if not (p.again and p.t.k == "except") {
    body = block(p, "'try' statement", a)
  }
  handlers = []
  els = []
  fin = nil
  star = nil
  if p.failed == 0 and p.t.k != "except" and p.t.k != "finally" {
    if p.again {
      return found_there(p, "expected 'except' or 'finally' block")
    }
    return miss(p)
  }
  while p.t.k == "except" {
    t = p.t
    advance(p)
    is_star = accept(p, "*")
    what = "'except' statement"
    if is_star {
      what = "'except*' statement"
      if p.again and (p.t.k == ":" or p.t.k == "newline") {
        return found_there(p, "expected one or more exception types")
      }
    }
    if star != nil and star != is_star and p.again {
      if is_star {
        return found(p, t, last(p), "cannot have both 'except' and 'except*' on the same 'try'")
      }
      return found(p, t, t, "cannot have both 'except' and 'except*' on the same 'try'")
    }
    if star != nil and star != is_star {
      return miss(p)
    }
    star = is_star
    type = nil
    name = nil
    if p.t.k != ":" and not (p.again and p.t.k == "newline") {
      type = expression(p)
      if p.t.k == "," and p.failed == 0 and p.again {
        first = type
        advance(p)
        more = attempt(p, expressions)
        if p.failed == 0 and more != nil {
          if accept(p, "as") {
            accept(p, "name")
          }
          if p.t.k == ":" {
            return found_from(p, first.a, "multiple exception types must be parenthesized")
          }
        }
        return miss(p)
      }
      if accept(p, "as") {
        name = p.t.v
        need(p, "name")
      }
    }
    colon(p)
    lines = block(p, what, t)
    push(handlers, {type: type, name: name, body: lines, a: t, z: last(p)})
    if p.failed > 0 {
      return miss(p)
    }
  }
  if len(handlers) > 0 {
    els = else_block(p)
  }
  if p.t.k == "finally" {
    t = p.t
    advance(p)
    surely(p, ":")
    fin = block(p, "'finally' statement", t)
  }
  if body == nil {
    return miss(p)
  }
  return {k: "try", a: a, z: last(p), body: body, handlers: handlers, els: els, fin: fin, star: star == true}
}

fn decorated(p) {
  marks = []
  while accept(p, "@") {
    push(marks, named_expression(p))
    need(p, "newline")
  }
  a = p.t
  if a.k == "class" {
    return class_statement(p, marks)
  }
  if a.k == "async" {
    advance(p)
    if p.t.k == "def" {
      return definition(p, a, marks, true)
    }
  } else if a.k == "def" {
    return definition(p, a, marks, false)
  }
  return miss(p)
}

fn definition(p, a, marks, wait) {
  t = p.t
  advance(p)
  name = p.t
  need(p, "name")
  types = []
  if p.t.k == "[" and p.failed == 0 {
    at = p.at
    types = type_params(p)
    back(p, at)
  }
  surely(p, "(")
  params = parameters(p, ")")
  need(p, ")")
  returns = nil
  at = p.at
  if accept(p, "->") {
    returns = expression(p)
    back(p, at)
  }
  surely(p, ":")
  body = block(p, "function definition", t)
  return {
    k: "def", a: a, z: last(p), name: name.v, params: params, body: body, returns: returns,
    marks: marks, wait: wait, types: types
  }
}

fn class_statement(p, marks) {
  a = p.t
  advance(p)
  name = p.t
  need(p, "name")
  types = type_params(p)
  given = {args: [], kws: []}
  if p.t.k == "(" {
    advance(p)
    given = arguments(p, false, true)
    need(p, ")")
  }
  colon(p)
  body = block(p, "class definition", a)
  if len(types) > 0 and p.failed == 0 {
    names = type_names(types)
    b = helper(p, types[1].a, types[1].z, "Generic", [], [])
    push(given.args, {k: "index", a: names.a, z: names.z, e: b.f, i: names})
    x = {k: "name", a: names.a, z: names.z, id: "__type_params__"}
    x = {k: "assign", a: names.a, z: names.z, targets: [x], e: names}
    if len(body) > 0 and body[1].k == "expr" {
      body = [body[1], x] + body[2..len(body)]
    } else {
      body = [x] + body
    }
  }
  return {
    k: "class", a: a, z: last(p), name: name.v, bases: given.args, kws: given.kws, body: body,
    marks: marks, types: types
  }
}

# [T: int, *Ts, **P = []] after a name: {name, stars, bound, e}, with e the
# value after =.
fn type_params(p) {
  names = []
  if p.t.k != "[" {
    return names
  }
  advance(p)
  if p.again and p.t.k == "]" {
    found(p, p.t, p.t, "Type parameter list cannot be empty")
  }
  while true {
    a = p.t
    stars = 0
    if accept(p, "*") {
      stars = 1
    } else if accept(p, "**") {
      stars = 2
    }
    t = {name: p.t.v, stars: stars, bound: nil, e: nil, a: a, z: p.t}
    push(names, t)
    need(p, "name")
    if accept(p, ":") {
      t.bound = expression(p)
    }
    if accept(p, "=") {
      t.e = starred(p, expression)
    }
    if p.failed == 0 {
      t.made = made_type(p, t)
    }
    if not accept(p, ",") or p.t.k == "]" {
      break
    }
  }
  need(p, "]")
  return names
}

# ---------------------------------------------------------------- parameters

# The parameters of a function up to `close`, or of lambda up to its colon.
fn parameters(p, close) {
  in_lambda = close == ":"
  r = {plain: [], before: 0, rest: nil, bare: false, named: [], others: nil}
  star = nil
  slash = false
  with_default = false
  while p.t.k != close {
    t = p.t
    if t.k == "/" {
      if p.again {
        if len(r.plain) == 0 and star == nil {
          if next_kind(p) == "," {
            found(p, t, t, "at least one argument must precede /")
          }
        } else if slash {
          found(p, t, t, "/ may appear only once")
        } else if star != nil {
          found(p, t, t, "/ must be ahead of *")
        }
      }
      if len(r.plain) == 0 or slash or star != nil {
        miss(p)
        return r
      }
      slash = true
      r.before = len(r.plain)
      advance(p)
      if p.again and p.t.k == "*" {
        found(p, p.t, p.t, "expected comma between / and *")
      }
    } else if t.k == "*" {
      if star != nil {
        if p.again and is_second_star(p, close) {
          found(p, t, t, "* argument may appear only once")
        }
        miss(p)
        return r
      }
      star = t
      advance(p)
      if p.t.k == "," or p.t.k == close {
        r.bare = true
        k = next_kind(p)
        if p.t.k == close or k == close or k == "**" {
          if p.again {
            if in_lambda {
              advance(p)
              found_there(p, "named arguments must follow bare *")
            } else {
              found(p, t, t, "named arguments must follow bare *")
            }
          }
          miss(p)
          return r
        }
      } else {
        r.rest = parameter(p, in_lambda, true)
        if p.t.k == "=" {
          if p.again {
            found(p, p.t, p.t, "var-positional argument cannot have default value")
          }
          miss(p)
          return r
        }
      }
    } else if t.k == "**" {
      advance(p)
      r.others = parameter(p, in_lambda, false)
      if p.t.k == "=" {
        if p.again {
          found(p, p.t, p.t, "var-keyword argument cannot have default value")
        }
        miss(p)
        return r
      }
      accept(p, ",")
      if p.t.k != close {
        if p.again and p.t.k in ["name", "*", "**", "/"] and p.toks[p.at - 1].k == "," {
          t = p.t
          z = t
          if t.k == "name" {
            x = parameter(p, in_lambda, false)
            z = x.z
          }
          found(p, t, z, "arguments cannot follow var-keyword argument")
        }
        miss(p)
      }
      return r
    } else if t.k == "(" and p.again and not with_default {
      # Python 2 had parameters in brackets.
      at = p.at
      advance(p)
      n = 0
      while p.t.k == "name" and p.failed == 0 {
        n += 1
        parameter(p, in_lambda, false)
        if not accept(p, ",") {
          break
        }
      }
      if n > 0 and p.t.k == ")" {
        if in_lambda {
          found(p, t, p.t, "Lambda expression parameters cannot be parenthesized")
        } else {
          found(p, t, p.t, "Function parameters cannot be parenthesized")
        }
      }
      go(p, at)
      miss(p)
      return r
    } else {
      x = parameter(p, in_lambda, false)
      if accept(p, "=") {
        if p.again and (p.t.k == "," or p.t.k == ")") {
          e = p.toks[p.at - 1]
          found(p, e, e, "expected default value expression")
        }
        x.e = expression(p)
        if star == nil {
          with_default = true
        }
      } else if with_default and star == nil {
        if p.again {
          if p.t.k == "," or p.t.k == close {
            found(p, t, t, "parameter without a default follows parameter with a default")
          }
        }
        miss(p)
        return r
      }
      if star == nil {
        push(r.plain, x)
      } else {
        push(r.named, x)
      }
    }
    if not accept(p, ",") {
      break
    }
  }
  return r
}

fn parameter(p, in_lambda, may_star) {
  a = p.t
  need(p, "name")
  ann = nil
  if not in_lambda and accept(p, ":") {
    if may_star {
      ann = starred(p, expression)
    } else {
      ann = expression(p)
    }
  }
  return {name: a.v, ann: ann, e: nil, a: a, z: last(p)}
}

# ---------------------------------------------------------------- simple statements

fn simple(p) {
  a = p.t
  k = a.k
  if k == "name" and a.v == "type" and next_kind(p) == "name" {
    if p.at + 2 > p.most {
      p.most = p.at + 2
    }
    after = p.toks[p.at + 2].k
    if after == "=" or after == "[" {
      advance(p)
      name = p.t
      advance(p)
      types = type_params(p)
      need(p, "=")
      e = expression(p)
      if p.failed == 0 {
        return alias_statement(p, a, name, types, e)
      }
      return {k: "pass", a: a, z: a}
    }
  }
  if k == "pass" or k == "break" or k == "continue" {
    advance(p)
    return {k: k, a: a, z: a}
  }
  if k == "return" {
    advance(p)
    e = nil
    if p.t.k != "newline" and p.t.k != ";" {
      e = star_expressions(p)
    }
    return {k: "return", a: a, z: last(p), e: e}
  }
  if k == "raise" {
    return raise_statement(p)
  }
  if k == "import" or k == "from" {
    return import_statement(p)
  }
  if k == "global" or k == "nonlocal" {
    advance(p)
    names = [p.t.v]
    need(p, "name")
    while accept(p, ",") {
      push(names, p.t.v)
      need(p, "name")
    }
    return {k: k, a: a, z: last(p), names: names}
  }
  if k == "del" {
    return del_statement(p)
  }
  if k == "assert" {
    return assert_statement(p)
  }
  if p.again {
    return assignment_again(p)
  }
  return assignment(p)
}

# An expression, or a name or place that gets a value.
fn assignment(p) {
  a = p.t
  e = right_side(p)
  k = p.t.k
  if k == "=" {
    targets = []
    while p.t.k == "=" {
      if e.k == "yield" or e.k == "yieldfrom" or bad_target(e, false) != nil {
        return miss(p)
      }
      push(targets, e)
      advance(p)
      e = right_side(p)
    }
    return {k: "assign", a: a, z: last(p), targets: targets, e: e}
  }
  if k == ":" {
    if not takes_type(p, a, e) {
      return miss(p)
    }
    advance(p)
    ann = expression(p)
    v = nil
    if accept(p, "=") {
      v = right_side(p)
    }
    return {k: "ann", a: a, z: last(p), l: e, ann: ann, e: v, plain: e.k == "name" and a.k == "name"}
  }
  if has(AUG, k) {
    if not is_one_place(e) {
      return miss(p)
    }
    advance(p)
    r = right_side(p)
    return {k: "aug", a: a, z: last(p), op: AUG[k], l: e, r: r}
  }
  return {k: "expr", a: a, z: last(p), e: e}
}

# Whether e, which the reader has just read from a on, can have a type.
fn takes_type(p, a, e) {
  if not is_one_place(e) {
    return false
  }
  if a.k != "(" or last(p).k == ")" {
    return true
  }
  # (a).b: int does not fit, but (a.b): int and (a()).b: int do.
  while e.a == a and e.k in ["attr", "index", "call"] {
    if e.k == "call" {
      e = e.f
    } else {
      e = e.e
    }
  }
  return not is_one_place(e)
}

fn right_side(p) {
  if p.t.k == "yield" {
    return yield_expression(p)
  }
  return star_expressions(p)
}

# The same when the statement does not fit, or what comes after it: only if
# this is not the right form of one is there a mistake with what gets a value.
fn assignment_again(p) {
  at = p.at
  a = p.t
  e = aside(p, right_side)
  k = p.t.k
  if e != nil and (k == ":" and takes_type(p, a, e) or has(AUG, k) and is_one_place(e)) {
    advance(p)
    if k == ":" {
      r = attempt(p, expression)
      if r != nil and p.failed == 0 and accept(p, "=") {
        r = attempt(p, right_side)
      }
    } else {
      r = attempt(p, right_side)
      if r == nil {
        return miss(p)
      }
    }
    if p.failed > 0 or r != nil {
      return {k: "expr", a: a, z: a, e: a}
    }
    go(p, at)
  } else if e != nil and k == "=" {
    go(p, at)
    # Targets that are right, and what comes after them.
    while true {
      here = p.at
      e = aside(p, star_expressions)
      if e == nil or p.t.k != "=" or bad_target(e, false) != nil {
        go(p, here)
        break
      }
      advance(p)
    }
    if p.at > at {
      r = attempt(p, right_side)
      if p.failed > 0 or r != nil and p.t.k != "=" {
        return {k: "expr", a: a, z: a, e: a}
      }
    }
  }
  go(p, at)
  look_for_targets(p)
  if p.failed > 0 {
    return miss(p)
  }
  return {k: "expr", a: a, z: a, e: right_side(p)}
}

# When a statement does not fit: the mistakes with what gets a value.
fn look_for_targets(p) {
  at = p.at
  t = p.t
  inside = p.t.k == "(" or p.t.k == "["
  if inside {
    e = attempt(p, atom)
    if p.failed > 0 {
      return nil
    }
    if e != nil and (e.k == "list" or e.k == "tuple") and accept(p, ":") {
      if attempt(p, expression) != nil and p.failed == 0 {
        return found(p, e.a, e.z, "only single target (not " + e.k + ") can be annotated")
      }
      if p.failed > 0 {
        return nil
      }
    }
    go(p, at)
  }
  e = attempt(p, star_named_expression)
  if p.failed > 0 {
    return nil
  }
  if e != nil and accept(p, ",") {
    # Python looks for more of them, also when no comma is between two.
    while attempt(p, star_named_expression) != nil and p.failed == 0 {
      accept(p, ",")
    }
    if p.failed > 0 {
      return nil
    }
    if accept(p, ":") {
      if attempt(p, expression) != nil and p.failed == 0 {
        return found(p, e.a, e.z, "only single target (not tuple) can be annotated")
      }
    }
  }
  if p.failed > 0 {
    return nil
  }
  go(p, at)
  e = attempt(p, expression)
  if p.failed > 0 {
    return nil
  }
  if e != nil and p.t.k == ":" and not takes_type(p, t, e) {
    advance(p)
    if attempt(p, expression) != nil and p.failed == 0 {
      return found(p, e.a, e.z, "illegal target for annotation")
    }
    if p.failed > 0 {
      return nil
    }
  }
  go(p, at)
  while true {
    here = p.at
    if p.t.k == "yield" {
      e = attempt(p, yield_expression)
      if p.failed > 0 {
        return nil
      }
      if e != nil and p.t.k == "=" {
        return found(p, e.a, e.z, "assignment to yield expression not possible")
      }
      break
    }
    e = attempt(p, star_expressions)
    if p.failed > 0 {
      return nil
    }
    if e == nil {
      break
    }
    if p.t.k == "=" {
      bad = bad_target(e, false)
      if bad != nil {
        return found(p, bad.a, bad.z, "cannot assign to " + name_of(bad))
      }
      advance(p)
      continue
    }
    if here == at and has(AUG, p.t.k) and not (e.k in ["name", "attr", "index"]) {
      advance(p)
      if attempt(p, right_side) != nil and p.failed == 0 {
        return found(p, e.a, e.z, "'" + name_of(e) + "' is an illegal expression for augmented assignment")
      }
      if p.failed > 0 {
        return nil
      }
    }
    break
  }
  go(p, at)
}

# The part of what gets a value that cannot, or nil.
fn bad_target(e, in_for) {
  k = e.k
  if k == "list" or k == "tuple" {
    for x in e.items {
      bad = bad_target(x, in_for)
      if bad != nil {
        return bad
      }
    }
    return nil
  }
  if k == "star" {
    return bad_target(e.e, in_for)
  }
  if k == "cmp" and in_for {
    if e.ops[1] == "in" {
      return bad_target(e.l, in_for)
    }
    return nil
  }
  if k == "name" or k == "attr" or k == "index" {
    return nil
  }
  return e
}

# Whether a value can be put there: into a name, a part of something, or
# several of these.
fn is_place(e) {
  if e.k == "list" or e.k == "tuple" {
    return all(e.items, is_place)
  }
  if e.k == "star" {
    return is_place(e.e)
  }
  return is_one_place(e)
}

fn is_one_place(e) {
  return e.k == "name" or e.k == "attr" or e.k == "index"
}

# What a kind of expression is called in messages.
let NAMES = {
  attr: "attribute", index: "subscript", star: "starred", name: "name",
  list: "list", tuple: "tuple", lambda: "lambda", call: "function call",
  "and": "expression", "or": "expression", bin: "expression", un: "expression",
  genexp: "generator expression", yield: "yield expression",
  yieldfrom: "yield expression", await: "await expression",
  listcomp: "list comprehension", setcomp: "set comprehension",
  dictcomp: "dict comprehension", dict: "dict literal", set: "set display",
  fstr: "f-string expression", cmp: "comparison",
  ifexp: "conditional expression", walrus: "named expression"
}

fn name_of(e) {
  if e.k == "const" {
    if e.v == "..." {
      return "ellipsis"
    }
    return e.v
  }
  return get(NAMES, e.k, "literal")
}

fn raise_statement(p) {
  a = p.t
  advance(p)
  e = nil
  cause = nil
  if p.t.k != "newline" and p.t.k != ";" {
    e = expression(p)
    if accept(p, "from") {
      cause = expression(p)
    }
  }
  return {k: "raise", a: a, z: last(p), e: e, from: cause}
}

fn del_statement(p) {
  a = p.t
  advance(p)
  at = p.at
  was = p.again
  memo = p.memo
  p.again = false
  p.memo = {}
  e = nil
  if p.t.k == "*" {
    miss(p)
  } else {
    e = what_to_delete(p)
  }
  p.memo = memo
  p.again = was
  if p.failed == 0 and (p.t.k == "newline" or p.t.k == ";") and bad_del(e) == nil {
    items = [e]
    if e.k == "tuple" and e.a.k != "(" {
      items = e.items
    } else if e.k == "tuple" and p.toks[at].k == "(" and len(e.items) > 0 and e.z.k != ")" {
      items = e.items
    }
    return {k: "del", a: a, z: last(p), items: items}
  }
  if p.again and p.failed < 2 {
    p.failed = 0
    go(p, at)
    e = attempt(p, star_expressions)
    if p.failed == 0 and e != nil {
      bad = bad_del(e)
      if bad != nil {
        return found(p, bad.a, bad.z, "cannot delete " + name_of(bad))
      }
    }
  }
  return miss(p)
}

# What del takes away: no operators outside of brackets.
fn what_to_delete(p) {
  a = p.t
  e = primary(p)
  if p.t.k != "," {
    return e
  }
  items = [e]
  while accept(p, ",") {
    if not starts_expression(p.t) {
      break
    }
    push(items, primary(p))
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

fn bad_del(e) {
  if e.k == "list" or e.k == "tuple" {
    for x in e.items {
      bad = bad_del(x)
      if bad != nil {
        return bad
      }
    }
    return nil
  }
  if e.k == "name" or e.k == "attr" or e.k == "index" {
    return nil
  }
  return e
}

fn assert_statement(p) {
  a = p.t
  advance(p)
  e = expression(p)
  text = nil
  if accept(p, ",") {
    text = expression(p)
  }
  return {k: "assert", a: a, z: last(p), e: e, msg: text}
}

fn import_statement(p) {
  a = p.t
  advance(p)
  if a.k == "import" {
    if p.again and p.t.k == "newline" {
      return found(p, p.t, p.t, "Expected one or more names after 'import'")
    }
    names = [dotted_as(p)]
    while accept(p, ",") {
      push(names, dotted_as(p))
    }
    if p.again and p.t.k == "from" and all(names, x => x.id == nil) {
      advance(p)
      if attempt(p, dotted) != nil and p.failed == 0 {
        return found_from(p, a, "Did you mean to use 'from ... import ...' instead?")
      }
      return miss(p)
    }
    return {k: "import", a: a, z: last(p), names: names}
  }
  up = 0
  while p.t.k == "." or p.t.k == "..." {
    if p.t.k == "." {
      up += 1
    } else {
      up += 3
    }
    advance(p)
  }
  module = ""
  if up == 0 or p.t.k != "import" {
    module = dotted(p)
  }
  need(p, "import")
  if p.t.k == "*" {
    star = p.t
    advance(p)
    return {k: "from", a: a, z: star, module: module, up: up, names: [{name: "*", id: nil, a: star, z: star}]}
  }
  names = []
  if accept(p, "(") {
    while true {
      push(names, name_as(p))
      if not accept(p, ",") or p.t.k == ")" {
        break
      }
    }
    need(p, ")")
  } else {
    if p.again and p.t.k == "newline" {
      return found(p, p.t, p.t, "Expected one or more names after 'import'")
    }
    while true {
      push(names, name_as(p))
      if not accept(p, ",") {
        break
      }
      if p.t.k == "newline" {
        if p.again {
          return found_there(p, "trailing comma not allowed without surrounding parentheses")
        }
        return miss(p)
      }
    }
  }
  return {k: "from", a: a, z: last(p), module: module, up: up, names: names}
}

fn dotted(p) {
  name = p.t.v
  need(p, "name")
  while accept(p, ".") {
    name += "." + p.t.v
    need(p, "name")
  }
  return name
}

fn dotted_as(p) {
  a = p.t
  name = dotted(p)
  return {name: name, id: after_as(p), a: a, z: last(p)}
}

fn name_as(p) {
  a = p.t
  need(p, "name")
  return {name: a.v, id: after_as(p), a: a, z: last(p)}
}

fn after_as(p) {
  if not accept(p, "as") {
    return nil
  }
  id = p.t.v
  need(p, "name")
  return id
}

# ---------------------------------------------------------------- expressions

# Whether an expression can start with this token.
fn starts_expression(t) {
  return t.k in [
    "name", "num", "str", "bytes", "fstart", "(", "[", "\{", "-", "+", "~", "not", "lambda",
    "await", "None", "True", "False", "..."
  ]
}

# Several with commas between them are a tuple.
fn star_expressions(p) {
  a = p.t
  e = starred(p, expression)
  if p.t.k != "," {
    return e
  }
  items = [e]
  while accept(p, ",") {
    if not starts_expression(p.t) and p.t.k != "*" {
      break
    }
    at = p.at
    e = starred(p, expression)
    if back(p, at) {
      break
    }
    push(items, e)
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

fn expressions(p) {
  a = p.t
  e = expression(p)
  if p.t.k != "," {
    return e
  }
  items = [e]
  while accept(p, ",") {
    if not starts_expression(p.t) {
      break
    }
    at = p.at
    e = expression(p)
    if back(p, at) {
      break
    }
    push(items, e)
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

# *e, or what the rule reads.
fn starred(p, rule) {
  a = p.t
  if a.k == "*" {
    advance(p)
    e = bits_or(p)
    return {k: "star", a: a, z: last(p), e: e}
  }
  return rule(p)
}

fn star_named_expression(p) {
  return starred(p, named_expression)
}

fn expression(p) {
  if p.again {
    return remembered(p, "e", expression_again)
  }
  if p.second {
    return remembered(p, "e", simple_expression)
  }
  return simple_expression(p)
}

fn expression_again(p) {
  at = p.at
  t = p.t
  after = next_kind(p)
  if not (t.k == "name" and (after == "str" or after == "bytes" or has(SOFT, t.v))) {
    e = attempt(p, disjunction)
    if p.failed > 0 {
      return e
    }
    if e != nil and starts_expression(p.t) {
      b = plainly(p, simple_expression)
      if b != nil and not is_legacy(e) and last(p).level > 0 {
        return found(p, e.a, b.z, "invalid syntax. Perhaps you forgot a comma?")
      }
    }
    go(p, at)
  }
  e = attempt(p, disjunction)
  if p.failed > 0 {
    return e
  }
  if e != nil and accept(p, "if") {
    c = attempt(p, disjunction)
    if p.failed > 0 {
      return c
    }
    if c != nil and p.t.k != "else" and p.t.k != ":" {
      return found(p, e.a, c.z, "expected 'else' after 'if' expression")
    }
  }
  go(p, at)
  if t.k == "name" and after != "(" {
    advance(p)
    e = nil
    if starts_expression(p.t) or p.t.k == "*" {
      e = attempt(p, star_expressions)
    }
    if p.failed > 0 {
      return e
    }
    if e != nil and (t.v == "print" or t.v == "exec") {
      return found(p, t, e.z, "Missing parentheses in call to '" + t.v + "'. Did you mean " + t.v + "(...)?")
    }
    go(p, at)
  }
  return simple_expression(p)
}

fn is_legacy(e) {
  return e.k == "name" and (e.id == "print" or e.id == "exec")
}

fn simple_expression(p) {
  a = p.t
  if a.k == "lambda" {
    return lambda(p)
  }
  e = disjunction(p)
  if p.t.k != "if" {
    return e
  }
  at = p.at
  advance(p)
  c = disjunction(p)
  need(p, "else")
  no = expression(p)
  if back(p, at) {
    return e
  }
  return {k: "ifexp", a: a, z: last(p), c: c, yes: e, no: no}
}

fn lambda(p) {
  a = p.t
  advance(p)
  params = parameters(p, ":")
  if p.again and p.t.k == ":" and next_kind(p) == "ftext" {
    return found(p, a, p.t, "f-string: lambda expressions are not allowed without parentheses")
  }
  need(p, ":")
  body = expression(p)
  return {k: "lambda", a: a, z: last(p), params: params, body: body}
}

# x := e, or an expression.
fn named_expression(p) {
  a = p.t
  if a.k == "name" and next_kind(p) == ":=" {
    advance(p)
    l = {k: "name", a: a, z: a, id: a.v}
    advance(p)
    e = expression(p)
    return {k: "walrus", a: a, z: last(p), l: l, r: e}
  }
  if p.again {
    at = p.at
    e = attempt(p, expression)
    if p.failed > 0 {
      return e
    }
    if e != nil and accept(p, ":=") {
      if attempt(p, expression) != nil and p.failed == 0 {
        return found(p, e.a, e.z, "cannot use assignment expressions with " + name_of(e))
      }
      if p.failed > 0 {
        return e
      }
    }
    go(p, at)
    if starts_fixed(p) {
      return expression(p)
    }
    e = attempt(p, bits_or)
    if p.failed > 0 {
      return e
    }
    if e != nil and p.t.k == "=" {
      advance(p)
      b = attempt(p, bits_or)
      if p.failed > 0 {
        return e
      }
      if b != nil and p.t.k != "=" and p.t.k != ":=" {
        if e.k == "name" and a.k == "name" {
          return found(p, a, b.z, "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")
        }
        return found(p, e.a, e.z, "cannot assign to " + name_of(e) + " here. Maybe you meant '==' instead of '='?")
      }
    }
    go(p, at)
  }
  e = expression(p)
  if p.t.k == ":=" {
    return miss(p)
  }
  return e
}

# Whether a list, a tuple, a generator, True, False or None starts here.
fn starts_fixed(p) {
  a = p.t
  if a.k == "None" or a.k == "True" or a.k == "False" {
    return true
  }
  if a.k != "(" and a.k != "[" {
    return false
  }
  at = p.at
  e = attempt(p, atom)
  if p.failed > 0 {
    return true
  }
  go(p, at)
  return e != nil and e.k in ["list", "tuple", "genexp"] and e.a.line == a.line and e.a.col == a.col
}

fn disjunction(p) {
  if p.second {
    return remembered(p, "d", any_of)
  }
  return any_of(p)
}

fn any_of(p) {
  a = p.t
  e = all_of(p)
  if p.t.k != "or" {
    return e
  }
  items = [e]
  while p.t.k == "or" {
    at = p.at
    advance(p)
    r = all_of(p)
    if back(p, at) {
      break
    }
    push(items, r)
  }
  if len(items) == 1 {
    return e
  }
  return {k: "or", a: a, z: last(p), items: items}
}

fn all_of(p) {
  a = p.t
  e = inversion(p)
  if p.t.k != "and" {
    return e
  }
  items = [e]
  while p.t.k == "and" {
    at = p.at
    advance(p)
    r = inversion(p)
    if back(p, at) {
      break
    }
    push(items, r)
  }
  if len(items) == 1 {
    return e
  }
  return {k: "and", a: a, z: last(p), items: items}
}

fn inversion(p) {
  a = p.t
  if a.k == "not" {
    advance(p)
    e = inversion(p)
    return {k: "un", a: a, z: last(p), op: "not", e: e}
  }
  return comparison(p)
}

let COMPARE = {
  "==": true, "!=": true, "<": true, ">": true, "<=": true, ">=": true, "in": true, "is": true,
  "not": true
}

fn comparison(p) {
  a = p.t
  e = bits_or(p)
  if not has(COMPARE, p.t.k) {
    return e
  }
  ops = []
  items = []
  while has(COMPARE, p.t.k) {
    at = p.at
    k = p.t.k
    if k == "not" {
      if next_kind(p) != "in" {
        if p.at >= p.most and p.failed == 0 {
          p.most = p.at + 1
        }
        break
      }
      advance(p)
      k = "not in"
    } else if k == "is" and next_kind(p) == "not" {
      advance(p)
      k = "is not"
    } else if k == "<" and p.again {
      t = p.toks[p.at + 1]
      if t.k == ">" and t.line == p.t.line and t.col == p.t.end_col {
        return found(p, p.t, t, "invalid syntax.  Maybe you meant '!=' instead of '<>'?")
      }
    }
    advance(p)
    r = bits_or(p)
    if back(p, at) {
      break
    }
    push(ops, k)
    push(items, r)
  }
  if len(ops) == 0 {
    return e
  }
  return {k: "cmp", a: a, z: last(p), l: e, ops: ops, items: items}
}

fn bits_or(p) {
  if p.second {
    return remembered(p, "b", bits_or_of)
  }
  return binary(p, 1)
}

fn bits_or_of(p) {
  return binary(p, 1)
}

# Operators with two sides that hold at least as tightly as `level`.
fn binary(p, level) {
  a = p.t
  e = factor(p)
  while true {
    k = p.t.k
    here = get(LEVELS, k, 0)
    if here < level {
      return e
    }
    at = p.at
    sign = p.t
    advance(p)
    if p.again {
      double_sign(p, sign)
    }
    r = binary(p, here + 1)
    if back(p, at) {
      return e
    }
    e = {k: "bin", a: a, z: last(p), op: k, l: e, r: r}
  }
}

# a not after an operator, as in 1 + not x.
fn double_sign(p, sign) {
  if p.t.k == "not" and sign.k in ["+", "-", "*", "/", "%", "//", "@"] {
    t = p.t
    at = p.at
    e = attempt(p, inversion)
    if p.failed == 0 and e != nil {
      return found(p, t, e.e.z, "'not' after an operator must be parenthesized")
    }
    if p.failed == 0 {
      go(p, at)
    }
  }
}

fn factor(p, after_sign = false) {
  a = p.t
  if a.k == "-" or a.k == "+" or a.k == "~" {
    advance(p)
    if p.again and p.t.k == "not" and not after_sign {
      t = p.t
      advance(p)
      e = factor(p)
      return found(p, t, e.z, "'not' after an operator must be parenthesized")
    }
    e = factor(p, true)
    return {k: "un", a: a, z: last(p), op: a.k, e: e}
  }
  e = awaited(p)
  if p.t.k != "**" {
    return e
  }
  at = p.at
  advance(p)
  r = factor(p)
  if back(p, at) {
    return e
  }
  return {k: "bin", a: a, z: last(p), op: "**", l: e, r: r}
}

fn awaited(p) {
  a = p.t
  if a.k == "await" {
    advance(p)
    e = primary(p)
    return {k: "await", a: a, z: last(p), e: e}
  }
  return primary(p)
}

fn primary(p) {
  if p.second {
    return remembered(p, "p", primary_of)
  }
  return primary_of(p)
}

# Python tries after each value whether what stands there in brackets is a
# comprehension, and sees the mistakes in it.
fn after_value(p) {
  at = p.at
  advance(p)
  look_at_star(p, "")
  e = attempt(p, star_named_expression)
  if e != nil and p.failed == 0 {
    attempt(p, p => more_items(p, e, "]"))
  }
  if p.failed == 0 {
    go(p, at)
  }
}

fn primary_of(p) {
  a = p.t
  e = atom(p)
  while true {
    k = p.t.k
    at = p.at
    if p.again and (k == "\{" or k == "[") and p.failed == 0 {
      after_value(p)
      if p.failed > 0 {
        return e
      }
    }
    if k == "." {
      advance(p)
      name = p.t
      if name.k != "name" {
        miss(p)
        back(p, at)
        return e
      }
      advance(p)
      e = {k: "attr", a: a, z: name, e: e, name: name.v}
    } else if k == "(" {
      open = p.t
      advance(p)
      given = arguments(p)
      if not need(p, ")") {
        back(p, at)
        return e
      }
      z = last(p)
      if len(given.args) == 1 and given.args[1].k == "genexp" and has(given.args[1], "bare") {
        # f(x for x in y): the brackets belong to both.
        given.args[1].a = open
        given.args[1].z = z
      }
      e = {k: "call", a: a, z: z, f: e, args: given.args, kws: given.kws}
    } else if k == "[" {
      advance(p)
      i = subscript(p)
      if not need(p, "]") {
        back(p, at)
        return e
      }
      e = {k: "index", a: a, z: last(p), e: e, i: i}
    } else {
      return e
    }
  }
}

fn subscript(p) {
  a = p.t
  e = slice_or_star(p)
  if p.t.k != "," {
    if e.k == "star" {
      return {k: "tuple", a: a, z: last(p), items: [e]}
    }
    return e
  }
  items = [e]
  while accept(p, ",") {
    if p.t.k == "]" {
      break
    }
    push(items, slice_or_star(p))
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

fn slice_or_star(p) {
  a = p.t
  if a.k == "*" {
    advance(p)
    e = expression(p)
    if p.again and p.failed == 1 {
      p.failed = 0
      return found_there(p, "Invalid star expression")
    }
    return {k: "star", a: a, z: last(p), e: e}
  }
  lo = nil
  if a.k != ":" {
    is_named = a.k == "name" and next_kind(p) == ":="
    lo = named_expression(p)
    if p.t.k != ":" or is_named {
      return lo
    }
  }
  if not need(p, ":") {
    return miss(p)
  }
  hi = nil
  step = nil
  if p.t.k != ":" and p.t.k != "," and p.t.k != "]" {
    hi = expression(p)
  }
  if accept(p, ":") {
    if p.t.k != "," and p.t.k != "]" {
      step = expression(p)
    }
  }
  return {k: "slice", a: a, z: last(p), lo: lo, hi: hi, step: step}
}

# Whether a parameter without a value, or a comma, comes after this *.
fn is_second_star(p, close) {
  at = p.at
  advance(p)
  if p.t.k == "name" {
    attempt(p, p => parameter(p, close == ":", false))
    fits = p.t.k == "," or p.t.k == close
  } else {
    fits = p.t.k == ","
  }
  go(p, at)
  return fits and p.failed == 0
}

# What is between ( and ) of a call, or after the name of a class. `later`:
# only what comes after an argument that is in the wrong place.
fn arguments(p, later = false, in_class = false) {
  args = []
  kws = []
  start = p.at
  while p.t.k != ")" and p.failed == 0 {
    a = p.t
    if a.k == "*" {
      push(args, star_argument(p, a, kws, later))
    } else if a.k == "**" {
      advance(p)
      e = expression(p)
      no_value_for(p, a, "keyword argument unpacking")
      push(kws, {name: nil, e: e, a: a, z: last(p)})
    } else if a.k == "name" and next_kind(p) == "=" {
      advance(p)
      sign = p.t
      advance(p)
      if p.again and not later and (p.t.k == "," or p.t.k == ")") {
        found(p, a, sign, "expected argument value expression")
      }
      e = expression(p)
      if p.again and not later and p.t.k == "for" and p.failed == 0 {
        if attempt(p, comprehension) != nil and p.failed == 0 {
          found(p, a, sign, "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")
        }
      }
      push(kws, {name: a.v, e: e, a: a, z: last(p)})
    } else {
      if len(kws) > 0 and not p.again {
        # Only a name with = may come here.
        if a.k == "name" {
          advance(p)
        }
        miss(p)
        break
      }
      is_named = a.k == "name" and next_kind(p) == ":="
      e = argument(p)
      if p.failed > 0 {
        break
      }
      if is_named and p.t.k == "=" {
        miss(p)
        break
      }
      if p.again and p.t.k == "=" {
        if a.k == "True" or a.k == "False" or a.k == "None" {
          if p.at == start + 1 or p.toks[p.at - 1].k == a.k {
            found(p, a, p.t, "cannot assign to " + a.k)
          }
        }
        found(p, e.a, p.t, "expression cannot contain assignment, perhaps you meant \"==\"?")
      }
      if p.t.k == "async" and next_kind(p) != "for" {
        # Python looks at what follows only when a generator can be here.
        if p.at == p.most and (p.again or len(args) + len(kws) == 0 and not in_class) {
          p.most += 1
        }
      } else if (p.t.k == "for" or p.t.k == "async") and not later {
        if (in_class or len(args) + len(kws) > 0) and not p.again {
          miss(p)
          break
        }
        fors = comprehension(p)
        if p.failed > 0 {
          break
        }
        if len(args) + len(kws) > 0 or p.t.k == "," {
          if p.again {
            f = fors[len(fors)]
            z = f.iter
            if len(f.ifs) > 0 {
              z = f.ifs[len(f.ifs)]
            }
            if len(args) + len(kws) == 0 {
              # Python looks at the other arguments first.
              advance(p)
              arguments(p, true)
              if p.failed == 1 {
                p.failed = 0
              }
            }
            found(p, e.a, z.z, "Generator expression must be parenthesized")
          }
          # f(x for x in y,) is wrong too.
          miss(p)
          break
        }
        if in_class {
          miss(p)
          break
        }
        e = {k: "genexp", a: a, z: last(p), e: e, fors: fors, bare: true}
      }
      if len(kws) > 0 {
        if p.again and not later {
          text = "positional argument follows keyword argument"
          if any(kws, x => x.name == nil) {
            text += " unpacking"
          }
          # The place is after the arguments that follow.
          if accept(p, ",") {
            arguments(p, true)
            if p.failed == 1 {
              p.failed = 0
            }
          }
          found_there(p, text)
        }
        go(p, p.at - 1)
        miss(p)
      }
      push(args, e)
    }
    if not accept(p, ",") {
      break
    }
  }
  if p.again and not later and p.t.k == "for" {
    # As in f(a, b, **c for d in e): Python shows the last of a and b.
    fors = attempt(p, comprehension)
    if fors != nil and p.failed == 0 and len(args) > 1 {
      f = fors[len(fors)]
      z = f.iter
      if len(f.ifs) > 0 {
        z = f.ifs[len(f.ifs)]
      }
      found(p, args[len(args)].a, z.z, "Generator expression must be parenthesized")
    }
  }
  return {args: args, kws: kws}
}

fn star_argument(p, a, kws, later) {
  advance(p)
  e = nil
  if p.again {
    e = attempt(p, expression)
  } else {
    e = partly(p, expression)
  }
  if e == nil and p.failed == 0 {
    found_there(p, "Invalid star expression")
  }
  no_value_for(p, a, "iterable argument unpacking")
  if p.failed == 0 and any(kws, x => x.name == nil) {
    if p.again and not later {
      i = p.at
      while p.toks[i].line > a.line or p.toks[i].line == a.line and p.toks[i].col >= a.col {
        i -= 1
      }
      while accept(p, ",") and accept(p, "*") {
        attempt(p, expression)
      }
      found_from(p, p.toks[i], "iterable argument unpacking follows keyword argument unpacking")
    } else {
      miss(p)
    }
  }
  return {k: "star", a: a, z: last(p), e: e}
}

fn no_value_for(p, a, what) {
  if p.again and p.t.k == "=" and p.failed == 0 {
    advance(p)
    b = attempt(p, expression)
    if p.failed == 0 and b != nil {
      found(p, a, b.z, "cannot assign to " + what)
    }
    miss(p)
  }
}

# An argument without a name: x := 1 is one, x = 1 is not.
fn argument(p) {
  a = p.t
  if a.k == "name" and next_kind(p) == ":=" {
    return named_expression(p)
  }
  e = expression(p)
  if p.t.k == ":=" {
    return miss(p)
  }
  return e
}

# for … in … if …, one or more: [{target, iter, ifs, wait}].
fn comprehension(p) {
  fors = []
  if p.t.k == "async" and next_kind(p) != "for" {
    advance(p)
    miss(p)
    return fors
  }
  while p.t.k == "for" or p.t.k == "async" and next_kind(p) == "for" {
    wait = accept(p, "async")
    advance(p)
    at = p.at
    target = nil
    if p.again {
      target = attempt(p, target_list)
    } else {
      target = partly(p, target_list)
    }
    if p.failed == 0 {
      if target == nil and not p.again {
        go(p, at)
        target = target_list(p)
      } else if target != nil and p.t.k != "in" and p.toks[at].k != "*" {
        found_there(p, "'in' expected after for-loop variables")
      }
    }
    if p.failed == 0 and (target == nil or not is_place(target)) {
      if p.again {
        go(p, at)
        e = attempt(p, star_expressions)
        if p.failed == 0 and e != nil {
          bad = bad_target(e, true)
          if bad != nil {
            found(p, bad.a, bad.z, "cannot assign to " + name_of(bad))
          }
        }
      }
      miss(p)
    }
    need(p, "in")
    iter = disjunction(p)
    ifs = []
    while accept(p, "if") {
      push(ifs, disjunction(p))
    }
    push(fors, {target: target, iter: iter, ifs: ifs, wait: wait})
    if p.failed > 0 {
      break
    }
  }
  return fors
}

# ---------------------------------------------------------------- the smallest parts

fn atom(p) {
  a = p.t
  k = a.k
  if k == "name" {
    advance(p)
    return {k: "name", a: a, z: a, id: a.v}
  }
  if k == "num" {
    advance(p)
    return number_node(a)
  }
  if k == "str" or k == "bytes" or k == "fstart" {
    return texts(p)
  }
  if k == "(" {
    return in_round(p)
  }
  if k == "[" {
    advance(p)
    look_at_star(p, "]")
    items = []
    if p.t.k != "]" {
      e = star_named_expression(p)
      if p.t.k == "for" or p.t.k == "async" {
        fors = comprehension(p)
        if e.k == "star" and p.failed == 0 {
          return found(p, e.a, e.z, "iterable unpacking cannot be used in comprehension")
        }
        need(p, "]")
        return {k: "listcomp", a: a, z: last(p), e: e, fors: fors}
      }
      items = more_items(p, e, "]")
    }
    need(p, "]")
    return {k: "list", a: a, z: last(p), items: items}
  }
  if k == "\{" {
    return in_curly(p)
  }
  if k == "None" or k == "True" or k == "False" or k == "..." {
    advance(p)
    return {k: "const", a: a, z: a, v: k}
  }
  return miss(p)
}

# A * after a bracket: Python looks whether this is a comprehension.
fn look_at_star(p, close) {
  if p.again and p.t.k == "*" and p.failed == 0 {
    at = p.at
    t = p.t
    advance(p)
    e = attempt(p, expression)
    if e != nil and p.failed == 0 {
      z = last(p)
      if p.t.k == "for" or p.t.k == "async" {
        if attempt(p, comprehension) != nil and p.failed == 0 {
          found(p, t, z, "iterable unpacking cannot be used in comprehension")
        }
      } else if close == ")" and p.t.k == ")" {
        found(p, t, z, "cannot use starred expression here")
      }
    } else if p.failed == 0 {
      found_there(p, "Invalid star expression")
    }
    if p.failed == 0 {
      go(p, at)
    }
  }
}

# The items of a list, tuple or set after the first one.
fn more_items(p, first, close) {
  items = [first]
  while p.t.k == "," {
    comma = p.t
    advance(p)
    if p.t.k == close {
      break
    }
    if p.again and p.t.k == "for" and close != ")" {
      if attempt(p, comprehension) != nil and p.failed == 0 {
        found(p, first.a, comma, "did you forget parentheses around the comprehension target?")
      }
    }
    push(items, star_named_expression(p))
    if p.failed > 0 {
      break
    }
  }
  if p.again and p.failed == 0 and p.t.k == "for" and close != ")" and len(items) > 1 {
    e = items[len(items)]
    if attempt(p, comprehension) != nil and p.failed == 0 {
      found(p, first.a, e.z, "did you forget parentheses around the comprehension target?")
    }
  }
  return items
}

fn in_round(p) {
  a = p.t
  advance(p)
  if p.t.k == ")" {
    advance(p)
    return {k: "tuple", a: a, z: last(p), items: []}
  }
  look_at_star(p, ")")
  if p.t.k == "yield" {
    e = yield_expression(p)
    need(p, ")")
    return e
  }
  if p.again and p.t.k == "**" {
    t = p.t
    advance(p)
    e = attempt(p, expression)
    if p.failed == 0 and e != nil and p.t.k == ")" {
      return found(p, t, t, "cannot use double starred expression here")
    }
    return miss(p)
  }
  e = star_named_expression(p)
  if p.t.k == "for" or p.t.k == "async" {
    fors = comprehension(p)
    if e.k == "star" and p.failed == 0 {
      return found(p, e.a, e.z, "iterable unpacking cannot be used in comprehension")
    }
    need(p, ")")
    return {k: "genexp", a: a, z: last(p), e: e, fors: fors}
  }
  if p.t.k == "," {
    items = more_items(p, e, ")")
    need(p, ")")
    return {k: "tuple", a: a, z: last(p), items: items}
  }
  if e.k == "star" {
    if p.again and p.t.k == ")" {
      return found(p, e.a, e.z, "cannot use starred expression here")
    }
    return miss(p)
  }
  need(p, ")")
  return e
}

fn in_curly(p) {
  a = p.t
  advance(p)
  ks = []
  vs = []
  if p.t.k == "}" {
    advance(p)
    return {k: "dict", a: a, z: last(p), ks: ks, vs: vs}
  }
  look_at_star(p, "}")
  if p.t.k != "**" {
    is_named = p.t.k == "name" and next_kind(p) == ":="
    e = star_named_expression(p)
    if p.t.k != ":" {
      if p.t.k == "for" or p.t.k == "async" {
        fors = comprehension(p)
        if e.k == "star" and p.failed == 0 {
          return found(p, e.a, e.z, "iterable unpacking cannot be used in comprehension")
        }
        need(p, "}")
        return {k: "setcomp", a: a, z: last(p), e: e, fors: fors}
      }
      items = more_items(p, e, "}")
      need(p, "}")
      return {k: "set", a: a, z: last(p), items: items}
    }
    if e.k == "star" or is_named {
      return miss(p)
    }
    v = dict_value(p)
    if p.t.k == "for" or p.t.k == "async" {
      fors = comprehension(p)
      need(p, "}")
      return {k: "dictcomp", a: a, z: last(p), key: e, value: v, fors: fors}
    }
    push(ks, e)
    push(vs, v)
    if p.t.k != "," {
      need(p, "}")
      return {k: "dict", a: a, z: last(p), ks: ks, vs: vs}
    }
    advance(p)
  }
  while p.t.k != "}" {
    at = p.at
    if p.t.k == "**" {
      t = p.t
      advance(p)
      push(ks, nil)
      push(vs, bits_or(p))
      if p.again and len(ks) == 1 and p.t.k in ["for", "async"] and p.failed == 0 {
        if attempt(p, comprehension) != nil and p.t.k == "}" {
          return found(p, t, t, "dict unpacking cannot be used in dict comprehension")
        }
        miss(p)
      }
    } else {
      push(ks, expression(p))
      push(vs, dict_value(p))
    }
    if p.failed > 0 {
      if p.failed == 1 and len(ks) > 1 {
        return bad_pair(p, at)
      }
      break
    }
    if not accept(p, ",") {
      break
    }
  }
  need(p, "}")
  return {k: "dict", a: a, z: last(p), ks: ks, vs: vs}
}

# A pair of a dictionary that is not the first one does not fit: Python
# looks at once for what is missing, and not only when it reads again.
fn bad_pair(p, at) {
  was_again = p.again
  was_second = p.second
  p.again = false
  p.second = true
  p.failed = 0
  go(p, at)
  e = nil
  if p.t.k != "**" {
    e = attempt(p, expression)
  }
  if e != nil {
    if p.t.k != ":" {
      t = {line: e.a.line, col: e.z.end_col - 1, end_line: e.z.end_line, end_col: e.z.end_col}
      found(p, t, t, "':' expected after dictionary key")
    } else {
      look_at_value(p)
    }
  }
  p.again = was_again
  p.second = was_second
  return miss(p)
}

fn dict_value(p) {
  if p.t.k == ":" {
    look_at_value(p)
  }
  need(p, ":")
  return expression(p)
}

# What is wrong with what comes after the : in a dictionary, if anything is.
fn look_at_value(p) {
  sign = p.t
  k = next_kind(p)
  if k == "}" or k == "," {
    found(p, sign, sign, "expression expected after dictionary key and ':'")
  } else if k == "*" {
    at = p.at
    advance(p)
    t = p.t
    advance(p)
    if attempt(p, bits_or) != nil and p.failed == 0 {
      found_from(p, t, "cannot use a starred expression in a dictionary value")
    }
    if p.failed == 0 {
      go(p, at)
    }
  }
}

fn yield_expression(p) {
  a = p.t
  advance(p)
  if accept(p, "from") {
    e = expression(p)
    return {k: "yieldfrom", a: a, z: last(p), e: e}
  }
  e = nil
  if starts_expression(p.t) or p.t.k == "*" {
    e = star_expressions(p)
  }
  return {k: "yield", a: a, z: last(p), e: e}
}

# ---------------------------------------------------------------- numbers and texts

fn number_node(t) {
  text = t.v
  if contains(text, "_") {
    text = join(split(text, "_"), "")
  }
  second = ""
  if len(text) > 1 and text[1] == "0" {
    second = lower(text[2])
  }
  if second == "x" or second == "o" or second == "b" {
    base = {x: 16, o: 8, b: 2}[second]
    v = 0
    for ch in text[3..len(text)] {
      v = v * base + source.digit_of(code_point(ch))
    }
    return {k: "int", a: t, z: t, v: v}
  }
  last_sign = text[len(text)]
  if last_sign == "j" or last_sign == "J" {
    return {k: "imag", a: t, z: t, bits: bits_in(text[1..len(text) - 1])}
  }
  for ch in text {
    if ch == "." or ch == "e" or ch == "E" {
      return {k: "float", a: t, z: t, bits: bits_in(text)}
    }
  }
  return {k: "int", a: t, z: t, v: num(text)}
}

# The 64 bits of the number that is closest to this one.
fn bits_in(text) {
  digits = []
  places = 0
  after_point = false
  power = 0
  i = 1
  n = len(text)
  while i <= n {
    ch = text[i]
    if ch == "." {
      after_point = true
    } else if ch == "e" or ch == "E" {
      sign = 1
      i += 1
      if text[i] == "-" {
        sign = -1
        i += 1
      } else if text[i] == "+" {
        i += 1
      }
      power = sign * num(text[i..n])
      break
    } else {
      push(digits, ch)
      if after_point {
        places += 1
      }
    }
    i += 1
  }
  v = 0
  if len(digits) > 0 {
    v = num(join(digits, ""))
  }
  power -= places
  if v == 0 {
    return 0
  }
  if power + len(digits) > 310 {
    return 9218868437227405312
  }
  if power + len(digits) < -330 {
    return 0
  }
  if power >= 0 {
    return floats.bits_of(v * 10 ^ power, 1)
  }
  return floats.bits_of(v, 10 ^ (0 - power))
}

# One or more texts, one after the other: they are one.
fn texts(p) {
  a = p.t
  kind = nil
  parts = []
  is_f = false
  is_mixed = false
  while p.t.k == "str" or p.t.k == "bytes" or p.t.k == "fstart" {
    t = p.t
    this_kind = "str"
    if t.k == "bytes" {
      this_kind = "bytes"
    }
    if kind != nil and kind != this_kind {
      is_mixed = true
    }
    kind = this_kind
    if t.k != "fstart" {
      push(parts, {k: kind, a: t, z: t, v: decoded(p, t, kind == "bytes")})
      advance(p)
    } else {
      is_f = true
      advance(p)
      raws = []
      while p.t.k != "fend" and p.failed == 0 {
        if p.t.k == "ftext" {
          x = {k: "str", a: p.t, z: p.t, v: ""}
          push(parts, x)
          push(raws, x)
          advance(p)
        } else if p.t.k == "\{" {
          field(p, parts)
        } else {
          miss(p)
        }
      }
      if p.failed > 0 {
        return miss(p)
      }
      # Python looks at them when it has seen the end.
      for x in raws {
        x.v = decoded(p, x.a, false, p.toks[p.most])
      }
      advance(p)
    }
  }
  if is_mixed {
    # Python has seen the token after them.
    return found(p, p.t, p.t, "cannot mix bytes and nonbytes literals")
  }
  if is_f {
    return {k: "fstr", a: a, z: last(p), parts: joined(parts)}
  }
  if len(parts) == 1 {
    return {k: kind, a: a, z: last(p), v: parts[1].v}
  }
  all = []
  for x in parts {
    push(all, x.v)
  }
  return {k: kind, a: a, z: last(p), v: join(all, "")}
}

# Texts next to each other in an f-string are one, and empty ones nothing.
fn joined(parts) {
  out = []
  for x in parts {
    n = len(out)
    if x.k == "str" and x.v == "" {
      continue
    }
    if x.k == "str" and n > 0 and out[n].k == "str" {
      out[n] = {k: "str", a: out[n].a, z: x.z, v: out[n].v + x.v}
    } else {
      push(out, x)
    }
  }
  return out
}

# A part of an f-string in \{ }.
fn field(p, parts) {
  a = p.t
  advance(p)
  if p.again and p.t.k in ["=", "!", ":", "}"] {
    return found(p, p.t, p.t, "f-string: valid expression required before '" + p.t.k + "'")
  }
  if p.again and not (starts_expression(p.t) or p.t.k == "*" or p.t.k == "yield") {
    return found(p, p.t, p.t, "f-string: expecting a valid expression after '\{'")
  }
  first = last(p)
  t = p.t
  e = nil
  if p.again {
    e = attempt(p, right_side)
    if e == nil and p.failed == 0 {
      found(p, t, t, "f-string: expecting a valid expression after '\{'")
    }
  } else {
    e = right_side(p)
  }
  if p.failed > 0 {
    return nil
  }
  debug = nil
  if p.t.k == "=" {
    advance(p)
    debug = between(p.s, first, p.t)
  }
  conv = nil
  word = nil
  if p.t.k == "!" {
    sign = p.t
    advance(p)
    if p.t.k != "name" {
      if p.again {
        if p.t.k == ":" or p.t.k == "}" {
          return found(p, p.t, p.t, "f-string: missing conversion character")
        }
        return found(p, p.t, p.t, "f-string: invalid conversion character")
      }
      return miss(p)
    }
    conv = p.t.v
    if sign.end_col != p.t.col or sign.line != p.t.line {
      return found(p, sign, p.t, "f-string: conversion type must come right after the exclamation mark")
    }
    word = p.t
    advance(p)
  }
  spec = nil
  if p.t.k == ":" {
    t = p.t
    advance(p)
    inner = []
    while p.t.k == "ftext" or p.t.k == "\{" {
      if p.t.k == "ftext" {
        push(inner, {k: "str", a: p.t, z: p.t, v: decoded(p, p.t, false)})
        advance(p)
      } else {
        field(p, inner)
      }
    }
    spec = {k: "fstr", a: t, z: last(p), parts: joined(inner)}
  }
  if p.t.k != "}" {
    if p.again and p.failed == 0 {
      if spec != nil {
        return found(p, p.t, p.t, "f-string: expecting '}', or format specs")
      }
      if conv != nil {
        return found(p, p.t, p.t, "f-string: expecting ':' or '}'")
      }
      if debug != nil {
        return found(p, p.t, p.t, "f-string: expecting '!', or ':', or '}'")
      }
      return found(p, p.t, p.t, "f-string: expecting '=', or '!', or ':', or '}'")
    }
    return miss(p)
  }
  if conv != nil and not (conv in ["s", "r", "a"]) {
    return found(p, word, word, "f-string: invalid conversion character '" + conv + "': expected 's', 'r', or 'a'")
  }
  advance(p)
  if debug != nil {
    push(parts, {k: "str", a: a, z: a, v: debug})
    if conv == nil and spec == nil {
      conv = "r"
    }
  }
  push(parts, {k: "fval", a: a, z: last(p), e: e, conv: conv, spec: spec})
}

# The text of the program between two tokens.
fn between(s, a, z) {
  if a.end_line == z.line {
    return s.lines[z.line][a.end_col + 1..z.col]
  }
  line = s.lines[a.end_line]
  out = [line[a.end_col + 1..len(line)]]
  i = a.end_line + 1
  while i < z.line {
    push(out, s.lines[i])
    i += 1
  }
  push(out, s.lines[z.line][1..z.col])
  return join(out, "\n")
}

let ESCAPES = {
  "n": "\n", "t": "\t", "r": "\r", "\\": "\\", "'": "'", "\"": "\"", a: "\u{7}", b: "\u{8}",
  f: "\u{c}", v: "\u{b}"
}

# Python's texts may have halves of letters in them (\ud800), which texts of
# Osumium cannot have. Such a one is two characters: this one and then the
# number, counted from 0xF0000. The sign itself is there twice.
let HALF = from_code_point(0x10FFFE)

fn any_letter(n) {
  if n >= 0xD800 and n <= 0xDFFF {
    return HALF + from_code_point(0xF0000 + n - 0xD800)
  }
  if n == 0x10FFFE {
    return HALF + HALF
  }
  return from_code_point(n)
}

# The code points of a text of the program.
fn code_points(text) {
  out = []
  is_half = false
  for ch in text {
    c = code_point(ch)
    if is_half {
      is_half = false
      if c != 0x10FFFE {
        c = c - 0xF0000 + 0xD800
      }
    } else if c == 0x10FFFE {
      is_half = true
      continue
    }
    push(out, c)
  }
  return out
}

# The characters that a text in the program stands for.
fn decoded(p, t, is_bytes, place = nil) {
  text = t.v
  if place == nil {
    place = t
  }
  if contains(text, HALF) {
    text = replace(text, HALF, HALF + HALF)
  }
  if is_bytes {
    for ch in text {
      if code_point(ch) > 127 {
        found(p, t, t, "bytes can only contain ASCII literal characters")
        return ""
      }
    }
  }
  if t.more.raw or not contains(text, "\\") {
    return text
  }
  out = []
  n = len(text)
  i = 1
  start = 1
  while i <= n {
    if text[i] != "\\" {
      i += 1
      continue
    }
    if i > start {
      push(out, text[start..i - 1])
    }
    first = i
    i += 1
    ch = ""
    if i <= n {
      ch = text[i]
    }
    i += 1
    if has(ESCAPES, ch) {
      push(out, ESCAPES[ch])
    } else if ch == "\n" {
      # The line goes on in the next one.
      ch = ""
    } else if ch >= "0" and ch <= "7" and ch != "" {
      v = num(ch)
      k = 1
      while k < 3 and i <= n and text[i] in ["0", "1", "2", "3", "4", "5", "6", "7"] {
        v = v * 8 + num(text[i])
        i += 1
        k += 1
      }
      if v > 255 {
        note_escape(p, t, "invalid octal escape sequence '\\" + text[first + 1..i - 1] + "'")
        if is_bytes {
          v = v mod 256
        }
      }
      push(out, from_code_point(v))
    } else if ch == "x" or (ch == "u" or ch == "U") and not is_bytes {
      size = {x: 2, u: 4, U: 8}[ch]
      v = 0
      k = 0
      while k < size and i <= n and source.digit_of(code_point(text[i])) < 16 {
        v = v * 16 + source.digit_of(code_point(text[i]))
        i += 1
        k += 1
      }
      if k < size {
        if is_bytes {
          found(p, place, place, "(value error) invalid \\x escape at position " + (first - 1))
          return ""
        }
        kinds = {x: "\\xXX", u: "\\uXXXX", U: "\\UXXXXXXXX"}
        cannot_decode(p, place, text, first, i, "truncated " + kinds[ch] + " escape")
        return ""
      }
      if v > 0x10FFFF {
        cannot_decode(p, place, text, first, i, "illegal Unicode character")
        return ""
      }
      push(out, any_letter(v))
    } else if ch == "N" and not is_bytes {
      j = i
      while j <= n and text[j] != "}" {
        j += 1
      }
      if i > n or text[i] != "\{" or j > n or j < i + 2 {
        if i <= n and text[i] == "\{" {
          i += 1
          if j > n {
            i = n + 1
          }
        }
        cannot_decode(p, place, text, first, i, "malformed \\N character escape")
        return ""
      }
      found(p, t, t, "Osumium does not know characters by their names yet: use \\u and their number")
      return ""
    } else {
      if ch != "" {
        note_escape(p, t, "invalid escape sequence '\\" + ch + "'")
      }
      push(out, "\\" + ch)
    }
    start = i
  }
  if start <= n {
    push(out, text[start..n])
  }
  return join(out, "")
}

fn cannot_decode(p, t, text, first, end, what) {
  # For Python a letter that is not in ASCII is \U and its number.
  more = 0
  if first > 1 {
    for ch in text[1..first - 1] {
      if code_point(ch) > 127 {
        more += 9
      }
    }
  }
  found(p, t, t, "(unicode error) 'unicodeescape' codec can't decode bytes in position "
    + (first - 1 + more) + "-" + (end - 2 + more) + ": " + what)
}

# A \ that means nothing: Python tells it once, and goes on.
fn note_escape(p, t, text) {
  source.note(p.s, p.at, t.line, text)
}

# ---------------------------------------------------------------- match

# Whether the word match starts a match statement here: its line ends with a
# colon, and the block after it with the word case.
fn is_match(p) {
  i = p.at + 1
  k = p.toks[i].k
  if k in ["=", ".", ",", ")", ":", "newline", ";"] {
    return false
  }
  while not (p.toks[i].k in ["newline", "end", "bad", "stop"]) {
    i += 1
  }
  if p.toks[i].k != "newline" or p.toks[i - 1].k != ":" {
    return false
  }
  return p.toks[i + 1].k != "indent" or p.toks[i + 2].k == "name" and p.toks[i + 2].v == "case"
}

# When a statement that starts with match is read again: whether only the
# colon is missing. Something can also be wrong in what comes after match.
fn match_again(p) {
  at = p.at
  advance(p)
  if starts_expression(p.t) {
    e = attempt(p, subject)
    if p.failed == 0 and e != nil and p.t.k == "newline" {
      found_there(p, "expected ':'")
    }
  }
  if p.failed == 0 {
    go(p, at)
  }
}

# What stands after the word match.
fn subject(p) {
  a = p.t
  e = star_named_expression(p)
  if p.t.k != "," {
    return e
  }
  items = [e]
  while accept(p, ",") {
    if not starts_expression(p.t) and p.t.k != "*" {
      break
    }
    push(items, star_named_expression(p))
  }
  return {k: "tuple", a: a, z: last(p), items: items}
}

fn match_statement(p) {
  a = p.t
  advance(p)
  e = subject(p)
  colon(p)
  if not need(p, "newline") {
    return miss(p)
  }
  if p.t.k != "indent" {
    if p.again {
      found_kind(p, "IndentationError", p.t, p.t, "expected an indented block after 'match' statement on line " + a.line)
    }
    return miss(p)
  }
  advance(p)
  cases = []
  while p.t.k == "name" and p.t.v == "case" {
    t = p.t
    advance(p)
    pattern = patterns(p)
    guard = nil
    if accept(p, "if") {
      guard = named_expression(p)
    }
    colon(p)
    body = block(p, "'case' statement", t)
    push(cases, {p: pattern, guard: guard, body: body})
  }
  need(p, "dedent")
  return {k: "match", a: a, z: last(p), e: e, cases: cases}
}

fn patterns(p) {
  a = p.t
  x = star_pattern(p)
  if p.t.k != "," {
    if x.k == "star" {
      return miss(p)
    }
    return x
  }
  items = [x]
  while accept(p, ",") {
    if p.t.k == ":" or p.t.k == "if" {
      break
    }
    push(items, star_pattern(p))
  }
  return {k: "list", a: a, z: last(p), items: items}
}

fn star_pattern(p) {
  a = p.t
  if accept(p, "*") {
    name = p.t.v
    need(p, "name")
    if name == "_" {
      name = nil
    }
    return {k: "star", a: a, z: last(p), name: name}
  }
  return pattern_as(p)
}

fn pattern_as(p) {
  a = p.t
  x = closed_pattern(p)
  if p.t.k == "|" {
    items = [x]
    while accept(p, "|") {
      push(items, closed_pattern(p))
    }
    x = {k: "or", a: a, z: last(p), items: items}
  }
  if accept(p, "as") {
    t = p.t
    if p.again and p.t.k == "name" and p.t.v == "_" {
      return found(p, t, t, "cannot use '_' as a target")
    }
    if p.again and (p.t.k != "name" or next_kind(p) in [".", "(", "="]) {
      e = attempt(p, expression)
      if p.failed == 0 and e != nil {
        return found(p, e.a, e.z, "invalid pattern target")
      }
    }
    need(p, "name")
    if t.v == "_" {
      return miss(p)
    }
    x = {k: "any", a: a, z: t, name: t.v, p: x}
  }
  return x
}

fn closed_pattern(p) {
  a = p.t
  k = a.k
  if k == "num" or k == "-" or k == "+" {
    e = number_pattern(p)
    return {k: "value", a: a, z: last(p), e: e}
  }
  if k == "str" or k == "bytes" or k == "fstart" {
    e = texts(p)
    if e.k == "fstr" {
      return found(p, e.a, e.z, "patterns may only match literals and attribute lookups")
    }
    return {k: "value", a: a, z: last(p), e: e}
  }
  if k == "None" or k == "True" or k == "False" {
    advance(p)
    return {k: "const", a: a, z: a, v: k}
  }
  if k == "name" {
    after = next_kind(p)
    if after != "." and after != "(" {
      if after == "=" {
        return miss(p)
      }
      advance(p)
      name = a.v
      if name == "_" {
        name = nil
      }
      return {k: "any", a: a, z: a, name: name, p: nil}
    }
    advance(p)
    e = {k: "name", a: a, z: a, id: a.v}
    while accept(p, ".") {
      name = p.t
      need(p, "name")
      e = {k: "attr", a: a, z: name, e: e, name: name.v}
    }
    if p.t.k != "(" {
      return {k: "value", a: a, z: last(p), e: e}
    }
    return class_pattern(p, a, e)
  }
  if k == "(" or k == "[" {
    close = ")"
    if k == "[" {
      close = "]"
    }
    advance(p)
    items = []
    comma = k == "["
    while p.t.k != close and p.failed == 0 {
      push(items, star_pattern(p))
      if not accept(p, ",") {
        break
      }
      comma = true
    }
    need(p, close)
    if not comma and len(items) == 1 and p.failed == 0 {
      if items[1].k == "star" {
        return miss(p)
      }
      return items[1]
    }
    return {k: "list", a: a, z: last(p), items: items}
  }
  if k == "\{" {
    advance(p)
    ks = []
    ps = []
    rest = nil
    while p.t.k != "}" and p.failed == 0 {
      if p.t.k == "**" {
        t = p.t
        advance(p)
        rest = p.t.v
        need(p, "name")
        accept(p, ",")
        if p.t.k != "}" and p.again {
          return found(p, p.toks[p.at - 2], p.toks[p.at - 2], "double star pattern must be the last (right-most) subpattern in the mapping pattern")
        }
        break
      }
      t = p.t
      if t.k == "name" {
        x = closed_pattern(p)
        if p.failed > 0 or x.k != "value" {
          return miss(p)
        }
        push(ks, x.e)
      } else if t.k == "num" or t.k == "-" or t.k == "+" {
        push(ks, number_pattern(p))
      } else if t.k in ["None", "True", "False"] {
        advance(p)
        push(ks, {k: "const", a: t, z: t, v: t.k})
      } else if t.k == "str" or t.k == "bytes" {
        push(ks, texts(p))
      } else {
        return miss(p)
      }
      need(p, ":")
      push(ps, pattern_as(p))
      if not accept(p, ",") {
        break
      }
    }
    need(p, "}")
    return {k: "dict", a: a, z: last(p), ks: ks, ps: ps, rest: rest}
  }
  return miss(p)
}

# A number with a sign, or a complex one: 1 + 2j.
fn number_pattern(p) {
  a = p.t
  sign = nil
  if a.k == "-" or a.k == "+" {
    sign = a.k
    advance(p)
  }
  t = p.t
  if not need(p, "num") {
    return miss(p)
  }
  e = number_node(t)
  if sign != nil {
    e = {k: "un", a: a, z: t, op: sign, e: e}
  }
  if p.t.k == "+" or p.t.k == "-" {
    k = p.t.k
    advance(p)
    t = p.t
    if not need(p, "num") {
      return miss(p)
    }
    e = {k: "bin", a: a, z: t, op: k, l: e, r: number_node(t)}
  }
  return e
}

fn class_pattern(p, a, e) {
  advance(p)
  ps = []
  names = []
  nps = []
  while p.t.k != ")" and p.failed == 0 {
    if p.t.k == "name" and next_kind(p) == "=" {
      push(names, p.t.v)
      advance(p)
      advance(p)
      push(nps, pattern_as(p))
    } else {
      t = p.t
      x = pattern_as(p)
      if len(names) > 0 and p.failed == 0 {
        if p.again {
          return found(p, x.a, x.z, "positional patterns follow keyword patterns")
        }
        return miss(p)
      }
      push(ps, x)
    }
    if not accept(p, ",") {
      break
    }
  }
  need(p, ")")
  return {k: "class", a: a, z: last(p), f: e, ps: ps, names: names, nps: nps}
}
