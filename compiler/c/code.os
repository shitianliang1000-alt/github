# Makes the code of a program written in C: WebAssembly instructions, which
# ../gen.os puts together to a module and ../native.os turns into
# machine code.
#
# Every value is a number of 64 bits. A whole number of a smaller type is
# kept the way it is worth: with its sign, or with zeros, above its own bits.
# A number with a point has 64 bits too, and one of type float is rounded to
# 32 after each step. A struct is worth the address where it is.
#
# Every function takes numbers of 64 bits and returns one; numbers with a
# point travel as their bits. One that returns a struct gets the address for
# it first, and one that ends with ... gets the address of the other
# arguments last: each has 8 bytes there.
#
# A variable is one of WebAssembly's local variables, unless something needs
# its address: then it is in the function's frame on a stack of its own.
# Memory looks like this:
#   0        nothing: what NULL points to
#   4096     the stack, which grows down towards it
#   STACK    the objects that start as zeros, the texts of the program (which
#            cannot be changed), the other objects, and the heap
#
# What each kind of node is, is written in parser.os.

import "../gen"
import "../native"
import "../permissions"
import "../wasm"
import "hints"
import "library"
import "messages"
import "source"
import "types"
import "values"

let PAGE = 4096
let STACK = 67108864
# Up to so many bytes are copied or cleared one by one.
let FEW_BYTES = 64
let SIGN = 9223372036854775808

# The program's bytes, or nil when a function is nowhere. Everything else
# that is wrong with the program was said already.
fn compile(p, s, runtime_dir, as_native) {
  c = gen.new_program(runtime_dir, as_native)
  c.needs = permissions.everything()
  c.collects = false
  gen.more_host(c)
  g = {
    c: c, p: p, s: s, dir: runtime_dir, module: nil, sp: nil, files_at: 0,
    # Where each text of the program is, and those for the runtime.
    texts: {}, words: {}, checks: true
  }
  start = gen.load(c, gen.join_path(runtime_dir, "c/start.os"), "c.start")
  # What it is called there is another file here.
  if as_native {
    start.links.linux = gen.join_path(runtime_dir, "linux.os")
  } else {
    gen.load(c, gen.join_path(runtime_dir, "host.os"), "host")
    start.links.host = gen.join_path(runtime_dir, "host.os")
  }
  # Those that the program declares, and those that only a __builtin_… names.
  outside = []
  for v in values_in(p.named) + values_in(p.hidden.names) {
    if v.k == "fn" and v.external and v.used {
      find_function(g, v)
      push(outside, v)
    }
  }
  main = get(p.top.names, "main")
  if main == nil or main.k != "fn" or main.external {
    source.problem(s, "error", source.FILE + source.LINE, "no_main", [], 1)
    return nil
  }
  c.runtime = false
  gen.tell_files(c)
  g.module = {
    path: s.files[1].path, id: "c", file: 0, stmts: [], init: nil, raw: true,
    state: g, imports: [], runtime: false, maker: make, scope: nil,
    bound: {}, mentions: [], members: [], words: {}, aliases: {}, module_uses: [],
    as_map: false, as_value: nil, fns: {}, vars: {}, consts: {}, links: {},
    floats: {}, lanes: 2, wider: []
  }
  g.sp = gen.global(c, "c.start.SP")
  c.globals[g.sp + 1].init = STACK
  c.too_deep = "c.start.too_deep"
  c.on_fault = "c.start.fault"
  place_objects(g)
  if s.errors > 0 {
    return nil
  }
  # The table of functions starts with one for NULL. SIG_IGN is 1: no
  # function has that place.
  none = c.named["c.start.no_function"]
  function_place(g, {fr: none}, nil)
  push(c.table, none)
  for v in p.functions {
    v.fr = gen.add_function(c, v.name, count_params(v), g.module, v)
  }
  for v in outside {
    if v.single != nil {
      v.fr = gen.add_function(c, v.name, v.single.nparams, g.module, v)
    }
  }
  fill_objects(g)
  g.files_at = gen.data_alloc(c, 16 * len(s.files) + 16)
  c.globals[gen.global(c, "c.start.FILES") + 1].init = g.files_at
  c.globals[gen.global(c, "c.start.WORDS") + 1].init = general_words(g)
  start = gen.add_function(c, "(start)", 0, g.module, nil)
  gen.place_of(c, start)
  make_start(g, start, main)
  start.made = true
  bytes = gen.finish(c, start)
  if s.errors > 0 {
    return nil
  }
  return bytes
}

# A function that the program only names: the library may have it.
fn find_function(g, v) {
  file = library.file_of(v.name)
  if file == nil {
    return nil
  }
  c = g.c
  m = gen.load(c, gen.join_path(g.dir, "c/" + file + ".os"), "c." + file)
  v.fr = get(m.fns, "c_" + v.name)
  if v.fr == nil and file in ["math", "number"] {
    # The same function for another kind of number. A long double is a
    # double here; a float has to be rounded.
    base = v.name[1..len(v.name) - 1]
    if v.name == "strtof" or v.name == "strtold" {
      base = "strtod"
    }
    if v.t.of.k == "float" and v.t.of.size == 4 {
      v.single = get(m.fns, "c_" + base)
    } else {
      v.fr = get(m.fns, "c_" + base)
    }
  }
}

fn count_params(v) {
  n = len(v.params)
  if v.t.of.k == "struct" {
    n += 1
  }
  if v.t.rest {
    n += 1
  }
  return n
}

# What runs first.
fn make_start(g, start, main) {
  f = gen.new_fn(g.c, start, nil)
  f.g = g
  note_file(g, main.tok.loc)
  gen.call_rt(f, "core.rt_memory")
  op(f, wasm.DROP)
  gen.call_rt(f, "big.ready")
  op(f, wasm.DROP)
  call_start(f, "begin")
  op(f, wasm.DROP)
  for v in g.p.functions {
    if v.runs == "after" {
      i64c(f, function_place(g, v, v.tok))
      gen.call(f, g.p.at_exit.fr)
      op(f, wasm.DROP)
    }
  }
  for v in g.p.functions {
    if v.runs == "before" {
      for i in 1..count_params(v) {
        i64c(f, 0)
      }
      gen.call(f, v.fr)
      op(f, wasm.DROP)
    }
  }
  n = count_params(main)
  for i in 1..n {
    if i <= 2 {
      gen.global_get(f, gen.global(g.c, "c.start." + ["ARGC", "ARGV"][i]))
    } else {
      i64c(f, 0)
    }
  }
  gen.call(f, main.fr)
  if main.t.of.k != "int" {
    op(f, wasm.DROP)
    i64c(f, 0)
  }
  call_start(f, "leave")
}

# ---------------------------------------------------------------- objects

# Gives every object its address.
fn place_objects(g) {
  p = g.p
  at = STACK
  for v in p.objects {
    if v.external {
      if v.used {
        source.wrong(p.s, v.tok, "no_object", [v.name])
      }
      v.addr = 0
    } else if v.items == nil or is_empty(v.items) {
      v.items = nil
      at = types.round_up(at, align_of(v))
      v.addr = at
      at += types.size_of(v.t)
    }
  }
  texts = types.round_up(at, PAGE)
  g.c.fixed = {at: texts, bytes: []}
  g.c.data_base = types.round_up(texts + p.text_size, PAGE)
  for v in p.objects {
    if v.items != nil {
      a = align_of(v)
      while (g.c.data_base + len(g.c.data)) mod a != 0 {
        gen.data_alloc(g.c, 8)
      }
      size = types.size_of(v.t)
      if v.most > size {
        # An array without a size at the end of it.
        size = v.most
      }
      v.addr = gen.data_alloc(g.c, size)
    }
  }
}

fn align_of(v) {
  a = types.align_of(v.t)
  if get(v, "align") != nil and v.align > a {
    a = v.align
  }
  if v.t.k == "array" and a < 16 {
    size = types.size_of(v.t)
    if size != nil and size >= 16 {
      a = 16
    }
  }
  return a
}

# Whether an object starts with zeros only.
fn is_empty(items) {
  for i in items {
    if i.e.k == "units" {
      if i.e.count > 0 {
        return false
      }
    } else if not (i.e.k == "num" and i.e.v == 0 or i.e.k == "fnum" and i.e.b == 0) {
      return false
    }
  }
  return true
}

fn fill_objects(g) {
  for v in g.p.objects {
    if v.items != nil {
      fill(g, v.addr, v.items)
    }
  }
}

# Puts initial values into the data.
fn fill(g, at, items) {
  c = g.c
  for i in items {
    e = i.e
    into = at + i.at
    if e.k == "units" {
      for j in 1..e.count {
        if j <= len(e.units) {
          gen.data_put(c, into + (j - 1) * e.size, e.units[j], e.size)
        }
      }
      continue
    }
    x = constant_of(g, e)
    if x == nil {
      continue
    }
    if has(x, "items") {
      fill(g, into, x.items)
    } else if i.m != nil {
      # Only some bits: add them to those that are there.
      n = x.v mod 2 ^ i.m.bits * 2 ^ i.m.from
      k = into - c.data_base + 1
      while n > 0 {
        c.data[k] = bit_or(c.data[k], n mod 256)
        n = floor(n / 256)
        k += 1
      }
    } else if has(x, "b") {
      if i.t.size == 4 {
        gen.data_put(c, into, single_bits(x.b), 4)
      } else {
        gen.data_put(c, into, x.b, 8)
      }
    } else {
      n = x.v
      if x.of != nil {
        n += address_of(g, x.of)
      }
      if n >= SIGN {
        n -= 2 * SIGN
      }
      gen.data_put(c, into, n, i.t.size)
    }
  }
}

fn constant_of(g, e) {
  find_constant = g.p.constant
  return find_constant(e)
}

