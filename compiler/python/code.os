# Makes the code of a program written in Python: WebAssembly instructions,
# which ../gen.os puts together to a module and ../native.os turns into
# machine code.
#
# Values are what the runtime says (../../runtime/python/kinds.os): whole
# numbers of up to 62 bits are 2n + 1, None, False and True are 0, 2 and 4,
# and everything else is an address. Where two whole numbers of that kind
# are added, compared and so on, the code does it right there; everything
# else is a call of the runtime.
#
# A function has one WebAssembly parameter for each of its parameters, in
# the order of runtime/python/calls.os: the plain ones, those only given by
# name, the tuple of *args and the dict of **kwargs. While it runs it has a
# record of 8 bytes in the runtime's list of frames (errors.os): what is
# known about the function, and the number of the place in the program that
# runs now, from which tracebacks are made. That number is stored only when
# something is called that may go wrong.
#
# A variable is one of WebAssembly's local variables. One that functions
# inside use too is in a cell (an object with one value); the variables of a
# file are entries of its dict, at addresses that are known here.
#
# What each kind of node is, is written in parser.os, and what names.os
# finds out about variables in names.os.

import "../gen"
import "../native"
import "../permissions"
import "../wasm"
import "changes"
import "data"
import "encodings"
import "library"
import "modules"
import "names"

let NONE = 0
let FALSE = 2
let TRUE = 4
let MISSING = 6
# loops.GIVEN: what an asynchronous generator returns for a yield.
let GIVEN = 8
# The files of the runtime.
let RUNTIME = [
  "arith", "begin", "bytes", "calls", "charsets", "classes", "codecs", "contexts",
  "dicts", "errors", "fields", "files", "format", "functions", "generics",
  "imports", "kinds", "letters", "lists", "loops", "methods", "ops", "patterns", "sets",
  "show", "signals", "strings", "suggest", "texts", "trace", "types", "waiting"
]
# Operators and the functions that do them.
let OPERATORS = {
  "+": "add", "-": "sub", "*": "mul", "/": "div", "//": "floor", "%": "modulo",
  "**": "power", "@": "matmul", "<<": "left", ">>": "right", "&": "both",
  "|": "either", "^": "differ"
}
let NUMBERS_OF = {
  "+": 0, "-": 1, "*": 2, "/": 3, "//": 4, "%": 5, "**": 6, "@": 7,
  "<<": 8, ">>": 9, "&": 10, "|": 11, "^": 12
}
let COMPARE = {"==": "eq", "!=": "ne", "<": "lt", "<=": "le", ">": "gt", ">=": "ge"}
let COMPARE_NUMBER = {"==": 0, "!=": 1, "<": 2, "<=": 3, ">": 4, ">=": 5}

# ---------------------------------------------------------------- the whole program

# What there is before anything of the program is looked at: the runtime.
# `own` are the names of the modules of Python itself that it needs.
fn new_state(units, own, runtime_dir, as_native) {
  c = gen.new_program(runtime_dir, as_native)
  c.needs = permissions.everything()
  c.collects = true
  c.threads = not as_native and "_threads" in own
  gen.more_host(c)
  for name in RUNTIME {
    c.ids[gen.join_path(runtime_dir, "python/" + name + ".os")] = "py." + name
  }
  for name in modules.all_files() {
    c.ids[gen.join_path(runtime_dir, "python/modules/" + name + ".os")] = "py.m_" + name
  }
  g = {
    c: c, units: units, module: nil, types_at: 0, type_numbers: data.type_numbers(),
    # Constants that are in memory already.
    odd_texts: {}, points: {}, tuples: {}, ellipsis: nil, not_implemented: nil,
    functions: {}, attributes: {}, used_things: {}, things: [],
    # Functions of the program that are used as values: they need more.
    values: [], filled: 0, last_site: 0, places: [], all_names: false,
    # Whether variables of files may change in ways that nobody sees, and
    # the names of attributes that the program changes.
    dynamic: false, sets: {},
    # Those of modules that other files or tests change (changes.os).
    changed: {},
    # Whether the program has functions with `async`.
    waits: any(units, u => get(u.s, "has_async", false)),
    # The names of attributes that it reads.
    reads: {},
    # The functions that make objects of the types that the program names.
    made_by: {},
    # The modules of Python itself: {name, wanted, addr, at, values}, and
    # the types that come with them.
    own: {}, types: [],
    # The objects that stand for modules: {addr, m} each.
    module_objects: [], written: 0, mods: {},
    # The names in texts of the program, and whether it asks for names that
    # are not written in it.
    texts: {}, whole: false
  }
  begin = gen.load(c, gen.join_path(runtime_dir, "python/begin.os"), "py.begin")
  for name in RUNTIME {
    gen.load(c, gen.join_path(runtime_dir, "python/" + name + ".os"), nil)
  }
  for name in own {
    g.own[name] = {name: name, wanted: {}, addr: nil, dict: nil, at: {}, values: {}}
    for file in modules.files_of(name) {
      gen.load(c, gen.join_path(runtime_dir, "python/modules/" + file + ".os"), nil)
    }
    for t in modules.types_of(name) {
      push(g.types, t)
    }
  }
  # Some of C's library is used here too; it asks the system in its own way.
  start = get(c.modules, gen.join_path(runtime_dir, "c/start.os"), {links: {}})
  if as_native {
    start.links.linux = gen.join_path(runtime_dir, "linux.os")
  } else {
    host = gen.join_path(runtime_dir, "host.os")
    gen.load(c, host, "host")
    begin.links.host = host
    start.links.host = host
  }
  if c.collects {
    heap = gen.join_path(runtime_dir, "heap.os")
    gen.load(c, heap, "heap")
    for m in c.order {
      if m.raw {
        m.links.heap = heap
        m.links.linux = gen.join_path(runtime_dir, "linux.os")
      }
    }
  }
  c.runtime = false
  gen.tell_files(c)
  g.module = {
    path: "", id: "python", file: 0, stmts: [], init: nil, raw: false,
    state: g, imports: [], runtime: false, maker: make, scope: nil,
    bound: {}, mentions: [], members: [], words: {}, aliases: {}, module_uses: [],
    as_map: false, as_value: nil, fns: {}, vars: {}, consts: {}, links: {},
    floats: {}, lanes: 2, wider: []
  }
  # The types come first in memory: they are made when the program starts.
  g.types_at = 64
  c.data_base = g.types_at + data.TYPE_SIZE * data.MANY_TYPES
  data.set_global(g, "py.types.BASE", g.types_at)
  # Place 0 in the table is for no function.
  none = gen.runtime_function(c, c.too_deep)
  gen.place_of(c, none)
  push(c.table, none)
  data.use_special_names(g)
  return g
}

# For tests: makes the code of every function of the runtime, except of
# those in the list left_out.
fn try_runtime(runtime_dir, as_native, left_out) {
  c = new_state([], keys(modules.MODULES), runtime_dir, as_native).c
  for name in keys(c.named) {
    if starts_with(name, "py.") and not (name in left_out) {
      gen.place_of(c, c.named[name])
    }
  }
  drain(c)
}

# The program's bytes: a WebAssembly module, or with as_native an
# executable. `units` are its files, the main one first, and `mods` the
# modules that they import, as program.os makes them.
# p is what program.read_program gives.
fn compile(p, runtime_dir, as_native) {
  units = p.units
  own = own_modules(units)
  if not ("builtins" in own) and any(keys(p.changed.names), x => has(p.known, x)) {
    push(own, "builtins")
  }
  g = new_state(units, own, runtime_dir, as_native)
  g.mods = p.mods
  g.changed = p.changed.names
  g.sets += p.changed.names
  g.dynamic = p.changed.everything
  g.texts = p.texts
  g.whole = p.whole
  encodings.write(g, p, runtime_dir)
  c = g.c
  for u in units {
    look_for_changes(g, u)
  }
  for u in units {
    if has(u.w.reads, "modules") and has(u.w.reads, "__dict__") and u.name != "unittest.mock" {
      # sys.modules[name].__dict__ has the variables of a file. (What the
      # tests of the program change is known: changes.os.)
      g.dynamic = true
    }
  }
  for u in units {
    prepare_unit(g, u)
  }
  for m in values(g.own) {
    prepare_own(g, m)
  }
  if len(keys(g.changed)) > 0 and has(g.own, "builtins") {
    data.set_global(g, "py.errors.BUILTINS", g.own["builtins"].dict)
  }
  for u in units {
    look_for_sure(g, u)
  }
  if has(g.own, "sys") and has(g.reads, "modules") {
    # sys.modules has the program itself too.
    main = p.main
    gen.data_put(c, module_object(g, main) + 40, 2, 8)
  }
  start = gen.add_function(c, "(start)", 0, g.module, {k: "start", unit: units[1]})
  gen.place_of(c, start)
  # Its code is made last: then it is known which names modules have.
  pop(c.waiting)
  for i, u in units {
    u.number = i - 1
    make_unit(g, u)
  }
  write_modules(g)
  need_everywhere(g)
  make_waiting(g)
  while g.all_names {
    lacking = filter(values(g.own), m => not has(m, "has_all_names"))
    if len(lacking) == 0 {
      break
    }
    for m in lacking {
      m.has_all_names = true
      add_other_names(g, m)
    }
    write_modules(g)
    make_waiting(g)
  }
  gen.make_code(c, start)
  make_waiting(g)
  write_tables(g)
  return gen.finish(c, start)
}

# Makes the code of all functions that something uses, and what the functions
# need that are used as values.
fn make_waiting(g) {
  drain(g.c)
  while g.filled < len(g.values) or len(g.c.waiting) > 0 {
    while g.filled < len(g.values) {
      g.filled += 1
      fill_entries(g, g.values[g.filled])
    }
    drain(g.c)
  }
}

fn drain(c) {
  while len(c.waiting) > 0 {
    gen.make_code(c, pop(c.waiting))
  }
}

fn look_for_changes(g, u) {
  for name in keys(u.w.sets) {
    g.sets[name] = true
  }
  for name in keys(u.w.reads) {
    g.reads[name] = true
  }
  if u.w.top.dynamic {
    g.dynamic = true
  }
  for scope in u.w.scopes {
    for x in scope.uses {
      if x.name in ["globals", "locals", "vars", "exec", "eval"] {
        if x.n.v.k == "builtin" {
          g.dynamic = true
        }
      } else if has(g.changed, x.name) {
        # Another file, or a test, may put something else there.
        if x.n.v.k in ["builtin", "unknown"] and not (x.name in changes.FIXED) {
          x.n.v = {k: "unknown", name: x.name, changes: true}
        }
      }
    }
  }
}

# Gives the variables of a file their places, and looks which of them are
# sure to have a value when functions run.
fn prepare_unit(g, u) {
  c = g.c
  top = u.w.top
  u.top = top
  # Its places in the source, and functions whose code is still to be made.
  u.place_numbers = {}
  u.queue = []
  values = {
    __name__: data.text(g, u.name), __file__: data.text(g, u.path),
    __doc__: NONE, __spec__: NONE, __package__: NONE, __loader__: NONE
  }
  if u.name != "__main__" {
    values.__package__ = data.text(g, u.package)
  }
  if u.tree.doc != nil {
    values.__doc__ = data.text(g, u.tree.doc)
  }
  items = []
  for v in top.locals {
    push(items, {name: v.name, value: get(values, v.name, MISSING)})
  }
  for name in ["__name__", "__file__", "__doc__", "__spec__", "__package__", "__loader__"] {
    if not has(top.vars, name) {
      push(items, {name: name, value: values[name]})
    }
  }
  made = data.module_dict(g, items)
  u.at = made.at
  u.dict = gen.data_alloc(c, 40)
  gen.data_put(c, u.dict, data.K_DICT, 4)
  gen.data_put(c, u.dict + 8, made.count, 4)
  gen.data_put(c, u.dict + 12, made.room, 4)
  gen.data_put(c, u.dict + 16, made.entries, 8)
  gen.data_put(c, u.dict + 36, data.IS_MODULE, 4)
  for v in top.locals {
    v.at = made.at[v.name]
    v.sure = has(values, v.name)
  }
  for scope in u.w.scopes {
    scope.unit = u
  }
}

# The statements at the start of a file that cannot run any function of the
# program: what they give a value to has one when a function runs. A name
# that gets a constant and nothing else is that constant.
fn look_for_sure(g, u) {
  for s in u.tree.body {
    if s.k == "def" {
      if len(s.marks) > 0 or not quiet_function(g, s) {
        return nil
      }
      make_sure(u, s)
    } else if s.k == "class" {
      if not quiet_class(g, u, s) {
        return nil
      }
      make_sure(u, s)
    } else if s.k == "assign" {
      if not quiet(s.e) {
        return nil
      }
      for t in s.targets {
        if t.k != "name" {
          return nil
        }
      }
      for t in s.targets {
        make_sure(u, t)
        if t.v.k == "module" and t.v.binds == 1 and not t.v.dropped and not g.dynamic and not has(g.sets, t.v.name) {
          t.v.value = data.constant(g, s.e)
          if s.e.k == "int" {
            t.v.number = s.e
          }
        }
      }
    } else if s.k == "import" {
      for x in s.names {
        if any(x.steps, m => leads_back(u, m)) {
          return nil
        }
      }
      for x in s.names {
        make_sure(u, x)
      }
    } else if s.k == "from" {
      if not get(s, "future", false) {
        if any(s.steps, m => leads_back(u, m)) {
          return nil
        }
        for x in s.names {
          if get(x, "sub") != nil {
            if leads_back(u, x.sub) {
              return nil
            }
          }
          if x.name != "*" {
            make_sure(u, x)
          } else {
            for n in x.into {
              make_sure(u, n)
            }
          }
        }
      }
    } else if s.k == "expr" {
      if s.e.k != "str" {
        return nil
      }
    } else if s.k != "pass" {
      return nil
    }
  }
}

# Whether the file of the module m needs the file u itself: then functions of
# u may run before its statements have.
fn leads_back(u, m) {
  if m.k != "unit" {
    return false
  }
  seen = {}
  rest = [m.unit]
  while len(rest) > 0 {
    x = pop(rest)
    if x.name == u.name or x.path == u.path {
      return true
    }
    for y in values(x.needs) {
      if not has(seen, y.name) {
        seen[y.name] = true
        push(rest, y)
      }
    }
  }
  return false
}

fn make_sure(u, n) {
  v = n.v
  if v.k == "module" and not v.dropped {
    v.sure = true
  }
}

fn quiet(e) {
  k = e.k
  if k == "int" or k == "str" or k == "float" or k == "const" or k == "bytes" or k == "imag" {
    return true
  }
  if k == "tuple" or k == "list" or k == "set" {
    return all(e.items, quiet)
  }
  if k == "dict" {
    return all(e.vs, quiet) and all(e.ks, x => x != nil and quiet(x))
  }
  if k == "un" {
    return quiet(e.e)
  }
  if k == "bin" {
    return e.l.k == "int" and e.r.k == "int" and not (e.op in ["/", "//", "%"])
  }
  return false
}

fn quiet_function(g, d) {
  for p in d.params.plain + d.params.named {
    if p.e != nil and not quiet(p.e) {
      return false
    }
  }
  return true
}

fn quiet_class(g, u, s) {
  if len(s.marks) > 0 or len(s.kws) > 0 {
    return false
  }
  for b in s.bases {
    if b.k != "name" {
      return false
    }
    if b.v.k == "module" {
      if not b.v.sure or b.v.def == nil or b.v.def.k != "class" {
        return false
      }
    } else if b.v.k != "builtin" {
      return false
    }
  }
  for x in s.body {
    if x.k == "def" {
      if len(x.marks) > 0 or not quiet_function(g, x) or x.name == "__init_subclass__" {
        return false
      }
    } else if x.k == "assign" {
      if not quiet(x.e) {
        return false
      }
    } else if x.k == "expr" {
      if x.e.k != "str" {
        return false
      }
    } else if x.k != "pass" {
      return false
    }
  }
  return true
}

# Makes the code of the file's statements and of all functions in it.
fn make_unit(g, u) {
  g.module.path = u.path
  u.main = gen.add_function(g.c, u.name + ".<module>", 0, g.module, u.top)
  use_function(g, u.top, u.main)
  while len(u.queue) > 0 {
    fr = pop(u.queue)
    gen.make_code(g.c, fr)
  }
}

fn use_function(g, scope, fr) {
  scope.fr = fr
  gen.place_of(g.c, fr)
  push(scope.unit.queue, fr)
}

# The WebAssembly function with the code of a scope.
fn function_of(g, scope) {
  if get(scope, "fr") == nil {
    n = 1
    if scope.k != "genexp" {
      n = len(names.all_params(scope.node.params))
    }
    use_function(g, scope, gen.add_function(g.c, scope.full, n, g.module, scope))
  }
  return scope.fr
}

# Functions that every program needs, whatever is in it: when they are there
# all texts of the program are known (types.OWN_TEXTS).
fn need_everywhere(g) {
  c = g.c
  gen.place_of(c, gen.runtime_function(c, c.too_deep))
  if c.native {
    for name in ["linux.start", "linux.finish", c.on_fault] {
      gen.place_of(c, gen.runtime_function(c, name))
    }
  } else {
    gen.place_of(c, gen.runtime_function(c, "core.rt_by_line"))
  }
}

# The code of one function: gen.os asks for it.
fn make(c, fr) {
  g = fr.module.state
  def = fr.def
  if def.k == "few" {
    data.make_few(new_code(g, fr, nil), def, fr.nparams)
  } else if def.k == "all" {
    data.make_all(new_code(g, fr, nil), def)
  } else if def.k == "start" {
    make_start(g, fr, def.unit)
  } else if def.k == "defaults" {
    make_defaults(g, fr, def.scope)
  } else if def.k == "slots" {
    make_slots(g, fr, def.scope)
  } else if def.k == "steps" {
    make_steps(g, fr, def.scope)
  } else if is_generator(def) {
    make_generator(g, fr, def)
  } else {
    make_scope(g, fr, def)
  }
}

fn new_code(g, fr, scope) {
  f = gen.new_fn(g.c, fr, nil)
  f.g = g
  f.s = scope
  f.u = nil
  if scope != nil {
    f.u = scope.unit
  }
  # Where the record of the frame is, the values of what is returned, the
  # cells of variables from functions around this one, the statements that
  # code is in now (loops and try), and the class whose statements it is.
  f.fp = 0
  f.result = 0
  f.cells = {}
  f.around = []
  f.labels = 0
  f.ns = nil
  # The exception that is being dealt with when the function starts.
  f.entry = nil
  # In generators: the place with the number of the yield to go on at,
  # whether this code may be on the way there, the places that are kept while
  # it waits, how many there are at most, and the number of the next yield.
  f.target = nil
  f.later = false
  f.pending = false
  f.saved = []
  f.most_saved = 0
  f.next_label = 1
  # Whether numbers are worked out right here: not in code that runs once.
  f.often = scope != nil and scope.k != "module"
  return f
}

fn make_start(g, fr, u) {
  f = new_code(g, fr, nil)
  gen.call_rt(f, "py.begin.begin")
  gen.op(f, wasm.DROP)
  # What the modules have that is made now.
  for m in values(g.own) {
    for name in keys(m.at) {
      what = modules.item(m.name, name)
      if type(what) == "map" {
        if has(what, "made") {
          gen.i64c(f, m.at[name])
          gen.op(f, wasm.WRAP)
          gen.call_rt(f, "py." + what.made)
          gen.memory_at(f, wasm.STORE, 3, 0)
        }
      }
    }
  }
  gen.i64c(f, data.place_in_table(g, u.main))
  gen.call_rt(f, "py.begin.run")
}

# ---------------------------------------------------------------- tables for the runtime

fn write_tables(g) {
  c = g.c
  write_modules(g)
  if len(g.module_objects) > 0 {
    data.set_global(g, "py.imports.ALL", data.tuple(g, map(g.module_objects, x => x.addr)))
  }
  # The types.
  names_at = gen.data_alloc(c, 40 * data.MANY_TYPES)
  for i, row in library.TYPES {
    write_type(g, names_at + 40 * (i - 1), row)
  }
  for t in g.types {
    write_type(g, names_at + 40 * t.number, t.row)
  }
  data.set_global(g, "py.types.NAMES", names_at)
  things = gen.data_alloc(c, 24 * len(g.things))
  for i, x in g.things {
    p = things + 24 * (i - 1)
    gen.data_put(c, p, x[1], 8)
    gen.data_put(c, p + 8, x[2], 8)
    gen.data_put(c, p + 16, x[3], 8)
  }
  data.set_global(g, "py.types.THINGS", things)
  data.set_global(g, "py.types.MANY_THINGS", len(g.things))
  data.set_global(g, "py.calls.SITES", g.last_site)

  # The places in the files.
  places = gen.data_alloc(c, 20 * (len(g.places) + 1))
  p = places
  for x in g.places {
    p += 20
    for j in 1..5 {
      gen.data_put(c, p + 4 * j - 4, x[j], 4)
    }
  }
  files = gen.data_alloc(c, 32 * len(g.units))
  for i, u in g.units {
    q = files + 32 * (i - 1)
    gen.data_put(c, q, data.text(g, u.path), 8)
    gen.data_put(c, q + 24, u.dict, 8)
    if u.library {
      continue
    }
    source = wasm.utf8(join(u.s.lines, "\n"))
    at = gen.data_alloc(c, len(source) + 1)
    for j, b in source {
      c.data[at - c.data_base + j] = b
    }
    gen.data_put(c, q + 8, at, 8)
    gen.data_put(c, q + 16, len(source), 8)
  }
  data.set_global(g, "py.trace.PLACES", places)
  data.set_global(g, "py.trace.FILES", files)
  data.set_global(g, "py.trace.BUILTINS", data.names_tuple(g, sorted(keys(library.known()))))
  write_suggestions(g)

  # All texts, so that equal ones that the program makes can be found.
  list = gen.data_alloc(c, 24)
  texts = values(c.texts) + values(g.odd_texts)
  at = gen.data_alloc(c, 8 * len(texts))
  n = 0
  for x in texts {
    if is_text(g, x) {
      gen.data_put(c, at + 8 * n, x, 8)
      n += 1
    }
  }
  gen.data_put(c, list, data.K_LIST, 4)
  gen.data_put(c, list + 4, n, 4)
  gen.data_put(c, list + 8, n, 4)
  gen.data_put(c, list + 16, at, 8)
  data.set_global(g, "py.types.OWN_TEXTS", list)
}

