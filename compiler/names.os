# Names: which variable each name in a program means.
#
# A function has variables of its own: its parameters, the names it gives a
# value to, and the functions defined in it. So does a file. A name means the
# nearest of these that has a value when the program gets there: first the
# function's own, then those of the functions around it, then the file's,
# and last the built-in functions.
#
# This finds, before any code is made, every variable that each name may
# mean. gen.os makes the code that picks one of them, and looks while the
# program runs only where that cannot be known before.
#
# A block after a call, button("Add") { … }, is a function without parameters,
# but its names are those of the place where it is written, as in the block of
# an if: a name that is also used around the block belongs there (`lent`).
#
# The functions made in a round of a loop keep the variables that the round gives
# a value to, as they are when it ends: see `keep_rounds`.

# What the object that a method belongs to is called, its first parameter: no
# name in a program looks like this.
let SELF = "(self)"

# The variables of one function, or of a file.
#   names     its own, by name
#   captured  those of the functions around it that this one, or a function
#             inside it, uses
#   refs      whether it, or a function inside it, uses a function defined
#             outside it
#   midway    the names that may get a new value in the middle of an
#             expression, in a case of match; `inside`: this is one
#   entry     (gen.os) the variables that surely have a value whenever a
#             function defined here runs
#   lent      for a block after a call: the names that it gives a value to, but
#             that belong to the scope around it
#   loops     those around the statement that is being looked at
#   made_in   for a function: the loops around the place where the program makes
#             it, up to the function around it
#   keeps     the variables that it has from a round of a loop, by their ids
#   stmts     all of its statements, and how often each name is in them once
#             somebody has asked (`counts`)
#   parts     for a file: the same of its first inputs (see `so_far`)
fn new_scope(c, parent, m, file) {
  c.count += 1
  return {
    id: c.count, parent: parent, m: m, file: file, names: {}, captured: {},
    refs: false, entry: nil, entry_at: 0, inside: false, midway: {},
    lent: {}, loops: [], made_in: [], keeps: {}, stmts: [], counts: nil,
    parts: {}
  }
}

# A variable of this scope:
#   declared  by let, var, for, fn, import or as a parameter; a variable that
#             is only assigned (x = 1) may turn out to be one further out
#   lets      given a value by let; `others`: in some other way
#   changed   a function inside may give it a value
#   defs      the functions defined with this name; `imports`: the imports
#   certain   the file always gives it a value before its end (in the interactive
#             mode an error may end an input before that)
#   given     the statement that does so has been read
#   boxed     functions inside use it, so it lives in a box they share
#   shared    a file's variable that its functions or other files use
#   value     what it always is, when it is a constant written out: let N = 5
#   fixed     always the same function, or always the same module
#   flagged   it may be a constant (let) or not: that is noted as it runs
#   dropped   never used, as the name always means a variable further out
#   checked   the program looks whether it has a value
#   of        the class whose method this is the object of
#   kept      functions keep it from a round of a loop
fn own(c, scope, name) {
  if has(scope.names, name) {
    return scope.names[name]
  }
  c.count += 1
  v = {
    id: str(c.count), name: name, scope: scope.id, param: false, ready: false,
    declared: false, lets: false, others: false, changed: false, defs: [],
    imports: [], certain: false, given: false, boxed: false, shared: false, value: nil,
    fixed: false, flagged: false, dropped: false, checked: false, place: nil,
    flag: nil, of: nil, kept: false
  }
  scope.names[name] = v
  push(c.vars, v)
  scope.m.bound[name] = true
  return v
}

# The function that x.name means when x has no field of that name: the name,
# or what the file's reader found (`means`), as in x.挨拶する for 挨拶.
fn function_meant(e) {
  return get(e, "means", e.name)
}

# Finds the variables of a file and of all the functions in it.
fn resolve(c, m) {
  m.scope = new_scope(c, nil, m, true)
  m.scope.stmts = m.stmts
  c.part = nil
  collect(c, m.scope, m.stmts, true)
  c.part = nil
  uses(c, m.scope, m.stmts)
}