# The 32 bits of a number that was rounded for them already.
fn single_bits(b) {
  sign = 0
  if b < 0 {
    sign = 2147483648
    b += SIGN
  }
  e = shift_right(b, 52)
  m = bit_and(b, 4503599627370495)
  if e == 2047 {
    if m != 0 {
      return sign + 2143289344
    }
    return sign + 2139095040
  }
  if e == 0 {
    return sign
  }
  e -= 896
  if e <= 0 {
    # One of those close to 0, with fewer digits.
    return sign + shift_right(m + 4503599627370496, 29 + 1 - e)
  }
  return sign + e * 8388608 + shift_right(m, 29)
}

# Where an object, a function or a text is.
fn address_of(g, e) {
  if e.k == "fn" {
    return function_place(g, e.v, e.tok)
  }
  if e.k == "str" {
    return text_at(g, e.units, e.size)
  }
  return e.v.addr
}

# The number of a function in the table: what a pointer to it is.
fn function_place(g, v, tok) {
  fr = v.fr
  if fr == nil {
    missing(g, v, tok)
    return 0
  }
  if fr.first_place == nil {
    gen.place_of(g.c, fr)
    fr.first_place = len(g.c.table)
    push(g.c.table, fr)
  }
  return fr.first_place
}

fn missing(g, v, tok) {
  if not v.noted {
    v.noted = true
    id = "no_function"
    if v.system {
      id = "not_there"
    }
    source.wrong(g.s, tok, id, [v.name])
  }
}

# The address of a text that the program has: the same one is there once.
fn text_at(g, units, size) {
  key = size + ":" + join(units, ",")
  if has(g.texts, key) {
    return g.texts[key]
  }
  bytes = g.c.fixed.bytes
  while len(bytes) mod size != 0 {
    push(bytes, 0)
  }
  at = g.c.fixed.at + len(bytes)
  for u in units {
    repeat size {
      push(bytes, bit_and(u, 255))
      u = shift_right(u, 8)
    }
  }
  repeat size {
    push(bytes, 0)
  }
  g.texts[key] = at
  return at
}

# ---------------------------------------------------------------- what the runtime says

# A text for the runtime, with a 0 after it.
fn words_at(g, text) {
  if text == nil {
    return 0
  }
  if not has(g.words, text) {
    bytes = wasm.utf8(text)
    at = gen.data_alloc(g.c, len(bytes) + 1)
    for i, b in bytes {
      gen.data_put(g.c, at + i - 1, b, 1)
    }
    g.words[text] = at
  }
  return g.words[text]
}

# Explanations for what can go wrong anywhere, in the order that
# runtime/c/start.os knows.
fn general_words(g) {
  ids = hints.AT_RUN
  at = gen.data_alloc(g.c, 8 * len(ids) + 8)
  for i, id in ids {
    gen.data_put(g.c, at + 8 * (i - 1), words_at(g, hints.at_run(g.s.speak, id)), 8)
  }
  return at
}

# The name of a file and its lines, so that a message can show one.
fn note_file(g, loc) {
  n = source.file_of(loc)
  at = g.files_at + 16 * n
  key = "file " + n
  if not has(g.words, key) {
    g.words[key] = at
    file = g.s.files[n]
    gen.data_put(g.c, at, words_at(g, file.path), 8)
    lines = join(map(file.lines, messages.without_tabs), "\n") + "\n"
    gen.data_put(g.c, at + 8, words_at(g, lines), 8)
  }
}

# A place in the program the way the runtime wants it: the column counts
# places on the screen, from 0 on.
fn shown_place(g, loc) {
  note_file(g, loc)
  file = g.s.files[source.file_of(loc)]
  n = source.line_of(loc)
  line = ""
  if n <= len(file.lines) {
    line = file.lines[n]
  }
  column = source.column_of(loc)
  return loc - column + messages.width(line, column - 1)
}

# Something went wrong here: says so and ends the program. In the text, the
# character 1 stands for the number that is in the variable t.
fn fail_here(f, tok, text, hint, t) {
  rare(f)
  g = f.g
  i64c(f, shown_place(g, tok.loc))
  i64c(f, words_at(g, text))
  i64c(f, words_at(g, hints.at_run(g.s.speak, hint)))
  if t == nil {
    i64c(f, 0)
  } else {
    gen.local_get(f, t)
  }
  call_start(f, "wrong")
  op(f, wasm.DROP)
}

fn call_start(f, name) {
  gen.call_rt(f, "c.start." + name)
}

fn rare(f) {
  if f.c.native {
    op(f, native.RARE)
  }
}

# ---------------------------------------------------------------- functions

fn make(c, fr) {
  if fr.def.single != nil {
    round_result(fr.module.state, fr)
  } else {
    define(fr.module.state, fr.def)
  }
}

# sinf and the others: what sin says, rounded to 32 bits.
fn round_result(g, fr) {
  f = gen.new_fn(g.c, fr, nil)
  f.g = g
  for i in 0..<fr.nparams {
    gen.local_get(f, i)
  }
  gen.call(f, fr.def.single)
  for b in [wasm.BITS_F64, wasm.SINGLE, wasm.DOUBLE, wasm.F64_BITS] {
    op(f, b)
  }
}

fn op(f, b) {
  push(f.code, b)
}

fn i64c(f, n) {
  push(f.code, wasm.CONST)
  if n >= SIGN {
    n -= 18446744073709551616
  }
  wasm.s(f.code, n)
}

fn define(g, v) {
  fr = v.fr
  f = gen.new_fn(g.c, fr, nil)
  f.g = g
  f.v = v
  # How many bytes of the frame are in use, and how many at most; the
  # variables with its address and with the stack's address before that.
  f.area = 0
  f.most_area = 0
  f.base_at = nil
  f.old_at = nil
  # Variables for values in between with a point: those in use.
  f.floats = []
  f.floats_used = 0
  # The blocks that break and continue leave, how many names blocks have
  # got, and how the program goes to labels (see region).
  f.to_break = ""
  f.to_continue = ""
  f.names = 0
  f.region = nil
  f.target = nil
  f.labels = 0

  i = 0
  if v.t.of.k == "struct" {
    i = 1
  }
  for x in v.params {
    x.from = i
    if x.t.k == "struct" {
      # The address of a copy that is this function's own.
      x.kind = "there"
      x.at = i
    } else if x.mem {
      in_frame(f, x)
    } else if x.t.k == "float" {
      x.kind = "local"
      x.at = float_local(f)
    } else {
      x.kind = "local"
      x.at = i
    }
    i += 1
  }
  v.rest_at = i
  for x in v.locals {
    if x.is_param {
      continue
    }
    if x.t.k == "array" and x.t.vla != nil {
      x.kind = "there"
      x.at = gen.new_local(f)
    } else if x.mem or x.t.k == "array" or x.t.k == "struct" {
      in_frame(f, x)
    } else if x.t.k == "float" {
      x.kind = "local"
      x.at = float_local(f)
    } else {
      x.kind = "local"
      x.at = gen.new_local(f)
    }
  }
  if v.frame or v.moves {
    use_frame(f)
  }
  find_labels(f, v)
  statement(f, v.body)
  # A function that ends without a return.
  leave_frame(f)
  if v.t.of.k == "struct" {
    gen.local_get(f, 0)
  } else {
    i64c(f, 0)
  }
  prologue(f)
}

# Makes room for a variable in the frame.
fn in_frame(f, x) {
  f.area = types.round_up(f.area, align_of(x))
  x.kind = "frame"
  x.at = f.area
  size = types.size_of(x.t)
  if size == nil {
    size = 8
  }
  f.area += size
  use_frame(f)
}

fn use_frame(f) {
  if f.base_at == nil {
    f.base_at = gen.new_local(f)
    f.old_at = gen.new_local(f)
  }
  if f.area > f.most_area {
    f.most_area = f.area
  }
}

# What comes before the code of the function, now that the size of its frame
# is known.
fn prologue(f) {
  v = f.v
  rest = f.code
  f.code = f.fr.before
  if f.base_at != nil {
    gen.global_get(f, f.g.sp)
    gen.local_tee(f, f.old_at)
    i64c(f, -types.round_up(f.most_area, 16))
    op(f, wasm.ADD)
    gen.local_tee(f, f.base_at)
    gen.global_set(f, f.g.sp)
    gen.local_get(f, f.base_at)
    i64c(f, 2 * PAGE)
    op(f, wasm.LT)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    rare(f)
    call_start(f, "too_deep")
    op(f, wasm.DROP)
    gen.close(f)
  }
  for x in v.params {
    if x.kind == "frame" {
      gen.local_get(f, f.base_at)
      op(f, wasm.WRAP)
      gen.local_get(f, x.from)
      if x.t.k == "float" {
        op(f, wasm.BITS_F64)
      }
      store(f, x.t, x.at)
    } else if x.t.k == "float" {
      gen.local_get(f, x.from)
      op(f, wasm.BITS_F64)
      gen.local_set(f, x.at)
    }
  }
  f.code = rest
}

# Puts the stack back to what it was before the function.
fn leave_frame(f) {
  if f.base_at != nil {
    gen.local_get(f, f.old_at)
    gen.global_set(f, f.g.sp)
  }
}

fn float_local(f) {
  i = gen.new_local(f)
  gen.note_type(f, i, "f")
  return i
}

# A place for a value in between.
fn temp_for(f, t) {
  if t.k != "float" {
    return gen.temp(f)
  }
  if f.c.native {
    return float_local(f)
  }
  f.floats_used += 1
  if f.floats_used > len(f.floats) {
    push(f.floats, float_local(f))
  }
  return f.floats[f.floats_used]
}

# Room in the frame until the end of the statement.
fn room(f, size) {
  at = types.round_up(f.area, 16)
  f.area = at + size
  use_frame(f)
  return at
}

fn new_label(f, word) {
  f.names += 1
  return word + f.names
}

# ---------------------------------------------------------------- labels

