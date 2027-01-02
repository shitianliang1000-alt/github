# The code generator: turns syntax trees into a WebAssembly module.
#
# Every value is one 64-bit number. A whole number n is 2n + 1; nil is 0,
# false 2 and true 4; anything else is the address of an object in
# memory, a multiple of 8. runtime/core.os says what objects look like.
# A variable that has no value yet holds MISSING, which no program can see.
#
# A file of the runtime whose first line is "# raw" is compiled in raw mode.
# There every value is a plain 64-bit number, + - * / and the comparisons are
# the machine's own, and a few more functions read and write memory. A value
# there can also be a number with a point, and with "# raw vectors" as the
# first line a few of those side by side (see raw_type).

import "classes"
import "floats"
import "frames"
import "names"
import "native"
import "page"
import "parser"
import "permissions"
import "tables"
import "trace"
import "wasm"
import "../language/unseen"

let NIL = 0
let FALSE = 2
let TRUE = 4
let MISSING = 6
let DATA_BASE = 16
let T_TEXT = 1
let T_LIST = 2
let T_FUNC = 4
let T_BIG = 6
let T_CELL = 7
let T_FRACTION = 8
let T_MATRIX = 10
let T_AMOUNT = 11
let T_DATE = 14
# What the runtime notes about a function value, apart from ordinary ones.
let A_BUILT_IN = 1
let A_METHOD = 2
let A_CLASS = 4
# Where the values of an object's fields start, and in a class the table of
# what the numbers of members mean.
let FIELDS = 16
let CLASS_MEMBERS = 40
# The whole numbers kept as 2n + 1; larger ones are big numbers in memory.
let MAX_SMALL = 4611686018427387903
let MIN_SMALL = -MAX_SMALL - 1
# A function value gets its arguments one by one when it has up to
# MOST_DIRECT parameters (core.call_list knows this too), or else as a list.
let MOST_DIRECT = 8
# Raw mode: a function that works out one expression of up to so many parts
# is put where it is called, and functions inside such functions up to so
# many deep.
let MOST_SHORT = 14
let MOST_INSIDE = 6
let AS_LIST = 255
# Where a new list has its items, and a new map its entries (core.os).
let LIST_ITEMS = 24
let MAP_ENTRIES = 40
# A place in a text is this times where it starts, and how long it is (see
# `at` in reader.os).
let LENGTHS = 65536
# What stands for a text in files of the runtime (see `spoken`).
let SPOKEN = ["said", "own_word", "named", "word"]
# The parts of the runtime that only some programs need: the files of each,
# those first that others import. tables.BUILTINS says which functions are in
# which part.
let PARTS = {
  tests: ["tests"],
  matrix: ["matrix", "vectors", "matrices"],
  amounts: ["units", "calendar", "amounts"],
  encodings: ["encodings"],
  command: ["encodings", "slots", "command"],
  world: ["calendar", "encodings", "world"],
  keeping: ["slots", "keeping"],
  heap: ["heap"],
  trace: ["trace"],
  clock: ["calendar", "encodings", "world", "clock"],
  dates: ["units", "amounts", "calendar", "encodings", "world", "clock", "dates"],
  json: ["json"],
  tidy: ["marks", "tidy"],
  fields: ["page", "fields"],
  grid: ["page", "fields", "widths", "grid"],
  windows: ["json", "page", "fields", "tones", "designs", "looks", "widths", "grid", "windows"],
  csv: ["encodings", "csv"]
}
# They are loaded after the program's own files, like this one, which asks the
# host for more.
let HOST_FILE = "host"
# Where the heap starts in the interactive mode: at the same place in all
# programs, far enough after their data.
let SESSION_HEAP = 33554432

fn fail(message, file, line) {
  print("error: " + message)
  print("  --> " + file + ":" + line)
  exit(1)
}

# The same about something in a file of the program: `kind` is the kind of
# mistake, or nil, and the values stand for the \{} of the message.
fn refuse(c, m, line, kind, message, values) {
  if c.front != nil and not m.runtime {
    tell = c.front.refuse
    tell(m.path, line, kind, message, values)
    exit(1)
  }
  parts = split(message, "\{}")
  message = parts[1]
  for i, v in values {
    message += v + parts[i + 1]
  }
  if kind != nil {
    print("error[" + kind + "]: " + message)
    print("  --> " + m.path + ":" + line)
    exit(1)
  }
  fail(message, m.path, line)
}

# ---------------------------------------------------------------- the whole program

# Compiles a program: {bytes, needs, texts}. The bytes are a WebAssembly
# module, or with `as_native` an executable file; the needs are what the
# program asks for (permissions.os); and the texts are those that are written
# out in a program that shows pictures: some of them are names of files.
#   trusted  whether the program can be the osumium command itself, and use the
#            functions that are only for that
#   front    what reads its files, looks for mistakes in them, and knows how
#            messages are written (reader.os). nil for programs in the
#            simple English that parser.os reads.
fn compile(main_path, runtime_dir, as_native, trusted, front) {
  c = new_program(runtime_dir, as_native)
  c.traced = true
  c.trusted = trusted
  c.front = front
  if front != nil {
    c.testing = front.tests
    c.session = front.session
    # It goes on after a test that fails, or with the next input.
    c.catches = c.testing or c.session != nil
  }
  c.prelude = load(c, join_path(runtime_dir, "prelude.os"), "prelude")
  c.runtime = false
  for s in c.prelude.stmts {
    # No program runs the prelude's own statements.
    if not (s.k in ["fn", "import"]) {
      fail("the prelude has only functions", c.prelude.path, s.line)
    }
  }

  main = load(c, main_path, nil)
  c.needs = permissions.declared(main.stmts, main.path, trusted)
  asked_for = c.needs
  if c.session != nil {
    # The others have been allowed before.
    now = filter(main.stmts, s => s.part == c.session.part)
    asked_for = permissions.declared(now, main.path, trusted)
  }
  if front == nil {
    used = filter(names.builtins_used(main), e => has_built_in(c, e.name))
    permissions.check(used, c.needs, main.path)
  }
  load_parts(c, runtime_dir)
  if c.windows and c.native {
    # The page for its windows is in the program itself (server.os).
    c.page = source_data(c, page.for_server(main_path, runtime_dir))
    c.open_page = source_data(c, page.part(runtime_dir, "page/open.sh"))
  }
  c.has_classes = any(c.order, m => any(m.stmts, s => s.k == "class"))
  tell_files(c)
  names.settle(c)
  if c.session != nil {
    names.keep_all(c, main)
  }
  classes.settle(c, refuse)
  for m in c.order {
    m.init = add_function(c, m.id + ".(init)", 0, m, nil)
    if not m.raw {
      give_places(c, m)
    }
  }
  start = add_function(c, "(start)", 0, c.prelude, nil)
  place_of(c, start)
  compile_start(c, start, main)
  bytes = finish(c, start)
  texts = []
  if c.windows and is_made(c, "windows.b_image_about") {
    texts = keys(c.texts)
  }
  return {bytes: bytes, needs: asked_for, texts: texts}
}

# Reads a program and the files that it imports, and looks for all mistakes
# that can be found without making code.
fn look_over(main_path, front) {
  c = empty_program(false)
  c.front = front
  c.runtime = false
  load(c, main_path, nil)
  names.settle(c)
  classes.settle(c, refuse)
}

# What the generator knows about a program, with the parts of the runtime
# that every program needs. The compiler for each language starts with this,
# adds the program's functions, and calls `finish`.
fn new_program(runtime_dir, as_native) {
  c = empty_program(as_native)
  load(c, join_path(runtime_dir, "core.os"), "core")
  if as_native {
    load(c, join_path(runtime_dir, "linux.os"), "linux")
  }
  return c
}

fn empty_program(as_native) {
  c = {
    native: as_native,
    modules: {}, order: [], files: [], runtime: true, prelude: nil,
    # What files are called that are only imported by others, by their paths.
    ids: {},
    # Whether the program uses matrices and numbers with units, and whether it
    # throws anything, and catches errors.
    matrices: false, amounts: false, dates: false, throws: false, catches: false,
    testing: false,
    # Whether memory that it does not need any more is taken back while it runs
    # (../runtime/heap.os): not for programs in C, which do that themselves.
    # `saver` is the function that finds what is in a module's variables.
    collects: true, saver: nil,
    # Whether it has windows, and where the page for them is, and what opens
    # it.
    windows: false, threads: false, hidden: {}, page: 0, open_page: 0,
    # The files of the runtime that have statements to run at the start:
    # tables of names, for example.
    starts: [],
    # The classes of the program, and by name what is a member of one
    # (classes.os).
    classes: [], members: {}, has_classes: false,
    # What the program may use (permissions.os), whether it may be the osumium
    # command, and what reads its files (see `compile`).
    needs: [], trusted: false, front: nil,
    # For the interactive mode (see `what_is_kept`), and the functions of the
    # program by what they are called there.
    session: nil, keyed: {},
    # Whether its errors tell about the calls that led to them (trace.os).
    traced: false, line_of: line_number,
    vars: [], count: 0, lambdas: 0,
    # The functions that something uses, those of them that have no code
    # yet, and the runtime's functions by name.
    funcs: [], waiting: [], named: {}, n_imports: len(tables.HOST),
    # What the module asks its host for, as in tables.HOST.
    host: tables.HOST,
    globals: [], global_index: {}, types: {}, type_list: [],
    data: [], texts: {}, table: [], builtins: {},
    # The numbers with a point in the data, exact ones for programs and
    # those of raw mode.
    fractions: {}, floats: {},
    # The numbers with a unit that are written in the program, and a list with
    # two things for each: where it is, and the text that names its unit.
    written: {}, units: [],
    # Where the data starts in memory. `fixed` is more of it, somewhere
    # else, that nothing may change: {at, bytes}, or nil. (Both `at` and
    # data_base start a page then.)
    data_base: DATA_BASE, fixed: nil,
    # The runtime's functions for when calls are nested too deeply, and for
    # when an executable does something invalid.
    too_deep: "core.rt_too_deep", on_fault: "linux.fault"
  }
  if as_native {
    c.n_imports = 0
  } else {
    for h in tables.HOST {
      type_of(c, "i", h[2])
    }
  }
  return c
}

# For a program in another language, which asks the host for more. Before
# anything has a place in the module.
fn more_host(c) {
  if not c.native {
    more = tables.MORE_HOST
    if c.threads {
      more = more + tables.THREADS_HOST
    }
    c.host = tables.HOST + more
    c.n_imports = len(c.host)
    for h in more {
      type_of(c, "i", h[2])
    }
  }
}

# What the files of the runtime ask about the program.
fn tell_files(c) {
  for m in c.order {
    if m.raw {
      for copy in [m] + m.wider {
        copy.consts.NATIVE = one_if(c.native)
        copy.consts.MATRICES = one_if(c.matrices)
        copy.consts.AMOUNTS = one_if(c.amounts)
        copy.consts.DATES = one_if(c.dates)
        copy.consts.CATCHES = one_if(c.catches)
        copy.consts.COLLECTS = one_if(c.collects)
        copy.consts.TESTING = one_if(c.testing)
        copy.consts.SESSION = one_if(c.session != nil)
        copy.consts.TRACES = one_if(c.traced)
        copy.consts.WINDOWS = one_if(c.windows)
        copy.consts.WINDOW_PAGE = c.page
        copy.consts.WINDOW_OPENER = c.open_page
        copy.consts.CLASSES = one_if(c.has_classes)
        copy.consts.ZERO_IS_ONE = one_if(c.front != nil and c.front.zero_is_one)
      }
    }
  }
}

# In files of the runtime, said("…") is a message in the language of the
# person who runs the program, and own_word("days") is one in the language that
# the program is written in, for what values show: a program prints the same
# whoever runs it. named("len") is the name of a built-in function and
# word("in") a keyword, both as the program writes them. The program has just
# the text: c.front has a function for each of the four that gives it,
# and says whether zero things are "one" in the reader's language, as in
# French. Without c.front everything is in English.
fn spoken(f, e) {
  if len(e.args) != 1 or e.args[1].k != "text" {
    fail(e.f.name + " takes a text", f.m.path, e.line)
  }
  text = e.args[1].v
  if f.c.front != nil {
    in_words = f.c.front[e.f.name]
    text = in_words(text)
  }
  return text_addr(f.c, text)
}

fn is_spoken(f, e) {
  return f.m.runtime and e.f.k == "name" and e.f.name in SPOKEN
}

# Makes the code of everything that the function `start` needs, and returns
# the program's bytes.
fn finish(c, start) {
  place_of(c, runtime_function(c, c.too_deep))
  if c.native {
    for name in ["linux.start", "linux.finish", c.on_fault] {
      place_of(c, runtime_function(c, name))
    }
  } else {
    place_of(c, runtime_function(c, "core.rt_by_line"))
    for name in window_exports(c) {
      place_of(c, runtime_function(c, name))
    }
  }
  make_waiting(c)
  rests = not c.native and c.collects and c.named["heap.rt_rest"].index != nil
  if rests {
    for name in ["heap.more_frames", "heap.rt_room", "heap.rt_rest_there"] {
      place_of(c, runtime_function(c, name))
    }
    make_waiting(c)
  }
  if c.session != nil {
    c.globals[global(c, "keeping.MEANT") + 1].init = static_list(c,
      map(c.session.outside, called => meaning_of(c, called)))
    make_waiting(c)
  }
  # Where the heap starts, and the files for messages.
  files = []
  for path in c.files {
    if c.session != nil and path == c.session.path {
      push(files, text_addr(c, c.session.shown))
    } else {
      push(files, text_addr(c, path))
    }
    m = get(c.modules, path)
    if m == nil or m.text == nil {
      push(files, 0)
      push(files, 0)
    } else {
      push(files, source_data(c, m.text))
      push(files, places_data(c, m.places))
    }
  }
  files_addr = static_list(c, files)
  add_files(c)
  needs_addr = needs_list(c)
  c.globals[global(c, "core.WRITTEN") + 1].init = static_list(c, c.units)
  data_end = c.data_base + len(c.data)
  c.globals[global(c, "core.DATA_END") + 1].init = data_end
  heap = data_end
  if not c.native and c.collects {
    # The first piece of memory for frames is before the heap.
    first = data_end - 1 + frames.PIECE - (data_end - 1) mod frames.PIECE
    c.globals[global(c, "heap.FIRST_FRAMES") + 1].init = first
    c.globals[global(c, "heap.FRAMES") + 1].init = first + 16
    heap = first + frames.PIECE
  }
  if c.session != nil {
    heap = SESSION_HEAP
  }
  c.globals[global(c, "core.HEAP_START") + 1].init = heap
  c.globals[global(c, "core.FILES") + 1].init = files_addr
  c.globals[global(c, "core.NEEDS") + 1].init = needs_addr
  if c.native {
    return native.program(c, start)
  }
  if rests {
    frames.add_frames(c)
  }
  if c.saver != nil {
    save_variables(c)
  }
  return assemble(c, start)
}

# The function that stores what is in the variables of the module, one after
# the other, from an address on, and returns where they end. It is written when
# all of them are there.
fn saver(c, m) {
  if c.saver == nil {
    c.saver = add_function(c, "(variables)", 1, m, nil)
    c.saver.made = true
  }
  return c.saver
}

fn save_variables(c) {
  c.globals[global(c, "heap.VARIABLES") + 1].init = 8 * len(c.globals)
  f = new_fn(c, c.saver, nil)
  for g in c.globals {
    local_get(f, 0)
    op(f, wasm.WRAP)
    global_get(f, g.index)
    memory_at(f, wasm.STORE, 3, 8 * g.index)
  }
  local_get(f, 0)
  i64c(f, 8 * len(c.globals))
  op(f, wasm.ADD)
}

# What the host calls in a program with windows (see runtime/page.os), or with
# threads.
fn window_exports(c) {
  if c.threads {
    return ["py.m_threads.rt_thread"]
  }
  if c.windows {
    return ["page.rt_room", "page.rt_answer", "page.rt_windows"]
  }
  return []
}

# The text of a file, for show_place in ../runtime/core.os: how many bytes
# it has in UTF-8, and those.
fn source_data(c, text) {
  source = wasm.utf8(text)
  addr = data_alloc(c, len(source) + 8)
  data_put(c, addr, len(source), 8)
  before = addr + 8 - c.data_base
  for i, b in source {
    c.data[before + i] = b
  }
  return addr
}

# The places of a file that its code notes (see place_number): for each, the
# characters before it and how many it has.
fn places_data(c, places) {
  addr = data_alloc(c, 8 * len(places) + 8)
  for key, k in places {
    place = num(key)
    data_put(c, addr + 8 * k, floor(place / LENGTHS), 4)
    data_put(c, addr + 8 * k + 4, place mod LENGTHS, 4)
  }
  return addr
}

# A program that says nothing about files can use all of them.
fn add_files(c) {
  if permissions.about_files(c.needs) {
    return nil
  }
  for use in [permissions.READ, permissions.WRITE] {
    if any(keys(permissions.OPENING), name => permissions.OPENING[name] == use and is_made(c, name)) {
      push(c.needs, {use: use, folder: "/"})
    }
  }
}

# Whether the program has this function of the runtime.
fn is_made(c, name) {
  return has(c.named, name) and c.named[name].index != nil
}

# What the program may use, for the runtime: the number of each use, the
# folder, and how messages show it.
fn needs_list(c) {
  items = []
  for need in c.needs {
    folder = permissions.folder_of(need)
    push(items, 2 * need.use + 1)
    push(items, text_addr(c, folder))
    push(items, text_addr(c, unseen.visible(folder)))
  }
  return static_list(c, items)
}

fn make_waiting(c) {
  while len(c.waiting) > 0 {
    make_code(c, pop(c.waiting))
  }
}

# The code of a function that something uses.
fn make_code(c, fr) {
  m = fr.module
  if fr.made {
    return nil
  }
  if m.maker != nil {
    # A program in another language.
    make = m.maker
    make(c, fr)
  } else if fr.def == nil {
    compile_file(c, m)
  } else if m.raw {
    compile_raw(c, fr)
  } else {
    # The file's own statements first: what they give a value to before they
    # call a function, the function can use without looking.
    compile_file(c, m)
    compile_function(c, fr)
  }
  fr.made = true
}

fn one_if(yes) {
  if yes {
    return 1
  }
  return 0
}

# Loads the parts of the runtime that the program uses.
fn load_parts(c, dir) {
  used = parts_used(c)
  c.matrices = has(used, "matrix")
  c.dates = has(used, "dates")
  # The days between two dates are an amount.
  c.amounts = c.dates or has(used, "amounts")
  if has(used, "windows") {
    c.windows = true
    # A mistake in a window is shown there.
    c.catches = true
  } else {
    for name, ways in tables.BUILTINS {
      if not has(ways, "value") and starts_with(values(ways)[1], "windows.") {
        c.hidden[name] = true
      }
    }
  }
  if c.windows or has(used, "fields") or has(used, "grid") {
    used.world = true
  }
  if c.traced {
    used.trace = true
  }
  if c.collects {
    used.heap = true
  }
  if c.session != nil {
    if c.windows {
      refuse_windows(c)
    }
    used.world = true
    used.keeping = true
  }
  path_of = id => join_path(dir, id + ".os")
  links = {}
  c.runtime = true
  for part, ids in PARTS {
    if has(used, part) {
      if part == "windows" and c.native {
        ids = ["server"] + ids
      }
      for id in ids {
        m = load(c, path_of(id), id)
        links[id] = path_of(id)
      }
      # The last one starts those that it imports.
      if not m.raw and any(m.stmts, s => not (s.k in ["fn", "import"])) {
        push(c.starts, m.id)
      }
    }
  }
  if c.native {
    links.linux = path_of("linux")
  } else if has(used, "command") or has(used, "world") or has(used, "clock") or has(used, "dates") {
    load(c, path_of(HOST_FILE), HOST_FILE)
    more_host(c)
  }
  c.runtime = false
  # The files in raw mode use these only where they have asked whether the
  # program has them: AMOUNTS == 1.
  for m in c.order {
    if m.raw {
      for id, path in links {
        m.links[id] = path
      }
    }
  }
}

# The parts that have the built-in functions of the program's files, as the
# keys of a map.
fn parts_used(c) {
  used = {}
  for m in c.order {
    if not m.runtime {
      if m.amounts {
        used.amounts = true
      }
      if m.dates {
        used.dates = true
      }
      if has(m.words, "@") {
        used.matrix = true
      }
      for name, counts in m.words {
        word = english(m, name)
        if has_built_in(c, word) {
          ways = tables.BUILTINS[word]
          # value(x) needs less than value(x, "km"). Other uses of the name
          # may be any of them. x.name is name(x) when x has no such field.
          every_way = any(keys(counts), count => not (count in ["field", "alone"] or has(ways, count)))
          for count, place in ways {
            if count != "value" and (every_way or has(counts, count)
                or count == "1" and has(counts, "field") and not (word in tables.NOT_AFTER_A_POINT)) {
              needed = split(place, ".")[1]
              # Things of a program are often called row, table or select.
              # Only a program that has nothing of that name means a window.
              if needed != "windows" or has(counts, "alone") {
                used[needed] = true
              }
            }
          }
          if c.front != nil and word in ["num", "read_csv"] {
            # What they read may have a unit. The compiler itself needs none.
            used.amounts = true
          }
          if c.front != nil and word in ["today", "read_csv"] {
            used.dates = true
          }
        }
      }
    }
  }
  return used
}

# The built-in function that a name in this file stands for when nothing in
# the program has the name: 表示 and 見せる are print.
fn english(m, name) {
  return get(m.called, name, name)
}

# The ways to call a built-in function: for each number of arguments, the
# function of the runtime that does it.
fn ways_of(c, name) {
  if c.matrices and has(tables.WITH_MATRICES, name) {
    return tables.WITH_MATRICES[name]
  }
  if c.windows and has(tables.WITH_WINDOWS, name) {
    return tables.WITH_WINDOWS[name]
  }
  return tables.BUILTINS[name]
}

fn join_path(dir, file) {
  if dir == "" or dir == "." or starts_with(file, "/") {
    return file
  }
  return dir + "/" + file
}

# A path without "folder/../", so that a file has only one.
fn tidy_path(path) {
  if not contains(path, "/../") {
    return path
  }
  parts = []
  for part in split(path, "/") {
    n = len(parts)
    if part == ".." and n > 0 and not (parts[n] in ["", ".", ".."]) {
      pop(parts)
    } else {
      push(parts, part)
    }
  }
  return join(parts, "/")
}

fn folder_of(path) {
  i = len(path)
  while i >= 1 {
    if path[i] == "/" or path[i] == "\\" {
      return path[1..i - 1]
    }
    i -= 1
  }
  return ""
}

# How files with programs end. The last two are from the time when Osumium was
# called Lang, and Kotoba before that.
let ENDINGS = [".os", ".lang", ".ktb"]

