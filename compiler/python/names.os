# Which variable each name of a program stands for. Every name node gets a
# field v with its variable:
#
#   {k, id, name, scope, param, boxed, binds, def, dropped}
#
# k is "local" (of a function, a lambda or a comprehension), "module",
# "class" (a name in the body of a class, looked up there first), "cell" (the
# __class__ that super() needs), "builtin", or "unknown". `boxed` says that a
# function inside uses it too. binds counts the places that give it a value,
# def is the def or class statement when that is the only one, and dropped
# says that a del statement may take its value away.
#
# A scope: {k, name, node, parent, code, vars, free, boxed, yields, awaits}.
# k is "module", "def", "lambda", "genexp", "comp" (a list, dict or set made
# by a loop) or "class". The code of comprehensions and class bodies is part
# of the code of what is around them: `code` is the scope that has it. free
# are the variables of functions around it that it needs, in the order in
# which a function object has them.
#
# Python finds mistakes in two stages after the grammar: those about names
# in the whole file, and then those of its code generator, together with its
# warnings. The second kind waits in w.later until the names are right.

import "source"

let ASSIGNED = 1
let GLOBAL = 2
let NONLOCAL = 4
let PARAM = 8
let USED = 16
let ANNOTATED = 32
let ITERATES = 64
let BOUND = 9

let FUTURES = {
  nested_scopes: true, generators: true, division: true, absolute_import: true,
  with_statement: true, print_function: true, unicode_literals: true,
  barry_as_FLUFL: true, generator_stop: true, annotations: true
}
# Names that every file has.
let OWN = {
  __name__: true, __file__: true, __doc__: true, __builtins__: true,
  __spec__: true, __package__: true, __loader__: true, __annotations__: true
}

# tree is what the parser gave, and `known` has the names of the built-in
# functions and types.
fn resolve(s, tree, known) {
  w = {
    s: s, known: known, scopes: [], scope: nil, top: nil, later: [], ids: 0,
    # The class whose names with __ in front this is in, and the loop.
    class_name: "", loop: "",
    # The names of attributes that the program changes (but not those of
    # self), and those it reads.
    sets: {}, reads: {}, futures: {}, stars: [],
    # {e, name} for e.name = … and setattr(e, "name", …): changes.os asks
    # whether e is a module. The name is nil when it is not written there.
    changes: [],
    # The names that some := gives a value, and those that nothing does.
    walrus: {}, unknown: {}
  }
  futures(w, tree)
  top = new_scope(w, "module", "<module>", tree)
  w.top = top
  w.scope = top
  tree.scope = top
  tree.doc = doc_of(tree.body)
  body(w, tree.body)
  find_all(w)
  tell_later(w)
  return w
}

fn wrong(w, a, z, text) {
  source.tell_notes(w.s, 1000000000)
  source.wrong(w.s, "SyntaxError", text, a.line, a.col, z.end_line, z.end_col)
}

fn wrong_node(w, e, text) {
  wrong(w, e.a, e.z, text)
}

# A mistake or something to warn of that Python only sees when it makes the
# code.
fn later(w, e, warns, text) {
  push(w.later, {e: e, warns: warns, text: text})
}

fn tell_later(w) {
  for x in w.later {
    if x.warns {
      source.note(w.s, 0, x.e.a.line, x.text)
    } else {
      wrong_node(w, x.e, x.text)
    }
  }
  source.tell_notes(w.s, 1000000000)
}

fn futures(w, tree) {
  start = true
  first = true
  for s in tree.body {
    if first and s.k == "expr" and s.e.k == "str" {
      first = false
      continue
    }
    first = false
    if s.k == "from" and s.up == 0 and s.module == "__future__" {
      if start {
        for x in s.names {
          if x.name == "braces" {
            wrong(w, x.a, x.z, "not a chance")
          }
          if not has(FUTURES, x.name) {
            wrong(w, x.a, x.z, "future feature " + x.name + " is not defined")
          }
          w.futures[x.name] = true
        }
        s.future = true
      }
    } else {
      start = false
    }
  }
}

# ---------------------------------------------------------------- scopes

fn new_scope(w, k, name, node) {
  parent = w.scope
  scope = {
    k: k, name: name, node: node, parent: parent, code: nil, full: name,
    flags: {}, order: [], uses: [], at: {}, binds: {}, defs: {}, drops: {},
    vars: {}, free: [], boxed: [], locals: [], yields: false, awaits: false,
    wait: false, iterating: 0, target: false, needs_class: false,
    has_class: nil, dynamic: false, class_name: w.class_name, inner: [],
    # In a class: the names x of all self.x = … in its functions.
    statics: {}
  }
  if k == "comp" or k == "class" {
    scope.code = parent.code
  } else {
    scope.code = scope
  }
  if parent != nil {
    push(parent.inner, scope)
    # Its name with those around it, as in A.f or f.<locals>.g.
    p = parent
    while p.k == "comp" {
      p = p.parent
    }
    if p.k == "class" {
      scope.full = p.full + "." + name
    } else if p.k != "module" {
      scope.full = p.full + ".<locals>." + name
    }
  }
  push(w.scopes, scope)
  return scope
}

