# raw
# Classes of programs written in Python: making them, and making instances.

import "../core"
import "arith"
import "bytes"
import "calls"
import "dicts"
import "errors"
import "fields"
import "functions"
import "kinds"
import "lists"
import "loops"
import "ops"
import "sets"
import "show"
import "texts"
import "types"

# ---------------------------------------------------------------- the statement class

# The bases of a class as they are written, and with what they stand for:
# list[int] is list.
fn real_bases(bases) {
  n = load32(bases + 4)
  some = false
  for i in 0..<n {
    if not types.is_type(load(bases + 8 + 8 * i)) {
      some = true
    }
  }
  if not some {
    return bases
  }
  l = lists.new(n)
  for i in 0..<n {
    b = load(bases + 8 + 8 * i)
    if types.is_type(b) {
      core.lpush(l, b)
    } else if types.kind(b) == kinds.GENERIC {
      core.lpush(l, load(b + 8))
    } else {
      f = types.get_or(b, "__mro_entries__")
      if f != kinds.MISSING {
        more = lists.to_list(calls.call1(f, bases))
        for j in 0..<load32(more + 4) {
          core.lpush(l, load(load(more + 16) + 8 * j))
        }
      } else {
        core.lpush(l, b)
      }
    }
  }
  return lists.as_tuple(l)
}

# The type of the new class: what was given as metaclass, or that of its
# bases.
fn find_metaclass(bases, named) {
  meta = types.at(kinds.TYPE_TYPE)
  if load32(bases + 4) > 0 {
    meta = types.of(load(bases + 8))
  }
  if named != 0 {
    p = dicts.find(named, "metaclass", texts.hash("metaclass"))
    if p != 0 {
      meta = load(p + 16)
      dicts.drop(named, p)
      if not types.is_type(meta) {
        return meta
      }
    }
  }
  for i in 0..<load32(bases + 4) {
    t = types.of(load(bases + 8 + 8 * i))
    if types.is_part_of(meta, t) {
      continue
    }
    if types.is_part_of(t, meta) {
      meta = t
      continue
    }
    errors.type_error("metaclass conflict: the metaclass of a derived class must be a (non-strict) subclass of the metaclasses of all its bases")
  }
  return meta
}

# What the statements of the class are going to fill.
fn prepare(name, bases, named) {
  if named != 0 {
    # The one who makes the class takes it out.
    named = dicts.copy(named)
  }
  meta = find_metaclass(bases, named)
  if meta == types.at(kinds.TYPE_TYPE) {
    return dicts.new()
  }
  if types.is_type(meta) {
    f = types.get_or(meta, "__prepare__")
    if f == kinds.MISSING {
      return dicts.new()
    }
  } else {
    return dicts.new()
  }
  t = errors.tuple2(name, bases)
  return calls.call_all(f, t, named)
}

# The class with this name, bases (a tuple), content (a dict) and what else
# was written in the brackets (a dict, or 0). `given` has the bases as they
# are written.
fn make(name, given, bases, content, named) {
  if bases != given {
    dicts.set_name(content, "__orig_bases__", given)
  }
  meta = find_metaclass(bases, named)
  if meta == types.at(kinds.TYPE_TYPE) {
    return new_type(meta, name, bases, content, named)
  }
  t = errors.tuple(3)
  store(t + 8, name)
  store(t + 16, bases)
  store(t + 24, content)
  return calls.call_all(meta, t, named)
}

# The kind of the object that instances of the first type with one have
# inside, for a class with these bases; that type goes to HOLDER.
var HOLDER = 0

fn payload_of(bases) {
  k = 0
  HOLDER = 0
  for i in 0..<load32(bases + 4) {
    b = load(bases + 8 + 8 * i)
    x = load32(b + 56)
    if x != 0 {
      if k != 0 and k != x {
        errors.type_error("multiple bases have instance lay-out conflict")
      }
      k = x
      HOLDER = b
    }
  }
  return k
}