# In the interactive mode a program gets longer with each input, and the
# statements of the file have the number of theirs: `part`. What the names in
# an input mean for the functions made there must not change with the next
# one. So where that depends on the rest of the file, only what was there then
# counts.
fn so_far(scope, part) {
  if part == nil or not scope.file {
    return scope
  }
  key = str(part)
  if not has(scope.parts, key) {
    scope.parts[key] = {stmts: filter(scope.stmts, s => s.part <= part), counts: nil}
  }
  return scope.parts[key]
}

# ---------------------------------------------------------------- the variables of a scope

# The names these statements give a value to. `top` is whether they are the
# function's (or the file's) own statements, not inside an if or a loop: a
# function defined there can be called before its definition.
fn collect(c, scope, stmts, top) {
  for s in stmts {
    k = s.k
    v = nil
    if has(s, "part") {
      c.part = s.part
    }
    if has(s, "matches") {
      collect_cases(c, scope, s.matches)
    }
    if (k == "let" and has(scope.lent, s.name)) or
        (k == "assign" and s.target.k == "name" and has(scope.lent, s.target.name)) {
      # This variable belongs to the scope around the block.
      v = nil
    } else if k == "let" {
      v = own(c, scope, s.name)
      v.declared = true
      if s.constant {
        v.value = nil
        if not v.lets {
          v.value = literal(s.value)
        }
        v.lets = true
      } else {
        v.others = true
      }
    } else if k == "assign" {
      if s.target.k == "name" {
        if s.op == nil {
          v = own(c, scope, s.target.name)
          v.others = true
        }
        if scope.inside {
          scope.midway[s.target.name] = true
        }
      }
    } else if k == "fn" or k == "class" {
      v = own(c, scope, s.name)
      v.declared = true
      push(v.defs, s)
      s.hoisted = top
    } else if k == "import" {
      v = own(c, scope, s.alias)
      v.declared = true
      push(v.imports, s)
      push(scope.m.imports, s)
      scope.m.aliases[s.alias] = true
    } else if k in LOOPS {
      if k == "for" {
        loop_name(c, scope, s.a)
        if s.b != nil {
          loop_name(c, scope, s.b)
        }
      }
      collect(c, scope, s.body, false)
    } else if k == "if" {
      collect(c, scope, s.then, false)
      if s.els != nil {
        collect(c, scope, s.els, false)
      }
    } else if k == "expr" and get(s.e, "block", false) {
      collect_block(c, scope, block_of(s.e))
    } else if k == "try" {
      c.catches = true
      collect(c, scope, s.body, false)
      if s.handler != nil {
        if s.name != nil {
          loop_name(c, scope, s.name)
        }
        collect(c, scope, s.handler, false)
      }
      if get(s, "finally") != nil {
        collect(c, scope, s.finally, false)
      }
    }
    if top and v != nil and c.part == nil {
      v.certain = true
      if k == "let" or k == "assign" {
        s.fills = v
      } else {
        v.given = true
      }
    }
  }
}

# The cases of match, and what an if does that is a value, are statements in the
# middle of an expression.
fn collect_cases(c, scope, matches) {
  around = scope.inside
  scope.inside = true
  for e in matches {
    for arm in e.arms {
      collect(c, scope, arm.body, false)
    }
  }
  scope.inside = around
}

# ---------------------------------------------------------------- blocks after calls

let LOOPS = ["for", "while", "repeat"]

# The function without parameters that the block after a call is.
fn block_of(e) {
  return e.args[len(e.args) - len(e.names)]
}

# The names that a block after a call gives a value to: those that the function
# around it uses in other places too belong to that function.
fn collect_block(c, scope, d) {
  d.lent = {}
  if not d.shares {
    return nil
  }
  found = {}
  given_in(d.body, found)
  if len(found) == 0 {
    return nil
  }
  inside = {}
  count_names(d.body, inside)
  for name, constant in found {
    if has(scope.lent, name) {
      d.lent[name] = true
    } else if has(scope.names, name) or inside[name] < times(so_far(scope, c.part), name) {
      d.lent[name] = true
      v = own(c, scope, name)
      v.others = true
      if constant != "" {
        v.declared = true
        v.lets = v.lets or constant == "let"
      }
    }
  }
}

