# The grammar of C: turns the tokens of a program into trees, and works out
# the type of every expression on the way.
#
# An expression is a map: k its kind, t its type, tok where it is (messages
# point there), lv whether it is a place that can be given a value, and what
# belongs to its kind:
#   num       v: a whole number
#   fnum      n, d: the number n / d, already rounded to 64 bits; or
#             special: "inf", "nan" or "-0"
#   str       v: the object with its characters
#   local, object, fn   v: what was declared
#   member    a: a struct, m: its member
#   deref     a: a pointer
#   index     a: a pointer or an array, i: which one, count: how many there
#             are, when that is known
#   address   a: a place
#   decay     a: an array, as the address of its first item
#   cast      a, as the type t
#   neg, not, inv   a
#   bin       op, a, b of the same type t (for << and >> b is any number)
#   cmp       op, a, b of the same type
#   and, or   a, b
#   move      a: a pointer, b: a number of items, size: of one, minus
#   apart     a, b: two pointers, size: of one item
#   choose    c, a, b
#   comma     a, b
#   set       a: a place, b: its new value
#   change    a: a place, op, b, calc: the type they are worked out in
#   step      a: a place, by: what is added, after: whether its value is the
#             one before that
#   call      v: the function, or f: its address; args
#   body      stmts, a: the value of ({ … })
#   literal   v: the variable of (type)\{…}, init
#   next_arg, start_args, copy_args, room   of <stdarg.h> and alloca
#
# A statement is a map too: k is expr, block, if, while, do, for, switch,
# case, label, goto, break, continue, return, init or room.
#
# What a name stands for: k is local, object (it has a fixed address), fn,
# typedef or const (of an enum), with name, t and tok.

import "library"
import "source"
import "types"
import "values"

fn new_parser(s, t) {
  p = {
    s: s, t: t, last: t, scope: nil, top: nil, fn_now: nil,
    # The objects with a fixed address and the functions that the program
    # has, and those that it only names.
    objects: [], functions: [], named: {}, count: 0,
    # Where break and continue may be, and the switch around.
    loops: 0, breaks: 0, switches: [], reported: {}, implicit: {},
    # What the declarations of a block have to do when the program is there,
    # and how to find a name that is close to a wrong one.
    pending: [], close: close_to,
    # The sizes of arrays that are found out where they are declared (nil:
    # this is no declaration), and how many tokens were read so far.
    sizes: nil, steps: 0,
    # For code.os: how to find a value that is known now, and how much
    # memory the texts of the program take at most.
    constant: constant, text_size: 0,
    # Functions of the library that only __builtin_… names, and atexit for
    # the functions that run at the end.
    hidden: {names: {}, tags: {}, labels: {}, up: nil}, at_exit: nil
  }
  open_scope(p)
  p.top = p.scope
  # <stdarg.h>: the same layout as on other systems for this processor.
  tag = new_struct(p, "struct", "__va_list_tag", t)
  put_member(tag, "gp_offset", types.UINT, 0)
  put_member(tag, "fp_offset", types.UINT, 4)
  put_member(tag, "overflow_arg_area", types.VOIDS, 8)
  put_member(tag, "reg_save_area", types.VOIDS, 16)
  tag.size = 24
  tag.align = 8
  tag.done = true
  list = types.new_type("struct", nil, nil)
  list.s = tag
  v = declare(p, "__builtin_va_list", new_name("typedef", "__builtin_va_list", types.array(list, 1), t))
  p.hidden.names["__builtin_va_list"] = v
  return p
}

fn put_member(s, name, t, at) {
  push(s.members, {name: name, t: t, at: at, bits: nil, from: 0, tok: nil, align: nil, packed: false})
}

# Reads the whole program.
fn parse(s, t) {
  p = new_parser(s, t)
  while p.t.k != "eof" {
    outside(p)
  }
  check_static(p)
  return p
}

# ---------------------------------------------------------------- names

fn open_scope(p) {
  p.scope = {names: {}, tags: {}, labels: {}, up: p.scope, room: nil}
}

fn close_scope(p) {
  p.scope = p.scope.up
}

fn new_name(k, name, t, tok) {
  return {
    k: k, name: name, t: t, tok: tok, value: nil,
    # A local variable: whether something needs its address, and where it is.
    mem: false, place: nil, at: nil, once: false, is_param: false,
    # An object: its values {at, t, e, m}, its address, and whether it is
    # only named here.
    # Its values can take more room than its type says (`most` bytes), when
    # its last member is an array without a size.
    items: nil, addr: nil, external: false, static: false, used: false,
    most: 0,
    # A function: its parameters, body and local variables.
    params: nil, body: nil, locals: nil, labels: nil, gotos: nil, fr: nil,
    end: nil, rest_at: nil, old: false, noted: false,
    # The labels whose address it takes, and its goto * that need them.
    taken: nil, jumps: nil,
    # Whether it runs before main ("before") or at the end ("after").
    runs: nil,
    # Whether it takes memory from the stack for variables whose size is not
    # known yet or with alloca (`takes`), and whether it needs a place there
    # for values in between.
    moves: false, takes: false, frame: false,
    # The library's function whose result this one rounds (sinf: sin).
    single: nil
  }
}

fn declare(p, name, v) {
  p.scope.names[name] = v
  return v
}

fn find(p, name) {
  scope = p.scope
  while scope != nil {
    v = get(scope.names, name)
    if v != nil {
      return v
    }
    scope = scope.up
  }
  return nil
}

fn find_tag(p, name) {
  scope = p.scope
  while scope != nil {
    v = get(scope.tags, name)
    if v != nil {
      return v
    }
    scope = scope.up
  }
  return nil
}

# ---------------------------------------------------------------- tokens

fn is(p, v) {
  return p.t.k == "op" and p.t.v == v
}

fn is_word(p, v) {
  return p.t.k == "kw" and p.t.v == v
}

fn advance(p) {
  t = p.t
  p.last = t
  p.steps += 1
  if t.k != "eof" {
    p.t = t.next
  }
  return t
}

fn took(p, v) {
  if is(p, v) {
    advance(p)
    return true
  }
  return false
}

fn took_word(p, v) {
  if is_word(p, v) {
    advance(p)
    return true
  }
  return false
}

fn is_name(p) {
  return p.t.k == "id"
}

# The way gcc names a token.
fn before(t) {
  if t.k == "eof" {
    return "at end of input"
  }
  if t.k == "num" {
    return "before numeric constant"
  }
  if t.k == "str" {
    return "before string constant"
  }
  if t.k == "chr" {
    return "before character constant"
  }
  if t.k == "op" {
    return "before '" + t.v + "' token"
  }
  if t.k == "id" {
    return "before '" + t.v + "'"
  }
  return "before '" + t.v + "'"
}

# Something else should be here: goes on after the end of this statement.
fn expected(p, what) {
  source.wrong(p.s, p.t, "expected", [what, before(p.t)])
  recover(p)
}

# There should be a sign here, like a ; that was forgotten.
fn need(p, v) {
  if took(p, v) {
    return true
  }
  what = "'" + v + "'"
  if v in [")", "]", ";", ",", ":"] and p.last.loc != p.t.loc and not is_from_macro(p) {
    # It belongs right after the token before.
    e = p.last
    size = len(source.shown(e))
    x = source.new_token("op", v, e.loc + size)
    source.wrong(p.s, x, "expected", [what, before(p.t)])
    note = p.s.problems[len(p.s.problems)]
    note.put = v
    if p.t.k != "eof" {
      note.also = { loc: p.t.loc, size: source.width_of(p.t) }
    }
  } else {
    source.wrong(p.s, p.t, "expected", [what, before(p.t)])
  }
  return false
}

fn is_from_macro(p) {
  return p.last.hide != nil
}

# After a mistake: skips to the end of the statement, or to a \} that ends
# what is around it.
fn recover(p) {
  depth = 0
  while p.t.k != "eof" {
    if depth == 0 and is(p, ";") {
      advance(p)
      return nil
    }
    if is(p, "\{") {
      depth += 1
    } else if is(p, "\}") {
      if depth == 0 {
        return nil
      }
      depth -= 1
      if depth == 0 {
        advance(p)
        return nil
      }
    }
    advance(p)
  }
}

fn end_statement(p) {
  if not need(p, ";") {
    if p.t.loc > p.last.loc and source.line_of(p.t.loc) > source.line_of(p.last.loc) {
      # The next line starts a statement of its own.
      return nil
    }
    recover(p)
  }
}

# ---------------------------------------------------------------- types

let TYPE_WORDS = {
  void: true, char: true, short: true, int: true, long: true, float: true,
  double: true, signed: true, unsigned: true, _Bool: true, struct: true,
  union: true, enum: true, const: true, volatile: true, static: true,
  extern: true, typedef: true, auto: true, register: true, inline: true,
  restrict: true, typeof: true, _Alignas: true, _Noreturn: true,
  _Thread_local: true, _Atomic: true, _Complex: true, __attribute__: true,
  __extension__: true
}

# Whether a declaration starts here.
fn is_type(p) {
  return starts_type(p, p.t)
}

fn starts_type(p, t) {
  if t.k == "kw" {
    return has(TYPE_WORDS, t.v)
  }
  if t.k == "id" {
    v = find(p, t.v)
    return v != nil and v.k == "typedef"
  }
  return false
}

# A name that no one knows, where a type should be: `itn x = 3;`.
fn is_unknown_type(p) {
  t = p.t
  if t.k != "id" or find(p, t.v) != nil {
    return false
  }
  n = t.next
  if n.k == "id" {
    return true
  }
  if n.k == "op" and n.v == "*" {
    n = n.next
    while n.k == "op" and n.v == "*" {
      n = n.next
    }
    return n.k == "id" and n.next.k == "op" and n.next.v in ["=", ";", ",", "[", ")"]
  }
  return false
}

# Types that gcc has and Osumium does not have yet.
let MISSING_TYPES = [
  "__int128", "__int128_t", "__uint128_t", "_BitInt", "_Float16", "_Float128", "__float128",
  "_Decimal32", "_Decimal64", "_Decimal128"
]

fn unknown_type(p) {
  t = p.t
  if t.v in MISSING_TYPES {
    source.fatal(p.s, t, "not_yet", [t.v])
  }
  close = close_to(t.v, type_names(p))
  if close != nil {
    source.wrong(p.s, t, "unknown_type_like", [t.v, close])
    p.s.problems[len(p.s.problems)].put = close
  } else {
    source.wrong(p.s, t, "unknown_type", [t.v])
    hint(p, t.v)
  }
}

# Names from the library whose file is not included.
let FROM_FILES = {
  bool: "stdbool.h", true: "stdbool.h", false: "stdbool.h", size_t: "stddef.h",
  FILE: "stdio.h", uint8_t: "stdint.h", uint16_t: "stdint.h",
  uint32_t: "stdint.h", uint64_t: "stdint.h", int8_t: "stdint.h",
  int16_t: "stdint.h", int32_t: "stdint.h", int64_t: "stdint.h",
  NULL: "stddef.h", INT_MAX: "limits.h", INT_MIN: "limits.h",
  LONG_MAX: "limits.h", LLONG_MAX: "limits.h", UINT_MAX: "limits.h",
  CHAR_BIT: "limits.h", stdin: "stdio.h", stdout: "stdio.h",
  stderr: "stdio.h", EOF: "stdio.h", RAND_MAX: "stdlib.h",
  EXIT_SUCCESS: "stdlib.h", EXIT_FAILURE: "stdlib.h", time_t: "time.h",
  clock_t: "time.h", CLOCKS_PER_SEC: "time.h", va_list: "stdarg.h",
  DBL_MAX: "float.h", FLT_MAX: "float.h", DBL_EPSILON: "float.h",
  M_PI: "math.h", INFINITY: "math.h", NAN: "math.h", errno: "errno.h",
  uintptr_t: "stdint.h", intptr_t: "stdint.h", ptrdiff_t: "stddef.h",
  wchar_t: "stddef.h"
}

fn hint(p, name) {
  file = get(FROM_FILES, name)
  if file != nil {
    n = p.s.problems[len(p.s.problems)]
    source.problem(p.s, "note", n.loc, "include_for", [name, file], n.size)
  }
}

fn type_names(p) {
  names = [
    "int", "char", "float", "double", "void", "long", "short", "unsigned",
    "signed", "struct", "union", "enum", "const", "static", "extern",
    "typedef", "return", "while", "for", "if", "switch", "break", "continue"
  ]
  scope = p.scope
  while scope != nil {
    for name, v in scope.names {
      if v.k == "typedef" and not starts_with(name, "__") {
        push(names, name)
      }
    }
    scope = scope.up
  }
  return names
}

# The name closest to one that was mistyped, or nil. For a name of one letter
# every other one would be as close.
fn close_to(word, names) {
  best = nil
  least = 3
  if len(word) == 1 {
    return nil
  }
  for name in names {
    apart = abs(len(name) - len(word))
    long = max(len(name), len(word))
    # A third of the letters may be wrong.
    most = floor((long + 2) / 3)
    if apart <= 1 {
      most = max(floor(long / 3), 1)
    }
    most = min(most, least)
    if apart <= most and name != word {
      d = distance(word, name, most)
      if d <= most {
        best = name
        least = d - 1
        if least < 1 {
          return best
        }
      }
    }
  }
  return best
}

# How many letters have to be changed, added, left out or swapped.
fn distance(a, b, most) {
  before_last = []
  last = []
  for j in 0..len(b) {
    push(last, j)
  }
  for i in 1..len(a) {
    row = [i]
    for j in 1..len(b) {
      cost = 1
      if a[i] == b[j] {
        cost = 0
      }
      d = last[j] + cost
      if last[j + 1] + 1 < d {
        d = last[j + 1] + 1
      }
      if row[j] + 1 < d {
        d = row[j] + 1
      }
      if i > 1 and j > 1 and a[i] == b[j - 1] and a[i - 1] == b[j] {
        if before_last[j - 1] + 1 < d {
          d = before_last[j - 1] + 1
        }
      }
      push(row, d)
    }
    before_last = last
    last = row
  }
  return last[len(b) + 1]
}