fn new_type(meta, name, bases, content, named) {
  if load32(bases + 4) == 0 {
    bases = errors.tuple1(types.at(kinds.OBJECT_TYPE))
  }
  n = load32(bases + 4)
  flags = types.OWN
  closed = true
  for i in 0..<n {
    b = load(bases + 8 + 8 * i)
    if not types.is_type(b) {
      errors.type_error("bases must be types")
    }
    f = load32(b + 4)
    if bit_and(f, types.NO_BASE) != 0 {
      errors.fail5(kinds.TYPE_ERROR, "type '", load(b + 8), "' is not an acceptable base type", "", "")
    }
    for j in 0..<i {
      if load(bases + 8 + 8 * j) == b {
        errors.fail3(kinds.TYPE_ERROR, "duplicate base class ", load(b + 8), "")
      }
    }
    flags = bit_or(flags, bit_and(f, types.ERROR + types.GETS + types.GENERIC_TYPE + types.LIKE_LIST + types.LIKE_DICT + types.METHODS + types.INIT))
    if bit_and(f, types.CLOSED) == 0 {
      closed = false
    }
  }
  t = core.alloc(types.SIZE)
  mem_fill(t, 0, types.SIZE)
  store32(t, kinds.TYPE)
  store32(t + 56, payload_of(bases))
  store(t + 8, name)
  store(t + 16, content)
  store(t + 32, bases)
  store(t + 40, meta)
  store(t + 80, name)
  store(t + 72, "builtins")
  own = dicts.get_name(content, "__qualname__")
  if own != kinds.MISSING {
    store(t + 80, own)
    dicts.drop(content, dicts.find(content, "__qualname__", texts.hash("__qualname__")))
  }
  own = dicts.get_name(content, "__module__")
  if own != kinds.MISSING {
    store(t + 72, own)
  }
  # Types that Python has in C are named with their module in messages:
  # library/*.py says how.
  own = dicts.get_name(content, "__c_name__")
  if own != kinds.MISSING {
    store(t + 8, own)
    flags = bit_or(flags, types.LONG_NAME)
    dicts.drop(content, dicts.find(content, "__c_name__", texts.hash("__c_name__")))
  }
  if dicts.get_name(content, "__doc__") == kinds.MISSING {
    dicts.set_name(content, "__doc__", kinds.NONE)
  }
  store(t + 24, order(t, bases))
  slots = dicts.get_name(content, "__slots__")
  if slots != kinds.MISSING {
    slots = names_of_slots(slots, content)
    store(t + 88, slots)
    for i in 0..<load32(slots + 4) {
      name_there = load(slots + 8 + 8 * i)
      if texts.equal(name_there, "__dict__") {
        closed = false
      } else {
        dicts.set_name(content, name_there, types.member(t, name_there))
      }
    }
    if closed {
      flags = bit_or(flags, types.CLOSED)
    }
  }
  if dicts.get_name(content, "__getattribute__") != kinds.MISSING {
    flags = bit_or(flags, types.GETS)
  }
  store32(t + 4, flags)
  store(t + 48, types.new_shape(t, 0, 0))
  wrap(content, "__new__", kinds.STATICMETHOD)
  wrap(content, "__init_subclass__", kinds.CLASSMETHOD)
  wrap(content, "__class_getitem__", kinds.CLASSMETHOD)
  if dicts.get_name(content, "__eq__") != kinds.MISSING {
    if dicts.get_name(content, "__hash__") == kinds.MISSING {
      dicts.set_name(content, "__hash__", kinds.NONE)
    }
  }
  cell = dicts.get_name(content, "__classcell__")
  if cell != kinds.MISSING {
    store(cell + 8, t)
    dicts.drop(content, dicts.find(content, "__classcell__", texts.hash("__classcell__")))
  }
  for i in 0..<n {
    b = load(bases + 8 + 8 * i)
    if load(b + 112) == 0 {
      store(b + 112, lists.new(4))
    }
    core.lpush(load(b + 112), t)
  }
  tell_names(t, content)
  tell_bases(t, named)
  return t
}

fn wrap(content, name, kind) {
  f = dicts.get_name(content, name)
  if types.kind(f) == kinds.FUNCTION {
    m = core.alloc(16)
    store(m, kind)
    store(m + 8, f)
    dicts.set_name(content, name, m)
  }
}

fn names_of_slots(v, content) {
  t = kinds.MISSING
  if texts.is_text(v) {
    t = errors.tuple1(v)
  } else {
    t = lists.as_tuple(lists.to_list(v))
  }
  own = errors.tuple(load32(t + 4))
  for i in 0..<load32(t + 4) {
    x = load(t + 8 + 8 * i)
    if not texts.is_text(x) {
      errors.fail_for("__slots__ items must be strings, not '", x, "'")
    }
    if not functions.is_identifier(x) {
      errors.type_error("__slots__ must be identifiers")
    }
    x = types.intern(x)
    if dicts.get_name(content, x) != kinds.MISSING {
      errors.fail3(kinds.VALUE_ERROR, "'", x, "' in __slots__ conflicts with class variable")
    }
    store(own + 8 + 8 * i, x)
  }
  return own
}

# Values that want to know under which name the class has them.
fn tell_names(t, content) {
  # They may give the class new attributes.
  content = dicts.copy(content)
  p = dicts.first(content)
  while p != 0 {
    v = load(p + 16)
    if types.kind(v) == kinds.INSTANCE {
      f = types.special(v, "__set_name__")
      if f != kinds.MISSING {
        calls.call3(f, v, t, load(p + 8))
      }
    }
    p = dicts.next(content, p)
  }
}

fn tell_bases(t, named) {
  f = types.find_after(t, t, "__init_subclass__")
  if types.kind(f) == kinds.CLASSMETHOD {
    calls.call_all(types.bind_class(load(f + 8), t), errors.tuple(0), named)
    return 0
  }
  if named != 0 {
    if dicts.count(named) > 0 {
      errors.fail3(kinds.TYPE_ERROR, "", load(t + 80), ".__init_subclass__() takes no keyword arguments")
    }
  }
}

# The order in which types are searched: each one before those that it is
# made from, and the bases in the order in which they are written.
fn order(t, bases) {
  n = load32(bases + 4)
  if n == 1 {
    mro = load(load(bases + 8) + 24)
    k = load32(mro + 4)
    r = errors.tuple(k + 1)
    store(r + 8, t)
    mem_copy(r + 16, mro + 8, 8 * k)
    return r
  }
  # The orders of all bases, and the bases themselves: how far each was
  # taken.
  at = core.alloc(8 * (n + 1))
  from = core.alloc(8 * (n + 1))
  most = 1
  for i in 0..<n {
    store(at + 8 * i, 0)
    store(from + 8 * i, load(load(bases + 8 + 8 * i) + 24))
    most += load32(load(from + 8 * i) + 4)
  }
  store(at + 8 * n, 0)
  store(from + 8 * n, bases)
  r = errors.tuple(most)
  store(r + 8, t)
  k = 1
  while true {
    left = false
    best = 0
    i = 0
    while i <= n and best == 0 {
      m = load(from + 8 * i)
      j = load(at + 8 * i)
      if j < load32(m + 4) {
        left = true
        x = load(m + 8 + 8 * j)
        if not is_later(x, at, from, n) {
          best = x
        }
      }
      i += 1
    }
    if not left {
      break
    }
    if best == 0 {
      fail_order(bases)
    }
    store(r + 8 + 8 * k, best)
    k += 1
    for i in 0..n {
      m = load(from + 8 * i)
      j = load(at + 8 * i)
      if j < load32(m + 4) {
        if load(m + 8 + 8 * j) == best {
          store(at + 8 * i, j + 1)
        }
      }
    }
  }
  store32(r + 4, k)
  return r
}

