# raw
# Types, instances and attributes of programs written in Python.
#
# A type:
#   +4    flags
#   +8    its name, +16 the dict with what the class statement has defined,
#   +24   the tuple of the types in the order in which they are searched
#         (__mro__), +32 its bases (a tuple), +40 its own type
#   +48   the shape of a new instance
#   +56   the kind of object that instances have inside (LIST for a class
#         made from list; 0 for none), +60 its number when it is built in
#   +64   the built-in function that makes one, or 0
#   +72   the module's name, +80 its name with those of the classes around it
#   +88   __slots__ (a tuple, or 0), +96 abstract methods (a set, or 0)
#   +104  how many attributes the last instances had, +112 the classes made
#         from it (a list, or 0), +120 __doc__
#
# An instance:
#   +4    room for how many attributes
#   +8    its shape, +16 where the values are
#   +24   the object that it has inside, for a class made from a built-in
#         type, or the record of an exception, or 0
#   +32   the first values
#
# A shape says which attribute has which place. The instances of a class
# that got the same attributes in the same order have the same one:
#   +4    how many attributes there are
#   +8    the type, +16 the shape before the last attribute was added, +24
#         the name of that one
#   +32   the first shape with one attribute more, +40 the next shape with
#         the same one before it
# A shape without a name and with flag 1 at +48 is that of instances whose
# attributes are in a dict, the only value.

import "../core"
import "calls"
import "dicts"
import "errors"
import "generics"
import "files"
import "imports"
import "kinds"
import "loops"
import "ops"
import "show"
import "texts"

let SIZE = 128
# Made by the program; may be the base of a class; an exception; has its own
# __getattribute__; is abstract; instances cannot get new attributes.
let OWN = 1
let NO_BASE = 2
let ERROR = 4
let GETS = 8
let CLOSED = 32
# Takes something in brackets, as in list[int].
let GENERIC_TYPE = 64
# Is made from collections.abc.Sequence or Mapping: match takes its objects
# for lists or dicts.
let LIKE_LIST = 128
let LIKE_DICT = 256
# Comes with a module: operators and so on ask for its methods as they do
# for those of a class of the program. An object of the second kind is made
# empty, and __init__ fills it.
let METHODS = 512
let INIT = 1024
# A class of ../library whose name has its module in front, as Python shows
# it in messages: datetime.date.
let LONG_NAME = 2048
let CACHE_SIZE = 1024

# Where the built-in types are (the compiler sets it), and the tables from
# which they are made: for each type (40 bytes) its name, base, flags, the
# kind of what instances of classes made from it have inside, the kind of its
# objects, its module and the function that makes one, and for each thing
# that a type has: the type, the name and the thing.
var BASE = 0
var NAMES = 0
var THINGS = 0
var MANY_THINGS = 0
# The type for each kind of object.
var OF_KIND = 0
# What was found last in the types: (type, name, value).
var CACHE = 0
# The values NotImplemented and Ellipsis.
var NOT_IMPLEMENTED = 0
var ELLIPSIS = 0

fn at(i) {
  return BASE + i * SIZE
}

fn begin() {
  CACHE = core.alloc(24 * CACHE_SIZE)
  mem_fill(CACHE, 0, 24 * CACHE_SIZE)
  OF_KIND = core.alloc(8 * kinds.KINDS)
  mem_fill(OF_KIND, 0, 8 * kinds.KINDS)
  for i in 0..<kinds.TYPES {
    t = at(i)
    from = NAMES + 40 * i
    if load(from) == 0 {
      continue
    }
    mem_fill(t, 0, SIZE)
    store32(t, kinds.TYPE)
    store32(t + 4, load32(from + 12))
    store(t + 8, load(from))
    store(t + 80, short_name(t))
    module = load(from + 24)
    if module == 0 {
      module = "builtins"
    }
    store(t + 72, module)
    store(t + 64, load(from + 32))
    store(t + 16, dicts.new())
    store(t + 40, at(kinds.TYPE_TYPE))
    store32(t + 56, load32(from + 16))
    store32(t + 60, i)
    kind = load32(from + 20)
    if kind != 0 {
      store(OF_KIND + 8 * kind, t)
    }
    if i == 0 {
      store(t + 32, errors.tuple(0))
      store(t + 24, errors.tuple1(t))
    } else {
      base = at(load32(from + 8))
      store(t + 32, errors.tuple1(base))
      mro = load(base + 24)
      n = load32(mro + 4)
      own = errors.tuple(n + 1)
      store(own + 8, t)
      mem_copy(own + 16, mro + 8, 8 * n)
      store(t + 24, own)
    }
    store(t + 48, new_shape(t, 0, 0))
  }
  add_parent(at(kinds.EXCEPTION_GROUP), at(kinds.BASE_EXCEPTION_GROUP), 1)
  add_parent(at(kinds.UNSUPPORTED_OPERATION), at(kinds.VALUE_ERROR), 2)
  store(OF_KIND + 8 * kinds.VIEW, at(kinds.TEXT_TYPE))
  # A program that has them in its text has made them already.
  if NOT_IMPLEMENTED == 0 {
    NOT_IMPLEMENTED = core.alloc(8)
    store(NOT_IMPLEMENTED, kinds.NOT_IMPLEMENTED)
  }
  if ELLIPSIS == 0 {
    ELLIPSIS = core.alloc(8)
    store(ELLIPSIS, kinds.ELLIPSIS)
  }
  p = THINGS
  for i in 0..<MANY_THINGS {
    dicts.set_name(load(at(load(p)) + 16), load(p + 8), load(p + 16))
    p += 24
  }
}