fn is_program(name) {
  for ending in ENDINGS {
    if ends_with(name, ending) {
      return true
    }
  }
  return false
}

# Read a file and the files it imports; note its functions and variables.
fn load(c, path, id) {
  if has(c.modules, path) {
    return c.modules[path]
  }
  given = c.front != nil and has(c.front.given, path)
  if not given and not file_exists(path) {
    print("error: cannot find " + path)
    exit(1)
  }
  # The runtime is written in the simple English that parser.os reads.
  front = c.front
  src = ""
  if c.runtime or front == nil {
    front = nil
    src = read_text(path)
  }
  if id == nil {
    id = get(c.ids, path)
  }
  if id == nil {
    id = parser.stem_of(path)
    k = 2
    while module_named(c, id) {
      id = parser.stem_of(path) + k
      k += 1
    }
  }
  push(c.files, path)
  m = {
    path: path, id: id, file: len(c.files) - 1, stmts: nil, init: nil,
    raw: c.runtime and starts_with(src, "# raw"), state: nil, imports: [],
    # What makes the code of its functions, when that is not this file.
    runtime: c.runtime, maker: nil,
    # What names.os finds: the file's variables, the names it gives a value
    # to and those it uses, all names and operators in its expressions, the
    # names in its maps, the names of the files it imports and where they are
    # used, and whether it needs to be a value (a map).
    scope: nil, bound: {}, mentions: [], members: [], words: {}, own_keys: {},
    aliases: {}, module_uses: [], as_map: false, as_value: nil,
    # The same for raw mode, and `floats` for constants with a point. `lanes`
    # is how many numbers a vector has. In an executable a file with vectors
    # is there three times, for processors with short and longer ones: `wider`
    # has the other two.
    fns: {}, vars: {}, consts: {}, links: {}, floats: {}, lanes: 2, wider: [],
    # What the names of built-in functions in it mean (see `english`), and for
    # a program that has its text with it that text, and the places in it that
    # the code notes, each with its number.
    called: {}, text: nil, starts: nil, places: {},
    # Whether numbers with units are written in it.
    amounts: false, dates: false
  }
  c.modules[path] = m
  if m.raw {
    m.stmts = parser.outline(src, path)
  } else if front == nil {
    m.stmts = parser.parse(src, path)
  } else {
    read = front.read
    found = read(path)
    m.stmts = found.stmts
    m.called = found.called
    m.text = found.text
  }
  if m.raw {
    load_raw(c, m)
    if c.native and starts_with(src, "# raw vectors") {
      load_wider(c, m)
    }
  } else {
    names.resolve(c, m)
    report_never_defined(c, m)
  }
  for s in m.imports {
    child = join_path(folder_of(path), s.path)
    if not is_program(child) {
      # The first of these files that is there, or how it should be called.
      named = child
      child = named + ENDINGS[1]
      for ending in ENDINGS {
        if not file_exists(child) and file_exists(named + ending) {
          child = named + ending
        }
      }
    }
    if not file_exists(child) {
      refuse(c, m, s.line, "file", "cannot import '\{}': \{}", [child, "No such file or directory"])
    }
    child = tidy_path(child)
    s.module = child
    m.links[s.alias] = child
    load(c, child, nil)
  }
  push(c.order, m)
  return m
}

fn module_named(c, id) {
  if not c.runtime and (id in [HOST_FILE, "server"] or any(values(PARTS), ids => id in ids)) {
    return true
  }
  for m in values(c.modules) {
    if m.id == id {
      return true
    }
  }
  return false
}

fn report_never_defined(c, m) {
  if c.session != nil {
    # A later input may define it.
    return nil
  }
  found = filter(names.never_defined(m), e => not is_built_in(c, m, e.name))
  for e in found {
    if c.front != nil and not m.runtime {
      refuse(c, m, e.line, "name", "'\{}' is never defined", [e.name])
    }
    print("error[name]: '" + e.name + "' is never defined")
    print("  --> " + m.path + ":" + e.line)
  }
  if len(found) > 0 {
    exit(1)
  }
}

fn is_built_in(c, m, name) {
  return m.runtime and name in SPOKEN or has_built_in(c, english(m, name))
}

# Whether programs have a built-in function or value of this name. Some are
# only for the osumium command: other programs may call their own things so. And
# those for windows are hidden in a program that has none.
fn has_built_in(c, name) {
  return has(tables.BUILTINS, name) and not has(c.hidden, name) and (c.trusted
    or get(permissions.FUNCTIONS, name) != permissions.PROGRAMS)
}

# ---------------------------------------------------------------- a file in raw mode

# The same file again, with 4 and with 8 numbers in a vector.
fn load_wider(c, m) {
  for lanes in [4, 8] {
    w = {
      path: m.path, id: m.id + lanes, file: m.file, stmts: m.stmts, init: nil,
      raw: true, state: nil, imports: [], runtime: true, maker: nil, scope: nil,
      as_map: false, as_value: nil, called: {}, text: nil, starts: nil, places: {},
      fns: {}, vars: {}, consts: {},
      # The files that it imports are the same ones.
      links: m.links, floats: {}, lanes: lanes, wider: []
    }
    load_raw(c, w)
    push(m.wider, w)
  }
}

# The functions, variables and constants of a raw file.
fn load_raw(c, m) {
  m.consts.LANES = m.lanes
  for s in m.stmts {
    if s.k == "fn" {
      if has(m.fns, s.name) {
        fail("the function " + s.name + " is defined twice", m.path, s.line)
      }
      m.fns[s.name] = add_function(c, m.id + "." + s.name, len(s.params), m, s)
    } else if s.k == "import" {
      push(m.imports, s)
    }
  }
  assigned = {}
  declared = {}
  assigned_names(m.stmts, assigned, declared)
  for n in keys(assigned) {
    if has(m.fns, n) {
      fail("'" + n + "' is a function and a variable", m.path, 0)
    }
    if has(declared, n) and declared[n] != nil {
      value = constant(m, declared[n])
      if value != nil {
        m.consts[n] = value
        continue
      }
      if has_point(declared[n]) {
        m.floats[n] = declared[n]
        continue
      }
    }
    m.vars[n] = m.id + "." + n
    add_global(c, m.vars[n], 0)
  }
  # var NAME = <a known number> at the top: the variable starts with it, and
  # no code sets it.
  for s in m.stmts {
    if s.k == "let" and not s.constant and has(m.vars, s.name) {
      value = constant(m, s.value)
      if value != nil {
        c.globals[global(c, m.vars[s.name]) + 1].init = value
        s.k = "pass"
      }
    }
  }
  for s in m.stmts {
    if not (s.k in ["fn", "import", "pass"]
      or (s.k == "let" and (has(m.consts, s.name) or has(m.floats, s.name)))) {
      fail("a raw file has only functions, constants and variables that start with a number", m.path, s.line)
    }
  }
}

# Whether an expression is a number written with a point.
fn has_point(e) {
  return e.k == "num" or (e.k == "neg" and e.a.k == "num")
}

# A raw module's `let NAME = …` whose value is known before the program
# runs: a whole number, or + - * of such numbers.
fn constant(m, e) {
  if e.k == "int" {
    return e.v
  }
  if e.k == "neg" {
    a = constant(m, e.a)
    if a == nil {
      return nil
    }
    return 0 - a
  }
  if e.k == "name" and has(m.consts, e.name) {
    return m.consts[e.name]
  }
  if e.k == "bin" and e.op in ["+", "-", "*"] {
    a = constant(m, e.a)
    b = constant(m, e.b)
    if a == nil or b == nil {
      return nil
    }
    if e.op == "+" {
      return a + b
    }
    if e.op == "-" {
      return a - b
    }
    return a * b
  }
  return nil
}

# The names given a value in these statements. `declared` gets the names
# declared with let or var, with the value they were given.
fn assigned_names(stmts, names, declared) {
  for s in stmts {
    k = s.k
    if k == "let" {
      names[s.name] = true
      if s.constant and not has(declared, s.name) {
        declared[s.name] = s.value
      } else {
        declared[s.name] = nil
      }
    } else if k == "assign" and s.target.k == "name" {
      names[s.target.name] = true
      if has(declared, s.target.name) {
        declared[s.target.name] = nil
      }
    } else if k == "for" {
      # The names a for loop gives values to are its own.
      names[s.a] = true
      declared[s.a] = nil
      if s.b != nil {
        names[s.b] = true
        declared[s.b] = nil
      }
      assigned_names(s.body, names, declared)
    } else if k == "if" {
      assigned_names(s.then, names, declared)
      if s.els != nil {
        assigned_names(s.els, names, declared)
      }
    } else if k == "while" or k == "repeat" {
      assigned_names(s.body, names, declared)
    } else if k == "try" {
      names[s.name] = true
      declared[s.name] = nil
      assigned_names(s.body, names, declared)
      assigned_names(s.handler, names, declared)
    }
  }
}

fn compile_raw(c, fr) {
  f = new_fn(c, fr, nil)
  for i, p in fr.def.params {
    f.locals[p] = held(i - 1, 0)
  }
  new_locals(f, fr)
  body_tail(f, parser.body_of(fr.def))
  i64c(f, NIL)
}

# Places for the variables of a raw function.
fn new_locals(f, fr) {
  assigned = {}
  declared = {}
  assigned_names(parser.body_of(fr.def), assigned, declared)
  for n in keys(assigned) {
    if not has(f.locals, n) and (has(declared, n) or not has(fr.module.vars, n)) {
      # Its first value decides what kind of number it is for.
      f.locals[n] = held(new_local(f), 0)
      f.locals[n].type = ""
    }
  }
}

# What an expression in raw mode leaves:
#   "i"  a whole number of 64 bits
#   "f"  a number with a point, of 64 bits
#   "v"  LANES of those, side by side: a vector
# A function takes and returns whole numbers; one that is put where it is
# called (short_form) can have others.
fn raw_type(f, e) {
  k = e.k
  if k == "num" {
    return "f"
  }
  if k == "held" {
    if e.type == "" {
      return "i"
    }
    return e.type
  }
  if k == "name" {
    if has(f.locals, e.name) {
      return raw_type(f, f.locals[e.name])
    }
    if has(f.m.floats, e.name) {
      return "f"
    }
    return "i"
  }
  if k == "field" and e.a.k == "name" and has(f.m.links, e.a.name) {
    if has(f.c.modules[f.m.links[e.a.name]].floats, e.name) {
      return "f"
    }
    return "i"
  }
  if k == "neg" {
    return raw_type(f, e.a)
  }
  if k == "bin" {
    return common_type(f, e.a, e.b)
  }
  fr = raw_function(f, e)
  if fr != nil {
    if goes_here(f, fr, e.args) {
      return type_there(f, fr, e.args)
    }
  } else if k == "call" and e.f.k == "name" {
    if has(tables.RAW_TYPED, e.f.name) {
      type = tables.RAW_TYPED[e.f.name][2]
      if type == "" {
        # It only stores something. As a value it is 0.
        return "i"
      }
      return type
    }
    if e.f.name == "multiply_add" {
      return type_of_sum(f, e.args)
    }
  }
  return "i"
}

# The kind of number that both become before something is done with them.
fn common_type(f, x, y) {
  a = raw_type(f, x)
  b = raw_type(f, y)
  if a == "v" or b == "v" {
    return "v"
  }
  if a == "f" or b == "f" {
    return "f"
  }
  return "i"
}

# The same for a * b + c.
fn type_of_sum(f, items) {
  return common_type(f, {k: "bin", a: items[1], b: items[2]}, items[3])
}

# The same as raw_type for a call of a function that is put right there.
fn type_there(f, fr, items) {
  locals = {}
  key = ""
  for i, p in fr.def.params {
    if i <= len(items) {
      locals[p] = held(0, 0)
      locals[p].type = raw_type(f, items[i])
      key += locals[p].type
    }
  }
  if has(fr.there, key) {
    return fr.there[key]
  }
  outer = f.locals
  m = f.m
  f.locals = locals
  f.m = fr.module
  f.inside += 1
  if short_form(fr) != nil {
    result = raw_type(f, short_form(fr))
  } else {
    result = type_after(f, parser.body_of(fr.def))
  }
  f.inside -= 1
  f.locals = outer
  f.m = m
  fr.there[key] = result
  return result
}

# What kind of number these statements return, noting the kinds of the
# variables that they give a value.
fn type_after(f, stmts) {
  result = "i"
  for s in stmts {
    if s.k == "let" {
      note_first(f, s.name, s.value)
    } else if s.k == "assign" and s.op == nil {
      note_first(f, s.target.name, s.value)
    } else if s.k == "if" {
      known = known_cond(f, s.cond)
      if known != false {
        result = type_after(f, s.then)
      }
      if known != true and s.els != nil {
        result = type_after(f, s.els)
      }
    } else if s.k == "while" or s.k == "repeat" or s.k == "for" {
      type_after(f, s.body)
    } else if s.k == "return" and s.value != nil {
      result = raw_type(f, s.value)
    } else if s.k == "expr" {
      result = raw_type(f, s.e)
    }
  }
  return result
}

fn note_first(f, name, e) {
  if not has(f.locals, name) {
    x = held(0, 0)
    x.type = raw_type(f, e)
    f.locals[name] = x
  }
}

# Leaves the value of an expression as a number of this type. A known whole
# number can be any.
fn raw_as(f, e, type) {
  found = raw_type(f, e)
  if found == type {
    expr(f, e)
    return nil
  }
  if found == "i" {
    known = e
    if e.k == "name" and has(f.locals, e.name) {
      known = f.locals[e.name]
    }
    value = constant(f.m, known)
    if value != nil {
      float_const(f, value, 1)
      found = "f"
    }
  } else if found == "f" and type == "v" {
    expr(f, e)
  }
  if found == "f" and type == "v" {
    raw_op(f, tables.RAW_TYPED.spread[3])
  } else if found != type or type == "i" {
    fail("raw mode: another kind of number is needed here", f.m.path, e.line)
  }
}

# Whole numbers, for something that takes nothing else.
fn raw_args(f, items) {
  for e in items {
    raw_as(f, e, "i")
  }
}

# One of the instructions of tables.RAW_TYPED and so on.
fn raw_op(f, code) {
  if code < 256 {
    op(f, code)
  } else {
    op_u(f, wasm.VECTOR, code - 256)
  }
}

# The number closest to n / d.
fn float_const(f, n, d) {
  float_of(f, floats.bits_of(n, d))
}

# The number with these bits. In machine code it is in the program's data.
fn float_of(f, b) {
  if f.c.native {
    key = "" + b
    if not has(f.c.floats, key) {
      f.c.floats[key] = data_alloc(f.c, 8)
      data_put(f.c, f.c.floats[key], b, 8)
    }
    i64c(f, f.c.floats[key])
    op(f, wasm.WRAP)
    memory_op(f, wasm.LOAD_FLOAT, 3)
  } else {
    op(f, wasm.F64_CONST)
    wasm.le64(f.code, b)
  }
}

fn get_raw(f, name, line) {
  m = f.m
  if has(f.locals, name) {
    expr(f, f.locals[name])
  } else if has(m.vars, name) {
    global_get(f, global(f.c, m.vars[name]))
  } else if has(m.consts, name) {
    i64c(f, m.consts[name])
  } else if has(m.floats, name) {
    expr(f, m.floats[name])
  } else {
    fail("'" + name + "' is not defined", m.path, line)
  }
}

# Gives a variable the value on the stack, a number of this type.
fn set_raw(f, name, type, line) {
  if has(f.locals, name) {
    x = f.locals[name]
    if x.type == "" {
      x.type = type
      note_type(f, x.place, type)
    }
    if x.type != type {
      fail("'" + name + "' is for another kind of number", f.m.path, line)
    }
    local_set(f, x.place)
  } else if has(f.m.vars, name) and type == "i" {
    global_set(f, global(f.c, f.m.vars[name]))
  } else {
    fail("cannot give '" + name + "' a value here", f.m.path, line)
  }
}

# What kind of number the place of a variable is for.
fn note_type(f, i, type) {
  if type != "i" {
    f.fr.types[str(i)] = type
  }
}

# The value of a variable: a number of the kind that the variable is for, if
# that is known.
fn raw_value(f, name, e, line) {
  type = raw_type(f, e)
  if has(f.locals, name) and f.locals[name].type != "" {
    type = f.locals[name].type
  }
  raw_as(f, e, type)
  set_raw(f, name, type, line)
}

# Whether a function of a raw file is put right where it is called, without
# a call: one that only works out one short expression, and one that is
# given numbers with a point or vectors, which a call cannot take.
fn goes_here(f, fr, items) {
  if not f.raw or f.inside >= MOST_INSIDE or is_wider(f, fr) {
    return false
  }
  return short_form(fr) != nil or any(items, e => raw_type(f, e) != "i")
}

# Whether it works with vectors and this code is for another file, which
# does not know how long they are.
fn is_wider(f, fr) {
  return len(fr.module.wider) > 0 and f.m.path != fr.module.path
}

# A call of a function of a raw file: `as_cond` is whether a condition is
# wanted (see raw_cond).
fn call_raw(f, fr, items, line, as_cond) {
  if len(items) != fr.nparams {
    fail(fr.name + " takes " + fr.nparams + " arguments, but is given " + len(items), f.m.path, line)
  }
  if not goes_here(f, fr, items) {
    if f.raw {
      raw_args(f, items)
    } else {
      push_args(f, items)
    }
    if is_wider(f, fr) {
      call_widest(f, fr)
    } else {
      call(f, fr)
    }
    if as_cond {
      nonzero(f)
    }
    return nil
  }
  locals = {}
  for i, p in fr.def.params {
    locals[p] = raw_keep(f, items[i])
  }
  outer = f.locals
  m = f.m
  f.locals = locals
  f.m = fr.module
  f.inside += 1
  short = short_form(fr)
  if short == nil {
    body_here(f, fr)
    if as_cond {
      nonzero(f)
    }
  } else if as_cond {
    raw_cond(f, short)
  } else {
    raw_expr(f, short)
  }
  f.inside -= 1
  f.locals = outer
  f.m = m
}

# The statements of a function that is put where it is called: leaves what
# it returns, or 0. Only its last statement may return.
fn body_here(f, fr) {
  body = parser.body_of(fr.def)
  new_locals(f, fr)
  n = len(body)
  for i in 1..n - 1 {
    stmt(f, body[i])
  }
  s = body[n]
  if s.k == "return" and s.value != nil {
    expr(f, s.value)
  } else if s.k == "expr" {
    expr(f, s.e)
  } else {
    stmt(f, s)
    i64c(f, 0)
  }
  if f.dead {
    fail(fr.name + " returns before its end, but is put where it is called", fr.module.path, fr.def.line)
  }
}

# A call of a function that works with vectors, from another file. It is
# there for several lengths of them, one after the other in the table of
# functions; linux.WIDTH says which one the processor has.
fn call_widest(f, fr) {
  c = f.c
  if fr.first_place == nil {
    fr.first_place = len(c.table)
    copies = [fr]
    for m in fr.module.wider {
      push(copies, m.fns[short_name(fr.name)])
    }
    for copy in copies {
      place_of(c, copy)
      push(c.table, copy)
    }
  }
  global_get(f, global(c, "linux.WIDTH"))
  i64c(f, fr.first_place)
  op(f, wasm.ADD)
  op(f, wasm.WRAP)
  op_u(f, wasm.CALL_TABLE, type_of(c, "l", fr.nparams))
  op(f, 0)
  f.fr.calls_values = true
}

# The expression that a function works out, if that is all it does and it is
# short; otherwise nil.
fn short_form(fr) {
  if not fr.looked_at {
    fr.looked_at = true
    body = parser.body_of(fr.def)
    if len(body) == 1 {
      s = body[1]
      e = nil
      if s.k == "return" {
        e = s.value
      } else if s.k == "expr" {
        e = s.e
      }
      if e != nil and weight(e) <= MOST_SHORT {
        fr.short = e
      }
    }
  }
  return fr.short
}

# How many parts an expression has.
fn weight(e) {
  if e.k in ["bin", "cmp", "and", "or"] {
    return 1 + weight(e.a) + weight(e.b)
  }
  if e.k == "neg" or e.k == "not" {
    return 1 + weight(e.a)
  }
  n = 1
  if e.k == "call" or e.k == "method" {
    for a in e.args {
      n += weight(a)
    }
  }
  return n
}

# An argument for a function that is put right here: a variable or a known
# number stands for itself, anything else is worked out now.
fn raw_keep(f, e) {
  if e.k == "name" and has(f.locals, e.name) {
    return f.locals[e.name]
  }
  if e.k == "text" {
    return e
  }
  if not (e.k == "name" and has(f.m.vars, e.name)) {
    value = constant(f.m, e)
    if value != nil {
      return {k: "int", v: value, line: e.line}
    }
  }
  type = raw_type(f, e)
  expr(f, e)
  if type == "i" {
    place = temp(f)
  } else {
    place = new_local(f)
    note_type(f, place, type)
  }
  local_set(f, place)
  x = held(place, e.line)
  x.type = type
  return x
}

# ---------------------------------------------------------------- functions and variables of the module

fn add_function(c, name, nparams, m, def) {
  fr = {
    name: name, nparams: nparams, module: m, def: def, index: nil, at: nil,
    made: false, before: [], code: [], nlocals: nparams, base: {}, info: nil,
    object: nil, calls: [], calls_values: false,
    # What errors call it (nil: they leave it out), and for each call in it
    # {line, fr, at}: where it is in the program, what it calls, and where in
    # the code (see trace.os).
    called: "", sites: [], changes: nil,
    # Raw mode: the expression to put where it is called (short_form), what
    # kind of number it returns there for each kind of arguments
    # (type_there), which variables are for numbers with a point ("f") or
    # vectors ("v"), and where the table of functions has it (call_widest).
    looked_at: false, short: nil, there: {}, types: {}, first_place: nil
  }
  if m.runtime {
    c.named[name] = fr
  } else {
    if c.session != nil and def != nil {
      c.keyed[key_of(fr)] = fr
    }
    fr.called = short_name(name)
    if starts_with(fr.called, "(") {
      fr.called = ""
    }
  }
  return fr
}

# The number that a function has in the module. It gets one when something
# uses it, and its code after that; the others are left out.
fn place_of(c, fr) {
  if fr.index == nil {
    fr.index = c.n_imports + len(c.funcs)
    type_of(c, "l", fr.nparams)
    push(c.funcs, fr)
    push(c.waiting, fr)
  }
  return fr.index
}

fn add_global(c, name, init) {
  g = {name: name, init: init, index: len(c.globals)}
  push(c.globals, g)
  c.global_index[name] = g.index
  return g.index
}

fn runtime_function(c, name) {
  if not has(c.named, name) {
    print("error: the runtime has no function " + name)
    exit(1)
  }
  return c.named[name]
}