# Whether one of the orders has x after its next type.
fn is_later(x, at, from, n) {
  for i in 0..n {
    m = load(from + 8 * i)
    j = load(at + 8 * i) + 1
    while j < load32(m + 4) {
      if load(m + 8 + 8 * j) == x {
        return true
      }
      j += 1
    }
  }
  return false
}

fn fail_order(bases) {
  sb = core.sb_new()
  texts.add(sb, "Cannot create a consistent method resolution order (MRO) for bases ")
  for i in 0..<load32(bases + 4) {
    if i > 0 {
      texts.add(sb, ", ")
    }
    texts.add(sb, load(load(bases + 8 + 8 * i) + 8))
  }
  errors.type_error(texts.done(sb))
}

# ---------------------------------------------------------------- abstract methods

# The names of the methods that a class still has to write are found by the
# module abc (library/abc.py).
fn fail_abstract(t) {
  names = lists.sorted(load(t + 96), kinds.MISSING, kinds.FALSE)
  n = load32(names + 4)
  sb = core.sb_new()
  texts.add(sb, "Can't instantiate abstract class ")
  texts.add(sb, load(t + 8))
  texts.add(sb, " without an implementation for abstract method")
  if n > 1 {
    texts.add(sb, "s")
  }
  for i in 0..<n {
    if i > 0 {
      texts.add(sb, ",")
    }
    texts.add(sb, " '")
    texts.add(sb, load(load(names + 16) + 8 * i))
    texts.add(sb, "'")
  }
  errors.type_error(texts.done(sb))
}

# ---------------------------------------------------------------- making instances

# t(…), for any type.
fn construct(t, p, n, names) {
  meta = load(t + 40)
  if meta != types.at(kinds.TYPE_TYPE) {
    f = types.find(meta, "__call__")
    if types.kind(f) == kinds.FUNCTION {
      return calls.call_with(f, t, p, n, names)
    }
  }
  return create(t, p, n, names)
}

# The function with which instances of an own class with nothing special are
# made ready, or 0.
fn simple_init(t) {
  if load32(t + 56) != 0 or load(t + 96) != 0 or load(t + 40) != types.at(kinds.TYPE_TYPE) {
    return 0
  }
  if bit_and(load32(t + 4), types.OWN + types.ERROR) != types.OWN {
    return 0
  }
  f = types.find(t, "__init__")
  if types.kind(f) != kinds.FUNCTION {
    return 0
  }
  if types.find(t, "__new__") != kinds.MISSING {
    if not types.is_usual(types.find(t, "__new__")) {
      return 0
    }
  }
  return f
}

fn construct0(t) {
  f = simple_init(t)
  if f != 0 {
    at = calls.place(f, 1)
    if at != 0 {
      o = types.instance(t)
      want_none(call_table(at, o))
      return o
    }
  }
  return construct(t, 0, 0, 0)
}

fn construct1(t, a) {
  if t == types.at(kinds.TYPE_TYPE) {
    return types.told_of(a)
  }
  f = simple_init(t)
  if f != 0 {
    at = calls.place(f, 2)
    if at != 0 {
      o = types.instance(t)
      want_none(call_table(at, o, a))
      return o
    }
  }
  p = core.alloc(8)
  store(p, a)
  return construct(t, p, 1, 0)
}

fn construct2(t, a, b) {
  f = simple_init(t)
  if f != 0 {
    at = calls.place(f, 3)
    if at != 0 {
      o = types.instance(t)
      want_none(call_table(at, o, a, b))
      return o
    }
  }
  p = core.alloc(16)
  store(p, a)
  store(p + 8, b)
  return construct(t, p, 2, 0)
}

fn construct3(t, a, b, c) {
  f = simple_init(t)
  if f != 0 {
    at = calls.place(f, 4)
    if at != 0 {
      o = types.instance(t)
      want_none(call_table(at, o, a, b, c))
      return o
    }
  }
  p = core.alloc(24)
  store(p, a)
  store(p + 8, b)
  store(p + 16, c)
  return construct(t, p, 3, 0)
}

fn want_none(v) {
  if v != kinds.NONE {
    errors.fail_for("__init__() should return None, not '", v, "'")
  }
}

