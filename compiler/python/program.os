# All files of a program written in Python: the one that is started, and
# those that it imports. Finds out what every import statement means.
#
# A module that something imports is a record {name, k, unit, …}. k says what
# it is:
#
#   own     a module that Python itself brings: modules.os says what is in it
#   unit    a file of the program, next to the main one or in a folder with
#           __init__.py (a package). With `library` it is a file of
#           ../../runtime/python/library: a module that Python brings, too,
#           written in Python
#   folder  a folder without __init__.py
#   lost    there is no such module: `text` says what Python says of it
#
# An import statement's names get `steps`: the modules a, a.b and a.b.c for
# a.b.c, up to the first one that is lost. A from statement has them itself,
# and `sub` of its names is the module a.b for "from a import b" when there is
# one.

import "changes"
import "encodings"
import "library"
import "messages"
import "modules"
import "names"
import "parser"
import "source"

# The file `path` with the text `text`, and all that it needs. s is its state
# (source.new_state), and `at` the folder of the library. Returns {units,
# mods}: a unit is {s, tree, w, name, path, package, folder, library}, the
# main one first, and mods has the modules by their names.
fn read_program(s, text, at, windows) {
  p = {
    # Whether this is Windows.
    windows: windows,
    units: [], mods: {}, folder: folder_of(s.path), known: library.known(), library: at,
    # The units that are being read, from the main one to the innermost.
    open: [],
    # For the methods of the library's classes: the names that some part of
    # the program writes, the methods that wait for theirs, those whose turn
    # it is, the classes, and whether they are all needed.
    said: {}, waiting: {}, turn: [], classes: [], whole: false,
    # Whether it asks the person at the keyboard.
    asks: false,
    # The names in texts.
    texts: {},
    # The encodings with tables that the program names, with their files, the
    # names of all (when needed), and whether it uses some name that is not
    # written where it is used.
    encodings: {}, known_encodings: nil, open_encoding: false
  }
  p.main = {name: "__main__", k: "unit", unit: nil, path: s.path, package: "", folder: nil}
  read_unit(p, p.main, s, text)
  for u in p.units {
    if not u.library {
      for x in changes.wanted_by(p, u.patches) {
        if is_library(x.m) and x.m.unit != nil {
          want(p, x.m.unit, x.name)
        }
      }
    }
  }
  choose_methods(p)
  if p.open_encoding and asks_outside(p) {
    encodings.take_all(p)
  }
  for u in p.units {
    if u.library {
      u.tree.body = filter(u.tree.body, x => x.is_kept)
      imports_in(u.tree.body, u.imports)
      u.w = names.resolve(u.s, u.tree, p.known)
    }
  }
  p.changed = changes.made_by(p)
  return p
}

# Can the program get words from the command line, the keyboard, a file of
# settings or the environment?
fn asks_outside(p) {
  return p.asks or any(["argparse", "getopt", "optparse", "json", "configparser", "tomllib"], x => has(p.mods, x))
}

fn folder_of(path) {
  parts = split(path, "/")
  return join(parts[1..len(parts) - 1], "/")
}

fn last_part(name) {
  parts = split(name, ".")
  return parts[len(parts)]
}

fn before_last(name) {
  parts = split(name, ".")
  return join(parts[1..len(parts) - 1], ".")
}

fn read_unit(p, m, s, text) {
  u = {
    s: s, tree: nil, w: nil, name: m.name, path: s.path, package: m.package,
    library: false, mod: m, needs: {}, givers: {}, modules: {}
  }
  m.unit = u
  s.number = len(p.units)
  push(p.units, u)
  push(p.open, u)
  u.tree = parser.parse(s, text)
  with_eval(p, u)
  u.imports = []
  imports_in(u.tree.body, u.imports)
  for x in u.imports {
    # Where the reader is, should the module have a mistake.
    u.at = x
    if x.k == "import" {
      import_statement(p, u, x)
    } else if not (x.up == 0 and x.module == "__future__") {
      from_statement(p, u, x)
    }
  }
  u.patches = changes.texts_of(u)
  look_at(p, u, u.tree.body, {})
  u.w = names.resolve(s, u.tree, p.known)
  pop(p.open)
}