# goto and switch can go to any place of the function, but WebAssembly has
# only blocks that can be left and loops that can start again. So a list of
# statements with labels in it (a region) looks like this:
#
#   loop            if something goes back to a label
#     block 2
#       block 1
#         where to go: leaves one of the blocks, or none
#         the statements before the first label
#       end
#       the first statement with a label in it, and those after it
#     end
#     the next one
#   end
#
# A label can be inside of such a statement. Then the variable f.target
# has its number, and every if, loop and list on the way there looks at it.
# At the label it is 0 again.

# Finds the labels that something goes to, and gives them numbers.
fn find_labels(f, v) {
  for l in values_in(v.labels) {
    l.uses = 0
    l.id = 0
  }
  for s in v.gotos {
    l = v.labels[s.name]
    l.uses += 1
    s.goes = l
  }
  found = look(f, v.body)
  # Some may be inside of an expression, where this does not look.
  f.hidden = 0
  if found != nil {
    f.hidden = len(v.gotos) - len(found.gotos)
  }
}

# (The file ../values.os has the name of the built-in function for this.)
fn values_in(m) {
  found = []
  for name in keys(m) {
    push(found, m[name])
  }
  return found
}

# What a statement has inside: {labels, gotos}, or nil when there is
# nothing of that. Notes for the statement whether something outside goes
# to a label inside of it.
fn look(f, s) {
  if s == nil {
    return nil
  }
  k = s.k
  if k == "expr" or k == "init" or k == "return" {
    return nil
  }
  if k == "case" or k == "label" {
    if k == "label" and s.uses == 0 {
      return nil
    }
    f.labels += 1
    s.id = f.labels
    return {labels: [s], gotos: []}
  }
  if k == "goto" {
    return {labels: [], gotos: [s.goes]}
  }
  all = nil
  if k == "block" {
    s.where = {}
    s.back = false
    jumps = []
    for i, x in s.stmts {
      y = look(f, x)
      if y != nil {
        if all == nil {
          all = {labels: [], gotos: []}
        }
        for l in y.labels {
          s.where[str(l.id)] = i
          push(all.labels, l)
        }
        for l in y.gotos {
          push(jumps, [i, l])
          push(all.gotos, l)
        }
      }
    }
    for j in jumps {
      i = get(s.where, str(j[2].id))
      if i != nil and i <= j[1] {
        s.back = true
      }
    }
  } else if k == "if" {
    all = look(f, s.a)
    y = look(f, s.b)
    if all == nil {
      all = y
    } else if y != nil {
      all = {labels: all.labels + y.labels, gotos: all.gotos + y.gotos}
    }
  } else if k == "while" or k == "do" or k == "for" {
    all = look(f, s.a)
  } else if k == "switch" {
    if s.a == nil or s.a.k != "block" {
      stmts = []
      if s.a != nil {
        push(stmts, s.a)
      }
      s.a = {k: "block", stmts: stmts, tok: s.tok}
    }
    all = look(f, s.a)
    if all != nil {
      # Only the switch itself goes to its cases.
      all = {labels: filter(all.labels, l => l.k == "label"), gotos: all.gotos}
      s.a.entered = is_entered(all)
    }
  } else {
    return nil
  }
  s.entered = is_entered(all)
  return all
}

fn is_entered(all) {
  if all == nil {
    return false
  }
  for l in all.labels {
    if l.k == "case" {
      return true
    }
    n = 0
    for x in all.gotos {
      if x.id == l.id {
        n += 1
      }
    }
    if n < l.uses {
      return true
    }
  }
  return false
}

fn entered(s) {
  return s != nil and get(s, "entered", false)
}

fn target_of(f) {
  if f.target == nil {
    f.target = gen.new_local(f)
  }
  return f.target
}

# A list of statements with labels. `sw` is what a switch goes by: {value,
# cases, other, done}, or nil.
fn region(f, b, sw) {
  r = {block: b, name: new_label(f, "part"), up: f.region, parts: {}, now: 0, loop: b.back or f.hidden > 0}
  with_label = {}
  for i in values_in(b.where) {
    with_label[str(i)] = true
  }
  # Where each part starts. Labels one after the other share one.
  starts = []
  run = false
  for i, s in b.stmts {
    if has(with_label, str(i)) {
      direct = s.k == "label" or s.k == "case"
      if not (direct and run) {
        push(starts, i)
      }
      r.parts[str(i)] = len(starts)
      run = direct
    } else {
      run = false
    }
  }
  f.region = r
  if r.loop {
    gen.open(f, r.name, wasm.LOOP, wasm.NOTHING)
  }
  k = len(starts)
  while k >= 1 {
    gen.open(f, r.name + "." + k, wasm.BLOCK, wasm.NOTHING)
    k -= 1
  }
  if b.entered or r.loop {
    gen.local_get(f, target_of(f))
    nonzero(f)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    go_to_target(f, b, sw)
    gen.close(f)
  }
  if sw != nil {
    items = sorted(sw.cases, c => c.v)
    go_to_case(f, sw, items, 1, len(items))
  }
  first = len(b.stmts) + 1
  if len(starts) > 0 {
    first = starts[1]
  }
  if sw == nil {
    several(f, b.stmts, 1, first - 1)
  }
  for k, i in starts {
    gen.close(f)
    r.now = k
    stop = len(b.stmts)
    if k < len(starts) {
      stop = starts[k + 1] - 1
    }
    several(f, b.stmts, i, stop)
  }
  if r.loop {
    gen.close(f)
  }
  f.region = r.up
}

# Leaves the block whose end the label in f.target has.
fn go_to_target(f, b, sw) {
  r = f.region
  for key in keys(b.where) {
    i = b.where[key]
    if sw != nil and b.stmts[i].k == "case" {
      continue
    }
    gen.local_get(f, target_of(f))
    i64c(f, num(key))
    op(f, wasm.EQ)
    gen.br_if_to(f, r.name + "." + r.parts[str(i)])
  }
}

fn go_to_case(f, sw, items, a, z) {
  if z - a < 4 {
    i = a
    while i <= z {
      c = items[i]
      gen.local_get(f, sw.value)
      if c.last != nil {
        i64c(f, c.v)
        op(f, wasm.SUB)
        i64c(f, c.last - c.v)
        op(f, wasm.LE_U)
      } else {
        i64c(f, c.v)
        op(f, wasm.EQ)
      }
      r = f.region
      j = r.block.where[str(c.id)]
      if r.block.stmts[j].k == "case" {
        gen.br_if_to(f, r.name + "." + r.parts[str(j)])
      } else {
        gen.open(f, "if", wasm.IF, wasm.NOTHING)
        go_to(f, c)
        gen.close(f)
      }
      i += 1
    }
    if sw.other != nil {
      go_to(f, sw.other)
    } else {
      gen.br_to(f, sw.done, 0)
    }
    return nil
  }
  middle = floor((a + z) / 2)
  gen.local_get(f, sw.value)
  i64c(f, items[middle].v)
  if sw.signed {
    op(f, wasm.LT)
  } else {
    op(f, wasm.LT_U)
  }
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  go_to_case(f, sw, items, a, middle - 1)
  gen.close(f)
  go_to_case(f, sw, items, middle, z)
}

# goto a label, or a case that is deeper inside of its switch.
fn go_to(f, l) {
  r = f.region
  while r != nil {
    i = get(r.block.where, str(l.id))
    if i != nil {
      part = r.parts[str(i)]
      direct = r.block.stmts[i].k == l.k
      if not direct or part <= r.now {
        i64c(f, l.id)
        gen.local_set(f, target_of(f))
      }
      if part > r.now {
        gen.br_to(f, r.name + "." + part, 0)
      } else {
        gen.br_to(f, r.name, 0)
      }
      return nil
    }
    r = r.up
  }
}

# ---------------------------------------------------------------- statements

fn several(f, stmts, a, z) {
  i = a
  while i <= z {
    statement(f, stmts[i])
    i += 1
  }
}

fn statement(f, s) {
  if s == nil {
    return nil
  }
  used = f.used
  floats_used = f.floats_used
  area = f.area
  k = s.k
  if k == "expr" {
    effect(f, s.e)
  } else if k == "block" {
    if s.where == {} or len(values_in(s.where)) == 0 {
      several(f, s.stmts, 1, len(s.stmts))
    } else {
      region(f, s, nil)
    }
  } else if k == "if" {
    if_statement(f, s)
  } else if k == "while" {
    loop(f, s, s.c, nil, false)
  } else if k == "do" {
    loop(f, s, s.c, nil, true)
  } else if k == "for" {
    for_statement(f, s)
  } else if k == "switch" {
    switch_statement(f, s)
  } else if k == "label" or k == "case" {
    if k == "label" and s.uses > 0 or get(s, "inside", false) {
      i64c(f, 0)
      gen.local_set(f, target_of(f))
    }
  } else if k == "goto" {
    go_to(f, s.goes)
  } else if k == "break" {
    gen.br_to(f, f.to_break, 0)
  } else if k == "continue" {
    gen.br_to(f, f.to_continue, 0)
  } else if k == "return" {
    return_statement(f, s)
  } else if k == "init" {
    initialize(f, s.v, s.items)
  } else if k == "room" {
    # An array whose size is found out now. Its place starts below the one
    # before it that is still there, so that a loop does not use up the
    # stack.
    if not f.v.takes {
      if s.below == nil {
        gen.local_get(f, f.base_at)
      } else {
        gen.local_get(f, s.below.at)
      }
      gen.global_set(f, f.g.sp)
    }
    size_value(f, s.v.t)
    take_stack(f)
    gen.local_set(f, s.v.at)
  }
  f.used = used
  f.floats_used = floats_used
  f.area = area
}