fn create(t, p, n, names) {
  if bit_and(load32(t + 4), types.OWN) == 0 {
    f = load(t + 64)
    if f != 0 {
      return calls.call_builtin(f, p, n, names)
    }
    if bit_and(load32(t + 4), types.ERROR) == 0 {
      if t == types.at(kinds.NONE_TYPE) or t == types.at(kinds.ELLIPSIS_TYPE) or t == types.at(kinds.NOT_IMPLEMENTED_TYPE) {
        if n + calls.many_names(names) > 0 {
          errors.fail3(kinds.TYPE_ERROR, "", load(t + 8), " takes no arguments")
        }
        if t == types.at(kinds.NONE_TYPE) {
          return kinds.NONE
        }
        if t == types.at(kinds.ELLIPSIS_TYPE) {
          return types.ELLIPSIS
        }
        return types.NOT_IMPLEMENTED
      }
      errors.fail3(kinds.TYPE_ERROR, "cannot create '", load(t + 8), "' instances")
    }
    return new_error(t, p, n, names)
  }
  f = types.find(t, "__new__")
  o = 0
  if types.kind(f) == kinds.STATICMETHOD {
    o = calls.call_with(load(f + 8), t, p, n, names)
    if not types.is_part_of(types.of(o), t) {
      return o
    }
  } else {
    o = usual_new(t, p, n, names)
  }
  f = types.find(t, "__init__")
  if types.kind(f) == kinds.FUNCTION {
    want_none(calls.call_with(f, o, p, n, names))
  } else if f != kinds.MISSING and not types.is_usual(f) {
    want_none(calls.call(types.bind(f, o, t), p, n, names))
  } else {
    usual_init(o, p, n, names)
  }
  return o
}

fn new_error(t, p, n, names) {
  args = lists.tuple_of(p, n)
  if load32(t + 60) == kinds.BASE_EXCEPTION_GROUP or load32(t + 60) == kinds.EXCEPTION_GROUP {
    t = check_group(t, p, n)
  }
  if load32(t + 60) == kinds.OS_ERROR and n >= 2 and n <= 5 and bit_and(load32(t + 4), types.OWN) == 0 {
    # OSError(2, "…") is a FileNotFoundError.
    k = arith.whole(load(p))
    if k != kinds.MISSING {
      t = types.at(errors.type_of_number(ops.plain(k)))
    }
  }
  e = types.instance(t)
  errors.prepare(e, args)
  if calls.many_names(names) > 0 {
    names_of_error(e, p + 8 * n, names)
  }
  return e
}

# Looks at the message and the exceptions of a group, and gives its type.
fn check_group(t, p, n) {
  if n != 2 {
    sb = core.sb_new()
    texts.add(sb, "BaseExceptionGroup.__new__() takes exactly 2 arguments (")
    core.sb_int(sb, n)
    texts.add(sb, " given)")
    errors.type_error(texts.done(sb))
  }
  if not texts.is_text(load(p)) {
    errors.fail_for("BaseExceptionGroup.__new__() argument 1 must be str, not ", load(p), "")
  }
  k = types.kind(load(p + 8))
  if k != kinds.LIST and k != kinds.TUPLE {
    errors.type_error("second argument (exceptions) must be a sequence")
  }
  list = lists.to_tuple(load(p + 8))
  many = load32(list + 4)
  if many == 0 {
    errors.value_error("second argument (exceptions) must be a non-empty sequence")
  }
  usual = true
  for i in 0..<many {
    x = load(list + 8 + 8 * i)
    if not errors.is_error(x) {
      sb = core.sb_new()
      texts.add(sb, "Item ")
      core.sb_int(sb, i)
      texts.add(sb, " of second argument (exceptions) is not an exception")
      errors.value_error(texts.done(sb))
    }
    if not types.is_a(x, kinds.EXCEPTION) {
      usual = false
    }
  }
  if load32(t + 60) == kinds.EXCEPTION_GROUP and not usual {
    errors.type_error("Cannot nest BaseExceptions in an ExceptionGroup")
  }
  if usual and t == types.at(kinds.BASE_EXCEPTION_GROUP) {
    return types.at(kinds.EXCEPTION_GROUP)
  }
  return t
}

# ImportError(…, name=…), AttributeError(…, name=…, obj=…)
fn names_of_error(e, p, names) {
  r = errors.record_of(e)
  t = types.of(e)
  for i in 0..<load32(names + 4) {
    name = load(names + 8 + 8 * i)
    v = load(p + 8 * i)
    if name == "name" and (types.is_a(e, kinds.IMPORT_ERROR) or types.is_a(e, kinds.ATTRIBUTE_ERROR) or types.is_a(e, kinds.NAME_ERROR)) {
      store(r + 56, v)
    } else if name == "obj" and types.is_a(e, kinds.ATTRIBUTE_ERROR) {
      store(r + 64, v)
    } else if name == "path" and types.is_a(e, kinds.IMPORT_ERROR) {
      store(r + 64, v)
    } else if name == "name_from" and types.is_a(e, kinds.IMPORT_ERROR) {
      store(r + 72, v)
    } else {
      errors.fail3(kinds.TYPE_ERROR, "", load(t + 8), "() takes no keyword arguments")
    }
  }
}

# Whether t has a method of the program with this name.
fn has_own(t, name) {
  f = types.find(t, name)
  return f != kinds.MISSING and not types.is_usual(f)
}

# What object.__new__ and those of the other built-in types do, for a class
# of the program.
fn usual_new(t, p, n, names) {
  if load32(t + 56) == kinds.TYPE {
    # A metaclass without a __new__ of its own: M("A", (), {…}).
    return class_from(t, p, n, names)
  }
  if load(t + 96) != 0 {
    fail_abstract(t)
  }
  o = types.instance(t)
  k = load32(t + 56)
  many = n + calls.many_names(names)
  if bit_and(load32(t + 4), types.ERROR) != 0 {
    errors.prepare(o, lists.tuple_of(p, n))
    if calls.many_names(names) > 0 and not has_own(t, "__init__") {
      names_of_error(o, p + 8 * n, names)
    }
    return o
  }
  if k == 0 {
    if many > 0 {
      if has_own(t, "__new__") {
        errors.type_error("object.__new__() takes exactly one argument (the type to instantiate)")
      }
      if not has_own(t, "__init__") {
        errors.fail3(kinds.TYPE_ERROR, "", load(t + 8), "() takes no arguments")
      }
    }
    return o
  }
  store(o + 24, new_inside(t, k, p, n, names))
  return o
}