fn type_of(c, kind, n) {
  key = kind + n
  if not has(c.types, key) {
    c.types[key] = len(c.type_list)
    push(c.type_list, {kind: kind, n: n})
  }
  return c.types[key]
}

# ---------------------------------------------------------------- data in memory

fn data_alloc(c, size) {
  addr = c.data_base + len(c.data)
  size = bit_and(size + 7, -8)
  repeat size {
    push(c.data, 0)
  }
  return addr
}

fn data_put(c, addr, n, size) {
  i = addr - c.data_base + 1
  repeat size {
    c.data[i] = bit_and(n, 255)
    n = shift_right(n, 8)
    i += 1
  }
}

# The address of a text in memory: the same text is kept once.
fn text_addr(c, text) {
  if has(c.texts, text) {
    return c.texts[text]
  }
  n = len(text)
  addr = data_alloc(c, 12 + 4 * n)
  data_put(c, addr, T_TEXT, 4)
  data_put(c, addr + 4, n, 4)
  i = addr + 12
  for ch in text {
    data_put(c, i, code_point(ch), 4)
    i += 4
  }
  c.texts[text] = addr
  return addr
}

# A whole number too large for 2n + 1, as a big number in memory (see
# runtime/big.os): +4 how many 32-bit digits, +8 1 if it is below zero,
# +16 the digits, lowest first.
fn big_addr(c, n) {
  neg = 0
  if n < 0 {
    neg = 1
    n = -n
  }
  digits = []
  while n > 0 {
    d = n mod 4294967296
    push(digits, d)
    n = (n - d) / 4294967296
  }
  addr = data_alloc(c, 16 + 4 * len(digits))
  data_put(c, addr, T_BIG, 4)
  data_put(c, addr + 4, len(digits), 4)
  data_put(c, addr + 8, neg, 4)
  i = addr + 16
  for d in digits {
    data_put(c, i, d, 4)
    i += 4
  }
  return addr
}

# n / d, which is not a whole number, in lowest terms.
fn fraction_addr(c, n, d) {
  key = n + "/" + d
  if not has(c.fractions, key) {
    top = whole_value(c, n)
    below = whole_value(c, d)
    addr = data_alloc(c, 24)
    data_put(c, addr, T_FRACTION, 4)
    data_put(c, addr + 8, top, 8)
    data_put(c, addr + 16, below, 8)
    c.fractions[key] = addr
  }
  return c.fractions[key]
}

# A number with a unit: +4 1 for a percentage, +8 the number, +16 the unit. The
# program works out what its units are when it starts (core.rt_name_units).
# A date that is written in the program: v is the number of its day.
fn date_addr(c, v) {
  key = "date " + v
  if not has(c.written, key) {
    addr = data_alloc(c, 16)
    data_put(c, addr, T_DATE, 4)
    data_put(c, addr + 8, whole_value(c, v), 8)
    c.written[key] = addr
  }
  return c.written[key]
}

fn amount_addr(c, e) {
  number = e.number
  if number.k == "int" {
    value = whole_value(c, number.v)
  } else {
    value = fraction_addr(c, number.n, number.d)
  }
  key = value + " " + e.unit
  if not has(c.written, key) {
    addr = data_alloc(c, 24)
    data_put(c, addr, T_AMOUNT, 4)
    data_put(c, addr + 8, value, 8)
    push(c.units, addr)
    push(c.units, text_addr(c, e.unit))
    c.written[key] = addr
  }
  return c.written[key]
}

# A whole number as an Osumium value.
fn whole_value(c, n) {
  if n >= MIN_SMALL and n <= MAX_SMALL {
    return 2 * n + 1
  }
  return big_addr(c, n)
}

# ---------------------------------------------------------------- function values

# A function value: +4 how many boxes of variables it has with it, +8 the
# address of what is known about the function, +16 the boxes.
#
# What is known: +0 how many arguments it gets one by one (AS_LIST: all of
# them as one list), +4 its place in the table, +8 1 for a built-in
# function, +12 how many arguments it needs, +16 how many it can take, +24
# its name (a text, or 0), +32 how messages show it: f(a, b = 2), +40 the
# names of its parameters (a list).
fn fn_info(c, fr) {
  if fr.info != nil {
    return fr.info
  }
  # x => … has no name.
  short = short_name(fr.name)
  name = 0
  shown = "anonymous function"
  if not starts_with(short, "(") {
    name = text_addr(c, short)
    shown = short
  }
  def = fr.def
  shown = shown + "(" + join(def.shown, ", ") + ")"
  params = []
  for p in def.params {
    push(params, text_addr(c, p))
  }
  n = len(params)
  entry = fr
  direct = n
  if n > MOST_DIRECT {
    entry = list_entry(c, fr)
    direct = AS_LIST
  }
  what = 0
  if get(def, "k") == "class" {
    what = A_CLASS
  } else if len(def.params) > 0 and def.params[1] == names.SELF {
    what = A_METHOD
  }
  fr.info = info_data(c, direct, entry, what, def.needed, n, name, text_addr(c, shown), static_list(c, params))
  note_key(c, fr.info, fr)
  if what == A_CLASS {
    data_put(c, fr.info + 20, def.least, 4)
    data_put(c, fr.info + 48, class_data(c, def), 8)
  }
  return fr.info
}

fn info_data(c, direct, entry, what, needed, most, name, shown, params) {
  size = 56
  if c.session != nil {
    size = 72
  }
  addr = data_alloc(c, size)
  data_put(c, addr, direct, 4)
  data_put(c, addr + 4, len(c.table), 4)
  data_put(c, addr + 8, what, 4)
  data_put(c, addr + 12, needed, 4)
  data_put(c, addr + 16, most, 4)
  data_put(c, addr + 20, needed, 4)
  data_put(c, addr + 24, name, 8)
  data_put(c, addr + 32, shown, 8)
  data_put(c, addr + 40, params, 8)
  place_of(c, entry)
  push(c.table, entry)
  return addr
}

# The value of a function that needs no boxes: one object for all uses.
fn fn_object(c, fr) {
  if fr.object == nil {
    fr.object = object_data(c, fn_info(c, fr))
  }
  return fr.object
}

fn object_data(c, info) {
  addr = data_alloc(c, 16)
  data_put(c, addr, T_FUNC, 4)
  data_put(c, addr + 8, info, 8)
  return addr
}

# "module.f" is f.
fn short_name(name) {
  i = len(name)
  while i >= 1 and name[i] != "." {
    i -= 1
  }
  return name[i + 1..len(name)]
}

# A function that gets its arguments as a list and calls fr with them.
fn list_entry(c, fr) {
  entry = add_function(c, fr.name + " (list)", 1, c.prelude, nil)
  f = new_fn(c, entry, nil)
  for i in 1..fr.nparams {
    local_get(f, 0)
    i64c(f, i - 1)
    call_rt(f, "core.list_get")
  }
  call(f, fr)
  entry.made = true
  return entry
}

# A built-in function as a value: a function that takes all its
# arguments as one list and calls the runtime function for that many. (pi is
# no function, and has its value in the table.)
fn builtin_object(c, name) {
  if has(c.builtins, name) {
    return c.builtins[name]
  }
  ways = ways_of(c, name)
  if has(ways, "value") {
    return ways.value
  }
  fr = add_function(c, "(builtin " + name + ")", 1, c.prelude, nil)
  f = new_fn(c, fr, nil)
  n = temp(f)
  local_get(f, 0)
  call_rt(f, "core.list_len")
  local_set(f, n)
  for k in keys(ways) {
    if k != "any" {
      local_get(f, n)
      i64c(f, num(k))
      op(f, wasm.EQ)
      op(f, wasm.IF)
      op(f, wasm.NOTHING)
      for j in 1..num(k) {
        local_get(f, 0)
        i64c(f, j - 1)
        call_rt(f, "core.list_get")
      }
      call_rt(f, ways[k])
      op(f, wasm.RETURN)
      op(f, wasm.END)
    }
  }
  shown = text_addr(c, built_in_name(c, name))
  if has(ways, "any") {
    local_get(f, 0)
    call_rt(f, ways.any)
  } else {
    counts = map(keys(ways), k => num(k))
    i64c(f, shown)
    i64c(f, 2 * min(counts) + 1)
    i64c(f, 2 * max(counts) + 1)
    local_get(f, 0)
    call_rt(f, "core.rt_bad_count")
  }
  fr.made = true
  info = info_data(c, AS_LIST, fr, A_BUILT_IN, 0, 0, shown, shown, 0)
  note_key(c, info, fr)
  c.builtins[name] = object_data(c, info)
  return c.builtins[name]
}

# What the program calls a built-in function.
fn built_in_name(c, name) {
  if c.front == nil {
    return name
  }
  named = c.front.named
  return named(name)
}

# A list whose items are known now (the names of the files).
fn static_list(c, items) {
  addr = data_alloc(c, 24)
  store = data_alloc(c, 8 * len(items) + 8)
  data_put(c, addr, T_LIST, 4)
  data_put(c, addr + 4, len(items), 4)
  data_put(c, addr + 8, len(items) + 1, 4)
  data_put(c, addr + 16, store, 8)
  i = store
  for v in items {
    data_put(c, i, v, 8)
    i += 8
  }
  return addr
}

# ---------------------------------------------------------------- functions

# The state of the generator while it makes the code of one function.
fn new_fn(c, fr, scope) {
  return {
    # Whether this code may run many times: it is in a function or a loop.
    often: fr.def != nil,
    c: c, fr: fr, m: fr.module, code: fr.code, frames: [], raw: fr.module.raw,
    # The runtime keeps the line of the code that called it, so that its
    # errors point there.
    quiet: fr.module.runtime,
    # Places for values in between: those in use, and one used only for a
    # moment.
    temps: [], used: 0, spare: nil,
    # The parts of try before a `finally` that this code is in (see try_stmt),
    # and those before a `catch` (try_catch).
    leaving: [], catching: [],
    # Raw mode: what the variables stand for (a place, or in a function put
    # where it is called, its arguments), and how deep in such functions
    # this is.
    locals: {}, inside: 0,
    # Otherwise: the scope (names.os) and the places of its variables.
    scope: scope, places: {}, flags: {}, early: false,
    # The variables that surely have a value at this point of the code: `base`
    # from the start of the function, and `sure` since then, with `trail` the
    # order in which that was found out.
    base: fr.base, sure: {}, trail: [], undone: 0,
    # Whether this point is never reached, and the line that the program has
    # noted when it is here (0: not known).
    dead: false, now: 0, line: 0
  }
}

fn new_local(f) {
  i = f.fr.nlocals
  f.fr.nlocals += 1
  return i
}

# A place for a value until the end of the statement. In machine code each
# value has a place of its own: native.os looks where it can be, and that
# is easier for values that are needed only for a short time.
fn temp(f) {
  if f.c.native {
    return new_local(f)
  }
  f.used += 1
  if f.used > len(f.temps) {
    push(f.temps, new_local(f))
  }
  return f.temps[f.used]
}

# A place for a value for the next instruction or two.
fn spare(f) {
  if f.c.native or f.spare == nil {
    f.spare = new_local(f)
  }
  return f.spare
}

# Where a file keeps the variables that its functions or other files use:
# each in a global, which starts as MISSING, or as the function that has its
# name. The others are local to the code of the file's own statements.
fn give_places(c, m) {
  m.state = add_global(c, m.id + ".(state)", 0)
  if c.session != nil and has(c.session.loaded, m.path) {
    c.globals[m.state + 1].init = 2
  }
  if m.as_map {
    m.as_value = add_global(c, m.id + ".(value)", NIL)
  }
  for v in values(m.scope.names) {
    if v.shared and not names.always_function(v) {
      start = MISSING
      if v.kept {
        # The global always has the same cell, in which the value is.
        start = data_alloc(c, 24)
        data_put(c, start, T_CELL, 4)
        data_put(c, start + 8, MISSING, 8)
      }
      v.place = add_global(c, m.id + "." + v.name, start)
      if v.flagged {
        v.flag = add_global(c, m.id + ".(let " + v.name + ")", 0)
      }
    }
    for d in v.defs {
      add_def(c, m, m.id, d)
      if d.hoisted and v.place != nil {
        c.globals[v.place + 1].init = fn_object(c, d.fr)
      }
    }
  }
}

fn add_def(c, m, outer, d) {
  d.fr = add_function(c, outer + "." + d.name, len(d.params), m, d)
  if get(d, "k") == "class" {
    for x in d.fields {
      if x.value != nil {
        add_def(c, m, d.fr.name, x.value)
        x.value.fr.called = nil
      }
    }
    for x in d.methods {
      add_def(c, m, d.fr.name, x)
      x.fr.called = d.name + "." + x.name
    }
  }
}

# The code of a file's own statements.
fn compile_file(c, m) {
  if m.init.made {
    return nil
  }
  m.init.made = true
  f = new_fn(c, m.init, m.scope)
  # It runs once, the first time the program imports the file.
  global_get(f, m.state)
  i64c(f, 0)
  op(f, wasm.NE)
  op(f, wasm.IF)
  op(f, wasm.NOTHING)
  i64c(f, NIL)
  op(f, wasm.RETURN)
  op(f, wasm.END)
  i64c(f, 1)
  global_set(f, m.state)
  for v in values(m.scope.names) {
    if v.place == nil and not names.always_function(v) {
      f.places[v.id] = new_local(f)
      if v.flagged {
        f.flags[v.id] = new_local(f)
      }
    }
    d = hoisted(v)
    if d != nil {
      if has(f.places, v.id) {
        function_value(f, d)
        store_var(f, v)
      }
      mark(f, v)
    }
  }
  if c.session != nil and m.path == c.session.path {
    bring_back(f, m)
    # What the inputs before this one have made may run from here on.
    note_use(f)
    block(f, filter(m.stmts, s => s.part == c.session.part))
  } else {
    block(f, m.stmts)
  }
  note_use(f)
  if m.as_map {
    file_value(f, m)
  }
  i64c(f, 2)
  global_set(f, m.state)
  i64c(f, NIL)
  start_missing(f)
  give_bases(m.scope)
}

# The variables that the program looks at before they have a value start as
# MISSING.
fn start_missing(f) {
  for v in values(f.scope.names) {
    if v.checked and has(f.places, v.id) and not (v.boxed or v.param) {
      push(f.fr.before, wasm.CONST)
      wasm.s(f.fr.before, MISSING)
      push(f.fr.before, wasm.LOCAL_SET)
      wasm.u(f.fr.before, f.places[v.id])
    }
  }
}

# The function that a name has from the start, or nil: when there are more,
# the last one.
fn hoisted(v) {
  last_one = nil
  for d in v.defs {
    if d.hoisted {
      last_one = d
    }
  }
  return last_one
}

# A file as a value: a map of what it defines, made when it has run.
fn file_value(f, m) {
  call_rt(f, "core.map_new")
  for name in sorted(keys(m.scope.names)) {
    v = m.scope.names[name]
    if not is_sure(f, v) {
      v.checked = true
    }
    text_const(f, name)
    load_var(f, v)
    call_rt(f, "core.map_add_known")
  }

  global_set(f, m.as_value)
}

# The functions defined in a scope get their code after the scope's own: now
# it is known what surely has a value when they run.
fn give_bases(scope) {
  for v in values(scope.names) {
    for d in v.defs {
      d.fr.base = scope.entry
    }
  }
}

fn compile_function(c, fr) {
  def = fr.def
  if get(def, "k") == "class" {
    compile_class(c, fr)
    return nil
  }
  f = new_fn(c, fr, def.scope)
  begin(f, def)
  body_tail(f, def.body)
  i64c(f, NIL)
  start_missing(f)
  if f.scope.entry == nil {
    f.scope.entry = f.base
  }
  give_bases(f.scope)
}

# Before a function's own code: its variables get their places, the
# parameters that were not given get their values, and the functions defined
# in it are made.
fn begin(f, def) {
  c = f.c
  vars = values(f.scope.names)
  for i, v in names.cells(f.scope) {
    # It came with the boxes of the variables around it that it uses.
    p = new_local(f)
    f.places[v.id] = p
    global_get(f, global(c, "core.SELF"))
    op(f, wasm.WRAP)
    memory_at(f, wasm.LOAD, 3, 8 + 8 * i)
    local_set(f, p)
  }
  for v in vars {
    for d in v.defs {
      add_def(c, f.m, f.fr.name, d)
    }
    # x = 1 makes no variable here when one further out surely has a value. In
    # the interactive mode that may change, but not what a function has with it.
    if not v.declared and c.session == nil and outer_is_sure(f, v.name) {
      v.dropped = true
    }
  }
  for i, name in def.params {
    f.places[f.scope.names[name].id] = i - 1
  }
  for v in vars {
    if not v.dropped and not names.always_function(v) {
      if v.boxed {
        if v.param {
          local_get(f, f.places[v.id])
        } else {
          i64c(f, MISSING)
        }
        if v.kept {
          call_rt(f, "core.cell_kept")
        } else {
          call_rt(f, "core.cell_new")
        }
        f.places[v.id] = new_local(f)
        local_set(f, f.places[v.id])
      } else {
        if not v.param {
          f.places[v.id] = new_local(f)
        }
        if v.flagged {
          f.flags[v.id] = new_local(f)
        }
      }
    }
  }
  f.early = true
  for i, d in def.defaults {
    v = f.scope.names[def.params[i]]
    if d != nil {
      load_var(f, v)
      i64c(f, MISSING)
      op(f, wasm.EQ)
      open(f, "if", wasm.IF, wasm.NOTHING)
      b = split_ways(f)
      expr(f, d)
      store_var(f, v)
      close(f)
      next_way(f, b)
      join_ways(f, b)
    }
    mark(f, v)
  }
  f.early = false
  for v in vars {
    d = hoisted(v)
    if d != nil and not names.always_function(v) {
      function_value(f, d)
      store_var(f, v)
      mark(f, v)
    }
  }
}

fn outer_is_sure(f, name) {
  for v in names.every(f.scope.parent, name) {
    if not v.dropped and is_sure(f, v) {
      return true
    }
  }
  return false
}

fn compile_start(c, fr, main) {
  f = new_fn(c, fr, nil)
  call_rt(f, "core.rt_start")
  op(f, wasm.DROP)
  for id in c.starts {
    call(f, c.named[id + ".(init)"])
    op(f, wasm.DROP)
  }
  if c.amounts {
    # The units that the program has numbers with.
    call_rt(f, "core.rt_name_units")
    op(f, wasm.DROP)
  }
  if c.testing {
    call_rt(f, "tests.rt_ready")
    op(f, wasm.DROP)
  }
  if c.session != nil {
    call_rt(f, "keeping.rt_ready")
    op(f, wasm.DROP)
  }
  if c.catches {
    # An error goes up to here when nothing in the program catches it.
    open(f, "try", wasm.TRY, wasm.NOTHING)
  }
  call(f, main.init)
  op(f, wasm.DROP)
  if c.windows and c.native and not c.testing {
    call_rt(f, "server.rt_serve")
    op(f, wasm.DROP)
  }
  if c.catches {
    start_catch(f)
    if c.testing {
      call_rt(f, "tests.rt_failed")
    } else if c.session != nil {
      call_rt(f, "keeping.rt_failed")
    } else {
      call_rt(f, "core.rt_uncaught")
    }
    op(f, wasm.DROP)
    close(f)
  }
  if c.testing {
    call_rt(f, "tests.rt_run_tests")
    op(f, wasm.DROP)
  }
  if c.session != nil {
    leave_values(f, main)
  }
  call_rt(f, "core.rt_finish")
  fr.made = true
}

# ---------------------------------------------------------------- the interactive mode

# Each input of the interactive mode (session.os) is compiled together with
# all inputs before it, as one program, but only its own statements run: those
# whose `part` is the last one. The variables start with what they had when the
# program before this one ended (../runtime/keeping.os).
#
# `called` is what that program wrote about its values: the names of the
# variables that have them,
#
#   x        a variable of the inputs; file#x one of a file that they import
#   x!       whether what it has is a constant (let)
#   file#2   how far the file got: to its end
#   file#=   the file as a value
#
# and after them what the values need from outside (see `meaning_of`).
fn what_is_kept(called) {
  parts = split(called, from_code_point(30)) + [""]
  kept = []
  loaded = {}
  for name in split(parts[1], from_code_point(31)) {
    i = len(name)
    while i > 0 and name[i] != "#" {
      i -= 1
    }
    x = {path: name[1..max(i - 1, 0)], name: name[i + 1..len(name)], what: "value"}
    if ends_with(name, "#2") {
      loaded[x.path] = true
    }
    if x.path != "" and contains("=012", x.name) {
      x.what = x.name
    } else if ends_with(name, "!") {
      x.what = "flag"
      x.name = x.name[1..len(x.name) - 1]
    }
    push(kept, x)
  }
  outside = filter(split(parts[2], from_code_point(31)), text => text != "")
  return {kept: kept, loaded: loaded, outside: outside}
}

# The variables get what they had. One that this input defines as a function or
# a class is that from the start.
fn bring_back(f, main) {
  c = f.c
  for i, x in c.session.kept {
    m = main
    if x.path != "" {
      m = get(c.modules, x.path)
    }
    if m == nil {
      continue
    }
    if x.what == "=" {
      if m.as_map {
        kept_value(f, i)
        global_set(f, m.as_value)
      }
      continue
    }
    v = get(m.scope.names, x.name)
    if v == nil or names.always_function(v) {
      continue
    }
    if x.what == "flag" {
      if v.flagged {
        kept_value(f, i)
        global_set(f, v.flag)
      }
    } else if x.what == "value" {
      if not any(v.defs, d => d.hoisted and get(d, "part", 0) == c.session.part) {
        kept_value(f, i)
        store_var(f, v)
      }
    }
  }
}

fn kept_value(f, i) {
  i64c(f, i - 1)
  call_rt(f, "keeping.rt_kept")
}

# Leaves what the variables have now for the next input.
fn leave_values(f, main) {
  c = f.c
  called = []
  values_of = []
  for m in [main] + filter(c.order, m => not m.runtime and m.id != main.id) {
    before = ""
    if m.id != main.id {
      before = m.path + "#"
      push(called, before)
      push(values_of, m.state)
      push(called, before + "=")
      push(values_of, m.as_value)
    }
    for name, v in m.scope.names {
      if not names.always_function(v) {
        push(called, before + name)
        push(values_of, v)
        if v.flagged {
          push(called, before + name + "!")
          push(values_of, v.flag)
        }
      }
    }
  }
  i64c(f, len(called))
  call_rt(f, "core.list_of")
  there = new_local(f)
  local_set(f, there)
  for i, x in values_of {
    local_get(f, there)
    op(f, wasm.WRAP)
    if type(x) == "map" {
      load_var(f, x)
    } else {
      global_get(f, x)
    }
    memory_at(f, wasm.STORE, 3, LIST_ITEMS + 8 * (i - 1))
  }
  local_get(f, there)
  i64c(f, static_list(c, map(called, name => text_addr(c, name))))
  call_rt(f, "keeping.rt_keep")
  op(f, wasm.DROP)
}