# What comes before the names of a declaration: the type, and words like
# static. Returns {t, storage, inline, align, tok}.
fn specifiers(p) {
  d = {t: nil, storage: "", inline: false, align: nil, tok: p.t, packed: false, bare: false, runs: nil}
  # How often each of the words was there that make a type together.
  n = {
    void: 0, char: 0, short: 0, int: 0, long: 0, float: 0, double: 0,
    signed: 0, unsigned: 0, _Bool: 0
  }
  plain = 0
  is_const = false
  while true {
    t = p.t
    if t.k == "id" {
      if d.t != nil or plain > 0 {
        break
      }
      v = find(p, t.v)
      if v == nil or v.k != "typedef" {
        break
      }
      d.t = v.t
      advance(p)
      continue
    }
    if t.k != "kw" {
      break
    }
    w = t.v
    if has(n, w) {
      if d.t != nil {
        source.wrong(p.s, t, "two_types", [])
      }
      n[w] += 1
      plain += 1
      advance(p)
    } else if w == "const" {
      is_const = true
      advance(p)
    } else if w in ["volatile", "restrict", "_Atomic", "__extension__", "_Thread_local", "_Complex"] {
      if w == "_Complex" {
        source.fatal(p.s, t, "not_yet", ["_Complex"])
      }
      advance(p)
      if w == "_Atomic" and is(p, "(") {
        advance(p)
        d.t = type_name(p)
        need(p, ")")
      }
    } else if w in ["typedef", "static", "extern", "auto", "register"] {
      if d.storage != "" and d.storage != w {
        source.wrong(p.s, t, "two_storage", [])
      }
      d.storage = w
      advance(p)
    } else if w == "inline" or w == "_Noreturn" {
      d.inline = d.inline or w == "inline"
      advance(p)
    } else if w == "_Alignas" {
      advance(p)
      need(p, "(")
      if is_type(p) {
        d.align = types.align_of(type_name(p))
      } else {
        d.align = whole_constant(p, conditional(p), "align_constant")
      }
      need(p, ")")
    } else if w == "__attribute__" {
      attributes(p, d)
    } else if w == "struct" or w == "union" {
      if d.t != nil or plain > 0 {
        source.wrong(p.s, t, "two_types", [])
      }
      d.t = struct_type(p)
    } else if w == "enum" {
      if d.t != nil or plain > 0 {
        source.wrong(p.s, t, "two_types", [])
      }
      d.t = enum_type(p)
    } else if w == "typeof" {
      advance(p)
      need(p, "(")
      if is_type(p) {
        d.t = type_name(p)
      } else {
        d.t = expression(p).t
      }
      need(p, ")")
    } else {
      break
    }
  }
  if d.t == nil {
    d.t = plain_type(p, n, plain, d)
  }
  if is_const {
    d.t = types.with_const(d.t)
  }
  return d
}

fn plain_type(p, n, plain, d) {
  signed = n.signed > 0
  unsigned = n.unsigned > 0
  words = plain - n.signed - n.unsigned
  if signed and unsigned {
    source.wrong(p.s, d.tok, "signed_unsigned", [])
  }
  if n.void == 1 and plain == 1 {
    return types.VOID
  }
  if n._Bool == 1 and plain == 1 {
    return types.BOOL
  }
  if n.float == 1 and plain == 1 {
    return types.FLOAT
  }
  if n.double == 1 and words == 1 and not signed and not unsigned {
    return types.DOUBLE
  }
  if n.double == 1 and n.long == 1 and words == 2 and not signed and not unsigned {
    return types.LDOUBLE
  }
  if n.char == 1 and words == 1 {
    if unsigned {
      return types.UCHAR
    }
    if signed {
      return types.SCHAR
    }
    return types.CHAR
  }
  if n.short == 1 and words == 1 + n.int and n.int <= 1 {
    if unsigned {
      return types.USHORT
    }
    return types.SHORT
  }
  if n.long == 1 and words == 1 + n.int and n.int <= 1 {
    if unsigned {
      return types.ULONG
    }
    return types.LONG
  }
  if n.long == 2 and words == 2 + n.int and n.int <= 1 {
    if unsigned {
      return types.ULLONG
    }
    return types.LLONG
  }
  if words == n.int and n.int <= 1 {
    if plain == 0 {
      d.bare = true
    }
    if unsigned {
      return types.UINT
    }
    return types.INT
  }
  source.wrong(p.s, d.tok, "two_types", [])
  return types.INT
}

# __attribute__((…)): most of them only help the compiler.
fn attributes(p, d) {
  while is_word(p, "__attribute__") {
    advance(p)
    need(p, "(")
    need(p, "(")
    depth = 0
    while p.t.k != "eof" and (depth > 0 or not is(p, ")")) {
      if is(p, "(") {
        depth += 1
      } else if is(p, ")") {
        depth -= 1
      } else if depth == 0 and p.t.k == "id" {
        attribute(p, d, replace(p.t.v, "__", ""))
      }
      advance(p)
    }
    need(p, ")")
    need(p, ")")
  }
}

fn attribute(p, d, name) {
  if name in ["vector_size", "mode", "alias", "ifunc", "cleanup", "transparent_union", "scalar_storage_order"] {
    source.fatal(p.s, p.t, "not_yet", ["__attribute__(({name}))"])
  }
  if d == nil {
    return nil
  }
  if name == "packed" {
    d.packed = true
  } else if name == "aligned" {
    n = 16
    if p.t.next.k == "op" and p.t.next.v == "(" {
      # Its size can be written as any constant.
      at = p.t
      advance(p)
      advance(p)
      n = whole_constant(p, conditional(p), "align_constant")
      p.t = at
      p.last = at
    }
    if d.align == nil or d.align < n {
      d.align = n
    }
  } else if name == "constructor" {
    d.runs = "before"
  } else if name == "destructor" {
    d.runs = "after"
  }
}

# asm("name") after a declaration: the name for the linker.
fn linker_name(p) {
  if is_word(p, "asm") {
    advance(p)
    need(p, "(")
    skip_to_close(p)
    need(p, ")")
  }
}

# A type by itself, as in a cast or sizeof.
fn type_name(p) {
  d = specifiers(p)
  if d.bare {
    expected(p, "specifier-qualifier-list")
    return types.BAD
  }
  x = declarator(p, d.t, false)
  return x.t
}

fn new_struct(p, word, tag, tok) {
  p.count += 1
  return {id: p.count, tag: tag, word: word, members: [], size: nil, align: 1, done: false, tok: tok, open: false}
}

fn struct_type(p) {
  word = advance(p).v
  extra = {packed: false, align: nil}
  attributes(p, extra)
  tag = ""
  tok = p.t
  if is_name(p) {
    tag = advance(p).v
  } else if not is(p, "\{") {
    expected(p, "'\{'")
    return types.BAD
  }
  s = nil
  if tag != "" {
    if is(p, "\{") or is(p, ";") {
      # A new one, unless this scope has it already.
      s = get(p.scope.tags, tag)
    } else {
      s = find_tag(p, tag)
    }
    if s != nil and (not has(s, "word") or s.word != word) {
      source.wrong(p.s, tok, "wrong_tag", [tag])
      return types.BAD
    }
  }
  if s == nil {
    s = new_struct(p, word, tag, tok)
    if tag != "" {
      p.scope.tags[tag] = s
    }
  }
  t = types.new_type("struct", nil, nil)
  t.s = s
  if is(p, "\{") {
    if s.done or s.open {
      source.wrong(p.s, tok, "struct_again", [word + " " + tag])
      s = new_struct(p, word, tag, tok)
      t.s = s
    }
    s.open = true
    read_members(p, s, extra)
    attributes(p, extra)
    lay_out(s, extra)
    s.done = true
    s.open = false
  }
  return t
}

fn read_members(p, s, extra) {
  need(p, "\{")
  seen = {}
  while not is(p, "\}") {
    if p.t.k == "eof" {
      expected(p, "'\}'")
      return nil
    }
    if took(p, ";") {
      continue
    }
    if is_word(p, "_Static_assert") {
      static_assert(p)
      continue
    }
    if not is_type(p) {
      if is_unknown_type(p) {
        unknown_type(p)
        recover(p)
      } else {
        expected(p, "specifier-qualifier-list")
      }
      continue
    }
    d = specifiers(p)
    if is(p, ";") {
      if d.t.k == "struct" and d.t.s.tag == "" {
        # Its members count as members of this one.
        push(s.members, {name: "", t: d.t, at: 0, bits: nil, from: 0, tok: d.tok, align: d.align, packed: false})
        for m in d.t.s.members {
          note_member(p, seen, m)
        }
      } else {
        source.warn(p.s, d.tok, "declares_nothing", [])
      }
      advance(p)
      continue
    }
    while true {
      name = ""
      tok = p.t
      t = d.t
      if not is(p, ":") {
        x = declarator(p, d.t, true)
        name = x.name
        t = x.t
        if x.tok != nil {
          tok = x.tok
        }
      }
      bits = nil
      if took(p, ":") {
        bits = constant_for(p, conditional(p), "bits_constant", name)
        if not types.is_int(t) {
          source.wrong(p.s, tok, "bits_type", [name])
          bits = nil
        } else if bits > 8 * t.size or bits < 0 {
          source.wrong(p.s, tok, "bits_many", [name])
          bits = 8 * t.size
        }
      }
      own = {packed: d.packed, align: d.align, runs: nil}
      attributes(p, own)
      if t.vla != nil {
        source.fatal(p.s, tok, "not_yet", ["an array with a variable size in a struct"])
      }
      if t.k == "func" {
        source.wrong(p.s, tok, "member_function", [name])
      } else if t.k == "void" or types.is_open(t) and t.k != "array" {
        source.wrong(p.s, tok, "member_open", [name])
        t = types.BAD
      }
      m = {name: name, t: t, at: 0, bits: bits, from: 0, tok: tok, align: own.align, packed: own.packed}
      note_member(p, seen, m)
      push(s.members, m)
      if not took(p, ",") {
        break
      }
    }
    if not need(p, ";") {
      recover(p)
    }
  }
  need(p, "\}")
}

fn note_member(p, seen, m) {
  if m.name != "" {
    if has(seen, m.name) {
      source.wrong(p.s, m.tok, "member_twice", [m.name])
    }
    seen[m.name] = true
  }
}

# Gives every member its place.
fn lay_out(s, extra) {
  at = 0
  # The first free bit after the last member with only some bits.
  bit = 0
  most = 0
  for m in s.members {
    align = types.align_of(m.t)
    if extra.packed or m.packed {
      align = 1
    }
    if m.align != nil and m.align > align {
      align = m.align
    }
    size = types.size_of(m.t)
    if size == nil {
      # An array whose size is not known, at the end.
      size = 0
    }
    if m.bits != nil {
      all = 8 * size
      if m.bits == 0 {
        bit = types.round_up(bit, all)
        at = types.round_up(bit, 8) / 8
        continue
      }
      if s.word == "union" {
        bit = 0
      }
      if floor(bit / all) != floor((bit + m.bits - 1) / all) and not extra.packed {
        bit = types.round_up(bit, all)
      }
      m.at = floor(bit / all) * size
      m.from = bit - 8 * m.at
      if extra.packed {
        m.at = floor(bit / 8)
        m.from = bit mod 8
      }
      bit += m.bits
      at = types.round_up(bit, 8) / 8
      if m.name == "" {
        align = 1
      }
    } else {
      if s.word == "union" {
        at = 0
      }
      at = types.round_up(at, align)
      m.at = at
      at += size
      bit = 8 * at
    }
    if align > s.align {
      s.align = align
    }
    if at > most {
      most = at
    }
  }
  if extra.align != nil and extra.align > s.align {
    s.align = extra.align
  }
  s.size = types.round_up(most, s.align)
}

fn enum_type(p) {
  advance(p)
  attributes(p, nil)
  tag = ""
  tok = p.t
  if is_name(p) {
    tag = advance(p).v
  }
  if not is(p, "\{") {
    if tag == "" {
      expected(p, "identifier")
      return types.INT
    }
    e = find_tag(p, tag)
    if e == nil {
      # GNU: it can come later.
      e = {t: new_enum(p, tag)}
      e.t.size = nil
      p.scope.tags[tag] = e
    }
    if has(e, "word") {
      source.wrong(p.s, tok, "wrong_tag", [tag])
      return types.INT
    }
    return e.t
  }
  advance(p)
  t = nil
  old = get(p.scope.tags, tag)
  if tag != "" and old != nil and not has(old, "word") and old.t.size == nil {
    t = old.t
    t.size = 4
  } else {
    t = new_enum(p, tag)
  }
  next = 0
  while not is(p, "\}") {
    if not is_name(p) {
      expected(p, "identifier")
      break
    }
    name = advance(p)
    attributes(p, nil)
    if took(p, "=") {
      next = constant_for(p, conditional(p), "enum_constant", name.v)
    }
    if next < 0 {
      t.signed = true
    }
    old = get(p.scope.names, name.v)
    if old != nil {
      again(p, name, old, types.INT)
    }
    v = declare(p, name.v, new_name("const", name.v, types.INT, name))
    v.value = next
    if next > 2147483647 or next < -2147483648 {
      v.t = types.LONG
      t.size = 8
      t.rank = 4
    }
    next += 1
    if not took(p, ",") {
      break
    }
  }
  if not need(p, "\}") {
    recover(p)
  }
  attributes(p, nil)
  if tag != "" {
    p.scope.tags[tag] = {t: t}
  }
  return t
}

fn new_enum(p, tag) {
  t = types.copy(types.UINT)
  p.count += 1
  t.id = p.count
  t.name = "enum " + tag
  if tag == "" {
    t.name = "enum <anonymous>"
  }
  return t
}

# ---------------------------------------------------------------- declarators

# What is around a name in a declaration: * before it, [] and () after it.
# Returns {name, t, tok, params}.
fn declarator(p, t, needs_name) {
  while is(p, "*") {
    advance(p)
    t = types.pointer(t)
    while p.t.k == "kw" and p.t.v in ["const", "volatile", "restrict", "_Atomic"] {
      if advance(p).v == "const" {
        t = types.with_const(t)
      }
    }
    attributes(p, nil)
  }
  attributes(p, nil)
  if is(p, "(") and is_nested(p) {
    # int (*f)(int): first what comes after the ), then what is inside.
    advance(p)
    start = p.t
    skip_to_close(p)
    need(p, ")")
    outer = suffix(p, t, nil)
    after = p.t
    last = p.last
    p.t = start
    x = declarator(p, outer.t, needs_name)
    need(p, ")")
    p.t = after
    p.last = last
    if x.params == nil {
      x.params = outer.params
    }
    return x
  }
  x = {name: "", t: t, tok: nil, params: nil}
  if is_name(p) {
    x.tok = advance(p)
    x.name = x.tok.v
  } else if needs_name {
    if p.t.k == "num" or p.t.k == "kw" or p.t.k == "op" or p.t.k == "eof" {
      source.wrong(p.s, p.t, "expected", ["identifier or '('", before(p.t)])
      x.tok = p.t
      if p.t.k != "op" and p.t.k != "eof" {
        advance(p)
      }
    }
  }
  y = suffix(p, t, x.tok)
  x.t = y.t
  x.params = y.params
  return x
}