fn new_inside(t, k, p, n, names) {
  if k == kinds.LIST {
    return lists.new(0)
  }
  if k == kinds.DICT {
    return dicts.new()
  }
  if k == kinds.SET {
    return sets.new(kinds.SET)
  }
  if k == kinds.BYTEARRAY {
    return bytes.new(kinds.BYTEARRAY, 0)
  }
  # The others get their value at once, from the first built-in type.
  mro = load(t + 24)
  i = 0
  while bit_and(load32(load(mro + 8 + 8 * i) + 4), types.OWN) != 0 or load32(load(mro + 8 + 8 * i) + 56) != k {
    i += 1
  }
  base = load(mro + 8 + 8 * i)
  if k == kinds.TYPE {
    return 0
  }
  if bit_and(load32(base + 4), types.INIT) != 0 {
    # Empty: __init__ fills it.
    return types.inside(calls.call_builtin(load(base + 64), p, 0, 0))
  }
  return types.inside(calls.call_builtin(load(base + 64), p, n, names))
}

fn usual_init(o, p, n, names) {
  t = types.of(o)
  k = load32(t + 56)
  if k == kinds.LIST or k == kinds.SET {
    if calls.many_names(names) > 0 {
      errors.fail3(kinds.TYPE_ERROR, "", load(t + 8), "() takes no keyword arguments")
    }
    if n > 1 {
      sb = core.sb_new()
      texts.add(sb, load(t + 8))
      texts.add(sb, " expected at most 1 argument, got ")
      core.sb_int(sb, n)
      errors.type_error(texts.done(sb))
    }
    x = load(o + 24)
    if k == kinds.LIST {
      lists.l_clear(x)
      if n == 1 {
        lists.l_extend(x, load(p))
      }
    } else {
      sets.s_clear(x)
      if n == 1 {
        sets.add_all(x, load(p))
      }
    }
    return 0
  }
  if k == kinds.DICT {
    fill_dict(load(o + 24), p, n, names)
    return 0
  }
  if k == kinds.BYTEARRAY {
    q = calls.call_builtin(load(types.at(kinds.BYTEARRAY_TYPE) + 64), p, n, names)
    bytes.become(load(o + 24), q)
  }
}

# dict(…): from another dict or from pairs, and names.
fn fill_dict(d, p, n, names) {
  if n > 1 {
    sb = core.sb_new()
    texts.add(sb, "dict expected at most 1 argument, got ")
    core.sb_int(sb, n)
    errors.type_error(texts.done(sb))
  }
  if n == 1 {
    ops.update_dict(d, load(p))
  }
  for i in 0..<calls.many_names(names) {
    dicts.set_name(d, load(names + 8 + 8 * i), load(p + 8 * (n + i)))
  }
}

# ---------------------------------------------------------------- the same as methods

# object.__init__(…) and those of other built-in types: args and named are
# what a call has given.
fn m_init(o, args, named) {
  t = types.of(o)
  if errors.is_error(o) {
    r = errors.record_of(o)
    store(r + 8, args)
    errors.named(o, args)
    return kinds.NONE
  }
  k = load32(t + 56)
  if k == kinds.LIST or k == kinds.DICT or k == kinds.SET or k == kinds.BYTEARRAY {
    call_init(o, args, named)
    return kinds.NONE
  }
  if load32(args + 4) + dicts.count(named) > 0 and k == 0 {
    if types.kind(o) == kinds.INSTANCE and has_own(t, "__init__") or not has_own(t, "__new__") {
      errors.type_error("object.__init__() takes exactly one argument (the instance to initialize)")
    }
  }
  return kinds.NONE
}

fn call_init(o, args, named) {
  n = load32(args + 4)
  m = dicts.count(named)
  p = core.alloc(8 * (n + m))
  mem_copy(p, args + 8, 8 * n)
  names = errors.tuple(m)
  q = dicts.first(named)
  i = 0
  while q != 0 {
    store(names + 8 + 8 * i, load(q + 8))
    store(p + 8 * (n + i), load(q + 16))
    i += 1
    q = dicts.next(named, q)
  }
  if types.kind(o) != kinds.INSTANCE {
    # A list of the program itself: list.__init__(l, …)
    x = o
    o = core.alloc(32)
    store32(o, kinds.INSTANCE)
    store(o + 8, load(types.of(x) + 48))
    store(o + 24, x)
  }
  usual_init(o, p, n, names)
}

# object.__new__(cls, …) and those of other built-in types.
fn m_new(t, args, named) {
  if not types.is_type(t) {
    errors.fail_for("object.__new__(X): X is not a type object (", t, ")")
  }
  if types.is_part_of(t, types.at(kinds.TYPE_TYPE)) {
    # A type of types: name, bases and content.
    if load32(args + 4) != 3 {
      errors.type_error("type.__new__() takes exactly 3 arguments")
    }
    return type_new(t, load(args + 8), load(args + 16), load(args + 24), named)
  }
  n = load32(args + 4)
  m = dicts.count(named)
  p = core.alloc(8 * (n + m))
  mem_copy(p, args + 8, 8 * n)
  names = errors.tuple(m)
  q = dicts.first(named)
  i = 0
  while q != 0 {
    store(names + 8 + 8 * i, load(q + 8))
    store(p + 8 * (n + i), load(q + 16))
    i += 1
    q = dicts.next(named, q)
  }
  if bit_and(load32(t + 4), types.OWN) == 0 {
    return create(t, p, n, names)
  }
  return usual_new(t, p, n, names)
}