# Names that messages may ask "Did you mean" with: modules that the program
# uses without importing them, and all names of the types.
fn write_suggestions(g) {
  c = g.c
  missing = []
  if any(g.units, u => u.name == "_eval") {
    # The texts of eval can name any.
    missing = filter(split(modules.STANDARD, " "), x => x != "")
  }
  for u in g.units {
    for name in keys(u.w.unknown) {
      if modules.is_standard(name) and not (name in missing) {
        push(missing, name)
      }
    }
  }
  if len(missing) > 0 {
    data.set_global(g, "py.trace.MODULES", data.names_tuple(g, missing))
  }
  if len(keys(g.reads)) == 0 and not g.all_names {
    return nil
  }
  names_of = {}
  for name in keys(library.THINGS) {
    for x in library.things(name) {
      if x.how != "none" {
        for t in x.types {
          names_of[t] = get(names_of, t, "") + name + " "
        }
      }
    }
  }
  at = gen.data_alloc(c, 8 * data.MANY_TYPES)
  for t in keys(names_of) {
    gen.data_put(c, at + 8 * g.type_numbers[t], data.bytes(g, names_of[t]), 8)
  }
  for t in g.types {
    if len(keys(t.things)) > 0 {
      gen.data_put(c, at + 8 * t.number, data.bytes(g, join(keys(t.things), " ")), 8)
    }
  }
  data.set_global(g, "py.trace.ALL_NAMES", at)
}

# What the runtime needs to know about a type (types.os).
fn write_type(g, p, row) {
  c = g.c
  gen.data_put(c, p, data.text(g, row[1]), 8)
  gen.data_put(c, p + 8, row[2], 4)
  home = nil
  if contains(row[1], ".") {
    words = split(row[1], ".")
    home = join(words[1..len(words) - 1], ".")
  }
  if len(row) == 2 {
    gen.data_put(c, p + 12, library.ERROR, 4)
  } else {
    gen.data_put(c, p + 12, row[3], 4)
    gen.data_put(c, p + 16, row[4], 4)
    gen.data_put(c, p + 20, row[5], 4)
    if has(g.made_by, row[1]) {
      gen.data_put(c, p + 32, g.made_by[row[1]], 8)
    }
    if len(row) > 6 {
      home = row[7]
    }
  }
  if home != nil {
    gen.data_put(c, p + 24, data.text(g, home), 8)
  }
}

fn is_text(g, addr) {
  return g.c.data[addr - g.c.data_base + 1] == 1
}

# ---------------------------------------------------------------- functions

# What is known about a function of the program (calls.os).
fn info_of(g, scope) {
  if get(scope, "info") != nil {
    return scope.info
  }
  c = g.c
  info = gen.data_alloc(c, data.INFO_SIZE)
  scope.info = info
  gen.data_put(c, info + 40, data.text(g, scope.name), 8)
  gen.data_put(c, info + 48, data.text(g, scope.full), 8)
  gen.data_put(c, info + 112, data.text(g, scope.unit.name), 8)
  # Which of the files (trace.os) it is in.
  gen.data_put(c, info + 100, scope.unit.number, 4)
  if scope.k == "def" or scope.k == "lambda" {
    params = scope.node.params
    with_value = 0
    for p in params.plain {
      if p.e != nil {
        with_value += 1
      }
    }
    flags = 0
    if params.rest != nil {
      flags += data.REST
    }
    if params.others != nil {
      flags += data.OTHERS
    }
    if scope.yields {
      flags += data.GENERATOR
    }
    if scope.wait {
      flags += data.COROUTINE
    }
    all = names.all_params(params)
    gen.data_put(c, info + 56, len(params.plain) - with_value, 4)
    gen.data_put(c, info + 60, len(params.plain), 4)
    gen.data_put(c, info + 64, len(params.named), 4)
    gen.data_put(c, info + 68, flags, 4)
    gen.data_put(c, info + 72, params.before, 4)
    gen.data_put(c, info + 76, len(all), 4)
    gen.data_put(c, info + 80, data.names_tuple(g, map(all, p => p.name)), 8)
    doc = nil
    if scope.k == "def" {
      doc = scope.node.doc
    }
    if doc != nil {
      gen.data_put(c, info + 88, data.text(g, doc), 8)
    }
    line = scope.node.a.line
    if scope.k == "def" and len(scope.node.marks) > 0 {
      line = scope.node.marks[1].a.line
    }
    gen.data_put(c, info + 96, line, 4)
    others = filter(scope.locals, v => not v.param)
    gen.data_put(c, info + 104, data.names_tuple(g, map(all, p => p.name) + map(others, v => v.name)), 8)
  }
  return info
}

# The function is used as a value: what is known about it has the places of
# functions for calls with fewer arguments and so on.
fn use_as_value(g, scope) {
  info = info_of(g, scope)
  if not has(scope, "as_value") {
    scope.as_value = true
    push(g.values, scope)
  }
  return info
}

fn fill_entries(g, scope) {
  c = g.c
  info = scope.info
  params = scope.node.params
  fr = function_of(g, scope)
  easy = params.others == nil
  for p in params.named {
    if p.e == nil {
      easy = false
    }
  }
  needed = len(filter(params.plain, p => p.e == nil))
  plain = len(params.plain)
  most = plain
  if params.rest != nil {
    most = plain + 3
  }
  if easy {
    for n in needed..8 {
      if n <= most {
        target = fr
        if n != plain or len(params.named) > 0 or params.rest != nil {
          target = gen.add_function(c, scope.full + " (" + n + ")", n, g.module, {k: "defaults", scope: scope})
        }
        gen.data_put(c, info + 4 * n, data.place_in_table(g, target), 4)
      }
    }
  }
  all = gen.add_function(c, scope.full + " (all)", 1, g.module, {k: "slots", scope: scope})
  gen.data_put(c, info + 36, data.place_in_table(g, all), 4)
}

# A call with fewer arguments: the others come from the function object.
fn make_defaults(g, fr, scope) {
  f = new_code(g, fr, nil)
  params = scope.node.params
  plain = len(params.plain)
  n = fr.nparams
  with_value = len(filter(params.plain, p => p.e != nil))
  me = gen.new_local(f)
  gen.global_get(f, gen.global(g.c, "core.SELF"))
  gen.local_set(f, me)
  for i in 1..plain {
    if i <= n {
      gen.local_get(f, i - 1)
    } else {
      load_at(f, me, 16)
      gen.op(f, wasm.WRAP)
      gen.memory_at(f, wasm.LOAD, 3, 8 + 8 * (i - 1 - plain + with_value))
    }
  }
  for i, p in params.named {
    load_at(f, me, 24)
    gen.op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 8 * i)
  }
  if params.rest != nil {
    more = n - plain
    if more < 0 {
      more = 0
    }
    t = gen.new_local(f)
    gen.i64c(f, more)
    gen.call_rt(f, "py.errors.tuple")
    gen.local_set(f, t)
    for i in 1..more {
      gen.local_get(f, t)
      gen.op(f, wasm.WRAP)
      gen.local_get(f, plain + i - 1)
      gen.memory_at(f, wasm.STORE, 3, 8 * i)
    }
    gen.local_get(f, t)
  }
  gen.call(f, function_of(g, scope))
}

fn make_slots(g, fr, scope) {
  f = new_code(g, fr, nil)
  target = function_of(g, scope)
  for i in 0..<target.nparams {
    load_at(f, 0, 8 * i)
  }
  gen.call(f, target)
}

# The 64 bits at an address that is in a local variable, plus offset.
fn load_at(f, place, offset) {
  gen.local_get(f, place)
  gen.op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, offset)
}

fn make_scope(g, fr, scope) {
  f = new_code(g, fr, scope)
  node = scope.node
  # The cells of variables that belong to functions around this one.
  if len(scope.free) > 0 {
    me = gen.new_local(f)
    gen.global_get(f, gen.global(g.c, "core.SELF"))
    gen.local_set(f, me)
    for i, v in scope.free {
      f.cells[v.id] = gen.new_local(f)
      load_at(f, me, 32 + 8 * i)
      gen.local_set(f, f.cells[v.id])
    }
  }
  f.fp = gen.new_local(f)
  no_result(f)
  enter_frame(f, info_of(g, scope))
  if get(scope, "tries", false) {
    f.entry = gen.new_local(f)
    gen.global_get(f, gen.global(g.c, "py.errors.HANDLING"))
    gen.local_set(f, f.entry)
  }
  if scope.k == "def" or scope.k == "lambda" {
    for i, p in names.all_params(node.params) {
      v = p.v
      f.places[v.id] = i - 1
      if v.boxed {
        cell = gen.new_local(f)
        gen.local_get(f, i - 1)
        gen.call_rt(f, "core.cell_new")
        gen.local_set(f, cell)
        f.places[v.id] = cell
      }
      if not v.dropped {
        fr.base[v.id] = true
      }
    }
  }
  give_places(f, scope)
  gen.open(f, "return", wasm.BLOCK, wasm.NOTHING)
  if scope.k == "lambda" {
    expr(f, node.body)
    gen.local_set(f, f.result)
  } else {
    body(f, node.body)
  }
  gen.close(f)
  leave_frame(f)
  gen.local_get(f, f.result)
}

# A function returns None unless it says something else.
fn no_result(f) {
  f.result = gen.new_local(f)
  gen.i64c(f, NONE)
  gen.local_set(f, f.result)
}

# Places for the variables of a scope that are not parameters, and for those
# of comprehensions in it when their code starts.
fn give_places(f, scope) {
  for v in scope.locals {
    if v.k == "local" and not has(f.places, v.id) {
      place = gen.new_local(f)
      f.places[v.id] = place
      if v.boxed {
        gen.i64c(f, MISSING)
        gen.call_rt(f, "core.cell_new")
      } else {
        gen.i64c(f, MISSING)
      }
      gen.local_set(f, place)
    }
  }
}

fn enter_frame(f, info) {
  frame = gen.global(f.c, "py.errors.FRAME")
  gen.global_get(f, frame)
  gen.i64c(f, 8)
  gen.op(f, wasm.ADD)
  gen.local_tee(f, f.fp)
  gen.global_get(f, gen.global(f.c, "core.ROOM_FOR_CALLS"))
  gen.op(f, wasm.GE_U)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  if f.c.native {
    gen.op(f, native.RARE)
  }
  gen.call_rt(f, "py.errors.too_deep")
  gen.op(f, wasm.DROP)
  gen.close(f)
  gen.local_get(f, f.fp)
  gen.global_set(f, frame)
  gen.local_get(f, f.fp)
  gen.op(f, wasm.WRAP)
  f.now = 0
  if f.u.library {
    f.now = library_place(f)
  }
  gen.i64c(f, info + 4294967296 * f.now)
  gen.memory_at(f, wasm.STORE, 3, 0)
}

fn leave_frame(f) {
  gen.local_get(f, f.fp)
  gen.i64c(f, -8)
  gen.op(f, wasm.ADD)
  gen.global_set(f, gen.global(f.c, "py.errors.FRAME"))
}

# ---------------------------------------------------------------- places in the file

# Before something that may go wrong: the number of this place goes to the
# frame, unless it is there already.
fn note(f, e) {
  if f.u.library {
    # It is there from the start.
    return nil
  }
  n = place_number(f, e)
  if f.now != n {
    gen.local_get(f, f.fp)
    gen.op(f, wasm.WRAP)
    gen.i64c(f, n)
    gen.memory_at(f, wasm.STORE32, 2, 4)
    f.now = n
  }
}

fn spot(line, col) {
  if col > 4095 {
    col = 4095
  }
  return 4096 * line + col
}

fn place_number(f, e) {
  if f.u.library {
    return library_place(f)
  }
  if has(e, "place") {
    return e.place
  }
  a = spot(e.a.line, e.a.col)
  z = spot(e.z.end_line, e.z.end_col)
  x = 0
  y = 0
  if has(e, "bare") {
    x = 1
  } else if e.k == "bin" {
    p = after(f.u.s, e.l.z.end_line, e.l.z.end_col, "")
    if p != nil {
      x = spot(p.line, p.col)
      y = x + len(e.op)
    }
  } else if e.k == "index" {
    p = after(f.u.s, e.e.z.end_line, e.e.z.end_col, "[")
    if p != nil {
      x = spot(p.line, p.col)
      y = z
    }
  } else if e.k == "call" {
    p = after(f.u.s, e.f.z.end_line, e.f.z.end_col, "(")
    if p != nil {
      x = spot(p.line, p.col)
      y = z
    }
  }
  key = a + " " + z + " " + x
  u = f.u
  if not has(u.place_numbers, key) {
    push(f.g.places, [a, z, x, y, u.number])
    u.place_numbers[key] = len(f.g.places)
  }
  e.place = u.place_numbers[key]
  return e.place
}

# Tracebacks leave out what happens inside of modules that Python brings: one
# number for each file is enough.
fn library_place(f) {
  u = f.u
  if not has(u.place_numbers, "all") {
    push(f.g.places, [4096, 4096, 1, 0, u.number])
    u.place_numbers["all"] = len(f.g.places)
  }
  return u.place_numbers["all"]
}

# Where the sign `what` is from a line and column on, or with "" the first
# character that is no space, bracket or comment.
fn after(s, line, col, what) {
  while line <= len(s.lines) {
    text = s.lines[line]
    i = col + 1
    while i <= len(text) {
      ch = text[i]
      if ch == "#" {
        i = len(text) + 1
      } else if what != "" and ch == what or what == "" and not (ch in [" ", ")", "\t", "\\", "\n", "\u{c}"]) {
        return {line: line, col: i - 1}
      } else {
        i += 1
      }
    }
    line += 1
    col = 0
  }
  return nil
}

# ---------------------------------------------------------------- variables

fn is_sure(f, v) {
  if v.dropped {
    return false
  }
  if v.k == "module" and get(v, "sure", false) and f.s.code.k != "module" {
    return true
  }
  return has(f.fr.base, v.id) or get(f.sure, v.id, false)
}

fn mark(f, v) {
  if v.k != "builtin" and v.k != "unknown" and not v.dropped and not is_sure(f, v) {
    f.sure[v.id] = true
    push(f.trail, v.id)
  }
}

# Leaves what a variable has: its value or MISSING.
fn load_place(f, v) {
  if v.k == "module" {
    gen.i64c(f, v.at)
    gen.op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 0)
  } else if v.k == "class" {
    gen.local_get(f, f.ns)
    gen.i64c(f, data.text(f.g, v.name))
    gen.call_rt(f, "py.classes.look")
  } else if has(f.places, v.id) and not v.boxed {
    gen.local_get(f, f.places[v.id])
  } else {
    gen.local_get(f, cell_of(f, v))
    gen.op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 8)
  }
}

# The local variable with the cell of a variable.
fn cell_of(f, v) {
  if has(f.places, v.id) {
    return f.places[v.id]
  }
  return f.cells[v.id]
}

# The value of a name. e is the name in the program.
fn load_name(f, e) {
  v = e.v
  if v.k == "builtin" {
    builtin_value(f, e, v.name)
    return nil
  }
  if v.k == "unknown" {
    note(f, e)
    if f.g.dynamic or get(v, "changes", false) {
      gen.i64c(f, f.u.dict)
      gen.i64c(f, data.text(f.g, v.name))
      gen.call_rt(f, "py.errors.other_name")
      return nil
    }
    gen.i64c(f, data.text(f.g, v.name))
    gen.call_rt(f, "py.errors.no_name")
    return nil
  }
  if get(v, "value") != nil and is_sure(f, v) {
    gen.i64c(f, v.value)
    return nil
  }
  load_place(f, v)
  if not is_sure(f, v) {
    check(f, e, v)
  }
}