# Two types have two parents: a second one that comes after `n` types in the
# list of types where things are looked for.
fn add_parent(t, other, n) {
  if load(t) == 0 or load(other) == 0 {
    return 0
  }
  base = load(load(t + 32) + 8)
  if n == 1 {
    store(t + 32, errors.tuple2(other, base))
  } else {
    store(t + 32, errors.tuple2(base, other))
  }
  old = load(t + 24)
  size = load32(old + 4)
  mro = errors.tuple(size + 1)
  mem_copy(mro + 8, old + 8, 8 * n)
  store(mro + 8 + 8 * n, other)
  mem_copy(mro + 16 + 8 * n, old + 8 + 8 * n, 8 * (size - n))
  store(t + 24, mro)
}

# ---------------------------------------------------------------- the type of a value

fn of(v) {
  if bit_and(v, 1) == 1 {
    return at(kinds.INT_TYPE)
  }
  if bit_and(v, 3) == 2 {
    if v == kinds.FALSE {
      return at(kinds.BOOL_TYPE)
    }
    return at(kinds.FLOAT_TYPE)
  }
  if v == kinds.NONE {
    return at(kinds.NONE_TYPE)
  }
  if v == kinds.TRUE {
    return at(kinds.BOOL_TYPE)
  }
  k = load32(v)
  if k == kinds.INSTANCE {
    return load(load(v + 8) + 8)
  }
  if k == kinds.TYPE {
    return load(v + 40)
  }
  if k == kinds.ITER or k == kinds.GENERATOR or k == kinds.FILE or k == kinds.WAITING {
    return at(load32(v + 4))
  }
  return load(OF_KIND + 8 * k)
}

# What type() says: a method of a built-in type that waits for its arguments
# is a built-in function there.
fn told_of(v) {
  t = of(v)
  if t == at(kinds.METHOD_TYPE) {
    if kind(v) == kinds.BOUND {
      if kind(load(v + 8)) == kinds.BUILTIN {
        return at(kinds.BUILTIN_TYPE)
      }
    }
  }
  return t
}

fn name_of(v) {
  return load(of(v) + 8)
}

# The name of a type without the module that some built-in ones have in
# front, as in _io.TextIOWrapper.
fn short_name(t) {
  name = load(t + 8)
  if bit_and(load32(t + 4), OWN + LONG_NAME) == OWN {
    return name
  }
  p = texts.chars(name)
  dot = texts.find_last(p, p + 4 * texts.size(name), texts.chars("."), 1)
  if dot == 0 {
    return name
  }
  i = (dot - p) / 4 + 1
  return texts.part(name, i, texts.size(name) - i)
}

# The kind of an object, or 0 for None, a bool or a number that is no object.
fn kind(v) {
  if bit_and(v, 3) != 0 or below(v, 8) {
    return 0
  }
  return load32(v)
}

fn is_type(v) {
  return kind(v) == kinds.TYPE
}

# For an instance of a class made from a built-in type: the object inside.
# Anything else as it is.
fn inside(v) {
  if kind(v) == kinds.INSTANCE {
    x = load(v + 24)
    if x != 0 {
      if bit_and(x, 3) != 0 {
        return x
      }
      if load32(x) != kinds.RECORD {
        return x
      }
    }
  }
  return v
}

# Whether t is the type u or made from it.
fn is_part_of(t, u) {
  if t == u {
    return true
  }
  mro = load(t + 24)
  p = mro + 8
  end = p + 8 * load32(mro + 4)
  while p < end {
    if load(p) == u {
      return true
    }
    p += 8
  }
  return false
}

fn is_a(v, i) {
  return is_part_of(of(v), at(i))
}

# ---------------------------------------------------------------- names

# The texts that are names of attributes: each is there once, so that they
# can be compared by their addresses. All texts of the program itself are,
# and those that it makes are looked up here: a dict of them.
var INTERNED = 0
# The texts of the program, a list from the compiler.
var OWN_TEXTS = 0