fn type_new(meta, name, bases, content, named) {
  if not texts.is_text(name) {
    errors.fail_for("type.__new__() argument 1 must be str, not ", name, "")
  }
  if types.kind(bases) != kinds.TUPLE {
    errors.fail_for("type.__new__() argument 2 must be tuple, not ", bases, "")
  }
  content = types.inside(content)
  if types.kind(content) != kinds.DICT {
    errors.fail_for("type.__new__() argument 3 must be dict, not ", content, "")
  }
  return new_type(meta, name, bases, dicts.copy(content), named)
}

fn class_from(meta, p, n, names) {
  if n != 3 {
    sb = core.sb_new()
    texts.add(sb, "type.__new__() takes exactly 3 arguments (")
    core.sb_int(sb, n)
    texts.add(sb, " given)")
    errors.type_error(texts.done(sb))
  }
  named = dicts.new()
  for i in 0..<calls.many_names(names) {
    dicts.set_name(named, load(names + 8 + 8 * i), load(p + 8 * (n + i)))
  }
  return type_new(meta, load(p), load(p + 8), load(p + 16), named)
}

# type(v), or type(name, bases, content)
fn b_type(args, named) {
  n = load32(args + 4)
  if n == 1 and dicts.count(named) == 0 {
    return types.told_of(load(args + 8))
  }
  if n != 3 {
    errors.type_error("type() takes 1 or 3 arguments")
  }
  bases = load(args + 16)
  meta = types.at(kinds.TYPE_TYPE)
  if types.kind(bases) == kinds.TUPLE {
    meta = find_metaclass(bases, named)
  }
  if meta != types.at(kinds.TYPE_TYPE) {
    # The class of its bases makes it.
    return m_call_type(meta, args, named)
  }
  t = type_new(meta, load(args + 8), bases, load(args + 24), named)
  if dicts.get_name(load(t + 16), "__module__") == kinds.MISSING {
    store(t + 72, "__main__")
    dicts.set_name(load(t + 16), "__module__", "__main__")
  }
  return t
}

# type.__call__(cls, …)
fn m_call_type(t, args, named) {
  n = load32(args + 4)
  m = dicts.count(named)
  p = core.alloc(8 * (n + m))
  mem_copy(p, args + 8, 8 * n)
  names = errors.tuple(m)
  q = dicts.first(named)
  i = 0
  while q != 0 {
    store(names + 8 + 8 * i, load(q + 8))
    store(p + 8 * (n + i), load(q + 16))
    i += 1
    q = dicts.next(named, q)
  }
  return create(t, p, n, names)
}

fn m_init_subclass(t, args, named) {
  if dicts.count(named) > 0 {
    errors.fail3(kinds.TYPE_ERROR, "", load(t + 80), ".__init_subclass__() takes no keyword arguments")
  }
  return kinds.NONE
}

fn m_subclasshook(t, args) {
  return types.NOT_IMPLEMENTED
}

fn m_mro(t) {
  return lists.to_list(load(t + 24))
}

fn m_subclasses(t) {
  if load(t + 112) == 0 {
    return lists.new(0)
  }
  return lists.l_copy(load(t + 112))
}

fn m_instancecheck(t, v) {
  return core.truth(types.is_part_of(types.of(v), t))
}

# object.__getattribute__(o, name) and the others for attributes
fn m_getattribute(o, name) {
  name = types.intern(name)
  v = kinds.MISSING
  if types.kind(o) == kinds.INSTANCE {
    v = types.usual_get(o, name, types.of(o))
  } else {
    v = types.get_or(o, name)
  }
  if v == kinds.MISSING {
    types.fail_no_attribute(o, name)
  }
  return v
}

fn m_setattr(o, name, v) {
  name = types.intern(name)
  if types.kind(o) == kinds.INSTANCE {
    types.usual_set(o, name, v)
  } else if types.kind(o) == kinds.TYPE {
    types.usual_set_of_type(o, name, v)
  } else {
    types.set(o, name, v)
  }
  return kinds.NONE
}

fn m_delattr(o, name) {
  name = types.intern(name)
  if types.kind(o) == kinds.INSTANCE {
    types.usual_delete(o, name)
  } else if types.kind(o) == kinds.TYPE {
    types.usual_delete_of_type(o, name)
  } else {
    types.delete(o, name)
  }
  return kinds.NONE
}

# object.__format__(o, spec), int.__format__(o, spec) and so on: what the
# built-in type says, whatever the class of o does.
fn m_format(o, spec) {
  if types.kind(o) != kinds.INSTANCE or not texts.is_text(types.inside(spec)) {
    return functions.b_format(o, spec)
  }
  if texts.size(types.inside(spec)) == 0 {
    return show.text(o)
  }
  x = types.inside(o)
  if x == o {
    errors.fail_for("unsupported format string passed to ", o, ".__format__")
  }
  return functions.b_format(x, spec)
}