# What a function is called for the next input: the file it is in, its place
# there, and its name, as the value of a field may be a function at the same
# place.
fn key_of(fr) {
  if fr.def == nil {
    return fr.name
  }
  name = short_name(fr.name)
  if starts_with(name, "(") {
    name = ""
  }
  return fr.module.path + "|" + fr.def.line + "|" + name
}

# The end of what is known about a function (see info_data) is for the
# interactive mode: +56 what it is called, and then room for keeping.os.
fn note_key(c, info, fr) {
  if c.session != nil {
    data_put(c, info + 56, text_addr(c, key_of(fr)), 4)
  }
}

# What a name means that keeping.os has given to something: its address.
fn meaning_of(c, called) {
  kind = called[1]
  key = called[2..len(called)]
  if kind == "u" {
    return text_addr(c, key) + 1
  }
  if starts_with(key, "(builtin ") {
    return builtin_object(c, key[10..len(key) - 1])
  }
  if not has(c.keyed, key) {
    # It is made in another function, which has no code yet.
    make_everything(c)
  }
  if not has(c.keyed, key) {
    fail("nothing is called " + key + " any more", c.session.path, 1)
  }
  fr = c.keyed[key]
  if kind == "f" {
    return fn_object(c, fr)
  }
  if kind == "i" {
    return fn_info(c, fr)
  }
  return class_data(c, fr.def)
}

# Makes the code of all functions, also of those that only values from earlier
# inputs may still have.
fn make_everything(c) {
  for m in c.order {
    if not m.runtime {
      place_of(c, m.init)
      for v in values(m.scope.names) {
        for d in v.defs {
          place_of(c, d.fr)
        }
      }
    }
  }
  make_waiting(c)
  # The functions in the statements of those inputs, too. The statements do not
  # run again: nothing uses this code.
  main = c.modules[c.session.path]
  f = new_fn(c, add_function(c, "(before)", 0, main, nil), main.scope)
  input = 0
  start = len(f.trail)
  for s in main.stmts {
    if s.part != input {
      undo(f, start)
      input = s.part
    }
    if input < c.session.part and not (s.k in ["fn", "class", "import"]) {
      stmt(f, s)
    }
  }
  make_waiting(c)
}

fn refuse_windows(c) {
  for m in c.order {
    if not m.runtime {
      for e in names.builtins_used(m) {
        ways = get(tables.BUILTINS, english(m, e.name), {})
        if any(values(ways), place => starts_with(str(place), "windows.")) {
          refuse(c, m, e.line, nil,
            "the interactive mode has no windows: write the program in a file and run that", [])
        }
      }
    }
  }
}

# ---------------------------------------------------------------- what surely has a value

fn is_sure(f, v) {
  return names.always_function(v) or has(f.base, v.id) or get(f.sure, v.id, false)
}

# From here on, v surely has a value.
fn mark(f, v) {
  if not is_sure(f, v) {
    f.sure[v.id] = true
    push(f.trail, v.id)
  }
}

# Forget what was found out since the trail had this length, and return it.
fn undo(f, start) {
  ids = []
  while len(f.trail) > start {
    id = pop(f.trail)
    f.sure[id] = false
    push(ids, id)
  }
  if len(ids) > 0 {
    f.undone += 1
  }
  return ids
}

fn learn(f, ids) {
  for id in ids {
    if not get(f.sure, id, false) {
      f.sure[id] = true
      push(f.trail, id)
    }
  }
}

fn all_sure(f) {
  found = {}
  for id in keys(f.base) {
    found[id] = true
  }
  for id in f.trail {
    found[id] = true
  }
  return found
}

# From here on, the functions defined in this scope may run: when they do,
# what surely has a value now has one.
fn note_use(f) {
  s = f.scope
  if s.entry == nil {
    s.entry = all_sure(f)
  } else if s.entry_at != f.undone {
    kept = {}
    for id in keys(s.entry) {
      if has(f.base, id) or get(f.sure, id, false) {
        kept[id] = true
      }
    }
    s.entry = kept
  }
  s.entry_at = f.undone
}

# Code of which only one of two parts runs: what the first one finds out
# is not known in the second, nor what either does after them.
fn split_ways(f) {
  return {start: len(f.trail), now: f.now, other: 0}
}

fn next_way(f, b) {
  undo(f, b.start)
  b.other = f.now
  f.now = b.now
}

fn join_ways(f, b) {
  undo(f, b.start)
  if b.other != f.now {
    f.now = 0
  }
}

# ---------------------------------------------------------------- instructions

fn op(f, b) {
  push(f.code, b)
}

fn op_u(f, b, n) {
  push(f.code, b)
  wasm.u(f.code, n)
}

fn i64c(f, n) {
  push(f.code, wasm.CONST)
  wasm.s(f.code, n)
}

# A 32-bit 0 or 1.
fn i32c(f, n) {
  push(f.code, wasm.I32_CONST)
  push(f.code, n)
}

# The whole number n as an Osumium value: 2n + 1.
fn int_const(f, n) {
  push(f.code, wasm.CONST)
  wasm.s_tagged(f.code, n)
}

fn local_get(f, i) {
  op_u(f, wasm.LOCAL_GET, i)
}

fn local_set(f, i) {
  op_u(f, wasm.LOCAL_SET, i)
}

fn local_tee(f, i) {
  op_u(f, wasm.LOCAL_TEE, i)
}

fn global_get(f, i) {
  op_u(f, wasm.GLOBAL_GET, i)
}

fn global_set(f, i) {
  op_u(f, wasm.GLOBAL_SET, i)
}

fn global(c, name) {
  return c.global_index[name]
}

fn call(f, fr) {
  if f.c.traced and not f.quiet and not f.raw {
    push(f.fr.sites, {line: f.line, fr: fr, at: len(f.code)})
    if f.c.native {
      op_u(f, native.MARK, len(f.fr.sites))
    }
  }
  op_u(f, wasm.CALL, place_of(f.c, fr))
  push(f.fr.calls, fr)
}

fn call_rt(f, name) {
  call(f, runtime_function(f.c, name))
}

fn text_const(f, text) {
  i64c(f, text_addr(f.c, text))
}

fn open(f, kind, opcode, type) {
  push(f.frames, kind)
  op(f, opcode)
  op(f, type)
}

fn close(f) {
  pop(f.frames)
  op(f, wasm.END)
}

fn br_to(f, kind, line) {
  d = 0
  i = len(f.frames)
  while i >= 1 {
    if f.frames[i] == kind {
      op_u(f, wasm.BR, d)
      return nil
    }
    d += 1
    i -= 1
  }
  if kind == "break" {
    fail("break is only for loops", f.m.path, line)
  }
  fail("continue is only for loops", f.m.path, line)
}

# The value on the stack goes to the innermost block that catches.
fn throw_it(f) {
  f.c.throws = true
  op(f, wasm.THROW)
  op(f, 0)
  f.dead = true
}

# From here on a block that catches has what it does then. What was thrown
# is on the stack.
fn start_catch(f) {
  f.c.throws = true
  op(f, wasm.CATCH)
  op(f, 0)
  f.dead = false
}

# Reading or writing memory at an address plus `offset`.
fn memory_at(f, opcode, align, offset) {
  op(f, opcode)
  op(f, align)
  wasm.u(f.code, offset)
}

# Notes the line that the program is at, for the message if it stops there.
fn at(f, line) {
  f.line = line
  if f.now != line and not f.quiet {
    i64c(f, place_number(f.m, line))
    global_set(f, global(f.c, "core.LINE"))
    f.now = line
  }
}

# What the runtime knows a line of a file by: the number of the file and that
# of the line. In a program that has its text with it `line` is a place (see
# `at` in reader.os), and what is noted is which one of the file's it is.
fn place_number(m, line) {
  if m.text != nil {
    if not has(m.places, line) {
      m.places[line] = len(m.places) + 1
    }
    line = m.places[line]
  }
  return m.file * 1048576 + line
}

# The number of a line, of which this is what the program notes: see `at`.
fn line_number(m, line) {
  if m.text == nil {
    return line
  }
  if m.starts == nil {
    m.starts = line_starts(m.text)
  }
  place = floor(line / LENGTHS)
  low = 1
  high = len(m.starts)
  while low < high {
    middle = floor((low + high + 1) / 2)
    if m.starts[middle].at <= place {
      low = middle
    } else {
      high = middle - 1
    }
  }
  return m.starts[low].line
}

# How many characters are before each line of a text, and its number. Each
# input of the interactive mode has lines of its own.
fn line_starts(text) {
  starts = [{at: 0, line: 1}]
  line = 1
  between = from_code_point(30)
  for i, ch in text {
    if ch == "\n" {
      line += 1
      push(starts, {at: i, line: line})
    } else if ch == between {
      line = 1
      push(starts, {at: i, line: line})
    }
  }
  return starts
}

# Calls a runtime function for the expression that starts at this line.
fn rt(f, name, line) {
  f.line = line
  if not has(tables.SAFE, name) {
    at(f, line)
  }
  call_rt(f, name)
}

# ---------------------------------------------------------------- statements

fn block(f, stmts) {
  for s in stmts {
    stmt(f, s)
  }
}

# A function's body: the value of its last statement is what it returns.
fn body_tail(f, stmts) {
  n = len(stmts)
  if n == 0 {
    return nil
  }
  for i in 1..n - 1 {
    stmt(f, stmts[i])
  }
  s = stmts[n]
  if s.k == "expr" {
    if f.raw {
      raw_as(f, s.e, "i")
    } else {
      expr(f, s.e)
    }
    op(f, wasm.RETURN)
    f.dead = true
  } else if s.k == "if" {
    if_stmt(f, s, true)
  } else {
    stmt(f, s)
  }
}

fn stmt(f, s) {
  used = f.used
  k = s.k
  if k == "expr" {
    expr(f, s.e)
    op(f, wasm.DROP)
  } else if k == "let" {
    let_stmt(f, s)
  } else if k == "assign" {
    assign(f, s)
  } else if k == "if" {
    if_stmt(f, s, false)
  } else if k == "while" {
    b = loop_start(f)
    calls = len(f.fr.calls)
    open(f, "break", wasm.BLOCK, wasm.NOTHING)
    open(f, "loop", wasm.LOOP, wasm.NOTHING)
    cond(f, s.cond)
    op(f, wasm.I32_EQZ)
    br_if_to(f, "break")
    end_round(f, s)
    open(f, "continue", wasm.BLOCK, wasm.NOTHING)
    block(f, s.body)
    close(f)
    rest_point(f, calls)
    br_to(f, "loop", s.line)
    close(f)
    close(f)
    loop_end(f, b)
    end_round(f, s)
  } else if k == "repeat" {
    repeat_loop(f, s)
  } else if k == "for" {
    for_loop(f, s)
  } else if k == "break" or k == "continue" {
    leave_to(f, k, s.line)
  } else if k == "return" {
    if s.value == nil {
      i64c(f, NIL)
    } else if f.raw {
      raw_as(f, s.value, "i")
    } else {
      expr(f, s.value)
    }
    give_back(f)
  } else if k == "import" {
    import_stmt(f, s)
  } else if k == "fn" or k == "class" {
    fn_stmt(f, s)
  } else if k == "throw" and f.raw {
    raw_as(f, s.value, "i")
    throw_it(f)
  } else if k == "try" and f.raw {
    open(f, "try", wasm.TRY, wasm.NOTHING)
    block(f, s.body)
    start_catch(f)
    set_raw(f, s.name, "i", s.line)
    block(f, s.handler)
    close(f)
    f.dead = false
  } else if k == "try" {
    try_stmt(f, s)
  } else if k == "throw" and not f.raw {
    expr(f, s.value)
    rt(f, "core.b_error", s.line)
    op(f, wasm.DROP)
  } else if k == "expect" and not f.raw {
    expect_stmt(f, s)
  } else if k != "pass" and k != "needs" {
    refuse(f.c, f.m, s.line, nil, "the compiler cannot compile '\{}' yet", [k])
  }
  f.used = used
}

fn let_stmt(f, s) {
  if f.raw {
    raw_value(f, s.name, s.value, s.line)
  } else {
    expr(f, s.value)
    give(f, s.name, s.constant)
  }
}

# expect a == b: when it is not so, the message shows both sides.
fn expect_stmt(f, s) {
  shown = [{k: "text", line: s.line, v: s.shown}]
  if s.e.k == "cmp" {
    x = keep(f, s.e.a)
    y = keep(f, s.e.b)
    compare(f, s.e.op, x, y, s.e.line)
    shown = shown + [x, y]
  } else {
    cond(f, s.e)
  }
  op(f, wasm.I32_EQZ)
  open(f, "if", wasm.IF, wasm.NOTHING)
  if len(shown) == 1 {
    rarely(f, "core.rt_unexpected", shown, s.line)
  } else {
    rarely(f, "core.rt_not_so", shown, s.line)
  }
  op(f, wasm.DROP)
  close(f)
}

# ---------------------------------------------------------------- try

# How the program may leave the part of a try before `finally`: something was
# thrown, or return, break or continue.
let THROWN = 1
let WAYS_OUT = {return: 2, break: 3, continue: 4}

# try, catch and finally. What a program throws is a record that the runtime
# makes (core.new_error). Whichever way the program leaves what is before
# `finally`, it notes that and goes on with `finally`, and then on its way.
fn try_stmt(f, s) {
  if s.finally == nil {
    try_catch(f, s)
    return nil
  }
  t = {how: temp(f), value: temp(f), at: len(f.frames) + 1, used: {}}
  start = len(f.trail)
  dead = f.dead
  i64c(f, 0)
  local_set(f, t.how)
  open(f, "finally", wasm.BLOCK, wasm.NOTHING)
  push(f.leaving, t)
  open(f, "try", wasm.TRY, wasm.NOTHING)
  if s.handler == nil {
    block(f, s.body)
  } else {
    try_catch(f, s)
  }
  before = {dead: f.dead, ids: undo(f, start)}
  start_catch(f)
  local_set(f, t.value)
  i64c(f, THROWN)
  local_set(f, t.how)
  close(f)
  pop(f.leaving)
  close(f)
  f.dead = dead
  f.now = 0
  block(f, s.finally)
  if not f.dead {
    local_get(f, t.how)
    i64c(f, THROWN)
    op(f, wasm.EQ)
    open(f, "if", wasm.IF, wasm.NOTHING)
    local_get(f, t.value)
    throw_it(f)
    close(f)
    for way in keys(t.used) {
      local_get(f, t.how)
      i64c(f, WAYS_OUT[way])
      op(f, wasm.EQ)
      open(f, "if", wasm.IF, wasm.NOTHING)
      if way == "return" {
        local_get(f, t.value)
        give_back(f)
      } else {
        leave_to(f, way, s.line)
      }
      close(f)
    }
    f.dead = before.dead
  }
  learn(f, before.ids)
}

# try and catch only. exit(…) is thrown as well, but not caught.
fn try_catch(f, s) {
  start = len(f.trail)
  dead = f.dead
  # An error that is caught does not tell about the calls that led to it.
  t = {before: temp(f), at: len(f.frames) + 1}
  global_get(f, global(f.c, "core.CATCHING"))
  local_set(f, t.before)
  i64c(f, 1)
  global_set(f, global(f.c, "core.CATCHING"))
  open(f, "try", wasm.TRY, wasm.NOTHING)
  push(f.catching, t)
  block(f, s.body)
  if not f.dead {
    stop_catching(f, t)
  }
  pop(f.catching)
  a = {dead: f.dead, now: f.now, ids: undo(f, start)}
  start_catch(f)
  f.dead = dead
  f.now = 0
  thrown = temp(f)
  local_set(f, thrown)
  stop_catching(f, t)
  local_get(f, thrown)
  call_rt(f, "core.rt_is_end")
  op(f, wasm.WRAP)
  open(f, "if", wasm.IF, wasm.NOTHING)
  local_get(f, thrown)
  throw_it(f)
  f.dead = dead
  close(f)
  local_get(f, thrown)
  call_rt(f, "core.rt_caught")
  if s.name == nil {
    op(f, wasm.DROP)
  } else {
    give(f, s.name, false)
  }
  block(f, s.handler)
  b = {dead: f.dead, now: f.now, ids: undo(f, start)}
  close(f)
  after_ways(f, [a, b])
}

fn stop_catching(f, t) {
  local_get(f, t.before)
  global_set(f, global(f.c, "core.CATCHING"))
}

# Before a jump out of the frames after `outer`: whatever would catch an error
# there no longer does.
fn leave_catching(f, outer) {
  for t in f.catching {
    if t.at > outer {
      stop_catching(f, t)
      return nil
    }
  }
}

# After code of which only one part runs: what surely has a value then is what
# all of them found out but those that never get here.
fn after_ways(f, ways) {
  left = filter(ways, w => not w.dead)
  f.dead = len(left) == 0
  if f.dead {
    f.now = 0
    return nil
  }
  known = left[1].ids
  f.now = left[1].now
  for w in left[2..len(left)] {
    here = {}
    for id in w.ids {
      here[id] = true
    }
    known = filter(known, id => has(here, id))
    if w.now != f.now {
      f.now = 0
    }
  }
  learn(f, known)
}

# The function ends with the value on the stack.
fn give_back(f) {
  if len(f.leaving) == 0 {
    leave_catching(f, 0)
    op(f, wasm.RETURN)
  } else {
    local_set(f, f.leaving[-1].value)
    go_by_finally(f, "return")
  }
  f.dead = true
}

# break and continue.
fn leave_to(f, kind, line) {
  loop = len(f.frames)
  while loop > 0 and f.frames[loop] != kind {
    loop -= 1
  }
  if len(f.leaving) > 0 and loop < f.leaving[-1].at {
    go_by_finally(f, kind)
  } else {
    leave_catching(f, loop)
    br_to(f, kind, line)
  }
  f.dead = true
}

fn go_by_finally(f, way) {
  t = f.leaving[-1]
  leave_catching(f, t.at)
  t.used[way] = true
  i64c(f, WAYS_OUT[way])
  local_set(f, t.how)
  br_to(f, "finally", 0)
}

# ---------------------------------------------------------------- match

# The value of the first case that has a pattern that fits.
fn match_expr(f, e) {
  x = keep(f, e.a)
  ways = []
  open(f, "match", wasm.BLOCK, wasm.I64)
  for arm in e.arms {
    n = len(arm.patterns)
    start = len(f.trail)
    dead = f.dead
    if n == 0 {
      # else
      value_of(f, arm.body)
      push(ways, {dead: f.dead, now: f.now, ids: undo(f, start)})
      f.dead = dead
      break
    }
    open(f, "case", wasm.BLOCK, wasm.NOTHING)
    if n > 1 {
      open(f, "fits", wasm.BLOCK, wasm.NOTHING)
      for p in arm.patterns[1..n - 1] {
        fits_pattern(f, x, p)
        br_if_to(f, "fits")
      }
    }
    fits_pattern(f, x, arm.patterns[n])
    op(f, wasm.I32_EQZ)
    br_if_to(f, "case")
    now = f.now
    if n > 1 {
      close(f)
      f.now = 0
    }
    value_of(f, arm.body)
    br_to(f, "match", 0)
    push(ways, {dead: f.dead, now: f.now, ids: undo(f, start)})
    f.dead = dead
    f.now = now
    close(f)
  }
  if len(e.arms) == 0 or len(e.arms[-1].patterns) > 0 {
    i64c(f, NIL)
    push(ways, {dead: f.dead, now: f.now, ids: []})
  }
  close(f)
  after_ways(f, ways)
}

# Leaves a 32-bit 1 if x fits the pattern p, or 0.
fn fits_pattern(f, x, p) {
  if p.k == "range" {
    expr(f, x)
    expr(f, p.a)
    expr(f, p.b)
    expr(f, {k: "bool", line: p.line, v: p.inclusive})
    rt(f, "core.op_between", p.line)
  } else {
    p = simple(f, p)
    if p.k in ["int", "num", "amount", "date", "text", "bool", "nil"] {
      compare(f, "==", x, p, p.line)
      return nil
    }
    p = keep(f, p)
    push_args(f, [x, p])
    rt(f, "core.op_fits", p.line)
  }
  i64c(f, TRUE)
  op(f, wasm.EQ)
}

# The value of a case: that of its last statement.
fn value_of(f, stmts) {
  n = len(stmts)
  if n == 0 {
    i64c(f, NIL)
    return nil
  }
  for i in 1..n - 1 {
    stmt(f, stmts[i])
  }
  s = stmts[n]
  if s.k == "expr" {
    expr(f, s.e)
  } else if s.k == "if" {
    cond(f, s.cond)
    start = len(f.trail)
    now = f.now
    dead = f.dead
    open(f, "if", wasm.IF, wasm.I64)
    value_of(f, s.then)
    a = {dead: f.dead, now: f.now, ids: undo(f, start)}
    f.dead = dead
    f.now = now
    op(f, wasm.ELSE)
    if s.els == nil {
      i64c(f, NIL)
    } else {
      value_of(f, s.els)
    }
    b = {dead: f.dead, now: f.now, ids: undo(f, start)}
    close(f)
    after_ways(f, [a, b])
  } else {
    stmt(f, s)
    i64c(f, NIL)
  }
}

# ---------------------------------------------------------------- if and else

# if and else; `tail` when it is the last statement of a function, whose
# value the function returns.
fn if_stmt(f, s, tail) {
  if f.raw {
    known = known_cond(f, s.cond)
    if known != nil {
      # Like LANES == 8: only one part of it is there.
      if known {
        part(f, s.then, tail)
      } else if s.els != nil {
        part(f, s.els, tail)
      }
      return nil
    }
  }
  cond(f, s.cond)
  start = len(f.trail)
  now = f.now
  dead = f.dead
  open(f, "if", wasm.IF, wasm.NOTHING)
  part(f, s.then, tail)
  a = {dead: f.dead, now: f.now, ids: undo(f, start)}
  f.dead = dead
  f.now = now
  if s.els != nil {
    op(f, wasm.ELSE)
    part(f, s.els, tail)
  }
  b = {dead: f.dead, now: f.now, ids: undo(f, start)}
  close(f)
  after_ways(f, [a, b])
}

fn part(f, stmts, tail) {
  if tail {
    body_tail(f, stmts)
  } else {
    block(f, stmts)
  }
}

# The body of a loop may run any number of times, or not at all.
fn loop_start(f) {
  b = {start: len(f.trail), dead: f.dead, often: f.often}
  f.now = 0
  f.often = true
  return b
}

fn loop_end(f, b) {
  undo(f, b.start)
  f.now = 0
  f.dead = b.dead
  f.often = b.often
}

