# What a program written in Python has in memory before it starts: texts and
# other constants, the built-in types and functions that it uses, what is
# known about its own functions, and where in its files everything is.
#
# The runtime (../../runtime/python) says what each of these looks like:
# types.os the types, calls.os the functions, trace.os the places.

import "../gen"
import "../wasm"
import "library"
import "modules"
import "parser"

# The kinds of objects, as in runtime/python/kinds.os.
let MISSING = 6
let K_FLOAT = 9
let K_LIST = 2
let K_TUPLE = 16
let K_DICT = 17
let K_BYTES = 20
let K_BUILTIN = 27
let K_MODULE = 31
let K_PROPERTY = 32
let K_CLASSMETHOD = 34
let K_STATICMETHOD = 35
let K_COMPLEX = 39
let K_ELLIPSIS = 40
let K_NOT_IMPLEMENTED = 41

let TYPE_SIZE = 128
let MANY_TYPES = 200
let INFO_SIZE = 120
# Flags of what is known about a function (calls.os).
let REST = 1
let OTHERS = 2
let GENERATOR = 4
let COROUTINE = 8
let INSIDE = 16
let IS_BUILTIN = 32
let METHOD = 64
let HIDDEN = 128
let OWN_WAY = 256
# An entry of a dict: hash, key and value.
let ENTRY = 24
let IS_MODULE = 1

let TWO_60 = 1152921504606846976
let TWO_63 = 9223372036854775808
let TWO_64 = 18446744073709551616

# ---------------------------------------------------------------- texts and other constants

# The address of a text object. What is no letter of its own (half of a
# surrogate pair) is written in the program's texts as parser.os says.
fn text(g, s) {
  if not contains(s, parser.HALF) {
    return gen.text_addr(g.c, s)
  }
  if not has(g.odd_texts, s) {
    codes = parser.code_points(s)
    c = g.c
    addr = gen.data_alloc(c, 12 + 4 * len(codes))
    gen.data_put(c, addr, 1, 4)
    gen.data_put(c, addr + 4, len(codes), 4)
    i = addr + 12
    for n in codes {
      gen.data_put(c, i, n, 4)
      i += 4
    }
    g.odd_texts[s] = addr
  }
  return g.odd_texts[s]
}

fn as_signed(n) {
  if n >= TWO_63 {
    return n - TWO_64
  }
  return n
}

# A number with a point, from its 64 bits (0 or more).
fn point(g, bits) {
  turned = (bits + TWO_60) mod TWO_64
  low = turned mod 2305843009213693952
  v = low * 8 + (turned - low) / 2305843009213693952
  if v mod 4 == 2 and v > MISSING {
    return as_signed(v)
  }
  key = str(bits)
  if not has(g.points, key) {
    addr = gen.data_alloc(g.c, 16)
    gen.data_put(g.c, addr, K_FLOAT, 4)
    gen.data_put(g.c, addr + 8, as_signed(bits), 8)
    g.points[key] = addr
  }
  return g.points[key]
}

fn complex(g, real, imag) {
  addr = gen.data_alloc(g.c, 24)
  gen.data_put(g.c, addr, K_COMPLEX, 4)
  gen.data_put(g.c, addr + 8, as_signed(real), 8)
  gen.data_put(g.c, addr + 16, as_signed(imag), 8)
  return addr
}

# A text whose characters are the bytes.
fn bytes(g, s) {
  key = "b" + s
  if not has(g.odd_texts, key) {
    c = g.c
    n = len(s)
    at = gen.data_alloc(c, n + 8)
    i = at
    for ch in s {
      gen.data_put(c, i, code_point(ch), 1)
      i += 1
    }
    addr = gen.data_alloc(c, 32)
    gen.data_put(c, addr, K_BYTES, 4)
    gen.data_put(c, addr + 4, n, 4)
    gen.data_put(c, addr + 16, at, 8)
    gen.data_put(c, addr + 24, n + 8, 8)
    g.odd_texts[key] = addr
  }
  return g.odd_texts[key]
}

# A tuple of values that are known now.
fn tuple(g, items) {
  key = join(items, ",")
  if not has(g.tuples, key) {
    c = g.c
    addr = gen.data_alloc(c, 8 + 8 * len(items))
    gen.data_put(c, addr, K_TUPLE, 4)
    gen.data_put(c, addr + 4, len(items), 4)
    for i, x in items {
      gen.data_put(c, addr + 8 * i, x, 8)
    }
    g.tuples[key] = addr
  }
  return g.tuples[key]
}