# A file that uses eval, exec or compile gets what the library has for them
# (_eval.py), under names that nobody can write.
fn with_eval(p, u) {
  found = {}
  runs_texts(u.tree.body, found)
  if found == {} {
    return nil
  }
  given = []
  for name in keys(found) {
    for part in library.IN_LIBRARY[name] {
      push(given, {name: part, id: "." + part, a: found[name].a, z: found[name].z})
    }
  }
  u.has_eval = true
  p.whole = true
  u.tree.body = parser.with_names(u.tree.body, "_eval", given)
}

fn runs_texts(x, found) {
  if type(x) == "list" {
    for one in x {
      runs_texts(one, found)
    }
  } else if type(x) == "map" and not has(x, "end_line") {
    if get(x, "k") == "name" and has(library.IN_LIBRARY, x.id) {
      found[x.id] = x
    }
    for key, part in x {
      runs_texts(part, found)
    }
  }
}

# All import statements in the order in which they are written.
fn imports_in(stmts, found) {
  if stmts == nil {
    return nil
  }
  for s in stmts {
    k = s.k
    if k == "import" or k == "from" {
      push(found, s)
    } else if k == "try" {
      imports_in(s.body, found)
      for h in s.handlers {
        imports_in(h.body, found)
      }
      imports_in(s.els, found)
      imports_in(s.fin, found)
    } else if k == "match" {
      for c in s.cases {
        imports_in(c.body, found)
      }
    } else if k == "if" or k == "while" or k == "for" {
      imports_in(s.body, found)
      imports_in(s.els, found)
    } else if k == "def" or k == "class" or k == "with" {
      imports_in(s.body, found)
    }
  }
}

# The modules a, a.b and a.b.c for "a.b.c".
fn steps(p, u, name) {
  found = []
  whole = ""
  for part in split(name, ".") {
    if whole != "" {
      whole += "."
    }
    whole += part
    m = find_module(p, u, whole)
    push(found, m)
    if m.k == "lost" {
      break
    }
  }
  return found
}

fn import_statement(p, u, x) {
  for n in x.names {
    n.steps = steps(p, u, n.name)
    m = n.steps[-1]
    if get(u, "has_eval", false) and is_library(m) {
      # A text can ask for anything of it.
      want_all(p, m.unit)
    }
    if m.k != "lost" {
      if n.id == nil {
        u.modules[split(n.name, ".")[1]] = n.steps[1]
      } else {
        u.modules[n.id] = m
      }
    }
  }
}

fn from_statement(p, u, x) {
  name = x.module
  x.steps = []
  if x.up > 0 {
    # Relative to the package that this file is in.
    base = u.package
    if u.name == "__main__" {
      push(x.steps, {k: "lost", name: "", error: "ImportError", text: "attempted relative import with no known parent package"})
      return nil
    }
    for i in 2..x.up {
      if not contains(base, ".") {
        push(x.steps, {k: "lost", name: "", error: "ImportError", text: "attempted relative import beyond top-level package"})
        return nil
      }
      base = before_last(base)
    }
    if base == "" {
      push(x.steps, {k: "lost", name: "", error: "ImportError", text: "attempted relative import with no known parent package"})
      return nil
    }
    if name == "" {
      name = base
    } else {
      name = base + "." + name
    }
  }
  x.steps = steps(p, u, name)
  m = x.steps[len(x.steps)]
  if m.k == "lost" {
    return nil
  }
  for n in x.names {
    if n.name == "*" {
      n.gives = names_given(m)
      if is_library(m) {
        want_all(p, m.unit)
      }
      continue
    }
    n.from = m
    n.sub = nil
    sub = find_module(p, u, m.name + "." + n.name)
    if sub.k != "lost" {
      n.sub = sub
      u.modules[given_name(n)] = sub
    }
    if is_library(m) {
      want(p, m.unit, n.name)
    }
  }
}