# __x in the class A is _A__x.
fn mangled(w, name) {
  if w.class_name == "" or not starts_with(name, "__") {
    return name
  }
  if ends_with(name, "__") or contains(name, ".") {
    return name
  }
  i = 1
  while i <= len(w.class_name) and w.class_name[i] == "_" {
    i += 1
  }
  if i > len(w.class_name) {
    return name
  }
  return "_" + w.class_name[i..len(w.class_name)] + name
}

fn is_comp(scope) {
  return scope.k == "comp" or scope.k == "genexp"
}

fn flag(w, scope, name, bits, e) {
  old = get(scope.flags, name)
  if old == nil {
    push(scope.order, name)
    old = 0
  }
  if bits == PARAM and bit_and(old, PARAM) != 0 {
    wrong_node(w, e, "duplicate argument '" + name + "' in function definition")
  }
  if scope.target and bits == ASSIGNED {
    if bit_and(old, GLOBAL + NONLOCAL) != 0 {
      wrong_node(w, e, "comprehension inner loop cannot rebind assignment expression target '" + name + "'")
    }
    bits += ITERATES
  }
  scope.flags[name] = bit_or(old, bits)
  if bit_and(bits, ASSIGNED) != 0 {
    scope.binds[name] = get(scope.binds, name, 0) + 1
  }
}

# The node n uses or changes `name` here.
fn use(w, n, name, bits) {
  name = mangled(w, name)
  flag(w, w.scope, name, bits, n)
  push(w.scope.uses, {n: n, name: name})
}

# The statement or handler n gives `name` a value.
fn bind(w, n, name) {
  use(w, n, name, ASSIGNED)
}

fn declare(w, s, bits, what) {
  for x in s.names {
    name = mangled(w, x)
    old = get(w.scope.flags, name, 0)
    if bit_and(old, PARAM + ASSIGNED + USED + ANNOTATED) != 0 {
      text = "name '" + name + "' is assigned to before " + what + " declaration"
      if bit_and(old, PARAM) != 0 {
        text = "name '" + name + "' is parameter and " + what
      } else if bit_and(old, USED) != 0 {
        text = "name '" + name + "' is used prior to " + what + " declaration"
      } else if bit_and(old, ANNOTATED) != 0 {
        text = "annotated name '" + name + "' can't be " + what
      }
      wrong_node(w, s, text)
    }
    flag(w, w.scope, name, bits, s)
    w.scope.at[name] = s
  }
}

# ---------------------------------------------------------------- statements

fn doc_of(stmts) {
  if len(stmts) > 0 {
    s = stmts[1]
    if s.k == "expr" and s.e.k == "str" {
      return s.e.v
    }
  }
  return nil
}

fn body(w, stmts) {
  if stmts != nil {
    for s in stmts {
      statement(w, s)
    }
  }
}