fn br_if_to(f, kind) {
  d = 0
  i = len(f.frames)
  while f.frames[i] != kind {
    d += 1
    i -= 1
  }
  op_u(f, wasm.BR_IF, d)
}

# At the end of a round, when nothing is half done: a module may take back
# memory here (frames.os). `from` is how many calls the function had before
# the loop. Loops of the runtime do so only when they call functions of the
# program.
fn rest_point(f, from) {
  if f.raw or f.c.native or not f.c.collects {
    return nil
  }
  calls = f.fr.calls
  if f.m.runtime {
    while from < len(calls) and not starts_with(calls[from + 1].name, "core.call") {
      from += 1
    }
    if from == len(calls) {
      return nil
    }
  }
  rest = runtime_function(f.c, "heap.rt_rest")
  op_u(f, wasm.CALL, place_of(f.c, rest))
  op(f, wasm.DROP)
  push(calls, rest)
}

# The start of a loop that counts i up while i < n (or i <= n), both in
# places of their own.
fn count_start(f, i, n, inclusive) {
  open(f, "break", wasm.BLOCK, wasm.NOTHING)
  open(f, "loop", wasm.LOOP, wasm.NOTHING)
  local_get(f, i)
  local_get(f, n)
  if inclusive {
    op(f, wasm.GT)
  } else {
    op(f, wasm.GE)
  }
  br_if_to(f, "break")
}

# Its body and its end: i goes up by `step`.
fn count_end(f, i, step, s) {
  calls = len(f.fr.calls)
  open(f, "continue", wasm.BLOCK, wasm.NOTHING)
  block(f, s.body)
  close(f)
  local_get(f, i)
  i64c(f, step)
  op(f, wasm.ADD)
  local_set(f, i)
  rest_point(f, calls)
  br_to(f, "loop", s.line)
  close(f)
  close(f)
}

fn repeat_loop(f, s) {
  n = temp(f)
  i = temp(f)
  expr(f, s.count)
  if not f.raw {
    rt(f, "core.op_count", s.count.line)
  }
  local_set(f, n)
  i64c(f, 0)
  local_set(f, i)
  b = loop_start(f)
  count_start(f, i, n, false)
  end_round(f, s)
  count_end(f, i, 1, s)
  loop_end(f, b)
  end_round(f, s)
}

# Where the next round of a loop starts, and after the loop: the functions made
# in the round before keep its variables (names.keep_rounds).
fn end_round(f, s) {
  if not f.raw {
    for v in values(s.rounds.vars) {
      if not v.dropped {
        load_cell(f, v)
        call_rt(f, "core.cell_apart")
        op(f, wasm.DROP)
      }
    }
  }
}

# Whether an end of a range is a number for sure.
fn is_sure_number(f, e) {
  return simple(f, e).k == "int"
}

fn for_loop(f, s) {
  it = s.iter
  i = temp(f)
  n = temp(f)
  if it.k == "range" and s.b == nil {
    # for x in a..b: count without making the range.
    expr(f, it.a)
    local_set(f, i)
    expr(f, it.b)
    local_set(f, n)
    step = 1
    days = nil
    if f.c.dates and not f.raw and not (is_sure_number(f, it.a) or is_sure_number(f, it.b)) {
      # It may go from one date to another.
      days = temp(f)
      local_get(f, i)
      local_get(f, n)
      call_rt(f, "core.op_days")
      local_set(f, days)
      step = 2
      for x in [[i, it.a.line], [n, it.b.line]] {
        local_get(f, x[1])
        local_get(f, days)
        rt(f, "core.op_count_from", x[2])
        local_set(f, x[1])
      }
    } else if not f.raw {
      step = 2
      local_get(f, i)
      rt(f, "core.op_int", it.a.line)
      local_set(f, i)
      local_get(f, n)
      rt(f, "core.op_int", it.b.line)
      local_set(f, n)
    }
    b = loop_start(f)
    count_start(f, i, n, it.inclusive)
    end_round(f, s)
    local_get(f, i)
    if days != nil {
      local_get(f, days)
      call_rt(f, "core.op_counted")
    }
    loop_var(f, s.a, s.line)
    count_end(f, i, step, s)
    loop_end(f, b)
    end_round(f, s)
    return nil
  }
  if f.raw {
    fail("raw mode has for loops over a..b only", f.m.path, s.line)
  }
  # The items are a list that only this loop has. i is the address of the
  # next item, and n that of the end. For two names, there are two items
  # each time.
  items = temp(f)
  expr(f, it)
  step = 8
  if s.b == nil {
    rt(f, "core.op_iter", it.line)
  } else {
    rt(f, "core.op_iter_pairs", it.line)
    step = 16
  }
  local_tee(f, items)
  call_rt(f, "core.list_start")
  local_set(f, i)
  local_get(f, items)
  call_rt(f, "core.list_end")
  local_set(f, n)
  b = loop_start(f)
  count_start(f, i, n, false)
  end_round(f, s)
  local_get(f, i)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD, 3, 0)
  loop_var(f, s.a, s.line)
  if s.b != nil {
    local_get(f, i)
    op(f, wasm.WRAP)
    memory_at(f, wasm.LOAD, 3, 8)
    loop_var(f, s.b, s.line)
  }
  count_end(f, i, step, s)
  loop_end(f, b)
  end_round(f, s)
  if f.c.matrices {
    # The loop needs the list up to here: matrix.os looks for matrices that
    # nothing has any more, and does not see what only i and n lead to.
    local_get(f, items)
    op(f, wasm.DROP)
  }
}

fn loop_var(f, name, line) {
  if f.raw {
    set_raw(f, name, "i", line)
  } else {
    give(f, name, false)
  }
}

fn import_stmt(f, s) {
  target = f.c.modules[f.m.links[s.alias]]
  if f.raw {
    return nil
  }
  target = f.c.modules[s.module]
  if target.raw {
    # The runtime: the program starts it.
    i64c(f, NIL)
    give(f, s.alias, false)
    return nil
  }
  # 1: it is running now, so it imports itself, through other files or not.
  global_get(f, target.state)
  i64c(f, 1)
  op(f, wasm.EQ)
  open(f, "if", wasm.IF, wasm.NOTHING)
  stop(f, "core.rt_circular", s.path, s.line)
  close(f)
  call(f, target.init)
  op(f, wasm.DROP)
  # Its functions note their own lines.
  f.now = 0
  if target.as_map {
    global_get(f, target.as_value)
  } else {
    i64c(f, NIL)
  }
  give(f, s.alias, false)
}

# fn in a function or an if. A function that is ready from the start needs
# nothing here, unless its name has got another meaning since.
fn fn_stmt(f, s) {
  v = f.scope.names[s.name]
  again = len(v.defs) > 1 or v.lets or v.others or v.changed or len(v.imports) > 0
  if s.hoisted and not again {
    return nil
  }
  if s.scope.refs {
    note_use(f)
  }
  function_value(f, s)
  give(f, s.name, false)
}

# Raw mode: a variable of another file.
fn raw_elsewhere(f, t, s) {
  if t.k == "field" and s.op == nil and t.a.k == "name" and has(f.m.links, t.a.name) {
    other = f.c.modules[f.m.links[t.a.name]]
    if has(other.vars, t.name) {
      raw_as(f, s.value, "i")
      global_set(f, global(f.c, other.vars[t.name]))
      return nil
    }
  }
  fail("raw mode gives values to names only", f.m.path, s.line)
}

# What is changed in x.name[1] = … and push(x.name, …) is a value that x has.
# A column of a list is none: that is a new list, which nobody would see again.
fn to_change(e) {
  if e.k == "field" or e.k == "index" {
    e.own = true
  }
  return e
}

fn assign(f, s) {
  t = s.target
  if f.raw {
    if t.k != "name" {
      raw_elsewhere(f, t, s)
    } else if s.op == nil {
      raw_value(f, t.name, s.value, s.line)
    } else {
      type = raw_type(f, t)
      get_raw(f, t.name, s.line)
      raw_as(f, s.value, type)
      raw_binary(f, s.op, type, s.line)
      set_raw(f, t.name, type, s.line)
    }
  } else if t.k == "name" {
    if s.op == nil {
      expr(f, s.value)
    } else {
      v = keep(f, s.value)
      operation(f, s.op, keep(f, t), v, reusable(f, nil, s.value), s.line)
    }
    assign_name(f, t.name, t.line)
  } else if t.k == "index" {
    a = items_of(f, to_change(t.a))
    i = keep(f, t.i)
    v = keep(f, s.value)
    if s.op != nil {
      read_from(f, a, i, t.line, true)
      old = temp(f)
      local_set(f, old)
      operation(f, s.op, held(old, t.line), v, reusable(f, nil, s.value), s.line)
      v = held(temp(f), s.line)
      local_set(f, v.place)
    }
    set_in(f, a, i, v, t.line)
  } else {
    # a.name = value
    own_field = field_of_self(f, t)
    if s.op == nil {
      expr(f, t.a)
      if own_field != nil and not own_field.constant {
        op(f, wasm.WRAP)
        expr(f, s.value)
        memory_at(f, wasm.STORE, 3, FIELDS + 8 * (own_field.at - 1))
        return nil
      }
      text_const(f, t.name)
      expr(f, s.value)
      if has(f.c.members, t.name) {
        i64c(f, f.c.members[t.name].number)
        rt(f, "core.op_set_member", t.line)
      } else {
        rt(f, "core.op_set_field", t.line)
      }
      op(f, wasm.DROP)
      return nil
    }
    # Where the field's value is, for reading it and for the new one.
    a = keep(f, t.a)
    v = keep(f, s.value)
    expr(f, a)
    if own_field != nil and not own_field.constant {
      i64c(f, FIELDS + 8 * (own_field.at - 1))
      op(f, wasm.ADD)
    } else {
      text_const(f, t.name)
      if has(f.c.members, t.name) {
        i64c(f, f.c.members[t.name].number)
        rt(f, "core.op_member_place", t.line)
      } else {
        rt(f, "core.op_field_place", t.line)
      }
    }
    place = temp(f)
    local_set(f, place)
    old = temp(f)
    local_get(f, place)
    op(f, wasm.WRAP)
    memory_at(f, wasm.LOAD, 3, 0)
    local_set(f, old)
    local_get(f, place)
    op(f, wasm.WRAP)
    operation(f, s.op, held(old, t.line), v, reusable(f, nil, s.value), s.line)
    memory_at(f, wasm.STORE, 3, 0)
  }
}

# ---------------------------------------------------------------- variables

# The value of a variable, or MISSING.
fn load_var(f, v) {
  if names.always_function(v) {
    i64c(f, fn_object(f.c, v.defs[1].fr))
  } else if v.boxed {
    load_cell(f, v)
    op(f, wasm.WRAP)
    memory_at(f, wasm.LOAD, 3, 8)
  } else if v.place != nil {
    global_get(f, v.place)
  } else {
    local_get(f, f.places[v.id])
  }
}

# The cell that a variable is in: this function has it, or the file.
fn load_cell(f, v) {
  if has(f.places, v.id) {
    local_get(f, f.places[v.id])
  } else {
    global_get(f, v.place)
  }
}

fn store_var(f, v) {
  if v.place != nil and not v.boxed {
    global_set(f, v.place)
  } else if v.boxed {
    p = spare(f)
    local_set(f, p)
    load_cell(f, v)
    op(f, wasm.WRAP)
    local_get(f, p)
    memory_at(f, wasm.STORE, 3, 8)
  } else {
    local_set(f, f.places[v.id])
  }
}

# Notes whether what v has now is a constant (let).
fn set_flag(f, v, constant) {
  n = 0
  if constant {
    n = 1
  }
  if v.flag != nil {
    i64c(f, n)
    global_set(f, v.flag)
  } else if v.boxed {
    local_get(f, f.places[v.id])
    op(f, wasm.WRAP)
    i32c(f, n)
    memory_at(f, wasm.I32_STORE, 2, 4)
  } else {
    i64c(f, n)
    local_set(f, f.flags[v.id])
  }
}

fn load_flag(f, v) {
  if v.flag != nil {
    global_get(f, v.flag)
    op(f, wasm.WRAP)
  } else if v.boxed {
    local_get(f, f.places[v.id])
    op(f, wasm.WRAP)
    memory_at(f, wasm.I32_LOAD, 2, 4)
  } else {
    local_get(f, f.flags[v.id])
    op(f, wasm.WRAP)
  }
}

# Gives this function's own variable the value on the stack (let, var, for,
# fn, import).
fn give(f, name, constant) {
  v = names.given(f.scope, name)
  store_var(f, v)
  if v.flagged {
    set_flag(f, v, constant)
  }
  mark(f, v)
}

# Gives v, which has a value, the one on the stack: an error when v is a
# constant.
fn change_var(f, v, line) {
  if v.flagged {
    load_flag(f, v)
    open(f, "if", wasm.IF, wasm.NOTHING)
    stop(f, "core.rt_constant", v.name, line)
    close(f)
  } else if v.lets {
    stop(f, "core.rt_constant", v.name, line)
  }
  store_var(f, v)
}

# An error about a name: the program stops here.
fn stop(f, name, about, line) {
  now = f.now
  at(f, line)
  text_const(f, about)
  call_rt(f, name)
  op(f, wasm.DROP)
  f.now = now
}

# The variables that a name may mean here, the nearest first, up to one that
# surely has a value (then `sure`).
fn candidates(f, name) {
  found = []
  s = f.scope
  while s != nil {
    if has(s.names, name) {
      v = s.names[name]
      known = is_sure(f, v)
      # The value of a parameter that is not given can use the parameters
      # before it, but nothing else of the function's own.
      hidden = v.dropped or (f.early and s.id == f.scope.id and not (known and v.param))
      if not hidden {
        push(found, v)
        if known {
          return {vars: found, sure: true}
        }
      }
    }
    s = s.parent
  }
  return {vars: found, sure: false}
}

# The value a name has here. `want` is what for: "value", "fn" for a call,
# "any" when having no value (MISSING) is no error, or "own" when besides no
# built-in function can be meant.
fn get_name(f, name, line, want) {
  read_name(f, name, candidates(f, name), 1, line, want)
}

fn read_name(f, name, ch, i, line, want) {
  if i > len(ch.vars) {
    if want != "own" and has_built_in(f.c, english(f.m, name)) {
      i64c(f, builtin_object(f.c, english(f.m, name)))
    } else if want in ["any", "own"] {
      i64c(f, MISSING)
    } else {
      now = f.now
      at(f, line)
      text_const(f, name)
      if want == "fn" {
        call_rt(f, "core.rt_no_method")
      } else {
        call_rt(f, "core.rt_undefined")
      }
      f.now = now
    }
    return nil
  }
  v = ch.vars[i]
  if len(v.defs) > 0 and v.scope == f.scope.id {
    note_use(f)
  }
  load_var(f, v)
  if i == len(ch.vars) and ch.sure {
    return nil
  }
  # Look whether it has a value yet.
  v.checked = true
  p = spare(f)
  local_tee(f, p)
  i64c(f, MISSING)
  op(f, wasm.NE)
  open(f, "if", wasm.IF, wasm.I64)
  local_get(f, p)
  op(f, wasm.ELSE)
  read_name(f, name, ch, i + 1, line, want)
  close(f)
  if len(ch.vars) == 1 and not (want in ["any", "own"] or has_built_in(f.c, english(f.m, name))) {
    mark(f, v)
  }
}

# name = the value on the stack: for the nearest variable that has a value,
# or else for this function's own.
fn assign_name(f, name, line) {
  ch = candidates(f, name)
  if len(ch.vars) == 0 {
    # It has no value here, so the program has already stopped.
    op(f, wasm.DROP)
    return nil
  }
  v = ch.vars[1]
  if ch.sure and len(ch.vars) == 1 {
    change_var(f, v, line)
    return nil
  }
  mine = names.given(f.scope, name)
  only_mine = len(ch.vars) == 1 and mine != nil and v.id == mine.id
  if only_mine and not v.lets {
    store_var(f, v)
    mark(f, v)
    return nil
  }
  p = temp(f)
  local_set(f, p)
  assign_to(f, name, ch, 1, p, line)
  if only_mine {
    mark(f, v)
  }
}

fn assign_to(f, name, ch, i, p, line) {
  if i > len(ch.vars) {
    v = names.given(f.scope, name)
    if v != nil and not v.dropped {
      local_get(f, p)
      store_var(f, v)
      if v.flagged {
        set_flag(f, v, false)
      }
    }
    return nil
  }
  v = ch.vars[i]
  if i == len(ch.vars) and ch.sure {
    local_get(f, p)
    change_var(f, v, line)
    return nil
  }
  v.checked = true
  load_var(f, v)
  i64c(f, MISSING)
  op(f, wasm.NE)
  open(f, "if", wasm.IF, wasm.NOTHING)
  local_get(f, p)
  change_var(f, v, line)
  op(f, wasm.ELSE)
  assign_to(f, name, ch, i + 1, p, line)
  close(f)
}

# The value of a function defined here: with the boxes of the variables
# around it that it uses.
fn function_value(f, d) {
  taken = names.cells(d.scope)
  if len(taken) == 0 {
    i64c(f, fn_object(f.c, d.fr))
    return nil
  }
  p = spare(f)
  i64c(f, len(taken))
  i64c(f, fn_info(f.c, d.fr))
  call_rt(f, "core.closure_new")
  local_set(f, p)
  for i, v in taken {
    local_get(f, p)
    op(f, wasm.WRAP)
    load_cell(f, v)
    memory_at(f, wasm.STORE, 3, 8 + 8 * i)
    if has(d.scope.keeps, v.id) {
      load_cell(f, v)
      local_get(f, p)
      i64c(f, 8 + 8 * i)
      op(f, wasm.ADD)
      call_rt(f, "core.cell_lend")
      op(f, wasm.DROP)
    }
  }
  local_get(f, p)
}

# The file that an expression always means (the name of an import), or nil.
fn file_here(f, e) {
  if e.k != "name" {
    return nil
  }
  v = names.find(f.scope, e.name)
  if v == nil or not v.fixed or len(v.imports) == 0 {
    return nil
  }
  target = f.c.modules[v.imports[1].module]
  if target.as_map {
    return nil
  }
  if not is_sure(f, v) {
    v.checked = true
    load_var(f, v)
    i64c(f, MISSING)
    op(f, wasm.EQ)
    open(f, "if", wasm.IF, wasm.NOTHING)
    stop(f, "core.rt_undefined", e.name, e.line)
    close(f)
    mark(f, v)
  }
  return target
}

# ---------------------------------------------------------------- conditions

# A condition: leaves a 32-bit 1 (true) or 0 (false).
fn cond(f, e) {
  if f.raw {
    raw_cond(f, e)
    return nil
  }
  used = f.used
  if e.k == "cmp" {
    x = keep(f, e.a)
    compare(f, e.op, x, keep(f, e.b), e.line)
  } else if e.k == "chain" {
    chain(f, e, 1, keep(f, e.items[1]))
  } else if e.k == "not" {
    cond(f, e.a)
    op(f, wasm.I32_EQZ)
  } else if e.k == "and" {
    cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I32)
    b = split_ways(f)
    cond(f, e.b)
    op(f, wasm.ELSE)
    next_way(f, b)
    i32c(f, 0)
    close(f)
    join_ways(f, b)
  } else if e.k == "or" {
    cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I32)
    b = split_ways(f)
    i32c(f, 1)
    op(f, wasm.ELSE)
    next_way(f, b)
    cond(f, e.b)
    close(f)
    join_ways(f, b)
  } else if e.k == "bool" {
    if e.v {
      i32c(f, 1)
    } else {
      i32c(f, 0)
    }
  } else {
    # true is 1; false and nil are 0; anything else is an error.
    x = keep(f, e)
    open(f, "done", wasm.BLOCK, wasm.I32)
    i32c(f, 1)
    expr(f, x)
    i64c(f, TRUE)
    op(f, wasm.EQ)
    br_if_to(f, "done")
    op(f, wasm.DROP)
    i32c(f, 0)
    expr(f, x)
    i64c(f, bit_not(FALSE))
    op(f, wasm.AND)
    op(f, wasm.EQZ)
    br_if_to(f, "done")
    op(f, wasm.DROP)
    rarely(f, "core.op_truth", [x], e.line)
    op(f, wasm.WRAP)
    close(f)
  }
  f.used = used
}

# Whether an expression can only be true or false.
fn gives_truth(e) {
  return e.k in ["bool", "cmp", "chain", "not", "and", "or"]
}

# The value of a condition: true or false.
fn truth(f, e) {
  expr(f, e)
  if not gives_truth(e) {
    rt(f, "core.op_bool", e.line)
  }
}

# true or false as a value, from a condition.
fn truth_of(f, e, if_true, if_false) {
  i64c(f, if_true)
  i64c(f, if_false)
  cond(f, e)
  op(f, wasm.SELECT)
}

# a < b < c: each part is worked out once, and only as far as needed. This
# makes the comparison number i and those after it; `left` is its left side.
fn chain(f, e, i, left) {
  right = keep(f, e.items[i + 1])
  compare(f, e.ops[i], left, right, e.line)
  if i == len(e.ops) {
    return nil
  }
  open(f, "if", wasm.IF, wasm.I32)
  b = split_ways(f)
  chain(f, e, i + 1, right)
  op(f, wasm.ELSE)
  next_way(f, b)
  i32c(f, 0)
  close(f)
  join_ways(f, b)
}

fn raw_cond(f, e) {
  if e.k == "cmp" and has(tables.RAW_COMPARE, e.op) {
    type = common_type(f, e.a, e.b)
    raw_as(f, e.a, type)
    raw_as(f, e.b, type)
    if type == "i" {
      op(f, tables.RAW_COMPARE[e.op])

    } else if type == "f" {
      op(f, tables.RAW_FLOAT_COMPARE[e.op])
    } else {
      fail("raw mode: vectors cannot be compared like this", f.m.path, e.line)
    }
  } else if e.k == "not" {
    raw_cond(f, e.a)
    op(f, wasm.I32_EQZ)
  } else if e.k == "and" {
    raw_cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I32)
    raw_cond(f, e.b)
    op(f, wasm.ELSE)
    i32c(f, 0)
    close(f)
  } else if e.k == "or" {
    raw_cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I32)
    i32c(f, 1)
    op(f, wasm.ELSE)
    raw_cond(f, e.b)
    close(f)
  } else if e.k == "bool" {
    if e.v {
      i32c(f, 1)
    } else {
      i32c(f, 0)
    }
  } else if raw_test(f, e) != nil {
    raw_args(f, e.args)
    op(f, raw_test(f, e))
  } else {
    fr = raw_function(f, e)
    if fr != nil {
      used = f.used
      call_raw(f, fr, e.args, e.line, true)
      f.used = used
    } else {
      raw_as(f, e, "i")
      nonzero(f)
    }
  }
}

