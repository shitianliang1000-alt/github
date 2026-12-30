# raw
# The modules that a program imports. A file of the program runs when it is
# imported for the first time.
#
# MODULE (kinds.os): +8 its name, +16 the dict of its variables, +24 all
# names that it can have (a text with spaces between them) or 0 (1 for a file
# of the program with the name of one of Python's own modules), +32 the
# place in the table of the function with its statements or 0, +40 its state,
# +48 the path of its file or 0, +56 the package that it is in or 0.

import "../core"
import "calls"
import "dicts"
import "errors"
import "kinds"
import "lists"
import "signals"
import "texts"
import "trace"
import "types"

let NOT_YET = 0
let RUNNING = 1
let DONE = 2
# Not by an import statement.
let MADE = 3

# All modules of the program: a tuple, or 0.
var ALL = 0
# sys.modules, when the program has it, and the module sys.
var LOADED = 0

# x: int in a file: __annotations__ of its variables has it.
fn annotate(dict, name, type) {
  d = dicts.get_name(dict, "__annotations__")
  if d == kinds.MISSING {
    d = dicts.new()
    dicts.set_name(dict, "__annotations__", d)
  }
  dicts.set_name(d, name, type)
}

# types.ModuleType("name")
fn b_module(name, doc) {
  if not texts.is_text(types.inside(name)) {
    errors.fail_for("module() argument 'name' must be str, not ", name, "")
  }
  if doc == kinds.MISSING {
    doc = kinds.NONE
  }
  d = dicts.new()
  dicts.set_name(d, "__name__", name)
  dicts.set_name(d, "__doc__", doc)
  dicts.set_name(d, "__package__", kinds.NONE)
  dicts.set_name(d, "__loader__", kinds.NONE)
  dicts.set_name(d, "__spec__", kinds.NONE)
  m = core.alloc(64)
  mem_fill(m, 0, 64)
  store(m, kinds.MODULE)
  store(m + 8, types.inside(name))
  store(m + 16, d)
  store(m + 40, MADE)
  return m
}

# import m
fn run(m) {
  if load(m + 40) != NOT_YET {
    return 0
  }
  store(m + 40, RUNNING)
  if LOADED != 0 {
    dicts.set(LOADED, load(m + 8), m)
  }
  place = load(m + 32)
  if place != 0 {
    # Other threads need the whole module, too.
    signals.HOLD = signals.HOLD + 1
    try {
      call_table(place)
    } catch e {
      signals.HOLD = signals.HOLD - 1
      store(m + 40, NOT_YET)
      if LOADED != 0 {
        dicts.d_pop(LOADED, load(m + 8), kinds.NONE)
      }
      throw e
    }
    signals.HOLD = signals.HOLD - 1
  }
  store(m + 40, DONE)
  around = load(m + 56)
  if around != 0 {
    dicts.set_name(load(around + 16), last_part(load(m + 8)), m)
  }
}

# What is after the last point of a name.
fn last_part(name) {
  n = texts.size(name)
  i = n
  while i > 0 {
    if texts.at(name, i - 1) == 46 {
      return types.intern(texts.plain(texts.part(name, i, n - i)))
    }
    i -= 1
  }
  return name
}

# There is no such module.
fn lost(text, name, type) {
  e = errors.make(type, errors.tuple1(text))
  if name != 0 {
    store(errors.record_of(e) + 56, name)
  }
  errors.raise(e)
}