fn intern(t) {
  if below(t, core.HEAP_START) {
    return t
  }
  if INTERNED == 0 {
    INTERNED = dicts.new()
    p = load(OWN_TEXTS + 16)
    for i in 0..<load32(OWN_TEXTS + 4) {
      x = load(p + 8 * i)
      dicts.set_name(INTERNED, x, x)
    }
  }
  x = dicts.get_name(INTERNED, t)
  if x == kinds.MISSING {
    x = texts.plain(t)
    dicts.set_name(INTERNED, x, x)
  }
  return x
}

# ---------------------------------------------------------------- shapes

fn new_shape(t, before, name) {
  s = core.alloc(56)
  store32(s, kinds.SHAPE)
  n = 0
  if before != 0 {
    n = load32(before + 4) + 1
  }
  store32(s + 4, n)
  store(s + 8, t)
  store(s + 16, before)
  store(s + 24, name)
  store(s + 32, 0)
  store(s + 40, 0)
  store(s + 48, 0)
  return s
}

# The place of an attribute, from 0, or -1.
fn slot(s, name) {
  while load(s + 24) != 0 {
    if load(s + 24) == name {
      return load32(s + 4) - 1
    }
    s = load(s + 16)
  }
  return -1
}

# The shape with one attribute more.
fn longer(s, name) {
  x = load(s + 32)
  while x != 0 {
    if load(x + 24) == name {
      return x
    }
    x = load(x + 40)
  }
  x = new_shape(load(s + 8), s, name)
  store(x + 40, load(s + 32))
  store(s + 32, x)
  return x
}

# ---------------------------------------------------------------- instances

fn instance(t) {
  n = load(t + 104)
  o = core.alloc(32 + 8 * n)
  store32(o, kinds.INSTANCE)
  store32(o + 4, n)
  store(o + 8, load(t + 48))
  store(o + 16, o + 32)
  store(o + 24, 0)
  return o
}

# Whether the attributes of an instance are in a dict.
fn has_dict(o) {
  return load(load(o + 8) + 48) == 1
}

# The value of an attribute that the instance has itself, or MISSING.
fn own(o, name) {
  s = load(o + 8)
  if load(s + 48) == 1 {
    return dicts.get_name(load(load(o + 16)), name)
  }
  i = slot(s, name)
  if i < 0 {
    return kinds.MISSING
  }
  return load(load(o + 16) + 8 * i)
}

fn set_own(o, name, v) {
  s = load(o + 8)
  if load(s + 48) == 1 {
    dicts.set_name(load(load(o + 16)), name, v)
    return 0
  }
  i = slot(s, name)
  if i < 0 {
    s = longer(s, name)
    i = load32(s + 4) - 1
    if i >= load32(o + 4) {
      more_values(o, i)
    }
    store(o + 8, s)
  }
  store(load(o + 16) + 8 * i, v)
}

# Room for more than n attributes.
fn more_values(o, n) {
  room = 2 * n
  if room < 4 {
    room = 4
  }
  values = core.alloc(8 * room)
  mem_copy(values, load(o + 16), 8 * n)
  store(o + 16, values)
  store32(o + 4, room)
  t = load(load(o + 8) + 8)
  if load(t + 104) < room and room <= 32 {
    # New instances get the room at once.
    store(t + 104, room)
  }
}

# The dict with the attributes of an instance: from now on they are in it.
fn dict_of(o) {
  s = load(o + 8)
  if load(s + 48) == 1 {
    return load(load(o + 16))
  }
  d = snapshot(o)
  t = load(s + 8)
  first = load(t + 48)
  x = load(first + 40)
  if x == 0 {
    x = new_shape(t, 0, 0)
    store(x + 48, 1)
    store(first + 40, x)
  }
  if load32(o + 4) == 0 {
    store(o + 16, core.alloc(8))
    store32(o + 4, 1)
  }
  store(o + 8, x)
  store(load(o + 16), d)
  return d
}

# A new dict with the attributes of an instance.
fn snapshot(o) {
  s = load(o + 8)
  if load(s + 48) == 1 {
    return dicts.copy(load(load(o + 16)))
  }
  n = load32(s + 4)
  d = dicts.with_room(n)
  names = core.alloc(8 * n)
  while load(s + 24) != 0 {
    store(names + 8 * (load32(s + 4) - 1), load(s + 24))
    s = load(s + 16)
  }
  values = load(o + 16)
  for i in 0..<n {
    if load(values + 8 * i) != kinds.MISSING {
      dicts.set_name(d, load(names + 8 * i), load(values + 8 * i))
    }
  }
  return d
}

# ---------------------------------------------------------------- what a type has