# The names that statements give a value to, with "let", "var" or "" for how:
# also those in blocks after calls, but not those of loops, which only the loop
# needs.
fn given_in(stmts, found) {
  for s in stmts {
    k = s.k
    for e in get(s, "matches", []) {
      for arm in e.arms {
        given_in(arm.body, found)
      }
    }
    if k == "let" {
      if s.constant {
        found[s.name] = "let"
      } else if get(found, s.name, "") == "" {
        found[s.name] = "var"
      }
    } else if k == "assign" {
      if s.target.k == "name" and s.op == nil and not has(found, s.target.name) {
        found[s.target.name] = ""
      }
    } else if k == "if" {
      given_in(s.then, found)
      if s.els != nil {
        given_in(s.els, found)
      }
    } else if k in LOOPS {
      given_in(s.body, found)
    } else if k == "expr" and get(s.e, "block", false) {
      if block_of(s.e).shares {
        given_in(block_of(s.e).body, found)
      }
    } else if k == "try" {
      given_in(s.body, found)
      if s.handler != nil {
        given_in(s.handler, found)
      }
      if get(s, "finally") != nil {
        given_in(s.finally, found)
      }
    }
  }
}

# How often a name is in the statements of a function or of a loop.
fn times(x, name) {
  if x.counts == nil {
    x.counts = {}
    count_names(x.stmts, x.counts)
  }
  return get(x.counts, name, 0)
}

# How often each name is written in a part of a program, also in the functions
# that are in it.
fn count_names(x, seen) {
  kind = type(x)
  if kind == "list" {
    for y in x {
      count_names(y, seen)
    }
  } else if kind == "map" {
    for key, y in x {
      if type(y) != "string" {
        if not (key in NOTED) {
          count_names(y, seen)
        }
      } else if key in ["name", "a", "b", "alias"] {
        seen[y] = get(seen, y, 0) + 1
      }
    }
  }
}

# What this file notes in a program, which is no part of it.
let NOTED = ["scope", "lent", "rounds"]

# The variable that `name = …` gives a value to in this scope when nothing with
# that name has one yet: its own, or that of the scope around a block. nil when
# there is none.
fn given(scope, name) {
  while has(scope.lent, name) {
    scope = scope.parent
  }
  return get(scope.names, name)
}

# The number, text, true, false or nil that an expression is, or nil when it
# is anything else.
fn literal(e) {
  if e.k == "neg" and e.a.k == "int" {
    return {k: "int", line: e.line, v: -e.a.v}
  }
  if e.k == "neg" and e.a.k == "num" {
    return {k: "num", line: e.line, n: -e.a.n, d: e.a.d}
  }
  if e.k == "neg" and e.a.k == "amount" {
    return {k: "amount", line: e.line, number: literal({k: "neg", line: e.line, a: e.a.number}), unit: e.a.unit}
  }
  if e.k in ["int", "num", "amount", "date", "text", "bool", "nil"] {
    return e
  }
  return nil
}

fn loop_name(c, scope, name) {
  v = own(c, scope, name)
  v.declared = true
  v.others = true
}

# ---------------------------------------------------------------- where names are used

# The scope of a function, found inside `parent`.
fn function_scope(c, parent, def) {
  scope = new_scope(c, parent, parent.m, false)
  scope.lent = get(def, "lent", {})
  if not get(def, "hoisted", false) {
    scope.made_in = parent.loops
  }
  scope.stmts = def.body
  def.scope = scope
  params = []
  for name in def.params {
    v = own(c, scope, name)
    v.param = true
    v.declared = true
    v.others = true
    push(params, v)
  }
  if has(def, "matches") {
    collect_cases(c, scope, def.matches)
  }
  collect(c, scope, def.body, true)
  # The value a parameter has when it is not given can use the parameters
  # before it.
  for i, d in def.defaults {
    if d != nil {
      uses_in(c, scope, d)
    }
    params[i].ready = true
  }
  uses(c, scope, def.body)
}

