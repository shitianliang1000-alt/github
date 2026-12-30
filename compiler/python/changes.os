# Names that a program changes from outside of the file they belong to:
#
#     builtins.input = …     helper.rate = …     patch("helper.rate", …)
#
# The compiler knows what most names mean and calls their functions
# directly; those that are found here are looked up while the program runs.

# What a text or a number does not say: super() and so on belong to the place
# where they are written.
let FIXED = ["super", "globals", "locals", "vars", "dir", "eval", "exec", "compile", "__import__", "breakpoint"]

# What patch("json.dumps") needs of a file of the library, although nothing
# else may use it: [{m, name}].
fn wanted_by(p, texts) {
  found = []
  for text in texts {
    parts = split(text, ".")
    n = len(parts) - 1
    while n > 0 {
      m = get(p.mods, join(parts[1..n], "."))
      if m != nil {
        if m.k == "unit" {
          push(found, {m: m, name: parts[n + 1]})
        }
        break
      }
      n -= 1
    }
  }
  return found
}

# {names, everything}: the names, and whether there can be others that nobody
# sees. p is what program.os has read.
fn made_by(p) {
  found = {names: {}, everything: false}
  tests = has(p.mods, "unittest.mock")
  for u in p.units {
    if not u.library {
      # Something that is no name of a module here can be a module too.
      loose = tests or has(u.w.reads, "modules") or any(values(u.modules), m => m.k == "own" and m.name == "builtins")
      for x in u.w.changes {
        if loose or is_module(u, x.e) {
          if x.name == nil {
            found.everything = true
          } else {
            found.names[x.name] = true
          }
        }
      }
      if tests {
        for text in u.patches {
          name = last_name(text)
          if name != "" {
            found.names[name] = true
          }
        }
      }
    }
  }
  if found.everything {
    for name in keys(p.texts) {
      found.names[name] = true
    }
  }
  return found
}

# Whether an expression surely stands for a module.
fn is_module(u, e) {
  if e.k == "name" {
    return has(u.modules, e.id)
  }
  if e.k == "attr" {
    return is_module(u, e.e)
  }
  if e.k == "index" {
    return e.e.k == "attr" and e.e.name == "modules"
  }
  if e.k == "call" {
    return e.f.k == "attr" and e.f.name == "import_module"
  }
  return false
}

# "rate" for "helper.rate" and ".rate", or "" for texts that name nothing.
fn last_name(text) {
  if len(text) > 200 {
    return ""
  }
  name = split(text, ".")[-1]
  if name == "" {
    return ""
  }
  for c in chars(name) {
    n = code_point(c)
    if not (n >= 97 and n <= 122 or n >= 65 and n <= 90 or n >= 48 and n <= 57 or n == 95 or n > 127) {
      return ""
    }
  }
  return name
}

# All texts of a file that uses unittest.mock, also the parts of those with f
# in front, and the names in patch.multiple(helper, rate=…). This is asked
# before anything else is done with the tree.
fn texts_of(u) {
  found = []
  for x in u.imports {
    if x.k == "from" and contains(x.module, "mock") or any(x.names, n => contains(n.name, "mock")) {
      collect(u.tree.body, found)
      break
    }
  }
  return found
}

fn collect(x, found) {
  if type(x) == "list" {
    for one in x {
      collect(one, found)
    }
  } else if type(x) == "map" and not has(x, "end_line") {
    k = get(x, "k")
    if k == "str" {
      push(found, x.v)
      return nil
    }
    if k == "call" {
      if x.f.k == "attr" and x.f.name == "multiple" {
        for y in x.kws {
          if y.name != nil {
            push(found, y.name)
          }
        }
      }
    }
    for key, part in x {
      if not (key in ["steps", "from", "sub"]) {
        collect(part, found)
      }
    }
  }
}