# Whether ( starts a part of the declarator, and not the parameters of a
# function without a name.
fn is_nested(p) {
  t = p.t.next
  if t.k == "op" and (t.v == "*" or t.v == "(" or t.v == "[" or t.v == "^") {
    return true
  }
  if t.k == "kw" and t.v == "__attribute__" {
    return true
  }
  return t.k == "id" and not starts_type(p, t)
}

fn skip_to_close(p) {
  depth = 0
  while p.t.k != "eof" and (depth > 0 or not is(p, ")")) {
    if is(p, "(") {
      depth += 1
    } else if is(p, ")") {
      depth -= 1
    }
    advance(p)
  }
}

# [3][4] or (int a, int b) after a name.
fn suffix(p, t, tok) {
  if is(p, "[") {
    advance(p)
    while p.t.k == "kw" and p.t.v in ["static", "const", "restrict", "volatile"] {
      advance(p)
    }
    n = nil
    open = p.t
    if not is(p, "]") {
      if is(p, "*") and p.t.next.v == "]" {
        advance(p)
      } else {
        n = assignment(p)
      }
    }
    if not need(p, "]") {
      while not is(p, "]") and not is(p, ";") and not is(p, "\}") and p.t.k != "eof" {
        advance(p)
      }
      took(p, "]")
    }
    x = suffix(p, t, tok)
    a = types.array(x.t, nil)
    if x.t.k == "func" {
      source.wrong(p.s, open, "array_of_functions", [])
    } else if x.t.k == "void" {
      source.wrong(p.s, open, "array_of_voids", [])
      a.of = types.INT
    } else if x.t.k == "array" and x.t.count == nil and x.t.vla == nil {
      source.wrong(p.s, open, "array_of_open", [])
      x.t.count = 1
    }
    if n != nil {
      if n.t.k == "bad" {
        a.count = 1
      } else if not types.is_int(n.t) {
        source.wrong(p.s, open, "size_not_int", [named(tok)])
        a.count = 1
      } else if n.k == "num" {
        a.count = n.v
        if n.v < 0 {
          source.wrong(p.s, open, "size_negative", [named(tok)])
          a.count = 1
        }
      } else if p.fn_now == nil and p.sizes == nil {
        source.wrong(p.s, tok_or(tok, open), "size_not_constant", [named(tok)])
        a.count = 1
      } else {
        a.vla = values.as_type(values.value(p, n), types.LONG)
        if p.sizes != nil {
          # What it is now: the variables in it can change later.
          h = hidden(p, a.vla)
          push(p.sizes, h)
          a.vla = h.get
        }
      }
    }
    if a.vla == nil and x.t.k == "array" and x.t.vla != nil {
      # A known number of items whose size is found out later.
      a.vla = values.number(a.count, types.LONG, open)
    }
    if a.vla != nil {
      a.count = nil
    }
    return {t: a, params: x.params}
  }
  if is(p, "(") {
    x = parameters(p)
    y = suffix(p, t, tok)
    if y.t.k == "func" or y.t.k == "array" {
      source.wrong(p.s, tok_or(tok, p.t), "function_returns", [named(tok), y.t.k])
      y.t = types.INT
    }
    f = types.func_type(y.t, x.t, x.rest)
    f.names = x
    return {t: f, params: x}
  }
  return {t: t, params: nil}
}

fn named(tok) {
  if tok == nil {
    return "type name"
  }
  return tok.v
}

fn tok_or(tok, other) {
  if tok == nil {
    return other
  }
  return tok
}

# The parameters of a function: {t: their types or nil, items: their
# names, rest, old: only names, whose types come later}.
fn parameters(p) {
  advance(p)
  x = {t: [], items: [], rest: false, old: false, sizes: []}
  if took(p, ")") {
    x.t = nil
    return x
  }
  if is_word(p, "void") and p.t.next.v == ")" and p.t.next.k == "op" {
    advance(p)
    advance(p)
    return x
  }
  if is_name(p) and not is_type(p) and p.t.next.k == "op" and p.t.next.v in [",", ")"] and not is_unknown_type(p) {
    # int f(a, b) int a; int b; \{ … }
    x.old = true
    x.t = nil
    while is_name(p) {
      push(x.items, {name: p.t.v, t: types.INT, tok: p.t})
      advance(p)
      if not took(p, ",") {
        break
      }
    }
    need(p, ")")
    return x
  }
  open_scope(p)
  sizes = p.sizes
  p.sizes = x.sizes
  while true {
    if took(p, "...") {
      x.rest = true
      break
    }
    if not is_type(p) {
      if is_name(p) {
        unknown_type(p)
        advance(p)
        while is(p, "*") {
          advance(p)
        }
        if is_name(p) {
          push(x.items, {name: p.t.v, t: types.BAD, tok: p.t})
          push(x.t, types.BAD)
          advance(p)
        }
        if took(p, ",") {
          continue
        }
        break
      }
      source.wrong(p.s, p.t, "expected", ["declaration specifiers or '...'", before(p.t)])
      while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, ";") {
        advance(p)
      }
      break
    }
    d = specifiers(p)
    y = declarator(p, d.t, false)
    t = y.t
    if t.k == "array" {
      # It is the address of the first item.
      t = types.pointer(t.of)
    } else if t.k == "func" {
      t = types.pointer(t)
    } else if t.k == "void" {
      source.wrong(p.s, tok_or(y.tok, d.tok), "void_parameter", [])
      t = types.BAD
    }
    attributes(p, nil)
    push(x.t, types.without_const(t))
    push(x.items, {name: y.name, t: t, tok: tok_or(y.tok, d.tok)})
    if y.name != "" {
      # A later one can use it for its size: int a[n].
      v = declare(p, y.name, new_name("local", y.name, t, y.tok))
      x.items[len(x.items)].v = v
    }
    if not took(p, ",") {
      break
    }
  }
  p.sizes = sizes
  close_scope(p)
  if not took(p, ")") {
    source.wrong(p.s, p.t, "expected", ["';', ',' or ')'", before(p.t)])
    while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, ";") {
      advance(p)
    }
    took(p, ")")
  }
  return x
}

# ---------------------------------------------------------------- outside of functions

fn outside(p) {
  if took(p, ";") {
    return nil
  }
  if is_word(p, "_Static_assert") {
    static_assert(p)
    return nil
  }
  if is_word(p, "asm") {
    asm_statement(p)
    return nil
  }
  if is_unknown_type(p) {
    unknown_type(p)
    advance(p)
    # Read the rest as if it were an int, to find what else is wrong.
    declaration_of(p, {
      t: types.BAD, storage: "", inline: false, align: nil, tok: p.t,
      packed: false, bare: false, runs: nil
    })
    return nil
  }
  if not is_type(p) and not is_name(p) and not is(p, "*") and not is(p, "(") {
    source.wrong(p.s, p.t, "expected", ["identifier or '('", before(p.t)])
    if is(p, "\}") {
      advance(p)
    } else {
      recover(p)
    }
    return nil
  }
  d = specifiers(p)
  if took(p, ";") {
    if d.t.k != "struct" and not starts_with(d.t.name, "enum") {
      source.warn(p.s, d.tok, "useless", [types.shown(d.t)])
    }
    return nil
  }
  declaration_of(p, d)
}

# The names of a declaration, or a function with its body.
fn declaration_of(p, d) {
  first = true
  while true {
    # Another type here: the ; after the one before is missing.
    if first and p.t.k == "kw" and has(TYPE_WORDS, p.t.v) and d.t.k == "struct" {
      source.wrong(p.s, p.t, "expected", ["';', identifier or '('", before(p.t)])
      return nil
    }
    if p.fn_now != nil {
      p.sizes = []
    }
    x = declarator(p, d.t, true)
    if p.sizes != nil {
      for h in p.sizes {
        push(p.pending, {k: "expr", tok: h.set.tok, e: h.set})
      }
    }
    p.sizes = nil
    linker_name(p)
    attributes(p, d)
    if x.tok == nil {
      recover(p)
      return nil
    }
    if x.name == "" {
      recover(p)
      return nil
    }
    if x.t.k == "func" and first and x.params != nil and d.storage != "typedef" {
      if is(p, "\{") or x.params.old and not is(p, ";") and not is(p, ",") {
        define_function(p, d, x)
        return nil
      }
    }
    if d.bare and d.storage != "typedef" {
      source.warn(p.s, x.tok, "implicit_int", [x.name])
    }
    has_value = is(p, "=")
    declare_name(p, d, x)
    first = false
    if not took(p, ",") {
      break
    }
  }
  if is(p, ";") {
    advance(p)
    return nil
  }
  if not has_value and x.t.k != "func" {
    source.wrong(p.s, p.t, "expected", ["'=', ',', ';', 'asm' or '__attribute__'", before(p.t)])
  } else if x.t.k == "func" and is_word_or_name(p) {
    need(p, ";")
    return nil
  } else {
    source.wrong(p.s, p.t, "expected", ["',' or ';'", before(p.t)])
  }
  if source.line_of(p.t.loc) == source.line_of(p.last.loc) or not is_type(p) {
    recover(p)
  }
}

fn is_word_or_name(p) {
  return p.t.k == "kw" or p.t.k == "id" or p.t.k == "num"
}

# One name of a declaration, with what it starts with.
fn declare_name(p, d, x) {
  t = x.t
  if d.storage == "typedef" {
    old = get(p.scope.names, x.name)
    if old != nil and (old.k != "typedef" or not types.same(old.t, t)) {
      again(p, x.tok, old, t)
    }
    declare(p, x.name, new_name("typedef", x.name, t, x.tok))
    return nil
  }
  if t.k == "func" {
    v = named_function(p, x.tok, t, d.storage == "static")
    p.scope.names[x.name] = v
    if d.runs != nil {
      v.runs = d.runs
    }
    if is(p, "=") {
      source.wrong(p.s, x.tok, "function_value", [x.name])
      advance(p)
      initial(p, types.INT)
    }
    return v
  }
  if p.fn_now == nil or d.storage == "extern" or d.storage == "static" {
    return declare_object(p, d, x)
  }
  return declare_local(p, d, x)
}

# A function that is declared, defined or called: the same record each time.
fn named_function(p, tok, t, is_static) {
  name = tok.v
  old = get(p.top.names, name)
  if old == nil {
    old = get(p.named, name)
  }
  if old != nil {
    if old.k != "fn" or not types.same(old.t, t) {
      if old.k == "fn" and has(p.implicit, name) {
        source.warn(p.s, tok, "conflicting", [name, types.shown(t)])
        previous(p, old, "implicit_before")
        old.t = t
      } else if old.k == "fn" and p.s.files[source.file_of(old.tok.loc)].system {
        source.warn(p.s, tok, "conflicting_builtin", [name, types.shown(old.t)])
        # The program has its own.
        old = nil
      } else {
        again(p, tok, old, t)
        return old
      }
    } else if old.t.params == nil and t.params != nil {
      old.t = t
    }
    if old != nil {
      return old
    }
  }
  v = new_name("fn", name, t, tok)
  v.external = true
  v.static = is_static
  v.system = p.s.files[source.file_of(tok.loc)].system
  p.named[name] = v
  return v
}

# The name has another meaning already.
fn again(p, tok, old, t) {
  if old.k == "fn" and old.body != nil and t.k == "func" and types.same(old.t, t) or old.k in ["local", "object"] and types.same(old.t, t) {
    source.wrong(p.s, tok, "redefinition", [tok.v])
  } else if old.k == "const" or old.k == "typedef" or old.k == "fn" and t.k != "func" or old.k != "fn" and t.k == "func" {
    source.wrong(p.s, tok, "other_kind", [tok.v])
  } else {
    source.wrong(p.s, tok, "conflicting", [tok.v, types.shown(t)])
  }
  word = "previous_declaration"
  if old.k == "fn" and old.body != nil or old.k == "object" and old.items != nil {
    word = "previous_definition"
  }
  previous(p, old, word)
}

fn previous(p, old, id) {
  if old.tok != nil {
    source.note(p.s, old.tok, id, [old.name, types.shown(old.t)])
  }
}

fn new_object(p, name, t, tok) {
  v = new_name("object", name, t, tok)
  p.count += 1
  v.id = p.count
  push(p.objects, v)
  return v
}

# A variable with a fixed address.
fn declare_object(p, d, x) {
  t = x.t
  if t.k == "void" {
    source.wrong(p.s, x.tok, "void_variable", [x.name])
    t = types.BAD
  }
  if t.vla != nil {
    source.wrong(p.s, x.tok, "storage_not_constant", [x.name])
    t = types.array(t.of, 1)
  }
  inside = p.fn_now != nil
  v = nil
  if not inside or d.storage == "extern" {
    v = get(p.named, x.name)
    if v == nil {
      v = get(p.top.names, x.name)
    }
    if v != nil and (v.k != "object" or not types.same(v.t, t)) {
      again(p, x.tok, v, t)
      v = nil
    } else if v != nil {
      if v.t.k == "array" and v.t.count == nil {
        v.t = t
      }
    }
  } else {
    old = get(p.scope.names, x.name)
    if old != nil {
      again(p, x.tok, old, t)
    }
  }
  if v == nil {
    v = new_object(p, x.name, t, x.tok)
    v.external = true
    v.static = d.storage == "static"
    if not inside or d.storage == "extern" {
      p.named[x.name] = v
    }
  }
  declare(p, x.name, v)
  if d.align != nil {
    v.align = d.align
  }
  if d.storage != "extern" {
    v.external = false
  }
  if is(p, "=") {
    if v.items != nil {
      again(p, x.tok, v, t)
    }
    v.tok = x.tok
    v.external = false
    advance(p)
    y = initial(p, v.t)
    v.t = y.t
    v.items = y.items
    v.most = y.most
    for i in y.items {
      check_constant(p, i)
    }
  } else if v.t.k != "array" and types.is_open(v.t) and v.t.k != "bad" and (inside or v.static) {
    source.wrong(p.s, x.tok, "storage_unknown", [x.name])
    v.t = types.BAD
  }
  return v
}

# After everything was read: what still has no size.
fn check_static(p) {
  for v in p.objects {
    if not v.external and types.size_of(v.t) == nil {
      if v.t.k == "array" and types.size_of(v.t.of) != nil {
        source.warn(p.s, v.tok, "array_one", [v.name])
        v.t = types.array(v.t.of, 1)
      } else {
        source.wrong(p.s, v.tok, "storage_unknown", [v.name])
        v.t = types.INT
      }
    }
  }
}