fn uses(c, scope, stmts) {
  for s in stmts {
    k = s.k
    if has(s, "part") {
      c.part = s.part
    }
    if k == "expr" or k == "expect" {
      uses_in(c, scope, s.e)
    } else if k == "let" or k == "throw" {
      uses_in(c, scope, s.value)
      note_given(s)
      if k == "let" and has(scope.lent, s.name) {
        use(scope, s.name, true)
      }
    } else if k == "assign" {
      t = s.target
      if t.k == "name" {
        if s.op != nil {
          mention(c, scope, t, nil, false)
        }
        use(scope, t.name, true)
      } else if t.k == "index" {
        uses_in(c, scope, t.a)
        uses_in(c, scope, t.i)
      } else {
        scope.m.own_keys[t.name] = true
        if t.a.k == "name" {
          mention(c, scope, t.a, t.name, true)
        } else {
          uses_in(c, scope, t.a)
        }
      }
      uses_in(c, scope, s.value)
      note_given(s)
    } else if k == "fn" {
      function_scope(c, scope, s)
    } else if k == "class" {
      class_scopes(c, scope, s)
    } else if k == "return" {
      if s.value != nil {
        uses_in(c, scope, s.value)
      }
    } else if k == "if" {
      uses_in(c, scope, s.cond)
      uses(c, scope, s.then)
      if s.els != nil {
        uses(c, scope, s.els)
      }
    } else if k in LOOPS {
      if k == "while" {
        uses_in(c, scope, s.cond)
      } else if k == "repeat" {
        uses_in(c, scope, s.count)
      } else {
        uses_in(c, scope, s.iter)
      }
      around = scope.loops
      s.rounds = {
        of: scope, vars: {}, names: [], stmts: s.body, counts: nil, first: nil,
        part: c.part
      }
      if k == "for" {
        s.rounds.names = [s.a, s.b]
      }
      scope.loops = around + [s.rounds]
      uses(c, scope, s.body)
      scope.loops = around
    } else if k == "try" {
      uses(c, scope, s.body)
      if s.handler != nil {
        uses(c, scope, s.handler)
      }
      if get(s, "finally") != nil {
        uses(c, scope, s.finally)
      }
    }
  }
}

# The scopes of a class: its methods, and what works out the value of a field
# that is not given, are functions of the file. The class itself has no
# variables.
fn class_scopes(c, scope, s) {
  s.scope = new_scope(c, scope, scope.m, false)
  if s.parent != nil {
    uses_in(c, scope, s.parent)
  }
  for x in s.fields {
    scope.m.own_keys[x.name] = true
    if x.value != nil {
      function_scope(c, scope, x.value)
    }
  }
  for d in s.methods {
    scope.m.own_keys[d.name] = true
    function_scope(c, scope, d)
    d.scope.names[SELF].of = s
  }
}

fn uses_in_all(c, scope, items) {
  for e in items {
    uses_in(c, scope, e)
  }
}