# The name that a name in an import statement gives.
fn given_name(n) {
  if n.id != nil {
    return n.id
  }
  return split(n.name, ".")[1]
}

# The names that "from m import *" gives, or nil when nobody knows.
fn names_given(m) {
  if m.k == "own" {
    return modules.given(m.name)
  }
  if is_library(m) {
    return public_names(m.unit)
  }
  if m.k != "unit" or m.unit.w == nil {
    return nil
  }
  return names.given(m.unit.w)
}

fn find_module(p, u, name) {
  if name == "__main__" {
    p.mods[name] = p.main
    u.needs[name] = p.main.unit
    return p.main
  }
  if has(modules.SHOWN, name) and not has(p.mods, name) {
    # Another name for a module of the library.
    other = modules.SHOWN[name]
    if other == "posixpath" and p.windows {
      other = "ntpath"
    }
    m = find_module(p, u, other)
    if is_library(m) and is_library(p.mods[before_last(name)]) {
      p.mods[name] = m
      return m
    }
  }
  # Files of the library that only the library itself knows are not those that
  # a program may have under the same names.
  key = name
  if starts_with(name, "_") and (u.library or split(name, ".")[1] == "_eval") {
    key = "." + name
  }
  if has(p.mods, key) {
    m = p.mods[key]
  } else {
    m = look_for(p, key)
    if m.k != "lost" {
      p.mods[key] = m
    }
  }
  if m.k == "unit" {
    if m.unit == nil and is_library(m) {
      read_library(p, m)
    } else if m.unit == nil {
      s = source.new_state(m.path, m.path)
      s.speak = u.s.speak
      s.tell = u.s.tell
      # As it is now: this file comes to it soon.
      s.within = p.open[1..len(p.open)]
      read_unit(p, m, s, read_text(m.path))
    }
    # What this file needs, that needs too.
    u.needs[key] = m.unit
  }
  return m
}

fn look_for(p, name) {
  last = last_part(name)
  if starts_with(name, ".") {
    if name != "." + last {
      # These have no parts that are modules.
      return lost(name)
    }
    if has(modules.MODULES, last) {
      return {k: "own", name: last}
    }
    return in_library(look_in(p, p.library, last, last))
  }
  if not contains(name, ".") {
    m = lost(name)
    if not has(modules.FIRST, name) {
      m = look_in(p, p.folder, name, name)
    }
    if m.k == "lost" {
      if has(modules.MODULES, name) {
        return {k: "own", name: name}
      }
      return in_library(look_in(p, p.library, name, name))
    }
    return m
  }
  parent = p.mods[before_last(name)]
  if parent.k == "own" {
    if has(modules.MODULES, name) {
      return {k: "own", name: name}
    }
    if modules.has_parts(parent.name) {
      return lost(name)
    }
  } else if parent.folder != nil {
    m = look_in(p, parent.folder, last, name)
    if get(parent, "library", false) {
      return in_library(m)
    }
    return m
  }
  m = lost(name)
  m.text = "No module named '" + name + "'; '" + parent.name + "' is not a package"
  return m
}

fn in_library(m) {
  if m.k == "unit" {
    m.library = true
  }
  return m
}

fn lost(name) {
  text = "No module named '" + name + "'"
  if modules.is_standard(split(name, ".")[1]) {
    text += " (Osumium does not have this module of Python yet)"
  }
  return {k: "lost", name: name, error: "ModuleNotFoundError", text: text}
}

# The module `last` in a folder; `name` is its whole name.
fn look_in(p, folder, last, name) {
  start = folder + "/" + last
  if file_exists(start + "/__init__.py") {
    return {k: "unit", name: name, unit: nil, path: start + "/__init__.py", package: name, folder: start}
  }
  if file_exists(start + ".py") {
    package = ""
    if contains(name, ".") {
      package = before_last(name)
    }
    return {k: "unit", name: name, unit: nil, path: start + ".py", package: package, folder: nil}
  }
  if file_exists(start + "/.") {
    return {k: "folder", name: name, unit: nil, path: start, package: name, folder: start}
  }
  return lost(name)
}