fn statement(w, s) {
  k = s.k
  if k == "expr" {
    expr(w, s.e)
  } else if k == "assign" {
    for t in s.targets {
      target(w, t)
    }
    expr(w, s.e)
  } else if k == "if" {
    expr(w, s.c)
    body(w, s.body)
    body(w, s.els)
  } else if k == "return" {
    if is_comp(w.scope) or w.scope.k != "def" {
      later(w, s, false, "'return' outside function")
    }
    if s.e != nil {
      expr(w, s.e)
      if w.scope.wait {
        push(w.scope.uses, {n: s, name: nil})
      }
    }
    if w.loop == "star" {
      later(w, s, false, "'break', 'continue' and 'return' cannot appear in an except* block")
    }
  } else if k == "aug" {
    # x += 1 reads x too, but counts as giving it a value.
    target(w, s.l)
    expr(w, s.r)
  } else if k == "for" {
    target(w, s.target)
    expr(w, s.iter)
    if s.wait and not w.scope.wait {
      later(w, s, false, "'async for' outside async function")
    }
    loop(w, s)
  } else if k == "while" {
    expr(w, s.c)
    loop(w, s)
  } else if k == "def" {
    def_statement(w, s)
  } else if k == "class" {
    class_body(w, s)
  } else if k == "try" {
    try_statement(w, s)
  } else if k == "with" {
    w.scope.code.tries = true
    if s.wait and not w.scope.wait {
      later(w, s, false, "'async with' outside async function")
    }
    for x in s.items {
      expr(w, x.e)
      if x.l != nil {
        target(w, x.l)
      }
    }
    body(w, s.body)
  } else if k == "raise" {
    if s.e != nil {
      expr(w, s.e)
      if s.from != nil {
        expr(w, s.from)
      }
    }
  } else if k == "import" {
    for x in s.names {
      x.k = "import name"
      name = x.id
      if name == nil {
        name = first_part(x.name)
      }
      old = get(w.scope.defs, mangled(w, name))
      bind(w, x, name)
      if old != nil and old.k == "import name" {
        if x.id == nil and old.id == nil {
          # import a and then import a.b: the variable stays what it is.
          w.scope.binds[mangled(w, name)] -= 1
        }
      }
      w.scope.defs[mangled(w, name)] = x
    }
  } else if k == "from" {
    from_import(w, s)
  } else if k == "ann" {
    annotated(w, s)
  } else if k == "assert" {
    expr(w, s.e)
    if s.msg != nil {
      expr(w, s.msg)
    }
    if s.e.k == "tuple" and len(s.e.items) > 0 {
      later(w, s, true, "assertion is always true, perhaps remove parentheses?")
    }
  } else if k == "del" {
    for t in s.items {
      delete(w, t)
    }
  } else if k == "global" {
    declare(w, s, GLOBAL, "global")
  } else if k == "nonlocal" {
    declare(w, s, NONLOCAL, "nonlocal")
  } else if k == "break" {
    leaves_loop(w, s, "'break' outside loop")
  } else if k == "continue" {
    leaves_loop(w, s, "'continue' not properly in loop")
  } else if k == "match" {
    match_statement(w, s)
  }
}

fn first_part(name) {
  parts = split(name, ".")
  return parts[1]
}

fn leaves_loop(w, s, text) {
  if w.loop == "star" {
    later(w, s, false, "'break', 'continue' and 'return' cannot appear in an except* block")
  } else if w.loop == "" {
    later(w, s, false, text)
  }
}

fn loop(w, s) {
  old = w.loop
  w.loop = "loop"
  body(w, s.body)
  w.loop = old
  body(w, s.els)
}

fn try_statement(w, s) {
  w.scope.code.tries = true
  body(w, s.body)
  body(w, s.els)
  n = len(s.handlers)
  old = w.loop
  for i in 1..n {
    h = s.handlers[i]
    if h.type == nil and i < n {
      later(w, h, false, "default 'except:' must be last")
    }
    if h.type != nil {
      expr(w, h.type)
    }
    if s.star {
      w.loop = "star"
    }
    if h.name != nil {
      bind(w, h, h.name)
      w.scope.drops[mangled(w, h.name)] = true
    }
    body(w, h.body)
    w.loop = old
  }
  body(w, s.fin)
}

fn from_import(w, s) {
  for x in s.names {
    if x.name == "*" {
      if w.scope.k != "module" {
        wrong_node(w, s, "import * only allowed at module level")
      }
      push(w.stars, x)
      if get(x, "gives") == nil {
        w.scope.dynamic = true
      }
      continue
    }
    x.k = "from name"
    name = x.id
    if name == nil {
      name = x.name
    }
    bind(w, x, name)
    w.scope.defs[mangled(w, name)] = x
  }
  if s.module == "__future__" and s.up == 0 and not get(s, "future", false) {
    later(w, s, false, "from __future__ imports must occur at the beginning of the file")
  }
}

fn annotated(w, s) {
  if s.l.k == "name" {
    name = mangled(w, s.l.id)
    old = get(w.scope.flags, name, 0)
    if bit_and(old, GLOBAL + NONLOCAL) != 0 and w.scope.k != "module" and s.plain {
      what = "global"
      if bit_and(old, GLOBAL) == 0 {
        what = "nonlocal"
      }
      wrong_node(w, s, "annotated name '" + name + "' can't be " + what)
    }
    flag(w, w.scope, name, ANNOTATED, s)
    if s.e != nil or s.plain {
      use(w, s.l, s.l.id, ASSIGNED)
      if s.e == nil {
        w.scope.binds[name] -= 1
      }
    } else {
      use(w, s.l, s.l.id, USED)
    }
  } else {
    target(w, s.l)
  }
  annotation(w, s.ann)
  if s.e != nil {
    expr(w, s.e)
  }
}

# The type of a variable or parameter. With `from __future__ import
# annotations` it is only a text.
fn annotation(w, e) {
  if e == nil or has(w.futures, "annotations") {
    return nil
  }
  expr(w, e)
}