fn uses_in(c, scope, e) {
  k = e.k
  if k == "name" {
    mention(c, scope, e, nil, false)
  } else if k == "interp" {
    for part in e.parts {
      if has(part, "code") {
        uses_in(c, scope, part.code)
      }
    }
  } else if k == "list" or k == "chain" {
    uses_in_all(c, scope, e.items)
  } else if k == "map" {
    for name in e.keys {
      scope.m.own_keys[name] = true
    }
    uses_in_all(c, scope, e.values)
  } else if k == "neg" or k == "not" {
    uses_in(c, scope, e.a)
  } else if k == "convert" or k == "percent" {
    scope.m.amounts = true
    uses_in(c, scope, e.a)
  } else if k == "amount" {
    scope.m.amounts = true
  } else if k == "date" {
    scope.m.dates = true
  } else if k in ["and", "or", "bin", "cmp", "range"] {
    if k == "bin" {
      scope.m.words[e.op] = {}
    }
    uses_in(c, scope, e.a)
    uses_in(c, scope, e.b)
  } else if k == "call" {
    if e.f.k == "name" {
      push_mention(c, scope, e.f, nil, false)
      note_word(scope, e.f.name, len(e.args))
    } else {
      uses_in(c, scope, e.f)
    }
    uses_in_all(c, scope, e.args)
  } else if k == "index" {
    uses_in(c, scope, e.a)
    uses_in(c, scope, e.i)
  } else if k == "field" or k == "method" {
    if e.a.k == "name" {
      mention(c, scope, e.a, e.name, false)
    } else {
      uses_in(c, scope, e.a)
    }
    # x.name is name(x) when x has no field called name.
    use(scope, function_meant(e), false)
    push(scope.m.members, e)
    if k == "method" {
      note_word(scope, function_meant(e), len(e.args) + 1)
      uses_in_all(c, scope, e.args)
    } else {
      note_word(scope, function_meant(e), "field")
    }
  } else if k == "lambda" {
    function_scope(c, scope, e)
  } else if k == "match" {
    uses_in(c, scope, e.a)
    for arm in e.arms {
      uses_in_all(c, scope, arm.patterns)
      uses(c, scope, arm.body)
    }
  } else if k == "if" {
    uses_in(c, scope, e.cond)
    uses(c, scope, e.then)
    uses(c, scope, e.els)
  }
}

# In now = now() the variable has no value yet when the function is called.
fn note_given(s) {
  if has(s, "fills") {
    s.fills.given = true
  }
}

# A name whose value is read. `member` is the m of name.m, or nil; `set` is
# whether name.m is given a value.
fn mention(c, scope, e, member, set) {
  push_mention(c, scope, e, member, set)
  note_word(scope, e.name, "any")
}

# Notes that a name is called with so many arguments, used as x.name
# ("field") or in another way ("any"), where it may mean the built-in
# function: nothing with that name surely has a value there, or that value may
# be no function, which a call then does not mean. "alone" says that nothing
# else can be meant.
fn note_word(scope, name, given) {
  s = scope
  alone = true
  while s != nil {
    if has(s.names, name) {
      alone = false
      v = s.names[name]
      # A function of the file has its value from the start.
      if any(v.defs, d => get(d, "hoisted", false)) or
          given in ["any", "field"] and (v.param or v.certain and v.given) {
        return nil
      }
    }
    s = s.parent
  }
  words = scope.m.words
  if not has(words, name) {
    words[name] = {}
  }
  words[name][str(given)] = true
  if alone and given != "field" {
    words[name].alone = true
  }
}

fn push_mention(c, scope, e, member, set) {
  m = scope.m
  push(m.mentions, e)
  if has(m.aliases, e.name) {
    push(m.module_uses, {scope: scope, name: e.name, member: member, set: set})
  }
  use(scope, e.name, false)
}

# Notes the variables that a name may mean here: `change` is whether it is
# given a value.
fn use(scope, name, change) {
  inside = []
  s = scope
  while s != nil {
    if has(s.names, name) {
      v = s.names[name]
      if len(inside) == 0 {
        if change {
          v.others = true
        }
      } else {
        if change {
          v.changed = true
        }
        if len(v.defs) > 0 {
          for t in inside {
            t.refs = true
          }
        }
        if s.file {
          v.shared = true
        } else {
          take_along(v, inside)
        }
        keep_rounds(v, s, inside)
      }
      if v.param and v.ready {
        return nil
      }
    }
    push(inside, s)
    s = s.parent
  }
}

# These functions, one inside the other, have the variable with them.
fn take_along(v, inside) {
  v.boxed = true
  for t in inside {
    t.captured[v.id] = v
  }
}

# ---------------------------------------------------------------- the rounds of loops