# Whether a comparison of numbers that are known before the program runs
# holds, or nil when it is anything else.
fn known_cond(f, e) {
  if e.k != "cmp" {
    return nil
  }
  a = constant(f.m, e.a)
  b = constant(f.m, e.b)
  if a == nil or b == nil {
    return nil
  }
  if e.op == "==" {
    return a == b
  }
  if e.op == "<" {
    return a < b
  }
  if e.op == ">" {
    return a > b
  }
  return nil
}

# The instruction of a call like below(a, b), or nil for other expressions.
fn raw_test(f, e) {
  if e.k == "call" and e.f.k == "name" {
    return get(tables.RAW_TESTS, e.f.name)
  }
  return nil
}

fn nonzero(f) {
  i64c(f, 0)
  op(f, wasm.NE)
}

# ---------------------------------------------------------------- expressions

# An expression: leaves its value (one 64-bit number).
fn expr(f, e) {
  used = f.used
  expr_with(f, e)
  # Once the value is there, the places used on the way are free.
  f.used = used
}

fn expr_with(f, e) {
  k = e.k
  if k == "name" {
    if f.raw {
      get_raw(f, e.name, e.line)
    } else {
      get_name(f, e.name, e.line, "value")
    }
  } else if k == "held" {
    local_get(f, e.place)
  } else if k == "int" {
    if f.raw {
      i64c(f, e.v)
    } else if e.v >= MIN_SMALL and e.v <= MAX_SMALL {
      int_const(f, e.v)
    } else {
      i64c(f, big_addr(f.c, e.v))
    }
  } else if k == "text" {
    text_const(f, e.v)
  } else if k == "bool" {
    bool_const(f, e.v)
  } else if k == "nil" {
    i64c(f, NIL)
  } else if k == "num" {
    if f.raw {
      float_const(f, e.n, e.d)
    } else {
      i64c(f, fraction_addr(f.c, e.n, e.d))
    }
  } else if k == "amount" {
    i64c(f, amount_addr(f.c, e))
  } else if k == "date" {
    i64c(f, date_addr(f.c, e.v))
  } else if f.raw {
    raw_expr(f, e)
  } else if k == "call" {
    call_expr(f, e)
  } else if k == "method" {
    method(f, e)
  } else if k == "field" {
    field(f, e)
  } else if k == "index" {
    a = items_of(f, e.a)
    read_from(f, a, keep(f, e.i), e.line, has(e, "own"))
  } else if k == "bin" {
    known = simple(f, e)
    if known.k == "int" {
      expr(f, known)
    } else if e.op == "@" {
      product_of(f, e)
    } else {
      x = keep(f, e.a)
      operation(f, e.op, x, keep(f, e.b), reusable(f, e.a, e.b), e.line)
    }
  } else if k == "cmp" or k == "chain" {
    truth_of(f, e, TRUE, FALSE)
  } else if k == "and" {
    cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I64)
    b = split_ways(f)
    truth(f, e.b)
    op(f, wasm.ELSE)
    next_way(f, b)
    i64c(f, FALSE)
    close(f)
    join_ways(f, b)
  } else if k == "or" {
    cond(f, e.a)
    open(f, "if", wasm.IF, wasm.I64)
    b = split_ways(f)
    i64c(f, TRUE)
    op(f, wasm.ELSE)
    next_way(f, b)
    truth(f, e.b)
    close(f)
    join_ways(f, b)
  } else if k == "not" {
    truth_of(f, e.a, FALSE, TRUE)
  } else if k == "neg" {
    known = simple(f, e)
    if known.k in ["int", "num", "amount"] {
      expr(f, known)
    } else {
      negative(f, keep(f, e.a), reusable(f, e.a, nil), e.line)
    }
  } else if k == "convert" {
    # The unit is that of an amount: 1 km for x -> km.
    expr(f, e.a)
    expr(f, {k: "amount", line: e.line, number: {k: "int", v: 1}, unit: e.unit})
    rt(f, "amounts.convert", e.line)
  } else if k == "match" {
    match_expr(f, e)
  } else if k == "if" {
    value_of(f, [e])
  } else if k == "percent" {
    expr(f, e.a)
    rt(f, "amounts.percent", e.line)
  } else if k == "interp" {
    interp(f, e)
  } else if k == "list" {
    list_of(f, e.items)
  } else if k == "map" {
    map_of(f, e)
  } else if k == "range" {
    range(f, e)
  } else if k == "lambda" {
    lambda(f, e)
  } else {
    refuse(f.c, f.m, e.line, nil, "the compiler cannot compile '\{}' yet", [k])
  }
}

fn bool_const(f, v) {
  if f.raw {
    if v {
      i64c(f, 1)
    } else {
      i64c(f, 0)
    }
  } else if v {
    i64c(f, TRUE)
  } else {
    i64c(f, FALSE)
  }
}

# Works out an expression now and keeps its value until the end of the
# expression or statement it is part of: what this returns stands for the
# value.
fn keep(f, e) {
  e = simple(f, e)
  if e.k in ["held", "int", "num", "amount", "date", "text", "bool", "nil"] {
    return e
  }
  place = own_place(f, e)
  if place == nil {
    expr(f, e)
    place = temp(f)
    local_set(f, place)
  }
  return held(place, e.line)
}

fn held(place, line) {
  return {k: "held", line: line, place: place, type: "i"}
}

# The place of a variable that only this function uses and that surely has a
# value. Nothing can change it while an expression is worked out.
fn own_place(f, e) {
  if e.k != "name" {
    return nil
  }
  v = names.find(f.scope, e.name)
  if v == nil or v.scope != f.scope.id or v.boxed or len(v.defs) > 0 {
    return nil
  }
  if f.early or v.dropped or has(f.scope.midway, e.name) or not is_sure(f, v) {
    return nil
  }
  return get(f.places, v.id)
}

# An expression whose value is known now, written as that value: a constant
# (let N = 5), or arithmetic on known numbers. Others as they are.
fn simple(f, e) {
  k = e.k
  value = nil
  if k == "name" {
    v = names.find(f.scope, e.name)
    if v != nil and v.value != nil and not f.early and is_sure(f, v) {
      value = v.value
    }
  } else if k == "field" {
    if e.a.k == "name" {
      v = names.find(f.scope, e.a.name)
      if v != nil and v.fixed and len(v.imports) > 0 and is_sure(f, v) {
        target = f.c.modules[v.imports[1].module]
        if not target.as_map and not target.raw {
          value = target.scope.names[e.name].value
        }
      }
    }
  } else if k == "neg" {
    value = less_than_none(simple(f, e.a))
  } else if k == "bin" {
    a = simple(f, e.a)
    if a.k == "int" {
      b = simple(f, e.b)
      if b.k == "int" {
        value = worked_out(e.op, a.v, b.v)
      }
    }
  }
  if value == nil {
    return e
  }
  if value.k == "num" {
    return {k: "num", line: e.line, n: value.n, d: value.d}
  }
  if value.k == "amount" {
    return {k: "amount", line: e.line, number: value.number, unit: value.unit}
  }
  return {k: value.k, line: e.line, v: get(value, "v")}
}

# -x for a number x that is known now, or nil.
fn less_than_none(x) {
  if x.k == "int" {
    return {k: "int", v: -x.v}
  }
  if x.k == "num" {
    return {k: "num", n: -x.n, d: x.d}
  }
  if x.k == "amount" {
    return {k: "amount", number: less_than_none(x.number), unit: x.unit}
  }
  return nil
}

fn worked_out(operator, a, b) {
  if operator == "+" {
    return {k: "int", v: a + b}
  }
  if operator == "-" {
    return {k: "int", v: a - b}
  }
  if operator == "*" {
    return {k: "int", v: a * b}
  }
  return nil
}

fn keep_all(f, items) {
  kept = []
  for e in items {
    push(kept, keep(f, e))
  }
  return kept
}

# "…{x}…": each value is added to the text as soon as it is known.
fn interp(f, e) {
  call_rt(f, "core.interp_new")
  for part in e.parts {
    if has(part, "lit") {
      text_const(f, part.lit)
    } else {
      expr(f, part.code)
    }
    call_rt(f, "core.interp_add")
  }
  call_rt(f, "core.interp_done")
}

fn range(f, e) {
  if e.a.line == e.line and e.b.line == e.line {
    expr(f, e.a)
    expr(f, e.b)
  } else {
    a = keep(f, e.a)
    b = keep(f, e.b)
    expr(f, a)
    rt(f, "core.op_end", a.line)
    expr(f, b)
    rt(f, "core.op_end", b.line)
  }
  if e.inclusive {
    rt(f, "core.op_range", e.line)
  } else {
    rt(f, "core.op_range_below", e.line)
  }
}

fn lambda(f, e) {
  c = f.c
  c.lambdas += 1
  e.fr = add_function(c, f.fr.name + ".(fn " + c.lambdas + ")", len(e.params), f.m, e)
  e.fr.base = all_sure(f)
  if e.scope.refs {
    note_use(f)
  }
  function_value(f, e)
}

# ---------------------------------------------------------------- numbers, right here

# Numbers that are kept as 2n + 1 are added, compared and so on by the
# machine's own instructions, without a call. Everything else is left to the
# runtime, whose functions take any values: large numbers, results that do
# not fit, text, lists, and errors. x, y and so on are kept (see keep).
#
#   block done
#     block slow
#       (leave it if this is not the usual case) … the result, and leave done
#     end
#     (the runtime does it)
#   end

fn fast_start(f, type) {
  open(f, "done", wasm.BLOCK, type)
  open(f, "slow", wasm.BLOCK, wasm.NOTHING)
}

# Ends the usual case, whose result is ready, and starts the other one.
fn fast_end(f) {
  br_to(f, "done", 0)
  close(f)
}

# A call of the runtime in a branch that seldom runs.
fn rarely(f, name, items, line) {
  if f.c.native {
    op(f, native.RARE)
  }
  now = f.now
  push_args(f, items)
  rt(f, name, line)
  if f.now != now {
    f.now = 0
  }
}

# Whether a value may be a number, from the way it is written.
fn maybe_number(e) {
  return e.k in ["held", "int"]
}

fn is_int(e) {
  return e.k == "int" and e.v >= MIN_SMALL and e.v <= MAX_SMALL
}

# Leaves the usual case unless x and y are both kept as 2n + 1.
fn both_small(f, x, y) {
  small_bit(f, x, y)
  op(f, wasm.I32_EQZ)
  br_if_to(f, "slow")
}

# Leaves a 32-bit 1 if x and y are both kept as 2n + 1, or 0.
fn small_bit(f, x, y) {
  if x.k == "int" {
    expr(f, y)
  } else {
    expr(f, x)
    if y.k != "int" {
      expr(f, y)
      op(f, wasm.AND)
    }
  }
  op(f, wasm.WRAP)
  i32c(f, 1)
  op(f, wasm.I32_AND)
}

# x + y, x - y and so on: leaves the result. If x or y is a matrix that
# nothing else needs, `again` says so (see below).
fn operation(f, operator, x, y, again, line) {
  name = tables.BINARY[operator]
  items = [x, y]
  if again > 0 and has(tables.AGAIN, operator) {
    name = tables.AGAIN[operator]
    push(items, {k: "int", v: again, line: line})
  }
  usual = f.often and maybe_number(x) and maybe_number(y)
  if x.k == "int" and not is_int(x) or y.k == "int" and not is_int(y) {
    usual = false
  }
  if usual {
    if operator == "^" {
      usual = y.k == "int" and y.v == 2
    } else if operator == "/" or operator == "mod" {
      usual = not (y.k == "int" and y.v < 1)
    }
  }
  if not usual {
    push_args(f, items)
    rt(f, name, line)
    return nil
  }
  used = f.used
  fast_start(f, wasm.I64)
  both_small(f, x, y)
  if operator == "+" {
    plus(f, x, y)
  } else if operator == "-" {
    minus(f, x, y)
  } else if operator == "*" {
    times(f, x, y)
  } else if operator == "^" {
    times(f, x, x)
  } else if operator == "/" {
    divided(f, x, y)
  } else {
    remainder(f, x, y)
  }
  fast_end(f)
  rarely(f, name, items, line)
  close(f)
  f.used = used
}

# In a program that uses matrices: 1 if the value of a is the result of an
# operation, so that nothing else has it, 2 for b, 3 for both, and 0 for
# none. If it is a matrix, the next result can take its place.
fn reusable(f, a, b) {
  found = 0
  if f.c.matrices {
    if is_new(f, a) {
      found = 1
    }
    if is_new(f, b) {
      found += 2
    }
  }
  return found
}

fn is_new(f, e) {
  if e == nil {
    return false
  }
  if e.k == "call" and e.f.k == "name" and english(f.m, e.f.name) in tables.MAKE_NEW {
    return is_builtin(f, e.f.name)
  }
  return e.k == "bin" or e.k == "neg"
}

# Whether a name is that of the built-in function here.
fn is_builtin(f, name) {
  found = known_function(f, name)
  return found != nil and found.def == nil
}

# a @ b. For transpose(a) and transpose(b) no matrix is made. The number
# has 1 for the first and 2 for the second of them, and 4 and 8 if nothing
# else needs a or b.
fn product_of(f, e) {
  turned = 0
  items = []
  for i, x in [e.a, e.b] {
    if x.k == "call" and x.f.k == "name" and english(f.m, x.f.name) == "transpose" {
      if len(x.args) == 1 and len(x.names) == 0 and is_builtin(f, x.f.name) {
        turned += i
        x = x.args[1]
      }
    }
    if is_new(f, x) {
      turned += 4 * i
    }
    push(items, keep(f, x))
  }
  push(items, {k: "int", v: turned, line: e.line})
  push_args(f, items)
  rt(f, "matrix.op_product", e.line)
}

# In machine code: arithmetic that leaves the usual case when the result
# does not fit.
fn or_slow(f, opcode) {
  d = 0
  i = len(f.frames)
  while f.frames[i] != "slow" {
    d += 1
    i -= 1
  }
  op_u(f, opcode, d)
}

# The value on the stack plus a known number.
fn add_known(f, n) {
  i64c(f, n)
  op(f, wasm.ADD)
}

fn plus(f, x, y) {
  if x.k == "int" {
    plus_known(f, y, x.v)
  } else if y.k == "int" {
    plus_known(f, x, y.v)
  } else if f.c.native {
    # 2a + 1 and 2b + 1: the result is 2(a + b) + 1.
    expr(f, x)
    add_known(f, -1)
    expr(f, y)
    or_slow(f, native.ADD_OR_LEAVE)
  } else {
    r = temp(f)
    expr(f, x)
    expr(f, y)
    op(f, wasm.ADD)
    i64c(f, -1)
    op(f, wasm.ADD)
    local_tee(f, r)
    # It did not fit when its sign is neither x's nor y's.
    expr(f, x)
    op(f, wasm.XOR)
    local_get(f, r)
    expr(f, y)
    op(f, wasm.XOR)
    op(f, wasm.AND)
    leave_if_negative(f)
    local_get(f, r)
  }
}

fn leave_if_negative(f) {
  i64c(f, 0)
  op(f, wasm.LT)
  br_if_to(f, "slow")
}

# x + n, for a known number n.
fn plus_known(f, x, n) {
  expr(f, x)
  if n == 0 {
    return nil
  }
  if f.c.native {
    i64c(f, 2 * n)
    or_slow(f, native.ADD_OR_LEAVE)
    return nil
  }
  r = temp(f)
  i64c(f, 2 * n)
  op(f, wasm.ADD)
  local_tee(f, r)
  expr(f, x)
  if n > 0 {
    op(f, wasm.LT)
  } else {
    op(f, wasm.GT)
  }
  br_if_to(f, "slow")
  local_get(f, r)
}

fn minus(f, x, y) {
  if y.k == "int" and y.v > MIN_SMALL {
    plus_known(f, x, -y.v)
    return nil
  }
  if f.c.native {
    expr(f, x)
    expr(f, y)
    or_slow(f, native.SUB_OR_LEAVE)
    add_known(f, 1)
    return nil
  }
  r = temp(f)
  expr(f, x)
  expr(f, y)
  op(f, wasm.SUB)
  i64c(f, 1)
  op(f, wasm.ADD)
  local_tee(f, r)
  # It did not fit when x and y have different signs, and it has y's.
  expr(f, x)
  op(f, wasm.XOR)
  expr(f, x)
  expr(f, y)
  op(f, wasm.XOR)
  op(f, wasm.AND)
  leave_if_negative(f)
  local_get(f, r)
}

fn times(f, x, y) {
  if x.k == "int" {
    times_known(f, y, x.v)
    return nil
  }
  if y.k == "int" {
    times_known(f, x, y.v)
    return nil
  }
  if f.c.native {
    # 2a * b + 1
    expr(f, x)
    add_known(f, -1)
    plain_number(f, y)
    or_slow(f, native.MUL_OR_LEAVE)
    add_known(f, 1)
    return nil
  }
  # Two numbers of 32 bits: only -2^31 * -2^31 does not fit.
  expr(f, x)
  i64c(f, 4294967296)
  op(f, wasm.ADD)
  expr(f, y)
  i64c(f, 4294967296)
  op(f, wasm.ADD)
  op(f, wasm.OR)
  i64c(f, 8589934592)
  op(f, wasm.GE_U)
  br_if_to(f, "slow")
  r = temp(f)
  expr(f, x)
  i64c(f, -1)
  op(f, wasm.ADD)
  expr(f, y)
  i64c(f, 1)
  op(f, wasm.SHR)
  op(f, wasm.MUL)
  i64c(f, 1)
  op(f, wasm.ADD)
  local_tee(f, r)
  i64c(f, 2 * MIN_SMALL + 1)
  op(f, wasm.EQ)
  br_if_to(f, "slow")
  local_get(f, r)
}

# x * n, for a known number n.
fn times_known(f, x, n) {
  size = n
  if n < 0 {
    size = -n
  }
  if size < 2 {
    if n == -1 {
      minus(f, {k: "int", line: x.line, v: 0}, x)
    } else if n == 0 {
      int_const(f, 0)
    } else {
      expr(f, x)
    }
    return nil
  }
  if f.c.native {
    expr(f, x)
    add_known(f, -1)
    if n == 2 {
      expr(f, x)
      or_slow(f, native.ADD_OR_LEAVE)
    } else {
      i64c(f, n)
      or_slow(f, native.MUL_OR_LEAVE)
      add_known(f, 1)
    }
    return nil
  }
  # x may be from -most to most.
  most = (MAX_SMALL - MAX_SMALL mod size) / size
  expr(f, x)
  i64c(f, 2 * most - 1)
  op(f, wasm.ADD)
  i64c(f, 4 * most)
  op(f, wasm.GT_U)
  br_if_to(f, "slow")
  expr(f, x)
  i64c(f, -1)
  op(f, wasm.ADD)
  i64c(f, n)
  op(f, wasm.MUL)
  i64c(f, 1)
  op(f, wasm.ADD)
}

# The k of 2^k, or nil when n is no power of 2.
fn power_of_2(n) {
  if bit_and(n, n - 1) != 0 {
    return nil
  }
  k = 0
  while n > 1 {
    n = n / 2
    k += 1
  }
  return k
}

# The number that a value stands for.
fn plain_number(f, x) {
  if x.k == "int" {
    i64c(f, x.v)
  } else {
    expr(f, x)
    i64c(f, 1)
    op(f, wasm.SHR)
  }
}

# The number on the stack as a value: 2n + 1.
fn as_value(f) {
  i64c(f, 1)
  op(f, wasm.SHL)
  i64c(f, 1)
  op(f, wasm.OR)
}

# x / y when that is a whole number. A known y is 1 or more.
fn divided(f, x, y) {
  if y.k == "int" {
    k = power_of_2(y.v)
    if k == 0 {
      expr(f, x)
      return nil
    }
    if k != nil {
      expr(f, x)
      i64c(f, 2 * y.v - 1)
      op(f, wasm.AND)
      i64c(f, 1)
      op(f, wasm.NE)
      br_if_to(f, "slow")
      expr(f, x)
      i64c(f, k)
      op(f, wasm.SHR)
      i64c(f, 1)
      op(f, wasm.OR)
      return nil
    }
  } else {
    # Not by 0; and by -1 the result may not fit.
    expr(f, y)
    i64c(f, 1)
    op(f, wasm.ADD)
    i64c(f, 2)
    op(f, wasm.LE_U)
    br_if_to(f, "slow")
  }
  q = temp(f)
  plain_number(f, x)
  plain_number(f, y)
  op(f, wasm.DIV)
  local_tee(f, q)
  plain_number(f, y)
  op(f, wasm.MUL)
  plain_number(f, x)
  op(f, wasm.NE)
  br_if_to(f, "slow")
  local_get(f, q)
  as_value(f)
}

# x mod y, for y of 1 or more; it is never below 0.
fn remainder(f, x, y) {
  if y.k == "int" {
    if power_of_2(y.v) != nil {
      expr(f, x)
      i64c(f, 2 * y.v - 1)
      op(f, wasm.AND)
      return nil
    }
  } else {
    expr(f, y)
    i64c(f, 3)
    op(f, wasm.LT)
    br_if_to(f, "slow")
  }
  r = temp(f)
  plain_number(f, x)
  plain_number(f, y)
  op(f, wasm.REM)
  local_tee(f, r)
  local_get(f, r)
  i64c(f, 63)
  op(f, wasm.SHR)
  plain_number(f, y)
  op(f, wasm.AND)
  op(f, wasm.ADD)
  as_value(f)
}

fn negative(f, x, again, line) {
  name = "core.op_neg"
  items = [x]
  if again > 0 {
    name = "matrix.negate_again"
    push(items, {k: "int", v: again, line: line})
  }
  if not f.often or not maybe_number(x) {
    push_args(f, items)
    rt(f, name, line)
    return nil
  }
  zero = {k: "int", line: line, v: 0}
  fast_start(f, wasm.I64)
  both_small(f, zero, x)
  minus(f, zero, x)
  fast_end(f)
  rarely(f, name, items, line)
  close(f)
}

# x < y and so on: leaves a 32-bit 1 (true) or 0 (false).
fn compare(f, operator, x, y, line) {
  if operator == "==" or operator == "!=" {
    same(f, x, y, line)
    if operator == "!=" {
      op(f, wasm.I32_EQZ)
    }
    return nil
  }
  if operator == "in" or not (f.often and is_plain(x) and is_plain(y)) {
    push_args(f, [x, y])
    rt(f, tables.COMPARE[operator], line)
    i64c(f, TRUE)
    op(f, wasm.EQ)
    return nil
  }
  fast_start(f, wasm.I32)
  both_small(f, x, y)
  expr(f, x)
  expr(f, y)
  op(f, tables.RAW_COMPARE[operator])
  fast_end(f)
  rarely(f, tables.COMPARE[operator], [x, y], line)
  i64c(f, TRUE)
  op(f, wasm.EQ)
  close(f)
}

fn is_plain(e) {
  return e.k == "held" or is_int(e)
}