fn names_tuple(g, list) {
  return tuple(g, map(list, x => text(g, x)))
}

# An object of one or two addresses, like a static method.
fn small_object(g, kind, values) {
  c = g.c
  addr = gen.data_alloc(c, 8 + 8 * len(values))
  gen.data_put(c, addr, kind, 4)
  for i, x in values {
    gen.data_put(c, addr + 8 * i, x, 8)
  }
  return addr
}

# The value of an expression that is written as a constant, or nil.
fn constant(g, e) {
  k = e.k
  if k == "int" {
    return gen.whole_value(g.c, e.v)
  }
  if k == "str" {
    if contains(e.v, "{{") {
      names_in(g, e.v)
    }
    return text(g, e.v)
  }
  if k == "const" {
    v = {None: 0, False: 2, True: 4}
    if e.v == "..." {
      return ellipsis(g)
    }
    return v[e.v]
  }
  if k == "float" {
    return point(g, e.bits)
  }
  if k == "bytes" {
    return bytes(g, e.v)
  }
  if k == "imag" {
    return complex(g, 0, e.bits)
  }
  if k == "un" and e.op == "-" {
    if e.e.k == "int" {
      return gen.whole_value(g.c, -e.e.v)
    }
    if e.e.k == "float" {
      return point(g, e.e.bits + TWO_63)
    }
  }
  if k == "tuple" {
    items = []
    for x in e.items {
      v = constant(g, x)
      if v == nil {
        return nil
      }
      push(items, v)
    }
    return tuple(g, items)
  }
  return nil
}

# These two are made when the program starts: their addresses are kept in
# the runtime's variables. Here they are objects of their own.
fn ellipsis(g) {
  if g.ellipsis == nil {
    g.ellipsis = small_object(g, K_ELLIPSIS, [])
    set_global(g, "py.types.ELLIPSIS", g.ellipsis)
  }
  return g.ellipsis
}

fn not_implemented(g) {
  if g.not_implemented == nil {
    g.not_implemented = small_object(g, K_NOT_IMPLEMENTED, [])
    set_global(g, "py.types.NOT_IMPLEMENTED", g.not_implemented)
  }
  return g.not_implemented
}

# Gives a variable of the runtime the value that it starts with.
fn set_global(g, name, n) {
  g.c.globals[gen.global(g.c, name) + 1].init = n
}

# ---------------------------------------------------------------- types

fn type_number(name) {
  for i, row in library.TYPES {
    if row[1] == name {
      return i - 1
    }
  }
  return nil
}

# The numbers of all types by their names, made once.
fn type_numbers() {
  found = {IOError: 87, EnvironmentError: 87}
  for i, row in library.TYPES {
    if not has(found, row[1]) {
      found[row[1]] = i - 1
    }
  }
  for t in modules.TYPES {
    found[t.row[1]] = t.number
  }
  return found
}

# What library.os or modules.os says of a type.
fn row_of(g, name) {
  n = g.type_numbers[name]
  if n < len(library.TYPES) {
    return library.TYPES[n + 1]
  }
  for t in g.types {
    if t.number == n {
      return t.row
    }
  }
  return nil
}

fn type_at(g, i) {
  return g.types_at + TYPE_SIZE * i
}

# ---------------------------------------------------------------- built-in functions

# What is known about a built-in function. `r` is what library.read gives.
# home is the module that it is in.
fn builtin_info(g, r, name, shown, flags, home) {
  c = g.c
  info = gen.data_alloc(c, INFO_SIZE)
  fr = gen.runtime_function(c, "py." + r.name)
  if fr.nparams != len(r.params) {
    print("error: " + r.name + " takes " + fr.nparams + " arguments, not " + len(r.params))
    exit(1)
  }
  if r.rest != nil {
    flags += REST
  }
  if r.others != nil {
    flags += OTHERS
  }
  most = r.plain
  if r.rest != nil and most < 3 {
    most = 3
  }
  simple = r.rest == nil and r.others == nil and r.named == 0
  for n in r.needed..8 {
    if n <= most {
      target = fr
      if not simple or n < r.plain {
        target = gen.add_function(c, r.name + " (" + n + ")", n, g.module, {k: "few", r: r, fr: fr})
      }
      gen.data_put(c, info + 4 * n, place_in_table(g, target), 4)
    }
  }
  all = gen.add_function(c, r.name + " (all)", 1, g.module, {k: "all", r: r, fr: fr})
  gen.data_put(c, info + 36, place_in_table(g, all), 4)
  gen.data_put(c, info + 40, text(g, name), 8)
  gen.data_put(c, info + 48, text(g, shown), 8)
  gen.data_put(c, info + 56, r.needed, 4)
  gen.data_put(c, info + 60, r.plain, 4)
  gen.data_put(c, info + 64, r.named, 4)
  gen.data_put(c, info + 68, flags + IS_BUILTIN, 4)
  gen.data_put(c, info + 72, r.only, 4)
  gen.data_put(c, info + 76, len(r.params), 4)
  gen.data_put(c, info + 80, names_tuple(g, in_slots(r)), 8)
  gen.data_put(c, info + 100, r.how, 4)
  gen.data_put(c, info + 112, text(g, home), 8)
  return info
}