fn delete(w, t) {
  if t.k == "name" {
    use(w, t, t.id, ASSIGNED)
    name = mangled(w, t.id)
    w.scope.drops[name] = true
    w.scope.binds[name] -= 1
  } else if t.k == "tuple" or t.k == "list" {
    for x in t.items {
      delete(w, x)
    }
  } else if t.k == "attr" {
    expr(w, t.e)
    t.name = mangled(w, t.name)
    w.sets[t.name] = true
    push(w.changes, {e: t.e, name: t.name})
  } else {
    expr(w, t)
  }
}

fn target(w, t) {
  k = t.k
  if k == "name" {
    use(w, t, t.id, ASSIGNED)
    if t.id == "__debug__" {
      later(w, t, false, "cannot assign to __debug__")
    }
  } else if k == "tuple" or k == "list" {
    stars = 0
    for x in t.items {
      if x.k == "star" {
        stars += 1
        target(w, x.e)
      } else {
        target(w, x)
      }
    }
    if stars > 1 {
      later(w, t, false, "multiple starred expressions in assignment")
    }
  } else if k == "attr" {
    expr(w, t.e)
    t.name = mangled(w, t.name)
    if t.e.k != "name" or t.e.id != "self" {
      w.sets[t.name] = true
      push(w.changes, {e: t.e, name: t.name})
    } else {
      home = w.scope
      while home != nil and home.k != "class" {
        home = home.parent
      }
      if home != nil {
        home.statics[t.name] = true
      }
    }
  } else if k == "index" {
    expr(w, t.e)
    subscript(w, t)
  } else if k == "star" {
    target(w, t.e)
    later(w, t, false, "starred assignment target must be in a list or tuple")
  } else {
    expr(w, t)
  }
}

# ---------------------------------------------------------------- functions and classes

fn defaults(w, params) {
  for p in params.plain + params.named {
    if p.e != nil {
      expr(w, p.e)
    }
  }
}

fn all_params(params) {
  out = params.plain + params.named
  if params.rest != nil {
    push(out, params.rest)
  }
  if params.others != nil {
    push(out, params.others)
  }
  return out
}

fn enter(w, scope) {
  old = {scope: w.scope, loop: w.loop, class_name: w.class_name}
  w.scope = scope
  w.loop = ""
  return old
}

fn back(w, old) {
  w.scope = old.scope
  w.loop = old.loop
  w.class_name = old.class_name
}

# The names in [T, U] after the name of a def or class statement: they are
# variables of a scope of their own around it.
fn type_scope(w, s) {
  if len(s.types) == 0 {
    return nil
  }
  scope = new_scope(w, "comp", s.name, s)
  scope.full = w.scope.full
  s.type_scope = scope
  old = enter(w, scope)
  for t in s.types {
    bind(w, t, t.name)
    expr(w, t.made)
  }
  return old
}

fn def_statement(w, d) {
  bind(w, d, d.name)
  w.scope.defs[mangled(w, d.name)] = d
  defaults(w, d.params)
  for m in d.marks {
    expr(w, m)
  }
  outer = type_scope(w, d)
  for p in all_params(d.params) {
    annotation(w, p.ann)
  }
  annotation(w, d.returns)
  scope = new_scope(w, "def", d.name, d)
  scope.wait = d.wait
  d.scope = scope
  d.doc = doc_of(d.body)
  old = enter(w, scope)
  params(w, d.params)
  body(w, d.body)
  back(w, old)
  if outer != nil {
    back(w, outer)
  }
}

fn params(w, ps) {
  for p in all_params(ps) {
    use(w, p, p.name, PARAM)
    p.name = mangled(w, p.name)
  }
}

fn class_body(w, s) {
  bind(w, s, s.name)
  w.scope.defs[mangled(w, s.name)] = s
  for m in s.marks {
    expr(w, m)
  }
  outer = type_scope(w, s)
  for b in s.bases {
    argument(w, b)
  }
  for x in s.kws {
    expr(w, x.e)
  }
  scope = new_scope(w, "class", s.name, s)
  s.scope = scope
  s.doc = doc_of(s.body)
  old = enter(w, scope)
  w.class_name = s.name
  scope.class_name = s.name
  body(w, s.body)
  back(w, old)
  if outer != nil {
    back(w, outer)
  }
}

# ---------------------------------------------------------------- expressions

fn exprs(w, items) {
  for e in items {
    expr(w, e)
  }
}

# Something that may have * in front: an item of a list or an argument.
fn argument(w, e) {
  if e.k == "star" {
    expr(w, e.e)
  } else {
    expr(w, e)
  }
}