# x == y. nil, true and false are only equal to themselves, and a small
# number is not equal to any other one.
fn same(f, x, y, line) {
  if only_itself(x) or only_itself(y) {
    expr(f, x)
    expr(f, y)
    op(f, wasm.EQ)
    return nil
  }
  open(f, "done", wasm.BLOCK, wasm.I32)
  i32c(f, 1)
  expr(f, x)
  expr(f, y)
  op(f, wasm.EQ)
  br_if_to(f, "done")
  op(f, wasm.DROP)
  if is_plain(x) and is_plain(y) {
    i32c(f, 0)
    small_bit(f, x, y)
    br_if_to(f, "done")
    op(f, wasm.DROP)
  }
  expr(f, x)
  expr(f, y)
  if f.c.amounts or may_differ_in_kind(x, y) {
    # 5 km == 3 is a mistake, and so is "5" == 5.
    rt(f, "core.op_eq", line)
    i64c(f, TRUE)
    op(f, wasm.EQ)
  } else {
    call_rt(f, "core.equal")
    op(f, wasm.WRAP)
  }
  close(f)
}

fn only_itself(e) {
  return e.k == "nil" or e.k == "bool"
}

# Whether one of these may be a text that looks like the other one, a number.
fn may_differ_in_kind(x, y) {
  return may_look_like_a_number(x) and may_look_like_a_number(y)
}

fn may_look_like_a_number(e) {
  if e.k == "list" or e.k == "map" {
    return false
  }
  if e.k == "text" {
    for c in e.v {
      if c >= "0" and c <= "9" {
        return true
      }
    }
    return false
  }
  return true
}

# ---------------------------------------------------------------- items, right here

# x[i]: leaves the item.
fn read_item(f, x, i, line, own) {
  name = "core.op_index"
  if own {
    name = "core.op_index_own"
  }
  if not f.often or x.k != "held" or not may_be_place(i) {
    push_args(f, [x, i])
    rt(f, name, line)
    return nil
  }
  fast_start(f, wasm.I64)
  item_address(f, x, i)
  memory_at(f, wasm.LOAD, 3, 0)
  fast_end(f)
  rarely(f, name, [x, i], line)
  close(f)
}

# x[i] = v
fn set_item(f, x, i, v, line) {
  if not f.often or x.k != "held" or not may_be_place(i) {
    push_args(f, [x, i, v])
    rt(f, "core.op_set_index", line)
    op(f, wasm.DROP)
    return nil
  }
  fast_start(f, wasm.NOTHING)
  item_address(f, x, i)
  expr(f, v)
  memory_at(f, wasm.STORE, 3, 0)
  fast_end(f)
  rarely(f, "core.op_set_index", [x, i, v], line)
  op(f, wasm.DROP)
  close(f)
}

# Whether a value may be a position counted from the start of a list.
fn may_be_place(i) {
  return i.k == "held" or (is_int(i) and i.v > 0)
}

# In m[i][j] the row m[i] of a matrix needs not be made. So in a program with
# matrices, this gives for e = m[i] {matrix, row, item}: the last is MISSING
# if m is a matrix, and otherwise m[i]. For anything else it gives only the
# value, as `item`.
fn items_of(f, e) {
  if not f.c.matrices or e.k != "index" {
    return {matrix: nil, row: nil, item: keep(f, e)}
  }
  m = keep(f, e.a)
  if m.k != "held" {
    return {matrix: nil, row: nil, item: keep(f, e)}
  }
  i = keep(f, e.i)
  item = temp(f)
  now = f.now
  fast_start(f, wasm.I64)
  leave_unless(f, m, T_MATRIX)
  push_args(f, [m, i])
  rt(f, "matrix.look_at_row", e.line)
  fast_end(f)
  f.now = now
  read_item(f, m, i, e.line, has(e, "own"))
  close(f)
  local_set(f, item)
  f.now = 0
  return {matrix: m, row: i, item: held(item, e.line)}
}

fn read_from(f, a, i, line, own) {
  if a.row == nil {
    read_item(f, a.item, i, line, own)
    return nil
  }
  now = f.now
  is_missing(f, a.item)
  open(f, "if", wasm.IF, wasm.I64)
  push_args(f, [a.matrix, a.row, i])
  rt(f, "matrix.index_two", line)
  op(f, wasm.ELSE)
  f.now = now
  read_item(f, a.item, i, line, own)
  close(f)
  f.now = 0
}

fn set_in(f, a, i, v, line) {
  if a.row == nil {
    set_item(f, a.item, i, v, line)
    return nil
  }
  now = f.now
  is_missing(f, a.item)
  open(f, "if", wasm.IF, wasm.NOTHING)
  push_args(f, [a.matrix, a.row, i, v])
  rt(f, "matrix.set_index_two", line)
  op(f, wasm.DROP)
  op(f, wasm.ELSE)
  f.now = now
  set_item(f, a.item, i, v, line)
  close(f)
  f.now = 0
}

fn is_missing(f, x) {
  expr(f, x)
  i64c(f, MISSING)
  op(f, wasm.EQ)
}

# Goes on after "slow" unless x is an object of this kind.
fn leave_unless(f, x, kind) {
  expr(f, x)
  op(f, wasm.WRAP)
  i32c(f, 3)
  op(f, wasm.I32_AND)
  br_if_to(f, "slow")
  expr(f, x)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD32, 2, 0)
  i64c(f, kind)
  op(f, wasm.NE)
  br_if_to(f, "slow")
}

# The address of x's item i, if x is a list that has one.
fn item_address(f, x, i) {
  # x is an address and i a small number.
  expr(f, x)
  op(f, wasm.WRAP)
  i32c(f, 3)
  op(f, wasm.I32_AND)
  br_if_to(f, "slow")
  if i.k != "int" {
    expr(f, i)
    op(f, wasm.WRAP)
    i32c(f, 1)
    op(f, wasm.I32_AND)
    op(f, wasm.I32_EQZ)
    br_if_to(f, "slow")
  }
  # x is a list.
  expr(f, x)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD32, 2, 0)
  i64c(f, T_LIST)
  op(f, wasm.NE)
  br_if_to(f, "slow")
  # It has more items than there are before this one.
  k = temp(f)
  if i.k == "int" {
    i64c(f, i.v - 1)
  } else {
    expr(f, i)
    i64c(f, -3)
    op(f, wasm.ADD)
    i64c(f, 1)
    op(f, wasm.SHR)
  }
  local_tee(f, k)
  expr(f, x)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD32, 2, 4)
  op(f, wasm.GE_U)
  br_if_to(f, "slow")
  expr(f, x)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD, 3, 16)
  local_get(f, k)
  i64c(f, 3)
  op(f, wasm.SHL)
  op(f, wasm.ADD)
  op(f, wasm.WRAP)
}

# ---------------------------------------------------------------- calls

fn push_args(f, items) {
  for a in items {
    expr(f, a)
  }
}

# The function that a name means here when that is known before the program
# runs: {def: a function of the program} or {ways: a built-in function's}.
# nil when it is not known, or when there is none.
fn known_function(f, name) {
  ch = candidates(f, name)
  if len(ch.vars) == 0 {
    called = name
    name = english(f.m, name)
    if has_built_in(f.c, name) and not has(tables.BUILTINS[name], "value") {
      return {def: nil, ways: ways_of(f.c, name), name: name, called: called}
    }
    return nil
  }
  v = ch.vars[1]
  if not names.always_function(v) {
    return nil
  }
  if v.scope == f.scope.id {
    note_use(f)
  }
  return {def: v.defs[1], ways: nil, name: name}
}

# Whether a function can take n arguments, the last ones given by name. When
# it cannot, the call is made as if the function was not known: the program
# stops there with a message, once the arguments are worked out.
fn fits(f, found, n, given) {
  if found == nil {
    return false
  }
  if found.def != nil {
    return match_args(found.def, n, given) != nil
  }
  n = n - len(given)
  if not has(found.ways, str(n)) and not has(found.ways, "any") {
    return false
  }
  return len(given) == 0 or f.c.windows and found.name in tables.DESIGNED
}

# Which argument each parameter gets, or 0 for its default value. nil when
# the arguments do not fit.
fn match_args(def, n, given) {
  most = len(def.params)
  plain = n - len(given)
  if plain > most {
    return nil
  }
  which = []
  for i in 1..most {
    if i <= plain {
      push(which, i)
    } else {
      push(which, 0)
    }
  }
  for i, g in given {
    j = index_of(def.params, g.name)
    if j == nil {
      return nil
    }
    if which[j] != 0 {
      return nil
    }
    which[j] = plain + i
  }
  for i, d in def.defaults {
    if d == nil and which[i] == 0 {
      return nil
    }
  }
  return which
}

fn call_expr(f, e) {
  callee = e.f
  if is_spoken(f, e) {
    i64c(f, spoken(f, e))
    return nil
  }
  if callee.k == "name" {
    found = known_function(f, callee.name)
    if fits(f, found, len(e.args), e.names) {
      if changes_first(found) and len(e.args) > 0 {
        to_change(e.args[1])
      }
      call_known(f, found, e.args, e.names, e.line)
      return nil
    }
    get_name(f, callee.name, callee.line, "fn")
    or_built_in(f, callee.name)
  } else {
    expr(f, callee)
  }
  call_value(f, e.args, e.names, e.line)
}

# After total = total(xs) the variable is a number, and total(ys) still means
# the function: what a call finds on the stack is taken only if it is one.
fn or_built_in(f, name) {
  built_in = english(f.m, name)
  if len(candidates(f, name).vars) > 0 and has_built_in(f.c, built_in) and
      not has(tables.BUILTINS[built_in], "value") {
    i64c(f, builtin_object(f.c, built_in))
    call_rt(f, "core.function_or")
  }
}

# Whether this is a built-in function that changes the list it gets.
fn changes_first(found) {
  return found.def == nil and found.name in tables.CHANGE
}

fn call_known(f, found, items, given, line) {
  if found.def != nil {
    direct_call(f, found.def, items, given, line)
    return nil
  }
  n = len(items)
  if found.name == "design" {
    designed(f, items[1..n - len(given)], items, given)
    rt(f, "windows.rt_design", line)
    return nil
  }
  if len(given) > 0 {
    items = keep_all(f, items)
    given_as_map(f, items, given)
    text_const(f, found.name)
    text_const(f, found.called)
    rt(f, "windows.rt_design_next", line)
    op(f, wasm.DROP)
    n = n - len(given)
    items = items[1..n]
  }
  over = []
  if f.c.matrices and only_looks(found.name, n) {
    for e in items {
      if is_new(f, e) {
        push(over, e)
      }
    }
  }
  if len(over) > 0 {
    if has(tables.EACH_AGAIN, found.name) and n == 1 {
      # It can put its result in the place of the matrix it gets.
      expr(f, items[1])
      int_const(f, tables.EACH_AGAIN[found.name])
      rt(f, "matrix.each_again", line)
      return nil
    }
    kept = keep_all(f, items)
    over = []
    for i, e in items {
      if is_new(f, e) {
        push(over, kept[i])
      }
    }
    items = kept
  }
  if has(found.ways, str(n)) {
    push_args(f, items)
    rt(f, found.ways[str(n)], line)
  } else {
    list_of(f, items)
    rt(f, found.ways.any, line)
  }
  for e in over {
    leave(f, e)
  }
}

# The arguments of design(button, size: 20) { … }: {size: 20}, and a list of
# the others, in which a function that makes things is its name.
fn designed(f, plain, items, given) {
  given_as_map(f, items, given)
  others = []
  for e in plain {
    if e.k == "name" {
      found = known_function(f, e.name)
      if found != nil and found.def == nil and found.name in tables.DESIGNED {
        e = {k: "text", v: found.name, line: e.line}
      }
    }
    push(others, e)
  }
  list_of(f, others)
}

# The arguments that have names, as a map.
fn given_as_map(f, items, given) {
  before = len(items) - len(given)
  map_of(f, {keys: map(given, g => g.name), values: items[before + 1..len(items)]})
}

# Whether a built-in function with n arguments is done with them when it
# returns: neither its result nor anything else has a part of them.
fn only_looks(name, n) {
  return name in tables.MAKE_NEW or n == 1 and name in tables.ONLY_LOOK
}

# Nothing needs this value any more. If it is a matrix, its place can be
# used again.
fn leave(f, e) {
  if e.k == "held" {
    expr(f, e)
    call_rt(f, "matrix.leave")
    op(f, wasm.DROP)
  }
}

# [a, b, c]: a list with room for just these, which are then put in.
fn list_of(f, items) {
  i64c(f, len(items))
  call_rt(f, "core.list_of")
  if len(items) == 0 {
    return nil
  }
  l = temp(f)
  local_set(f, l)
  for i, item in items {
    local_get(f, l)
    op(f, wasm.WRAP)
    expr(f, item)
    memory_at(f, wasm.STORE, 3, LIST_ITEMS + 8 * (i - 1))
  }
  local_get(f, l)
}

# {a: 1, b: 2}: a copy of a map with these keys, whose values are then put
# in. A key written twice has the last of its values.
fn map_of(f, e) {
  places = {}
  for key in e.keys {
    if not has(places, key) {
      places[key] = len(places)
    }
  }
  n = len(places)
  if n == 0 {
    call_rt(f, "core.map_new")
    return nil
  }
  addr = data_alloc(f.c, 16 * n)
  for key, i in places {
    data_put(f.c, addr + 16 * i, text_addr(f.c, key), 8)
  }
  i64c(f, addr)
  i64c(f, n)
  call_rt(f, "core.map_of")
  m = temp(f)
  local_set(f, m)
  for i, value in e.values {
    local_get(f, m)
    op(f, wasm.WRAP)
    expr(f, value)
    memory_at(f, wasm.STORE, 3, MAP_ENTRIES + 16 * places[e.keys[i]] + 8)
  }
  local_get(f, m)
}

fn direct_call(f, def, items, given, line) {
  which = match_args(def, len(items), given)
  last_one = 0
  in_order = true
  for i in which {
    if i != 0 {
      if i < last_one {
        in_order = false
      }
      last_one = i
    }
  }
  if not in_order {
    items = keep_all(f, items)
  }
  for i in which {
    if i == 0 {
      i64c(f, MISSING)
    } else {
      expr(f, items[i])
    }
  }
  at(f, line)
  call(f, def.fr)
  # It noted its own lines.
  if not f.quiet {
    f.now = 0
  }
}

# Calls the function value on the stack.
fn call_value(f, items, given, line) {
  n = len(items)
  if len(given) > 0 {
    list_of(f, items)
    given_names(f, given)
    rt(f, "core.call_named", line)
  } else if n > 5 {
    list_of(f, items)
    rt(f, "core.call_list", line)
  } else {
    push_args(f, items)
    rt(f, "core.call" + n, line)
  }
}

# The names of the arguments given by name, each followed by the line where
# it is, for the messages.
fn given_names(f, given) {
  found = []
  for g in given {
    push(found, text_addr(f.c, g.name))
    push(found, place_number(f.m, g.line))
  }
  i64c(f, static_list(f.c, found))
}

# x.name(…): the function in x's field called name, with these arguments.
# When x has no such field, the function called name, with x and these.
fn method(f, e) {
  target = file_here(f, e.a)
  if target != nil {
    call_member(f, target, e)
  } else if has(f.c.members, e.name) {
    member_method(f, e, f.c.members[e.name])
  } else {
    field_method(f, e)
  }
}

# The same when no class has a method called name, or x is known to have
# none.
fn field_method(f, e) {
  name = names.function_meant(e)
  found = known_function(f, name)
  if found == nil and len(candidates(f, name).vars) == 0 {
    # Only a field can be meant.
    field_only(f, e, "core.op_method")
    call_value(f, e.args, e.names, e.line)
    return nil
  }
  if found != nil and changes_first(found) {
    to_change(e.a)
  }
  x = keep(f, e.a)
  fn_place = temp(f)
  if fits(f, found, len(e.args) + 1, e.names) {
    if has_no_fields(e.a) {
      call_known(f, found, [x] + e.args, e.names, e.line)
      return nil
    }
    expr(f, x)
    try_field(f, e)
    local_set(f, fn_place)
    items = keep_all(f, e.args)
    local_get(f, fn_place)
    i64c(f, MISSING)
    op(f, wasm.EQ)
    open(f, "if", wasm.IF, wasm.I64)
    b = split_ways(f)
    call_known(f, found, [x] + items, e.names, e.line)
    op(f, wasm.ELSE)
    next_way(f, b)
    local_get(f, fn_place)
    call_value(f, items, e.names, e.line)
    close(f)
    join_ways(f, b)
    return nil
  }
  # What the name means is known only when the program gets here.
  items_place = temp(f)
  i64c(f, len(e.args) + 1)
  call_rt(f, "core.list_new")
  local_set(f, items_place)
  expr(f, x)
  try_field(f, e)
  local_tee(f, fn_place)
  i64c(f, MISSING)
  op(f, wasm.EQ)
  open(f, "if", wasm.IF, wasm.NOTHING)
  b = split_ways(f)
  get_name(f, name, e.line, "any")
  or_built_in(f, name)
  text_const(f, e.name)
  rt(f, "core.rt_callable", e.line)
  local_set(f, fn_place)
  add_to(f, items_place, x)
  close(f)
  next_way(f, b)
  join_ways(f, b)
  for a in e.args {
    add_to(f, items_place, a)
  }
  local_get(f, fn_place)
  local_get(f, items_place)
  if len(e.names) > 0 {
    given_names(f, e.names)
    rt(f, "core.call_named", e.line)
  } else {
    rt(f, "core.call_list", e.line)
  }
}

# The field called name, which must be there: no function has that name.
fn field_only(f, e, name) {
  if has(f.c.members, e.name) {
    x = keep(f, e.a)
    expr(f, x)
    if name == "core.op_field" {
      try_part(f, e)
    } else {
      try_field(f, e)
    }
    expr(f, x)
    text_const(f, e.name)
    if has(e, "own") {
      name += "_own"
    }
    rt(f, name + "_there", e.line)
  } else {
    expr(f, e.a)
    text_const(f, e.name)
    if has(e, "own") and name == "core.op_field" {
      name = "core.op_field_own"
    }
    rt(f, name, e.line)
  }
}

# The field of the value on the stack that has the name of e, or MISSING. An
# object may have a method of that name, which gives the value then.
fn try_field(f, e) {
  text_const(f, e.name)
  if has(f.c.members, e.name) {
    i64c(f, f.c.members[e.name].number)
    rt(f, "core.op_member_try", e.line)
  } else {
    call_rt(f, "core.op_field_try")
  }
}

# The same for x.name without parentheses, where a list of maps or objects has
# the fields of all of them.
fn try_part(f, e) {
  if has(e, "own") {
    try_field(f, e)
    return nil
  }
  text_const(f, e.name)
  if has(f.c.members, e.name) {
    i64c(f, f.c.members[e.name].number)
    rt(f, "core.op_member_part", e.line)
  } else {
    rt(f, "core.op_part", e.line)
  }
}

# Adds a value to the list in this place.
fn add_to(f, place, e) {
  local_get(f, place)
  expr(f, e)
  call_rt(f, "core.list_add")
  op(f, wasm.DROP)
}

# Whether a value cannot have fields: it is written as text, a list…
fn has_no_fields(e) {
  return e.k in ["int", "num", "text", "interp", "bool", "nil", "range", "cmp"]
}

# m.name(…), where m is always the same file.
fn call_member(f, target, e) {
  if target.raw {
    if not has(target.fns, e.name) {
      fail(target.id + " has no function " + e.name, f.m.path, e.line)
    }
    call_raw(f, target.fns[e.name], e.args, e.line, false)
    return nil
  }
  v = target.scope.names[e.name]
  if names.always_function(v) {
    found = {def: v.defs[1], ways: nil}
    if fits(f, found, len(e.args), e.names) {
      call_known(f, found, e.args, e.names, e.line)
      return nil
    }
  }
  load_var(f, v)
  call_value(f, e.args, e.names, e.line)
}

# x.name: x's field called name, or else name(x).
fn field(f, e) {
  target = file_here(f, e.a)
  if target != nil {
    if target.raw {
      fail("only functions of " + target.id + " can be used here", f.m.path, e.line)
    }
    load_var(f, target.scope.names[e.name])
    return nil
  }
  of = class_of(f, e.a)
  if of != nil {
    x = classes.sure_member(of, e.name)
    if x != nil and x.method == nil {
      own_value(f, e.a, x)
      return nil
    }
    if x != nil {
      call_method(f, x.method, [e.a], [], e.line)
      return nil
    }
  }
  name = names.function_meant(e)
  found = known_function(f, name)
  # x.now cannot be now(x), which takes nothing.
  built_in = has_built_in(f.c, english(f.m, name)) and
    not (english(f.m, name) in tables.NOT_AFTER_A_POINT) and
    fits(f, {def: nil, ways: ways_of(f.c, english(f.m, name))}, 1, [])
  if len(candidates(f, name).vars) == 0 and not built_in {
    field_only(f, e, "core.op_field")
    return nil
  }
  if found != nil and found.ways != nil and fits(f, found, 1, []) {
    x = keep(f, e.a)
    if has_no_fields(e.a) {
      call_known(f, found, [x], [], e.line)
      return nil
    }
    expr(f, x)
    try_part(f, e)
    place = temp(f)
    local_tee(f, place)
    i64c(f, MISSING)
    op(f, wasm.EQ)
    open(f, "if", wasm.IF, wasm.I64)
    b = split_ways(f)
    call_known(f, found, [x], [], e.line)
    op(f, wasm.ELSE)
    next_way(f, b)
    local_get(f, place)
    close(f)
    join_ways(f, b)
    return nil
  }
  x = keep(f, e.a)
  expr(f, x)
  try_part(f, e)
  expr(f, x)
  text_const(f, e.name)
  if built_in {
    get_name(f, name, e.line, "any")
  } else {
    get_name(f, name, e.line, "own")
  }
  if has(e, "own") {
    rt(f, "core.op_field_own_or", e.line)
  } else {
    rt(f, "core.op_field_or", e.line)
  }
}

# ---------------------------------------------------------------- classes

# What the program knows about a class as it runs: see core.os.
fn class_data(c, s) {
  if get(s, "data") != nil {
    return s.data
  }
  s.data = data_alloc(c, CLASS_MEMBERS + 4 * (len(c.members) + 1))
  data_put(c, s.data, text_addr(c, s.name), 8)
  if s.up != nil {
    data_put(c, s.data + 8, class_data(c, s.up), 8)
  }
  data_put(c, s.data + 16, len(s.all), 4)
  if c.session != nil {
    # Where the function is that makes its objects, for keeping.os.
    data_put(c, s.data + 20, fn_info(c, s.fr), 4)
  }
  # The fields come first, in their order, as in every object.
  called = s.params + filter(keys(s.members), name => s.members[name].method != nil)
  data_put(c, s.data + 24, static_list(c, map(called, name => text_addr(c, name))), 8)
  if s.text != nil {
    data_put(c, s.data + 32, fn_object(c, s.text.fr), 8)
  }
  for name, x in s.members {
    means = 8 * (x.at - 1) + 1
    if x.method != nil {
      means = fn_object(c, x.method.fr) + 2
    } else if x.constant {
      means += 2
    }
    data_put(c, s.data + CLASS_MEMBERS + 4 * c.members[name].number, means, 4)
  }
  return s.data
}