fn if_statement(f, s) {
  known = values.known_truth(s.c)
  into_a = entered(s.a)
  into_b = entered(s.b)
  if into_a or into_b {
    gen.local_get(f, target_of(f))
    nonzero(f)
    gen.open(f, "if", wasm.IF, wasm.I32)
    if into_a and into_b {
      # Whether the label is in the first part.
      i64c(f, 0)
      for l in labels_in(s.a) {
        gen.local_get(f, f.target)
        i64c(f, l.id)
        op(f, wasm.EQ)
        op(f, wasm.EXTEND_U)
        op(f, wasm.OR)
      }
      nonzero(f)
    } else {
      gen.i32c(f, values.one_if(into_a))
    }
    op(f, wasm.ELSE)
    cond(f, s.c)
    gen.close(f)
  } else if known != nil {
    if known == 1 {
      statement(f, s.a)
    } else {
      statement(f, s.b)
    }
    return nil
  } else {
    cond(f, s.c)
  }
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  statement(f, s.a)
  if s.b != nil {
    op(f, wasm.ELSE)
    statement(f, s.b)
  }
  gen.close(f)
}

fn labels_in(s) {
  if s.k == "block" {
    found = []
    for x in s.stmts {
      found += labels_in(x)
    }
    return found
  }
  if s.k == "label" and s.uses > 0 or s.k == "case" {
    return [s]
  }
  if s.k == "if" {
    if s.b == nil {
      return labels_in(s.a)
    }
    return labels_in(s.a) + labels_in(s.b)
  }
  if s.k in ["while", "do", "for", "switch"] and s.a != nil {
    return filter(labels_in(s.a), l => l.k == "label" or s.k != "switch")
  }
  return []
}

fn for_statement(f, s) {
  if entered(s) {
    gen.local_get(f, target_of(f))
    op(f, wasm.EQZ)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    several(f, s.first, 1, len(s.first))
    gen.close(f)
  } else {
    several(f, s.first, 1, len(s.first))
  }
  loop(f, s, s.c, s.next, false)
}

# All loops: c is the condition (nil: none), `next` what comes after each
# round, and body_first is for do … while.
fn loop(f, s, c, next, body_first) {
  outer_break = f.to_break
  outer_continue = f.to_continue
  done = new_label(f, "break")
  again = new_label(f, "loop")
  f.to_break = done
  f.to_continue = new_label(f, "continue")
  if c != nil and values.known_truth(c) == 1 {
    c = nil
  }
  gen.open(f, done, wasm.BLOCK, wasm.NOTHING)
  if c != nil and not body_first {
    if entered(s) {
      gen.local_get(f, target_of(f))
      op(f, wasm.EQZ)
      gen.open(f, "if", wasm.IF, wasm.NOTHING)
      cond(f, c)
      op(f, wasm.I32_EQZ)
      gen.br_if_to(f, done)
      gen.close(f)
    } else {
      cond(f, c)
      op(f, wasm.I32_EQZ)
      gen.br_if_to(f, done)
    }
  }
  gen.open(f, again, wasm.LOOP, wasm.NOTHING)
  saved = nil
  if f.v.moves and f.base_at != nil {
    # What the body takes from the stack is free after each round.
    saved = gen.new_local(f)
    gen.global_get(f, f.g.sp)
    gen.local_set(f, saved)
  }
  gen.open(f, f.to_continue, wasm.BLOCK, wasm.NOTHING)
  statement(f, s.a)
  gen.close(f)
  if saved != nil {
    gen.local_get(f, saved)
    gen.global_set(f, f.g.sp)
  }
  if next != nil {
    used = f.used
    effect(f, next)
    f.used = used
  }
  if c != nil {
    # The condition is here a second time, so that each round has only one
    # jump.
    cond(f, c)
    gen.br_if_to(f, again)
  } else {
    gen.br_to(f, again, 0)
  }
  gen.close(f)
  gen.close(f)
  f.to_break = outer_break
  f.to_continue = outer_continue
}

fn switch_statement(f, s) {
  outer = f.to_break
  done = new_label(f, "break")
  value = gen.temp(f)
  if entered(s) {
    gen.local_get(f, target_of(f))
    op(f, wasm.EQZ)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    expr(f, s.e)
    gen.local_set(f, value)
    gen.close(f)
  } else {
    expr(f, s.e)
    gen.local_set(f, value)
  }
  for c in s.cases + [s.other] {
    if c != nil {
      c.inside = s.a.stmts[s.a.where[str(c.id)]].k != "case"
    }
  }
  gen.open(f, done, wasm.BLOCK, wasm.NOTHING)
  f.to_break = done
  region(f, s.a, {
    value: value, cases: s.cases, other: s.other, done: done, signed: s.e.t.signed
  })
  gen.close(f)
  f.to_break = outer
}

fn return_statement(f, s) {
  t = f.v.t.of
  if s.e == nil or t.k == "void" {
    if s.e != nil {
      effect(f, s.e)
    }
    leave_frame(f)
    i64c(f, 0)
  } else if t.k == "struct" {
    expr(f, s.e)
    from = gen.temp(f)
    gen.local_set(f, from)
    copy_bytes(f, 0, 0, from, 0, types.size_of(t))
    leave_frame(f)
    gen.local_get(f, 0)
  } else {
    expr(f, s.e)
    if t.k == "float" {
      op(f, wasm.F64_BITS)
    }
    leave_frame(f)
  }
  op(f, wasm.RETURN)
}

# How many bytes a type takes, also when that is found out only now.
fn size_value(f, t) {
  if t.k == "array" and t.vla != nil {
    expr(f, t.vla)
    size_value(f, t.of)
    op(f, wasm.MUL)
  } else {
    i64c(f, types.size_of(t))
  }
}

# Takes so many bytes from the stack, and leaves their address.
fn take_stack(f) {
  t = gen.temp(f)
  gen.local_set(f, t)
  gen.global_get(f, f.g.sp)
  gen.local_get(f, t)
  op(f, wasm.SUB)
  i64c(f, -16)
  op(f, wasm.AND)
  gen.local_tee(f, t)
  gen.global_set(f, f.g.sp)
  gen.local_get(f, t)
  i64c(f, 2 * PAGE)
  op(f, wasm.LT)
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  rare(f)
  call_start(f, "too_deep")
  op(f, wasm.DROP)
  gen.close(f)
  gen.local_get(f, t)
}

# ---------------------------------------------------------------- initial values

# Gives a local variable its first value.
fn initialize(f, v, items) {
  if types.is_scalar(v.t) {
    if len(items) == 0 {
      return nil
    }
    if v.kind == "local" {
      expr(f, items[1].e)
      gen.local_set(f, v.at)
    } else {
      gen.local_get(f, f.base_at)
      op(f, wasm.WRAP)
      expr(f, items[1].e)
      store(f, v.t, v.at)
    }
    return nil
  }
  size = types.size_of(v.t)
  if size == nil or size == 0 {
    for i in items {
      if i.e.k != "units" {
        effect(f, i.e)
      }
    }
    return nil
  }
  g = f.g
  known = len(items) > 4
  covered = 0
  for i in items {
    if i.m != nil {
      covered = -size
    }
    if i.e.k == "units" {
      covered += i.e.count * i.e.size
    } else {
      covered += types.size_of(i.t)
      if known and constant_of(g, i.e) == nil {
        known = false
      }
    }
  }
  if known {
    # All of it is known: a copy of what is in the data.
    at = gen.data_alloc(g.c, size)
    fill(g, at, items)
    from = gen.temp(f)
    i64c(f, at)
    gen.local_set(f, from)
    copy_bytes(f, f.base_at, v.at, from, 0, size)
    return nil
  }
  if covered != size {
    clear(f, v.at, size)
  }
  for i in items {
    used = f.used
    at = v.at + i.at
    e = i.e
    if e.k == "units" {
      if e.count > 0 {
        n = e.count
        if n > len(e.units) + 1 {
          n = len(e.units) + 1
        }
        from = gen.temp(f)
        i64c(f, text_at(g, e.units, e.size))
        gen.local_set(f, from)
        copy_bytes(f, f.base_at, at, from, 0, n * e.size)
      }
    } else if i.t.k == "struct" {
      expr(f, e)
      from = gen.temp(f)
      gen.local_set(f, from)
      copy_bytes(f, f.base_at, at, from, 0, types.size_of(i.t))
    } else if i.m != nil {
      expr(f, e)
      x = gen.temp(f)
      gen.local_set(f, x)
      store_bits(f, i.m, f.base_at, at, x)
    } else {
      gen.local_get(f, f.base_at)
      op(f, wasm.WRAP)
      stored(f, e, i.t)
      store(f, i.t, at)
    }
    f.used = used
  }
}

fn clear(f, at, size) {
  if size > FEW_BYTES {
    gen.local_get(f, f.base_at)
    i64c(f, at)
    op(f, wasm.ADD)
    i64c(f, 0)
    i64c(f, size)
    call_start(f, "fill")
    op(f, wasm.DROP)
    return nil
  }
  done = 0
  while done < size {
    n = piece(size - done)
    gen.local_get(f, f.base_at)
    op(f, wasm.WRAP)
    i64c(f, 0)
    gen.memory_at(f, STORES[n], ALIGN[n], at + done)
    done += n
  }
}

let LOADS = [wasm.LOAD8, wasm.LOAD16, nil, wasm.LOAD32, nil, nil, nil, wasm.LOAD]
let STORES = [wasm.STORE8, wasm.STORE16, nil, wasm.STORE32, nil, nil, nil, wasm.STORE]
let ALIGN = [0, 1, 0, 2, 0, 0, 0, 3]

fn piece(left) {
  if left >= 8 {
    return 8
  }
  if left >= 4 {
    return 4
  }
  if left >= 2 {
    return 2
  }
  return 1
}

