# What a program and its functions do, found out from the text: outside of the
# program, and to values that are not their own. What the files do that a
# program imports is part of what it does.

import "check"
import "languages"
import "permissions"
import "tree"

# The effects outside of the built-in functions that need no permission.
let DOES = {
  print: "output", input: "input", window: "window", now: "time", today: "time",
  sleep: "time", exit: "exit", random: "random", random_int: "random",
  choice: "random", shuffle: "random"
}
let PERMITTED = {"files.read": "read", "files.write": "write", env: "env"}
# The built-in functions that change the first thing that they are given, and
# those whose result can be a part of it.
let CHANGERS = ["push", "pop", "insert", "remove", "sort", "shuffle"]
let PARTS = ["get", "first", "last", "min", "max", "pop", "remove", "choice"]

# Looks at a program that check.look_at has read, and returns
#   functions  its functions and the methods of its classes, in the order in
#              which they are written
#   itself     what runs with the file, as if it were a function
#   varying    the keys of the variables that do not keep their first value
#   modules    the same about the files that it imports, by the names that
#              it gives them
#   imports    [path, whether it could be read] for each of them
# `load` gives the text of a file, or nil when there is none. `folder` is
# written before the names of imported files: "", or something that ends in
# "/". `seen` has the files that import this one.
#
# About each function it tells
#   shown      its name, and before it that of its class: Account.deposit
#   does       what it does outside, as the keys of a map: read write env input
#              output window random time exit
#   changes    the variables outside of it that it changes: their names by keys
#   depends    those that it uses, and that may have changed in between
#   itself     whether a method changes its object
#   given      whether it changes a list, a map or an object that it gets
#   unknown    the imported files that it uses and that could not be read
# and the rest of new_function is used only here. The key of a variable tells
# it from others with the same name.
fn study(c, load, folder, seen = {}) {
  program = {
    c: c, functions: [], by_name: {}, itself: nil, varying: {}, modules: {}, unread: {},
    imports: []
  }
  for node in c.tree {
    if node.k == "import" {
      file = tree.beside(folder, node.path)
      module = nil
      if not has(seen, file) {
        module = study_file(file, load, seen)
      }
      # Files that import each other in a circle do not run.
      push(program.imports, [node.path, module != nil or has(seen, file)])
      if module != nil {
        program.modules[tree.import_name(node)] = module
      } else if not has(seen, file) {
        program.unread[tree.import_name(node)] = true
      }
    }
  }
  program.itself = new_function(program, "", [], c.tree, {})
  everything = [program.itself] + program.functions
  for f in everything {
    look_through(program, f)
  }
  hand_on(program, everything)
  for f in everything {
    for key, name in f.reads {
      if has(program.varying, key) {
        f.depends[key] = name
      }
    }
  }
  hand_on(program, everything)
  return program
}

# The same about a file that is imported; nil when it cannot be read.
fn study_file(file, load, seen) {
  text = load(file)
  if text == nil {
    return nil
  }
  now = languages.NOW + {}
  c = check.look_at(text, now.reader, now.reader)
  languages.read_in(now.reader)
  languages.written_in(now.writer)
  if c.mistake != nil {
    return nil
  }
  return study(c, load, tree.before_name(file), with_key(seen, file))
}

fn with_key(set, key) {
  more = set + {}
  more[key] = true
  return more
}

# -------------------------------------------------------------- functions

# `outside` has the keys of the variables that a function can use from around
# it. The functions inside of it are added to the program after it.
fn new_function(program, shown, params, body, outside) {
  f = {
    shown: shown, params: params, body: body, outside: outside,
    # Its variables, each with the expressions that give it a value: nil for
    # what comes from a call.
    own: {},
    # The functions inside of it.
    inside: [],
    # Where it uses functions: [{functions, object, args}, …].
    uses: [],
    # The variables around it that it uses.
    reads: {},
    does: {}, changes: {}, depends: {}, itself: false, given: false, unknown: {}
  }
  f.key = str(len(program.functions)) + ":"
  if shown != "" {
    push(program.functions, f)
  }
  for name in params {
    note_own(f, name, nil)
  }
  walk_through(body, node => note_names(program, f, node))
  add_functions(program, f, body, outside + keys_for(f, names_given(body) + params))
  return f
}