fn static_assert(p) {
  tok = advance(p)
  need(p, "(")
  e = conditional(p)
  text = nil
  if took(p, ",") {
    if p.t.k == "str" {
      text = advance(p).v
    }
  }
  need(p, ")")
  need(p, ";")
  if e.k != "num" {
    source.wrong(p.s, tok, "assert_constant", [])
  } else if e.v == 0 {
    if text == nil {
      source.wrong(p.s, tok, "assert_failed", [])
    } else {
      source.wrong(p.s, tok, "assert_failed_text", [text])
    }
  }
}

# ---------------------------------------------------------------- functions

fn define_function(p, d, x) {
  v = named_function(p, x.tok, x.t, d.storage == "static")
  if v.k != "fn" {
    v = new_name("fn", x.name, x.t, x.tok)
  }
  if v.body != nil {
    again(p, x.tok, v, x.t)
    v = new_name("fn", x.name, x.t, x.tok)
  }
  if d.bare {
    source.warn(p.s, x.tok, "implicit_result", [])
  }
  v.t = x.t
  v.tok = x.tok
  v.external = false
  v.system = false
  v.old = x.params.old
  v.static = v.static or d.storage == "static"
  if p.fn_now != nil {
    source.fatal(p.s, x.tok, "not_yet", ["a function inside a function"])
  }
  if d.runs != nil {
    v.runs = d.runs
  }
  if v.runs == "after" {
    p.at_exit = library_function(p, "atexit")
    p.at_exit.used = true
  }
  p.top.names[x.name] = v
  p.fn_now = v
  p.s.inside = x.name
  p.reported = {}
  v.locals = []
  v.labels = {}
  v.gotos = []
  v.taken = []
  v.jumps = []
  v.params = []
  # What comes before its body: sizes of arrays, and parameters that the
  # caller gave as a larger type.
  before_it = []
  open_scope(p)
  if x.params.old {
    # The types of the parameters come before the body.
    for item in x.params.items {
      item.v = declare(p, item.name, new_name("local", item.name, item.t, item.tok))
    }
    p.sizes = x.params.sizes
    while is_type(p) {
      e = specifiers(p)
      while true {
        y = declarator(p, e.t, true)
        for item in x.params.items {
          if item.name == y.name {
            item.t = y.t
            if y.t.k == "array" {
              item.t = types.pointer(y.t.of)
            } else if y.t.k == "func" {
              item.t = types.pointer(y.t)
            }
            item.v.t = item.t
          }
        }
        if not took(p, ",") {
          break
        }
      }
      need(p, ";")
    }
    p.sizes = nil
    p.scope.names = {}
  }
  if x.t.of.k == "struct" and x.t.of.s.size == nil {
    source.wrong(p.s, x.tok, "result_open", [])
  }
  for item in x.params.items {
    if item.name == "" {
      source.warn(p.s, item.tok, "no_parameter_name", [])
    }
    if item.name != "" and has(p.scope.names, item.name) {
      source.wrong(p.s, item.tok, "parameter_twice", [item.name])
    }
    y = get(item, "v")
    if y == nil {
      y = new_name("local", item.name, item.t, item.tok)
    }
    y.t = item.t
    if y.t.k == "struct" {
      if y.t.s.size == nil {
        source.wrong(p.s, item.tok, "parameter_open", [item.name])
        y.t = types.BAD
      }
    }
    push(v.locals, y)
    if x.params.old and (y.t.k == "int" and y.t.rank < 3 or y.t.k == "float" and y.t.size == 4) {
      t = types.promoted(y.t)
      if y.t.k == "float" {
        t = types.DOUBLE
      }
      given = new_name("local", "", t, item.tok)
      given.is_param = true
      push(v.params, given)
      push(v.locals, given)
      push(before_it, {k: "expr", tok: item.tok, e: values.two("set", "=", local_node(y), values.as_type(local_node(given), y.t), y.t, item.tok)})
    } else {
      y.is_param = true
      push(v.params, y)
    }
    if item.name != "" {
      declare(p, item.name, y)
    }
  }
  for h in x.params.sizes {
    push(v.locals, h.v)
    push(before_it, {k: "expr", tok: h.set.tok, e: h.set})
  }
  if not is(p, "\{") {
    expected(p, "declaration specifiers")
    v.body = {k: "block", stmts: [], tok: p.t}
  } else {
    # The name of the function, for messages.
    text = new_name("typedef", "__func__", types.INT, x.tok)
    text.k = "func_name"
    declare(p, "__func__", text)
    declare(p, "__FUNCTION__", text)
    declare(p, "__PRETTY_FUNCTION__", text)
    v.body = block_here(p)
    if len(before_it) > 0 {
      v.body.stmts = before_it + v.body.stmts
    }
  }
  v.end = p.last
  for j in v.jumps {
    if len(v.taken) > 0 {
      push(j.block.stmts, jump_to_taken(p, j, 1, len(v.taken)))
    }
  }
  for g in v.gotos {
    if not has(v.labels, g.name) {
      source.wrong(p.s, g.tok, "label_unknown", [g.tok.v])
    }
  }
  for name in v.taken {
    if not has(v.labels, name) {
      source.wrong(p.s, v.tok, "label_unknown", [name])
    }
  }
  close_scope(p)
  push(p.functions, v)
  p.fn_now = nil
  p.s.inside = nil
}

# goto *e: the address of a label is its number among those of the function
# whose address is taken.
fn jump_to_taken(p, j, a, z) {
  if a == z {
    s = new_statement("goto", j.tok)
    s.name = p.fn_now.taken[a]
    push(p.fn_now.gotos, s)
    return s
  }
  m = floor((a + z) / 2)
  s = new_statement("if", j.tok)
  number = values.as_type(j.get, types.ULONG)
  s.c = values.compared(p, "<=", number, values.number(m, types.ULONG, j.tok), j.tok)
  s.a = jump_to_taken(p, j, a, m)
  s.b = jump_to_taken(p, j, m + 1, z)
  return s
}

# The name of a label: __label__ makes one that belongs to its block.
fn label_name(p, name) {
  scope = p.scope
  while scope != nil {
    if has(scope.labels, name) {
      return scope.labels[name]
    }
    scope = scope.up
  }
  return name
}

# A local variable.
fn declare_local(p, d, x) {
  t = x.t
  old = get(p.scope.names, x.name)
  if old != nil {
    again(p, x.tok, old, t)
  }
  if t.k == "void" {
    source.wrong(p.s, x.tok, "void_variable", [x.name])
    t = types.BAD
  }
  v = declare(p, x.name, new_name("local", x.name, t, x.tok))
  push(p.fn_now.locals, v)
  if d.align != nil {
    v.align = d.align
  }
  if t.vla != nil {
    # Its room is made when the program is here.
    p.fn_now.moves = true
    below = nil
    scope = p.scope
    while scope != nil and below == nil {
      below = scope.room
      scope = scope.up
    }
    push(p.pending, {k: "room", v: v, below: below, tok: x.tok})
    p.scope.room = v
    if is(p, "=") {
      source.wrong(p.s, x.tok, "variable_initial", [])
      advance(p)
      initial(p, types.BAD)
    }
    return v
  }
  if took(p, "=") {
    y = initial(p, t)
    v.t = y.t
    push(p.pending, {k: "init", v: v, items: y.items, tok: x.tok})
  } else {
    if t.k == "array" and t.count == nil and t.vla == nil {
      source.wrong(p.s, x.tok, "array_size_missing", [x.name])
      v.t = types.BAD
    } else if types.is_open(t) and t.k != "bad" {
      source.wrong(p.s, x.tok, "storage_unknown", [x.name])
      v.t = types.BAD
    }
  }
  v.mem = v.mem or v.t.k == "array" or v.t.k == "struct"
  return v
}

# ---------------------------------------------------------------- initial values

# What comes after =, for something of this type: {t (with its size, for an
# array without one), items: [{at, t, e, m}]}.
fn initial(p, t) {
  x = {p: p, items: [], most: 0, name: p.last}
  if t.k == "array" and p.t.k == "str" and is_char(t.of) {
    set_text(x, t, 0)
  } else if t.k == "array" and is(p, "\{") and p.t.next.k == "str" and is_char(t.of) {
    # char a[] = \{"abc"};
    if is_only_text(p.t.next) {
      advance(p)
      set_text(x, t, 0)
      took(p, ",")
      need(p, "\}")
    } else {
      set_braces(x, t, 0)
    }
  } else if is(p, "\{") {
    if t.k == "bad" {
      skip_braces(p)
    } else {
      set_braces(x, t, 0)
    }
  } else {
    e = assignment(p)
    if t.k == "array" {
      if e.t.k != "bad" {
        source.wrong(p.s, e.tok, "initializer_array", [])
      }
    } else {
      e = values.for_place(p, e, t, "initial", nil)
      push(x.items, {at: 0, t: t, e: e, m: nil})
    }
  }
  if t.k == "array" and t.count == nil {
    n = types.size_of(t.of)
    if n != nil and n > 0 {
      t = types.array(t.of, types.round_up(x.most, n) / n)
    }
  }
  return {t: t, items: x.items, most: x.most}
}

fn is_char(t) {
  return t.k == "int" and (t.size == 1 and t.rank == 1 or t.size == 4 and t.rank == 3)
}

fn is_only_text(t) {
  while t.k == "str" {
    t = t.next
  }
  if t.k == "op" and t.v == "," {
    t = t.next
  }
  return t.k == "op" and t.v == "\}"
}

fn skip_braces(p) {
  depth = 0
  while p.t.k != "eof" {
    if is(p, "\{") {
      depth += 1
    } else if is(p, "\}") {
      depth -= 1
      if depth == 0 {
        advance(p)
        return nil
      }
    }
    advance(p)
  }
}

fn reach(x, end) {
  if end > x.most {
    x.most = end
  }
}

# char a[] = "abc";
fn set_text(x, t, at) {
  p = x.p
  tok = p.t
  s = text_units(p)
  size = t.of.size
  p.text_size += (len(s.units) + 2) * size
  if s.size != size and s.size != 1 or size == 4 and s.size == 1 {
    source.wrong(p.s, tok, "wide_text", [])
    return nil
  }
  n = len(s.units)
  if t.count != nil and n > t.count {
    source.warn(p.s, tok, "text_long", [types.shown(t)])
    n = t.count
  }
  reach(x, at + (n + 1) * size)
  push(x.items, {at: at, t: t, e: {k: "units", units: s.units, size: size, count: n, tok: tok, t: t}, m: nil})
}

# \{ … } for an array, a struct or one value.
fn set_braces(x, t, at) {
  p = x.p
  open = advance(p)
  if t.k == "array" or t.k == "struct" {
    set_items(x, t, at, true)
  } else if is(p, "\}") {
    source.wrong(p.s, open, "empty_scalar", [])
  } else {
    if is(p, "\{") {
      source.warn(p.s, p.t, "braces_scalar", [])
      set_braces(x, t, at)
    } else {
      e = values.for_place(p, assignment(p), t, "initial", nil)
      push(x.items, {at: at, t: t, e: e, m: nil})
      reach(x, at + types.size_of(t))
    }
    if is(p, ",") and not (p.t.next.k == "op" and p.t.next.v == "\}") {
      source.warn(p.s, p.t.next, "excess_scalar", [])
      while not is(p, "\}") and p.t.k != "eof" {
        advance(p)
      }
    }
    took(p, ",")
  }
  if not took(p, "\}") {
    source.wrong(p.s, p.t, "expected", ["'\}'", before(p.t)])
    while p.t.k != "eof" and not is(p, ";") and not is(p, "\}") {
      advance(p)
    }
    took(p, "\}")
  }
}

fn at_end(p) {
  return is(p, "\}") or is(p, ",") and p.t.next.k == "op" and p.t.next.v == "\}" or p.t.k == "eof"
}

# The values for the items of an array or the members of a struct. Without
# braces of its own it takes only as many as it has room for.
fn set_items(x, t, at, braces) {
  p = x.p
  i = 0
  first = true
  members = nil
  if t.k == "struct" {
    members = named_members(t.s)
  }
  while true {
    if at_end(p) {
      if braces {
        took(p, ",")
      }
      break
    }
    if not first {
      if not braces and is_designator_after(p) {
        break
      }
      if is_full(t, members, i) and not braces {
        break
      }
      if not is(p, ",") {
        break
      }
      advance(p)
    }
    first = false
    if braces and (is(p, "[") or is(p, ".") or is_old_designator(p)) {
      i = designated(x, t, at, members)
      continue
    }
    if not braces and (is(p, "[") or is(p, ".")) {
      break
    }
    if is_full(t, members, i) {
      kind = "struct"
      if t.k == "array" {
        kind = "array"
      } else if t.s.word == "union" {
        kind = "union"
      }
      source.warn(p.s, p.t, "excess_" + kind, [])
      depth = 0
      while p.t.k != "eof" and (depth > 0 or not is(p, "\}")) {
        if is(p, "\{") {
          depth += 1
        } else if is(p, "\}") {
          depth -= 1
        }
        advance(p)
      }
      break
    }
    set_one(x, t, at, members, i)
    i += 1
  }
  if t.k == "array" and t.count != nil {
    reach(x, at + types.size_of(t))
  }
}

fn is_designator_after(p) {
  n = p.t.next
  return is(p, ",") and n.k == "op" and (n.v == "." or n.v == "[")
}

# GNU: \{ x: 1, y: 2 } for \{ .x = 1, .y = 2 }.
fn is_old_designator(p) {
  n = p.t.next
  return is_name(p) and n.k == "op" and n.v == ":"
}

fn is_full(t, members, i) {
  if t.k == "array" {
    return t.count != nil and i >= t.count
  }
  if t.s.word == "union" {
    return i > 0
  }
  return i >= len(members)
}

# Those that can get a value: the ones without a name are only there to
# leave some bits free, unless they are structs.
fn named_members(s) {
  found = []
  for m in s.members {
    if m.name != "" or m.t.k == "struct" {
      push(found, m)
    }
  }
  return found
}

# The value for item i of t.
fn set_one(x, t, at, members, i) {
  if t.k == "array" {
    size = types.size_of(t.of)
    if size == nil {
      size = 0
    }
    set_value(x, t.of, at + i * size, nil)
    reach(x, at + (i + 1) * size)
  } else {
    m = members[i + 1]
    set_value(x, m.t, at + m.at, m)
  }
}

fn set_value(x, t, at, m) {
  p = x.p
  if t.k == "array" and is_char(t.of) and p.t.k == "str" {
    set_text(x, t, at)
    return nil
  }
  if is(p, "\{") {
    if t.k == "array" and is_char(t.of) and p.t.next.k == "str" and is_only_text(p.t.next) {
      advance(p)
      set_text(x, t, at)
      took(p, ",")
      need(p, "\}")
      return nil
    }
    set_braces(x, t, at)
    return nil
  }
  if t.k == "array" {
    set_items(x, t, at, false)
    return nil
  }
  e = assignment(p)
  if t.k == "struct" {
    if e.t.k == "struct" {
      push(x.items, {at: at, t: t, e: values.for_place(p, e, t, "initial", nil), m: nil})
      return nil
    }
    # The value belongs to its first member.
    x.p.ready = e
    set_first(x, t, at, e)
    return nil
  }
  use = nil
  if m != nil and m.bits != nil {
    use = m
  }
  push(x.items, {at: at, t: t, e: values.for_place(p, e, t, "initial", nil), m: use})
}

