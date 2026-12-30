# Walking over the tree of a program (see parser.os), and the names in it.

import "languages"

# What a class calls when it makes an object, in each language.
let INIT = [
  "init", "初期化", "初始化", "초기화", "iniciar", "initialiser", "inicializar"
]

# Calls see(node) for every statement and expression, in the order in which
# they are written.
fn walk(nodes, see) {
  for node in nodes {
    see(node)
    walk(parts_of(node), see)
  }
}

# The statements and expressions right inside a node.
fn parts_of(node) {
  k = node.k
  if k in ["name", "num", "date", "text", "bool", "nil", "self", "break", "continue", "needs", "import"] {
    return []
  }
  if k in ["bin", "or", "and", "range"] {
    return [node.a, node.b]
  }
  if k == "index" {
    return [node.a, node.b]
  }
  if k in ["neg", "not", "percent", "convert", "field", "named"] {
    return [node.a]
  }
  if k == "call" {
    return [node.f] + node.args
  }
  if k == "method" {
    return [node.a] + node.args
  }
  if k in ["expr", "expect", "throw"] {
    return [node.e]
  }
  if k == "assign" {
    return [node.target, node.value]
  }
  if k == "let" or k == "return" {
    return given([node.value])
  }
  if k == "if" {
    return [node.cond] + node.then + some(node.els)
  }
  if k == "while" {
    return [node.cond] + node.body
  }
  if k == "repeat" {
    return given([node.count]) + node.body
  }
  if k == "for" {
    return [node.iter] + node.body
  }
  if k == "fn" or k == "lambda" {
    return given(node.defaults) + node.body
  }
  if k == "cmp" or k == "list" {
    return node.items
  }
  if k == "map" {
    return node.values
  }
  if k == "interp" {
    return map(filter(node.parts, part => has(part, "code")), part => part.code)
  }
  if k == "test" or k == "block" {
    return node.body
  }
  if k == "try" {
    return node.body + some(node.handler) + some(node.finally)
  }
  if k == "match" {
    all = [node.a]
    for arm in node.arms {
      all = all + arm.patterns + arm.body
    }
    return all
  }
  # A class: the methods are no functions of the program, so what is in them
  # counts, not they themselves.
  all = given([node.parent] + map(node.fields, f => f.value))
  for m in node.methods {
    all = all + given(m.defaults) + m.body
  }
  return all
}

fn given(nodes) {
  return filter(nodes, node => node != nil)
}

fn some(nodes) {
  if nodes == nil {
    return []
  }
  return nodes
}

# The name a file is known by: tools for "lib/tools.os".
fn import_name(node) {
  if node.alias != nil {
    return node.alias
  }
  parts = filter(split(node.path, "/"), part => part != "" and part != ".")
  if len(parts) == 0 or parts[-1] == ".." {
    return node.path
  }
  name = parts[-1]
  pieces = split(name, ".")
  if len(pieces) == 1 or (len(pieces) == 2 and pieces[1] == "") {
    return name
  }
  return join(pieces[1..len(pieces) - 1], ".")
}

# The file that an import in a folder names. `folder` is "" or ends in "/".
fn beside(folder, path) {
  pieces = split(path, "/")
  if not ("." in pieces[-1]) {
    path = path + ".os"
  }
  if starts_with(path, "/") {
    return path
  }
  return folder + path
}

# What is written before the name of a file: "", or "one/two/".
fn before_name(file) {
  pieces = split(file, "/")
  if len(pieces) == 1 {
    return ""
  }
  return join(pieces[1..len(pieces) - 1], "/") + "/"
}

# Every name a program defines anywhere, as the keys of a map: variables,
# functions, parameters, loop variables and imports.
fn defined_in(tree) {
  names = {}
  walk(tree, node => note_names(node, names))
  return names
}

# The names that a program only gives values that are surely no functions. A
# call of such a name means the built-in function: total = total(xs). `made_by`
# says whether a name is that of a built-in function.
fn values_in(tree, made_by) {
  return names_with(tree, value => is_no_function(value, made_by))
}