# The value on the stack must not be MISSING.
fn check(f, e, v) {
  x = gen.spare(f)
  gen.local_tee(f, x)
  gen.i64c(f, MISSING)
  gen.op(f, wasm.EQ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  if f.c.native {
    gen.op(f, native.RARE)
  }
  now = f.now
  otherwise(f, e, v)
  gen.local_set(f, x)
  gen.close(f)
  if f.now != now {
    f.now = 0
  }
  gen.local_get(f, x)
  mark(f, v)
}

# What a variable without a value gives instead: that of another one with
# the same name further out, or an error.
fn otherwise(f, e, v) {
  if v.k == "class" {
    load_other(f, e, v.other)
    return nil
  }
  if v.k == "module" and has(f.u.w.known, v.name) {
    builtin_value(f, e, v.name)
    return nil
  }
  note(f, e)
  gen.i64c(f, data.text(f.g, v.name))
  if v.k == "module" {
    gen.call_rt(f, "py.errors.no_name")
  } else if has(f.places, v.id) {
    gen.call_rt(f, "py.errors.unbound_local")
  } else {
    gen.call_rt(f, "py.errors.unbound_free")
  }
}

fn load_other(f, e, v) {
  if v.k == "module" {
    load_place(f, v)
    check(f, e, v)
  } else {
    load_name(f, {k: "name", a: e.a, z: e.z, id: v.name, v: v})
  }
}

# A built-in name as a value.
fn builtin_value(f, e, name) {
  g = f.g
  kind = f.u.w.known[name]
  if kind == "type" {
    data.use_type(g, name)
    gen.i64c(f, data.type_at(g, g.type_numbers[name]))
  } else if has(library.IN_LIBRARY, name) and not f.u.library {
    from_library(f, e, name)
  } else if kind == "function" or kind == "special" {
    gen.i64c(f, data.function_value(g, name))
  } else if name == "Ellipsis" {
    gen.i64c(f, data.ellipsis(g))
  } else if name == "NotImplemented" {
    gen.i64c(f, data.not_implemented(g))
  } else {
    gen.i64c(f, TRUE)
  }
}

# One of the functions of _eval.py, whose names program.os has given to the
# file with a point in front.
fn from_library(f, e, name) {
  part = library.IN_LIBRARY[name][-1]
  x = {k: "name", a: e.a, z: e.z, id: "." + part, v: f.u.w.top.vars["." + part]}
  if part == name {
    load_name(f, x)
  } else {
    here = {k: "name", a: e.a, z: e.z, id: ".globals", v: {k: "builtin", name: ".globals"}}
    expr(f, {k: "call", a: e.a, z: e.z, f: x, args: [{k: "call", a: e.a, z: e.z, f: here, args: [], kws: []}], kws: []})
  }
}

# Gives a variable the value on the stack.
fn store_var(f, v) {
  if v.k == "local" and not v.boxed {
    gen.local_set(f, f.places[v.id])
  } else {
    x = gen.spare(f)
    gen.local_set(f, x)
    store_from(f, v, x)
  }
  mark(f, v)
}

# The same with a value that is in a local variable.
fn store_from(f, v, x) {
  if v.k == "module" {
    gen.i64c(f, v.at)
    gen.op(f, wasm.WRAP)
    gen.local_get(f, x)
    gen.memory_at(f, wasm.STORE, 3, 0)
  } else if v.k == "class" {
    gen.local_get(f, f.ns)
    gen.i64c(f, data.text(f.g, v.name))
    gen.local_get(f, x)
    gen.call_rt(f, "py.classes.give")
    gen.op(f, wasm.DROP)
  } else if v.boxed {
    gen.local_get(f, cell_of(f, v))
    gen.op(f, wasm.WRAP)
    gen.local_get(f, x)
    gen.memory_at(f, wasm.STORE, 3, 8)
  } else {
    gen.local_get(f, x)
    gen.local_set(f, f.places[v.id])
  }
}

# ---------------------------------------------------------------- operands

fn op(f, b) {
  gen.op(f, b)
}

fn rt(f, name) {
  gen.call_rt(f, "py." + name)
}

fn i64c(f, n) {
  gen.i64c(f, n)
}

# Works out an expression now and keeps its value: {k: "held", place},
# {k: "int", v} for small whole numbers or {k: "value", n} for other
# constants. gen.os knows the first two as well.
fn keep(f, e) {
  known = known_value(f, e)
  if known != nil {
    return known
  }
  place = own_place(f, e)
  if place == nil {
    expr(f, e)
    place = gen.temp(f)
    gen.local_set(f, place)
  }
  return gen.held(place, 0)
}

# The same, but never the place of a variable of the program, for values that
# are used after other statements.
fn fresh(f, e) {
  known = known_value(f, e)
  if known != nil {
    return known
  }
  expr(f, e)
  place = gen.new_local(f)
  gen.local_set(f, place)
  return gen.held(place, 0)
}

fn known_value(f, e) {
  k = e.k
  if k == "int" {
    if e.v >= gen.MIN_SMALL and e.v <= gen.MAX_SMALL {
      return {k: "int", v: e.v, line: 0}
    }
  } else if k == "name" {
    v = e.v
    if get(v, "number") != nil and is_sure(f, v) {
      return known_value(f, v.number)
    }
    if get(v, "value") != nil and is_sure(f, v) {
      return {k: "value", n: v.value}
    }
    return nil
  } else if k == "un" and e.op == "-" and e.e.k == "int" {
    return known_value(f, {k: "int", v: -e.e.v})
  } else if k == "bin" {
    folded = fold(f, e)
    if folded != nil {
      return known_value(f, folded)
    }
    return nil
  }
  n = data.constant(f.g, e)
  if n != nil {
    return {k: "value", n: n}
  }
  return nil
}

# Arithmetic on known whole numbers, unless the result is very long.
fn fold(f, e) {
  if not (e.op in ["+", "-", "*", "**", "<<"]) {
    return nil
  }
  x = known_value(f, e.l)
  if x == nil or x.k != "int" {
    return nil
  }
  y = known_value(f, e.r)
  if y == nil or y.k != "int" {
    return nil
  }
  if e.op == "+" {
    return {k: "int", v: x.v + y.v}
  }
  if e.op == "-" {
    return {k: "int", v: x.v - y.v}
  }
  if e.op == "*" {
    return {k: "int", v: x.v * y.v}
  }
  if y.v < 0 or y.v > 128 or x.v > 1000000 or x.v < -1000000 {
    return nil
  }
  if e.op == "**" {
    return {k: "int", v: x.v ^ y.v}
  }
  return {k: "int", v: x.v * 2 ^ y.v}
}

# The place of a variable of this function that surely has a value, and that
# nothing changes while an expression is worked out.
fn own_place(f, e) {
  if e.k != "name" {
    return nil
  }
  v = e.v
  if v.k != "local" or v.boxed or not is_sure(f, v) or not has(f.places, v.id) {
    return nil
  }
  if has(f.u.w.walrus, v.name) {
    return nil
  }
  return f.places[v.id]
}

# Leaves the value of something that was kept.
fn give(f, x) {
  if x.k == "value" {
    i64c(f, x.n)
  } else {
    gen.expr(f, x)
  }
}

fn give_all(f, items) {
  for x in items {
    give(f, x)
  }
}

# The part of an operation that seldom runs starts here; gives what
# rare_end needs.
fn rare(f) {
  if f.c.native {
    op(f, native.RARE)
  }
  return f.now
}

fn rare_end(f, now) {
  if f.now != now {
    f.now = 0
  }
}

# ---------------------------------------------------------------- expressions

# Leaves the value of an expression.
fn expr(f, e) {
  k = e.k
  if k == "name" {
    load_name(f, e)
  } else if k == "held" {
    gen.local_get(f, e.place)
  } else if k == "value" {
    i64c(f, e.n)
  } else if k == "runtime" {
    # A function of the runtime.
    kept = map(e.args, x => keep(f, x))
    note(f, e)
    for x in kept {
      give(f, x)
    }
    rt(f, e.name)
  } else if k == "call" {
    call_expr(f, e)
  } else if k == "attr" {
    y = known_name(f, e)
    if y != nil {
      if value_of_known(f, e, y) {
        return nil
      }
    }
    place_of_super(f, e)
    x = keep(f, e.e)
    get_attribute(f, e, x, e.name)
  } else if k == "known" {
    value_of_known(f, e, e.x)
  } else if k == "bin" {
    binary(f, e)
  } else if k == "cmp" {
    comparison(f, e)
  } else if k == "index" {
    get_item(f, e)
  } else if k == "un" {
    unary(f, e)
  } else if k == "and" or k == "or" {
    one_of(f, e)
  } else if k == "ifexp" {
    condition(f, e.c)
    b = gen.split_ways(f)
    gen.open(f, "if", wasm.IF, wasm.I64)
    expr(f, e.yes)
    op(f, wasm.ELSE)
    gen.next_way(f, b)
    expr(f, e.no)
    gen.close(f)
    gen.join_ways(f, b)
  } else if k == "tuple" or k == "list" {
    sequence(f, e)
  } else if k == "dict" {
    dict_of(f, e)
  } else if k == "set" {
    set_of(f, e)
  } else if k == "fstr" {
    formatted(f, e)
  } else if k == "slice" {
    items = []
    for x in [e.lo, e.hi, e.step] {
      if x == nil {
        push(items, {k: "value", n: NONE})
      } else {
        push(items, keep(f, x))
      }
    }
    give_all(f, items)
    rt(f, "ops.slice")
  } else if k == "listcomp" or k == "setcomp" or k == "dictcomp" {
    comprehension(f, e)
  } else if k == "genexp" {
    generator_expression(f, e)
  } else if k == "lambda" {
    function_object(f, e.scope, e.params)
  } else if k == "walrus" {
    x = keep(f, e.r)
    give_to(f, e.l, x)
    give(f, x)
  } else {
    n = data.constant(f.g, e)
    if n == nil {
      show(e)
    }
    i64c(f, n)
  }
}

fn show(e) {
  print("code.os: no code for " + e.k)
  exit(1)
}

# Works out an expression for what it does.
fn effect(f, e) {
  expr(f, e)
  op(f, wasm.DROP)
}

# From a 32-bit 1 or 0 on the stack: True or False.
fn as_bool(f) {
  op(f, wasm.EXTEND_U)
  i64c(f, 1)
  op(f, wasm.SHL)
  i64c(f, 2)
  op(f, wasm.ADD)
}

fn unary(f, e) {
  if e.op == "not" {
    condition(f, e.e)
    op(f, wasm.I32_EQZ)
    as_bool(f)
    return nil
  }
  known = known_value(f, e)
  if known != nil {
    give(f, known)
    return nil
  }
  x = keep(f, e.e)
  if e.op == "-" and f.often {
    zero = {k: "int", line: 0, v: 0}
    gen.fast_start(f, wasm.I64)
    if x.k == "held" {
      gen.both_small(f, zero, x)
      gen.minus(f, zero, x)
    } else {
      give(f, x)
    }
    gen.fast_end(f)
    now = rare(f)
    note(f, e)
    give(f, x)
    rt(f, "ops.negative")
    rare_end(f, now)
    gen.close(f)
    return nil
  }
  note(f, e)
  give(f, x)
  if e.op == "-" {
    rt(f, "ops.negative")
  } else if e.op == "+" {
    rt(f, "ops.positive")
  } else {
    rt(f, "ops.invert")
  }
}

fn binary(f, e) {
  folded = fold(f, e)
  if folded != nil {
    i64c(f, data.constant(f.g, folded))
    return nil
  }
  x = keep(f, e.l)
  y = keep(f, e.r)
  arithmetic(f, e, e.op, x, y, false)
}

# x op y, for the place e. With `changes` it is x op= y.
fn arithmetic(f, e, operator, x, y, changes) {
  usual = f.often and (x.k == "held" or y.k == "held") and x.k != "value" and y.k != "value"
  if usual {
    if operator in ["//", "%"] {
      usual = not (y.k == "int" and y.v < 1)
    } else if operator == ">>" {
      usual = y.k == "int" and y.v >= 0 and y.v < 62
    } else {
      usual = operator in ["+", "-", "*", "&", "|", "^"]
    }
  }
  if not usual {
    slow_arithmetic(f, e, operator, x, y, changes)
    return nil
  }
  used = f.used
  gen.fast_start(f, wasm.I64)
  gen.both_small(f, x, y)
  if operator == "+" {
    gen.plus(f, x, y)
  } else if operator == "-" {
    gen.minus(f, x, y)
  } else if operator == "*" {
    gen.times(f, x, y)
  } else if operator == "%" {
    gen.remainder(f, x, y)
  } else if operator == "//" {
    floor_divided(f, x, y)
  } else if operator == ">>" {
    give(f, x)
    i64c(f, y.v)
    op(f, wasm.SHR)
    i64c(f, 1)
    op(f, wasm.OR)
  } else {
    give(f, x)
    give(f, y)
    if operator == "&" {
      op(f, wasm.AND)
    } else if operator == "|" {
      op(f, wasm.OR)
    } else {
      op(f, wasm.XOR)
      i64c(f, 1)
      op(f, wasm.OR)
    }
  }
  gen.fast_end(f)
  now = rare(f)
  slow_arithmetic(f, e, operator, x, y, changes)
  rare_end(f, now)
  gen.close(f)
  f.used = used
}

fn slow_arithmetic(f, e, operator, x, y, changes) {
  note(f, e)
  if changes {
    i64c(f, NUMBERS_OF[operator])
    give(f, x)
    give(f, y)
    rt(f, "ops.into")
  } else {
    give(f, x)
    give(f, y)
    rt(f, "ops." + OPERATORS[operator])
  }
}

# x // y for small whole numbers and y of 1 or more: rounded down.
fn floor_divided(f, x, y) {
  if y.k == "int" {
    k = gen.power_of_2(y.v)
    if k != nil {
      give(f, x)
      i64c(f, k)
      op(f, wasm.SHR)
      i64c(f, 1)
      op(f, wasm.OR)
      return nil
    }
  } else {
    give(f, y)
    i64c(f, 3)
    op(f, wasm.LT)
    gen.br_if_to(f, "slow")
  }
  # q less 1 when the remainder is below 0.
  q = gen.temp(f)
  gen.plain_number(f, x)
  gen.plain_number(f, y)
  op(f, wasm.DIV)
  gen.local_tee(f, q)
  gen.plain_number(f, x)
  gen.local_get(f, q)
  gen.plain_number(f, y)
  op(f, wasm.MUL)
  op(f, wasm.SUB)
  i64c(f, 63)
  op(f, wasm.SHR)
  op(f, wasm.ADD)
  gen.as_value(f)
}

# ---------------------------------------------------------------- comparing

fn comparison(f, e) {
  if len(e.ops) == 1 {
    x = keep(f, e.l)
    y = keep(f, e.items[1])
    compare_value(f, e, e.ops[1], x, y)
    return nil
  }
  # a < b < c: b is worked out once, and c only if a < b.
  r = gen.temp(f)
  name = label(f, "done")
  gen.open(f, name, wasm.BLOCK, wasm.NOTHING)
  x = keep(f, e.l)
  b = nil
  for i in 1..len(e.ops) {
    y = keep(f, e.items[i])
    compare_value(f, e, e.ops[i], x, y)
    gen.local_set(f, r)
    if i < len(e.ops) {
      truth(f, gen.held(r, 0), e)
      op(f, wasm.I32_EQZ)
      gen.br_if_to(f, name)
    }
    if i == 1 {
      b = gen.split_ways(f)
    }
    x = y
  }
  gen.close(f)
  only_maybe(f, b)
  gen.local_get(f, r)
}

# After code of which the last part, since `b`, may not have run.
fn only_maybe(f, b) {
  b.other = f.now
  f.now = b.now
  gen.join_ways(f, b)
}

# Leaves the value of x op y, which need not be True or False.
fn compare_value(f, e, operator, x, y) {
  if not has(COMPARE, operator) {
    compare(f, e, operator, x, y)
    as_bool(f)
    return nil
  }
  if not may_be_small(f, x, y) {
    note(f, e)
    give(f, x)
    give(f, y)
    rt(f, "ops." + COMPARE[operator])
    return nil
  }
  gen.fast_start(f, wasm.I64)
  gen.both_small(f, x, y)
  give(f, x)
  give(f, y)
  op(f, RAW_COMPARE[operator])
  as_bool(f)
  gen.fast_end(f)
  now = rare(f)
  note(f, e)
  give(f, x)
  give(f, y)
  rt(f, "ops." + COMPARE[operator])
  rare_end(f, now)
  gen.close(f)
}

let RAW_COMPARE = {
  "==": wasm.EQ, "!=": wasm.NE, "<": wasm.LT, "<=": wasm.LE, ">": wasm.GT, ">=": wasm.GE
}

fn may_be_small(f, x, y) {
  return f.often and x.k != "value" and y.k != "value" and (x.k == "held" or y.k == "held")
}

# Leaves a 32-bit 1 if x op y, or 0.
fn compare(f, e, operator, x, y) {
  if operator == "is" or operator == "is not" {
    give(f, x)
    give(f, y)
    if operator == "is" {
      op(f, wasm.EQ)
    } else {
      op(f, wasm.NE)
    }
    return nil
  }
  if operator == "in" or operator == "not in" {
    note(f, e)
    give(f, x)
    give(f, y)
    rt(f, "ops.contains")
    op(f, wasm.WRAP)
    if operator == "not in" {
      op(f, wasm.I32_EQZ)
    }
    return nil
  }
  usual = may_be_small(f, x, y)
  if usual {
    gen.fast_start(f, wasm.I32)
    gen.both_small(f, x, y)
    give(f, x)
    give(f, y)
    op(f, RAW_COMPARE[operator])
    gen.fast_end(f)
  }
  now = f.now
  if usual {
    rare(f)
  }
  note(f, e)
  i64c(f, COMPARE_NUMBER[operator])
  give(f, x)
  give(f, y)
  rt(f, "ops.is_so")
  op(f, wasm.WRAP)
  if usual {
    rare_end(f, now)
    gen.close(f)
  }
}

# Leaves a 32-bit 1 if the expression is true, or 0.
fn condition(f, e) {
  k = e.k
  if k == "there" {
    gen.local_get(f, e.place)
    i64c(f, MISSING)
    op(f, wasm.NE)
    return nil
  }
  if k == "un" and e.op == "not" {
    condition(f, e.e)
    op(f, wasm.I32_EQZ)
    return nil
  }
  if k == "cmp" and len(e.ops) == 1 {
    x = keep(f, e.l)
    y = keep(f, e.items[1])
    compare(f, e, e.ops[1], x, y)
    return nil
  }
  if k == "and" or k == "or" {
    parts(f, e, 1)
    return nil
  }
  truth(f, keep(f, e), e)
}

# The items of `and` or `or` from number i on.
fn parts(f, e, i) {
  condition(f, e.items[i])
  if i == len(e.items) {
    return nil
  }
  b = gen.split_ways(f)
  gen.open(f, "if", wasm.IF, wasm.I32)
  if e.k == "or" {
    gen.i32c(f, 1)
    op(f, wasm.ELSE)
  }
  parts(f, e, i + 1)
  if e.k == "and" {
    op(f, wasm.ELSE)
    gen.i32c(f, 0)
  }
  gen.close(f)
  only_maybe(f, b)
}

# Leaves a 32-bit 1 if a value that was kept counts as true, or 0.
fn truth(f, x, e) {
  if x.k == "int" {
    gen.i32c(f, one_if(x.v != 0))
    return nil
  }
  if x.k == "value" {
    if x.n <= TRUE and x.n >= 0 {
      gen.i32c(f, one_if(x.n == TRUE))
      return nil
    }
    give(f, x)
    rt(f, "ops.truth")
    op(f, wasm.WRAP)
    return nil
  }
  # Whole numbers, None, False and True are known by the value itself.
  gen.fast_start(f, wasm.I32)
  give(f, x)
  i64c(f, 1)
  op(f, wasm.AND)
  i64c(f, -1)
  op(f, wasm.ADD)
  give(f, x)
  op(f, wasm.AND)
  i64c(f, 7)
  op(f, wasm.GT_U)
  gen.br_if_to(f, "slow")
  give(f, x)
  i64c(f, 2)
  op(f, wasm.GT_U)
  gen.fast_end(f)
  now = rare(f)
  note(f, e)
  give(f, x)
  rt(f, "ops.truth")
  op(f, wasm.WRAP)
  rare_end(f, now)
  gen.close(f)
}

fn one_if(c) {
  if c {
    return 1
  }
  return 0
}

# The value of `and` or `or`: the first item that decides it.
fn one_of(f, e) {
  r = gen.temp(f)
  name = label(f, "done")
  gen.open(f, name, wasm.BLOCK, wasm.NOTHING)
  b = nil
  n = len(e.items)
  for i, x in e.items {
    expr(f, x)
    gen.local_set(f, r)
    if i < n {
      truth(f, gen.held(r, 0), x)
      if e.k == "and" {
        op(f, wasm.I32_EQZ)
      }
      gen.br_if_to(f, name)
    }
    if i == 1 {
      b = gen.split_ways(f)
    }
  }
  gen.close(f)
  only_maybe(f, b)
  gen.local_get(f, r)
}

# A name for a block that no other block has.
fn label(f, what) {
  f.labels += 1
  return what + " " + f.labels
}

# ---------------------------------------------------------------- lists, dicts and so on

fn has_star(items) {
  return any(items, x => x.k == "star")
}

fn sequence(f, e) {
  known = known_value(f, e)
  if known != nil and e.k == "tuple" {
    give(f, known)
    return nil
  }
  if has_star(e.items) {
    list_with_stars(f, e, e.items)
    if e.k == "tuple" {
      rt(f, "lists.as_tuple")
    }
    return nil
  }
  n = len(e.items)
  if e.k == "list" and n > 3 {
    fixed = fixed_values(f, e.items)
    if fixed != nil {
      i64c(f, fixed)
      i64c(f, n)
      rt(f, "lists.of")
      return nil
    }
  }
  kept = keep_all(f, e.items)
  i64c(f, n)
  if e.k == "list" {
    rt(f, "lists.ready")
    fill(f, kept, 16)
  } else {
    rt(f, "errors.tuple")
    fill(f, kept, 0)
  }
}

# Items that are all constants: the address where they are, or nil.
fn fixed_values(f, items) {
  found = []
  for x in items {
    n = data.constant(f.g, x)
    if n == nil {
      return nil
    }
    push(found, n)
  }
  c = f.g.c
  place = gen.data_alloc(c, 8 * len(found))
  for i, n in found {
    gen.data_put(c, place + 8 * i - 8, n, 8)
  }
  return place
}

fn keep_all(f, items) {
  out = []
  for x in items {
    push(out, keep(f, x))
  }
  return out
}

# Puts the items into the object on the stack, the first one 8 bytes after
# `offset`, and leaves the object.
fn fill(f, items, offset) {
  if len(items) == 0 {
    return nil
  }
  t = gen.temp(f)
  gen.local_set(f, t)
  for i, x in items {
    gen.local_get(f, t)
    op(f, wasm.WRAP)
    give(f, x)
    gen.memory_at(f, wasm.STORE, 3, offset + 8 * i)
  }
  gen.local_get(f, t)
}

# A new list with the items, of which some have a star. e is the place.
fn list_with_stars(f, e, items) {
  t = gen.temp(f)
  i64c(f, 0)
  rt(f, "lists.new")
  gen.local_set(f, t)
  for x in items {
    if x.k == "star" {
      y = keep(f, x.e)
      note(f, e)
      gen.local_get(f, t)
      give(f, y)
      rt(f, "lists.add_star")
    } else {
      y = keep(f, x)
      gen.local_get(f, t)
      give(f, y)
      gen.call_rt(f, "core.lpush")
    }
    op(f, wasm.DROP)
  }
  gen.local_get(f, t)
}

fn dict_of(f, e) {
  t = gen.temp(f)
  i64c(f, len(e.vs))
  rt(f, "dicts.with_room")
  gen.local_set(f, t)
  for i, k in e.ks {
    if k == nil {
      y = keep(f, e.vs[i])
      note(f, e.vs[i])
      gen.local_get(f, t)
      give(f, y)
      rt(f, "dicts.add_mapping")
    } else {
      x = keep(f, k)
      y = keep(f, e.vs[i])
      if x.k == "held" {
        note(f, e)
      }
      gen.local_get(f, t)
      give(f, x)
      give(f, y)
      rt(f, "dicts.set")
    }
    op(f, wasm.DROP)
  }
  gen.local_get(f, t)
}

fn set_of(f, e) {
  t = gen.temp(f)
  rt(f, "sets.new_set")
  gen.local_set(f, t)
  for x in e.items {
    what = x
    if x.k == "star" {
      what = x.e
    }
    y = keep(f, what)
    note(f, e)
    gen.local_get(f, t)
    give(f, y)
    if x.k == "star" {
      rt(f, "sets.add_star")
    } else {
      rt(f, "sets.add")
    }
    op(f, wasm.DROP)
  }
  gen.local_get(f, t)
}

# ---------------------------------------------------------------- f"…"

fn formatted(f, e) {
  if len(e.parts) == 0 {
    i64c(f, data.text(f.g, ""))
    return nil
  }
  if len(e.parts) == 1 and e.parts[1].k == "str" {
    i64c(f, data.text(f.g, e.parts[1].v))
    return nil
  }
  # First the values, then the text.
  values = []
  for x in e.parts {
    if x.k == "str" {
      push(values, nil)
    } else {
      v = keep(f, x.e)
      spec = nil
      if x.spec != nil {
        spec = keep(f, x.spec)
      }
      push(values, {v: v, spec: spec})
    }
  }
  sb = gen.temp(f)
  gen.call_rt(f, "core.sb_new")
  gen.local_set(f, sb)
  for i, x in e.parts {
    gen.local_get(f, sb)
    if x.k == "str" {
      i64c(f, data.text(f.g, x.v))
      rt(f, "texts.add")
    } else {
      note(f, x)
      give(f, values[i].v)
      if x.conv == "r" {
        rt(f, "show.repr")
      } else if x.conv == "s" {
        rt(f, "show.text")
      } else if x.conv == "a" {
        rt(f, "show.b_ascii")
      }
      if values[i].spec == nil {
        rt(f, "format.add_plain")
      } else {
        give(f, values[i].spec)
        rt(f, "format.add")
      }
    }
    op(f, wasm.DROP)
  }
  gen.local_get(f, sb)
  rt(f, "texts.done")
}

# ---------------------------------------------------------------- attributes and items

# A place in memory where a method call or attribute remembers what it
# found: +0 for which kind of object, +8 what, +16 the name, +24 the place of
# the function, +32 the one before it.
fn new_site(f, name) {
  c = f.g.c
  site = gen.data_alloc(c, 40)
  gen.data_put(c, site + 16, data.text(f.g, name), 8)
  # No kind yet: what stands at None and True, addresses 0 and 4, is 0.
  gen.data_put(c, site + 28, 4294967295, 4)
  gen.data_put(c, site + 32, f.g.last_site, 8)
  f.g.last_site = site
  data.use_name(f.g, name)
  return site
}

fn get_attribute(f, e, x, name) {
  site = new_site(f, name)
  if x.k == "held" and f.often {
    # An instance with the same attributes as the one before: the value is
    # at the same place.
    gen.fast_start(f, wasm.I64)
    same_shape(f, x, site)
    gen.local_get(f, x.place)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 16)
    load_known(f, site + 8)
    op(f, wasm.ADD)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 0)
    gen.fast_end(f)
    now = rare(f)
    note(f, e)
    give(f, x)
    i64c(f, site)
    rt(f, "calls.field")
    rare_end(f, now)
    gen.close(f)
    return nil
  }
  note(f, e)
  give(f, x)
  i64c(f, site)
  rt(f, "calls.field")
}

# The 64 bits at an address that is known now.
fn load_known(f, address) {
  i64c(f, address)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, 0)
}

# Leaves the usual case unless x is an instance with the shape that the site
# remembers.
fn same_shape(f, x, site) {
  gen.leave_unless(f, x, 25)
  gen.local_get(f, x.place)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, 8)
  load_known(f, site)
  op(f, wasm.NE)
  gen.br_if_to(f, "slow")
}

fn set_attribute(f, e, x, name, v) {
  site = new_site(f, name)
  usual = x.k == "held" and f.often
  if usual {
    gen.open(f, "done", wasm.BLOCK, wasm.NOTHING)
    gen.open(f, "slow", wasm.BLOCK, wasm.NOTHING)
    same_shape(f, x, site)
    gen.local_get(f, x.place)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 16)
    load_known(f, site + 8)
    op(f, wasm.ADD)
    op(f, wasm.WRAP)
    give(f, v)
    gen.memory_at(f, wasm.STORE, 3, 0)
    gen.fast_end(f)
  }
  now = f.now
  if usual {
    rare(f)
  }
  note(f, e)
  give(f, x)
  i64c(f, site)
  give(f, v)
  rt(f, "calls.set_field")
  op(f, wasm.DROP)
  if usual {
    rare_end(f, now)
    gen.close(f)
  }
}

fn get_item(f, e) {
  x = keep(f, e.e)
  y = keep(f, e.i)
  item(f, e, x, y)
}

fn item(f, e, x, y) {
  usual = f.often and x.k == "held" and (y.k == "held" or y.k == "int" and y.v >= 0)
  if usual {
    # A list, and a number of an item in it.
    gen.fast_start(f, wasm.I64)
    item_place(f, x, y)
    gen.memory_at(f, wasm.LOAD, 3, 0)
    gen.fast_end(f)
  }
  now = f.now
  if usual {
    rare(f)
  }
  note(f, e)
  give(f, x)
  give(f, y)
  rt(f, "ops.item")
  if usual {
    rare_end(f, now)
    gen.close(f)
  }
}