# Calls see(node) for the statements and expressions of a function, but not
# for those of the functions and classes inside of it.
fn walk_through(nodes, see) {
  for node in nodes {
    see(node)
    if not (node.k in ["fn", "class", "test"]) {
      walk_through(tree.parts_of(node), see)
    }
  }
}

# Notes the variables that a statement of a function makes or changes.
fn note_names(program, f, node) {
  if node.k == "assign" {
    if node.target.k == "name" and not has(f.outside, node.target.name) {
      note_own(f, node.target.name, node.value)
      if len(f.own[node.target.name]) > 1 {
        program.varying[f.key + node.target.name] = true
      }
    }
  } else if node.k == "let" {
    note_own(f, node.name, node.value)
  } else if node.k == "for" {
    for name in tree.names_of(node) {
      note_own(f, name, node.iter)
    }
  } else if node.k == "lambda" {
    for name in node.params {
      note_own(f, name, nil)
    }
  } else {
    for name in tree.names_of(node) {
      f.own[name] = get(f.own, name, [])
    }
  }
  if node.k in ["for", "while", "repeat"] {
    walk_through(node.body, inner => {
      for name in names_given([inner]) {
        program.varying[f.key + name] = true
      }
    })
  }
}

fn note_own(f, name, value) {
  f.own[name] = get(f.own, name, []) + [value]
}

# The variables that these statements give a value, not looking into them.
fn names_given(nodes) {
  names = []
  for node in nodes {
    if node.k == "let" {
      push(names, node.name)
    } else if node.k == "assign" and node.target.k == "name" {
      push(names, node.target.name)
    }
  }
  return names
}

fn keys_for(f, names) {
  found = {}
  for name in names {
    if has(f.own, name) {
      found[name] = f.key + name
    }
  }
  return found
}

# Adds the functions in these statements of a function. `outside` has the
# keys of the variables that they can use.
fn add_functions(program, f, nodes, outside) {
  for node in nodes {
    if node.k == "fn" {
      add_function(program, f, node.name, node.name, node, outside)
    } else if node.k == "class" {
      for m in node.methods {
        called = m.name
        if m.name in tree.INIT {
          # Making an object calls it.
          called = node.name
        }
        add_function(program, f, node.name + "." + m.name, called, m, outside)
      }
    } else if node.k != "test" {
      parts = tree.parts_of(node)
      add_functions(program, f, parts, outside + keys_for(f, names_given(parts)))
    }
  }
}

fn add_function(program, f, shown, called, node, outside) {
  made = new_function(program, shown, node.params, node.body, outside)
  push(f.inside, made)
  program.by_name[called] = get(program.by_name, called, []) + [made]
}

# --------------------------------------------------------- what they do

# Finds out what a function does by itself, and which others it uses.
fn look_through(program, f) {
  if f.shown != "" and len(f.inside) > 0 {
    # Only through this function can anybody use those inside.
    push(f.uses, {functions: f.inside, object: nil, args: []})
  }
  walk_through(f.body, node => {
    k = node.k
    if k == "assign" {
      if node.target.k == "name" {
        note_other_value(program, f, node.target.name)
      } else {
        note_change(program, f, node.target.a)
      }
    } else if k == "import" {
      name = tree.import_name(node)
      if has(program.modules, name) {
        add_use(f, [from_module(program.modules[name].itself, name)], nil, [])
      } else if has(program.unread, name) {
        f.unknown[name] = name
      }
    } else if k == "call" and node.f.k == "name" {
      note_use(program, f, node.f.name, nil, map(node.args, argument))
    } else if k == "method" {
      note_use(program, f, node.name, node.a, map(node.args, argument))
    } else if k == "field" {
      note_use(program, f, node.name, node.a, [])
    } else if k == "name" {
      note_use(program, f, node.name, nil, [])
      if not has(f.own, node.name) and has(f.outside, node.name) {
        f.reads[f.outside[node.name]] = node.name
      }
    }
  })
}

# The value of an argument that may have a name: f(x, digits: 2).
fn argument(node) {
  if node.k == "named" {
    return node.a
  }
  return node
}