# Copies `size` bytes between two places: each is an address in a variable
# and how far from there.
fn copy_bytes(f, into, into_at, from, from_at, size) {
  if size > FEW_BYTES {
    gen.local_get(f, into)
    add_number(f, into_at)
    gen.local_get(f, from)
    add_number(f, from_at)
    i64c(f, size)
    call_start(f, "copy")
    op(f, wasm.DROP)
    return nil
  }
  done = 0
  while done < size {
    n = piece(size - done)
    gen.local_get(f, into)
    op(f, wasm.WRAP)
    gen.local_get(f, from)
    op(f, wasm.WRAP)
    gen.memory_at(f, LOADS[n], ALIGN[n], from_at + done)
    gen.memory_at(f, STORES[n], ALIGN[n], into_at + done)
    done += n
  }
}

fn add_number(f, n) {
  if n != 0 {
    i64c(f, n)
    op(f, wasm.ADD)
  }
}

# ---------------------------------------------------------------- memory

# The value at the address on the stack (32 bits) + at.
fn load(f, t, at) {
  if t.k == "float" {
    if t.size == 4 {
      gen.memory_at(f, wasm.LOAD_SINGLE, 2, at)
      op(f, wasm.DOUBLE)
    } else {
      gen.memory_at(f, wasm.LOAD_FLOAT, 3, at)
    }
  } else if t.size == 8 {
    gen.memory_at(f, wasm.LOAD, 3, at)
  } else if t.size == 4 {
    if t.signed {
      gen.memory_at(f, wasm.LOAD32_S, 2, at)
    } else {
      gen.memory_at(f, wasm.LOAD32, 2, at)
    }
  } else if t.size == 2 {
    if t.signed {
      gen.memory_at(f, wasm.LOAD16_S, 1, at)
    } else {
      gen.memory_at(f, wasm.LOAD16, 1, at)
    }
  } else if t.signed {
    gen.memory_at(f, wasm.LOAD8_S, 0, at)
  } else {
    gen.memory_at(f, wasm.LOAD8, 0, at)
  }
}

# Stores the value on the stack at the address below it + at.
fn store(f, t, at) {
  if t.k == "float" {
    if t.size == 4 {
      op(f, wasm.SINGLE)
      gen.memory_at(f, wasm.STORE_SINGLE, 2, at)
    } else {
      gen.memory_at(f, wasm.STORE_FLOAT, 3, at)
    }
  } else {
    gen.memory_at(f, STORES[t.size], ALIGN[t.size], at)
  }
}

# How many bytes have all the bits of a member with only some.
fn unit_of(m) {
  if m.from + m.bits > 8 * m.t.size {
    return 8
  }
  return m.t.size
}

# The value of a member with only some bits, whose address (32 bits) is on
# the stack.
fn load_bits(f, m, at) {
  n = unit_of(m)
  gen.memory_at(f, LOADS[n], ALIGN[n], at)
  if m.t.signed {
    i64c(f, 64 - m.from - m.bits)
    op(f, wasm.SHL)
    i64c(f, 64 - m.bits)
    op(f, wasm.SHR)
  } else {
    if m.from > 0 {
      i64c(f, m.from)
      op(f, wasm.SHR_U)
    }
    if m.bits < 64 {
      i64c(f, shift_left(1, m.bits) - 1)
      op(f, wasm.AND)
    }
  }
}

# Stores the variable x in such a member: `base` is the variable with the
# address of the struct, and `at` how far from there the member is.
fn store_bits(f, m, base, at, x) {
  n = unit_of(m)
  mask = shift_left(1, m.bits) - 1
  gen.local_get(f, base)
  op(f, wasm.WRAP)
  gen.local_get(f, base)
  op(f, wasm.WRAP)
  gen.memory_at(f, LOADS[n], ALIGN[n], at)
  i64c(f, 18446744073709551615 - shift_left(mask, m.from))
  op(f, wasm.AND)
  gen.local_get(f, x)
  i64c(f, mask)
  op(f, wasm.AND)
  if m.from > 0 {
    i64c(f, m.from)
    op(f, wasm.SHL)
  }
  op(f, wasm.OR)
  gen.memory_at(f, STORES[n], ALIGN[n], at)
}

# ---------------------------------------------------------------- places

# Leaves the address of a place (64 bits), and returns how far from there it
# is. `use` says what for, for messages: load, store or member.
fn place(f, e, use) {
  k = e.k
  if k == "local" {
    if e.v.kind == "frame" {
      gen.local_get(f, f.base_at)
      return e.v.at
    }
    gen.local_get(f, e.v.at)
    return 0
  }
  if k == "object" {
    i64c(f, e.v.addr)
    return 0
  }
  if k == "str" {
    i64c(f, text_at(f.g, e.units, e.size))
    return 0
  }
  if k == "member" {
    if use != "address" {
      use = "member"
    }
    at = place(f, e.a, use)
    return at + e.m.at
  }
  if k == "deref" {
    return pointed(f, e.a, e.t, use, e.tok)
  }
  if k == "index" {
    return item_place(f, e, use)
  }
  if k == "literal" {
    initialize(f, e.v, e.items)
    gen.local_get(f, f.base_at)
    return e.v.at
  }
  # A struct that a function returned, and the like: its address.
  expr(f, e)
  return 0
}

# The place that the pointer a points to.
fn pointed(f, a, t, use, tok) {
  if a.k == "move" and a.b.k == "num" and a.size.k == "num" and a.b.v >= 0 and not a.minus {
    by = a.b.v * a.size.v
    if by < 1048576 {
      return pointed(f, a.a, t, use, tok) + by
    }
  }
  if a.k == "decay" or a.k == "address" and a.a.k != "fn" {
    return place(f, a.a, use)
  }
  expr(f, a)
  if not f.c.native and f.g.checks and use != "address" {
    x = simple(f, a)
    if x == nil {
      x = gen.temp(f)
      gen.local_tee(f, x)
    }
    i64c(f, PAGE)
    op(f, wasm.LT_U)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    fail_null(f, a.t.of, use, tok, x)
    gen.close(f)
    gen.local_get(f, x)
  }
  return 0
}

fn fail_null(f, t, use, tok, x) {
  name = types.shown(types.without_const(t))
  text = "load of null pointer of type '" + name + "'"
  if use == "store" {
    text = "store to null pointer of type '" + name + "'"
  } else if use == "member" {
    text = "member access within null pointer of type '" + name + "'"
  }
  fail_here(f, tok, text, "null", x)
}

# The local variable whose value an expression is, or nil.
fn simple(f, e) {
  while e.k == "cast" and is_same_value(e.a.t, e.t) {
    e = e.a
  }
  if e.k == "local" and e.v.kind == "local" and e.t.k != "float" {
    return e.v.at
  }
  return nil
}

fn item_place(f, e, use) {
  a = e.a
  i = e.i
  if i.k == "num" and e.size.k == "num" {
    if a.t.k == "array" {
      at = place(f, a, use)
    } else {
      at = pointed(f, a, e.t, use, e.tok)
    }
    if e.count != nil and e.count.k == "num" and f.g.checks {
      n = e.count.v
      if i.v < 0 or i.v > n or i.v == n and use != "address" {
        x = gen.temp(f)
        i64c(f, i.v)
        gen.local_set(f, x)
        fail_index(f, e, x)
      }
    }
    by = i.v * e.size.v
    if by >= 0 and by < 1048576 {
      return at + by
    }
    i64c(f, by)
    op(f, wasm.ADD)
    return at
  }
  # The number first, unless that changes what the program does.
  x = simple(f, i)
  first = x == nil and not (has_effects(a) and has_effects(i))
  if first {
    expr(f, i)
    x = gen.temp(f)
    gen.local_set(f, x)
  }
  if x != nil {
    check_index(f, e, x, use)
  }
  if a.t.k == "array" {
    at = place(f, a, use)
  } else {
    at = pointed(f, a, e.t, use, e.tok)
  }
  if x == nil {
    expr(f, i)
    x = gen.temp(f)
    gen.local_set(f, x)
    check_index(f, e, x, use)
  }
  gen.local_get(f, x)
  scaled(f, e.size)
  op(f, wasm.ADD)
  return at
}

fn check_index(f, e, x, use) {
  if e.count == nil or not f.g.checks {
    return nil
  }
  gen.local_get(f, x)
  expr(f, e.count)
  if use == "address" {
    # One after the last is no place, but has an address.
    op(f, wasm.GT_U)
  } else {
    op(f, wasm.GE_U)
  }
  gen.open(f, "if", wasm.IF, wasm.NOTHING)
  fail_index(f, e, x)
  gen.close(f)
}

fn fail_index(f, e, x) {
  t = types.shown(types.without_const(e.a.t))
  fail_here(f, e.tok, "index \u{1} out of bounds for type '" + t + "'", "index", x)
}

# The number on the stack times the size of an item.
fn scaled(f, size) {
  if size.k == "num" {
    n = size.v
    if n == 1 {
      return nil
    }
    if n > 0 and bit_and(n, n - 1) == 0 {
      k = 0
      while n > 1 {
        n = shift_right(n, 1)
        k += 1
      }
      i64c(f, k)
      op(f, wasm.SHL)
      return nil
    }
  }
  expr(f, size)
  op(f, wasm.MUL)
}

# ---------------------------------------------------------------- conditions

fn nonzero(f) {
  i64c(f, 0)
  op(f, wasm.NE)
}

# Leaves 1 or 0 as a number of 32 bits.
fn cond(f, e) {
  k = e.k
  known = values.known_truth(e)
  if known != nil {
    gen.i32c(f, known)
  } else if k == "cmp" {
    compare(f, e)
  } else if k == "not" {
    cond(f, e.a)
    op(f, wasm.I32_EQZ)
  } else if k == "and" {
    cond(f, e.a)
    gen.open(f, "if", wasm.IF, wasm.I32)
    cond(f, e.b)
    op(f, wasm.ELSE)
    gen.i32c(f, 0)
    gen.close(f)
  } else if k == "or" {
    cond(f, e.a)
    gen.open(f, "if", wasm.IF, wasm.I32)
    gen.i32c(f, 1)
    op(f, wasm.ELSE)
    cond(f, e.b)
    gen.close(f)
  } else if k == "cast" and e.t.k == "int" and types.is_scalar(e.a.t) and (e.t.rank == 0 or e.a.t.k == "int" and e.t.size >= e.a.t.size) {
    cond(f, e.a)
  } else {
    expr(f, e)
    if e.t.k == "float" {
      gen.float_of(f, 0)
      op(f, wasm.F64_NE)
    } else {
      nonzero(f)
    }
  }
}