fn expr(w, e) {
  k = e.k
  if k == "name" {
    use(w, e, e.id, USED)
    if e.id == "super" {
      c = w.scope.k
      if c == "def" or c == "lambda" or is_comp(w.scope) {
        flag(w, w.scope, "__class__", USED, e)
        push(w.scope.uses, {n: {k: "class cell", of: e}, name: "__class__"})
      }
    }
  } else if k == "int" or k == "str" or k == "float" or k == "const" or k == "bytes" or k == "imag" {
    return nil
  } else if k == "attr" {
    expr(w, e.e)
    e.name = mangled(w, e.name)
    w.reads[e.name] = true
  } else if k == "call" {
    call(w, e)
  } else if k == "bin" {
    expr(w, e.l)
    expr(w, e.r)
  } else if k == "index" {
    expr(w, e.e)
    subscript(w, e)
  } else if k == "cmp" {
    expr(w, e.l)
    exprs(w, e.items)
    comparison(w, e)
  } else if k == "un" {
    expr(w, e.e)
  } else if k == "and" or k == "or" {
    exprs(w, e.items)
  } else if k == "tuple" or k == "list" or k == "set" {
    for x in e.items {
      argument(w, x)
    }
  } else if k == "dict" {
    for x in e.ks {
      if x != nil {
        expr(w, x)
      }
    }
    exprs(w, e.vs)
  } else if k == "fstr" {
    for x in e.parts {
      if x.k == "fval" {
        expr(w, x.e)
        if x.spec != nil {
          expr(w, x.spec)
        }
      }
    }
  } else if k == "ifexp" {
    expr(w, e.c)
    expr(w, e.yes)
    expr(w, e.no)
  } else if k == "listcomp" or k == "setcomp" or k == "genexp" or k == "dictcomp" {
    comprehension(w, e)
  } else if k == "lambda" {
    defaults(w, e.params)
    scope = new_scope(w, "lambda", "<lambda>", e)
    e.scope = scope
    old = enter(w, scope)
    params(w, e.params)
    expr(w, e.body)
    back(w, old)
  } else if k == "slice" {
    for x in [e.lo, e.hi, e.step] {
      if x != nil {
        expr(w, x)
      }
    }
  } else if k == "walrus" {
    walrus(w, e)
  } else if k == "yield" or k == "yieldfrom" {
    yields(w, e)
  } else if k == "await" {
    expr(w, e.e)
    w.scope.awaits = true
    waits(w, e, "'await'")
  } else if k == "star" {
    expr(w, e.e)
    later(w, e, false, "can't use starred expression here")
  }
}

fn waits(w, e, what) {
  scope = w.scope
  while scope.k == "comp" {
    scope = scope.parent
  }
  if scope.k == "module" or scope.k == "class" {
    later(w, e, false, what + " outside function")
  } else if not scope.wait and scope.k != "genexp" {
    later(w, e, false, what + " outside async function")
  }
}

fn yields(w, e) {
  if e.k == "yield" {
    if e.e != nil {
      expr(w, e.e)
    }
  } else {
    expr(w, e.e)
  }
  scope = w.scope
  scope.yields = true
  if is_comp(scope) {
    what = {listcomp: "list comprehension", setcomp: "set comprehension", dictcomp: "dict comprehension", genexp: "generator expression"}
    wrong_node(w, e, "'yield' inside " + what[scope.node.k])
  }
  if scope.k == "module" or scope.k == "class" {
    if e.k == "yield" {
      later(w, e, false, "'yield' outside function")
    } else {
      later(w, e, false, "'yield from' outside function")
    }
  } else if e.k == "yieldfrom" and scope.wait {
    later(w, e, false, "'yield from' inside async function")
  }
}

fn call(w, e) {
  f = e.f
  if f.k in ["int", "str", "float", "bytes", "imag", "const", "tuple", "list", "dict", "set", "listcomp", "setcomp", "dictcomp", "genexp", "fstr"] {
    later(w, f, true, "'" + kind_of(f) + "' object is not callable; perhaps you missed a comma?")
  }
  expr(w, f)
  for x in e.args {
    argument(w, x)
  }
  if f.k == "name" and len(e.args) >= 2 {
    # The name of an attribute that is written as a text.
    if e.args[2].k == "str" {
      if f.id == "getattr" or f.id == "hasattr" {
        w.reads[e.args[2].v] = true
      } else if f.id == "setattr" or f.id == "delattr" {
        w.sets[e.args[2].v] = true
        push(w.changes, {e: e.args[1], name: e.args[2].v})
      }
    } else if (f.id == "setattr" or f.id == "delattr") and not (e.args[1].k == "name" and e.args[1].id == "self") {
      push(w.changes, {e: e.args[1], name: nil})
    }
  }
  seen = {}
  for x in e.kws {
    expr(w, x.e)
    if x.name != nil {
      if has(seen, x.name) {
        later(w, x, false, "keyword argument repeated: " + x.name)
      }
      seen[x.name] = true
    }
  }
}