# The names of the parameters in the order of their slots.
fn in_slots(r) {
  names = []
  for p in r.params {
    push(names, "")
  }
  for p in r.params {
    names[p.slot + 1] = p.name
  }
  return names
}

fn place_in_table(g, fr) {
  if fr.first_place == nil {
    gen.place_of(g.c, fr)
    fr.first_place = len(g.c.table)
    push(g.c.table, fr)
  }
  return fr.first_place
}

fn builtin_object(g, info) {
  c = g.c
  addr = gen.data_alloc(c, 40)
  gen.data_put(c, addr, K_BUILTIN, 4)
  gen.data_put(c, addr + 8, info, 8)
  return addr
}

# One of the functions that every program knows, as a value.
fn function_value(g, name) {
  if not has(g.functions, name) {
    r = library.read(get(library.FUNCTIONS, name, get(library.SPECIAL, name)), false)
    g.functions[name] = builtin_object(g, builtin_info(g, r, name, name, 0, "builtins"))
  }
  return g.functions[name]
}

# The code of the functions that stand between a call and the function in
# the runtime: with fewer arguments, or with the address of all of them.
fn make_few(f, def, n) {
  r = def.r
  for p in r.params {
    if p.k == "plain" {
      if p.slot < n {
        gen.local_get(f, p.slot)
      } else {
        gen.i64c(f, MISSING)
      }
    } else if p.k == "named" {
      gen.i64c(f, MISSING)
    } else if p.k == "rest" {
      more = n - r.plain
      if more < 0 {
        more = 0
      }
      t = gen.new_local(f)
      gen.i64c(f, more)
      gen.call_rt(f, "py.errors.tuple")
      gen.local_tee(f, t)
      for i in 1..more {
        gen.local_get(f, t)
        gen.op(f, wasm.WRAP)
        gen.local_get(f, r.plain + i - 1)
        gen.memory_at(f, wasm.STORE, 3, 8 * i)
      }
    } else {
      gen.call_rt(f, "py.dicts.new")
    }
  }
  gen.call(f, def.fr)
}

fn make_all(f, def) {
  for p in def.r.params {
    gen.local_get(f, 0)
    gen.op(f, wasm.WRAP)
    gen.memory_at(f, wasm.LOAD, 3, 8 * p.slot)
  }
  gen.call(f, def.fr)
}

# ---------------------------------------------------------------- what types have

# Notes that the program uses this name of an attribute: every type that
# has something with it gets it.
fn use_name(g, name) {
  if has(g.attributes, name) {
    return nil
  }
  g.attributes[name] = true
  for x in library.things(name) {
    for t in x.types {
      push(g.things, [g.type_numbers[t], text(g, name), thing(g, x, t, name, nil)])
    }
  }
  for t in g.types {
    use_of_module(g, t, name)
  }
}

# The same for a type that comes with a module.
fn use_of_module(g, t, name) {
  if has(t.things, name) and not has(g.used_things, t.number + " " + name) {
    g.used_things[t.number + " " + name] = true
    x = modules.thing(t, name)
    push(g.things, [t.number, text(g, name), thing(g, x, t.row[1], name, t.of)])
  }
}

# What operators and built-in functions ask a type of a module for is there
# whether the program names it or not.
fn use_special_names(g) {
  for t in g.types {
    for name in keys(t.things) {
      if starts_with(name, "__") {
        use_of_module(g, t, name)
      }
    }
  }
}