# What a loop gives a value to is another variable in each round for the
# functions made in it, also in functions or blocks inside:
#
#   for i, task in tasks \{ button("Done") \{ remove(tasks, i) } }
#
# While the round runs, all of them share the variable with it. When it ends,
# those functions get a copy of their own (core.cell_apart), so that they do
# not see what the next rounds do. Everything else has one variable all the
# time.
#
# This is for the variables of a `for`, for those that the loop gives a value
# before it does anything else with them, and for those that are only in the
# loop. A variable that has a value before the loop and that the rounds only
# add to stays one for all. What blocks after calls do counts as done later,
# but for those that are sure to run at once (`now`): row \{ … }.
#
# `inside` are the functions that use the variable v of the scope `owner`: the
# innermost first, each in the next one.
fn keep_rounds(v, owner, inside) {
  k = len(inside)
  while k > 0 {
    for loop in inside[k].made_in {
      if not is_defined(v, loop.part) and gives(loop, v, owner) {
        loop.vars[v.id] = v
        v.kept = true
        v.boxed = true
        for t in inside[1..k] {
          t.captured[v.id] = v
          t.keeps[v.id] = true
        }
      }
    }
    k -= 1
  }
}

# Whether v is a function from the start, or a file.
fn is_defined(v, part) {
  return any(v.imports + v.defs, d => (d.k == "import" or d.hoisted) and
    (part == nil or get(d, "part", 0) <= part))
}

# Whether each round of a loop gives v a value of its own.
fn gives(loop, v, owner) {
  if loop.of.id == owner.id and v.name in loop.names {
    return true
  }
  if loop.first == nil {
    loop.first = {}
    first_given(loop.stmts, loop.first, {})
  }
  return has(loop.first, v.name) or
    (not v.param and times(loop, v.name) == times(so_far(owner, loop.part), v.name))
}

# The names that statements give a value to before they do anything else with
# them, in the order in which they are written; `seen` are the others so far.
# What the functions inside do comes later.
fn first_given(stmts, first, seen) {
  for s in stmts {
    k = s.k
    for e in get(s, "matches", []) {
      count_names(e.a, seen)
      for arm in e.arms {
        count_names(arm.patterns, seen)
        first_given(arm.body, first, seen)
      }
    }
    if k == "let" {
      count_names(s.value, seen)
      is_given(s.name, first, seen)
    } else if k == "assign" and s.target.k == "name" and s.op == nil {
      count_names(s.value, seen)
      is_given(s.target.name, first, seen)
    } else if k == "fn" {
      is_given(s.name, first, seen)
      count_names(s.body, seen)
    } else if k == "if" {
      count_names(s.cond, seen)
      first_given(s.then, first, seen)
      if s.els != nil {
        first_given(s.els, first, seen)
      }
    } else if k == "for" {
      count_names(s.iter, seen)
      is_given(s.a, first, seen)
      if s.b != nil {
        is_given(s.b, first, seen)
      }
      first_given(s.body, first, seen)
    } else if k == "while" or k == "repeat" {
      count_names([get(s, "cond"), get(s, "count")], seen)
      first_given(s.body, first, seen)
    } else if k == "expr" and get(s.e, "block", false) and block_of(s.e).now {
      count_names(filter(s.e.args, a => a.k != "lambda"), seen)
      first_given(block_of(s.e).body, first, seen)
    } else if k == "try" {
      first_given(s.body, first, seen)
      if s.handler != nil {
        if s.name != nil {
          is_given(s.name, first, seen)
        }
        first_given(s.handler, first, seen)
      }
      if get(s, "finally") != nil {
        first_given(s.finally, first, seen)
      }
    } else {
      count_names(s, seen)
    }
  }
}

fn is_given(name, first, seen) {
  if not has(seen, name) {
    first[name] = true
  }
}

# ---------------------------------------------------------------- once every file is read