# Leaves the address of an item of a list, or leaves the usual case.
fn item_place(f, x, y) {
  gen.leave_unless(f, x, data.K_LIST)
  i = gen.temp(f)
  if y.k == "int" {
    i64c(f, y.v)
    gen.local_set(f, i)
  } else {
    give(f, y)
    op(f, wasm.WRAP)
    gen.i32c(f, 1)
    op(f, wasm.I32_AND)
    op(f, wasm.I32_EQZ)
    gen.br_if_to(f, "slow")
    give(f, y)
    i64c(f, 1)
    op(f, wasm.SHR)
    gen.local_set(f, i)
  }
  # Numbers below 0 count from the end: the runtime does that.
  gen.local_get(f, i)
  gen.local_get(f, x.place)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD32, 2, 4)
  op(f, wasm.GE_U)
  gen.br_if_to(f, "slow")
  gen.local_get(f, x.place)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, 16)
  gen.local_get(f, i)
  i64c(f, 3)
  op(f, wasm.SHL)
  op(f, wasm.ADD)
  op(f, wasm.WRAP)
}

fn set_item(f, e, x, y, v) {
  usual = f.often and x.k == "held" and (y.k == "held" or y.k == "int" and y.v >= 0)
  if usual {
    gen.open(f, "done", wasm.BLOCK, wasm.NOTHING)
    gen.open(f, "slow", wasm.BLOCK, wasm.NOTHING)
    item_place(f, x, y)
    give(f, v)
    gen.memory_at(f, wasm.STORE, 3, 0)
    gen.fast_end(f)
  }
  now = f.now
  if usual {
    rare(f)
  }
  note(f, e)
  give(f, x)
  give(f, y)
  give(f, v)
  rt(f, "ops.set_item")
  op(f, wasm.DROP)
  if usual {
    rare_end(f, now)
    gen.close(f)
  }
}

# ---------------------------------------------------------------- giving values to something

# Gives the target t a value that was kept.
fn give_to(f, t, x) {
  k = t.k
  if k == "name" {
    give(f, x)
    store_var(f, t.v)
  } else if k == "attr" {
    o = keep(f, t.e)
    set_attribute(f, t, o, t.name, x)
  } else if k == "index" {
    o = keep(f, t.e)
    i = keep(f, t.i)
    set_item(f, t, o, i, x)
  } else {
    unpack(f, t, x)
  }
}

fn unpack(f, t, x) {
  n = len(t.items)
  before = 0
  star = false
  for y in t.items {
    if y.k == "star" {
      star = true
    } else if not star {
      before += 1
    }
  }
  note(f, t)
  give(f, x)
  i64c(f, before)
  if star {
    i64c(f, n - before - 1)
    rt(f, "loops.unpack_rest")
  } else {
    rt(f, "loops.unpack")
  }
  p = gen.temp(f)
  gen.local_set(f, p)
  # All of them first: a target may change what they are in.
  values = []
  for i in 1..n {
    load_at(f, p, 8 * i - 8)
    v = gen.temp(f)
    gen.local_set(f, v)
    push(values, gen.held(v, 0))
  }
  for i, y in t.items {
    if y.k == "star" {
      y = y.e
    }
    give_to(f, y, values[i])
  }
}

# ---------------------------------------------------------------- calls

fn call_expr(f, e) {
  simple = not has_star(e.args) and not any(e.kws, x => x.name == nil)
  callee = e.f
  if simple and (callee.k == "name" or callee.k == "attr") {
    x = known_name(f, callee)
    if x != nil {
      if known_call(f, e, x) {
        return nil
      }
    }
  }
  if callee.k == "name" {
    v = callee.v
    if v.k == "builtin" {
      if builtin_call(f, e, v.name, simple) {
        return nil
      }
    } else if simple and is_known_function(f, v) {
      if direct_call(f, e, v, callee) {
        return nil
      }
    }
  } else if callee.k == "attr" and simple and len(e.kws) == 0 and len(e.args) <= 3 {
    method_call(f, e)
    return nil
  }
  x = keep(f, callee)
  if simple {
    args = keep_all(f, e.args)
    named = map(e.kws, k => k.name)
    more = keep_all(f, map(e.kws, k => k.e))
    note(f, e)
    call_value(f, x, args + more, named)
  } else {
    call_with_stars(f, e, x)
  }
}

# Calls what was kept in x: the last arguments have the names `named`.
fn call_value(f, x, args, named) {
  n = len(args)
  if len(named) == 0 and n <= 4 {
    give(f, x)
    give_all(f, args)
    rt(f, "calls.call" + n)
    return nil
  }
  p = array_of(f, args)
  give(f, x)
  gen.local_get(f, p)
  i64c(f, n - len(named))
  if len(named) == 0 {
    i64c(f, 0)
  } else {
    i64c(f, data.names_tuple(f.g, named))
  }
  rt(f, "calls.call")
}

# The values one after the other in memory: the place that has the address.
fn array_of(f, items) {
  p = gen.temp(f)
  i64c(f, 8 * len(items))
  gen.call_rt(f, "core.alloc")
  gen.local_set(f, p)
  for i, x in items {
    gen.local_get(f, p)
    op(f, wasm.WRAP)
    give(f, x)
    gen.memory_at(f, wasm.STORE, 3, 8 * i - 8)
  }
  return p
}

# f(*args, **named): the arguments as a tuple and a dict.
fn call_with_stars(f, e, x) {
  t = gen.temp(f)
  i64c(f, 0)
  rt(f, "lists.new")
  gen.local_set(f, t)
  for a in e.args {
    if a.k == "star" {
      y = keep(f, a.e)
      note(f, e)
      gen.local_get(f, t)
      give(f, y)
      give(f, x)
      rt(f, "calls.add_star")
    } else {
      y = keep(f, a)
      gen.local_get(f, t)
      give(f, y)
      gen.call_rt(f, "core.lpush")
    }
    op(f, wasm.DROP)
  }
  d = {k: "value", n: 0}
  if len(e.kws) > 0 {
    d = gen.held(gen.temp(f), 0)
    rt(f, "dicts.new")
    gen.local_set(f, d.place)
    for a in e.kws {
      y = keep(f, a.e)
      note(f, e)
      give(f, d)
      if a.name == nil {
        give(f, y)
        give(f, x)
        rt(f, "calls.add_named")
      } else {
        i64c(f, data.text(f.g, a.name))
        give(f, y)
        give(f, x)
        rt(f, "calls.add_one_named")
      }
      op(f, wasm.DROP)
    }
  }
  note(f, e)
  give(f, x)
  gen.local_get(f, t)
  rt(f, "lists.as_tuple")
  give(f, d)
  rt(f, "calls.call_all")
}

# o.name(…) with up to three arguments: when o is of the same kind as the
# time before, the site knows the function.
fn method_call(f, e) {
  a = e.f
  n = len(e.args)
  place_of_super(f, a)
  x = keep(f, a.e)
  site = new_site(f, a.name)
  m = gen.temp(f)
  gen.open(f, "done", wasm.BLOCK, wasm.NOTHING)
  gen.open(f, "slow", wasm.BLOCK, wasm.NOTHING)
  if x.k == "held" {
    give(f, x)
    op(f, wasm.WRAP)
    gen.i32c(f, 3)
    op(f, wasm.I32_AND)
    gen.br_if_to(f, "slow")
    kind = gen.temp(f)
    give(f, x)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD32, 2, 0)
    gen.local_tee(f, kind)
    i64c(f, site)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD32, 2, 28)
    op(f, wasm.NE)
    gen.br_if_to(f, "slow")
    # The shape of an instance (kinds.INSTANCE).
    gen.open(f, "other", wasm.BLOCK, wasm.NOTHING)
    gen.local_get(f, kind)
    i64c(f, 25)
    op(f, wasm.NE)
    gen.br_if_to(f, "other")
    give(f, x)
    op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 8)
    load_known(f, site)
    op(f, wasm.NE)
    gen.br_if_to(f, "slow")
    gen.close(f)
    i64c(f, MISSING)
    gen.local_set(f, m)
    gen.fast_end(f)
  }
  now = f.now
  if x.k == "held" {
    rare(f)
  } else {
    gen.close(f)
  }
  note(f, a)
  give(f, x)
  i64c(f, site)
  i64c(f, n)
  rt(f, "calls.method")
  gen.local_set(f, m)
  rare_end(f, now)
  gen.close(f)
  # While the arguments are worked out the site may change.
  target = gen.temp(f)
  place = gen.temp(f)
  load_known(f, site + 8)
  gen.local_set(f, target)
  i64c(f, site)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD32, 2, 24)
  gen.local_set(f, place)
  args = keep_all(f, e.args)
  note(f, e)
  gen.local_get(f, m)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.open(f, "if", wasm.IF, wasm.I64)
  gen.local_get(f, target)
  gen.global_set(f, gen.global(f.c, "core.SELF"))
  give(f, x)
  give_all(f, args)
  gen.local_get(f, place)
  op(f, wasm.WRAP)
  gen.op_u(f, wasm.CALL_TABLE, gen.type_of(f.c, "l", n + 1))
  op(f, 0)
  f.fr.calls_values = true
  op(f, wasm.ELSE)
  call_value(f, gen.held(m, 0), args, [])
  gen.close(f)
}

# ---------------------------------------------------------------- calls of functions of the program

# Whether the variable is always the function of one def statement.
fn is_known_function(f, v) {
  if v.k != "module" and v.k != "local" or v.def == nil or v.def.k != "def" {
    return false
  }
  if v.k == "module" and (f.g.dynamic or has(f.g.sets, v.name)) {
    return false
  }
  return len(v.def.marks) == 0
}

# A call of a function of the program that is known now. Returns false, and
# makes no code, when the arguments do not fit: then the runtime says what is
# wrong.
# `callee` is an expression for the function itself, or {k: "known", x} for
# one of another file.
fn direct_call(f, e, v, callee) {
  scope = v.def.scope
  params = v.def.params
  plain = params.plain
  if len(e.args) > len(plain) and params.rest == nil {
    return false
  }
  # Which argument is for which parameter: number of it, or the default.
  taken = {}
  extra = []
  for i, x in e.args {
    if i <= len(plain) {
      taken[plain[i].name] = i
    }
  }
  names_of = {}
  for i, p in plain {
    if i > params.before {
      names_of[p.name] = true
    }
  }
  for p in params.named {
    names_of[p.name] = true
  }
  for i, k in e.kws {
    if has(names_of, k.name) {
      if has(taken, k.name) {
        return false
      }
      taken[k.name] = len(e.args) + i
    } else if params.others == nil {
      return false
    } else {
      push(extra, i)
    }
  }
  given_by_object = len(scope.free) > 0
  for p in plain + params.named {
    if not has(taken, p.name) {
      if p.e == nil {
        return false
      }
      if data.constant(f.g, p.e) == nil {
        given_by_object = true
      }
    }
  }
  object = nil
  if given_by_object or callee.k != "known" and not is_sure(f, v) {
    expr(f, callee)
    if given_by_object {
      object = gen.temp(f)
      gen.local_set(f, object)
    } else {
      op(f, wasm.DROP)
    }
  }
  args = keep_all(f, e.args) + keep_all(f, map(e.kws, k => k.e))
  # What goes to *args and **kwargs.
  rest = nil
  if params.rest != nil {
    items = []
    for i in len(plain) + 1..len(e.args) {
      push(items, args[i])
    }
    rest = gen.temp(f)
    i64c(f, len(items))
    rt(f, "errors.tuple")
    fill(f, items, 0)
    gen.local_set(f, rest)
  }
  others = nil
  if params.others != nil {
    others = gen.temp(f)
    i64c(f, len(extra))
    rt(f, "dicts.with_room")
    gen.local_set(f, others)
    for i in extra {
      gen.local_get(f, others)
      i64c(f, data.text(f.g, e.kws[i].name))
      give(f, args[len(e.args) + i])
      rt(f, "dicts.set_name")
      op(f, wasm.DROP)
    }
  }
  note(f, e)
  with_value = len(filter(plain, p => p.e != nil))
  for i, p in plain {
    if has(taken, p.name) {
      give(f, args[taken[p.name]])
    } else {
      default_value(f, p, object, 16, i - len(plain) + with_value)
    }
  }
  for i, p in params.named {
    if has(taken, p.name) {
      give(f, args[taken[p.name]])
    } else {
      default_value(f, p, object, 24, i)
    }
  }
  if rest != nil {
    gen.local_get(f, rest)
  }
  if others != nil {
    gen.local_get(f, others)
  }
  if len(scope.free) > 0 {
    gen.local_get(f, object)
    gen.global_set(f, gen.global(f.c, "core.SELF"))
  }
  gen.call(f, function_of(f.g, scope))
  return true
}

# The value of a parameter that was not given: number i of the tuple that the
# function object has at `offset`.
fn default_value(f, p, object, offset, i) {
  n = data.constant(f.g, p.e)
  if n != nil {
    i64c(f, n)
    return nil
  }
  load_at(f, object, offset)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, 8 * i)
}

# ---------------------------------------------------------------- calls of built-in functions

# Returns whether it has made the code.
fn builtin_call(f, e, name, simple) {
  kind = f.u.w.known[name]
  if kind == "special" {
    return special_call(f, e, name, simple)
  }
  if name == "super" and len(e.args) == 0 and len(e.kws) == 0 {
    super_call(f, e)
    return true
  }
  if (name == "vars" or name == "dir") and len(e.args) == 0 and len(e.kws) == 0 {
    names_here(f)
    if name == "dir" {
      rt(f, "functions.names_of")
    }
    return true
  }
  return simple and described_builtin(f, e, name)
}

# A call of one of the functions and types that every program knows.
fn described_builtin(f, e, name) {
  line = nil
  if has(library.FUNCTIONS, name) {
    line = library.FUNCTIONS[name]
  } else if has(f.g.type_numbers, name) {
    line = get(library.TYPES[f.g.type_numbers[name] + 1], 6)
  }
  if line == nil or line == "" {
    return false
  }
  if name == "print" and len(e.kws) == 0 {
    print_call(f, e)
    return true
  }
  if name == "getattr" or name == "hasattr" or name == "setattr" or name == "delattr" {
    uses_attribute(f, e)
  }
  if name in ["max", "min"] and len(e.kws) == 0 and len(e.args) == 2 {
    args = keep_all(f, e.args)
    note(f, e)
    give_all(f, args)
    rt(f, "functions." + name + "2")
    return true
  }
  return described_call(f, e, line)
}

# A call of a function of the runtime, with its description as in
# library.os. Returns false, and makes no code, when the arguments do not
# fit.
fn described_call(f, e, line) {
  r = library.read(line, false)
  if len(e.args) > r.plain and r.rest == nil {
    return false
  }
  # Which argument is for which parameter.
  by_name = {}
  extra = []
  for i, k in e.kws {
    p = find_param(r, k.name)
    if p != nil {
      if p.k == "plain" and p.slot < len(e.args) or p.k == "plain" and p.slot < r.only {
        return false
      }
      by_name[k.name] = i
    } else if r.others != nil {
      push(extra, i)
    } else {
      return false
    }
  }
  for p in r.params {
    if p.k == "plain" and not p.may and p.slot >= len(e.args) and not has(by_name, p.name) {
      return false
    }
  }
  args = keep_all(f, e.args)
  more = keep_all(f, map(e.kws, k => k.e))
  made = {}
  if r.rest != nil {
    items = []
    for i in r.plain + 1..len(args) {
      push(items, args[i])
    }
    made.rest = gen.temp(f)
    i64c(f, len(items))
    rt(f, "errors.tuple")
    fill(f, items, 0)
    gen.local_set(f, made.rest)
  }
  if r.others != nil {
    made.others = gen.temp(f)
    i64c(f, len(extra))
    rt(f, "dicts.with_room")
    gen.local_set(f, made.others)
    for i in extra {
      gen.local_get(f, made.others)
      i64c(f, data.text(f.g, e.kws[i].name))
      give(f, more[i])
      rt(f, "dicts.set_name")
      op(f, wasm.DROP)
    }
  }
  note(f, e)
  for p in r.params {
    if p.k == "rest" {
      gen.local_get(f, made.rest)
    } else if p.k == "others" {
      gen.local_get(f, made.others)
    } else if p.k == "plain" and p.slot < len(args) {
      give(f, args[p.slot + 1])
    } else if has(by_name, p.name) {
      give(f, more[by_name[p.name]])
    } else {
      i64c(f, MISSING)
    }
  }
  rt(f, r.name)
  return true
}

fn find_param(r, name) {
  for p in r.params {
    if p.name == name and (p.k == "plain" or p.k == "named") {
      return p
    }
  }
  return nil
}

# getattr(o, "name") and so on: the types have to know the name. If it is not
# written there, the program may ask for any name.
fn uses_attribute(f, e) {
  if len(e.args) >= 2 {
    if e.args[2].k == "str" {
      data.use_name(f.g, e.args[2].v)
      return nil
    }
  }
  if f.u.library and not f.g.whole {
    # The library asks for names that it or the program has in texts.
    for name in keys(f.g.texts) {
      data.use_name(f.g, name)
    }
    f.g.texts = {}
    return nil
  }
  data.use_all_names(f.g)
}

fn print_call(f, e) {
  args = keep_all(f, e.args)
  note(f, e)
  if len(args) == 1 {
    give(f, args[1])
    rt(f, "functions.print1")
    return nil
  }
  i64c(f, len(args))
  rt(f, "errors.tuple")
  fill(f, args, 0)
  rt(f, "functions.print_all")
}

# super() in a method.
fn super_call(f, e) {
  note(f, e)
  if not knows_super(f, e) {
    rt(f, "classes.no_super")
    return nil
  }
  gen.local_get(f, cell_of(f, e.f.cell))
  load_place(f, f.s.code.node.params.plain[1].v)
  rt(f, "classes.super_here")
}

# Whether super() here has a class and an object to go on with.
fn knows_super(f, e) {
  cell = get(e.f, "cell")
  scope = f.s.code
  if cell == nil or not (scope.k == "def" or scope.k == "lambda") {
    return false
  }
  return cell.k == "cell" and len(scope.node.params.plain) > 0
}

# super(…).name is one step in Python: what goes wrong in it is marked as a
# whole.
fn place_of_super(f, e) {
  c = e.e
  if c.k != "call" or len(get(c, "kws", [])) > 0 or c.f.k != "name" {
    return nil
  }
  v = get(c.f, "v")
  if v == nil or v.k != "builtin" or v.name != "super" or has_star(c.args) {
    return nil
  }
  n = len(c.args)
  if n == 2 or n == 0 and knows_super(f, c) {
    c.place = place_number(f, e)
  }
}

# Functions that need to know where they are called.
fn special_call(f, e, name, simple) {
  if ends_with(name, "globals") and len(e.args) == 0 and len(e.kws) == 0 {
    data.use_all_names(f.g)
    i64c(f, f.u.dict)
    return true
  }
  if ends_with(name, "locals") and len(e.args) == 0 and len(e.kws) == 0 {
    names_here(f)
    return true
  }
  if has(library.IN_LIBRARY, name) and not f.u.library {
    part = library.IN_LIBRARY[name][1]
    args = e.args
    if part != name {
      args = map([".globals", ".locals"], x => {
        k: "call", a: e.a, z: e.z, args: [], kws: [],
        f: {k: "name", a: e.a, z: e.z, id: x, v: {k: "builtin", name: x}}
      }) + args
    }
    one = e + {}
    one.f = {k: "name", a: e.f.a, z: e.f.z, id: "." + part, v: f.u.w.top.vars["." + part]}
    one.args = args
    expr(f, one)
    return true
  }
  return false
}

# A dict with the variables that there are here.
fn names_here(f) {
  scope = f.s.code
  # The variables of the comprehensions around this place, the outermost
  # first.
  inner = []
  at = f.s
  while at.k == "comp" {
    inner = values(at.vars) + inner
    at = at.parent
  }
  if f.ns == nil and scope.k != "module" {
    # Those that other functions see too come last, as in Python.
    hidden = map(inner, v => v.name)
    mine = filter(scope.locals, v => v.scope.k != "comp")
    shared = filter(filter(mine, v => v.boxed and not v.param) + scope.free, v => not (v.name in hidden))
    inner = filter(mine, v => not v.boxed or v.param) + inner + shared
  } else if inner == [] {
    if f.ns != nil {
      gen.local_get(f, f.ns)
    } else {
      i64c(f, f.u.dict)
    }
    return nil
  }
  d = gen.temp(f)
  rt(f, "dicts.new")
  gen.local_set(f, d)
  for v in inner {
    if v.k == "local" {
      gen.local_get(f, d)
      i64c(f, data.text(f.g, v.name))
      load_place(f, v)
      rt(f, "dicts.set_if_there")
      op(f, wasm.DROP)
    }
  }
  gen.local_get(f, d)
}

# ---------------------------------------------------------------- function objects

# Leaves a new object for the function of a scope.
fn function_object(f, scope, params) {
  g = f.g
  info = use_as_value(g, scope)
  values = []
  for p in params.plain {
    if p.e != nil {
      push(values, p.e)
    }
  }
  first = default_tuple(f, values)
  second = {k: "value", n: 0}
  if len(params.named) > 0 {
    second = default_tuple(f, map(params.named, p => p.e))
  }
  n = len(scope.free)
  if f.s.k == "module" and n == 0 and first.k == "value" and second.k == "value" and not in_loop(f) {
    # This runs only once: the object can be there from the start.
    c = g.c
    place = gen.data_alloc(c, 40)
    gen.data_put(c, place, 26, 4)
    gen.data_put(c, place + 8, info, 8)
    gen.data_put(c, place + 16, first.n, 8)
    gen.data_put(c, place + 24, second.n, 8)
    i64c(f, place)
    return nil
  }
  i64c(f, info)
  i64c(f, n)
  give(f, first)
  give(f, second)
  rt(f, "calls.new")
  if n > 0 {
    t = gen.temp(f)
    gen.local_set(f, t)
    for i, v in scope.free {
      gen.local_get(f, t)
      op(f, wasm.WRAP)
      gen.local_get(f, cell_of(f, v))
      gen.memory_at(f, wasm.STORE, 3, 32 + 8 * i)
    }
    gen.local_get(f, t)
  }
}

fn in_loop(f) {
  return any(f.around, x => x.k == "loop")
}

# The values of parameters that are not given, as a tuple (nil: there is
# none), or 0 when there are no such parameters.
fn default_tuple(f, items) {
  if len(items) == 0 {
    return {k: "value", n: 0}
  }
  known = []
  for x in items {
    if x == nil {
      push(known, MISSING)
    } else {
      n = data.constant(f.g, x)
      if n == nil {
        known = nil
        break
      }
      push(known, n)
    }
  }
  if known != nil {
    return {k: "value", n: data.tuple(f.g, known)}
  }
  kept = []
  for x in items {
    if x == nil {
      push(kept, {k: "value", n: MISSING})
    } else {
      push(kept, keep(f, x))
    }
  }
  i64c(f, len(items))
  rt(f, "errors.tuple")
  fill(f, kept, 0)
  t = gen.temp(f)
  gen.local_set(f, t)
  return gen.held(t, 0)
}