fn m_repr(o) {
  if types.kind(o) == kinds.INSTANCE {
    if errors.is_error(o) or types.inside(o) != o {
      # The one of the built-in type.
      old = load(o + 8)
      t = load(old + 8)
      sb = core.sb_new()
      if errors.is_error(o) {
        texts.add(sb, load(t + 8))
        args = load(errors.record_of(o) + 8)
        if load32(args + 4) == 1 {
          core.sb_char(sb, 40)
          show.add_repr(sb, load(args + 8))
          core.sb_char(sb, 41)
        } else {
          show.add_repr(sb, args)
        }
      } else {
        show.add_repr(sb, types.inside(o))
      }
      return texts.done(sb)
    }
    sb = core.sb_new()
    show.add_object(sb, o)
    return texts.done(sb)
  }
  return show.repr(o)
}

fn m_str(o) {
  if types.kind(o) == kinds.INSTANCE {
    if errors.is_error(o) {
      sb = core.sb_new()
      show.add_error_text(sb, o)
      return texts.done(sb)
    }
    x = types.inside(o)
    if x != o {
      return show.text(x)
    }
    return show.repr(o)
  }
  return show.text(o)
}

fn m_eq(o, other) {
  x = types.inside(o)
  if x == o and types.kind(o) == kinds.INSTANCE {
    if o == other {
      return kinds.TRUE
    }
    return types.NOT_IMPLEMENTED
  }
  other = types.inside(other)
  if ops.equal(x, other) {
    return kinds.TRUE
  }
  if types.kind(x) != types.kind(other) or x == kinds.NONE {
    return types.NOT_IMPLEMENTED
  }
  return kinds.FALSE
}

fn m_ne(o, other) {
  if types.kind(o) == kinds.INSTANCE {
    f = ops.own_method(types.of(o), "__eq__")
    if f != kinds.MISSING {
      r = ops.call_own1(f, o, other)
      if r == types.NOT_IMPLEMENTED {
        return r
      }
      return core.truth(not ops.truth(r))
    }
  }
  r = m_eq(o, other)
  if r == types.NOT_IMPLEMENTED {
    return r
  }
  return core.truth(r == kinds.FALSE)
}

fn m_hash(o) {
  x = types.inside(o)
  if x == o and types.kind(o) == kinds.INSTANCE {
    return functions.hash_as_number(shift_right(o, 4))
  }
  return functions.hash_as_number(ops.hash(x))
}

# ---------------------------------------------------------------- super

# super() in a method: the cell with its class, and its first argument.
fn super_here(cell, me) {
  t = load(cell + 8)
  if t == kinds.MISSING {
    errors.fail(kinds.RUNTIME_ERROR, "super(): empty __class__ cell")
  }
  return b_super(t, me)
}

fn no_super() {
  errors.fail(kinds.RUNTIME_ERROR, "super(): no arguments")
}

fn b_super(t, me) {
  if t == kinds.MISSING {
    no_super()
  }
  if not types.is_type(t) {
    errors.fail_for("super() argument 1 must be a type, not ", t, "")
  }
  s = core.alloc(32)
  store(s, kinds.SUPER)
  store(s + 8, t)
  if me == kinds.MISSING {
    store(s + 16, kinds.NONE)
    store(s + 24, 0)
    return s
  }
  store(s + 16, me)
  goal = types.of(me)
  if types.is_type(me) {
    if types.is_part_of(me, t) {
      goal = me
    }
  }
  if not types.is_part_of(goal, t) {
    sb = core.sb_new()
    texts.add(sb, "super(type, obj): obj (")
    if types.is_type(me) {
      texts.add(sb, "type ")
      texts.add(sb, load(me + 8))
    } else {
      texts.add(sb, "instance of ")
      texts.add(sb, types.name_of(me))
    }
    texts.add(sb, ") is not an instance or subtype of type (")
    texts.add(sb, load(t + 8))
    texts.add(sb, ").")
    errors.type_error(texts.done(sb))
  }
  store(s + 24, goal)
  return s
}

# ---------------------------------------------------------------- property and others

fn b_property(get, set, delete, doc) {
  p = core.alloc(40)
  store(p, kinds.PROPERTY)
  store(p + 8, or_none(get))
  store(p + 16, or_none(set))
  store(p + 24, or_none(delete))
  store(p + 32, or_none(doc))
  if doc == kinds.MISSING and types.kind(get) == kinds.FUNCTION {
    store(p + 32, calls.function_own(get, "__doc__"))
  }
  return p
}

fn or_none(v) {
  if v == kinds.MISSING {
    return kinds.NONE
  }
  return v
}

fn property_with(p, at, f) {
  q = core.alloc(40)
  mem_copy(q, p, 40)
  store(q + at, f)
  return q
}

fn p_getter(p, f) {
  return property_with(p, 8, f)
}

fn p_setter(p, f) {
  return property_with(p, 16, f)
}

fn p_deleter(p, f) {
  return property_with(p, 24, f)
}

# property.__set__(o, value) and property.__delete__(o)
fn p_set(p, o, v) {
  if load32(p + 4) == 0 {
    calls.property_set(p, o, fields.d_name(p), v)
  } else {
    types.usual_set(o, fields.d_name(p), v)
  }
  return kinds.NONE
}

fn p_delete(p, o) {
  if load32(p + 4) == 0 {
    calls.property_delete(p, o, fields.d_name(p))
  } else {
    types.usual_delete(o, fields.d_name(p))
  }
  return kinds.NONE
}

fn b_classmethod(f) {
  m = core.alloc(16)
  store(m, kinds.CLASSMETHOD)
  store(m + 8, f)
  return m
}