# The name of the type that an expression surely has, or nil.
fn kind_of(e) {
  k = e.k
  if k == "const" {
    if e.v == "None" {
      return "NoneType"
    }
    if e.v == "..." {
      return "ellipsis"
    }
    return "bool"
  }
  names = {
    int: "int", str: "str", float: "float", bytes: "bytes", imag: "complex",
    tuple: "tuple", list: "list", dict: "dict", set: "set", listcomp: "list",
    setcomp: "set", dictcomp: "dict", genexp: "generator", fstr: "str",
    lambda: "function"
  }
  return get(names, k)
}

fn subscript(w, e) {
  o = e.e
  if o.k in ["const", "int", "float", "imag", "set", "setcomp", "genexp", "lambda"] {
    later(w, o, true, "'" + kind_of(o) + "' object is not subscriptable; perhaps you missed a comma?")
  }
  if e.i.k == "tuple" {
    for x in e.i.items {
      argument(w, x)
    }
  } else {
    expr(w, e.i)
  }
  if o.k in ["str", "bytes", "tuple", "list", "listcomp", "fstr"] {
    kind = kind_of(e.i)
    if kind != nil and kind != "int" and kind != "bool" {
      later(w, o, true, kind_of(o) + " indices must be integers or slices, not " + kind + "; perhaps you missed a comma?")
    }
  }
}

fn is_literal(e) {
  return e.k in ["int", "str", "float", "bytes", "imag"]
}

fn comparison(w, e) {
  left = e.l
  for i in 1..len(e.ops) {
    right = e.items[i]
    o = e.ops[i]
    if o == "is" or o == "is not" {
      if is_literal(left) or is_literal(right) {
        x = right
        if is_literal(left) {
          x = left
        }
        other = "=="
        if o == "is not" {
          other = "!="
        }
        later(w, e, true, "\"" + o + "\" with '" + kind_of(x) + "' literal. Did you mean \"" + other + "\"?")
        return nil
      }
    }
    left = right
  }
}

fn walrus(w, e) {
  scope = w.scope
  w.walrus[mangled(w, e.l.id)] = true
  if scope.iterating > 0 {
    wrong_node(w, e, "assignment expression cannot be used in a comprehension iterable expression")
  }
  if is_comp(scope) {
    name = mangled(w, e.l.id)
    outer = scope
    while is_comp(outer) {
      if bit_and(get(outer.flags, name, 0), ITERATES) != 0 {
        wrong_node(w, e.l, "assignment expression cannot rebind comprehension iteration variable '" + name + "'")
      }
      outer = outer.parent
    }
    if outer.k == "class" {
      wrong_node(w, e.l, "assignment expression within a comprehension cannot be used in a class body")
    }
    if outer.k == "module" or bit_and(get(outer.flags, name, 0), GLOBAL) != 0 {
      flag(w, scope, name, GLOBAL, e.l)
    } else {
      flag(w, scope, name, NONLOCAL, e.l)
      flag(w, outer, name, ASSIGNED, e.l)
    }
    if not has(scope.at, name) {
      scope.at[name] = e.l
    }
  }
  expr(w, e.r)
  target(w, e.l)
}

fn comprehension(w, e) {
  outer = w.scope
  first = e.fors[1]
  outer.iterating += 1
  expr(w, first.iter)
  outer.iterating -= 1
  names = {listcomp: "<listcomp>", setcomp: "<setcomp>", dictcomp: "<dictcomp>", genexp: "<genexpr>"}
  k = "comp"
  if e.k == "genexp" {
    k = "genexp"
  }
  scope = new_scope(w, k, names[e.k], e)
  scope.wait = outer.wait
  e.scope = scope
  waits_here = false
  old = enter(w, scope)
  for i in 1..len(e.fors) {
    f = e.fors[i]
    if f.wait {
      scope.awaits = true
      waits_here = true
    }
    scope.target = true
    target(w, f.target)
    scope.target = false
    if i > 1 {
      scope.iterating += 1
      expr(w, f.iter)
      scope.iterating -= 1
    }
    exprs(w, f.ifs)
  }
  if e.k == "dictcomp" {
    expr(w, e.key)
    expr(w, e.value)
  } else {
    expr(w, e.e)
  }
  back(w, old)
  if scope.awaits and e.k != "genexp" {
    outer.awaits = true
    if waits_here and not outer.wait and not is_comp(outer) {
      later(w, e, false, "asynchronous comprehension outside of an asynchronous function")
    }
  }
}

# ---------------------------------------------------------------- match

fn match_statement(w, s) {
  expr(w, s.e)
  n = len(s.cases)
  for i in 1..n {
    c = s.cases[i]
    seen = {}
    pattern(w, c.p, seen)
    if c.guard != nil {
      expr(w, c.guard)
    } else if i < n and always_fits(c.p) {
      if c.p.k == "any" and c.p.name != nil {
        later(w, c.p, false, "name capture '" + c.p.name + "' makes remaining patterns unreachable")
      } else if c.p.k == "any" {
        later(w, c.p, false, "wildcard makes remaining patterns unreachable")
      }
    }
    body(w, c.body)
  }
}