# ---------------------------------------------------------------- comprehensions

fn comprehension(f, e) {
  r = gen.temp(f)
  if e.k == "listcomp" {
    i64c(f, 0)
    rt(f, "lists.new")
  } else if e.k == "setcomp" {
    rt(f, "sets.new_set")
  } else {
    rt(f, "dicts.new")
  }
  gen.local_set(f, r)
  first = keep_iterator(f, e.fors[1].iter)
  old = f.s
  f.s = e.scope
  give_places(f, e.scope)
  comp_loop(f, e, 1, first, r)
  f.s = old
  # Its variables are gone.
  gen.local_get(f, r)
}

fn keep_iterator(f, e, later = false) {
  x = keep(f, e)
  note(f, e)
  give(f, x)
  if later {
    rt(f, "waiting.aiter")
  } else {
    rt(f, "loops.iter")
  }
  it = lasting(f)
  gen.local_set(f, it)
  return it
}

# At the start of each round of a loop: somebody may have pressed Ctrl+C.
# Functions look for it when they are called (enter_frame).
# In a module, others may go on after many rounds.
fn look_for_signals(f, e) {
  if f.c.native {
    gen.global_get(f, gen.global(f.c, "core.ROOM_FOR_CALLS"))
  } else if f.c.threads {
    rounds = gen.global(f.c, "py.signals.ROUNDS")
    gen.global_get(f, rounds)
    gen.i64c(f, -1)
    op(f, wasm.ADD)
    gen.global_set(f, rounds)
    gen.global_get(f, rounds)
  } else {
    return nil
  }
  gen.op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  if f.c.native {
    gen.op(f, native.RARE)
  }
  now = f.now
  note(f, e)
  rt(f, "signals.look")
  op(f, wasm.DROP)
  gen.close(f)
  if f.now != now {
    f.now = 0
  }
}

fn comp_loop(f, e, i, it, r) {
  part = e.fors[i]
  out = label(f, "break")
  again = label(f, "loop")
  gen.open(f, out, wasm.BLOCK, wasm.NOTHING)
  gen.open(f, again, wasm.LOOP, wasm.NOTHING)
  gen.rest_point(f, 0)
  b = gen.loop_start(f)
  # A generator that goes on is at its yield in the innermost loop.
  pending = f.pending
  here = guard(f, pending)
  look_for_signals(f, part.iter)
  next_item(f, part.iter, it, out, part.target)
  for c in part.ifs {
    condition(f, c)
    op(f, wasm.I32_EQZ)
    gen.br_if_to(f, again)
  }
  inner = 0
  if i < len(e.fors) {
    inner = keep_iterator(f, e.fors[i + 1].iter)
  }
  end_guard(f, here)
  f.pending = pending
  if i < len(e.fors) {
    comp_loop(f, e, i + 1, inner, r)
  } else if e.k == "dictcomp" {
    x = keep(f, e.key)
    y = keep(f, e.value)
    note(f, e)
    gen.local_get(f, r)
    give(f, x)
    give(f, y)
    rt(f, "dicts.set")
    op(f, wasm.DROP)
  } else if e.k == "genexp" {
    yield_value(f, e, e.e, nil)
  } else {
    x = keep(f, e.e)
    if e.k == "setcomp" {
      note(f, e)
    }
    gen.local_get(f, r)
    give(f, x)
    if e.k == "listcomp" {
      gen.call_rt(f, "core.lpush")
    } else {
      rt(f, "sets.add")
    }
    op(f, wasm.DROP)
  }
  gen.br_to(f, again, 0)
  gen.close(f)
  gen.close(f)
  gen.loop_end(f, b)
}

# Gives the target the next value of the iterator in the place `it`, or goes
# to the block `out` when there is none. e is the place in the program.
fn next_item(f, e, it, out, t) {
  x = gen.temp(f)
  note(f, e)
  gen.local_get(f, it)
  rt(f, "loops.next")
  gen.local_tee(f, x)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.br_if_to(f, out)
  give_to(f, t, gen.held(x, 0))
}

fn generator_expression(f, e) {
  scope = e.scope
  first = keep_iterator(f, e.fors[1].iter, e.fors[1].wait)
  n = len(scope.free)
  target = function_of(f.g, scope)
  if n > 0 {
    i64c(f, info_of(f.g, scope))
    i64c(f, n)
    i64c(f, 0)
    i64c(f, 0)
    rt(f, "calls.new")
    t = gen.temp(f)
    gen.local_set(f, t)
    for i, v in scope.free {
      gen.local_get(f, t)
      op(f, wasm.WRAP)
      gen.local_get(f, cell_of(f, v))
      gen.memory_at(f, wasm.STORE, 3, 32 + 8 * i)
    }
    gen.local_get(f, t)
    gen.global_set(f, gen.global(f.c, "core.SELF"))
  }
  gen.local_get(f, first)
  gen.call(f, target)
}

# ---------------------------------------------------------------- statements

# Why a finally part runs: how the statements before it were left.
let WHY = {"return": 1, "break": 2, "continue": 3}
let RAISED = 4

fn body(f, stmts) {
  if stmts == nil {
    return nil
  }
  if f.target == nil {
    for s in stmts {
      if f.dead {
        return nil
      }
      statement(f, s)
    }
  } else {
    steps(f, stmts)
  }
}

fn statement(f, s) {
  used = f.used
  lasting_now = len(f.saved)
  k = s.k
  if k == "expr" {
    if s.e.k == "call" and f.g.waits {
      # A coroutine that nobody waits for: `await` is missing.
      expr(f, s.e)
      note(f, s.e)
      rt(f, "waiting.dropped")
      op(f, wasm.DROP)
    } else if not (s.e.k in ["str", "const", "int", "held", "value"]) {
      effect(f, s.e)
    }
  } else if k == "assign" {
    assign(f, s)
  } else if k == "aug" {
    augmented(f, s)
  } else if k == "if" {
    if_statement(f, s)
  } else if k == "for" {
    for_loop(f, s)
  } else if k == "while" {
    while_loop(f, s)
  } else if k == "return" {
    if s.e == nil {
      i64c(f, NONE)
    } else {
      plain_call(f, s, s.e)
      expr(f, s.e)
    }
    gen.local_set(f, f.result)
    leave(f, "return")
  } else if k == "break" or k == "continue" {
    leave(f, k)
  } else if k == "def" {
    def_statement(f, s)
  } else if k == "class" {
    class_statement(f, s)
  } else if k == "try" {
    try_statement(f, s)
  } else if k == "with" {
    with_item(f, s, 1)
  } else if k == "raise" {
    raise_statement(f, s)
  } else if k == "assert" {
    assert_statement(f, s)
  } else if k == "del" {
    for t in s.items {
      delete(f, t)
    }
  } else if k == "ann" {
    annotated(f, s)
  } else if k == "import" {
    import_statement(f, s)
  } else if k == "from" {
    from_statement(f, s)
  } else if k == "match" {
    match_statement(f, s)
  } else if k == "yield to" {
    yield_value(f, s.node, s.e, s.place)
  } else if k == "yield from to" {
    yield_all(f, s.node, s.e, s.place)
  } else if k == "set" {
    expr(f, s.e)
    gen.local_set(f, s.place)
  } else if k == "add to" {
    add_to(f, s)
  } else if k == "in scope" {
    in_scope(f, s)
  } else if not (k in ["pass", "global", "nonlocal"]) {
    not_yet(f, s, "the statement " + k)
  }
  f.used = used
  while len(f.saved) > lasting_now {
    pop(f.saved)
  }
}

# Something that this compiler cannot do yet: the program says so when it
# comes there.
fn not_yet(f, s, what) {
  note(f, s)
  i64c(f, data.text(f.g, what))
  rt(f, "functions.not_supported")
  op(f, wasm.DROP)
}

# When a call is all that a line has besides `return` or `x =`, tracebacks do
# not mark it.
fn plain_call(f, s, e) {
  if e.k == "call" {
    if e.f.k == "name" and s.a.line == e.a.line and trim(f.u.s.lines[s.a.line][1..s.a.col]) == "" {
      e.bare = true
    }
  }
}

# A place that keeps its value until the end of the statement, also while a
# generator waits.
fn lasting(f) {
  i = gen.new_local(f)
  if f.target != nil {
    push(f.saved, i)
    if len(f.saved) > f.most_saved {
      f.most_saved = len(f.saved)
    }
  }
  return i
}

fn assign(f, s) {
  t = s.targets[1]
  if len(s.targets) == 1 {
    if t.k == "name" {
      plain_call(f, s, s.e)
      expr(f, s.e)
      store_var(f, t.v)
      return nil
    }
    if (t.k == "tuple" or t.k == "list") and (s.e.k == "tuple" or s.e.k == "list") {
      if len(t.items) == len(s.e.items) and not has_star(t.items) and not has_star(s.e.items) {
        # a, b = b, a needs no tuple.
        values = []
        for x in s.e.items {
          push(values, copied(f, x))
        }
        for i, x in t.items {
          give_to(f, x, values[i])
        }
        return nil
      }
    }
  }
  x = keep(f, s.e)
  for y in s.targets {
    give_to(f, y, x)
  }
}

# Like keep, but the value stays when a variable changes.
fn copied(f, e) {
  known = known_value(f, e)
  if known != nil {
    return known
  }
  expr(f, e)
  place = gen.temp(f)
  gen.local_set(f, place)
  return gen.held(place, 0)
}

fn augmented(f, s) {
  t = s.l
  o = nil
  i = nil
  if t.k == "attr" {
    o = keep(f, t.e)
  } else if t.k == "index" {
    o = keep(f, t.e)
    i = keep(f, t.i)
  }
  x = nil
  if has(s, "left") {
    x = s.left
  } else {
    if t.k == "attr" {
      get_attribute(f, t, o, t.name)
    } else if t.k == "index" {
      item(f, t, o, i)
    } else {
      x = own_place(f, t)
      if x == nil {
        load_name(f, t)
      } else {
        x = gen.held(x, 0)
      }
    }
    if x == nil {
      place = gen.temp(f)
      gen.local_set(f, place)
      x = gen.held(place, 0)
    }
  }
  y = keep(f, s.r)
  arithmetic(f, s, s.op, x, y, true)
  if t.k == "name" {
    store_var(f, t.v)
    return nil
  }
  place = gen.temp(f)
  gen.local_set(f, place)
  r = gen.held(place, 0)
  if t.k == "attr" {
    set_attribute(f, t, o, t.name, r)
  } else {
    set_item(f, t, o, i, r)
  }
}

fn if_statement(f, s) {
  if f.pending {
    if_with_steps(f, s)
    return nil
  }
  known = nil
  if s.c.k == "const" or s.c.k == "int" {
    known = s.c.v == "True" or s.c.k == "int" and s.c.v != 0
  }
  if known != nil {
    if known {
      body(f, s.body)
    } else {
      body(f, s.els)
    }
    return nil
  }
  condition(f, s.c)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  b = gen.split_ways(f)
  body(f, s.body)
  ended = f.dead
  f.dead = false
  after_body = f.now
  if s.els != nil and len(s.els) > 0 {
    op(f, wasm.ELSE)
    gen.next_way(f, b)
    body(f, s.els)
    gen.join_ways(f, b)
    if ended {
      f.now = 0
    }
    f.dead = f.dead and ended
  } else {
    only_maybe(f, b)
    if ended {
      # Only the way without the body goes on.
      f.now = b.now
    }
  }
  gen.close(f)
}

fn while_loop(f, s) {
  out = label(f, "break")
  over = out
  again = label(f, "loop")
  gen.open(f, out, wasm.BLOCK, wasm.NOTHING)
  els = s.els != nil and len(s.els) > 0
  if els {
    over = label(f, "else")
    gen.open(f, over, wasm.BLOCK, wasm.NOTHING)
  }
  pending = f.pending
  before_else(f, s, over, () => while_rounds(f, s, out, over, again))
  if els {
    gen.close(f)
    f.pending = pending
    body(f, s.els)
    f.dead = false
  }
  gen.close(f)
  f.now = 0
}

# The rounds of a loop. When a generator has a yield in the else part and is
# on its way there, it goes past them.
fn before_else(f, s, over, make_it) {
  if not f.pending or count_block(s.els) == 0 {
    make_it()
    return nil
  }
  made = aside(f, make_it)
  jump_between(f, made.last + 1, 1000000, over)
  add_code(f, made)
}

fn while_rounds(f, s, out, over, again) {
  gen.open(f, again, wasm.LOOP, wasm.NOTHING)
  gen.rest_point(f, 0)
  b = gen.loop_start(f)
  pending = f.pending
  here = guard(f, pending)
  look_for_signals(f, s.c)
  end_guard(f, here)
  if has(s, "pre") {
    body(f, s.pre)
  }
  if not (s.c.k == "const" and s.c.v == "True" or s.c.k == "int" and s.c.v != 0) {
    here = guard(f, pending)
    condition(f, s.c)
    op(f, wasm.I32_EQZ)
    gen.br_if_to(f, over)
    end_guard(f, here)
  }
  push(f.around, {k: "loop", out: out, again: again})
  f.pending = pending
  body(f, s.body)
  pop(f.around)
  if not f.dead {
    gen.br_to(f, again, 0)
  }
  gen.close(f)
  gen.loop_end(f, b)
}

fn for_loop(f, s) {
  out = label(f, "break")
  over = out
  again = label(f, "loop")
  pending = f.pending
  here = guard(f, pending)
  numbers = range_start(f, s)
  it = nil
  if numbers == nil {
    it = lasting(f)
    x = keep(f, s.iter)
    note(f, s.iter)
    give(f, x)
    rt(f, "loops.iter")
    gen.local_set(f, it)
  }
  end_guard(f, here)
  gen.open(f, out, wasm.BLOCK, wasm.NOTHING)
  els = s.els != nil and len(s.els) > 0
  if els {
    over = label(f, "else")
    gen.open(f, over, wasm.BLOCK, wasm.NOTHING)
  }
  before_else(f, s, over, () => for_rounds(f, s, numbers, it, out, over, again))
  if els {
    gen.close(f)
    f.pending = pending
    body(f, s.els)
    f.dead = false
  }
  gen.close(f)
  f.now = 0
}

fn for_rounds(f, s, numbers, it, out, over, again) {
  gen.open(f, again, wasm.LOOP, wasm.NOTHING)
  gen.rest_point(f, 0)
  b = gen.loop_start(f)
  pending = f.pending
  here = guard(f, pending)
  look_for_signals(f, s.iter)
  if numbers == nil {
    next_item(f, s.iter, it, over, s.target)
  } else {
    next_number(f, s, numbers, over)
  }
  end_guard(f, here)
  push(f.around, {k: "loop", out: out, again: again})
  f.pending = pending
  body(f, s.body)
  pop(f.around)
  if not f.dead {
    gen.br_to(f, again, 0)
  }
  gen.close(f)
  gen.loop_end(f, b)
}

# for x in range(a, b, step), when the step is known: numbers of the usual
# size are counted without an iterator. Returns the places that the loop
# needs, or nil when it is another kind of loop.
fn range_start(f, s) {
  e = s.iter
  if e.k != "call" or e.f.k != "name" or len(e.kws) > 0 or has_star(e.args) {
    return nil
  }
  if e.f.v.k != "builtin" or e.f.v.name != "range" or len(e.args) == 0 or len(e.args) > 3 {
    return nil
  }
  step = 1
  if len(e.args) == 3 {
    known = known_value(f, e.args[3])
    if known == nil or known.k != "int" or known.v == 0 or known.v > 1000000000 or known.v < -1000000000 {
      return nil
    }
    step = known.v
  }
  values = map(e.args, x => copied(f, x))
  a = {k: "int", v: 0, line: 0}
  b = values[1]
  if len(values) > 1 {
    a = values[1]
    b = values[2]
  }
  r = {it: lasting(f), i: lasting(f), n: lasting(f), step: step}
  give(f, a)
  gen.local_set(f, r.i)
  give(f, b)
  gen.local_set(f, r.n)
  # Not larger than 60 bits, so that one step more fits too.
  gen.fast_start(f, wasm.NOTHING)
  gen.both_small(f, gen.held(r.i, 0), gen.held(r.n, 0))
  gen.local_get(f, r.n)
  i64c(f, 2305843009213693952)
  op(f, wasm.ADD)
  i64c(f, 4611686018427387904)
  op(f, wasm.GE_U)
  gen.br_if_to(f, "slow")
  i64c(f, 0)
  gen.local_set(f, r.it)
  gen.fast_end(f)
  now = rare(f)
  note(f, e)
  give(f, values[1])
  if len(values) > 1 {
    give(f, values[2])
  } else {
    i64c(f, MISSING)
  }
  if len(values) > 2 {
    give(f, values[3])
  } else {
    i64c(f, MISSING)
  }
  rt(f, "loops.b_range")
  rt(f, "loops.iter")
  gen.local_set(f, r.it)
  rare_end(f, now)
  gen.close(f)
  return r
}

fn next_number(f, s, r, out) {
  x = gen.temp(f)
  gen.local_get(f, r.it)
  op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  gen.local_get(f, r.i)
  gen.local_get(f, r.n)
  if r.step > 0 {
    op(f, wasm.GE)
  } else {
    op(f, wasm.LE)
  }
  gen.br_if_to(f, out)
  gen.local_get(f, r.i)
  gen.local_tee(f, x)
  i64c(f, 2 * r.step)
  op(f, wasm.ADD)
  gen.local_set(f, r.i)
  op(f, wasm.ELSE)
  now = rare(f)
  note(f, s.iter)
  gen.local_get(f, r.it)
  rt(f, "loops.next")
  gen.local_tee(f, x)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.br_if_to(f, out)
  rare_end(f, now)
  gen.close(f)
  give_to(f, s.target, gen.held(x, 0))
}

# Leaves the statements around this one: for `return` all of the function's,
# for `break` and `continue` those up to the loop.
fn leave(f, kind) {
  i = len(f.around)
  while i >= 1 {
    x = f.around[i]
    if x.k == "loop" and kind != "return" {
      if kind == "break" {
        gen.br_to(f, x.out, 0)
      } else {
        gen.br_to(f, x.again, 0)
      }
      f.dead = true
      return nil
    }
    if x.k == "handler" {
      end_handler(f, x, i)
    } else if x.k == "finally" {
      # Its statements run first.
      i64c(f, WHY[kind])
      gen.local_set(f, x.why)
      x.kinds[kind] = true
      gen.br_to(f, x.name, 0)
      f.dead = true
      return nil
    }
    i -= 1
  }
  gen.br_to(f, "return", 0)
  f.dead = true
}

# ---------------------------------------------------------------- exceptions

# Puts on the stack the exception that the statements around number i of
# f.around are dealing with (0: none).
fn handled_around(f, i) {
  while i >= 1 {
    if f.around[i].k == "handler" {
      gen.local_get(f, f.around[i].exc)
      return nil
    }
    i -= 1
  }
  gen.local_get(f, f.entry)
}

# The end of an except block, number i of f.around.
fn end_handler(f, x, i) {
  handled_around(f, i - 1)
  gen.global_set(f, gen.global(f.c, "py.errors.HANDLING"))
  if x.name != nil {
    i64c(f, MISSING)
    store_var(f, x.name)
  }
}

# The exception on the stack goes to the place `exc`: the functions that it
# has left are over, and this function deals with it now.
fn take(f, exc) {
  gen.local_set(f, exc)
  gen.close(f)
  f.now = 0
  f.dead = false
  gen.local_get(f, exc)
  gen.local_get(f, f.fp)
  rt(f, "errors.caught")
  gen.global_set(f, gen.global(f.c, "py.errors.HANDLING"))
}

# Nothing here wants the exception: it goes on.
fn go_on(f, exc) {
  gen.local_get(f, exc)
  gen.local_get(f, f.fp)
  rt(f, "errors.go_on")
  op(f, wasm.DROP)
}

fn try_statement(f, s) {
  if s.star {
    not_yet(f, s, "except*")
    return nil
  }
  if s.fin == nil or len(s.fin) == 0 {
    try_except(f, s)
  } else {
    try_finally(f, s)
  }
}

fn try_except(f, s) {
  exc = lasting(f)
  done = label(f, "tried")
  els = label(f, "else")
  start = len(f.trail)
  pending = f.pending
  gen.open(f, done, wasm.BLOCK, wasm.NOTHING)
  gen.open(f, els, wasm.BLOCK, wasm.NOTHING)
  jumps = pending and (count_all(map(s.handlers, h => h.body)) > 0 or count_block(s.els) > 0)
  handling = label(f, "caught")
  first = nil
  if jumps {
    gen.open(f, handling, wasm.BLOCK, wasm.NOTHING)
  }
  first = aside(f, () => tried(f, s.body, exc, els))
  ended = first.ended
  known = gen.undo(f, start)
  # The handlers.
  if jumps {
    pop(f.frames)
  }
  push(f.around, {k: "handler", exc: exc, name: nil})
  rest = aside(f, () => handlers(f, s, exc, done, pending))
  pop(f.around)
  if jumps {
    push(f.frames, handling)
    if first.last < rest.last {
      # A generator goes on in one of the handlers.
      jump_between(f, first.last + 1, rest.last, handling)
    }
    if count_block(s.els) > 0 {
      jump_between(f, rest.last + 1, 1000000, els)
    }
  }
  add_code(f, first)
  if jumps {
    gen.close(f)
  }
  add_code(f, rest)
  gen.close(f)
  f.dead = ended
  gen.learn(f, known)
  f.now = 0
  f.pending = pending
  if not ended {
    body(f, s.els)
  }
  gen.close(f)
  gen.undo(f, start)
  f.now = 0
  f.dead = f.dead and rest.ended
}

# The statements after `try:`, and what is done first with an exception.
fn tried(f, stmts, exc, els) {
  gen.open(f, "try", wasm.TRY, wasm.NOTHING)
  body(f, stmts)
  ended = f.dead
  if not f.dead {
    gen.br_to(f, els, 0)
  }
  gen.start_catch(f)
  take(f, exc)
  return ended
}