# What the type t or one that it is made from has with this name, or
# MISSING. The name has to be an interned text.
fn find(t, name) {
  i = bit_and(bit_xor(shift_right(t, 5), shift_right(name, 3)), CACHE_SIZE - 1)
  p = CACHE + 24 * i
  if load(p) == t and load(p + 8) == name {
    return load(p + 16)
  }
  v = kinds.MISSING
  mro = load(t + 24)
  q = mro + 8
  end = q + 8 * load32(mro + 4)
  while q < end and v == kinds.MISSING {
    v = dicts.get_name(load(load(q) + 16), name)
    q += 8
  }
  store(p, t)
  store(p + 8, name)
  store(p + 16, v)
  return v
}

# A type has changed: what was found is not sure any more.
fn forget() {
  mem_fill(CACHE, 0, 24 * CACHE_SIZE)
  calls.forget_sites()
}

# Whether f is a method of a built-in type that operators and other parts of
# the language have their own functions for. Those of the types of modules
# are not.
fn is_usual(f) {
  if kind(f) != kinds.BUILTIN {
    return false
  }
  return bit_and(load32(load(f + 8) + 68), calls.OWN_WAY) == 0
}

# The object as a method of the runtime wants it: for most what is inside.
fn as_self(f, o) {
  if bit_and(load32(load(f + 8) + 68), calls.INSIDE) != 0 {
    return inside(o)
  }
  return o
}

# Whether the class of v, made by the program, has this method. (Built-in
# types have their own functions for these.)
fn special(v, name) {
  if kind(v) != kinds.INSTANCE {
    return kinds.MISSING
  }
  return find(load(load(v + 8) + 8), name)
}

# ---------------------------------------------------------------- attributes

# What `name` found in the type t becomes for the object o: a function
# becomes a method.
fn bind(d, o, t) {
  k = kind(d)
  if k == kinds.FUNCTION {
    return bound(d, o)
  }
  if k == kinds.BUILTIN {
    flags = load32(load(d + 8) + 68)
    if bit_and(flags, calls.INSIDE) != 0 {
      return bound(d, inside(o))
    }
    if bit_and(flags, calls.METHOD) != 0 {
      return bound(d, o)
    }
    return d
  }
  if k == kinds.CLASSMETHOD {
    return bind_class(load(d + 8), t)
  }
  if k == kinds.STATICMETHOD {
    return load(d + 8)
  }
  if k == kinds.UNBOUND {
    # str.upper in a class of the program.
    return bind(load(d + 8), o, t)
  }
  if k == kinds.PROPERTY {
    if load32(d + 4) == FIELD {
      return load(inside(o) + 8 + 8 * load(d + 8))
    }
    if load32(d + 4) != 0 {
      v = own(o, load(d + 8))
      if v == kinds.MISSING {
        fail_no_attribute(o, load(d + 8))
      }
      return v
    }
    return calls.property_get(d, o)
  }
  if k == kinds.INSTANCE {
    f = find(of(d), "__get__")
    if f != kinds.MISSING {
      return calls.call3(f, d, o, t)
    }
  }
  return d
}

fn bind_class(f, t) {
  k = kind(f)
  if k == kinds.FUNCTION or k == kinds.BUILTIN {
    return bound(f, t)
  }
  if k == kinds.PROPERTY {
    return calls.property_get(f, t)
  }
  if k == kinds.INSTANCE {
    g = find(of(f), "__get__")
    if g != kinds.MISSING {
      return calls.call3(g, f, t, of(t))
    }
  }
  return bound(f, t)
}

# str.upper: a method of a built-in type without an object. t is the type
# that was asked. Each is made once, so that `is` finds it again.
var UNBOUNDS = 0

fn unbound(f, t, name) {
  mro = load(t + 24)
  q = mro + 8
  while bit_and(load32(load(q) + 4), OWN) != 0 or dicts.get_name(load(load(q) + 16), name) != f {
    if name == "__repr__" and bit_and(load32(load(q) + 4), OWN) == 0 {
      # One function knows the texts of all built-in types.
      break
    }
    q += 8
  }
  owner = load(q)
  m = UNBOUNDS
  while m != 0 {
    if load(m + 8) == f {
      if load(m + 16) == owner {
        return m
      }
    }
    m = load(m + 24)
  }
  m = core.alloc(32)
  store(m, kinds.UNBOUND)
  store(m + 8, f)
  store(m + 16, owner)
  store(m + 24, UNBOUNDS)
  UNBOUNDS = m
  return m
}

fn bound(f, o) {
  m = core.alloc(24)
  store(m, kinds.BOUND)
  store(m + 8, f)
  store(m + 16, o)
  return m
}