# ------------------------------------------- modules that are written in Python

# A program gets only the part of them that it needs: the statements that give
# the names it uses, and what these use. All that such a module does is to give
# names, so nothing else is lost. The file is read when somebody wants a name.

fn is_library(m) {
  return get(m, "library", false)
}

# The library is different on Windows: `if _os.WINDOWS:` at the top of a file
# is decided here, and only what stands for this system is there.
fn for_this_system(p, stmts) {
  found = []
  for x in stmts {
    if x.k == "if" and x.c.k == "attr" and x.c.name == "WINDOWS" {
      if p.windows {
        found += x.body
      } else if x.els != nil {
        found += x.els
      }
    } else {
      push(found, x)
    }
  }
  return found
}

fn read_library(p, m) {
  s = source.new_state(m.path, m.path)
  u = {
    s: s, tree: parser.parse(s, read_text(m.path)), w: nil, name: m.name, path: m.path,
    package: m.package, library: true, mod: m, needs: {}, imports: [],
    # The statements that give a name, the names that somebody wants, and the
    # modules that names stand for.
    givers: {}, wanted: {}, modules: {}
  }
  m.unit = u
  s.number = len(p.units)
  push(p.units, u)
  body = []
  for x in for_this_system(p, u.tree.body) {
    if x.k in ["import", "from"] {
      # One statement for each name.
      for n in x.names {
        one = x + {}
        one.names = [n]
        push(body, one)
      }
    } else {
      push(body, x)
    }
  }
  u.tree.body = body
  others = []
  for x in body {
    x.is_kept = false
    found = names_from(x)
    for name in found {
      if not has(u.givers, name) {
        u.givers[name] = []
      }
      push(u.givers[name], x)
    }
    if found == [] {
      push(others, x)
    }
  }
  for x in others {
    keep(p, u, x)
  }
}

# The names that a statement of a module gives, when it does nothing else.
fn names_from(x) {
  if x.k == "def" or x.k == "class" {
    return [x.name]
  }
  if x.k == "import" or x.k == "from" {
    return map(x.names, given_name)
  }
  if x.k == "assign" {
    found = []
    for t in x.targets {
      if t.k == "attr" and t.e.k == "name" {
        # X.name = …: who wants X wants this too.
        push(found, t.e.id)
        continue
      }
      items = [t]
      if t.k == "tuple" {
        items = t.items
      }
      if not all(items, one => one.k == "name") {
        return []
      }
      found += map(items, one => one.id)
    }
    return found
  }
  return []
}

fn public_names(u) {
  for x in get(u.givers, "__all__", []) {
    return map(x.e.items, one => one.v)
  }
  return filter(keys(u.givers), name => not starts_with(name, "_"))
}

fn want_all(p, u) {
  for name in keys(u.givers) {
    want(p, u, name)
  }
}

fn want(p, u, name) {
  if not u.library or has(u.wanted, name) {
    return nil
  }
  u.wanted[name] = true
  for x in get(u.givers, name, []) {
    keep(p, u, x)
  }
}

fn keep(p, u, x) {
  if not x.is_kept {
    x.is_kept = true
    look_at(p, u, x, {})
  }
}