fn b_staticmethod(f) {
  m = core.alloc(16)
  store(m, kinds.STATICMETHOD)
  store(m + 8, f)
  return m
}

fn b_object(args, named) {
  if load32(args + 4) > 0 or dicts.count(named) > 0 {
    errors.type_error("object() takes no arguments")
  }
  return types.instance(types.at(kinds.OBJECT_TYPE))
}

# ---------------------------------------------------------------- isinstance and issubclass

fn b_isinstance(v, t) {
  return core.truth(is_instance(v, t))
}

fn is_instance(v, t) {
  k = types.kind(t)
  if k == kinds.TYPE {
    own = types.told_of(v)
    if own == t {
      return true
    }
    if load(t + 40) != types.at(kinds.TYPE_TYPE) {
      f = types.find(load(t + 40), "__instancecheck__")
      if types.kind(f) == kinds.FUNCTION {
        return ops.truth(calls.call2(f, t, v))
      }
      if functions.is_like(own, t) {
        return true
      }
    }
    if types.is_part_of(own, t) {
      return true
    }
    if types.kind(v) == kinds.INSTANCE {
      if types.find(own, "__class__") != kinds.MISSING {
        return says_so(v, own, t)
      }
    }
    return false
  }
  if k == kinds.TUPLE {
    for i in 0..<load32(t + 4) {
      if is_instance(v, load(t + 8 + 8 * i)) {
        return true
      }
    }
    return false
  }
  if k == kinds.UNION {
    u = load(t + 8)
    for i in 0..<load32(u + 4) {
      if is_instance(v, load(u + 8 + 8 * i)) {
        return true
      }
    }
    return false
  }
  if k == kinds.GENERIC {
    errors.type_error("isinstance() argument 2 cannot be a parameterized generic")
  }
  if t == kinds.NONE {
    # Only in a union, int | None.
    return v == kinds.NONE
  }
  if k == kinds.INSTANCE {
    f = types.special(t, "__instancecheck__")
    if f != kinds.MISSING {
      return ops.truth(calls.call2(f, t, v))
    }
  }
  errors.type_error("isinstance() arg 2 must be a type, a tuple of types, or a union")
}

# Whether an object whose class has its own `__class__` calls itself one of
# type t, as mocks do.
fn says_so(v, own, t) {
  frame = errors.FRAME
  handling = errors.HANDLING
  c = kinds.MISSING
  try {
    c = types.get_or(v, "__class__")
  } catch e {
    if not errors.is_a(e, kinds.ATTRIBUTE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  if c == own or not types.is_type(c) {
    return false
  }
  if load(t + 40) != types.at(kinds.TYPE_TYPE) {
    if functions.is_like(c, t) {
      return true
    }
  }
  return types.is_part_of(c, t)
}

fn b_issubclass(c, t) {
  if not types.is_type(c) {
    errors.type_error("issubclass() arg 1 must be a class")
  }
  return core.truth(is_subclass(c, t))
}

fn is_subclass(c, t) {
  k = types.kind(t)
  if k == kinds.TYPE {
    if load(t + 40) != types.at(kinds.TYPE_TYPE) {
      f = types.find(load(t + 40), "__subclasscheck__")
      if types.kind(f) == kinds.FUNCTION {
        return ops.truth(calls.call2(f, t, c))
      }
      if functions.is_like(c, t) {
        return true
      }
    }
    return types.is_part_of(c, t)
  }
  if k == kinds.TUPLE or k == kinds.UNION {
    if k == kinds.UNION {
      t = load(t + 8)
    }
    for i in 0..<load32(t + 4) {
      if is_subclass(c, load(t + 8 + 8 * i)) {
        return true
      }
    }
    return false
  }
  if k == kinds.GENERIC {
    errors.type_error("issubclass() argument 2 cannot be a parameterized generic")
  }
  if t == kinds.NONE {
    return c == types.at(kinds.NONE_TYPE)
  }
  if k == kinds.INSTANCE {
    f = types.special(t, "__subclasscheck__")
    if f != kinds.MISSING {
      return ops.truth(calls.call2(f, t, c))
    }
  }
  errors.type_error("issubclass() arg 2 must be a class, a tuple of classes, or a union")
}

# ---------------------------------------------------------------- the statements of a class

# What a name in the statements of a class has, or MISSING. `content` is a
# dict, unless a metaclass has given something else.
fn look(content, name) {
  if load32(content) == kinds.DICT {
    return dicts.get_name(content, name)
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return ops.item(content, name)
  } catch e {
    if not errors.is_a(e, kinds.KEY_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  return kinds.MISSING
}

fn give(content, name, v) {
  if load32(content) == kinds.DICT {
    dicts.set_name(content, name, v)
    return 0
  }
  ops.set_item(content, name, v)
}

# del name
fn take(content, name) {
  if look(content, name) == kinds.MISSING {
    errors.no_name(name)
  }
  ops.delete_item(content, name)
}

# name: type
fn annotate(content, name, type) {
  d = look(content, "__annotations__")
  if d == kinds.MISSING {
    d = dicts.new()
    give(content, "__annotations__", d)
  }
  ops.set_item(d, name, type)
}

# Whether instances of a class count as lists, or as dicts, in patterns.
fn is_sequence(t) {
  return bit_and(load32(t + 4), types.LIKE_LIST) != 0
}

fn is_mapping(t) {
  return bit_and(load32(t + 4), types.LIKE_DICT) != 0
}