let COMPARE = {
  "==": wasm.EQ, "!=": wasm.NE, "<": wasm.LT, "<=": wasm.LE, ">": wasm.GT,
  ">=": wasm.GE
}
let COMPARE_U = {
  "==": wasm.EQ, "!=": wasm.NE, "<": wasm.LT_U, "<=": wasm.LE_U,
  ">": wasm.GT_U, ">=": wasm.GE_U
}
let COMPARE_F = {
  "==": wasm.F64_EQ, "!=": wasm.F64_NE, "<": wasm.F64_LT, "<=": wasm.F64_LE,
  ">": wasm.F64_GT, ">=": wasm.F64_GE
}

fn compare(f, e) {
  t = e.a.t
  both(f, e.a, e.b, true, false)
  if t.k == "float" {
    op(f, COMPARE_F[e.op])
  } else if t.k == "ptr" or t.size == 8 and not t.signed {
    op(f, COMPARE_U[e.op])
  } else {
    op(f, COMPARE[e.op])
  }
}

# ---------------------------------------------------------------- expressions

# Whether working it out changes something.
fn has_effects(e) {
  if has(e, "fx") {
    return e.fx
  }
  k = e.k
  yes = false
  if k in ["set", "change", "step", "call", "body", "room", "next_arg", "start_args", "copy_args", "literal", "never"] {
    yes = true
  } else if k == "choose" {
    yes = has_effects(e.c) or has_effects(e.a) or has_effects(e.b)
  } else if k == "index" {
    yes = has_effects(e.a) or has_effects(e.i)
  } else if k in ["bin", "cmp", "and", "or", "move", "apart", "comma"] {
    yes = has_effects(e.a) or has_effects(e.b)
  } else if k in ["member", "deref", "address", "decay", "cast", "neg", "not", "inv"] {
    yes = has_effects(e.a)
  }
  e.fx = yes
  return yes
}

# A variable by itself.
fn is_variable(e) {
  while e.k == "cast" and e.a.t.k != "float" and e.t.k != "float" {
    e = e.a
  }
  return (e.k == "local" or e.k == "object") and types.is_scalar(e.t)
}

# Two values, a and then b. Where C leaves the order open it is the one of
# gcc: a variable on the left counts after what is on the right, when the
# operator allows to change places. `low`: see low_bits.
fn both(f, a, b, may_swap, low) {
  if has_effects(b) and is_variable(a) and (may_swap or simple(f, a) != nil or a.k == "local" and a.v.kind == "local") {
    side(f, b, low)
    x = temp_for(f, b.t)
    gen.local_set(f, x)
    side(f, a, low)
    gen.local_get(f, x)
  } else {
    side(f, a, low)
    side(f, b, low)
  }
}

fn side(f, e, low) {
  if low {
    low_bits(f, e)
  } else {
    expr(f, e)
  }
}

# Works something out only for what it changes.
fn effect(f, e) {
  k = e.k
  if k == "set" {
    assign(f, e, false)
  } else if k == "change" {
    change(f, e, false)
  } else if k == "step" {
    step(f, e, false)
  } else if k == "call" {
    call(f, e)
    if e.t.k != "void" {
      op(f, wasm.DROP)
    }
  } else if k == "comma" {
    effect(f, e.a)
    effect(f, e.b)
  } else if k == "cast" and e.a.t.k != "void" and (e.t.k == "void" or not has_effects(e.a)) {
    effect(f, e.a)
  } else if k == "choose" {
    cond(f, e.c)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    effect(f, e.a)
    if has_effects(e.b) {
      op(f, wasm.ELSE)
      effect(f, e.b)
    }
    gen.close(f)
  } else if k == "and" or k == "or" {
    cond(f, e.a)
    if k == "or" {
      op(f, wasm.I32_EQZ)
    }
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    effect(f, e.b)
    gen.close(f)
  } else if k == "body" {
    body(f, e, false)
  } else if has_effects(e) or k == "deref" or k == "index" {
    expr(f, e)
    if e.t.k != "void" {
      op(f, wasm.DROP)
    }
  }
}

# Leaves the value of an expression: a number of 64 bits, one with a point,
# the address of a struct, or nothing for void.
fn expr(f, e) {
  k = e.k
  t = e.t
  if k == "num" {
    i64c(f, e.v)
  } else if k == "fnum" {
    b = e.b
    if b >= SIGN {
      b -= 2 * SIGN
    }
    gen.float_of(f, b)
  } else if k == "local" and e.v.kind == "local" {
    gen.local_get(f, e.v.at)
  } else if k == "member" and e.m.bits != nil {
    at = place(f, e, "load")
    op(f, wasm.WRAP)
    load_bits(f, e.m, at)
  } else if k in ["local", "object", "member", "deref", "index", "literal", "str"] {
    at = place(f, e, "load")
    if t.k == "struct" or t.k == "array" or t.k == "func" {
      add_number(f, at)
    } else {
      op(f, wasm.WRAP)
      load(f, t, at)
    }
  } else if k == "decay" {
    add_number(f, place(f, e.a, "address"))
  } else if k == "address" {
    if e.a.k == "fn" {
      i64c(f, function_place(f.g, e.a.v, e.a.tok))
    } else {
      add_number(f, place(f, e.a, "address"))
    }
  } else if k == "cast" {
    cast(f, e)
  } else if k == "neg" and t.k == "float" {
    expr(f, e.a)
    op(f, wasm.F64_BITS)
    i64c(f, SIGN)
    op(f, wasm.XOR)
    op(f, wasm.BITS_F64)
  } else if k == "neg" {
    low_bits(f, e)
    fit(f, t)
  } else if k == "inv" {
    expr(f, e.a)
    i64c(f, -1)
    op(f, wasm.XOR)
    if not t.signed {
      fit(f, t)
    }
  } else if k in ["cmp", "and", "or", "not"] {
    cond(f, e)
    op(f, wasm.EXTEND_U)
  } else if k == "bin" {
    binary(f, e)
  } else if k == "move" {
    both(f, e.a, e.b, not e.minus, false)
    scaled(f, e.size)
    if e.minus {
      op(f, wasm.SUB)
    } else {
      op(f, wasm.ADD)
    }
  } else if k == "apart" {
    both(f, e.a, e.b, false, false)
    op(f, wasm.SUB)
    if e.size.k == "num" and e.size.v > 0 and bit_and(e.size.v, e.size.v - 1) == 0 {
      n = e.size.v
      by = 0
      while n > 1 {
        n = shift_right(n, 1)
        by += 1
      }
      if by > 0 {
        i64c(f, by)
        op(f, wasm.SHR)
      }
    } else {
      expr(f, e.size)
      op(f, wasm.DIV)
    }
  } else if k == "choose" {
    choose(f, e)
  } else if k == "comma" {
    effect(f, e.a)
    expr(f, e.b)
  } else if k == "set" {
    assign(f, e, true)
  } else if k == "change" {
    change(f, e, true)
  } else if k == "step" {
    step(f, e, true)
  } else if k == "call" {
    call(f, e)
  } else if k == "body" {
    body(f, e, true)
  } else if k == "room" {
    expr(f, e.a)
    take_stack(f)
  } else if k == "start_args" {
    expr(f, e.a)
    op(f, wasm.WRAP)
    gen.local_get(f, f.v.rest_at)
    gen.memory_at(f, wasm.STORE, 3, 8)
  } else if k == "copy_args" {
    into = gen.temp(f)
    from = gen.temp(f)
    expr(f, e.a)
    gen.local_set(f, into)
    expr(f, e.b)
    gen.local_set(f, from)
    copy_bytes(f, into, 0, from, 0, 24)
  } else if k == "next_arg" {
    next_argument(f, e)
  } else if k == "never" {
    fail_here(f, e.tok, "execution reached an unreachable program point", "never", nil)
  } else if k == "fn" {
    i64c(f, function_place(f.g, e.v, e.tok))
  } else {
    print("error: no code for " + k)
    exit(1)
  }
}

# The number on the stack as the type t keeps it.
fn fit(f, t) {
  if t.k != "int" or t.size == 8 {
    return nil
  }
  if t.rank == 0 {
    nonzero(f)
    op(f, wasm.EXTEND_U)
  } else if t.signed {
    op(f, [wasm.EXTEND8, wasm.EXTEND16, nil, wasm.EXTEND32][t.size])
  } else {
    i64c(f, [255, 65535, nil, 4294967295][t.size])
    op(f, wasm.AND)
  }
}

# A whole number of which only the bits that its type has count: what is
# above them may be anything. Saves work between + and *.
fn low_bits(f, e) {
  if e.t.k == "int" {
    if e.k == "bin" and e.op in ["+", "-", "*"] {
      both(f, e.a, e.b, e.op != "-", true)
      op(f, WHOLE[e.op])
      return nil
    }
    if e.k == "bin" and e.op == "<<" {
      low_bits(f, e.a)
      shift_count(f, e)
      op(f, wasm.SHL)
      return nil
    }
    if e.k == "neg" {
      i64c(f, 0)
      low_bits(f, e.a)
      op(f, wasm.SUB)
      return nil
    }
    if e.k == "cast" and e.a.t.k in ["int", "ptr"] and e.t.rank != 0 and e.t.size <= e.a.t.size {
      low_bits(f, e.a)
      return nil
    }
  }
  expr(f, e)
}