# Finds the names that always mean the same function or the same module, and
# the modules that need to be a value (a map of what they define).
fn settle(c) {
  for v in c.vars {
    n = len(v.defs)
    others = v.others or v.changed
    if others or n > 0 or len(v.imports) > 0 {
      v.value = nil
    }
    if v.lets and (v.others or n > 0 or len(v.imports) > 0) {
      v.flagged = true
    } else if n == 1 and not v.lets and not others and len(v.imports) == 0 {
      v.fixed = v.defs[1].hoisted
    } else if n == 0 and not v.lets and not others and len(v.imports) > 0 {
      v.fixed = same_module(v.imports)
    }
  }
  # A function that uses variables of the functions around it is made anew
  # each time they run, so it is not always the same.
  again = true
  while again {
    again = false
    for v in c.vars {
      if always_function(v) and len(cells(v.defs[1].scope)) > 0 {
        v.fixed = false
        again = true
      }
    }
  }
  # A name with two meanings (an import in a file and one in a function)
  # is looked up as the program runs.
  for m in values(c.modules) {
    for u in m.module_uses {
      vars = every(u.scope, u.name)
      if len(vars) > 1 {
        for v in vars {
          if len(v.imports) > 0 {
            v.fixed = false
          }
        }
      }
    }
  }
  for v in c.vars {
    if len(v.imports) > 0 and not v.fixed {
      for s in v.imports {
        need_map(c, c.modules[s.module])
      }
    }
  }
  for m in values(c.modules) {
    for u in m.module_uses {
      v = find(u.scope, u.name)
      if v != nil and v.fixed and len(v.imports) > 0 {
        target = c.modules[v.imports[1].module]
        if not target.raw {
          if u.set or u.member == nil or not plain_member(target, u.member) {
            need_map(c, target)
          } else {
            target.scope.names[u.member].shared = true
          }
        }

      }
    }
  }
}

# In the interactive mode the variables of all files go from one input to the
# next (runtime/keeping.os): each has a place of its own, and what is known
# about it does not depend on what the inputs so far have done with it.
fn keep_all(c, main) {
  for m in values(c.modules) {
    if not m.runtime {
      if m.id != main.id {
        need_map(c, m)
      }
      for v in values(m.scope.names) {
        v.shared = true
        v.value = nil
        if v.lets {
          v.flagged = true
        }
      }
    }
  }
}

fn always_function(v) {
  return v.fixed and len(v.defs) == 1
}

fn same_module(imports) {
  for s in imports {
    if s.module != imports[1].module {
      return false
    }
  }
  return true
}

# The variables a function takes with it when it is made.
fn cells(scope) {
  found = []
  for v in values(scope.captured) {
    if not v.dropped and not always_function(v) {
      push(found, v)
    }
  }
  return found
}

# Whether module.name is always what the module gave that name first.
fn plain_member(target, name) {
  if not has(target.scope.names, name) {
    return false
  }
  v = target.scope.names[name]
  return v.certain and not v.changed and len(v.imports) == 0
}

# A module used as a value; the modules it imports are then values in it.
fn need_map(c, m) {
  if m.raw or m.as_map {
    return nil
  }
  m.as_map = true
  for v in values(m.scope.names) {
    for s in v.imports {
      need_map(c, c.modules[s.module])
    }
  }
}

# The nearest variable called name, seen from a scope, or nil.
fn find(scope, name) {
  s = scope
  while s != nil {
    if has(s.names, name) {
      return s.names[name]
    }
    s = s.parent
  }
  return nil
}

# Every variable that name may mean, the nearest first.
fn every(scope, name) {
  found = []
  s = scope
  while s != nil {
    if has(s.names, name) {
      push(found, s.names[name])
    }
    s = s.parent
  }
  return found
}

# The names a file uses that it never gives a value to, each once, in order:
# the built-in functions, and names that mean nothing.
fn never_defined(m) {
  found = []
  seen = {}
  for e in m.mentions {
    if not (has(m.bound, e.name) or has(seen, e.name)) {
      seen[e.name] = true
      push(found, e)
    }
  }
  return found
}

# The same with the names of fields and methods, as x.name can be name(x).
# These places are where a file may use a built-in function. A name that the
# file itself uses in its maps, as in {env: "test"}, is taken for a field: if
# it is the function after all, the program stops there for want of permission.
fn builtins_used(m) {
  return never_defined(m) + filter(m.members,
    e => not (has(m.bound, e.name) or has(m.own_keys, e.name)))
}