# Notes that a function calls another one, or only names it: then somebody
# else may call it.
fn note_use(program, f, name, object, args) {
  c = program.c
  module = nil
  if object != nil and object.k == "name" {
    if has(program.unread, object.name) {
      f.unknown[object.name] = object.name
      return nil
    }
    module = get(program.modules, object.name)
  }
  if module != nil {
    if has(module.by_name, name) {
      add_use(f, map(module.by_name[name], g => from_module(g, object.name)), nil, args)
    } else if has(module.varying, module.itself.key + name) {
      f.depends[object.name + "." + name] = object.name + "." + name
    }
    return nil
  }
  meant = functions_called(program, name, object)
  if len(meant) > 0 {
    return add_use(f, meant, object, args)
  }
  if object != nil and has(c.members, name) {
    return nil
  }
  reading = check.reading_of(c, name)
  if reading != nil and reading.own {
    return add_use(f, get(program.by_name, reading.name, []), nil, args)
  }
  english = check.called_function(c, name, reading)
  if english == nil {
    return nil
  }
  permission = permissions.needed_by(english)
  if permission != "" {
    f.does[PERMITTED[permission]] = true
  } else if has(DOES, english) {
    f.does[DOES[english]] = true
  }
  if english in CHANGERS {
    if object != nil {
      note_change(program, f, object)
    } else if len(args) > 0 {
      note_change(program, f, args[1])
    }
  }
}

fn add_use(f, functions, object, args) {
  push(f.uses, {functions: functions, object: object, args: args})
}

# The functions that a name may mean. After a point it means every method that
# is called like it, since only the object tells which one runs.
fn functions_called(program, name, object) {
  found = get(program.by_name, name, [])
  if object != nil {
    for given_name, module in program.modules {
      for g in get(module.by_name, name, []) {
        if g.shown != name {
          found = found + [from_module(g, given_name)]
        }
      }
    }
  }
  return found
}

# A function of a file that is imported, whose variables are tools.total here.
fn from_module(f, module) {
  return f + {
    changes: named_in(module, f.changes), depends: named_in(module, f.depends),
    unknown: named_in(module, f.unknown)
  }
}

fn named_in(module, names) {
  found = {}
  for key, name in names {
    found[module + "." + key] = module + "." + name
  }
  return found
}

# Notes that a function gives a variable another value.
fn note_other_value(program, f, name) {
  if not has(f.own, name) and has(f.outside, name) {
    f.changes[f.outside[name]] = name
    program.varying[f.outside[name]] = true
  }
}

# Notes that a function changes what an expression stands for. It keeps that
# to itself when the thing is its own, such as a list that it has made. `seen`
# has the variables that have been looked at.
fn note_change(program, f, e, seen = {}) {
  k = e.k
  if k == "self" {
    f.itself = true
  } else if k == "index" or k == "field" {
    note_change(program, f, e.a, seen)
  } else if k == "name" {
    if has(f.own, e.name) {
      program.varying[f.key + e.name] = true
      if not has(seen, e.name) {
        for value in f.own[e.name] {
          if value == nil {
            f.given = true
          } else {
            note_change(program, f, value, with_key(seen, e.name))
          }
        }
      }
    } else {
      note_other_value(program, f, e.name)
    }
  } else if k == "call" and e.f.k == "name" and len(e.args) > 0 {
    if check.function_of(program.c, e.f.name, nil) in PARTS {
      note_change(program, f, argument(e.args[1]), seen)
    }
  } else if k == "method" {
    if check.function_of(program.c, e.name, nil) in PARTS {
      note_change(program, f, e.a, seen)
    }
  }
}

# What a function uses is part of what it does, until nothing is added.
fn hand_on(program, functions) {
  more = true
  while more {
    more = false
    for f in functions {
      before = size_of(f)
      for use in f.uses {
        for g in use.functions {
          add_all(f.does, g.does)
          add_all(f.unknown, g.unknown)
          add_from_outside(f, f.changes, g.changes)
          add_from_outside(f, f.depends, g.depends)
          if g.itself and use.object != nil {
            note_change(program, f, use.object)
          }
          if g.given {
            for e in use.args {
              note_change(program, f, e)
            }
          }
        }
      }
      if size_of(f) != before {
        more = true
      }
    }
  }
}

fn size_of(f) {
  return [
    len(f.does), len(f.changes), len(f.depends), len(f.unknown), f.itself, f.given
  ]
}

fn add_all(set, more) {
  for key, value in more {
    set[key] = value
  }
}

# The variables of the function itself are not outside of it.
fn add_from_outside(f, set, more) {
  for key, name in more {
    if not starts_with(key, f.key) {
      set[key] = name
    }
  }
}