fn handlers(f, s, exc, done, pending) {
  start = len(f.trail)
  x = f.around[len(f.around)]
  ended = true
  all_taken = false
  for h in s.handlers {
    next = nil
    made = nil
    if h.type != nil {
      next = label(f, "next")
      gen.open(f, next, wasm.BLOCK, wasm.NOTHING)
    }
    f.pending = pending and count_block(h.body) > 0
    here = nil
    made = aside(f, () => handler_body(f, h, x, exc))
    if h.type == nil {
      all_taken = true
      add_code(f, made)
    } else {
      if pending {
        # A generator that goes on in this block does not look again.
        gen.local_get(f, f.target)
        op(f, wasm.EQZ)
        gen.open(f, "if", wasm.IF, wasm.NOTHING)
        fits_type(f, h, exc, next)
        op(f, wasm.ELSE)
        gen.local_get(f, f.target)
        i64c(f, made.last)
        op(f, wasm.GT)
        gen.br_if_to(f, next)
        gen.close(f)
      } else {
        fits_type(f, h, exc, next)
      }
      add_code(f, made)
    }
    f.dead = made.ended
    if not f.dead {
      x.name = h_name(h)
      end_handler(f, x, len(f.around))
      gen.br_to(f, done, 0)
      ended = false
    }
    x.name = nil
    f.dead = false
    f.now = 0
    gen.undo(f, start)
    if h.type != nil {
      gen.close(f)
    }
  }
  if not all_taken {
    go_on(f, exc)
  }
  return ended
}

fn h_name(h) {
  if h.name == nil {
    return nil
  }
  return h.v
}

fn fits_type(f, h, exc, next) {
  t = keep(f, h.type)
  note(f, h.type)
  gen.local_get(f, exc)
  give(f, t)
  rt(f, "errors.fits")
  op(f, wasm.EQZ)
  gen.br_if_to(f, next)
}

fn handler_body(f, h, x, exc) {
  if h.name != nil {
    here = guard(f, f.pending)
    gen.local_get(f, exc)
    store_var(f, h.v)
    end_guard(f, here)
    x.name = h.v
  }
  body(f, h.body)
  return f.dead
}

# try … finally …: the last part is there once. `why` says how the first
# one was left, and the end goes on that way.
fn try_finally(f, s) {
  why = lasting(f)
  exc = lasting(f)
  kept = lasting(f)
  name = label(f, "finally")
  pending = f.pending
  start = len(f.trail)
  here = guard(f, pending)
  i64c(f, 0)
  gen.local_set(f, why)
  handled_around(f, len(f.around))
  gen.local_set(f, exc)
  end_guard(f, here)
  x = {k: "finally", why: why, name: name, kinds: {}}
  gen.open(f, name, wasm.BLOCK, wasm.NOTHING)
  push(f.around, x)
  f.pending = pending
  first = aside(f, () => tried_all(f, s, exc, name))
  pop(f.around)
  if pending and count_block(s.fin) > 0 {
    jump_between(f, first.last + 1, 1000000, name)
  }
  add_code(f, first)
  i64c(f, RAISED)
  gen.local_set(f, why)
  gen.close(f)
  known = gen.undo(f, start)
  f.now = 0
  f.dead = false
  f.pending = pending and count_block(s.fin) > 0
  here = guard(f, f.pending)
  gen.local_get(f, f.result)
  gen.local_set(f, kept)
  end_guard(f, here)
  push(f.around, {k: "handler", exc: exc, name: nil})
  body(f, s.fin)
  pop(f.around)
  if not f.dead {
    gen.local_get(f, why)
    i64c(f, RAISED)
    op(f, wasm.EQ)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    go_on(f, exc)
    gen.close(f)
    go_on_leaving(f, x, kept)
    f.dead = first.ended
  }
  gen.learn(f, known)
  f.now = 0
}

fn tried_all(f, s, exc, name) {
  gen.open(f, "try", wasm.TRY, wasm.NOTHING)
  if len(s.handlers) > 0 {
    try_except(f, s)
  } else {
    body(f, s.body)
  }
  ended = f.dead
  if not f.dead {
    gen.br_to(f, name, 0)
  }
  gen.start_catch(f)
  take(f, exc)
  return ended
}

# After a finally part: a return, break or continue goes on.
fn go_on_leaving(f, x, kept) {
  for kind in ["return", "break", "continue"] {
    if has(x.kinds, kind) {
      gen.local_get(f, x.why)
      i64c(f, WHY[kind])
      op(f, wasm.EQ)
      gen.open(f, "if", wasm.IF, wasm.NOTHING)
      if kind == "return" {
        gen.local_get(f, kept)
        gen.local_set(f, f.result)
      }
      leave(f, kind)
      f.dead = false
      gen.close(f)
    }
  }
}

# with a as x, b as y: item number i and what is in it.
fn with_item(f, s, i) {
  if i > len(s.items) {
    body(f, s.body)
    return nil
  }
  data.use_name(f.g, "__enter__")
  data.use_name(f.g, "__exit__")
  e = s.items[i].e
  why = lasting(f)
  exc = lasting(f)
  kept = lasting(f)
  exit_it = lasting(f)
  v = gen.temp(f)
  name = label(f, "finally")
  done = label(f, "tried")
  pending = f.pending
  here = guard(f, pending)
  m = keep(f, e)
  note(f, e)
  give(f, m)
  rt(f, "contexts.enter")
  gen.local_set(f, v)
  gen.global_get(f, gen.global(f.c, "py.contexts.EXIT"))
  gen.local_set(f, exit_it)
  i64c(f, 0)
  gen.local_set(f, why)
  end_guard(f, here)
  start = len(f.trail)
  x = {k: "finally", why: why, name: name, kinds: {}}
  gen.open(f, done, wasm.BLOCK, wasm.NOTHING)
  gen.open(f, name, wasm.BLOCK, wasm.NOTHING)
  push(f.around, x)
  gen.open(f, "try", wasm.TRY, wasm.NOTHING)
  if s.items[i].l != nil {
    here = guard(f, pending)
    give_to(f, s.items[i].l, gen.held(v, 0))
    end_guard(f, here)
  }
  f.pending = pending
  with_item(f, s, i + 1)
  ended = f.dead
  if not f.dead {
    gen.br_to(f, name, 0)
  }
  gen.start_catch(f)
  pop(f.around)
  take(f, exc)
  gen.undo(f, start)
  # __exit__ gets the exception, and may say that it is dealt with.
  push(f.around, {k: "handler", exc: exc, name: nil})
  note(f, e)
  gen.local_get(f, exit_it)
  gen.local_get(f, exc)
  rt(f, "contexts.leave_with")
  op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  go_on(f, exc)
  gen.close(f)
  end_handler(f, f.around[len(f.around)], len(f.around))
  pop(f.around)
  gen.br_to(f, done, 0)
  gen.close(f)
  f.now = 0
  gen.local_get(f, f.result)
  gen.local_set(f, kept)
  note(f, e)
  gen.local_get(f, exit_it)
  rt(f, "contexts.leave")
  op(f, wasm.DROP)
  go_on_leaving(f, x, kept)
  gen.close(f)
  f.now = 0
  f.dead = false
}

fn raise_statement(f, s) {
  if s.e == nil {
    note(f, s)
    rt(f, "errors.raise_again")
  } else {
    x = keep(f, s.e)
    y = nil
    if s.from != nil {
      y = keep(f, s.from)
    }
    note(f, s)
    give(f, x)
    if y == nil {
      rt(f, "errors.raise_value")
    } else {
      give(f, y)
      rt(f, "errors.raise_from")
    }
  }
  op(f, wasm.DROP)
  gen.br_to(f, "return", 0)
  f.dead = true
}