fn thing(g, x, type, name, home) {
  if x.how == "none" {
    return 0
  }
  words = split(x.line, " ")
  if words[1] == "names" {
    return names_tuple(g, words[2..len(words)])
  }
  if words[1] == "field" {
    # An item of a tuple: types.FIELD.
    addr = small_object(g, K_PROPERTY, [num(words[2]), text(g, name), type_at(g, g.type_numbers[type]), 0])
    gen.data_put(g.c, addr + 4, 2, 4)
    return addr
  }
  if words[2] == "a" {
    return property(g, words)
  }
  return method(g, x, type, name, home)
}

# A text like "{0.real}" for format(): the names after a point in it.
fn names_in(g, s) {
  parts = split(s, ".")
  for i in 2..len(parts) {
    p = parts[i]
    n = 0
    for x in chars(p) {
      if not (x == "_" or x >= "a" and x <= "z" or x >= "A" and x <= "Z" or n > 0 and x >= "0" and x <= "9") {
        break
      }
      n += 1
    }
    if n > 0 {
      if has(library.THINGS, p[1..n]) {
        use_name(g, p[1..n])
      }
    }
  }
}

# The program asks for names that are not written in it: all types get
# everything that they can have.
fn use_all_names(g) {
  if g.all_names {
    return nil
  }
  g.all_names = true
  for name in keys(library.THINGS) {
    use_name(g, name)
  }
  for t in g.types {
    for name in keys(t.things) {
      use_name(g, name)
    }
  }
}


# The program uses this type as a value: it may call it.
fn use_type(g, name) {
  row = row_of(g, name)
  if has(g.made_by, row[1]) or len(row) < 6 {
    return nil
  }
  if row[6] != "" {
    g.made_by[row[1]] = 0
    r = library.read(row[6], false)
    short = last_part(row[1])
    shown = short
    if r.how == library.LIKE_PYTHON {
      shown = short + ".__init__"
    }
    g.made_by[row[1]] = builtin_object(g, builtin_info(g, r, short, shown, 0, "builtins"))
  }
}

fn property(g, words) {
  c = g.c
  get = library.read(words[1] + " o self", false)
  values = [builtin_object(g, builtin_info(g, get, "", "", 0, "builtins")), 0, 0, 0]
  if len(words) > 2 {
    set = library.read(words[3] + " e self value", false)
    values[2] = builtin_object(g, builtin_info(g, set, "", "", 0, "builtins"))
  }
  return small_object(g, K_PROPERTY, values)
}

# home is the module that the type comes with, or nil.
fn method(g, x, type, name, home) {
  flags = METHOD
  if x.how == "static" {
    flags = 0
  } else if not (type in ["object", "type", "BaseException"]) and x.how == "" {
    flags = METHOD + INSIDE
  }
  if home == nil {
    home = "builtins"
  } else {
    flags += OWN_WAY
  }
  short = last_part(type)
  # __new__ gets the class although nobody binds it.
  r = library.read(x.line, x.how != "static")
  v = builtin_object(g, builtin_info(g, r, name, short + "." + name, flags, home))
  if x.how == "class" {
    return small_object(g, K_CLASSMETHOD, [v])
  }
  if x.how == "static" and name != "__new__" {
    return small_object(g, K_STATICMETHOD, [v])
  }
  return v
}

fn last_part(name) {
  parts = split(name, ".")
  return parts[len(parts)]
}

# ---------------------------------------------------------------- dicts of modules

# The variables of a file: a dict that has all names from the start, with
# MISSING for those without a value. `names` has {name, value} each. Returns
# {dict, at}: at says where each value is.
fn module_dict(g, items) {
  c = g.c
  n = len(items)
  room = n
  if room < 8 {
    room = 8
  }
  entries = gen.data_alloc(c, ENTRY * room)
  at = {}
  for i, x in items {
    p = entries + ENTRY * (i - 1)
    gen.data_put(c, p, hash(x.name), 8)
    gen.data_put(c, p + 8, text(g, x.name), 8)
    gen.data_put(c, p + 16, x.value, 8)
    at[x.name] = p + 16
  }
  return {entries: entries, room: room, count: n, at: at}
}

# The number that the runtime has for a text (core.hash, texts.hash).
fn hash(s) {
  h = 2166136261
  for n in parser.code_points(s) {
    h = bit_and(bit_xor(h, n) * 16777619, 4294967295)
  }
  if h == 0 {
    h = 1
  }
  return h
}