# Finds what a part of the tree of a file needs of these modules.
# `hidden` has the names that mean something else here: parameters.
fn look_at(p, u, x, hidden) {
  if type(x) == "list" {
    for one in x {
      look_at(p, u, one, hidden)
    }
    return nil
  }
  # A token, or no node at all.
  if type(x) != "map" or has(x, "end_line") {
    return nil
  }
  k = get(x, "k")
  if k == "name" or k == "attr" {
    if not u.library and (k == "attr" and x.name in OUTSIDE or k == "name" and x.id in OUTSIDE) {
      p.asks = true
    }
    m = module_of(p, u, x, hidden)
    if m != nil and is_library(m) {
      # Somebody gets the whole module.
      want_all(p, m.unit)
    } else if k == "attr" and module_of(p, u, x.e, hidden) == nil {
      say(p, x.name)
      look_at(p, u, x.e, hidden)
    } else if k == "name" and not u.library and x.id in BY_NAME {
      # Who knows which names it gets.
      p.whole = true
    }
    return nil
  }
  if k == "str" {
    say_text(p, u, x.v)
    return nil
  }
  if k == "expr" and x.e.k == "str" {
    # Only a description.
    return nil
  }
  if k == "class" and has(x, "f") {
    # case Point(x=0):
    for name in x.names {
      say(p, name)
    }
  } else if k == "class" {
    if is_protocol(x) {
      # Whether a value fits is asked with the names of its methods.
      for y in x.body {
        if y.k == "def" {
          p.texts[y.name] = true
        }
      }
    }
    if u.library {
      look_at_class(p, u, x, hidden)
      return nil
    }
  } else if k == "def" and not u.library {
    # What a class of the program has under this name can be asked for.
    say(p, x.name)
    if is_abstract(x) {
      p.texts[x.name] = true
    }
  } else if k == "call" and not u.library {
    if encodings.is_open(x) {
      p.open_encoding = true
    }
    f = last_name(x.f)
    if f in ["attrgetter", "methodcaller"] and not all(x.args, y => y.k == "str") {
      p.whole = true
    } else if f in GETTERS and x.f.k == "name" and len(x.args) > 1 and x.args[2].k == "str" {
      for key, part in x {
        if key != "f" {
          look_at(p, u, part, hidden)
        }
      }
      return nil
    }
  }
  if k == "import" or k == "from" {
    # Those of the program itself were looked at before.
    if u.library and k == "import" {
      import_statement(p, u, x)
    } else if u.library {
      from_statement(p, u, x)
    }
    return nil
  }
  for key, part in x {
    if key == "body" and (k == "def" or k == "lambda") {
      look_at(p, u, part, with_parameters(x.params, hidden))
    } else {
      look_at(p, u, part, hidden)
    }
  }
}

# ---------------------------------------------------------------- methods

# The methods of a class of the library are only taken in when some part of
# the program writes their names; what is not taken in does not have to be
# compiled each time. The class keeps the names of the others, so that the
# runtime can say what happened should it need one of them after all.

# These find attributes by names that can be made while the program runs.
# What gives a program words that are not written in it.
let OUTSIDE = ["argv", "environ", "getenv", "input", "stdin"]
let GETTERS = ["getattr", "hasattr", "setattr", "delattr"]
let BY_NAME = GETTERS + ["dir", "vars", "globals", "locals"]
# The runtime itself calls these.
let ALWAYS = ["close", "flush", "get", "group", "keys", "readline", "send", "throw", "write"]

fn last_name(x) {
  if x.k == "name" {
    return x.id
  }
  if x.k == "attr" {
    return x.name
  }
  return ""
}

fn is_optional(x) {
  if x.k != "def" or starts_with(x.name, "__") or x.name in ALWAYS {
    return false
  }
  if starts_with(x.name, "_") and ends_with(x.name, "_") {
    return false
  }
  return not is_abstract(x)
}

# Python says what a class still has to have. It looks for these by their
# names.
fn is_abstract(x) {
  return any(get(x, "marks", []), y => ends_with(last_name(y), "abstractmethod"))
}

fn is_protocol(x) {
  return any(x.bases, y => last_name(y) == "Protocol" or y.k == "index" and last_name(y.e) == "Protocol")
}

fn say(p, name) {
  if not has(p.said, name) {
    p.said[name] = true
    for one in get(p.waiting, name, []) {
      push(p.turn, one)
    }
    p.waiting[name] = []
  }
}

