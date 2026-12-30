# Classes: what each one has, with what it gets from its parents.
#
# A class is a function that makes an object: its parameters are the fields,
# the parent's first. So far a class has what the program says: `parent`,
# `fields` {name, constant, value, shown} and `methods`, which are functions
# whose first parameter is the object. Here it gets
#   up       the class of its parent, or nil
#   below    the classes made from it
#   all      its fields, in order; an object keeps their values in this order
#   members  its fields and methods, by name: {at, constant, method}, where
#            `at` is the place of a field among them all, and `method` the
#            function, or nil for a field
#   init     the method that runs for each new object, or nil
#   text     the method that says how to show an object, or nil
# and what a function has: `params`, `defaults` and `shown`, with `needed`,
# how many fields at the start have no default value, and `least`, how many
# there are in all.
#
# Each name of a field or a method has a number, the same for all classes
# (c.members). A class has a table of what each number means for its objects.

import "names"

# `refuse` shows what is wrong and ends the program (gen.os).
fn settle(c, refuse) {
  for m in c.order {
    for s in m.stmts {
      if s.k == "class" {
        s.home = m
        push(c.classes, s)
      }
    }
  }
  for s in c.classes {
    complete(c, s, [], refuse)
  }
  for s in c.classes {
    for name in keys(s.members) {
      if not has(c.members, name) {
        c.members[name] = {number: len(c.members) + 1, methods: [], field: false}
      }
      note(c.members[name], s.members[name])
    }
  }
}

# What a name means in the classes of the program: which methods, and whether
# it is also a field.
fn note(known, x) {
  if x.method == nil {
    known.field = true
  } else if not any(known.methods, d => same_function(d, x.method)) {
    push(known.methods, x.method)
  }
}

fn same_function(a, b) {
  return a.scope.id == b.scope.id
}

fn complete(c, s, waiting, refuse) {
  if has(s, "members") {
    return nil
  }
  s.up = nil
  s.below = []
  s.all = []
  s.init = nil
  s.text = nil
  found = {}
  if s.parent != nil {
    p = meant(c, s.home, s.parent)
    if p == nil and c.session != nil {
      p = meant_then(c, s)
    }
    if p == nil {
      refuse(c, s.home, s.parent.line, "type",
        "the parent of a class has to be the name of a class", [])
    }
    names_so_far = waiting + [s.name]
    if p.scope.id == s.scope.id or p.name in waiting and not has(p, "members") {
      refuse(c, s.home, s.parent.line, "type",
        "a class cannot come from itself (\{})", [join(names_so_far + [p.name], " → ")])
    }
    complete(c, p, names_so_far, refuse)
    s.up = p
    push(p.below, s)
    s.all = map(p.all, x => x)
    s.init = p.init
    s.text = p.text
    for name, x in p.members {
      found[name] = x
    }
  }
  for x in s.fields {
    before = get(found, x.name)
    if before == nil {
      push(s.all, x)
      found[x.name] = {at: len(s.all), constant: x.constant, method: nil}
    } else if before.method == nil {
      s.all[before.at] = x
      found[x.name] = {at: before.at, constant: x.constant, method: nil}
    } else {
      twice(c, s, x, refuse)
    }
  }
  for d in s.methods {
    before = get(found, d.name)
    if before != nil and before.method == nil {
      twice(c, s, d, refuse)
    }
    found[d.name] = {at: 0, constant: false, method: d}
    if d.role == "init" {
      s.init = d
    } else if d.role == "str" {
      s.text = d
    }
  }
  s.members = found
  s.params = map(s.all, x => x.name)
  s.defaults = map(s.all, x => x.value)
  s.shown = map(s.all, x => x.shown)
  s.least = len(filter(s.defaults, d => d == nil))
  s.needed = 0
  while s.needed < len(s.all) and s.defaults[s.needed + 1] == nil {
    s.needed += 1
  }
}

fn twice(c, s, x, refuse) {
  refuse(c, s.home, x.line, "name", "'\{}' is already defined in this class", [x.name])
}

# The parent of a class in the interactive mode, where its name may have got
# another meaning since: the last class or file of that name before it.
fn meant_then(c, s) {
  e = s.parent
  kind = "class"
  name = get(e, "name")
  if e.k == "field" and e.a.k == "name" {
    kind = "import"
    name = e.a.name
  } else if e.k != "name" {
    return nil
  }
  found = nil
  after = false
  for x in s.home.stmts {
    if x.k == "class" and x.scope.id == s.scope.id {
      after = true
    } else if x.k == kind and (found == nil or not after) {
      if get(x, "alias", get(x, "name")) == name {
        found = x
      }
    }
  }
  if found == nil or kind == "class" {
    return found
  }
  return of_variable(get(c.modules[found.module].scope.names, e.name))
}

# The class that an expression always means: its name, or file.Name. Otherwise
# nil.
fn meant(c, m, e) {
  if e.k == "field" and e.a.k == "name" {
    v = get(m.scope.names, e.a.name)
    if v == nil or not v.fixed or len(v.imports) == 0 {
      return nil
    }
    target = c.modules[v.imports[1].module]
    if target.raw {
      return nil
    }
    return of_variable(get(target.scope.names, e.name))
  }
  if e.k == "name" {
    return of_variable(get(m.scope.names, e.name))
  }
  return nil
}

fn of_variable(v) {
  if v != nil and names.always_function(v) and v.defs[1].k == "class" {
    return v.defs[1]
  }
  return nil
}

# What the class s has with this name, if every class made from it has the
# same. Otherwise nil: the program looks which one it is.
fn sure_member(s, name) {
  x = get(s.members, name)
  if x == nil or not all(s.below, b => same_below(b, name, x)) {
    return nil
  }
  return x
}

fn same_below(s, name, x) {
  y = s.members[name]
  if x.method == nil {
    if y.constant != x.constant {
      return false
    }
  } else if not same_function(x.method, y.method) {
    return false
  }
  return all(s.below, b => same_below(b, name, x))
}

# Whether the class s is `other`, or made from it.
fn comes_from(s, other) {
  while s != nil {
    if s.scope.id == other.scope.id {
      return true
    }
    s = s.up
  }
  return false
}