# `e` was read already: it is the first value for the struct t.
fn set_first(x, t, at, e) {
  p = x.p
  members = named_members(t.s)
  if len(members) == 0 {
    return nil
  }
  m = members[1]
  if m.t.k == "struct" and e.t.k != "struct" {
    set_first(x, m.t, at + m.at, e)
  } else if m.t.k == "array" {
    set_first_item(x, m.t, at + m.at, e)
  } else {
    use = nil
    if m.bits != nil {
      use = m
    }
    push(x.items, {at: at + m.at, t: m.t, e: values.for_place(p, e, m.t, "initial", nil), m: use})
  }
  i = 1
  while is(p, ",") and not at_end(p) and not is_full(t, members, i) and not is_designator_after(p) {
    advance(p)
    set_one(x, t, at, members, i)
    i += 1
  }
}

fn set_first_item(x, t, at, e) {
  p = x.p
  size = types.size_of(t.of)
  if t.of.k == "array" {
    set_first_item(x, t.of, at, e)
  } else if t.of.k == "struct" and e.t.k != "struct" {
    set_first(x, t.of, at, e)
  } else {
    push(x.items, {at: at, t: t.of, e: values.for_place(p, e, t.of, "initial", nil), m: nil})
  }
  reach(x, at + size)
  i = 1
  while is(p, ",") and not at_end(p) and not is_full(t, nil, i) and not is_designator_after(p) {
    advance(p)
    set_one(x, t, at, nil, i)
    i += 1
  }
}

# .x = 1 or [3] = 1: returns the number of the item after it.
fn designated(x, t, at, members) {
  p = x.p
  outer = t
  next = 0
  level = 0
  # [2 ... 5] = 1 sets several items.
  more = 0
  step = 0
  m = nil
  is_old = is_old_designator(p)
  while is(p, "[") or is(p, ".") or is_old and level == 0 {
    level += 1
    if is(p, "[") {
      tok = advance(p)
      i = whole_constant(p, conditional(p), "designator_constant")
      last = i
      if took(p, "...") {
        last = whole_constant(p, conditional(p), "designator_constant")
      }
      need(p, "]")
      if t.k != "array" {
        source.wrong(p.s, tok, "designator_array", [])
        skip_value(p)
        return next
      }
      if t.count != nil and last >= t.count or i < 0 or last < i {
        source.wrong(p.s, tok, "designator_large", [])
        skip_value(p)
        return next
      }
      size = types.size_of(t.of)
      at += i * size
      t = t.of
      more = last - i
      step = size
      reach(x, at + (more + 1) * size)
      if level == 1 {
        next = last + 1
      }
      m = nil
    } else {
      took(p, ".")
      name = p.t
      if not is_name(p) {
        expected(p, "identifier")
        return 0
      }
      advance(p)
      found = nil
      if t.k == "struct" {
        found = values.find_member(t.s, name.v)
      }
      if found == nil {
        if t.k == "struct" {
          source.wrong(p.s, name, "designator_member", [types.shown(t), name.v])
        } else {
          source.wrong(p.s, name, "designator_struct", [])
        }
        skip_value(p)
        return next
      }
      if level == 1 {
        for i, k in members {
          if k.name == name.v or k.name == "" and values.find_member(k.t.s, name.v) != nil {
            next = i
          }
        }
      }
      for k in found {
        at += k.at
        t = k.t
        m = k
      }
    }
  }
  if is_old {
    advance(p)
  } else {
    need(p, "=")
  }
  n = len(x.items)
  set_value(x, t, at, m)
  added = x.items[n + 1..len(x.items)]
  for i in 1..more {
    for a in added {
      push(x.items, {at: a.at + i * step, t: a.t, e: a.e, m: a.m})
    }
  }
  if outer.k == "struct" and outer.s.word == "union" {
    return 1
  }
  return next
}

fn skip_value(p) {
  depth = 0
  while p.t.k != "eof" {
    if depth == 0 and (is(p, ",") or is(p, "\}")) {
      return nil
    }
    if is(p, "\{") or is(p, "(") {
      depth += 1
    } else if is(p, "\}") or is(p, ")") {
      depth -= 1
    }
    advance(p)
  }
}

# ---------------------------------------------------------------- statements

fn block_here(p) {
  open_scope(p)
  b = {k: "block", stmts: [], tok: advance(p), label: false}
  while took_word(p, "__label__") {
    while is_name(p) {
      p.count += 1
      p.scope.labels[p.t.v] = "{p.t.v} {p.count}"
      advance(p)
      took(p, ",")
    }
    need(p, ";")
  }
  while not is(p, "\}") {
    if p.t.k == "eof" {
      source.wrong(p.s, p.last, "expected_end", [])
      p.s.problems[len(p.s.problems)].size = 1
      close_scope(p)
      source.stop(p.s)
    }
    here = p.steps
    s = statement(p, true)
    if s != nil {
      push(b.stmts, s)
    }
    while len(p.pending) > 0 {
      push(b.stmts, p.pending[1])
      p.pending = p.pending[2..len(p.pending)]
    }
    if p.steps == here and p.t.k != "eof" and not is(p, "\}") {
      # Something that no statement starts with.
      advance(p)
    }
  }
  b.end = advance(p)
  close_scope(p)
  return b
}

fn new_statement(k, tok) {
  return {k: k, tok: tok}
}

# A statement, or nil for one that does nothing. `in_block` is whether a
# declaration may be here.
fn statement(p, in_block) {
  t = p.t
  if t.k == "op" {
    if t.v == "\{" {
      return block_here(p)
    }
    if t.v == ";" {
      advance(p)
      return nil
    }
  } else if t.k == "kw" {
    w = t.v
    if w == "if" {
      advance(p)
      s = new_statement("if", t)
      s.c = condition(p)
      s.a = body_of(p)
      s.b = nil
      if took_word(p, "else") {
        s.b = body_of(p)
      }
      return s
    }
    if w == "while" {
      advance(p)
      s = new_statement("while", t)
      s.c = condition(p)
      s.a = loop_body(p)
      return s
    }
    if w == "do" {
      advance(p)
      s = new_statement("do", t)
      s.a = loop_body(p)
      if not took_word(p, "while") {
        source.wrong(p.s, p.t, "expected", ["'while'", before(p.t)])
        recover(p)
        return s
      }
      s.c = condition(p)
      end_statement(p)
      return s
    }
    if w == "for" {
      return for_statement(p)
    }
    if w == "switch" {
      return switch_statement(p)
    }
    if w == "case" or w == "default" {
      return case_statement(p)
    }
    if w == "break" {
      advance(p)
      if p.breaks == 0 {
        source.wrong(p.s, t, "break_outside", [])
      }
      end_statement(p)
      return new_statement("break", t)
    }
    if w == "continue" {
      advance(p)
      if p.loops == 0 {
        source.wrong(p.s, t, "continue_outside", [])
      }
      end_statement(p)
      return new_statement("continue", t)
    }
    if w == "return" {
      return return_statement(p)
    }
    if w == "goto" {
      advance(p)
      if took(p, "*") {
        e = values.value(p, expression(p))
        end_statement(p)
        if e.k == "bad" {
          return nil
        }
        v = hidden(p, e)
        b = {k: "block", stmts: [{k: "expr", tok: t, e: v.set}], tok: t, label: false}
        push(p.fn_now.jumps, {block: b, get: v.get, tok: t})
        return b
      }
      s = new_statement("goto", t)
      s.name = p.t.v
      if p.t.k == "id" {
        s.name = label_name(p, p.t.v)
      }
      s.tok = p.t
      if not is_name(p) {
        expected(p, "identifier")
        return nil
      }
      advance(p)
      push(p.fn_now.gotos, s)
      end_statement(p)
      return s
    }
    if w == "else" {
      advance(p)
      source.wrong(p.s, t, "else_alone", [])
      return statement(p, in_block)
    }
    if w == "asm" {
      return asm_statement(p)
    }
    if w == "_Static_assert" {
      static_assert(p)
      return nil
    }
    if w == "__attribute__" {
      attributes(p, nil)
      return statement(p, in_block)
    }
    if w == "__extension__" and not is_type_after(p) {
      advance(p)
      return statement(p, in_block)
    }
  } else if t.k == "id" and t.next.k == "op" and t.next.v == ":" and not is_case_name(p) {
    return label_statement(p)
  }
  if is_type(p) or is_unknown_type(p) {
    if not in_block {
      if is_type(p) {
        source.wrong(p.s, t, "expected", ["expression", before(t)])
        recover(p)
        return nil
      }
    }
    declaration(p)
    return nil
  }
  s = new_statement("expr", t)
  s.e = expression(p)
  end_statement(p)
  if s.e.k == "bad" {
    return nil
  }
  return s
}

# asm("" : outputs : inputs : what else changes): there is no assembler
# here, but an empty text only tells the compiler what it must not assume.
fn asm_statement(p) {
  tok = advance(p)
  while p.t.k == "kw" and p.t.v in ["volatile", "inline", "goto"] {
    advance(p)
  }
  need(p, "(")
  text = ""
  while p.t.k == "str" {
    text += advance(p).v
  }
  if trim(replace(replace(text, "\\n", ""), "\\t", "")) != "" {
    source.fatal(p.s, tok, "not_yet", ["asm"])
  }
  b = {k: "block", stmts: [], tok: tok, label: false}
  if took(p, ":") {
    into = asm_operands(p)
    sets = []
    if took(p, ":") {
      for x in asm_operands(p) {
        found = false
        # "0" (y): the first output starts as y; [name] as well.
        for i, o in into {
          if x.how == str(i - 1) or o.name != "" and x.how == "[" + o.name + "]" {
            v = hidden(p, values.value(p, x.e))
            push(b.stmts, {k: "expr", tok: tok, e: v.set})
            push(sets, {k: "expr", tok: tok, e: values.assigned(p, o.e, v.get, tok)})
            o.set = true
            found = true
          }
        }
        if not found {
          push(b.stmts, {k: "expr", tok: tok, e: values.value(p, x.e)})
        }
      }
    }
    for o in into {
      if not o.set and o.e.k == "deref" {
        push(b.stmts, {k: "expr", tok: tok, e: o.e.a})
      }
    }
    for s in sets {
      push(b.stmts, s)
    }
  }
  skip_to_close(p)
  need(p, ")")
  end_statement(p)
  return b
}

fn asm_operands(p) {
  found = []
  while is(p, "[") or p.t.k == "str" {
    name = ""
    if took(p, "[") {
      name = advance(p).v
      need(p, "]")
    }
    how = replace(replace(advance(p).v, "=", ""), "&", "")
    need(p, "(")
    push(found, {name: name, how: how, e: expression(p), set: false})
    need(p, ")")
    if not took(p, ",") {
      break
    }
  }
  return found
}

fn is_type_after(p) {
  return starts_type(p, p.t.next)
}

fn is_case_name(p) {
  return false
}

fn declaration(p) {
  if not is_type(p) {
    unknown_type(p)
    advance(p)
    d = {
      t: types.BAD, storage: "", inline: false, align: nil, tok: p.t,
      packed: false, bare: false, runs: nil
    }
  } else {
    d = specifiers(p)
  }
  if took(p, ";") {
    if d.t.k != "struct" and d.t.k != "bad" and not starts_with(d.t.name, "enum") {
      source.warn(p.s, d.tok, "useless", [types.shown(d.t)])
    }
    return nil
  }
  declaration_of(p, d)
}

# ( … ) after if, while and so on.
fn condition(p) {
  if not need(p, "(") {
    if is(p, "\{") {
      return values.number(1, types.INT, p.t)
    }
    e = values.truth(p, expression(p))
    took(p, ")")
    return e
  }
  e = expression(p)
  if e.k != "bad" {
    e = values.truth(p, e)
  }
  if not need(p, ")") {
    while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, ";") and not is(p, "\}") {
      advance(p)
    }
    took(p, ")")
  }
  return e
}

fn body_of(p) {
  s = nil
  pending = p.pending
  p.pending = []
  open_scope(p)
  s = statement(p, false)
  if s != nil and (s.k == "label" or s.k == "case") {
    # A label belongs to the statement after it.
    b = {k: "block", stmts: [s], tok: s.tok}
    while s != nil and (s.k == "label" or s.k == "case") {
      s = statement(p, false)
      if s != nil {
        push(b.stmts, s)
      }
    }
    s = b
  }
  close_scope(p)
  p.pending = pending
  return s
}

fn loop_body(p) {
  p.loops += 1
  p.breaks += 1
  s = body_of(p)
  p.loops -= 1
  p.breaks -= 1
  return s
}

fn for_statement(p) {
  s = new_statement("for", advance(p))
  s.first = []
  s.c = nil
  s.next = nil
  s.a = nil
  open_scope(p)
  if not need(p, "(") {
    recover(p)
    close_scope(p)
    return nil
  }
  pending = p.pending
  p.pending = []
  if is_type(p) or is_unknown_type(p) {
    declaration(p)
    s.first = p.pending
  } else if not took(p, ";") {
    e = expression(p)
    if e.k != "bad" {
      push(s.first, {k: "expr", tok: e.tok, e: e})
    }
    need(p, ";")
  }
  p.pending = pending
  if not is(p, ";") {
    s.c = expression(p)
    if s.c.k != "bad" {
      s.c = values.truth(p, s.c)
    }
  }
  if not need(p, ";") {
    while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, "\}") and not is(p, ";") {
      advance(p)
    }
    took(p, ";")
  }
  if not is(p, ")") {
    s.next = expression(p)
  }
  if not need(p, ")") {
    while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, "\}") {
      advance(p)
    }
    took(p, ")")
  }
  s.a = loop_body(p)
  close_scope(p)
  return s
}

fn switch_statement(p) {
  s = new_statement("switch", advance(p))
  s.cases = []
  s.other = nil
  ok = need(p, "(")
  e = values.value(p, expression(p))
  if not need(p, ")") {
    while p.t.k != "eof" and not is(p, ")") and not is(p, "\{") and not is(p, ";") {
      advance(p)
    }
    took(p, ")")
  }
  if e.t.k != "int" {
    if e.t.k != "bad" {
      source.wrong(p.s, s.tok.next, "switch_type", [])
      p.s.problems[len(p.s.problems)].loc = e.tok.loc
    }
    e = values.number(0, types.INT, s.tok)
  }
  s.e = values.as_type(e, types.without_const(types.promoted(e.t)))
  push(p.switches, s)
  p.breaks += 1
  s.a = body_of(p)
  p.breaks -= 1
  pop(p.switches)
  return s
}