# The function that a class is: it makes an object of the values it gets.
fn compile_class(c, fr) {
  s = fr.def
  f = new_fn(c, fr, s.scope)
  for i, x in s.all {
    if x.value == nil and i > s.needed {
      # A field before it has a default value.
      local_get(f, i - 1)
      i64c(f, MISSING)
      op(f, wasm.EQ)
      open(f, "if", wasm.IF, wasm.NOTHING)
      text_const(f, fr_shown(c, fr))
      text_const(f, x.name)
      call_rt(f, "core.rt_needs_value")
      op(f, wasm.DROP)
      close(f)
    }
  }
  for i, x in s.all {
    if x.value != nil {
      local_get(f, i - 1)
      i64c(f, MISSING)
      op(f, wasm.EQ)
      open(f, "if", wasm.IF, wasm.NOTHING)
      call(f, x.value.fr)
      local_set(f, i - 1)
      close(f)
    }
  }
  made = new_local(f)
  i64c(f, class_data(c, s))
  i64c(f, FIELDS + 8 * len(s.all))
  call_rt(f, "core.object_new")
  local_set(f, made)
  for i, x in s.all {
    local_get(f, made)
    op(f, wasm.WRAP)
    local_get(f, i - 1)
    memory_at(f, wasm.STORE, 3, FIELDS + 8 * (i - 1))
  }
  if s.init != nil {
    if match_args(s.init, 1, []) != nil {
      local_get(f, made)
      repeat len(s.init.params) - 1 {
        i64c(f, MISSING)
      }
      call(f, s.init.fr)
    } else {
      i64c(f, fn_object(c, s.init.fr))
      local_get(f, made)
      call_rt(f, "core.call1")
    }
    op(f, wasm.DROP)
  }
  local_get(f, made)
}

# How messages show a function: "f(a, b = 2)".
fn fr_shown(c, fr) {
  return short_name(fr.name) + "(" + join(fr.def.shown, ", ") + ")"
}

# The class whose method e is the object of, when e is `self`. Otherwise nil.
fn class_of(f, e) {
  if e.k != "name" or e.name != names.SELF {
    return nil
  }
  return candidates(f, e.name).vars[1].of
}

# The field that t, `self.name`, means, if it is at the same place in every
# object that has this method. Otherwise nil.
fn field_of_self(f, t) {
  of = class_of(f, t.a)
  if of == nil {
    return nil
  }
  x = classes.sure_member(of, t.name)
  if x == nil or x.method != nil {
    return nil
  }
  return x
}

fn own_value(f, e, x) {
  expr(f, e)
  op(f, wasm.WRAP)
  memory_at(f, wasm.LOAD, 3, FIELDS + 8 * (x.at - 1))
}

# Calls a method: items[1] is the object.
fn call_method(f, def, items, given, line) {
  if match_args(def, len(items), given) != nil {
    direct_call(f, def, items, given, line)
  } else {
    # It stops there with a message.
    i64c(f, fn_object(f.c, def.fr))
    call_value(f, items, given, line)
  }
}

# x.name(…) when classes of the program have a member called name, which is
# what `known` says (classes.os).
fn member_method(f, e, known) {
  of = class_of(f, e.a)
  if of != nil {
    x = classes.sure_member(of, e.name)
    if x != nil and x.method != nil {
      call_method(f, x.method, [e.a] + e.args, e.names, e.line)
      return nil
    }
    if x != nil {
      own_value(f, e.a, x)
      call_value(f, e.args, e.names, e.line)
      return nil
    }
  }
  named_class = class_meant(f, e.a)
  if named_class != nil and has(named_class.members, e.name) {
    def = named_class.members[e.name].method
    if def != nil {
      method_of_class(f, named_class, def, e)
      return nil
    }
  }
  if len(known.methods) == 0 {
    field_method(f, e)
    return nil
  }
  x = keep(f, e.a)
  place = temp(f)
  expr(f, x)
  text_const(f, e.name)
  i64c(f, known.number)
  rt(f, "core.rt_method_of", e.line)
  local_set(f, place)
  items = keep_all(f, e.args)
  local_get(f, place)
  i64c(f, 0)
  op(f, wasm.NE)
  open(f, "if", wasm.IF, wasm.I64)
  b = split_ways(f)
  if len(known.methods) == 1 {
    call_method(f, known.methods[1], [x] + items, e.names, e.line)
  } else {
    local_get(f, place)
    call_value(f, [x] + items, e.names, e.line)
  }
  op(f, wasm.ELSE)
  next_way(f, b)
  other = {k: "method", line: e.line, a: x, name: e.name, args: items, names: e.names}
  if has(e, "means") {
    other.means = e.means
  }
  field_method(f, other)
  close(f)
  join_ways(f, b)
}

# The class that an expression always means, or nil.
fn class_meant(f, e) {
  if e.k == "name" {
    found = known_function(f, e.name)
    if found != nil and found.def != nil and get(found.def, "k") == "class" {
      return found.def
    }
  } else if e.k == "field" {
    target = file_here(f, e.a)
    if target != nil and not target.raw {
      return classes.of_variable(get(target.scope.names, e.name))
    }
  }
  return nil
}

# Parent.method(self, …): that class's method, for an object of the class.
fn method_of_class(f, s, def, e) {
  items = e.args
  of = nil
  if len(items) > len(e.names) {
    of = class_of(f, items[1])
  }
  if of == nil or not classes.comes_from(of, s) {
    items = keep_all(f, items)
    if len(items) > len(e.names) {
      expr(f, items[1])
    } else {
      i64c(f, NIL)
    }
    i64c(f, class_data(f.c, s))
    text_const(f, e.name)
    rt(f, "core.rt_want_object", e.line)
    op(f, wasm.DROP)
    if len(items) == len(e.names) {
      i64c(f, NIL)
      return nil
    }
  }
  call_method(f, def, items, e.names, e.line)
}

# ---------------------------------------------------------------- expressions in raw mode

fn raw_expr(f, e) {
  k = e.k
  if k == "bin" {
    type = raw_type(f, e)
    raw_as(f, e.a, type)
    raw_as(f, e.b, type)
    raw_binary(f, e.op, type, e.line)
  } else if k == "neg" {
    if e.a.k == "num" {
      float_const(f, -e.a.n, e.a.d)
      return nil
    }
    type = raw_type(f, e)
    if type == "i" {
      i64c(f, 0)
    } else {
      # Not 0 - x: that is 0 and not -0 for 0.
      float_const(f, -1, 1)
      if type == "v" {
        raw_op(f, tables.RAW_TYPED.spread[3])
      }
    }
    expr(f, e.a)
    if type == "i" {
      op(f, wasm.SUB)
    } else {
      raw_binary(f, "*", type, e.line)
    }
  } else if k == "cmp" or k == "not" or k == "and" or k == "or" or raw_test(f, e) != nil {
    raw_cond(f, e)
    op(f, wasm.EXTEND_U)
  } else if raw_function(f, e) != nil {
    call_raw(f, raw_function(f, e), e.args, e.line, false)
  } else if k == "call" and is_spoken(f, e) {
    i64c(f, spoken(f, e))
  } else if k == "call" and e.f.k == "name" {
    raw_call(f, e.f.name, e.args, e.line)
  } else if k == "method" and linked(f, e.a) != nil and not linked(f, e.a).raw {
    # A function of a part of the runtime that is written in ordinary Osumium.
    raw_args(f, e.args)
    fr = runtime_function(f.c, linked(f, e.a).id + "." + e.name)
    if len(e.args) != fr.nparams {
      fail(fr.name + " takes " + fr.nparams + " arguments", f.m.path, e.line)
    }
    call(f, fr)
  } else if (k == "method" or k == "field") and e.a.k == "name" and has(f.m.links, e.a.name) {
    # The variable or constant of another raw file.
    target = f.c.modules[f.m.links[e.a.name]]
    if k == "field" and has(target.vars, e.name) {
      global_get(f, global(f.c, target.vars[e.name]))
    } else if k == "field" and has(target.consts, e.name) {
      i64c(f, target.consts[e.name])
    } else if k == "field" and has(target.floats, e.name) {
      expr(f, target.floats[e.name])
    } else {
      fail(e.a.name + " has no " + e.name, f.m.path, e.line)
    }
  } else if k == "text" {
    text_const(f, e.v)
  } else {
    fail("raw mode cannot compile '" + k + "'", f.m.path, e.line)
  }
}

# The file that an expression stands for in raw mode, or nil.
fn linked(f, e) {
  if e.k == "name" and has(f.m.links, e.name) {
    return f.c.modules[f.m.links[e.name]]
  }
  return nil
}

# The function of a raw file, this one or another, that e calls, or nil.
fn raw_function(f, e) {
  if e.k == "call" and e.f.k == "name" {
    return get(f.m.fns, e.f.name)
  }
  if e.k == "method" and e.a.k == "name" and has(f.m.links, e.a.name) {
    return get(f.c.modules[f.m.links[e.a.name]].fns, e.name)
  }
  return nil
}

fn raw_binary(f, operator, type, line) {
  codes = tables.RAW_BINARY
  if type == "f" {
    codes = tables.RAW_FLOAT
  } else if type == "v" {
    codes = tables.RAW_VECTOR
  }
  if not has(codes, operator) {
    fail("raw mode has no " + operator + " for this", f.m.path, line)
  }
  raw_op(f, codes[operator])
}

# The functions on numbers with a point and on vectors.
fn raw_typed(f, name, items, line) {
  known = tables.RAW_TYPED[name]
  if len(items) != len(known[1]) {
    fail(name + " takes " + len(known[1]) + " arguments", f.m.path, line)
  }
  if name == "as_float" and constant(f.m, items[1]) != nil {
    float_of(f, constant(f.m, items[1]))
    return nil
  }
  in_memory = starts_with(name, "load_") or starts_with(name, "store_")
  for i, e in items {
    raw_as(f, e, known[1][i])
    if (in_memory and i == 1) or known[1] == "vi" and i == 2 {
      op(f, wasm.WRAP)
    }
  }
  raw_op(f, known[3])
  if in_memory {
    op(f, 3)
    op(f, 0)
  }
  if known[2] == "" {
    i64c(f, 0)
  }
}

# Raw mode: the machine's own operations, memory and the host.
fn raw_call(f, name, items, line) {
  n = len(items)
  if f.c.native and native_call(f, name, items) {
    return nil
  }
  if has(tables.RAW_OPS, name) {
    raw_args(f, items)
    op(f, tables.RAW_OPS[name][1])
    return nil
  }
  if has(tables.RAW_TYPED, name) {
    raw_typed(f, name, items, line)
    return nil
  }
  if name == "multiply_add" {
    # a * b + c
    type = type_of_sum(f, items)
    raw_as(f, items[1], type)
    raw_as(f, items[2], type)
    if f.c.native and f.m.lanes > 2 {
      raw_as(f, items[3], type)
      op(f, native.FUSED)
    } else {
      raw_binary(f, "*", type, line)
      raw_as(f, items[3], type)
      raw_binary(f, "+", type, line)
    }
    return nil
  }
  if name == "choose_width" {
    # A WebAssembly module has one length of vectors.
    i64c(f, 0)
    return nil
  }
  if name == "real" {
    # The host uses the same addresses.
    raw_args(f, items)
    return nil
  }
  if name == "system" {
    # What an executable asks the system for: see host.os.
    raw_args(f, items)
    for i in n + 1..7 {
      i64c(f, 0)
    }
    call_rt(f, "host.call")
    return nil
  }
  if name == "save_variables" {
    raw_args(f, items)
    call(f, saver(f.c, f.m))
    return nil
  }
  if name == "place_in_table" {
    # The number of a function for call_table.
    target = f.m.fns[items[1].name]
    place_of(f.c, target)
    i64c(f, len(f.c.table))
    push(f.c.table, target)
    return nil
  }
  if starts_with(name, "host_") {
    for i in 1..len(f.c.host) {
      h = f.c.host[i]
      if "host_" + h[1] == name {
        if n != h[2] {
          fail(name + " takes " + h[2] + " arguments", f.m.path, line)
        }
        for a in items {
          expr(f, a)
          op(f, wasm.WRAP)
        }
        op_u(f, wasm.CALL, i - 1)
        op(f, wasm.EXTEND)
        return nil
      }
    }
  }
  if has(tables.RAW_LOADS, name) {
    expr(f, items[1])
    op(f, wasm.WRAP)
    memory_op(f, tables.RAW_LOADS[name][1], tables.RAW_LOADS[name][2])
    return nil
  }
  if has(tables.RAW_STORES, name) {
    expr(f, items[1])
    op(f, wasm.WRAP)
    expr(f, items[2])
    memory_op(f, tables.RAW_STORES[name][1], tables.RAW_STORES[name][2])
    i64c(f, 0)
    return nil
  }
  if name == "mem_copy" or name == "mem_fill" {
    for a in items {
      expr(f, a)
      op(f, wasm.WRAP)
    }
    op(f, wasm.MORE)
    if name == "mem_copy" {
      op(f, wasm.COPY)
      op(f, 0)
      op(f, 0)
    } else {
      op(f, wasm.FILL)
      op(f, 0)
    }
    i64c(f, 0)
    return nil
  }
  if name == "memory_pages" {
    op(f, wasm.MEMORY_SIZE)
    op(f, 0)
    op(f, wasm.EXTEND_U)
    return nil
  }
  if name == "memory_grow" {
    expr(f, items[1])
    op(f, wasm.WRAP)
    op(f, wasm.MEMORY_GROW)
    op(f, 0)
    op(f, wasm.EXTEND)
    return nil
  }
  if name == "unreachable" {
    op(f, 0)
    i64c(f, 0)
    return nil
  }
  if starts_with(name, "call_table") {
    k = n - 1
    for i in 2..n {
      expr(f, items[i])
    }
    expr(f, items[1])
    op(f, wasm.WRAP)
    op_u(f, wasm.CALL_TABLE, type_of(f.c, "l", k))
    op(f, 0)
    f.fr.calls_values = true
    return nil
  }
  fail("there is no function named '" + name + "'", f.m.path, line)
}

# In machine code: calls of the system and what is different there. Returns
# whether this is one.
fn native_call(f, name, items) {
  if starts_with(name, "host_") {
    push_args(f, items)
    call_rt(f, "linux." + name[6..len(name)])
  } else if has(tables.NATIVE, name) {
    push_args(f, items)
    call_rt(f, tables.NATIVE[name])
  } else if name == "system" {
    push_args(f, items)
    op_u(f, native.SYSTEM, len(items))
  } else if has(tables.NATIVE_OPS, name) {
    push_args(f, items)
    op(f, tables.NATIVE_OPS[name])
    if not native.LEAVES[tables.NATIVE_OPS[name] + 1] and name != "real" {
      i64c(f, 0)
    }
  } else {
    return false
  }
  return true
}

fn memory_op(f, opcode, align) {
  op(f, opcode)
  op(f, align)
  op(f, 0)
}

# ---------------------------------------------------------------- the module

# Whether a function of the program may call itself, directly or through
# others: then the host gives the program more room for calls.
fn may_nest(c) {
  # How many calls lead to each function. Every function that is a value has
  # one more, from the place after the last: all calls of values meet there.
  values_place = len(c.funcs) + 1
  callers = []
  repeat values_place {
    push(callers, 0)
  }
  for fr in c.funcs {
    for target in fr.calls {
      callers[target.index - c.n_imports + 1] += 1
    }
    if fr.calls_values {
      callers[values_place] += 1
    }
  }
  for fr in c.table {
    callers[fr.index - c.n_imports + 1] += 1
  }
  # Take away the functions that nothing left calls, again and again. What is
  # left then is in a circle of calls, or called from one.
  free = []
  for i, n in callers {
    if n == 0 {
      push(free, i)
    }
  }
  while len(free) > 0 {
    i = pop(free)
    targets = c.table
    calls_values = false
    if i != values_place {
      targets = c.funcs[i].calls
      calls_values = c.funcs[i].calls_values
    }
    for target in targets {
      j = target.index - c.n_imports + 1
      callers[j] -= 1
      if callers[j] == 0 {
        push(free, j)
      }
    }
    if calls_values {
      callers[values_place] -= 1
      if callers[values_place] == 0 {
        push(free, values_place)
      }
    }
  }
  for i, fr in c.funcs {
    if callers[i] > 0 and not fr.module.runtime {
      return true
    }
  }
  return false
}

# The variables of a function after its parameters: how many of each type.
fn local_types(out, fr) {
  runs = []
  for i in fr.nparams..fr.nlocals - 1 {
    type = wasm.I64
    kind = get(fr.types, str(i))
    if kind == "f" {
      type = wasm.F64
    } else if kind == "v" {
      type = wasm.V128
    } else if kind == "i" {
      type = wasm.I32
    }
    if len(runs) > 0 and runs[len(runs)].type == type {
      runs[len(runs)].n += 1
    } else {
      push(runs, {type: type, n: 1})
    }
  }
  wasm.u(out, len(runs))
  for r in runs {
    wasm.u(out, r.n)
    push(out, r.type)
  }
}

fn assemble(c, start) {
  out = [0, 97, 115, 109, 1, 0, 0, 0]
  if c.throws {
    type_of(c, "t", 1)
  }
  sec = []
  wasm.u(sec, len(c.type_list))
  for t in c.type_list {
    push(sec, 96)
    wasm.u(sec, t.n)
    repeat t.n {
      if t.kind == "i" {
        push(sec, wasm.I32)
      } else {
        push(sec, wasm.I64)
      }
    }
    if t.kind == "t" {
      # What can be thrown gives nothing.
      push(sec, 0)
      continue
    }
    push(sec, 1)
    if t.kind == "i" {
      push(sec, wasm.I32)
    } else {
      push(sec, wasm.I64)
    }
  }
  wasm.section(out, 1, sec)

  sec = []
  wasm.u(sec, len(c.host))
  for h in c.host {
    wasm.name(sec, "osumium")
    wasm.name(sec, h[1])
    push(sec, 0)
    wasm.u(sec, type_of(c, "i", h[2]))
  }
  wasm.section(out, 2, sec)

  sec = []
  wasm.u(sec, len(c.funcs))
  for fr in c.funcs {
    wasm.u(sec, type_of(c, "l", fr.nparams))
  }
  wasm.section(out, 3, sec)

  sec = [1, 112, 0]
  wasm.u(sec, len(c.table))
  wasm.section(out, 4, sec)

  pages = shift_right(c.data_base + len(c.data), 16) + 17

  sec = [1, 0]
  wasm.u(sec, pages)
  wasm.section(out, 5, sec)

  if c.throws {
    sec = [1, 0]
    wasm.u(sec, type_of(c, "t", 1))
    wasm.section(out, 13, sec)
  }

  sec = []
  wasm.u(sec, len(c.globals))
  for g in c.globals {
    push(sec, wasm.I64)
    push(sec, 1)
    push(sec, wasm.CONST)
    wasm.s(sec, g.init)
    push(sec, wasm.END)
  }
  wasm.section(out, 6, sec)

  more = window_exports(c)
  sec = [4 + len(more)]
  wasm.name(sec, "memory")
  push(sec, 2)
  push(sec, 0)
  wasm.name(sec, "_start")
  push(sec, 0)
  wasm.u(sec, start.index)
  wasm.name(sec, "too_deep")
  push(sec, 0)
  wasm.u(sec, runtime_function(c, c.too_deep).index)
  wasm.name(sec, "by_line")
  push(sec, 0)
  wasm.u(sec, runtime_function(c, "core.rt_by_line").index)
  for name in more {
    # page.rt_answer is "answer" for the host.
    wasm.name(sec, split(name, ".rt_")[2])
    push(sec, 0)
    wasm.u(sec, runtime_function(c, name).index)
  }
  wasm.section(out, 7, sec)

  sec = [1, 0, 65, 0, 11]
  wasm.u(sec, len(c.table))
  for fr in c.table {
    wasm.u(sec, fr.index)
  }

  wasm.section(out, 9, sec)

  sec = []
  code = []
  wasm.u(sec, len(c.funcs))
  for fr in c.funcs {
    body = []
    local_types(body, fr)
    wasm.append(body, fr.before)
    before = len(body)
    wasm.u(sec, before + frames.length(fr) + 1)
    start = len(sec)
    wasm.append(sec, body)
    frames.write(sec, fr)
    push(sec, wasm.END)
    found = []
    for n, site in fr.sites {
      push(found, {at: before + site.at, n: n})
    }
    push(code, {start: start, words: 0, calls: found})
  }
  wasm.section(out, 10, sec)
  first = len(out) - len(sec)
  for x in code {
    x.start += first
  }
  end = len(out)

  parts = [{at: c.data_base, bytes: c.data}]
  if c.fixed != nil {
    push(parts, c.fixed)
  }
  sec = []
  wasm.u(sec, len(parts))
  for part in parts {
    push(sec, 0)
    push(sec, 65)
    wasm.s(sec, part.at)
    push(sec, wasm.END)
    wasm.u(sec, len(part.bytes))
    wasm.append(sec, part.bytes)
  }
  wasm.section(out, 11, sec)

  # The names of the functions, for stack traces.
  labels = []
  wasm.u(labels, len(c.funcs) + len(c.host))
  for i in 1..len(c.host) {
    wasm.u(labels, i - 1)
    wasm.name(labels, "host_" + c.host[i][1])
  }
  for fr in c.funcs {
    wasm.u(labels, fr.index)
    wasm.name(labels, fr.name)
  }
  # What the host needs to know, as JSON.
  sec = []
  wasm.name(sec, "osumium")
  deep = "false"
  if may_nest(c) {
    deep = "true"
    for fr in c.funcs {
      if fr.name == "command.b_deep_calls" {
        # The osumium command: it says when it comes to that.
        deep = "\"later\""
      }
    }
  }
  notes = "\"deep\": " + deep + ", \"needs\": " + permissions.as_json(c.needs)
  wasm.append(sec, wasm.utf8("\{" + notes + "\}"))
  wasm.section(out, 0, sec)

  if c.traced {
    sec = []
    wasm.name(sec, "calls")
    wasm.append(sec, trace.table(c, code, end, line_number))
    wasm.section(out, 0, sec)
  }

  sec = []
  wasm.name(sec, "name")

  push(sec, 1)
  wasm.u(sec, len(labels))
  wasm.append(sec, labels)
  wasm.section(out, 0, sec)
  return out
}