let WHOLE = {
  "+": wasm.ADD, "-": wasm.SUB, "*": wasm.MUL, "&": wasm.AND, "|": wasm.OR,
  "^": wasm.XOR
}
let WITH_POINT = {
  "+": wasm.F64_ADD, "-": wasm.F64_SUB, "*": wasm.F64_MUL, "/": wasm.F64_DIV
}

# How far to shift: like the processor, only the lowest bits count.
fn shift_count(f, e) {
  if e.b.k == "num" {
    i64c(f, bit_and(e.b.v, 8 * e.t.size - 1))
  } else {
    expr(f, e.b)
    if e.t.size < 8 {
      i64c(f, 31)
      op(f, wasm.AND)
    }
  }
}

fn binary(f, e) {
  o = e.op
  t = e.t
  if t.k == "float" {
    both(f, e.a, e.b, o == "+" or o == "*", false)
    op(f, WITH_POINT[o])
    if t.size == 4 {
      op(f, wasm.SINGLE)
      op(f, wasm.DOUBLE)
    }
  } else if o == "+" or o == "-" or o == "*" or o == "<<" {
    low_bits(f, e)
    fit(f, t)
  } else if o == ">>" {
    expr(f, e.a)
    shift_count(f, e)
    if t.signed {
      op(f, wasm.SHR)
    } else {
      op(f, wasm.SHR_U)
    }
  } else if o == "/" or o == "%" {
    both(f, e.a, e.b, false, false)
    divide(f, o, t, e.b, e.tok)
  } else {
    both(f, e.a, e.b, true, false)
    op(f, WHOLE[o])
  }
}

# a / b or a % b: both are on the stack.
fn divide(f, o, t, b, tok) {
  if b.k != "num" or b.v == 0 {
    x = gen.temp(f)
    gen.local_tee(f, x)
    op(f, wasm.EQZ)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    fail_here(f, tok, "division by zero", "zero", nil)
    gen.close(f)
    gen.local_get(f, x)
  }
  if t.signed {
    if o == "/" {
      op(f, wasm.DIV)
      fit(f, t)
    } else {
      op(f, wasm.REM)
    }
  } else if o == "/" {
    op(f, wasm.DIV_U)
  } else {
    op(f, wasm.REM_U)
  }
}

fn choose(f, e) {
  t = e.t
  cond(f, e.c)
  if t.k == "void" {
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    effect(f, e.a)
    op(f, wasm.ELSE)
    effect(f, e.b)
    gen.close(f)
  } else if t.k == "float" {
    x = temp_for(f, t)
    gen.open(f, "if", wasm.IF, wasm.NOTHING)
    expr(f, e.a)
    gen.local_set(f, x)
    op(f, wasm.ELSE)
    expr(f, e.b)
    gen.local_set(f, x)
    gen.close(f)
    gen.local_get(f, x)
  } else {
    gen.open(f, "if", wasm.IF, wasm.I64)
    expr(f, e.a)
    op(f, wasm.ELSE)
    expr(f, e.b)
    gen.close(f)
  }
}

fn body(f, e, wanted) {
  b = {k: "block", stmts: e.stmts, tok: e.tok}
  look(f, b)
  statement(f, b)
  if e.a != nil {
    if wanted {
      expr(f, e.a)
    } else {
      effect(f, e.a)
    }
  }
}

# ---------------------------------------------------------------- conversions

# Whether a value of type a is kept the same way in type b.
fn is_same_value(a, b) {
  if a.k == "float" or b.k == "float" {
    return a.k == b.k and a.size <= b.size
  }
  if b.k == "ptr" or a.k == "ptr" {
    return b.size == 8
  }
  if a.k != "int" or b.k != "int" {
    return false
  }
  if b.size == 8 {
    return true
  }
  if b.rank == 0 {
    return a.rank == 0
  }
  if a.rank == 0 {
    return true
  }
  if a.signed == b.signed {
    return a.size <= b.size
  }
  return b.signed and a.size < b.size
}

fn cast(f, e) {
  a = e.a
  t = e.t
  if t.k == "void" {
    effect(f, a)
  } else if t.k == "struct" or a.t.k == "struct" or is_same_value(a.t, t) {
    expr(f, a)
  } else {
    if t.k == "int" and a.t.k == "int" and t.rank != 0 and t.size <= a.t.size {
      low_bits(f, a)
    } else {
      expr(f, a)
    }
    convert(f, a.t, t)
  }
}

# The value on the stack, of type a, as the type b.
fn convert(f, a, b) {
  if a.k == "float" {
    if b.k == "float" {
      if b.size == 4 and a.size != 4 {
        op(f, wasm.SINGLE)
        op(f, wasm.DOUBLE)
      }
    } else if b.k == "int" and b.rank == 0 {
      gen.float_of(f, 0)
      op(f, wasm.F64_NE)
      op(f, wasm.EXTEND_U)
    } else if b.k == "int" and b.size == 8 and not b.signed {
      op(f, wasm.F64_BITS)
      call_start(f, "to_unsigned")
    } else {
      if f.c.native {
        op(f, wasm.TRUNCATE)
      } else {
        # Without an error when it is too large.
        op(f, wasm.MORE)
        op(f, 6)
      }
      fit(f, b)
    }
  } else if b.k == "float" {
    if a.size == 8 and (b.size == 4 or a.k == "ptr" or not a.signed) {
      i64c(f, values.one_if(a.k == "int" and a.signed))
      i64c(f, values.one_if(b.size == 4))
      call_start(f, "to_point")
      op(f, wasm.BITS_F64)
    } else {
      op(f, wasm.CONVERT)
      if b.size == 4 {
        op(f, wasm.SINGLE)
        op(f, wasm.DOUBLE)
      }
    }
  } else if not is_same_value(a, b) {
    fit(f, b)
  }
}

# ---------------------------------------------------------------- giving values

# The value of e for storing it as t: only its lowest bits count.
fn stored(f, e, t) {
  if t.k == "int" and t.rank != 0 {
    low_bits(f, e)
  } else {
    expr(f, e)
  }
}

fn assign(f, e, wanted) {
  a = e.a
  b = e.b
  t = a.t
  if t.k == "struct" {
    size = types.size_of(t)
    from = gen.temp(f)
    into = gen.temp(f)
    expr(f, b)
    gen.local_set(f, from)
    add_number(f, place(f, a, "store"))
    gen.local_set(f, into)
    copy_bytes(f, into, 0, from, 0, size)
    if wanted {
      gen.local_get(f, into)
    }
    return nil
  }
  if a.k == "local" and a.v.kind == "local" {
    expr(f, b)
    if wanted {
      gen.local_tee(f, a.v.at)
    } else {
      gen.local_set(f, a.v.at)
    }
    return nil
  }
  if a.k == "member" and a.m.bits != nil {
    x = gen.temp(f)
    into = gen.temp(f)
    at = place(f, a, "store")
    gen.local_set(f, into)
    expr(f, b)
    gen.local_set(f, x)
    store_bits(f, a.m, into, at, x)
    if wanted {
      gen.local_get(f, into)
      op(f, wasm.WRAP)
      load_bits(f, a.m, at)
    }
    return nil
  }
  if wanted or b.k == "set" or b.k == "change" or b.k == "step" {
    # What is on the right first, as gcc does it there.
    x = temp_for(f, t)
    if b.k == "set" or b.k == "change" or b.k == "step" or not has_effects(a) {
      expr(f, b)
      gen.local_set(f, x)
      at = place(f, a, "store")
      op(f, wasm.WRAP)
      gen.local_get(f, x)
    } else {
      at = place(f, a, "store")
      op(f, wasm.WRAP)
      expr(f, b)
      gen.local_tee(f, x)
    }
    store(f, t, at)
    if wanted {
      gen.local_get(f, x)
    }
    return nil
  }
  at = place(f, a, "store")
  op(f, wasm.WRAP)
  stored(f, b, t)
  store(f, t, at)
}

# What a op b is, as the type t: `from` leaves the value of a, which has the
# type t; and x is the variable with b, or nil when b can be worked out now.
fn changed_value(f, e, x) {
  t = e.t
  calc = e.calc
  if e.size != nil {
    # A pointer that moves.
    operand(f, e.b, x)
    scaled(f, e.size)
    if e.op == "-" {
      op(f, wasm.SUB)
    } else {
      op(f, wasm.ADD)
    }
    return nil
  }
  if not is_same_value(t, calc) {
    convert(f, t, calc)
  }
  o = e.op
  if o == "<<" or o == ">>" {
    if x == nil {
      shift_count(f, {b: e.b, t: calc})
    } else {
      gen.local_get(f, x)
      if calc.size < 8 {
        i64c(f, 31)
        op(f, wasm.AND)
      }
    }
    if o == "<<" {
      op(f, wasm.SHL)
      fit(f, calc)
    } else if calc.signed {
      op(f, wasm.SHR)
    } else {
      op(f, wasm.SHR_U)
    }
  } else {
    operand(f, e.b, x)
    if calc.k == "float" {
      op(f, WITH_POINT[o])
      if calc.size == 4 {
        op(f, wasm.SINGLE)
        op(f, wasm.DOUBLE)
      }
    } else if o == "/" or o == "%" {
      divide(f, o, calc, e.b, e.tok)
    } else {
      op(f, WHOLE[o])
      if not (t.k == "int" and calc.k == "int" and t.rank != 0 and t.size <= calc.size) {
        fit(f, calc)
      } else if t.size == calc.size and t.signed == calc.signed {
        fit(f, t)
        return nil
      } else {
        fit(f, t)
        return nil
      }
    }
  }
  if not is_same_value(calc, t) {
    convert(f, calc, t)
  }
}

fn operand(f, b, x) {
  if x == nil {
    expr(f, b)
  } else {
    gen.local_get(f, x)
  }
}