fn case_statement(p) {
  s = new_statement("case", p.t)
  s.v = nil
  s.last = nil
  s.label = true
  sw = nil
  if len(p.switches) > 0 {
    sw = p.switches[len(p.switches)]
  }
  if advance(p).v == "case" {
    s.v = whole_constant(p, conditional(p), "case_constant")
    if took(p, "...") {
      s.last = whole_constant(p, conditional(p), "case_constant")
    }
    if sw == nil {
      source.wrong(p.s, s.tok, "case_outside", [])
    } else {
      if s.v != nil {
        s.v = types.fit(sw.e.t, s.v)
      }
      if s.last != nil {
        s.last = types.fit(sw.e.t, s.last)
      }
      for c in sw.cases {
        if c.v == s.v and s.v != nil {
          source.wrong(p.s, s.tok, "case_twice", [])
          source.note(p.s, c.tok, "case_first", [])
        }
      }
      push(sw.cases, s)
    }
  } else if sw == nil {
    source.wrong(p.s, s.tok, "default_outside", [])
  } else {
    if sw.other != nil {
      source.wrong(p.s, s.tok, "default_twice", [])
      source.note(p.s, sw.other.tok, "default_first", [])
    }
    sw.other = s
  }
  if not need(p, ":") {
    took(p, ";")
  }
  return s
}

fn label_statement(p) {
  s = new_statement("label", advance(p))
  advance(p)
  attributes(p, nil)
  s.name = label_name(p, s.tok.v)
  s.label = true
  labels = p.fn_now.labels
  if has(labels, s.name) {
    source.wrong(p.s, s.tok, "label_twice", [s.tok.v])
    source.note(p.s, labels[s.name].tok, "label_first", [s.tok.v])
  }
  labels[s.name] = s
  return s
}

fn return_statement(p) {
  s = new_statement("return", advance(p))
  s.e = nil
  f = p.fn_now
  t = types.without_const(f.t.of)
  if is(p, ";") {
    if t.k != "void" and t.k != "bad" {
      source.warn(p.s, s.tok, "return_nothing", [])
      source.note(p.s, f.tok, "declared_here", [])
    }
  } else {
    e = expression(p)
    if t.k == "void" {
      if e.t.k != "void" and e.t.k != "bad" {
        source.warn(p.s, e.tok, "return_something", [])
        source.note(p.s, f.tok, "declared_here", [])
      }
      s.e = values.cast(p, e, types.VOID, e.tok)
    } else {
      s.e = values.for_place(p, e, t, "return", nil)
      if s.e.k == "address" and s.e.a.k == "local" or s.e.k == "decay" and s.e.a.k == "local" {
        x = s.e.a.v
        if not x.static {
          source.warn(p.s, e.tok, "return_local", [])
        }
      }
    }
  }
  end_statement(p)
  return s
}

# ---------------------------------------------------------------- expressions

fn expression(p) {
  e = assignment(p)
  while is(p, ",") {
    tok = advance(p)
    b = values.value(p, assignment(p))
    if e.k == "bad" or b.k == "bad" {
      e = values.bad(tok)
    } else {
      e = values.two("comma", ",", e, b, types.without_const(b.t), tok)
    }
  }
  return e
}

let CHANGES = {
  "+=": "+", "-=": "-", "*=": "*", "/=": "/", "%=": "%", "&=": "&",
  "|=": "|", "^=": "^", "<<=": "<<", ">>=": ">>"
}

fn assignment(p) {
  first = p.t
  a = conditional(p)
  if a.k == "num" or a.k == "fnum" {
    # What is known now has forgotten how it was written.
    a.first = first
    a.last = p.last
  }
  if p.t.k == "op" {
    if p.t.v == "=" {
      tok = advance(p)
      return values.assigned(p, a, assignment(p), tok)
    }
    if has(CHANGES, p.t.v) {
      tok = advance(p)
      return values.changed(p, CHANGES[tok.v], a, assignment(p), tok)
    }
  }
  return a
}

fn conditional(p) {
  c = binary(p, 1)
  if not is(p, "?") {
    return c
  }
  tok = advance(p)
  if took(p, ":") {
    # GNU: a ?: b
    b = conditional(p)
    v = hidden(p, values.value(p, c))
    return values.two("comma", ",", v.set, values.choice(p, v.get, v.get, b, tok), b.t, tok)
  }
  a = expression(p)
  if not need(p, ":") {
    return values.bad(tok)
  }
  b = conditional(p)
  return values.choice(p, c, a, b, tok)
}

# A variable without a name that keeps a value: {v, set, get}.
fn hidden(p, e) {
  t = types.without_const(e.t)
  v = new_name("local", "", t, e.tok)
  if p.fn_now != nil {
    push(p.fn_now.locals, v)
  }
  x = local_node(v)
  return {v: v, get: x, set: values.two("set", "=", x, e, t, e.tok)}
}

# The value of a local variable.
fn local_node(v) {
  x = values.node("local", v.t, v.tok)
  x.v = v
  x.lv = true
  return x
}

# How strongly the operators bind.
let LEVEL = {
  "||": 1, "&&": 2, "|": 3, "^": 4, "&": 5, "==": 6, "!=": 6, "<": 7,
  "<=": 7, ">": 7, ">=": 7, "<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10,
  "/": 10, "%": 10
}

fn binary(p, least) {
  a = cast_or_unary(p)
  while p.t.k == "op" {
    level = get(LEVEL, p.t.v, 0)
    if level < least or level == 0 {
      break
    }
    tok = advance(p)
    b = binary(p, level + 1)
    a = combined(p, tok, a, b)
  }
  return a
}

fn combined(p, tok, a, b) {
  o = tok.v
  if o == "&&" or o == "||" {
    return values.both(p, o, a, b, tok)
  }
  if LEVEL[o] == 6 or LEVEL[o] == 7 {
    return values.compared(p, o, a, b, tok)
  }
  return values.arith(p, o, a, b, tok)
}

fn cast_or_unary(p) {
  if is(p, "(") and starts_type(p, p.t.next) {
    tok = advance(p)
    t = type_name(p)
    if not need(p, ")") {
      return values.bad(tok)
    }
    if is(p, "\{") {
      return postfix(p, literal(p, t, tok))
    }
    e = cast_or_unary(p)
    return values.cast(p, e, t, tok)
  }
  return unary(p)
}

# (struct point)\{1, 2}
fn literal(p, t, tok) {
  x = initial(p, t)
  e = values.node("literal", x.t, tok)
  e.lv = true
  if p.fn_now == nil {
    v = new_object(p, "(literal)", x.t, tok)
    v.items = x.items
    for i in x.items {
      check_constant(p, i)
    }
    e.k = "object"
    e.v = v
    return e
  }
  v = new_name("local", "(literal)", x.t, tok)
  v.mem = true
  push(p.fn_now.locals, v)
  e.v = v
  e.items = x.items
  return e
}

fn unary(p) {
  t = p.t
  if t.k == "op" {
    w = t.v
    if w == "-" or w == "~" or w == "+" {
      advance(p)
      return values.negated(p, w, cast_or_unary(p), t)
    }
    if w == "!" {
      advance(p)
      return values.not_true(p, cast_or_unary(p), t)
    }
    if w == "*" {
      advance(p)
      return values.follow(p, cast_or_unary(p), t)
    }
    if w == "&" {
      advance(p)
      return values.address(p, cast_or_unary(p), t)
    }
    if w == "++" or w == "--" {
      advance(p)
      by = 1
      if w == "--" {
        by = -1
      }
      return values.stepped(p, cast_or_unary(p), by, false, t)
    }
    if w == "&&" and p.t.next.k == "id" and p.fn_now != nil {
      advance(p)
      name = label_name(p, p.t.v)
      advance(p)
      taken = p.fn_now.taken
      at = 0
      for i, x in taken {
        if x == name {
          at = i
        }
      }
      if at == 0 {
        push(taken, name)
        at = len(taken)
      }
      return values.number(at, types.VOIDS, t)
    }
  } else if t.k == "kw" {
    if t.v == "sizeof" or t.v == "_Alignof" {
      return size_of(p, advance(p))
    }
    if t.v == "__extension__" {
      advance(p)
      return cast_or_unary(p)
    }
  }
  return postfix(p, primary(p))
}

fn size_of(p, tok) {
  if is(p, "(") and starts_type(p, p.t.next) {
    advance(p)
    t = type_name(p)
    need(p, ")")
    if is(p, "\{") {
      t = postfix(p, literal(p, t, tok)).t
    }
  } else {
    e = unary(p)
    t = e.t
    if e.k == "member" and e.m.bits != nil {
      source.wrong(p.s, tok, "sizeof_bits", [])
    }
  }
  if tok.v == "_Alignof" {
    return values.number(types.align_of(t), types.ULONG, tok)
  }
  if t.k == "bad" {
    return values.bad(tok)
  }
  if t.k == "func" {
    return values.number(1, types.ULONG, tok)
  }
  if t.vla == nil and types.size_of(t) == nil {
    source.wrong(p.s, tok, "sizeof_open", [types.shown(t)])
    return values.bad(tok)
  }
  return values.size_node(p, t, tok)
}

fn postfix(p, e) {
  while p.t.k == "op" {
    t = p.t
    w = t.v
    if w == "[" {
      advance(p)
      i = expression(p)
      if not need(p, "]") {
        return values.bad(t)
      }
      e = values.item(p, e, i, t)
    } else if w == "(" {
      e = call(p, e, t)
    } else if w == "." or w == "->" {
      advance(p)
      name = p.t
      if not is_name(p) {
        source.wrong(p.s, p.t, "expected", ["identifier", before(p.t)])
        return values.bad(t)
      }
      advance(p)
      if w == "->" {
        if e.k == "bad" {
          continue
        }
        a = values.value(p, e)
        if a.t.k != "ptr" {
          source.wrong(p.s, t, "arrow_type", [types.shown(values.plain(e.t))])
          e = values.bad(t)
          continue
        }
        if a.t.of.k != "struct" {
          source.wrong(p.s, t, "member_of", [name.v])
          e = values.bad(t)
          continue
        }
        e = values.follow(p, a, t)
      }
      e = values.member(p, e, name, name, t)
    } else if w == "++" or w == "--" {
      advance(p)
      by = 1
      if w == "--" {
        by = -1
      }
      e = values.stepped(p, e, by, true, t)
    } else {
      break
    }
  }
  return e
}

# ---------------------------------------------------------------- the simplest expressions

fn primary(p) {
  t = p.t
  if t.k == "num" {
    advance(p)
    return number_here(p, t)
  }
  if t.k == "chr" {
    advance(p)
    if get(t, "prefix") != nil and t.prefix != "u8" {
      return values.number(source.character(p.s, t), types.INT, t)
    }
    return values.number(source.character(p.s, t), types.INT, t)
  }
  if t.k == "str" {
    return text_here(p)
  }
  if t.k == "id" {
    return name_here(p)
  }
  if t.k == "op" and t.v == "(" {
    advance(p)
    if is(p, "\{") {
      return body_value(p, t)
    }
    e = expression(p)
    if not need(p, ")") {
      depth = 0
      while p.t.k != "eof" and not is(p, ";") and not is(p, "\{") and not is(p, "\}") {
        if is(p, ")") and depth == 0 {
          break
        }
        advance(p)
      }
      took(p, ")")
      return values.bad(t)
    }
    return e
  }
  if t.k == "kw" and t.v == "_Generic" {
    return generic(p)
  }
  what = "expression"
  source.wrong(p.s, t, "expected", [what, before(t)])
  if t.k != "eof" and not (t.k == "op" and t.v in [";", "\}", ")", "]", ",", "\{"]) and t.k != "kw" {
    advance(p)
  }
  return values.bad(t)
}

fn number_here(p, t) {
  if source.has_point(t.v) {
    x = source.with_point(p.s, t)
    type = types.DOUBLE
    if x.f {
      type = types.FLOAT
    } else if ends_with(lower(t.v), "l") {
      type = types.LDOUBLE
    }
    return values.written(type, x, t)
  }
  x = source.whole(p.s, t)
  type = nil
  # The first type that has room for it; those without a sign only when the
  # number says so or is written in base 16, 8 or 2.
  also_u = x.base != 10
  if x.l == 0 and not x.u and x.v <= 2147483647 {
    type = types.INT
  } else if x.l == 0 and (x.u or also_u) and x.v <= 4294967295 {
    type = types.UINT
  } else if x.l <= 1 and not x.u and x.v <= 9223372036854775807 {
    type = types.LONG
  } else if x.l <= 1 and (x.u or also_u) and x.v <= 18446744073709551615 {
    type = types.ULONG
  } else if x.l == 2 and not x.u and x.v <= 9223372036854775807 {
    type = types.LLONG
  } else if x.v <= 18446744073709551615 {
    type = types.ULLONG
    if not x.u and not also_u {
      source.warn(p.s, t, "number_unsigned", [])
    }
  } else {
    source.warn(p.s, t, "number_large", [])
    type = types.ULLONG
  }
  return values.number(types.fit(type, x.v), type, t)
}

# The characters of the texts here, one after the other: {units, size}.
fn text_units(p) {
  units = []
  first = p.t
  t = p.t
  size = 1
  while t.k == "str" {
    if get(t, "prefix") != nil and t.prefix != "u8" {
      size = 4
      if t.prefix == "u" {
        size = 2
      }
    }
    t = t.next
  }
  while p.t.k == "str" {
    t = advance(p)
    for c in source.units(p.s, t, size > 1) {
      push(units, c)
    }
  }
  return {units: units, size: size, tok: first}
}

fn text_here(p) {
  x = text_units(p)
  return text_object(p, x.units, x.size, x.tok)
}

fn text_object(p, units, size, tok) {
  of = types.CHAR
  if size == 4 {
    of = types.INT
  } else if size == 2 {
    of = types.USHORT
  }
  p.text_size += (len(units) + 2) * size
  t = types.array(of, len(units) + 1)
  e = values.node("str", t, tok)
  e.units = units
  e.size = size
  e.lv = true
  e.v = nil
  return e
}