fn assert_statement(f, s) {
  condition(f, s.e)
  op(f, wasm.I32_EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  b = gen.split_ways(f)
  rare(f)
  x = {k: "value", n: MISSING}
  if s.msg != nil {
    x = keep(f, s.msg)
  }
  note(f, s.e)
  give(f, x)
  rt(f, "errors.not_so")
  op(f, wasm.DROP)
  gen.undo(f, b.start)
  f.now = b.now
  gen.close(f)
}

fn delete(f, t) {
  k = t.k
  if k == "name" {
    v = t.v
    if v.k == "class" {
      note(f, t)
      gen.local_get(f, f.ns)
      i64c(f, data.text(f.g, v.name))
      rt(f, "classes.take")
      op(f, wasm.DROP)
      return nil
    }
    load_place(f, v)
    i64c(f, MISSING)
    op(f, wasm.EQ)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    now = rare(f)
    note(f, t)
    i64c(f, data.text(f.g, v.name))
    if v.k == "module" {
      rt(f, "errors.no_name")
    } else if has(f.places, v.id) {
      rt(f, "errors.unbound_local")
    } else {
      rt(f, "errors.unbound_free")
    }
    op(f, wasm.DROP)
    rare_end(f, now)
    gen.close(f)
    x = gen.temp(f)
    i64c(f, MISSING)
    gen.local_set(f, x)
    store_from(f, v, x)
  } else if k == "attr" {
    o = keep(f, t.e)
    note(f, t)
    give(f, o)
    data.use_name(f.g, t.name)
    i64c(f, data.text(f.g, t.name))
    rt(f, "types.delete")
    op(f, wasm.DROP)
  } else if k == "index" {
    o = keep(f, t.e)
    i = keep(f, t.i)
    note(f, t)
    give(f, o)
    give(f, i)
    rt(f, "ops.delete_item")
    op(f, wasm.DROP)
  } else {
    for x in t.items {
      delete(f, x)
    }
  }
}

fn annotated(f, s) {
  t = s.l
  if s.e != nil {
    x = keep(f, s.e)
    give_to(f, t, x)
  } else if t.k == "attr" {
    keep(f, t.e)
  } else if t.k == "index" {
    keep(f, t.e)
    keep(f, t.i)
  }
  scope = f.s
  if scope.k == "class" and t.k == "name" and s.plain {
    if has(f.u.w.futures, "annotations") {
      x = {k: "value", n: data.text(f.g, source_text(f, s.ann))}
    } else {
      x = keep(f, s.ann)
    }
    gen.local_get(f, f.ns)
    i64c(f, data.text(f.g, t.v.name))
    give(f, x)
    rt(f, "classes.annotate")
    op(f, wasm.DROP)
  } else if scope.k == "module" {
    if t.k == "name" and s.plain and (f.g.all_names or has(f.g.reads, "__annotations__")) {
      if has(f.u.w.futures, "annotations") {
        x = {k: "value", n: data.text(f.g, source_text(f, s.ann))}
      } else {
        x = keep(f, s.ann)
      }
      i64c(f, f.u.dict)
      i64c(f, data.text(f.g, t.v.name))
      give(f, x)
      rt(f, "imports.annotate")
      op(f, wasm.DROP)
      return nil
    }
    annotation(f, s.ann)
  }
}

# Works out the type of a parameter or variable, for the mistakes in it.
fn annotation(f, e) {
  if e == nil or has(f.u.w.futures, "annotations") {
    return nil
  }
  if quiet(e) or e.k == "name" and (e.v.k == "builtin" or is_sure(f, e.v)) {
    return nil
  }
  keep(f, e)
}

# Whether a statement of a class, or one in it, gives a name a type.
fn has_annotation(s) {
  if s.k == "ann" {
    return s.l.k == "name" and s.plain
  }
  if s.k == "def" or s.k == "class" {
    return false
  }
  for part in ["body", "els", "fin"] {
    x = get(s, part)
    if type(x) == "list" {
      if any(x, has_annotation) {
        return true
      }
    }
  }
  return any(get(s, "cases", []) + get(s, "handlers", []), x => any(x.body, has_annotation))
}

# How an expression is written in the program.
fn source_text(f, e) {
  s = f.u.s
  if e.a.line == e.z.end_line {
    return s.lines[e.a.line][e.a.col + 1..e.z.end_col]
  }
  out = [s.lines[e.a.line][e.a.col + 1..len(s.lines[e.a.line])]]
  for i in e.a.line + 1..<e.z.end_line {
    push(out, trim(s.lines[i]))
  }
  push(out, trim(s.lines[e.z.end_line][1..e.z.end_col]))
  return join(out, " ")
}

# ---------------------------------------------------------------- def and class

fn def_statement(f, d) {
  marks = keep_all(f, d.marks)
  type_names(f, d)
  wanted = f.g.all_names or has(f.g.reads, "__annotations__")
  notes = []
  for p in in_order(d.params) + [{name: "return", ann: d.returns}] {
    if p.ann != nil {
      if not wanted {
        annotation(f, p.ann)
      } else if has(f.u.w.futures, "annotations") {
        push(notes, {name: p.name, e: {k: "value", n: data.text(f.g, source_text(f, p.ann))}})
      } else {
        push(notes, {name: p.name, e: keep(f, p.ann)})
      }
    }
  }
  function_object(f, d.scope, d.params)
  keep_type_names(f, d)
  if len(notes) > 0 {
    x = gen.temp(f)
    gen.local_set(f, x)
    rt(f, "dicts.new")
    t = gen.temp(f)
    gen.local_set(f, t)
    for y in notes {
      gen.local_get(f, t)
      i64c(f, data.text(f.g, y.name))
      give(f, y.e)
      rt(f, "dicts.set_name")
      op(f, wasm.DROP)
    }
    gen.local_get(f, x)
    i64c(f, data.text(f.g, "__annotations__"))
    gen.local_get(f, t)
    rt(f, "calls.set_function_own")
    op(f, wasm.DROP)
    gen.local_get(f, x)
  }
  decorated(f, d, marks)
  store_var(f, d.v)
}

# The parameters in the order in which their types are worked out.
fn in_order(params) {
  out = []
  for i, p in params.plain {
    if i > params.before {
      push(out, p)
    }
  }
  for i, p in params.plain {
    if i <= params.before {
      push(out, p)
    }
  }
  if params.rest != nil {
    push(out, params.rest)
  }
  out += params.named
  if params.others != nil {
    push(out, params.others)
  }
  return out
}

# The object on the stack goes through the decorators, the last one first.
fn decorated(f, d, marks) {
  i = len(marks)
  while i >= 1 {
    x = gen.temp(f)
    gen.local_set(f, x)
    note(f, d.marks[i])
    give(f, marks[i])
    gen.local_get(f, x)
    rt(f, "calls.call1")
    i -= 1
  }
}

# The names in brackets after the name of a def or class statement.
fn type_names(f, d) {
  if len(d.types) == 0 {
    return nil
  }
  give_places(f, d.type_scope)
  for t in d.types {
    expr(f, t.made)
    store_var(f, t.v)
  }
}

# Those of the function on the stack, for a program that asks for them.
fn keep_type_names(f, d) {
  if len(d.types) == 0 or not (f.g.all_names or has(f.g.reads, "__type_params__")) {
    return nil
  }
  x = gen.temp(f)
  gen.local_set(f, x)
  gen.local_get(f, x)
  i64c(f, data.text(f.g, "__type_params__"))
  i64c(f, len(d.types))
  rt(f, "errors.tuple")
  t = gen.temp(f)
  gen.local_set(f, t)
  for i, y in d.types {
    gen.local_get(f, t)
    op(f, wasm.WRAP)
    load_name(f, y)
    gen.memory_at(f, wasm.STORE, 3, 8 * i)
  }
  gen.local_get(f, t)
  rt(f, "types.set")
  op(f, wasm.DROP)
  gen.local_get(f, x)
}

let TYPE_OF = {
  int: "int", float: "float", imag: "complex", str: "str", bytes: "bytes",
  tuple: "tuple", list: "list", set: "set", dict: "dict"
}

fn class_statement(f, s) {
  g = f.g
  scope = s.scope
  marks = keep_all(f, s.marks)
  type_names(f, s)
  bases = {k: "value", n: data.tuple(g, [])}
  for b in s.bases {
    # A mistake, but its type is asked to make the class.
    if has(TYPE_OF, b.k) {
      data.use_type(g, TYPE_OF[b.k])
    }
  }
  if has_star(s.bases) {
    list_with_stars(f, s, s.bases)
    rt(f, "lists.as_tuple")
    bases = gen.held(gen.temp(f), 0)
    gen.local_set(f, bases.place)
  } else if len(s.bases) > 0 {
    kept = keep_all(f, s.bases)
    i64c(f, len(kept))
    rt(f, "errors.tuple")
    fill(f, kept, 0)
    bases = gen.held(gen.temp(f), 0)
    gen.local_set(f, bases.place)
  }
  given = bases
  if len(s.bases) > 0 {
    note(f, s)
    give(f, given)
    rt(f, "classes.real_bases")
    bases = gen.held(gen.temp(f), 0)
    gen.local_set(f, bases.place)
  }
  named = {k: "value", n: 0}
  if len(s.kws) > 0 {
    named = gen.held(gen.temp(f), 0)
    rt(f, "dicts.new")
    gen.local_set(f, named.place)
    for x in s.kws {
      y = keep(f, x.e)
      give(f, named)
      if x.name == nil {
        give(f, y)
        rt(f, "ops.update_dict")
      } else {
        i64c(f, data.text(g, x.name))
        give(f, y)
        rt(f, "dicts.set_name")
      }
      op(f, wasm.DROP)
    }
  }
  name = data.text(g, s.name)
  note(f, s)
  i64c(f, name)
  give(f, bases)
  give(f, named)
  rt(f, "classes.prepare")
  old = {ns: f.ns, fp: f.fp, s: f.s, around: f.around, often: f.often}
  f.ns = gen.new_local(f)
  gen.local_set(f, f.ns)
  if scope.has_class != nil {
    # The cell that methods with super() take the class from.
    i64c(f, MISSING)
    gen.call_rt(f, "core.cell_new")
    cell = gen.new_local(f)
    gen.local_set(f, cell)
    f.places[scope.has_class.id] = cell
  }
  # Its statements have a frame of their own.
  f.fp = gen.new_local(f)
  f.s = scope
  f.around = []
  f.often = false
  enter_frame(f, info_of(g, scope))
  in_class(f, "__module__", data.text(g, f.u.name))
  in_class(f, "__qualname__", data.text(g, scope.full))
  line = s.a.line
  if len(s.marks) > 0 {
    line = s.marks[1].a.line
  }
  in_class(f, "__firstlineno__", gen.whole_value(g.c, line))
  if any(s.body, has_annotation) {
    gen.local_get(f, f.ns)
    i64c(f, data.text(g, "__annotations__"))
    rt(f, "dicts.new")
    rt(f, "classes.give")
    op(f, wasm.DROP)
  }
  if s.doc != nil {
    in_class(f, "__doc__", data.text(g, s.doc))
  }
  if scope.has_class != nil {
    gen.local_get(f, f.ns)
    i64c(f, data.text(g, "__classcell__"))
    gen.local_get(f, f.places[scope.has_class.id])
    rt(f, "classes.give")
    op(f, wasm.DROP)
  }
  start = len(f.trail)
  dead = f.dead
  body(f, s.body)
  f.dead = dead
  in_class(f, "__static_attributes__", data.names_tuple(g, keys(scope.statics)))
  gen.undo(f, start)
  leave_frame(f)
  place = f.ns
  f.ns = old.ns
  f.fp = old.fp
  f.s = old.s
  f.around = old.around
  f.often = old.often
  f.now = 0
  note(f, s)
  i64c(f, name)
  give(f, given)
  give(f, bases)
  gen.local_get(f, place)
  give(f, named)
  rt(f, "classes.make")
  decorated(f, s, marks)
  store_var(f, s.v)
}

fn in_class(f, name, value) {
  gen.local_get(f, f.ns)
  i64c(f, data.text(f.g, name))
  i64c(f, value)
  rt(f, "classes.give")
  op(f, wasm.DROP)
}

# ---------------------------------------------------------------- modules

# The modules that an import statement goes through.
fn steps_of(x) {
  found = []
  if x.k == "import" {
    for n in x.names {
      found += n.steps
    }
    return found
  }
  found += get(x, "steps", [])
  for n in x.names {
    if get(n, "sub") != nil {
      push(found, n.sub)
    }
  }
  return found
}

# The names of the modules of Python itself that the program needs.
fn own_modules(units) {
  found = {}
  rest = []
  for u in units {
    for x in u.imports {
      for m in steps_of(x) {
        if m.k == "own" {
          push(rest, m.name)
        }
      }
    }
  }
  while len(rest) > 0 {
    name = pop(rest)
    if not has(found, name) {
      found[name] = true
      rest += get(modules.NEEDS, name, [])
    }
  }
  return keys(found)
}

# Gives one of Python's own modules a dict with the names that the program
# may ask for.
fn prepare_own(g, m) {
  for u in g.units {
    for x in u.imports {
      if x.k == "from" and len(get(x, "steps", [])) > 0 {
        from = x.steps[len(x.steps)]
        if from.k == "own" and from.name == m.name {
          for n in x.names {
            m.wanted[n.name] = true
            for y in get(n, "into", []) {
              m.wanted[y.name] = true
            }
          }
        }
      }
    }
  }
  items = [{name: "__name__", value: data.text(g, modules.shown(m.name))}]
  for name in modules.names_in(m.name) {
    if has(g.reads, name) or has(m.wanted, name) or has(g.changed, name) {
      push(items, {name: name, value: item_value(g, m, name)})
    }
  }
  m.dict = module_dict_of(g, items, m.at)
}

# A dict of a module with these variables: its address. `at` gets where each
# value is.
fn module_dict_of(g, items, at) {
  c = g.c
  made = data.module_dict(g, items)
  for x in items {
    at[x.name] = made.at[x.name]
  }
  dict = gen.data_alloc(c, 40)
  gen.data_put(c, dict, data.K_DICT, 4)
  gen.data_put(c, dict + 8, made.count, 4)
  gen.data_put(c, dict + 12, made.room, 4)
  gen.data_put(c, dict + 16, made.entries, 8)
  gen.data_put(c, dict + 36, data.IS_MODULE, 4)
  return dict
}

# The program may ask for any name: the other ones go to a second dict.
fn add_other_names(g, m) {
  items = []
  for name in modules.names_in(m.name) {
    if not has(m.at, name) {
      push(items, {name: name, value: item_value(g, m, name)})
    }
  }
  if len(items) > 0 {
    gen.data_put(g.c, m.dict + 24, module_dict_of(g, items, m.at), 8)
  }
}

# What a name of one of Python's own modules is: the value that it has from
# the start, or MISSING when it is made when the program starts.
fn item_value(g, m, name) {
  if has(m.values, name) {
    return m.values[name]
  }
  what = modules.item(m.name, name)
  v = MISSING
  if type(what) == "string" {
    line = what
    shown = modules.shown(m.name) + "." + name
    r = library.read(line, false)
    flags = 0
    if m.name == "random" {
      # In Python these are methods of an object that nobody sees.
      shown = "Random." + name
      if r.how == library.LIKE_PYTHON {
        flags = data.HIDDEN
      }
    } else if r.how == library.LIKE_PYTHON {
      shown = name
    }
    v = data.builtin_object(g, data.builtin_info(g, r, name, shown, flags, modules.shown(m.name)))
  } else if has(what, "whole") {
    v = gen.whole_value(g.c, what.whole)
  } else if has(what, "bits") {
    v = data.point(g, what.bits)
  } else if has(what, "text") {
    v = data.text(g, what.text)
  } else if has(what, "value") {
    v = what.value
  } else if has(what, "type") {
    data.use_type(g, what.type)
    v = data.type_at(g, g.type_numbers[what.type])
  } else if has(what, "module") {
    v = module_object(g, {k: "own", name: what.module})
  } else if has(what, "constant") {
    v = TRUE
    if name == "Ellipsis" {
      v = data.ellipsis(g)
    } else if name == "NotImplemented" {
      v = data.not_implemented(g)
    }
  } else if has(what, "same") {
    if has(g.type_numbers, what.same) {
      data.use_type(g, what.same)
      v = data.type_at(g, g.type_numbers[what.same])
    } else {
      v = data.function_value(g, what.same)
    }
  }
  m.values[name] = v
  return v
}

# The address of the object that stands for a module (imports.os).
fn module_object(g, m) {
  c = g.c
  if m.k == "own" {
    own = g.own[m.name]
    if own.addr == nil {
      own.addr = gen.data_alloc(c, 64)
      gen.data_put(c, own.addr, data.K_MODULE, 4)
      gen.data_put(c, own.addr + 8, data.text(g, modules.shown(m.name)), 8)
      gen.data_put(c, own.addr + 24, data.bytes(g, join(modules.names_in(m.name), " ")), 8)
      gen.data_put(c, own.addr + 40, 2, 8)
      push(g.module_objects, {addr: own.addr, m: own})
    }
    return own.addr
  }
  if get(m, "addr") == nil {
    m.addr = gen.data_alloc(c, 64)
    gen.data_put(c, m.addr, data.K_MODULE, 4)
    gen.data_put(c, m.addr + 8, data.text(g, m.name), 8)
    push(g.module_objects, {addr: m.addr, m: m})
  }
  return m.addr
}

# When all code is made: what the objects of modules point to.
fn write_modules(g) {
  c = g.c
  while g.written < len(g.module_objects) {
    g.written += 1
    x = g.module_objects[g.written]
    m = x.m
    if get(m, "k") == nil {
      gen.data_put(c, x.addr + 16, m.dict, 8)
      continue
    }
    if m.k == "folder" {
      items = [{name: "__name__", value: data.text(g, m.name)}, {name: "__path__", value: data.tuple(g, [data.text(g, m.path)])}]
      gen.data_put(c, x.addr + 16, module_dict_of(g, items, {}), 8)
    } else {
      if modules.is_standard(m.name) and not m.unit.library {
        # Messages say that it hides one of Python's own.
        gen.data_put(c, x.addr + 24, 1, 8)
      }
      gen.data_put(c, x.addr + 16, m.unit.dict, 8)
      gen.data_put(c, x.addr + 32, data.place_in_table(g, m.unit.main), 8)
    }
    gen.data_put(c, x.addr + 48, data.text(g, m.path), 8)
    if contains(m.name, ".") {
      words = split(m.name, ".")
      before = join(words[1..len(words) - 1], ".")
      gen.data_put(c, x.addr + 56, module_object(g, g.mods[before]), 8)
    }
  }
}

# Whether nothing in the program gives this variable another value than the
# only statement that does.
fn stays(f, v) {
  if v.k == "module" {
    return not f.g.dynamic and not has(f.g.sets, v.name)
  }
  return v.k == "local"
}

# The module that an expression surely stands for, or nil.
fn known_module(f, e) {
  if e.k == "name" {
    v = e.v
    def = get(v, "def")
    if def == nil {
      return nil
    }
    if not (def.k in ["import name", "from name"]) or not stays(f, v) {
      return nil
    }
    if not is_sure(f, v) {
      return nil
    }
    if def.k == "import name" {
      m = def.steps[len(def.steps)]
      if m.k == "lost" {
        return nil
      }
      if def.id == nil {
        return def.steps[1]
      }
      return m
    }
    if get(def, "from") == nil {
      return nil
    }
    return part_of(f, def.from, def.name)
  }
  if e.k == "attr" {
    if e.e.k == "name" or e.e.k == "attr" {
      m = known_module(f, e.e)
      if m != nil and not has(f.g.sets, e.name) {
        return part_of(f, m, e.name)
      }
    }
  }
  return nil
}

# The module that m has under this name, or nil.
fn part_of(f, m, name) {
  if m.k == "own" {
    what = modules.item(m.name, name)
    if what != nil {
      if type(what) == "map" {
        if has(what, "module") {
          return {k: "own", name: what.module}
        }
      }
    }
  }
  return nil
}

# Which name of which module an expression surely stands for: {m, name}, or
# nil. Its value is that of the module, whenever this is.
fn known_name(f, e) {
  if e.k == "attr" {
    if e.e.k == "name" or e.e.k == "attr" {
      m = known_module(f, e.e)
      if m != nil {
        return {m: m, name: e.name}
      }
    }
  } else if e.k == "name" {
    v = e.v
    def = get(v, "def")
    if def != nil {
      if def.k == "from name" and stays(f, v) {
        if get(def, "from") != nil and is_sure(f, v) {
          return {m: def.from, name: def.name}
        }
      }
    }
  }
  return nil
}

# m.name for a module that is known here. Returns whether it has made the
# code.
fn value_of_known(f, e, x) {
  g = f.g
  if x.m.k == "own" {
    if has(g.sets, x.name) {
      return false
    }
    what = modules.item(x.m.name, x.name)
    if what == nil {
      return false
    }
    own = g.own[x.m.name]
    n = item_value(g, own, x.name)
    if n != MISSING {
      i64c(f, n)
      return true
    }
    if not has(own.at, x.name) {
      return false
    }
    load_known(f, own.at[x.name])
    return true
  }
  if x.m.k != "unit" {
    return false
  }
  v = get(x.m.unit.w.top.vars, x.name)
  if v == nil {
    return false
  }
  load_known(f, v.at)
  t = gen.spare(f)
  gen.local_tee(f, t)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  now = rare(f)
  note(f, e)
  i64c(f, module_object(g, x.m))
  i64c(f, data.text(g, x.name))
  rt(f, "types.get")
  gen.local_set(f, t)
  rare_end(f, now)
  gen.close(f)
  gen.local_get(f, t)
  return true
}

# A call of something in a module that is known here. Returns whether it has
# made the code.
fn known_call(f, e, x) {
  g = f.g
  if has(g.sets, x.name) {
    return false
  }
  if x.m.k == "own" {
    what = modules.item(x.m.name, x.name)
    if what == nil {
      return false
    }
    if type(what) == "string" {
      return described_call(f, e, what)
    }
    if has(what, "same") {
      return described_builtin(f, e, what.same)
    }
    if has(what, "type") {
      line = get(data.row_of(g, what.type), 6, "")
      return line != "" and described_call(f, e, line)
    }
    return false
  }
  if x.m.k != "unit" {
    return false
  }
  v = get(x.m.unit.w.top.vars, x.name)
  if v == nil {
    return false
  }
  if not is_known_function(f, v) or not get(v, "sure", false) {
    return false
  }
  return direct_call(f, e, v, {k: "known", x: x, a: e.f.a, z: e.f.z})
}

# ---------------------------------------------------------------- imports

# Runs the files of these modules, if they have not run yet.
fn load_modules(f, s, steps) {
  for m in steps {
    if m.k == "lost" {
      note(f, s)
      i64c(f, data.text(f.g, m.text))
      if m.name == "" {
        i64c(f, 0)
      } else {
        i64c(f, data.text(f.g, m.name))
      }
      i64c(f, f.g.type_numbers[m.error])
      rt(f, "imports.lost")
      op(f, wasm.DROP)
    } else if m.k != "own" {
      note(f, s)
      i64c(f, module_object(f.g, m))
      rt(f, "imports.run")
      op(f, wasm.DROP)
    }
  }
}

fn import_statement(f, s) {
  for x in s.names {
    load_modules(f, s, x.steps)
    m = x.steps[len(x.steps)]
    if m.k == "lost" {
      i64c(f, NONE)
    } else {
      if x.id == nil {
        m = x.steps[1]
      }
      i64c(f, module_object(f.g, m))
    }
    store_var(f, x.v)
  }
}

fn from_statement(f, s) {
  if get(s, "future", false) {
    return nil
  }
  load_modules(f, s, s.steps)
  m = s.steps[len(s.steps)]
  for x in s.names {
    if x.name == "*" {
      for y in x.into {
        star_name(f, s, m, y)
      }
    } else {
      if m.k == "lost" {
        i64c(f, NONE)
      } else {
        from_name(f, s, m, x)
      }
      store_var(f, x.v)
    }
  }
}

# The value of `x` for "from m import x".
fn from_name(f, s, m, x) {
  if m.k == "own" {
    if value_of_known(f, s, {m: m, name: x.name}) {
      return nil
    }
  }
  note(f, s)
  i64c(f, module_object(f.g, m))
  i64c(f, data.text(f.g, x.name))
  if get(x, "sub") != nil {
    i64c(f, module_object(f.g, x.sub))
  } else {
    i64c(f, 0)
  }
  rt(f, "imports.get")
}

# One name of "from m import *": a variable without a value is not there.
fn star_name(f, s, m, y) {
  if m.k == "own" {
    if value_of_known(f, s, {m: m, name: y.name}) {
      store_var(f, y.v)
      return nil
    }
  }
  t = gen.temp(f)
  i64c(f, module_object(f.g, m))
  i64c(f, data.text(f.g, y.name))
  rt(f, "imports.if_there")
  gen.local_tee(f, t)
  i64c(f, MISSING)
  op(f, wasm.NE)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  store_from(f, y.v, t)
  gen.close(f)
}

# ---------------------------------------------------------------- match

fn match_statement(f, s) {
  x = lasting(f)
  pending = f.pending
  here = guard(f, pending)
  expr(f, s.e)
  gen.local_set(f, x)
  end_guard(f, here)
  done = label(f, "matched")
  start = len(f.trail)
  gen.open(f, done, wasm.BLOCK, wasm.NOTHING)
  for c in s.cases {
    next = label(f, "next")
    gen.open(f, next, wasm.BLOCK, wasm.NOTHING)
    inside = pending and count_block(c.body) > 0
    if pending {
      # The number of the last place in the block is needed first.
      f.pending = inside
      tests = aside(f, () => case_tests(f, c, x, next))
      made = aside(f, () => case_body(f, c, inside))
      gen.local_get(f, f.target)
      op(f, wasm.EQZ)
      gen.open(f, "if", wasm.IF, wasm.NOTHING)
      add_code(f, tests)
      op(f, wasm.ELSE)
      gen.local_get(f, f.target)
      i64c(f, made.last)
      op(f, wasm.GT)
      gen.br_if_to(f, next)
      gen.close(f)
      add_code(f, made)
    } else {
      case_tests(f, c, x, next)
      body(f, c.body)
    }
    if not f.dead {
      gen.br_to(f, done, 0)
    }
    f.dead = false
    f.now = 0
    gen.undo(f, start)
    gen.close(f)
  }
  gen.close(f)
  f.now = 0
}

fn case_body(f, c, inside) {
  # The body before this one may have ended with break or return.
  f.dead = false
  f.pending = inside
  body(f, c.body)
  return f.dead
}

# Goes to `next` unless the value in the place x fits the pattern; then the
# names in it get their values.
fn case_tests(f, c, x, next) {
  # Within `if`, or not: the frames only matter for branches by name.
  found = []
  pattern(f, c.p, gen.held(x, 0), next, found)
  for y in found {
    gen.local_get(f, y.place)
    store_var(f, y.v)
  }
  if c.guard != nil {
    condition(f, c.guard)
    op(f, wasm.I32_EQZ)
    gen.br_if_to(f, next)
  }
}

# found gets {v, place} for each name that the pattern gives a value.
fn pattern(f, p, x, next, found) {
  k = p.k
  if k == "value" {
    y = keep(f, p.e)
    compare(f, p, "==", x, y)
    op(f, wasm.I32_EQZ)
    gen.br_if_to(f, next)
  } else if k == "const" {
    give(f, x)
    i64c(f, data.constant(f.g, p))
    op(f, wasm.NE)
    gen.br_if_to(f, next)
  } else if k == "any" {
    if p.p != nil {
      pattern(f, p.p, x, next, found)
    }
    if p.name != nil {
      place = gen.temp(f)
      give(f, x)
      gen.local_set(f, place)
      push(found, {v: p.v, place: place})
    }
  } else if k == "or" {
    ways(f, p, x, next, found)
  } else if k == "list" {
    list_pattern(f, p, x, next, found)
  } else if k == "dict" {
    give(f, x)
    rt(f, "patterns.is_mapping")
    op(f, wasm.EQZ)
    gen.br_if_to(f, next)
    ks = keep_all(f, p.ks)
    for i, y in ks {
      note(f, p)
      give(f, x)
      give(f, y)
      rt(f, "patterns.item")
      part_or_next(f, p.ps[i], next, found)
    }
    if p.rest != nil {
      i64c(f, len(ks))
      rt(f, "errors.tuple")
      fill(f, ks, 0)
      t = gen.temp(f)
      gen.local_set(f, t)
      give(f, x)
      gen.local_get(f, t)
      rt(f, "patterns.rest")
      place = gen.temp(f)
      gen.local_set(f, place)
      push(found, {v: p.v, place: place})
    }
  } else if k == "class" {
    t = keep(f, p.f)
    note(f, p)
    give(f, x)
    give(f, t)
    i64c(f, len(p.ps))
    rt(f, "patterns.is_a")
    op(f, wasm.EQZ)
    gen.br_if_to(f, next)
    for i, y in p.ps {
      note(f, p)
      give(f, x)
      give(f, t)
      i64c(f, i - 1)
      i64c(f, len(p.ps))
      rt(f, "patterns.positional")
      part_or_next(f, y, next, found)
    }
    for i, y in p.nps {
      note(f, p)
      give(f, x)
      data.use_name(f.g, p.names[i])
      i64c(f, data.text(f.g, p.names[i]))
      rt(f, "patterns.attribute")
      part_or_next(f, y, next, found)
    }
  }
}

# The value on the stack has to be there (not MISSING) and fit the pattern.
fn part_or_next(f, p, next, found) {
  y = gen.temp(f)
  gen.local_tee(f, y)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.br_if_to(f, next)
  pattern(f, p, gen.held(y, 0), next, found)
}

# p | q: every way gives the same names their values.
fn ways(f, p, x, next, found) {
  fits = label(f, "fits")
  places = {}
  gen.open(f, fits, wasm.BLOCK, wasm.NOTHING)
  for q in p.items {
    other = label(f, "other")
    gen.open(f, other, wasm.BLOCK, wasm.NOTHING)
    own = []
    pattern(f, q, x, other, own)
    for y in own {
      if not has(places, y.v.name) {
        places[y.v.name] = {v: y.v, place: gen.temp(f)}
      }
      gen.local_get(f, y.place)
      gen.local_set(f, places[y.v.name].place)
    }
    gen.br_to(f, fits, 0)
    gen.close(f)
    f.now = 0
  }
  gen.br_to(f, next, 0)
  gen.close(f)
  f.now = 0
  for y in values(places) {
    push(found, y)
  }
}

fn list_pattern(f, p, x, next, found) {
  before = 0
  star = nil
  for q in p.items {
    if q.k == "star" {
      star = q
    } else if star == nil {
      before += 1
    }
  }
  n = len(p.items)
  note(f, p)
  give(f, x)
  i64c(f, before)
  if star == nil {
    i64c(f, -1)
  } else {
    i64c(f, n - before - 1)
  }
  rt(f, "patterns.sequence")
  items = gen.temp(f)
  gen.local_tee(f, items)
  op(f, wasm.EQZ)
  gen.br_if_to(f, next)
  for i, q in p.items {
    y = gen.temp(f)
    load_at(f, items, 8 * i - 8)
    gen.local_set(f, y)
    if q.k == "star" {
      if q.name != nil {
        push(found, {v: q.v, place: y})
      }
    } else {
      pattern(f, q, gen.held(y, 0), next, found)
    }
  }
}

# ---------------------------------------------------------------- generators

# A generator is an object with the variables of its function. The code of
# the function is called whenever somebody wants the next value: it takes the
# variables out of the object, goes on where it was, and puts them back at
# the next yield. Each yield has a number, and f.target is the place with
# the number of the one to go on at, or 0 when it is there already (or at the
# start). WebAssembly has no way to jump into a block: so on the way there
# every statement looks whether the number is inside of it.
#
# A yield within an expression becomes a statement of its own (split): first
# what comes before it is worked out, and then the yield.

# In a generator that may be on its way to a yield further down: starts what
# is only done when it is not.
fn guard(f, pending) {
  if not pending {
    return false
  }
  gen.local_get(f, f.target)
  op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  f.pending = false
  return true
}

fn end_guard(f, here) {
  if here {
    gen.close(f)
    f.pending = true
  }
}

# Makes code that is put in its place later: {code, first, last, ended} with
# the numbers of the yields in it, and what make_it returns.
fn aside(f, make_it) {
  code = f.code
  first = f.next_label
  f.code = []
  ended = make_it()
  made = {code: f.code, first: first, last: f.next_label - 1, ended: ended}
  f.code = code
  return made
}

fn add_code(f, made) {
  for b in made.code {
    push(f.code, b)
  }
}

# Goes to the block when the number is from first to last.
fn jump_between(f, first, last, name) {
  gen.local_get(f, f.target)
  i64c(f, first)
  op(f, wasm.SUB)
  i64c(f, last - first)
  op(f, wasm.LE_U)
  gen.br_if_to(f, name)
}

# The statements of a block in a generator.
fn steps(f, stmts) {
  entry = f.pending
  left = count_block(stmts)
  for s in stmts {
    if f.dead {
      return nil
    }
    n = count_statement(s)
    if not entry or left == 0 {
      f.pending = false
      one_step(f, s)
    } else if n == 0 {
      here = guard(f, true)
      one_step(f, s)
      end_guard(f, here)
    } else if n == left {
      f.pending = true
      one_step(f, s)
    } else {
      push(f.frames, "if")
      made = aside(f, () => pending_step(f, s))
      pop(f.frames)
      gen.local_get(f, f.target)
      i64c(f, made.last)
      op(f, wasm.LE)
      gen.open(f, "if", wasm.IF, wasm.NOTHING)
      add_code(f, made)
      gen.close(f)
    }
    left -= n
  }
  f.pending = false
}

fn pending_step(f, s) {
  f.pending = true
  one_step(f, s)
}

fn one_step(f, s) {
  lasting_now = len(f.saved)
  all = yields_apart(f, s)
  if len(all) == 1 {
    statement(f, all[1])
  } else {
    steps(f, all)
  }
  while len(f.saved) > lasting_now {
    pop(f.saved)
  }
}

fn if_with_steps(f, s) {
  push(f.frames, "if")
  first = aside(f, () => case_body(f, {body: s.body}, count_block(s.body) > 0))
  second = aside(f, () => case_body(f, {body: s.els}, count_block(s.els) > 0))
  pop(f.frames)
  gen.local_get(f, f.target)
  op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.I32)
  start = len(f.trail)
  f.pending = false
  condition(f, s.c)
  op(f, wasm.ELSE)
  gen.local_get(f, f.target)
  i64c(f, first.last)
  op(f, wasm.LE)
  gen.close(f)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  add_code(f, first)
  op(f, wasm.ELSE)
  add_code(f, second)
  gen.close(f)
  gen.undo(f, start)
  f.now = 0
  f.dead = first.ended and second.ended
}

fn yield_value(f, e, x, place) {
  here = guard(f, f.pending)
  if x == nil {
    i64c(f, NONE)
  } else {
    expr(f, x)
  }
  if f.later {
    # An asynchronous generator tells apart what it gives and what it awaits.
    gen.global_set(f, gen.global(f.c, "py.loops.RESULT"))
    i64c(f, GIVEN)
  }
  gen.local_set(f, f.result)
  wait_here(f)
  end_guard(f, here)
  come_back(f)
  note(f, e)
  gen.local_get(f, 0)
  rt(f, "loops.sent")
  if place == nil {
    op(f, wasm.DROP)
  } else {
    gen.local_set(f, place)
  }
}

# yield from, and await.
fn yield_all(f, e, x, place) {
  pending = f.pending
  it = lasting(f)
  here = guard(f, pending)
  y = keep(f, x)
  note(f, e)
  give(f, y)
  if e.k == "await" {
    rt(f, "loops.of_await")
  } else if e.k == "anext" {
    rt(f, "waiting.of_anext")
  } else {
    rt(f, "loops.iter_inside")
  }
  gen.local_set(f, it)
  end_guard(f, here)
  out = label(f, "break")
  again = label(f, "loop")
  gen.open(f, out, wasm.BLOCK, wasm.NOTHING)
  gen.open(f, again, wasm.LOOP, wasm.NOTHING)
  gen.rest_point(f, 0)
  b = gen.loop_start(f)
  here = guard(f, pending)
  note(f, e)
  gen.local_get(f, 0)
  gen.local_get(f, it)
  if e.k == "anext" {
    rt(f, "waiting.pass_on_next")
  } else {
    rt(f, "loops.pass_on")
  }
  gen.local_tee(f, f.result)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  gen.br_if_to(f, out)
  wait_here(f)
  end_guard(f, here)
  come_back(f)
  gen.br_to(f, again, 0)
  gen.close(f)
  gen.close(f)
  gen.loop_end(f, b)
  # That there is no more is not what this generator gives.
  i64c(f, NONE)
  gen.local_set(f, f.result)
  gen.global_get(f, gen.global(f.c, "py.loops.RESULT"))
  if place == nil {
    op(f, wasm.DROP)
  } else {
    gen.local_set(f, place)
  }
}

fn deals_with_something(f) {
  return any(f.around, x => x.k == "handler")
}

# Puts the variables into the generator and leaves the function.
fn wait_here(f) {
  for i, place in f.saved {
    gen.local_get(f, 0)
    op(f, wasm.WRAP)
    gen.local_get(f, place)
    gen.memory_at(f, wasm.STORE, 3, 56 + 8 * i)
  }
  gen.local_get(f, 0)
  op(f, wasm.WRAP)
  i64c(f, f.next_label)
  gen.memory_at(f, wasm.STORE, 3, 16)
  f.next_label += 1
  if deals_with_something(f) {
    handling = gen.global(f.c, "py.errors.HANDLING")
    gen.local_get(f, 0)
    op(f, wasm.WRAP)
    gen.global_get(f, handling)
    gen.memory_at(f, wasm.STORE, 3, 48)
    gen.local_get(f, f.entry)
    gen.global_set(f, handling)
  }
  gen.br_to(f, "yielded", 0)
}

# Here the generator goes on.
fn come_back(f) {
  f.pending = false
  i64c(f, 0)
  gen.local_set(f, f.target)
  for i, place in f.saved {
    load_at(f, 0, 56 + 8 * i)
    gen.local_set(f, place)
  }
  if deals_with_something(f) {
    load_at(f, 0, 48)
    gen.global_set(f, gen.global(f.c, "py.errors.HANDLING"))
  }
  f.now = 0
}