fn always_fits(p) {
  if p.k == "any" {
    return p.p == nil or always_fits(p.p)
  }
  return false
}

fn capture(w, p, name, seen) {
  if has(seen, name) {
    later(w, p, false, "multiple assignments to name '" + name + "' in pattern")
  }
  seen[name] = true
  bind(w, p, name)
}

fn pattern(w, p, seen) {
  k = p.k
  if k == "value" {
    expr(w, p.e)
  } else if k == "any" {
    if p.p != nil {
      pattern(w, p.p, seen)
    }
    if p.name != nil {
      capture(w, p, p.name, seen)
    }
  } else if k == "star" {
    if p.name != nil {
      capture(w, p, p.name, seen)
    }
  } else if k == "list" {
    stars = 0
    for x in p.items {
      if x.k == "star" {
        stars += 1
      }
      pattern(w, x, seen)
    }
    if stars > 1 {
      later(w, p, false, "multiple starred expressions in sequence pattern")
    }
  } else if k == "or" {
    first = nil
    for x in p.items {
      own = {}
      for name in keys(seen) {
        own[name] = true
      }
      pattern(w, x, own)
      if first == nil {
        first = own
      } else if len(own) != len(first) or any(keys(own), name => not has(first, name)) {
        later(w, p, false, "alternative patterns bind different names")
      }
    }
    for name in keys(first) {
      seen[name] = true
    }
  } else if k == "dict" {
    for x in p.ks {
      expr(w, x)
    }
    for x in p.ps {
      pattern(w, x, seen)
    }
    if p.rest != nil {
      capture(w, p, p.rest, seen)
    }
  } else if k == "class" {
    expr(w, p.f)
    names = {}
    for x in p.ps {
      pattern(w, x, seen)
    }
    for i in 1..len(p.names) {
      if has(names, p.names[i]) {
        later(w, p.nps[i], false, "attribute name repeated in class pattern: " + p.names[i])
      }
      names[p.names[i]] = true
      w.reads[p.names[i]] = true
      pattern(w, p.nps[i], seen)
    }
  }
}

# ---------------------------------------------------------------- finding the variables

# from m import *: the file gets variables for the names that it uses, or
# for all when other files may ask for them.
fn bind_stars(w) {
  if len(w.stars) == 0 {
    return nil
  }
  used = {}
  for scope in w.scopes {
    for u in scope.uses {
      if u.name != nil {
        used[u.name] = true
      }
    }
  }
  w.scope = w.top
  for x in w.stars {
    x.into = []
    for name in get(x, "gives", []) {
      if has(used, name) or get(w.s, "number", 0) > 0 {
        n = {k: "from name", name: name, id: nil, a: x.a, z: x.z}
        push(x.into, n)
        bind(w, n, name)
      }
    }
  }
}

# The names that "from … import *" gives of this file.
fn given(w) {
  if get(w.top.binds, "__all__", 0) == 1 {
    for s in w.top.node.body {
      if s.k == "assign" and len(s.targets) == 1 and s.targets[1].k == "name" {
        if s.targets[1].id == "__all__" and (s.e.k == "list" or s.e.k == "tuple") {
          if all(s.e.items, x => x.k == "str") {
            return map(s.e.items, x => x.v)
          }
        }
      }
    }
  }
  return filter(keys(w.top.vars), name => has(w.top.vars, "__all__") or not starts_with(name, "_"))
}

fn find_all(w) {
  bind_stars(w)
  # The scopes are in the order in which they start.
  for scope in w.scopes {
    for name in scope.order {
      bits = scope.flags[name]
      if bit_and(bits, NONLOCAL) != 0 and not (is_comp(scope) and bit_and(bits, ASSIGNED) != 0) {
        if scope.k == "module" {
          wrong_node(w, scope.at[name], "nonlocal declaration not allowed at module level")
        }
        if bit_and(bits, GLOBAL) != 0 {
          wrong_node(w, scope.at[name], "name '" + name + "' is nonlocal and global")
        }
        v = outer_variable(w, scope.parent, name, scope)
        if v == nil {
          wrong_node(w, scope.at[name], "no binding for nonlocal '" + name + "' found")
        }
      } else if scope.k != "module" and scope.k != "class" and bit_and(bits, GLOBAL) == 0 and bit_and(bits, BOUND) != 0 {
        # In the order in which they come, as Python has them.
        variable(w, scope, name)
      } else if scope.k == "module" and bit_and(bits, BOUND) != 0 {
        variable(w, scope, name)
      }
    }
  }
  for scope in w.scopes {
    if scope.wait and scope.yields {
      for u in scope.uses {
        if u.name == nil {
          later(w, u.n, false, "'return' with value in async generator")
        }
      }
    }
    for u in scope.uses {
      if u.name != nil {
        v = find(w, scope, u.name)
        u.n.v = v
        reach(w, scope, v)
        if get(u.n, "k") == "class cell" {
          u.n.of.cell = v
        }
      }
    }
  }
}