fn name_here(p) {
  t = advance(p)
  name = t.v
  v = find(p, name)
  if v == nil {
    if starts_with(name, "__builtin_") {
      e = built_in(p, t)
      if e != nil {
        return e
      }
    }
    if is(p, "(") {
      v = implicit(p, t)
    } else {
      return undeclared(p, t)
    }
  }
  if v.k == "const" {
    return values.number(v.value, v.t, t)
  }
  if v.k == "func_name" {
    units = []
    for ch in p.fn_now.name {
      source.push_utf8(units, code_point(ch))
    }
    return text_object(p, units, 1, t)
  }
  if v.k == "typedef" {
    source.wrong(p.s, t, "expected", ["expression", before(t)])
    return values.bad(t)
  }
  e = values.node(v.k, v.t, t)
  e.v = v
  e.lv = v.k != "fn"
  v.used = true
  if v.t.k == "bad" {
    return values.bad(t)
  }
  return e
}

fn undeclared(p, t) {
  if p.fn_now == nil {
    source.wrong(p.s, t, "undeclared_here", [t.v])
    return values.bad(t)
  }
  if has(p.reported, t.v) {
    return values.bad(t)
  }
  p.reported[t.v] = true
  close = close_to(t.v, known_names(p))
  if has(FROM_FILES, t.v) {
    source.wrong(p.s, t, "undeclared", [t.v])
    hint(p, t.v)
  } else if close != nil {
    source.wrong(p.s, t, "undeclared_like", [t.v, close])
    p.s.problems[len(p.s.problems)].put = close
  } else {
    source.wrong(p.s, t, "undeclared", [t.v])
  }
  if not has(p, "told_once") {
    p.told_once = true
    source.note(p.s, t, "only_once", [])
  }
  return values.bad(t)
}

fn known_names(p) {
  names = []
  scope = p.scope
  while scope != nil {
    for name, v in scope.names {
      if v.k != "typedef" and not starts_with(name, "__") {
        push(names, name)
      }
    }
    scope = scope.up
  }
  return names
}

# A function that nobody declared.
fn implicit(p, t) {
  file = library.header_of(t.v)
  if file != nil {
    source.warn(p.s, t, "implicit_function", [t.v])
    source.note(p.s, t, "include_for", [t.v, file])
    read_header(p, file)
    v = get(p.top.names, t.v)
    if v != nil {
      return v
    }
  }
  names = []
  for name in known_names(p) {
    v = find(p, name)
    if v != nil and v.k == "fn" {
      push(names, name)
    }
  }
  close = close_to(t.v, names)
  if close != nil {
    source.warn(p.s, t, "implicit_like", [t.v, close])
    p.s.problems[len(p.s.problems)].put = close
  } else {
    source.warn(p.s, t, "implicit_function", [t.v])
  }
  v = named_function(p, t, types.func_type(types.INT, nil, false), false)
  p.implicit[t.v] = true
  p.top.names[t.v] = v
  return v
}

# Reads a header that the program should have included.
fn read_header(p, file) {
  at = p.t
  last = p.last
  scope = p.scope
  now = p.fn_now
  p.t = source.header(p.s, file)
  p.scope = p.top
  p.fn_now = nil
  while p.t.k != "eof" {
    outside(p)
  }
  p.t = at
  p.last = last
  p.scope = scope
  p.fn_now = now
}

# ({ … }): the value of its last expression.
fn body_value(p, tok) {
  if p.fn_now == nil {
    source.fatal(p.s, tok, "not_yet", ["(\{ … \}) outside of a function"])
  }
  pending = p.pending
  p.pending = []
  b = block_here(p)
  p.pending = pending
  need(p, ")")
  e = values.node("body", types.VOID, tok)
  e.stmts = b.stmts
  e.a = nil
  n = len(b.stmts)
  if n > 0 and b.stmts[n].k == "expr" {
    e.a = values.value(p, pop(b.stmts).e)
    e.t = types.without_const(e.a.t)
  }
  return e
}

fn generic(p) {
  tok = advance(p)
  need(p, "(")
  e = values.value(p, assignment(p))
  t = types.without_const(e.t)
  need(p, ",")
  found = nil
  other = nil
  while true {
    if took_word(p, "default") {
      need(p, ":")
      other = assignment(p)
    } else {
      u = type_name(p)
      need(p, ":")
      x = assignment(p)
      if found == nil and types.same(t, u) and (t.k != "ptr" or t.of.const == u.of.const) {
        found = x
      }
    }
    if not took(p, ",") {
      break
    }
  }
  need(p, ")")
  if found == nil {
    found = other
  }
  if found == nil {
    source.wrong(p.s, tok, "generic_none", [types.shown(t)])
    return values.bad(tok)
  }
  return found
}

# ---------------------------------------------------------------- calls

fn arguments(p) {
  need(p, "(")
  args = []
  if not is(p, ")") {
    while true {
      push(args, assignment(p))
      if not took(p, ",") {
        break
      }
    }
  }
  if not need(p, ")") {
    while p.t.k != "eof" and not is(p, ")") and not is(p, ";") and not is(p, "\{") and not is(p, "\}") {
      advance(p)
    }
    took(p, ")")
    return nil
  }
  return args
}

fn call(p, f, tok) {
  args = arguments(p)
  if args == nil or f.k == "bad" {
    return values.bad(tok)
  }
  for a in args {
    if a.k == "bad" {
      return values.bad(tok)
    }
  }
  if f.k == "fn" and f.v.external and f.v.name == "alloca" and len(args) == 1 {
    # Without <alloca.h>, which makes it __builtin_alloca.
    f.v.used = false
    return take_room(p, args[1], tok)
  }
  t = f.t
  if t.k == "ptr" {
    t = t.of
  }
  if t.k != "func" {
    if f.k == "local" or f.k == "object" {
      source.wrong(p.s, f.tok, "not_function", [f.v.name])
      if f.v.tok != nil {
        source.note(p.s, f.v.tok, "declared_here", [])
      }
    } else {
      source.wrong(p.s, f.tok, "not_function_value", [])
    }
    return values.bad(tok)
  }
  name = values.text_of(f)
  declared = nil
  if f.k == "fn" and f.v.tok != nil {
    declared = f.v.tok
  }
  e = values.node("call", types.without_const(t.of), f.tok)
  e.v = nil
  e.f = nil
  if f.k == "fn" {
    e.v = f.v
  } else {
    e.f = values.value(p, f)
  }
  e.args = []
  # How many of them belong to parameters; the others come after the ...
  e.fixed = len(args)
  params = t.params
  if params != nil {
    if len(args) < len(params) or len(args) > len(params) and not t.rest {
      id = "args_few"
      if len(args) > len(params) {
        id = "args_many"
      }
      source.wrong(p.s, f.tok, id, [name])
      if declared != nil {
        source.note(p.s, declared, "declared_here", [])
      }
      return values.bad(tok)
    }
    e.fixed = len(params)
  }
  for i, a in args {
    if params != nil and i <= len(params) {
      where = {n: i, name: name, tok: nil}
      if t.names != nil and i <= len(t.names.items) {
        where.tok = t.names.items[i].tok
      }
      push(e.args, values.for_place(p, a, params[i], "argument", where))
    } else {
      push(e.args, values.usual_argument(p, a))
    }
  }
  if f.k == "fn" and has(FORMATS, name) and (f.v.external or f.v.system) {
    check_format(p, FORMATS[name], e)
  }
  if p.fn_now != nil and (t.rest or e.t.k == "struct" or any(e.args, a => a.t.k == "struct")) {
    p.fn_now.frame = true
  }
  if e.t.k == "struct" {
    if e.t.s.size == nil {
      source.wrong(p.s, f.tok, "open_struct", [types.shown(e.t)])
      return values.bad(tok)
    }
  }
  return e
}

# What the standard headers need and C cannot say.
fn built_in(p, t) {
  name = t.v[11..len(t.v)]
  if name in ["inf", "inff", "huge_val", "huge_valf", "nan", "nanf"] {
    need(p, "(")
    if p.t.k == "str" {
      advance(p)
    }
    need(p, ")")
    type = types.DOUBLE
    if ends_with(name, "f") and name != "inf" {
      type = types.FLOAT
    }
    if starts_with(name, "nan") {
      return values.point(values.NOT_A_NUMBER, type, t)
    }
    return values.point(values.INFINITE, type, t)
  }
  if name == "va_start" {
    need(p, "(")
    e = values.node("start_args", types.VOID, t)
    e.a = list_address(p, assignment(p))
    if took(p, ",") {
      assignment(p)
    }
    need(p, ")")
    if p.fn_now == nil or not p.fn_now.t.rest {
      source.wrong(p.s, t, "no_rest", [])
    }
    return e
  }
  if name == "va_end" {
    need(p, "(")
    e = values.cast(p, assignment(p), types.VOID, t)
    need(p, ")")
    return e
  }
  if name == "va_copy" {
    need(p, "(")
    e = values.node("copy_args", types.VOID, t)
    e.a = list_address(p, assignment(p))
    need(p, ",")
    e.b = list_address(p, assignment(p))
    need(p, ")")
    return e
  }
  if name == "va_arg" {
    need(p, "(")
    a = list_address(p, assignment(p))
    need(p, ",")
    type = type_name(p)
    need(p, ")")
    if type.k == "int" and type.rank < 3 or type.k == "float" and type.size == 4 {
      source.warn(p.s, t, "small_argument", [types.shown(type)])
    }
    return values.one("next_arg", a, type, t)
  }
  if name == "offsetof" {
    need(p, "(")
    type = type_name(p)
    need(p, ",")
    e = values.node("deref", type, t)
    e.a = values.number(0, types.pointer(type), t)
    e.lv = true
    at = 0
    while true {
      if not is_name(p) {
        expected(p, "identifier")
        return values.bad(t)
      }
      m = advance(p)
      e = values.member(p, e, m, m, m)
      if e.k == "bad" {
        return e
      }
      while took(p, "[") {
        i = whole_constant(p, conditional(p), "not_constant")
        need(p, "]")
        at += i * types.size_of(e.t.of)
        e = values.one("deref", e, e.t.of, t)
        e.lv = true
      }
      if not took(p, ".") {
        break
      }
    }
    need(p, ")")
    while e.k == "member" or e.k == "deref" and e.a.k != "num" {
      if e.k == "member" {
        at += e.m.at
      }
      e = e.a
    }
    return values.number(at, types.ULONG, t)
  }
  if name == "expect" {
    need(p, "(")
    e = assignment(p)
    need(p, ",")
    b = assignment(p)
    need(p, ")")
    e = values.as_type(values.value(p, e), types.LONG)
    if b.k == "num" or b.k == "bad" or e.k == "bad" {
      return e
    }
    v = hidden(p, e)
    both = values.two("comma", ",", v.set, values.value(p, b), types.VOID, t)
    return values.two("comma", ",", both, v.get, types.LONG, t)
  }
  if name == "alloca" {
    need(p, "(")
    e = take_room(p, assignment(p), t)
    need(p, ")")
    return e
  }
  if name == "unreachable" or name == "trap" {
    need(p, "(")
    need(p, ")")
    return values.node("never", types.VOID, t)
  }
  if name == "types_compatible_p" {
    need(p, "(")
    a = types.without_const(type_name(p))
    need(p, ",")
    b = types.without_const(type_name(p))
    need(p, ")")
    return values.number(values.one_if(types.same(a, b)), types.INT, t)
  }
  if name == "constant_p" {
    need(p, "(")
    e = values.value(p, assignment(p))
    need(p, ")")
    known = e.k == "num" or e.k == "fnum" or e.k == "decay" and e.a.k == "str"
    return values.number(values.one_if(known), types.INT, t)
  }
  if name == "choose_expr" {
    need(p, "(")
    c = whole_constant(p, assignment(p), "not_constant")
    need(p, ",")
    a = assignment(p)
    need(p, ",")
    b = assignment(p)
    need(p, ")")
    if c != 0 {
      return a
    }
    return b
  }
  if name == "prefetch" {
    e = values.number(0, types.INT, t)
    for i, a in or_none(arguments(p)) {
      if i == 1 {
        e = a
      }
    }
    return values.cast(p, e, types.VOID, t)
  }
  if name == "assume_aligned" or name == "expect_with_probability" {
    e = values.bad(t)
    for i, a in or_none(arguments(p)) {
      if i == 1 {
        e = a
      }
    }
    if name == "assume_aligned" {
      return values.as_type(values.value(p, e), types.VOIDS)
    }
    return values.as_type(values.value(p, e), types.LONG)
  }
  if name == "object_size" or name == "dynamic_object_size" {
    need(p, "(")
    assignment(p)
    need(p, ",")
    kind = whole_constant(p, assignment(p), "not_constant")
    need(p, ")")
    if kind >= 2 {
      return values.number(0, types.ULONG, t)
    }
    return values.number(types.fit(types.ULONG, -1), types.ULONG, t)
  }
  if name == "frame_address" {
    arguments(p)
    if p.fn_now != nil {
      p.fn_now.moves = true
    }
    return values.one("room", values.number(0, types.LONG, t), types.VOIDS, t)
  }
  if name == "classify_type" {
    need(p, "(")
    e = values.value(p, assignment(p))
    need(p, ")")
    kinds = {int: 1, ptr: 5, float: 8, struct: 12}
    return values.number(get(kinds, e.t.k, 0), types.INT, t)
  }
  if ends_with(name, "_overflow") or ends_with(name, "_overflow_p") {
    return overflow(p, name, t)
  }
  other = get(OTHER_NAMES, name, name)
  v = library_function(p, other)
  if v == nil {
    if is(p, "(") {
      source.fatal(p.s, t, "not_yet", [t.v])
    }
    return nil
  }
  v.used = true
  e = values.node("fn", v.t, t)
  e.v = v
  return e
}

# alloca(size): from the stack, until the function ends.
fn take_room(p, size, tok) {
  if p.fn_now != nil {
    p.fn_now.moves = true
    p.fn_now.takes = true
  }
  return values.one("room", values.as_type(values.value(p, size), types.LONG), types.VOIDS, tok)
}

# What the library calls some of gcc's functions.
let OTHER_NAMES = {
  isnan: "__isnan", isnanf: "__isnan", isnanl: "__isnan", isinf: "__isinf",
  isinff: "__isinf", isinfl: "__isinf", isinf_sign: "__isinf",
  isfinite: "__isfinite", finite: "__isfinite", finitef: "__isfinite",
  finitel: "__isfinite", signbit: "__signbit", signbitf: "__signbit",
  signbitl: "__signbit", clz: "__clz", clzl: "__clzl", clzll: "__clzll",
  ctz: "__ctz", ctzl: "__ctzl", ctzll: "__ctzll", clrsb: "__clrsb",
  clrsbl: "__clrsbl", clrsbll: "__clrsbll", popcount: "__popcount",
  popcountl: "__popcountl", popcountll: "__popcountll", parity: "__parity",
  parityl: "__parityl", parityll: "__parityll", bswap16: "__bswap16",
  bswap32: "__bswap32", bswap64: "__bswap64"
}