# Whether what a type has comes before the attribute of the instance.
fn comes_first(d) {
  k = kind(d)
  if k == kinds.PROPERTY {
    # The one for a name in __slots__ stands behind the value itself.
    return load32(d + 4) != MEMBER
  }
  if k == kinds.INSTANCE {
    t = of(d)
    return find(t, "__set__") != kinds.MISSING or find(t, "__delete__") != kinds.MISSING
  }
  return false
}

# o.name, or MISSING.
fn get_or(o, name) {
  k = kind(o)
  if k == kinds.INSTANCE {
    t = load(load(o + 8) + 8)
    if bit_and(load32(t + 4), GETS) != 0 {
      return get_by_method(o, name, t)
    }
    f = find(t, "__getattr__")
    if f != kinds.MISSING {
      return get_or_ask(o, name, t, f)
    }
    return usual_get(o, name, t)
  }
  if k == kinds.TYPE {
    return get_of_type(o, name)
  }
  if k == kinds.MODULE {
    if name == "__dict__" {
      return load(o + 16)
    }
    v = dicts.get_name(load(o + 16), name)
    if v != kinds.MISSING {
      return v
    }
    f = dicts.get_name(load(o + 16), "__getattr__")
    if f != kinds.MISSING {
      return calls.call1(f, name)
    }
  }
  if k == kinds.SUPER {
    v = get_of_super(o, name)
    if v != kinds.MISSING {
      return v
    }
  }
  if k == kinds.FUNCTION {
    v = calls.function_own(o, name)
    if v != kinds.MISSING {
      return v
    }
  }
  if k == kinds.GENERIC {
    return generics.attribute(o, name)
  }
  t = of(o)
  d = find(t, name)
  if d == kinds.MISSING {
    if name == "__class__" {
      return t
    }
    if k == kinds.BOUND {
      return get_or(load(o + 8), name)
    }
    if name == "__doc__" {
      return doc_of(t)
    }
    return d
  }
  return bind(d, o, t)
}