# The names that a program only gives values for which is_it(value) is true.
fn names_with(tree, is_it) {
  found = {}
  others = {}
  walk(tree, node => {
    for name in names_of(node) {
      if node.k in ["assign", "let"] and node.value != nil and is_it(node.value) {
        found[name] = true
      } else {
        others[name] = true
      }
    }
    for f in functions_of(node) {
      note_all(others, f.params)
    }
  })
  return filter(found, (yes, name) => not has(others, name))
}

fn is_no_function(e, made_by) {
  if e.k == "call" {
    return e.f.k == "name" and made_by(e.f.name)
  }
  if e.k == "method" {
    return made_by(e.name)
  }
  return e.k in [
    "num", "percent", "money", "date", "text", "interp", "list", "map", "range", "bin", "cmp", "neg", "not",
    "bool", "true", "false", "nil", "convert"
  ]
}

fn note_names(node, names) {
  note_all(names, names_of(node))
  for f in functions_of(node) {
    note_all(names, f.params)
  }
}

fn note_all(names, more) {
  for name in more {
    names[name] = true
  }
}

# The names that a statement gives to things, without parameters.
fn names_of(node) {
  k = node.k
  if k == "let" or k == "fn" or k == "class" {
    return [node.name]
  }
  if k == "assign" {
    # x += 1 needs an x that is there already.
    if node.op == nil and node.target.k == "name" {
      return [node.target.name]
    }
  } else if k == "for" {
    return given([node.a, node.b])
  } else if k == "try" {
    return given([node.name])
  } else if k == "import" {
    return [import_name(node)]
  }
  return []
}

# The functions that a statement or an expression is made of.
fn functions_of(node) {
  if node.k == "fn" or node.k == "lambda" {
    return [node]
  }
  if node.k == "class" {
    return node.methods
  }
  return []
}

# Where each name can be used, as {name: [[start, end], …]}: in a function, or
# everywhere.
fn places_of(tree) {
  places = {}
  note_places(tree, [0, FAR], places)
  return places
}

let FAR = 1000000000000

fn note_places(nodes, place, places) {
  for node in nodes {
    note_place(names_of(node), place, places)
    functions = functions_of(node)
    # The names in the block after a call are those of the place around it.
    if len(functions) == 0 or has(node, "block") {
      note_places(parts_of(node), place, places)
    } else {
      here = [node.start, node.end]
      for f in functions {
        note_place(f.params, here, places)
        note_places(f.body, here, places)
      }
    }
  }
}

fn note_place(names, place, places) {
  for name in names {
    if not has(places, name) {
      places[name] = []
    }
    push(places[name], place)
  }
}

# The names that the program gives to parts of its own maps: env in
# {env: "test"} and in config.env = "live".
fn keys_of(tree) {
  names = {}
  walk(tree, node => note_keys(node, names))
  return names
}

fn note_keys(node, names) {
  if node.k == "map" {
    note_all(names, node.keys)
  } else if node.k == "assign" and node.target.k == "field" {
    names[node.target.name] = true
  } else if node.k == "assign" and node.target.k == "index" and node.target.b.k == "text" {
    names[node.target.b.v] = true
  }
}

# Whether keys_of has every key that the maps of a program may get. It has not
# when there is something like m[name] = x => x.
fn has_all_keys(tree) {
  open = []
  walk(tree, node => note_open_key(node, open))
  return len(open) == 0
}

fn note_open_key(node, open) {
  if node.k == "assign" and node.target.k == "index" and not (node.target.b.k in ["text", "num"]) {
    push(open, node)
  }
}

# The fields of the classes, and with `methods` the names of the methods too,
# but for those that Osumium calls by itself: init and str.
fn members_of(tree, methods) {
  names = {}
  for node in tree {
    if node.k == "class" {
      note_all(names, map(node.fields, f => f.name))
      if methods {
        for m in node.methods {
          if not (m.name in INIT) and languages.canonical(m.name) != "str" {
            names[m.name] = true
          }
        }
      }
    }
  }
  return names
}