fn or_none(items) {
  if items == nil {
    return []
  }
  return items
}

# A function of the library that the program may not have declared, or nil.
fn library_function(p, name) {
  v = get(p.named, name)
  if v != nil and v.k == "fn" {
    return v
  }
  if has(p.hidden.names, name) {
    return p.hidden.names[name]
  }
  x = library.find(name)
  if x == nil {
    return nil
  }
  # The names of its header are not the program's.
  keep = {
    t: p.t, last: p.last, scope: p.scope, top: p.top, now: p.fn_now,
    named: p.named
  }
  p.t = source.apart(p.s, x[2])
  p.scope = p.hidden
  p.top = p.hidden
  p.fn_now = nil
  p.named = {}
  while p.t.k != "eof" {
    outside(p)
  }
  p.t = keep.t
  p.last = keep.last
  p.scope = keep.scope
  p.top = keep.top
  p.fn_now = keep.now
  p.named = keep.named
  return get(p.hidden.names, name)
}

# A call of a function of the library.
fn call_library(p, name, args, tok) {
  v = library_function(p, name)
  v.used = true
  e = values.node("call", v.t.of, tok)
  e.v = v
  e.f = nil
  e.fixed = len(args)
  e.args = []
  for i, a in args {
    push(e.args, values.as_type(a, v.t.params[i]))
  }
  return e
}

# __builtin_add_overflow(a, b, &c), and __builtin_sadd_overflow and so on
# for one kind of number: c = a + b; whether it did not fit.
fn overflow(p, name, tok) {
  args = arguments(p)
  if args == nil or len(args) != 3 {
    return values.bad(tok)
  }
  a = values.value(p, args[1])
  b = values.value(p, args[2])
  c = values.value(p, args[3])
  if a.k == "bad" or b.k == "bad" or c.k == "bad" {
    return values.bad(tok)
  }
  word = split(name, "_")[1]
  if len(word) > 3 {
    t = types.INT
    if ends_with(word, "l") and word[2..len(word)] != "mul" {
      t = types.LONG
    }
    if word[1] == "u" {
      t = types.UINT
      if ends_with(word, "l") and word[2..len(word)] != "mul" {
        t = types.ULONG
      }
    }
    a = values.for_place(p, a, t, "argument", {n: 1, name: tok.v, tok: nil})
    b = values.for_place(p, b, t, "argument", {n: 2, name: tok.v, tok: nil})
  }
  into = c.t
  if not ends_with(name, "_p") {
    if c.t.k != "ptr" {
      source.wrong(p.s, tok, "not_constant", [])
      return values.bad(tok)
    }
    into = c.t.of
  }
  if a.t.k != "int" or b.t.k != "int" or into.k != "int" {
    source.fatal(p.s, tok, "not_yet", [tok.v])
  }
  what = 0
  if contains(word, "sub") {
    what = 1
  } else if contains(word, "mul") {
    what = 2
  }
  what += 4 * values.one_if(a.t.signed) + 8 * values.one_if(b.t.signed) + 16 * values.one_if(into.signed) + 32 * into.size
  if ends_with(name, "_p") {
    c = values.number(0, types.VOIDS, tok)
  }
  return call_library(p, "__overflow", [values.number(what, types.INT, tok), a, b, c], tok)
}

# A va_list is an array with one struct: its address.
fn list_address(p, e) {
  e = values.value(p, e)
  if e.t.k != "ptr" or e.t.of.k != "struct" or e.t.of.s.tag != "__va_list_tag" {
    if e.k != "bad" {
      source.wrong(p.s, e.tok, "not_list", [])
    }
    return values.bad(e.tok)
  }
  return e
}

# ---------------------------------------------------------------- what has to be known now

fn whole_constant(p, e, id) {
  return constant_for(p, e, id, "")
}

fn constant_for(p, e, id, name) {
  if e.k == "num" and e.t.k == "int" {
    return e.v
  }
  if e.k != "bad" {
    source.wrong(p.s, e.tok, id, [name])
  }
  return 0
}

# The value of an object that is there before the program starts.
fn check_constant(p, item) {
  e = item.e
  if e.k == "bad" or e.k == "units" {
    return nil
  }
  x = constant(e)
  if x == nil {
    source.wrong(p.s, e.tok, "not_constant", [])
    item.e = values.number(0, types.INT, e.tok)
  }
}

# A value that is known before the program starts: {v: a whole number}, {b:
# the bits of one with a point}, {of: an object, function or text, v: how
# far from its start}, {items: those of a struct}; or nil.
fn constant(e) {
  k = e.k
  if k == "num" {
    return {v: e.v, of: nil}
  }
  if k == "fnum" {
    return {b: e.b, of: nil}
  }
  if k == "address" {
    if e.a.k == "fn" {
      return {of: e.a, v: 0}
    }
    return place(e.a)
  }
  if k == "decay" {
    return place(e.a)
  }
  if k == "cast" {
    x = constant(e.a)
    if x == nil or x.of == nil {
      if x != nil and has(x, "v") and e.t.k in ["int", "ptr"] {
        return {v: types.fit(e.t, x.v), of: nil}
      }
      return x
    }
    if e.t.k == "ptr" or e.t.k == "int" and e.t.size == 8 {
      return x
    }
    return nil
  }
  if k == "move" {
    x = constant(e.a)
    if x == nil or e.b.k != "num" or e.size.k != "num" or not has(x, "v") {
      return nil
    }
    by = e.b.v * e.size.v
    if e.minus {
      by = -by
    }
    return {of: x.of, v: x.v + by}
  }
  if k == "bin" and e.t.k == "int" and e.t.size == 8 and e.op in ["+", "-"] {
    x = constant(e.a)
    y = constant(e.b)
    if x == nil or y == nil or y.of != nil or not has(x, "v") {
      return nil
    }
    if e.op == "+" {
      return {of: x.of, v: x.v + y.v}
    }
    return {of: x.of, v: x.v - y.v}
  }
  if (k == "object" or k == "local") and e.v.t.const and e.v.items != nil and len(e.v.items) == 1 and types.is_scalar(e.t) {
    # GNU: const int n = 5; static int m = n;
    return constant(values.as_type(e.v.items[1].e, types.without_const(e.t)))
  }
  if k == "object" and e.t.k == "struct" and e.v.items != nil and e.tok.k == "op" {
    # A literal as the value of an object.
    return {of: nil, items: e.v.items}
  }
  if k == "choose" {
    c = constant(e.c)
    if c != nil and c.of == nil and has(c, "v") {
      if c.v != 0 {
        return constant(e.a)
      }
      return constant(e.b)
    }
  }
  if k == "neg" {
    x = constant(e.a)
    if x != nil and x.of == nil {
      if has(x, "b") {
        return {b: x.b - values.SIGN * values.one_if(x.b >= 0) + values.SIGN * values.one_if(x.b < 0), of: nil}
      }
      return {v: types.fit(e.t, -x.v), of: nil}
    }
  }
  if k == "bin" and e.t.k == "float" {
    # With a const variable in it.
    x = constant(e.a)
    y = constant(e.b)
    if x != nil and y != nil and has(x, "b") and has(y, "b") {
      z = values.arith(nil, e.op, values.point(x.b, e.t, e.tok), values.point(y.b, e.t, e.tok), e.tok)
      if z.k == "fnum" {
        return {b: z.b, of: nil}
      }
      return {b: values.special(e.op, x.b, y.b), of: nil}
    }
  }
  if k == "bin" and e.t.k == "int" {
    x = constant(e.a)
    y = constant(e.b)
    if x != nil and y != nil and x.of == nil and y.of == nil and has(x, "v") and has(y, "v") {
      z = values.arith(nil, e.op, values.number(x.v, e.t, e.tok), values.number(y.v, e.b.t, e.tok), e.tok)
      if z.k == "num" {
        return {v: z.v, of: nil}
      }
    }
  }
  return nil
}

# The place of something that has a fixed address.
fn place(e) {
  k = e.k
  if k == "object" or k == "str" {
    return {of: e, v: 0}
  }
  if k == "member" {
    x = place(e.a)
    if x == nil {
      return nil
    }
    return {of: x.of, v: x.v + e.m.at}
  }
  if k == "index" {
    x = nil
    if e.a.t.k == "array" {
      x = place(e.a)
    } else {
      x = constant(e.a)
    }
    if x == nil or e.i.k != "num" or e.size.k != "num" or not has(x, "v") {
      return nil
    }
    return {of: x.of, v: x.v + e.i.v * e.size.v}
  }
  if k == "deref" {
    x = constant(e.a)
    if x != nil and has(x, "v") {
      return x
    }
  }
  return nil
}

# ---------------------------------------------------------------- printf and scanf

# Which argument is the format, and which is the first one for it (0: they
# come as a va_list).
let FORMATS = {
  printf: [1, 2, "print"], fprintf: [2, 3, "print"], sprintf: [2, 3, "print"],
  snprintf: [3, 4, "print"], scanf: [1, 2, "scan"], fscanf: [2, 3, "scan"],
  sscanf: [2, 3, "scan"]
}

fn check_format(p, known, e) {
  f = e.args[known[1]]
  while f.k == "cast" or f.k == "decay" {
    f = f.a
  }
  if f.k != "str" or f.size != 1 {
    return nil
  }
  units = f.units
  text = f.tok
  # Without escapes a unit is a column.
  direct = text.k == "str" and len(text.v) == len(units)
  i = 1
  n = len(units)
  next = known[2]
  while i <= n {
    if units[i] != 37 {
      i += 1
      continue
    }
    start = i
    i += 1
    skip = false
    while i <= n and units[i] in [45, 43, 32, 35, 48, 39] {
      # Flags: - + space # 0 '
      i += 1
    }
    if known[3] == "scan" and i <= n and units[i] == 42 {
      skip = true
      i += 1
    }
    # The width and what comes after a point; * takes an argument.
    while i <= n and (units[i] == 42 or units[i] == 46 or units[i] >= 48 and units[i] <= 57) {
      if units[i] == 42 {
        next = format_argument(p, e, next, "*", types.INT, text, start, i, direct, known)
      }
      i += 1
    }
    size = ""
    while i <= n and from_code_point(units[i]) in ["h", "l", "L", "q", "j", "z", "t"] {
      size += from_code_point(units[i])
      i += 1
    }
    if i > n {
      tok = format_token(text, start, n, direct)
      source.warn(p.s, tok, "format_end", [])
      return nil
    }
    c = from_code_point(units[i])
    shown = ""
    for j in start..i {
      shown += from_code_point(units[j])
    }
    if c == "[" {
      # A set of characters, up to the ].
      i += 1
      if i <= n and units[i] == 94 {
        i += 1
      }
      if i <= n and units[i] == 93 {
        i += 1
      }
      while i <= n and units[i] != 93 {
        i += 1
      }
    }
    i += 1
    if c == "%" {
      continue
    }
    t = format_type(c, size, known[3])
    if t == nil {
      tok = format_token(text, start, i - 1, direct)
      source.warn(p.s, tok, "format_unknown", [c])
      continue
    }
    if skip {
      continue
    }
    next = format_argument(p, e, next, shown, t, text, start, i - 1, direct, known)
  }
  if next <= len(e.args) {
    source.warn(p.s, text, "format_many", [])
  }
}

fn format_token(text, start, stop, direct) {
  x = source.new_token("op", text.v, text.loc)
  if direct {
    x.loc = text.loc + stop
    x.v = "%"
  }
  return x
}

fn format_type(c, size, way) {
  t = nil
  if c in ["d", "i"] {
    t = types.INT
    if size == "l" {
      t = types.LONG
    } else if size == "ll" or size == "q" {
      t = types.LLONG
    } else if size == "j" or size == "t" or size == "z" {
      t = types.LONG
    } else if size == "h" and way == "scan" {
      t = types.SHORT
    } else if size == "hh" and way == "scan" {
      t = types.SCHAR
    }
  } else if c in ["u", "x", "X", "o", "b"] {
    t = types.UINT
    if size == "l" or size == "z" or size == "j" or size == "t" {
      t = types.ULONG
    } else if size == "ll" or size == "q" {
      t = types.ULLONG
    } else if size == "h" and way == "scan" {
      t = types.USHORT
    } else if size == "hh" and way == "scan" {
      t = types.UCHAR
    }
  } else if c in ["f", "F", "e", "E", "g", "G", "a", "A"] {
    t = types.DOUBLE
    if size == "L" {
      t = types.LDOUBLE
    } else if way == "scan" and size != "l" {
      t = types.FLOAT
    }
  } else if c == "c" {
    t = types.INT
    if way == "scan" {
      t = types.CHAR
    }
  } else if c == "s" or c == "[" and way == "scan" {
    t = types.CHAR
    if size == "l" {
      t = types.INT
    }
    if way == "print" {
      t = types.pointer(t)
    }
  } else if c == "p" {
    t = types.VOIDS
  } else if c == "n" {
    t = types.INT
    if way == "print" {
      t = types.pointer(types.INT)
    }
  } else {
    return nil
  }
  if way == "scan" {
    t = types.pointer(t)
  }
  return t
}

# Whether argument number n is what the format says; returns the next one.
fn format_argument(p, e, n, shown, t, text, start, stop, direct, known) {
  tok = format_token(text, start, stop, direct)
  if n > len(e.args) {
    if n == len(e.args) + 1 {
      source.warn(p.s, tok, "format_few", [shown, types.shown(t)])
    }
    return len(e.args) + 2
  }
  a = e.args[n]
  if a.k == "bad" {
    return n + 1
  }
  if not format_fits(t, a.t) {
    id = "format_wrong"
    if shown == "*" {
      id = "format_width"
    }
    source.warn(p.s, tok, id, [shown, types.shown(t), n, types.shown(values.plain(a.t))])
    x = p.s.problems[len(p.s.problems)]
    x.scan = known[3] == "scan"
  }
  return n + 1
}

fn format_fits(t, u) {
  if t.k != u.k {
    return false
  }
  if t.k == "int" {
    # long and long long are the same here, but gcc says so all the same.
    return t.size == u.size and (t.rank == u.rank or t.rank < 4)
  }
  if t.k == "float" {
    return t.size == u.size
  }
  if t.of.k == "void" or u.of.k == "void" {
    return t.of.k == "void" or u.of.k == "void"
  }
  if t.of.k == "int" and u.of.k == "int" {
    return t.of.size == u.of.size and (t.of.rank == u.of.rank or t.of.size == 1)
  }
  if t.of.k == "float" and u.of.k == "float" {
    return t.of.size == u.of.size
  }
  return t.of.k == u.of.k and types.same(t.of, u.of)
}