# f is the __getattr__ of the class: it is also asked when a property raises
# an AttributeError.
fn get_or_ask(o, name, t, f) {
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    v = usual_get(o, name, t)
    if v != kinds.MISSING {
      return v
    }
  } catch e {
    if not errors.is_a(e, kinds.ATTRIBUTE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  return calls.call2(f, o, name)
}

fn doc_of(t) {
  d = dicts.get_name(load(t + 16), "__doc__")
  if d == kinds.MISSING {
    return kinds.NONE
  }
  return d
}

# An attribute of an instance as object.__getattribute__ finds it.
fn usual_get(o, name, t) {
  d = find(t, name)
  if d != kinds.MISSING {
    if comes_first(d) {
      return bind(d, o, t)
    }
  }
  v = own(o, name)
  if v != kinds.MISSING {
    return v
  }
  if d != kinds.MISSING {
    if kind(d) == kinds.PROPERTY {
      # A name in __slots__ without a value.
      return kinds.MISSING
    }
    return bind(d, o, t)
  }
  if name == "__class__" {
    return t
  }
  if name == "__dict__" {
    if bit_and(load32(t + 4), CLOSED) != 0 {
      return kinds.MISSING
    }
    return dict_of(o)
  }
  if name == "__doc__" {
    return doc_of(t)
  }
  if name == "__module__" {
    return load(t + 72)
  }
  return kinds.MISSING
}

# A class with its own __getattribute__, and perhaps __getattr__ for what
# that one does not find.
fn get_by_method(o, name, t) {
  again = find(t, "__getattr__")
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return calls.call2(find(t, "__getattribute__"), o, name)
  } catch e {
    if again == kinds.MISSING or not errors.is_a(e, kinds.ATTRIBUTE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  return calls.call2(again, o, name)
}

fn get_of_type(t, name) {
  meta = load(t + 40)
  m = kinds.MISSING
  if meta != at(kinds.TYPE_TYPE) {
    m = find(meta, name)
    if m != kinds.MISSING {
      if comes_first(m) {
        return bind(m, t, meta)
      }
    }
  }
  d = find(t, name)
  if d != kinds.MISSING {
    k = kind(d)
    if k == kinds.CLASSMETHOD {
      return bind_class(load(d + 8), t)
    }
    if k == kinds.STATICMETHOD {
      return load(d + 8)
    }
    if k == kinds.BUILTIN {
      if bit_and(load32(load(d + 8) + 68), calls.METHOD) != 0 {
        return unbound(d, t, name)
      }
    }
    if k == kinds.INSTANCE {
      f = find(of(d), "__get__")
      if f != kinds.MISSING {
        return calls.call3(f, d, kinds.NONE, t)
      }
    }
    if name != "__doc__" and name != "__module__" and name != "__qualname__" and name != "__name__" {
      return d
    }
  }
  if m != kinds.MISSING and name != "__doc__" and name != "__module__" and name != "__qualname__" and name != "__name__" and name != "__dict__" {
    return bind(m, t, meta)
  }
  if name == "__name__" {
    return short_name(t)
  }
  if name == "__qualname__" {
    if bit_and(load32(t + 4), OWN) == 0 {
      return short_name(t)
    }
    return load(t + 80)
  }
  if name == "__module__" {
    return load(t + 72)
  }
  if name == "__class__" {
    return meta
  }
  if name == "__mro__" {
    return load(t + 24)
  }
  if name == "__bases__" {
    return load(t + 32)
  }
  if name == "__base__" {
    if load32(load(t + 32) + 4) == 0 {
      return kinds.NONE
    }
    return load(load(t + 32) + 8)
  }
  if name == "__dict__" {
    return load(t + 16)
  }
  if name == "__doc__" {
    return doc_of(t)
  }
  if name == "__annotations__" {
    d = dicts.get_name(load(t + 16), name)
    if d == kinds.MISSING {
      d = dicts.new()
      dicts.set_name(load(t + 16), name, d)
    }
    return d
  }
  d = find(at(kinds.TYPE_TYPE), name)
  if d != kinds.MISSING {
    return bind(d, t, at(kinds.TYPE_TYPE))
  }
  return kinds.MISSING
}

# super().name: searched after the type that super was given.
fn get_of_super(o, name) {
  after = load(o + 8)
  me = load(o + 16)
  t = load(o + 24)
  if t == 0 {
    return kinds.MISSING
  }
  d = find_after(t, after, name)
  if d == kinds.MISSING or name == "__class__" {
    return kinds.MISSING
  }
  if me == t {
    # In a class method, or __new__.
    k = kind(d)
    if k == kinds.CLASSMETHOD {
      return bind_class(load(d + 8), t)
    }
    if k == kinds.STATICMETHOD {
      return load(d + 8)
    }
    if k == kinds.FUNCTION or k == kinds.BUILTIN {
      return d
    }
  }
  return bind(d, me, t)
}

fn find_after(t, after, name) {
  mro = load(t + 24)
  n = load32(mro + 4)
  i = 0
  while i < n and load(mro + 8 + 8 * i) != after {
    i += 1
  }
  i += 1
  while i < n {
    v = dicts.get_name(load(load(mro + 8 + 8 * i) + 16), name)
    if v != kinds.MISSING {
      return v
    }
    i += 1
  }
  return kinds.MISSING
}

fn get(o, name) {
  v = get_or(o, name)
  if v == kinds.MISSING {
    fail_no_attribute(o, name)
  }
  return v
}

# Methods of the library that no part of the program names are not taken in
# (choose_methods in ../../compiler/python/program.os). Here somebody wants
# one of them after all, by a name that was made while the program runs.
fn check_left_out(o, name) {
  t = of(o)
  if kind(o) == kinds.TYPE {
    t = o
  }
  mro = load(t + 24)
  if mro == 0 {
    return 0
  }
  for i in 0..<load32(mro + 4) {
    v = dicts.get_name(load(load(mro + 8 + 8 * i) + 16), "__left_out__")
    if v != kinds.MISSING {
      for j in 0..<load32(v + 4) {
        if texts.equal(load(v + 8 + 8 * j), name) {
          errors.fail5(kinds.NOT_IMPLEMENTED_ERROR, "Osumium did not take in the method '", name, "' of '", load(load(mro + 8 + 8 * i) + 8), "': the program has to write its name somewhere")
        }
      }
    }
  }
}

fn fail_no_attribute(o, name) {
  sb = core.sb_new()
  k = kind(o)
  if k == kinds.MODULE {
    imports.no_name(o, name)
  }
  check_left_out(o, name)
  if k == kinds.TYPE {
    texts.add(sb, "type object '")
    texts.add(sb, load(o + 8))
    texts.add(sb, "'")
  } else {
    texts.add(sb, "'")
    texts.add(sb, name_of(o))
    texts.add(sb, "' object")
  }
  texts.add(sb, " has no attribute '")
  texts.add(sb, name)
  texts.add(sb, "'")
  fail_attribute(texts.done(sb), o, name)
}

fn fail_attribute(text, o, name) {
  e = errors.make(kinds.ATTRIBUTE_ERROR, errors.tuple1(text))
  r = errors.record_of(e)
  store(r + 56, name)
  store(r + 64, o)
  errors.raise(e)
}

# ---------------------------------------------------------------- giving attributes a value

fn set(o, name, v) {
  k = kind(o)
  if k == kinds.INSTANCE {
    t = load(load(o + 8) + 8)
    f = find(t, "__setattr__")
    if f != kinds.MISSING {
      calls.call3(f, o, name, v)
      return 0
    }
    usual_set(o, name, v)
    return 0
  }
  if k == kinds.TYPE {
    set_of_type(o, name, v)
    return 0
  }
  if k == kinds.MODULE {
    dicts.set_name(load(o + 16), name, v)
    if load(o + 8) == "sys" {
      # What print, input and messages use.
      if name == "stdout" {
        files.set_output(v)
      } else if name == "stdin" {
        files.set_input(v)
      } else if name == "stderr" {
        files.set_error_output(v)
      }
    }
    return 0
  }
  if k == kinds.FUNCTION {
    calls.set_function_own(o, name, v)
    return 0
  }
  d = find(of(o), name)
  if d != kinds.MISSING {
    if kind(d) == kinds.PROPERTY {
      calls.property_set(d, o, name, v)
      return 0
    }
    sb = core.sb_new()
    texts.add(sb, "'")
    texts.add(sb, name_of(o))
    texts.add(sb, "' object attribute '")
    texts.add(sb, name)
    texts.add(sb, "' is read-only")
    fail_attribute(texts.done(sb), o, name)
  }
  fail_cannot_set(o, name)
}

fn fail_cannot_set(o, name) {
  sb = core.sb_new()
  texts.add(sb, "'")
  texts.add(sb, name_of(o))
  texts.add(sb, "' object has no attribute '")
  texts.add(sb, name)
  if bit_and(load32(of(o) + 4), CLOSED) != 0 or kind(o) != kinds.INSTANCE {
    texts.add(sb, "' and no __dict__ for setting new attributes")
  } else {
    texts.add(sb, "'")
  }
  fail_attribute(texts.done(sb), o, name)
}

fn has_slots(t) {
  return load(t + 88) != 0
}

# What object.__setattr__ does.
fn usual_set(o, name, v) {
  t = load(load(o + 8) + 8)
  d = find(t, name)
  if d != kinds.MISSING {
    k = kind(d)
    if k == kinds.PROPERTY {
      if load32(d + 4) == FIELD {
        fail_field(o)
      }
      if load32(d + 4) == 0 {
        calls.property_set(d, o, name, v)
        return 0
      }
    }
    if k == kinds.INSTANCE {
      f = find(of(d), "__set__")
      if f != kinds.MISSING {
        calls.call3(f, d, o, v)
        return 0
      }
    }
  }
  if name == "__class__" {
    set_class(o, v)
    return 0
  }
  if name == "__dict__" {
    dict_of(o)
    if kind(v) != kinds.DICT {
      errors.fail_for("__dict__ must be set to a dictionary, not a '", v, "'")
    }
    store(load(o + 16), v)
    return 0
  }
  if bit_and(load32(t + 4), CLOSED) != 0 {
    if not allowed_by_slots(t, name) {
      if d != kinds.MISSING {
        sb = core.sb_new()
        texts.add(sb, "'")
        texts.add(sb, name_of(o))
        texts.add(sb, "' object attribute '")
        texts.add(sb, name)
        texts.add(sb, "' is read-only")
        fail_attribute(texts.done(sb), o, name)
      }
      fail_cannot_set(o, name)
    }
  }
  set_own(o, name, v)
}

# Other kinds of properties (+4). What a class has for a name in its
# __slots__: its name at +8 and the class at +16. And an item of a tuple
# that has a name too: which one at +8.
let MEMBER = 1
let FIELD = 2

fn fail_field(o) {
  if bit_and(load32(of(o) + 4), OWN) != 0 {
    errors.fail(kinds.ATTRIBUTE_ERROR, "can't set attribute")
  }
  errors.fail(kinds.ATTRIBUTE_ERROR, "readonly attribute")
}

fn member(t, name) {
  d = core.alloc(40)
  store32(d, kinds.PROPERTY)
  store32(d + 4, MEMBER)
  store(d + 8, name)
  store(d + 16, t)
  store(d + 24, 0)
  store(d + 32, 0)
  return d
}

# Whether __slots__ of a type or those that it is made from has this name.
fn allowed_by_slots(t, name) {
  mro = load(t + 24)
  for i in 0..<load32(mro + 4) {
    slots = load(load(mro + 8 + 8 * i) + 88)
    if slots != 0 {
      for j in 0..<load32(slots + 4) {
        if load(slots + 8 + 8 * j) == name {
          return true
        }
      }
    }
  }
  return false
}

fn set_class(o, t) {
  if not is_type(t) {
    errors.fail_for("__class__ must be set to a class, not '", t, "' object")
  }
  d = snapshot(o)
  store(o + 8, load(t + 48))
  p = dicts.first(d)
  while p != 0 {
    set_own(o, load(p + 8), load(p + 16))
    p = dicts.next(d, p)
  }
}

fn set_of_type(t, name, v) {
  if bit_and(load32(t + 4), OWN) == 0 {
    sb = core.sb_new()
    texts.add(sb, "cannot set '")
    texts.add(sb, name)
    texts.add(sb, "' attribute of immutable type '")
    texts.add(sb, load(t + 8))
    texts.add(sb, "'")
    errors.type_error(texts.done(sb))
  }
  meta = load(t + 40)
  if meta != at(kinds.TYPE_TYPE) {
    f = find(meta, "__setattr__")
    if f != kinds.MISSING {
      calls.call3(f, t, name, v)
      return 0
    }
    d = find(meta, name)
    if kind(d) == kinds.PROPERTY {
      calls.property_set(d, t, name, v)
      return 0
    }
  }
  usual_set_of_type(t, name, v)
}

fn usual_set_of_type(t, name, v) {
  if name == "__name__" or name == "__qualname__" {
    if not texts.is_text(v) {
      sb = core.sb_new()
      texts.add(sb, "can only assign string to ")
      texts.add(sb, load(t + 8))
      texts.add(sb, ".")
      texts.add(sb, name)
      texts.add(sb, ", not '")
      texts.add(sb, name_of(v))
      texts.add(sb, "'")
      errors.type_error(texts.done(sb))
    }
    if name == "__name__" {
      store(t + 8, v)
    } else {
      store(t + 80, v)
    }
    return 0
  }
  if name == "__module__" {
    store(t + 72, v)
  }
  if name == "__abstractmethods__" {
    store(t + 96, 0)
    if ops.truth(v) {
      store(t + 96, v)
    }
  }
  if name == "__getattribute__" {
    store32(t + 4, bit_or(load32(t + 4), GETS))
  }
  d = load(t + 16)
  old = dicts.get_name(d, name)
  dicts.set_name(d, name, v)
  # The sites remember where plain values are, not the values.
  forget()
}

fn delete(o, name) {
  k = kind(o)
  if k == kinds.INSTANCE {
    t = load(load(o + 8) + 8)
    f = find(t, "__delattr__")
    if f != kinds.MISSING {
      calls.call2(f, o, name)
      return 0
    }
    usual_delete(o, name)
    return 0
  }
  if k == kinds.TYPE {
    if load(o + 40) != at(kinds.TYPE_TYPE) {
      f = find(load(o + 40), "__delattr__")
      if f != kinds.MISSING {
        calls.call2(f, o, name)
        return 0
      }
    }
    usual_delete_of_type(o, name)
    return 0
  }
  if k == kinds.MODULE or k == kinds.FUNCTION {
    d = load(o + 16)
    if k == kinds.FUNCTION {
      d = calls.function_dict(o)
    }
    p = dicts.find(d, name, texts.hash(name))
    if p != 0 {
      if load(p + 16) != kinds.MISSING {
        dicts.drop(d, p)
        return 0
      }
    }
    fail_no_attribute(o, name)
  }
  if find(of(o), name) != kinds.MISSING {
    errors.fail5(kinds.ATTRIBUTE_ERROR, "'", name_of(o), "' object attribute '", name, "' is read-only")
  }
  fail_no_attribute(o, name)
}

fn usual_delete_of_type(t, name) {
  if bit_and(load32(t + 4), OWN) == 0 {
    set_of_type(t, name, 0)
  }
  d = load(t + 16)
  p = dicts.find(d, name, texts.hash(name))
  if p == 0 {
    fail_no_attribute(t, name)
  }
  dicts.drop(d, p)
  forget()
}

fn usual_delete(o, name) {
  t = load(load(o + 8) + 8)
  d = find(t, name)
  if d != kinds.MISSING {
    k = kind(d)
    if k == kinds.PROPERTY {
      if load32(d + 4) == FIELD {
        fail_field(o)
      }
      if load32(d + 4) == 0 {
        calls.property_delete(d, o, name)
        return 0
      }
    }
    if k == kinds.INSTANCE {
      f = find(of(d), "__delete__")
      if f != kinds.MISSING {
        calls.call2(f, d, o)
        return 0
      }
    }
  }
  if own(o, name) == kinds.MISSING {
    fail_no_attribute(o, name)
  }
  if has_dict(o) or bit_and(load32(t + 4), CLOSED) == 0 {
    # The order of the others stays, and a new value comes at the end.
    d = dict_of(o)
    dicts.drop(d, dicts.find(d, name, texts.hash(name)))
    return 0
  }
  store(load(o + 16) + 8 * slot(load(o + 8), name), kinds.MISSING)
}

# types.MethodType(f, o)
fn b_method(f, o) {
  if not calls.can_be_called(f) {
    errors.type_error("first argument must be callable")
  }
  if o == kinds.NONE {
    errors.type_error("instance must not be None")
  }
  return bound(f, o)
}