# The names in a text: getattr(x, "year"), attrgetter("a.b"), "\{0.year}".
fn say_text(p, u, text) {
  encodings.note(p, text)
  if len(text) > 2000 {
    return nil
  }
  if is_dotted(text) {
    for name in split(text, ".") {
      say(p, name)
      p.texts[name] = true
    }
  } else if not u.library and contains(text, "\{") {
    for part in split(text, ".")[2..-1] {
      n = 1
      while n <= len(part) and is_dotted(part[n]) {
        n += 1
      }
      say(p, part[1..n - 1])
      p.texts[part[1..n - 1]] = true
    }
  }
}

fn is_dotted(text) {
  for c in chars(text) {
    n = code_point(c)
    if not (n >= 97 and n <= 122 or n >= 65 and n <= 90 or n >= 48 and n <= 57 or n == 95 or n == 46 or n > 127) {
      return false
    }
  }
  return true
}

fn look_at_class(p, u, x, hidden) {
  for key, part in x {
    if key != "body" {
      look_at(p, u, part, hidden)
    }
  }
  push(p.classes, x)
  for y in x.body {
    if is_optional(y) {
      y.is_in = false
      one = {u: u, x: y, hidden: hidden}
      if has(p.said, y.name) {
        push(p.turn, one)
      } else {
        if not has(p.waiting, y.name) {
          p.waiting[y.name] = []
        }
        push(p.waiting[y.name], one)
      }
    } else {
      if y.k == "def" and is_abstract(y) {
        # A class that has a method for it is not abstract any more.
        p.texts[y.name] = true
        say(p, y.name)
      }
      say_names(p, y)
      look_at(p, u, y, hidden)
    }
  }
}

# What stands in a class outside of its functions can mean these by their
# names alone: __radd__ = add.
fn say_names(p, x) {
  if type(x) == "list" {
    for one in x {
      say_names(p, one)
    }
  } else if type(x) == "map" and not has(x, "end_line") {
    if get(x, "k") == "name" {
      say(p, x.id)
    }
    for key, part in x {
      if key != "body" {
        say_names(p, part)
      }
    }
  }
}

# Now everything is read that the program surely needs.
fn choose_methods(p) {
  if p.classes == [] {
    return nil
  }
  while true {
    if p.whole {
      for name in keys(p.waiting) {
        say(p, name)
      }
    }
    if p.turn == [] {
      break
    }
    turn = p.turn
    p.turn = []
    for one in turn {
      one.x.is_in = true
      say_names(p, one.x.marks)
      look_at(p, one.u, one.x, one.hidden)
    }
  }
  for x in p.classes {
    out = filter(x.body, y => not get(y, "is_in", true))
    if out != [] {
      x.body = filter(x.body, y => get(y, "is_in", true))
      push(x.body, {
        k: "assign", a: x.a, z: x.a, targets: [{k: "name", a: x.a, z: x.a, id: "__left_out__"}],
        e: {k: "tuple", a: x.a, z: x.a, items: map(out, y => {k: "str", a: x.a, z: x.a, v: y.name})}
      })
    }
  }
}

fn with_parameters(params, hidden) {
  all = {}
  for name in keys(hidden) {
    all[name] = true
  }
  for x in params.plain + params.named + [params.rest, params.others] {
    if x != nil {
      all[x.name] = true
    }
  }
  return all
}

# The module that an expression stands for, or nil. What it goes through is
# wanted.
fn module_of(p, u, e, hidden) {
  if e.k == "name" {
    if has(hidden, e.id) {
      return nil
    }
    want(p, u, e.id)
    return get(u.modules, e.id)
  }
  if e.k != "attr" {
    return nil
  }
  m = module_of(p, u, e.e, hidden)
  if m == nil {
    return nil
  }
  if is_library(m) {
    want(p, m.unit, e.name)
    if has(m.unit.modules, e.name) {
      return m.unit.modules[e.name]
    }
  }
  return get(p.mods, m.name + "." + e.name)
}