# The variables of all files of a program have different ids.
fn new_id(w) {
  w.ids += 1
  return get(w.s, "number", 0) + "." + w.ids
}

fn variable(w, scope, name) {
  if has(scope.vars, name) {
    return scope.vars[name]
  }
  k = "local"
  if scope.k == "module" {
    k = "module"
  } else if scope.k == "class" {
    k = "class"
  }
  v = {
    k: k, id: new_id(w), name: name, scope: scope,
    param: bit_and(get(scope.flags, name, 0), PARAM) != 0, boxed: false,
    binds: get(scope.binds, name, 0), def: get(scope.defs, name),
    dropped: has(scope.drops, name), place: nil, other: nil
  }
  if v.binds != 1 or v.dropped {
    v.def = nil
  }
  scope.vars[name] = v
  push(scope.locals, v)
  return v
}

fn find(w, scope, name) {
  bits = get(scope.flags, name, 0)
  if bit_and(bits, GLOBAL) != 0 {
    return at_top(w, name, true)
  }
  if scope.k == "module" {
    return at_top(w, name, false)
  }
  if bit_and(bits, NONLOCAL) != 0 {
    v = outer_variable(w, scope.parent, name, scope)
    if v == nil {
      return at_top(w, name, false)
    }
    return v
  }
  if bit_and(bits, BOUND) != 0 {
    v = variable(w, scope, name)
    if scope.k == "class" and v.other == nil {
      # Not there yet: the variable of the file.
      v.other = at_top(w, name, false)
    }
    return v
  }
  v = outer_variable(w, scope.parent, name, scope)
  if v == nil {
    return at_top(w, name, false)
  }
  return v
}

# The variable of a function around, or nil.
fn outer_variable(w, scope, name, from) {
  while scope.k != "module" {
    if scope.k == "class" {
      if name == "__class__" and from.code != scope.code {
        return class_cell(w, scope)
      }
    } else {
      bits = get(scope.flags, name, 0)
      if bit_and(bits, GLOBAL) != 0 {
        return nil
      }
      if bit_and(bits, NONLOCAL) == 0 and bit_and(bits, BOUND) != 0 {
        return variable(w, scope, name)
      }
    }
    scope = scope.parent
  }
  return nil
}

# The cell that will have the class: its methods with super() need it.
fn class_cell(w, scope) {
  if scope.has_class == nil {
    scope.has_class = {
      k: "cell", id: new_id(w), name: "__class__", scope: scope, param: false,
      boxed: true, binds: 1, def: nil, dropped: false, place: nil, other: nil
    }
  }
  return scope.has_class
}

fn at_top(w, name, declared) {
  top = w.top
  if has(top.vars, name) {
    v = top.vars[name]
    if declared {
      v.binds += get_binds(w, name)
    }
    return v
  }
  if declared or bit_and(get(top.flags, name, 0), BOUND) != 0 or has(OWN, name) {
    v = variable(w, top, name)
    if declared {
      # Functions may give it a value.
      v.binds = 2
      v.def = nil
    }
    return v
  }
  if has(w.known, name) {
    return {k: "builtin", id: 0, name: name, scope: top, boxed: false}
  }
  w.unknown[name] = true
  return {k: "unknown", id: 0, name: name, scope: top, boxed: false}
}

# Functions with `global x` give the variable of the file more values.
fn get_binds(w, name) {
  n = 0
  for scope in w.scopes {
    if scope.k != "module" and bit_and(get(scope.flags, name, 0), GLOBAL) != 0 {
      if get(scope.binds, name, 0) > 0 or has(scope.drops, name) {
        n += 1
      }
    }
  }
  if n > 0 {
    w.top.vars[name].def = nil
  }
  return n
}

# The code of `scope` uses v: when that is a variable of a function around
# it, all functions in between have it with them.
fn reach(w, scope, v) {
  if v.k != "local" and v.k != "cell" {
    return nil
  }
  home = v.scope.code
  at = scope.code
  if at == home {
    return nil
  }
  if not v.boxed {
    v.boxed = true
    push(home.boxed, v)
  } else if v.k == "cell" and not any(home.boxed, x => x.id == v.id) {
    push(home.boxed, v)
  }
  while at != home {
    if not any(at.free, x => x.id == v.id) {
      push(at.free, v)
    }
    at = at.parent.code
  }
}