fn is_generator(scope) {
  return scope.k == "genexp" or scope.k == "def" and (scope.yields or scope.wait) or scope.k == "lambda" and scope.yields
}

# Whether it is an asynchronous generator.
fn gives_later(scope) {
  if scope.k == "genexp" {
    return scope.awaits
  }
  return scope.k == "def" and scope.wait and scope.yields
}

# The function that is called: it only makes the generator.
fn make_generator(g, fr, scope) {
  c = g.c
  code = gen.add_function(c, scope.full + " (steps)", 1, g.module, {k: "steps", scope: scope})
  gen.place_of(c, code)
  gen.make_code(c, code)
  type = "generator"
  if gives_later(scope) {
    type = "async_generator"
  } else if scope.k == "def" and scope.wait {
    type = "coroutine"
  }
  f = new_code(g, fr, scope)
  t = gen.new_local(f)
  i64c(f, g.type_numbers[type])
  i64c(f, data.place_in_table(g, code))
  i64c(f, info_of(g, scope))
  i64c(f, scope.slots)
  if type == "coroutine" {
    rt(f, "waiting.coroutine")
  } else {
    rt(f, "loops.generator")
  }
  gen.local_set(f, t)
  n = len(scope.free)
  if n > 0 {
    me = gen.new_local(f)
    gen.global_get(f, gen.global(c, "core.SELF"))
    gen.local_set(f, me)
    for i in 1..n {
      gen.local_get(f, t)
      op(f, wasm.WRAP)
      load_at(f, me, 32 + 8 * i)
      gen.memory_at(f, wasm.STORE, 3, 56 + 8 * i)
    }
  }
  for i in 1..fr.nparams {
    gen.local_get(f, t)
    op(f, wasm.WRAP)
    gen.local_get(f, i - 1)
    if scope.k != "genexp" {
      if names.all_params(scope.node.params)[i].v.boxed {
        gen.call_rt(f, "core.cell_new")
      }
    }
    gen.memory_at(f, wasm.STORE, 3, 56 + 8 * (n + i))
  }
  gen.local_get(f, t)
}

fn make_steps(g, fr, scope) {
  f = new_code(g, fr, scope)
  f.target = gen.new_local(f)
  f.fp = gen.new_local(f)
  no_result(f)
  f.entry = gen.new_local(f)
  f.later = gives_later(scope)
  enter_frame(f, info_of(g, scope))
  gen.global_get(f, gen.global(g.c, "py.errors.HANDLING"))
  gen.local_set(f, f.entry)
  load_at(f, 0, 16)
  gen.local_set(f, f.target)
  gen.local_get(f, 0)
  op(f, wasm.WRAP)
  i64c(f, -2)
  gen.memory_at(f, wasm.STORE, 3, 16)
  for v in scope.free {
    f.cells[v.id] = lasting(f)
  }
  first = 0
  if scope.k == "genexp" {
    first = lasting(f)
  } else {
    for p in names.all_params(scope.node.params) {
      f.places[p.v.id] = lasting(f)
      if not p.v.dropped {
        fr.base[p.v.id] = true
      }
    }
  }
  given = len(f.saved)
  others = filter(scope.locals, v => v.k == "local" and not has(f.places, v.id))
  for v in others {
    f.places[v.id] = lasting(f)
  }
  # At the start: what the call has put there, and nothing in the others.
  gen.local_get(f, f.target)
  op(f, wasm.EQZ)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  for i in 1..given {
    load_at(f, 0, 56 + 8 * i)
    gen.local_set(f, f.saved[i])
  }
  for v in others {
    i64c(f, MISSING)
    if v.boxed {
      gen.call_rt(f, "core.cell_new")
    }
    gen.local_set(f, f.places[v.id])
  }
  gen.close(f)
  gen.open(f, "yielded", wasm.BLOCK, wasm.NOTHING)
  gen.open(f, "return", wasm.BLOCK, wasm.NOTHING)
  if scope.k == "genexp" and f.later {
    e = scope.node
    gives = {k: "yield", e: e.e, a: e.a, z: e.z}
    s = as_loops(e, held_at(e, first), {k: "expr", e: gives, a: e.a, z: e.z})
    f.pending = true
    steps(f, [s])
  } else if scope.k == "genexp" {
    f.pending = true
    comp_loop(f, scope.node, 1, first, nil)
  } else if scope.k == "lambda" {
    f.pending = count(scope.node.body) > 0
    steps(f, [{k: "return", e: scope.node.body, a: scope.node.a, z: scope.node.z}])
  } else {
    f.pending = count_block(scope.node.body) > 0
    steps(f, scope.node.body)
  }
  gen.close(f)
  gen.local_get(f, 0)
  gen.local_get(f, f.result)
  rt(f, "loops.finish")
  gen.local_set(f, f.result)
  gen.close(f)
  leave_frame(f)
  gen.local_get(f, f.result)
  scope.slots = f.most_saved
}

# ---------------------------------------------------------------- yields within expressions

# The parts of an expression that this function works out, in this order.
fn children(e) {
  k = e.k
  if k in ["un", "star", "attr", "yieldfrom", "await"] {
    return [e.e]
  }
  if k == "yield" {
    if e.e == nil {
      return []
    }
    return [e.e]
  }
  if k == "bin" {
    return [e.l, e.r]
  }
  if k in ["and", "or", "tuple", "list", "set"] {
    return e.items
  }
  if k == "cmp" {
    return [e.l] + e.items
  }
  if k == "ifexp" {
    return [e.c, e.yes, e.no]
  }
  if k == "walrus" {
    return [e.r]
  }
  if k == "call" {
    return [e.f] + e.args + map(e.kws, x => x.e)
  }
  if k == "index" {
    return [e.e, e.i]
  }
  if k == "slice" {
    return filter([e.lo, e.hi, e.step], x => x != nil)
  }
  if k == "dict" {
    out = []
    for i, x in e.ks {
      if x != nil {
        push(out, x)
      }
      push(out, e.vs[i])
    }
    return out
  }
  if k == "fstr" {
    out = []
    for x in e.parts {
      if x.k == "fval" {
        push(out, x.e)
        if x.spec != nil {
          push(out, x.spec)
        }
      }
    }
    return out
  }
  if k in ["listcomp", "setcomp", "dictcomp", "genexp"] {
    return [e.fors[1].iter]
  }
  return []
}

# The expression with other parts.
fn with_children(e, kids) {
  k = e.k
  e = copy_of(e)
  if k in ["un", "star", "attr"] {
    e.e = kids[1]
  } else if k == "bin" {
    e.l = kids[1]
    e.r = kids[2]
  } else if k in ["and", "or", "tuple", "list", "set"] {
    e.items = kids
  } else if k == "cmp" {
    e.l = kids[1]
    e.items = kids[2..len(kids)]
  } else if k == "walrus" {
    e.r = kids[1]
  } else if k == "call" {
    e.f = kids[1]
    n = len(e.args)
    e.args = kids[2..n + 1]
    kws = []
    for i, x in e.kws {
      push(kws, {name: x.name, e: kids[n + 1 + i], a: x.a, z: x.z})
    }
    e.kws = kws
  } else if k == "index" {
    e.e = kids[1]
    e.i = kids[2]
  } else if k == "slice" {
    i = 1
    if e.lo != nil {
      e.lo = kids[i]
      i += 1
    }
    if e.hi != nil {
      e.hi = kids[i]
      i += 1
    }
    if e.step != nil {
      e.step = kids[i]
    }
  } else if k == "dict" {
    i = 1
    ks = []
    vs = []
    for x in e.ks {
      if x == nil {
        push(ks, nil)
      } else {
        push(ks, kids[i])
        i += 1
      }
      push(vs, kids[i])
      i += 1
    }
    e.ks = ks
    e.vs = vs
  } else if k == "fstr" {
    i = 1
    made = []
    for x in e.parts {
      if x.k == "fval" {
        x = copy_of(x)
        x.e = kids[i]
        i += 1
        if x.spec != nil {
          x.spec = kids[i]
          i += 1
        }
      }
      push(made, x)
    }
    e.parts = made
  } else if k in ["listcomp", "setcomp", "dictcomp", "genexp"] {
    first = copy_of(e.fors[1])
    first.iter = kids[1]
    e.fors = [first] + e.fors[2..len(e.fors)]
  }
  return e
}

fn copy_of(x) {
  out = {}
  for name in keys(x) {
    if name != "yn" {
      out[name] = x[name]
    }
  }
  return out
}

# How many yields there are in an expression, a statement or a block, not
# counting those of functions in it.
fn count(e) {
  if e == nil {
    return 0
  }
  if has(e, "yn") {
    return e.yn
  }
  n = 0
  if e.k == "yield" or e.k == "yieldfrom" or e.k == "await" {
    n = 1
  }
  for x in children(e) {
    n += count(x)
  }
  if is_waiting(e) {
    n += 1
  }
  e.yn = n
  return n
}

# Whether it is a list, dict or set whose loops have an await in them.
fn is_waiting(e) {
  return e.k in ["listcomp", "setcomp", "dictcomp"] and e.scope.awaits
}

fn count_block(stmts) {
  n = 0
  if stmts != nil {
    for s in stmts {
      n += count_statement(s)
    }
  }
  return n
}

fn count_all(blocks) {
  n = 0
  for b in blocks {
    n += count_block(b)
  }
  return n
}

fn count_statement(s) {
  if has(s, "yn") {
    return s.yn
  }
  n = count_here(s)
  k = s.k
  if k in ["if", "for", "while"] {
    n += count_block(s.body) + count_block(s.els)
    if has(s, "pre") {
      n += count_block(s.pre)
    }
  } else if k == "with" or k == "in scope" {
    n += count_block(s.body)
  } else if k == "try" {
    n += count_block(s.body) + count_block(s.els) + count_block(s.fin)
    n += count_all(map(s.handlers, h => h.body))
  } else if k == "match" {
    n += count_all(map(s.cases, c => c.body))
  }
  s.yn = n
  return n
}

# Those in the expressions of the statement itself.
fn count_here(s) {
  n = 0
  for x in own_parts(s) {
    n += count(x)
  }
  if (s.k == "for" or s.k == "with") and s.wait {
    n += 1
  }
  return n
}

fn own_parts(s) {
  k = s.k
  if k == "expr" or k == "return" {
    return [s.e]
  }
  if k == "assign" {
    return [s.e] + s.targets
  }
  if k == "aug" {
    return [s.l, s.r]
  }
  if k == "ann" {
    return [s.e, s.l]
  }
  if k == "if" or k == "while" {
    return [s.c]
  }
  if k == "for" {
    return [s.iter]
  }
  if k == "raise" {
    if s.e == nil {
      return []
    }
    return [s.e, s.from]
  }
  if k == "assert" {
    return [s.e, s.msg]
  }
  if k == "del" {
    return s.items
  }
  if k == "match" {
    return [s.e]
  }
  if k == "with" {
    return map(s.items, x => x.e)
  }
  if k == "add to" {
    return filter([s.key, s.e], x => x != nil)
  }
  return []
}

# The statement as several, so that each yield is a statement of its own.
fn yields_apart(f, s) {
  k = s.k
  if k == "yield to" or k == "yield from to" or count_here(s) == 0 {
    return [s]
  }
  out = []
  if k == "expr" {
    if s.e.k in ["yield", "yieldfrom", "await"] {
      push(out, own_yield(s.e, flat(f, s.e.e, out), nil))
    } else {
      push(out, {k: "expr", e: flat(f, s.e, out), a: s.a, z: s.z})
    }
    return out
  }
  if k == "for" and s.wait {
    return async_for(f, s, out)
  }
  if k == "with" and s.wait {
    return async_with(f, s, out)
  }
  t = copy_of(s)
  if k == "return" {
    t.e = flat(f, s.e, out)
  } else if k == "assign" {
    t.e = flat(f, s.e, out)
    if any(s.targets, x => count(x) > 0) {
      t.e = pinned(f, t.e, out)
      t.targets = map(s.targets, x => flat(f, x, out))
    }
  } else if k == "ann" {
    t.e = flat(f, s.e, out)
  } else if k == "aug" {
    l = s.l
    if l.k == "attr" {
      l = with_children(l, [pinned(f, flat(f, l.e, out), out)])
    } else if l.k == "index" {
      l = with_children(l, [pinned(f, flat(f, l.e, out), out), pinned(f, flat(f, l.i, out), out)])
    }
    t.l = l
    t.left = pinned(f, l, out)
    t.r = flat(f, s.r, out)
  } else if k == "if" {
    t.c = flat(f, s.c, out)
  } else if k == "while" {
    pre = []
    t.c = flat(f, s.c, pre)
    t.pre = pre
  } else if k == "for" {
    t.iter = flat(f, s.iter, out)
  } else if k == "raise" {
    t.e = flat(f, s.e, out)
    if s.from != nil {
      if count(s.from) > 0 {
        t.e = pinned(f, t.e, out)
        t.from = flat(f, s.from, out)
      }
    }
  } else if k == "assert" {
    t.e = flat(f, s.e, out)
  } else if k == "match" {
    t.e = flat(f, s.e, out)
  } else if k == "del" {
    t.items = map(s.items, x => flat(f, x, out))
  } else if k == "add to" {
    if s.key != nil {
      t.key = pinned(f, flat(f, s.key, out), out)
    }
    t.e = flat(f, s.e, out)
  } else if k == "with" {
    # The other items are inside of the first one.
    first = s.items[1]
    t.items = [{e: flat(f, first.e, out), l: first.l}]
    if len(s.items) > 1 {
      inner = copy_of(s)
      inner.items = s.items[2..len(s.items)]
      t.body = [inner]
    }
  }
  push(out, t)
  return out
}

fn own_yield(e, x, place) {
  what = "yield from to"
  if e.k == "yield" {
    what = "yield to"
  }
  return {k: what, node: e, e: x, place: place, a: e.a, z: e.z, yn: 1}
}

# The statement that keeps the value of e.
fn setting(place, e) {
  return {k: "set", place: place, e: e, a: e.a, z: e.z}
}

fn runtime(name, args, e) {
  return {k: "runtime", name: name, args: args, a: e.a, z: e.z, yn: 0}
}

fn value_at(e, n) {
  return {k: "value", n: n, a: e.a, z: e.z, yn: 0}
}

# async for x in y: while there is one more, wait for it and give it to x.
fn async_for(f, s, out) {
  e = s.iter
  y = flat(f, e, out)
  it = lasting(f)
  push(out, setting(it, runtime("waiting.aiter", [y], e)))
  v = lasting(f)
  # Python shows the whole statement for what goes wrong in a round.
  next = own_yield({k: "anext", a: s.a, z: s.z}, held_at(e, it), v)
  taken = {k: "assign", targets: [s.target], e: held_at(e, v), a: s.target.a, z: s.target.z}
  c = {k: "there", place: v, a: e.a, z: e.z, yn: 0}
  push(out, {k: "while", c: c, pre: [next], body: [taken] + s.body, els: s.els, a: s.a, z: s.z})
  return out
}

# async with x as y, as statements:
#   exit = …; y = await enter(x); fine = True
#   try:
#     try: …
#     except:
#       fine = False
#       if not await exit(the exception): raise
#   finally:
#     if fine: await exit(None)
fn async_with(f, s, out) {
  first = s.items[1]
  e = first.e
  x = flat(f, e, out)
  v = lasting(f)
  push(out, setting(v, runtime("waiting.enter", [x], e)))
  exit = lasting(f)
  push(out, setting(exit, runtime("waiting.exit_of", [], e)))
  wait = {k: "await", a: e.a, z: e.z, place: place_number(f, e)}
  push(out, own_yield(wait, held_at(e, v), v))
  fine = lasting(f)
  push(out, setting(fine, value_at(e, TRUE)))
  stmts = []
  if first.l != nil {
    push(stmts, {k: "assign", targets: [first.l], e: held_at(e, v), a: first.l.a, z: first.l.z})
  }
  if len(s.items) > 1 {
    inner = copy_of(s)
    inner.items = s.items[2..len(s.items)]
    push(stmts, inner)
  } else {
    stmts += s.body
  }
  done = lasting(f)
  dealt = [
    setting(fine, value_at(e, FALSE)),
    own_yield(wait, runtime("waiting.leave_with", [held_at(e, exit)], e), done),
    {k: "if", c: held_at(e, done), body: [], els: [{k: "raise", e: nil, from: nil, a: e.a, z: e.z}], a: e.a, z: e.z}
  ]
  within = {k: "try", body: stmts, handlers: [{type: nil, name: nil, body: dealt, a: e.a, z: e.z}], els: [], fin: nil, star: false, a: s.a, z: s.z}
  end = own_yield(wait, runtime("waiting.leave", [held_at(e, exit)], e), nil)
  fin = [{k: "if", c: held_at(e, fine), body: [end], els: [], a: e.a, z: e.z}]
  push(out, {k: "try", body: [within], handlers: [], els: [], fin: fin, star: false, a: s.a, z: s.z})
  return out
}

# The loops of [x for … in … if …] as statements around the statement
# `inner`. `first` is what the outermost one goes through.
fn as_loops(e, first, inner) {
  s = inner
  for i in 0..len(e.fors) - 1 {
    part = e.fors[len(e.fors) - i]
    for j in 0..len(part.ifs) - 1 {
      c = part.ifs[len(part.ifs) - j]
      s = {k: "if", c: c, body: [s], els: [], a: c.a, z: c.z}
    }
    iter = part.iter
    if i == len(e.fors) - 1 {
      iter = first
    }
    s = {k: "for", target: part.target, iter: iter, body: [s], els: [], wait: part.wait, a: iter.a, z: iter.z}
    if part.wait {
      s.a = e.a
      s.z = e.z
    }
  }
  return s
}

# A list, dict or set whose loops have an await in them, as statements.
fn made_by_waiting(f, e, out) {
  first = pinned(f, flat(f, e.fors[1].iter, out), out)
  place = lasting(f)
  key = nil
  value = nil
  if e.k == "dictcomp" {
    made = {k: "dict", ks: [], vs: [], a: e.a, z: e.z}
    key = e.key
    value = e.value
  } else {
    made = {k: "set", items: [], a: e.a, z: e.z}
    if e.k == "listcomp" {
      made.k = "list"
    }
    value = e.e
  }
  push(out, setting(place, made))
  add = {k: "add to", of: e, place: place, key: key, e: value, a: e.a, z: e.z}
  push(out, {k: "in scope", scope: e.scope, body: [as_loops(e, first, add)], a: e.a, z: e.z})
  return held_at(e, place)
}

fn add_to(f, s) {
  x = nil
  if s.key != nil {
    x = keep(f, s.key)
  }
  y = keep(f, s.e)
  if s.of.k != "listcomp" {
    note(f, s.of)
  }
  gen.local_get(f, s.place)
  if x != nil {
    give(f, x)
  }
  give(f, y)
  if s.of.k == "listcomp" {
    gen.call_rt(f, "core.lpush")
  } else if x != nil {
    rt(f, "dicts.set")
  } else {
    rt(f, "sets.add")
  }
  op(f, wasm.DROP)
}

# Statements with the variables of a comprehension, which last here.
fn in_scope(f, s) {
  pending = f.pending
  old = f.s
  f.s = s.scope
  mine = filter(s.scope.locals, v => v.k == "local")
  for v in mine {
    f.places[v.id] = lasting(f)
  }
  here = guard(f, pending)
  for v in mine {
    i64c(f, MISSING)
    if v.boxed {
      gen.call_rt(f, "core.cell_new")
    }
    gen.local_set(f, f.places[v.id])
  }
  end_guard(f, here)
  f.pending = pending
  body(f, s.body)
  f.s = old
}

fn held_at(e, place) {
  return {k: "held", place: place, line: 0, type: "i", a: e.a, z: e.z, yn: 0}
}

# The expression without its yields: they and what comes before them are
# statements in `out`.
fn flat(f, e, out) {
  if e == nil {
    return nil
  }
  if count(e) == 0 {
    return e
  }
  k = e.k
  if k == "yield" or k == "yieldfrom" or k == "await" {
    x = flat(f, e.e, out)
    place = lasting(f)
    push(out, own_yield(e, x, place))
    return held_at(e, place)
  }
  if k == "and" or k == "or" {
    place = lasting(f)
    x = flat(f, e.items[1], out)
    push(out, {k: "set", place: place, e: x})
    others = e.items[2..len(e.items)]
    inner = []
    if len(others) == 1 {
      x = flat(f, others[1], inner)
    } else {
      x = flat(f, {k: k, items: others, a: others[1].a, z: e.z}, inner)
    }
    push(inner, {k: "set", place: place, e: x})
    c = held_at(e.items[1], place)
    if k == "or" {
      c = {k: "un", op: "not", e: c, a: c.a, z: c.z}
    }
    push(out, {k: "if", c: c, body: inner, els: [], a: e.a, z: e.z})
    return held_at(e, place)
  }
  if k == "ifexp" {
    c = flat(f, e.c, out)
    place = lasting(f)
    yes = []
    x = flat(f, e.yes, yes)
    push(yes, {k: "set", place: place, e: x})
    no = []
    x = flat(f, e.no, no)
    push(no, {k: "set", place: place, e: x})
    push(out, {k: "if", c: c, body: yes, els: no, a: e.a, z: e.z})
    return held_at(e, place)
  }
  if k == "cmp" and len(e.ops) > 1 {
    # a < b < c: a < b and b < c
    x = pinned(f, flat(f, e.l, out), out)
    y = pinned(f, flat(f, e.items[1], out), out)
    first = {k: "cmp", l: x, ops: [e.ops[1]], items: [y], a: e.a, z: e.z}
    n = len(e.ops)
    second = {k: "cmp", l: y, ops: e.ops[2..n], items: e.items[2..n], a: e.a, z: e.z}
    return flat(f, {k: "and", items: [first, second], a: e.a, z: e.z}, out)
  }
  if is_waiting(e) {
    return made_by_waiting(f, e, out)
  }
  kids = children(e)
  last = 0
  for i, x in kids {
    if count(x) > 0 {
      last = i
    }
  }
  made = []
  for i, x in kids {
    x = flat(f, x, out)
    if i < last {
      x = pinned(f, x, out)
    }
    push(made, x)
  }
  return with_children(e, made)
}

# Works out the expression before what comes next, and keeps its value.
fn pinned(f, e, out) {
  if e.k == "held" or data.constant(f.g, e) != nil {
    return e
  }
  if e.k == "name" and e.v.k == "builtin" {
    return e
  }
  if e.k == "star" or e.k == "slice" {
    return with_children(e, map(children(e), x => pinned(f, x, out)))
  }
  place = lasting(f)
  push(out, {k: "set", place: place, e: e})
  return held_at(e, place)
}