fn change(f, e, wanted) {
  a = e.a
  b = e.b
  t = e.t
  x = nil
  if has_effects(b) {
    expr(f, b)
    x = temp_for(f, b.t)
    gen.local_set(f, x)
  }
  if a.k == "local" and a.v.kind == "local" {
    gen.local_get(f, a.v.at)
    changed_value(f, e, x)
    if wanted {
      gen.local_tee(f, a.v.at)
    } else {
      gen.local_set(f, a.v.at)
    }
    return nil
  }
  into = gen.temp(f)
  at = place(f, a, "store")
  gen.local_set(f, into)
  if a.k == "member" and a.m.bits != nil {
    gen.local_get(f, into)
    op(f, wasm.WRAP)
    load_bits(f, a.m, at)
    changed_value(f, e, x)
    y = gen.temp(f)
    gen.local_set(f, y)
    store_bits(f, a.m, into, at, y)
    if wanted {
      gen.local_get(f, into)
      op(f, wasm.WRAP)
      load_bits(f, a.m, at)
    }
    return nil
  }
  gen.local_get(f, into)
  op(f, wasm.WRAP)
  gen.local_get(f, into)
  op(f, wasm.WRAP)
  load(f, t, at)
  changed_value(f, e, x)
  if wanted {
    y = temp_for(f, t)
    gen.local_tee(f, y)
    store(f, t, at)
    gen.local_get(f, y)
  } else {
    store(f, t, at)
  }
}

# The value on the stack and `by`.
fn stepped_value(f, e) {
  t = e.t
  if t.k == "float" {
    one = floats_one(e.by.v)
    gen.float_of(f, one)
    op(f, wasm.F64_ADD)
    if t.size == 4 {
      op(f, wasm.SINGLE)
      op(f, wasm.DOUBLE)
    }
  } else {
    expr(f, e.by)
    op(f, wasm.ADD)
    fit(f, t)
  }
}

fn floats_one(n) {
  # The bits of 1 and -1.
  if n > 0 {
    return 4607182418800017408
  }
  return 4607182418800017408 - SIGN
}

fn step(f, e, wanted) {
  a = e.a
  t = e.t
  old = nil
  if a.k == "local" and a.v.kind == "local" {
    if wanted and e.after {
      old = temp_for(f, t)
      gen.local_get(f, a.v.at)
      gen.local_set(f, old)
    }
    gen.local_get(f, a.v.at)
    stepped_value(f, e)
    gen.local_set(f, a.v.at)
    if wanted {
      if e.after {
        gen.local_get(f, old)
      } else {
        gen.local_get(f, a.v.at)
      }
    }
    return nil
  }
  into = gen.temp(f)
  x = temp_for(f, t)
  at = place(f, a, "store")
  gen.local_set(f, into)
  gen.local_get(f, into)
  op(f, wasm.WRAP)
  if a.k == "member" and a.m.bits != nil {
    load_bits(f, a.m, at)
    if wanted and e.after {
      old = temp_for(f, t)
      gen.local_tee(f, old)
    }
    stepped_value(f, e)
    gen.local_set(f, x)
    store_bits(f, a.m, into, at, x)
    if wanted and not e.after {
      gen.local_get(f, into)
      op(f, wasm.WRAP)
      load_bits(f, a.m, at)
    }
  } else {
    gen.local_get(f, into)
    op(f, wasm.WRAP)
    load(f, t, at)
    if wanted and e.after {
      old = temp_for(f, t)
      gen.local_tee(f, old)
    }
    stepped_value(f, e)
    if wanted and not e.after {
      gen.local_tee(f, x)
      old = x
    }
    store(f, t, at)
  }
  if old != nil {
    gen.local_get(f, old)
  }
}

# ---------------------------------------------------------------- calls

# Leaves what the function returns, or nothing for void.
fn call(f, e) {
  g = f.g
  v = e.v
  t = e.t
  if v != nil and v.external and v.fr != nil and has(library.HERE, v.name) and len(e.args) == 1 {
    # A program that looks at errno gets it from the function itself.
    what = library.HERE[v.name]
    if what != "root" or not has(g.p.named, "__errno_location") {
      here(f, e, what)
      return nil
    }
  }
  if v != nil and v.fr == nil {
    missing(g, v, e.tok)
    if t.k == "float" {
      gen.float_of(f, 0)
    } else if t.k != "void" {
      i64c(f, 0)
    }
    return nil
  }
  # The type of the function: whether it has a ... at the end.
  rest = false
  if v != nil {
    rest = v.t.rest
  } else {
    rest = e.f.t.of.rest
  }
  fixed = len(e.args)
  if rest {
    fixed = e.fixed
  }
  result = nil
  n = 0
  if t.k == "struct" {
    result = room(f, types.size_of(t))
    gen.local_get(f, f.base_at)
    add_number(f, result)
    n += 1
  }
  # From right to left when that makes a difference, as gcc does it.
  busy = 0
  for a in e.args {
    if has_effects(a) {
      busy += 1
    }
  }
  kept = []
  for a in e.args {
    push(kept, nil)
  }
  if busy > 1 or busy == 1 and len(e.args) > 1 {
    i = len(e.args)
    while i >= 1 {
      a = e.args[i]
      late = a.k in ["num", "fnum"] or is_variable(a) and simple_or_float(f, a)
      if not late {
        argument(f, a)
        x = gen.temp(f)
        gen.local_set(f, x)
        kept[i] = x
      }
      i -= 1
    }
  }
  slots = 0
  if rest {
    sizes = []
    for i in fixed + 1..len(e.args) {
      size = 8
      if e.args[i].t.k == "struct" {
        size = types.round_up(types.size_of(e.args[i].t), 8)
      }
      push(sizes, slots)
      slots += size
    }
    at = 0
    if slots > 0 {
      at = room(f, slots)
    }
    for i in fixed + 1..len(e.args) {
      a = e.args[i]
      place_at = at + sizes[i - fixed]
      if a.t.k == "struct" {
        from = kept[i]
        if from == nil {
          expr(f, a)
          from = gen.temp(f)
          gen.local_set(f, from)
        }
        copy_bytes(f, f.base_at, place_at, from, 0, types.size_of(a.t))
      } else {
        gen.local_get(f, f.base_at)
        op(f, wasm.WRAP)
        if kept[i] != nil {
          gen.local_get(f, kept[i])
          gen.memory_at(f, wasm.STORE, 3, place_at)
        } else {
          expr(f, a)
          if a.t.k == "float" {
            gen.memory_at(f, wasm.STORE_FLOAT, 3, place_at)
          } else {
            gen.memory_at(f, wasm.STORE, 3, place_at)
          }
        }
      }
    }
  }
  # How many the function takes, when that is known.
  most = fixed
  if v != nil and v.t.params == nil and v.fr != nil {
    most = v.fr.nparams - n
  }
  for i in 1..fixed {
    if i <= most {
      if kept[i] != nil {
        gen.local_get(f, kept[i])
      } else {
        argument(f, e.args[i])
      }
      n += 1
    }
  }
  for i in fixed + 1..most {
    i64c(f, 0)
    n += 1
  }
  if rest {
    if slots > 0 {
      gen.local_get(f, f.base_at)
      add_number(f, at)
    } else {
      i64c(f, 0)
    }
    n += 1
  }
  if v != nil {
    gen.call(f, v.fr)
  } else {
    expr(f, e.f)
    op(f, wasm.WRAP)
    gen.op_u(f, wasm.CALL_TABLE, gen.type_of(f.c, "l", n))
    op(f, 0)
    f.fr.calls_values = true
  }
  if t.k == "void" {
    op(f, wasm.DROP)
  } else if t.k == "float" {
    op(f, wasm.BITS_F64)
  }
}

fn simple_or_float(f, a) {
  if simple(f, a) != nil {
    return true
  }
  return a.k == "local" and a.v.kind == "local"
}

# One argument: a number of 64 bits. A struct is copied, so that the
# function has its own.
fn argument(f, a) {
  expr(f, a)
  if a.t.k == "float" {
    op(f, wasm.F64_BITS)
  } else if a.t.k == "struct" and a.k != "call" {
    size = types.size_of(a.t)
    from = gen.temp(f)
    gen.local_set(f, from)
    at = room(f, size)
    copy_bytes(f, f.base_at, at, from, 0, size)
    gen.local_get(f, f.base_at)
    add_number(f, at)
  }
}

# Functions of the library that are one or two instructions.
fn here(f, e, what) {
  expr(f, e.args[1])
  if what == "root" {
    op(f, wasm.F64_SQRT)
    if e.t.size == 4 {
      op(f, wasm.SINGLE)
      op(f, wasm.DOUBLE)
    }
  } else {
    op(f, wasm.F64_BITS)
    i64c(f, SIGN - 1)
    op(f, wasm.AND)
    op(f, wasm.BITS_F64)
  }
}

# va_arg: the address of the next one is at +8 of the list.
fn next_argument(f, e) {
  t = e.t
  list = gen.temp(f)
  at = gen.temp(f)
  expr(f, e.a)
  gen.local_set(f, list)
  gen.local_get(f, list)
  op(f, wasm.WRAP)
  gen.memory_at(f, wasm.LOAD, 3, 8)
  gen.local_set(f, at)
  size = 8
  if t.k == "struct" {
    size = types.round_up(types.size_of(t), 8)
  }
  gen.local_get(f, list)
  op(f, wasm.WRAP)
  gen.local_get(f, at)
  i64c(f, size)
  op(f, wasm.ADD)
  gen.memory_at(f, wasm.STORE, 3, 8)
  gen.local_get(f, at)
  if t.k == "struct" or t.k == "void" {
    return nil
  }
  op(f, wasm.WRAP)
  if t.k == "float" {
    gen.memory_at(f, wasm.LOAD_FLOAT, 3, 0)
  } else {
    load(f, t, 0)
  }
}