# from m import name: part is the module m.name, if there is one, or 0.
fn get(m, name, part) {
  v = types.get_or(m, name)
  if v != kinds.MISSING {
    return v
  }
  if part != 0 {
    run(part)
    return part
  }
  sb = core.sb_new()
  texts.add(sb, "cannot import name '")
  texts.add(sb, name)
  texts.add(sb, "' from ")
  path = load(m + 48)
  is_near = next_to_main(m)
  if load(m + 40) == RUNNING and not is_near {
    texts.add(sb, "partially initialized module ")
  }
  texts.add(sb, "'")
  texts.add(sb, load(m + 8))
  texts.add(sb, "' (")
  if is_near and (load(m + 40) == RUNNING or load(m + 24) == 1) {
    add_advice(sb, m)
  } else {
    if load(m + 40) == RUNNING {
      texts.add(sb, "most likely due to a circular import) (")
    }
    if path != 0 and load(m + 32) != 0 {
      texts.add(sb, path)
    } else {
      texts.add(sb, "unknown location")
    }
  }
  texts.add(sb, ")")
  e = errors.make(kinds.IMPORT_ERROR, errors.tuple1(texts.done(sb)))
  r = errors.record_of(e)
  store(r + 56, load(m + 8))
  if path != 0 {
    store(r + 64, path)
  }
  store(r + 72, name)
  errors.raise(e)
}

# What a message says of a file next to the main one that may hide another
# module.
fn add_advice(sb, m) {
  texts.add(sb, "consider renaming '")
  texts.add(sb, load(m + 48))
  if load(m + 24) == 1 {
    texts.add(sb, "' since it has the same name as the standard library module named '")
    texts.add(sb, load(m + 8))
    texts.add(sb, "' and prevents importing that standard library module")
  } else {
    texts.add(sb, "' if it has the same name as a library you intended to import")
  }
}

# Whether a module is a file (or a package) in the folder of the file that
# was started.
fn next_to_main(m) {
  path = load(m + 48)
  if path == 0 or load(m + 32) == 0 {
    return false
  }
  a = last_slash(path, texts.size(path))
  if texts.size(path) - a == 12 {
    # A package: …/__init__.py
    if texts.equal(texts.part(path, a + 1, 11), "__init__.py") {
      a = last_slash(path, a)
    }
  }
  main = trace.main_path()
  b = last_slash(main, texts.size(main))
  if a != b {
    return false
  }
  return texts.equal(texts.part(path, 0, a), texts.part(main, 0, b))
}

# Where the last / before the character n is, or -1.
fn last_slash(t, n) {
  i = n - 1
  while i >= 0 {
    if texts.at(t, i) == 47 {
      return i
    }
    i -= 1
  }
  return i
}

# m.name when there is no such name
fn no_name(m, name) {
  sb = core.sb_new()
  is_running = load(m + 40) == RUNNING
  is_near = next_to_main(m)
  if is_running and not is_near {
    texts.add(sb, "partially initialized ")
  }
  texts.add(sb, "module '")
  texts.add(sb, load(m + 8))
  if is_running and not is_near and load(m + 48) != 0 {
    texts.add(sb, "' from '")
    texts.add(sb, load(m + 48))
  }
  texts.add(sb, "' has no attribute '")
  texts.add(sb, name)
  texts.add(sb, "'")
  if is_near and (is_running or load(m + 24) == 1) {
    texts.add(sb, " (")
    add_advice(sb, m)
    texts.add(sb, ")")
  } else if is_running {
    texts.add(sb, " (most likely due to a circular import)")
  }
  types.fail_attribute(texts.done(sb), m, name)
}

# The same for "from m import *": MISSING if there is no such name.
fn if_there(m, name) {
  return types.get_or(m, name)
}

# sys.modules
fn loaded() {
  if LOADED == 0 {
    LOADED = dicts.new()
    if ALL != 0 {
      for i in 0..<load32(ALL + 4) {
        m = load(ALL + 8 + 8 * i)
        if load(m + 40) == DONE {
          dicts.set(LOADED, load(m + 8), m)
        }
      }
    }
  }
  return LOADED
}

# The module with this name that the program imports, or 0.
fn find(name) {
  if ALL != 0 {
    for i in 0..<load32(ALL + 4) {
      m = load(ALL + 8 + 8 * i)
      if texts.equal(load(m + 8), name) {
        return m
      }
    }
  }
  return 0
}


