# raw
# Calls of functions, methods and types in programs written in Python.
#
# A function (FUNCTION: made by def or lambda; BUILTIN: from this runtime):
#   +4    how many variables of the functions around it it has with it
#   +8    what is known about it
#   +16   the values of parameters that are not given: those of the last
#         plain ones (a tuple, or 0), +24 those of the named ones (a tuple
#         with MISSING for those that have to be given, or 0)
#   +32   its attributes (a dict, or 0)
#   +40   the variables of the functions around it (cells)
#
# What is known about a function, made by the compiler:
#   +0    for 0 to 8 arguments, the place in the table of a function that
#         takes just these (4 bytes each), or 0 when that is not so easy
#   +36   the place of one that takes the address of all parameters
#   +40   its name, +48 its name with those of what is around it
#   +56   how many arguments it needs, +60 how many plain parameters it has
#   +64   how many that can only be given by name, +68 flags
#   +72   how many can not be given by name, +76 how many there are in all
#   +80   the names of all (a tuple): plain ones, those only given by name,
#         the one for the other arguments, the one for other names
#   +88   __doc__, +96 the line where it is defined, +100 how messages speak
#         of a built-in one
#   +104  the names of its variables (a tuple, or 0), +112 the module

import "../core"
import "classes"
import "dicts"
import "errors"
import "kinds"
import "lists"
import "loops"
import "ops"
import "show"
import "suggest"
import "texts"
import "types"

let INFO_SIZE = 120
let REST = 1
let OTHERS = 2
let GENERATOR = 4
let COROUTINE = 8
# A built-in one: a method that works on the object inside of an instance;
# arguments that are not given are MISSING.
let INSIDE = 16
let IS_BUILTIN = 32
# A built-in one that is a method: its first argument is the object, and
# messages do not count it.
let METHOD = 64
# One of a type of a module: see types.is_usual.
let OWN_WAY = 256
# How a built-in one speaks of a wrong number of arguments (+100).
let NONE_AT_ALL = 1
let EXACTLY_ONE = 2
let EXPECTED = 3
let TAKES = 4
let MISSING_ONE = 5
# As functions written in Python do.
let LIKE_PYTHON = 6
# A function that has a hidden object in front of its arguments: messages
# count it.
let HIDDEN = 128
# One that was made while the program runs: see modules/evaluated.os.
let MADE = 512

# The places in the program where an attribute is used: each has the address
# of the one before it at +32, and this is the last one.
var SITES = 0

fn forget_sites() {
  p = SITES
  while p != 0 {
    store(p, 0)
    store(p + 24, 0)
    p = load(p + 32)
  }
}

# ---------------------------------------------------------------- calls with a few arguments

# The place of a function that takes n arguments, or 0. SELF is set for it.
fn place(f, n) {
  if bit_and(f, 3) != 0 or below(f, 8) {
    return 0
  }
  if bit_and(load32(f), -2) != kinds.FUNCTION {
    return 0
  }
  core.SELF = f
  return load32(load(f + 8) + 4 * n)
}

fn call0(f) {
  t = place(f, 0)
  if t != 0 {
    return call_table(t)
  }
  k = types.kind(f)
  if k == kinds.BOUND {
    return call1(load(f + 8), load(f + 16))
  }
  if k == kinds.TYPE {
    return classes.construct0(f)
  }
  return call(f, 0, 0, 0)
}

fn call1(f, a) {
  t = place(f, 1)
  if t != 0 {
    return call_table(t, a)
  }
  k = types.kind(f)
  if k == kinds.BOUND {
    return call2(load(f + 8), load(f + 16), a)
  }
  if k == kinds.TYPE {
    return classes.construct1(f, a)
  }
  p = core.alloc(8)
  store(p, a)
  return call(f, p, 1, 0)
}

fn call2(f, a, b) {
  t = place(f, 2)
  if t != 0 {
    return call_table(t, a, b)
  }
  k = types.kind(f)
  if k == kinds.BOUND {
    return call3(load(f + 8), load(f + 16), a, b)
  }
  if k == kinds.TYPE {
    return classes.construct2(f, a, b)
  }
  p = core.alloc(16)
  store(p, a)
  store(p + 8, b)
  return call(f, p, 2, 0)
}

fn call3(f, a, b, c) {
  t = place(f, 3)
  if t != 0 {
    return call_table(t, a, b, c)
  }
  k = types.kind(f)
  if k == kinds.BOUND {
    return call4(load(f + 8), load(f + 16), a, b, c)
  }
  if k == kinds.TYPE {
    return classes.construct3(f, a, b, c)
  }
  p = core.alloc(24)
  store(p, a)
  store(p + 8, b)
  store(p + 16, c)
  return call(f, p, 3, 0)
}

fn call4(f, a, b, c, d) {
  t = place(f, 4)
  if t != 0 {
    return call_table(t, a, b, c, d)
  }
  p = core.alloc(32)
  store(p, a)
  store(p + 8, b)
  store(p + 16, c)
  store(p + 24, d)
  return call(f, p, 4, 0)
}

fn can_be_called(f) {
  k = types.kind(f)
  if k == kinds.INSTANCE {
    return types.special(f, "__call__") != kinds.MISSING
  }
  return k == kinds.FUNCTION or k == kinds.BUILTIN or k == kinds.BOUND or k == kinds.TYPE or k == kinds.UNBOUND or k == kinds.GENERIC or k == kinds.STATICMETHOD
}

# ---------------------------------------------------------------- calls in general

# Calls f with the n values at p, and after them one for each of `names` (a
# tuple of texts, or 0).
fn call(f, p, n, names) {
  k = types.kind(f)
  if k == kinds.FUNCTION {
    return call_function(f, p, n, names)
  }
  if k == kinds.BUILTIN {
    return call_builtin(f, p, n, names)
  }
  if k == kinds.BOUND {
    return call_with(load(f + 8), load(f + 16), p, n, names)
  }
  if k == kinds.TYPE {
    return classes.construct(f, p, n, names)
  }
  if k == kinds.UNBOUND {
    return call_unbound(f, p, n, names)
  }
  if k == kinds.INSTANCE {
    m = types.special(f, "__call__")
    if m != kinds.MISSING {
      return call(types.bind(m, f, types.of(f)), p, n, names)
    }
  }
  if k == kinds.GENERIC {
    return call(load(f + 8), p, n, names)
  }
  if k == kinds.STATICMETHOD {
    return call(load(f + 8), p, n, names)
  }
  errors.fail_for("'", f, "' object is not callable")
}

fn many_names(names) {
  if names == 0 {
    return 0
  }
  return load32(names + 4)
}

# The same with one more argument in front.
fn call_with(f, a, p, n, names) {
  all = n + many_names(names)
  q = core.alloc(8 * all + 8)
  store(q, a)
  mem_copy(q + 8, p, 8 * all)
  return call(f, q, n + 1, names)
}

# f(*args, **named): args is a tuple or a list, and named a dict or 0.
# f(*v): the values of v go to the list l.
fn add_star(l, v, f) {
  if not loops.can_go_through(v) {
    errors.fail5(kinds.TYPE_ERROR, function_shown(f), " argument after * must be an iterable, not ", types.name_of(v), "", "")
  }
  lists.add_all(l, v)
}

# f(…, **a, name = v)
fn add_one_named(named, name, v, f) {
  if dicts.find(named, name, texts.hash(name)) != 0 {
    errors.fail5(kinds.TYPE_ERROR, function_shown(f), " got multiple values for keyword argument '", name, "'", "")
  }
  dicts.set_name(named, name, v)
}

fn call_all(f, args, named) {
  n = load32(args + 4)
  p = args + 8
  if load32(args) == kinds.LIST {
    p = load(args + 16)
  }
  if named == 0 {
    return call(f, p, n, 0)
  }
  m = dicts.count(named)
  if m == 0 {
    return call(f, p, n, 0)
  }
  q = core.alloc(8 * (n + m))
  mem_copy(q, p, 8 * n)
  names = errors.tuple(m)
  e = dicts.first(named)
  i = 0
  while e != 0 {
    name = load(e + 8)
    if not texts.is_text(name) {
      errors.type_error("keywords must be strings")
    }
    store(names + 8 + 8 * i, types.intern(name))
    store(q + 8 * (n + i), load(e + 16))
    i += 1
    e = dicts.next(named, e)
  }
  return call(f, q, n, names)
}

# What a call has written after **: its keys go to the dict `named`, and
# none may be there already. f is for the message.
fn add_named(named, more, f) {
  more = types.inside(more)
  if types.kind(more) != kinds.DICT {
    keys = kinds.MISSING
    if types.kind(more) == kinds.INSTANCE {
      keys = types.get_or(more, "keys")
    }
    if keys == kinds.MISSING {
      errors.fail5(kinds.TYPE_ERROR, function_shown(f), " argument after ** must be a mapping, not ", types.name_of(more), "", "")
    }
    d = dicts.new()
    ops.update_dict(d, more)
    more = d
  }
  e = dicts.first(more)
  while e != 0 {
    if dicts.find(named, load(e + 8), load(e)) != 0 {
      errors.fail5(kinds.TYPE_ERROR, function_shown(f), " got multiple values for keyword argument '", show.text(load(e + 8)), "'", "")
    }
    dicts.put(named, load(e + 8), load(e), load(e + 16))
    e = dicts.next(more, e)
  }
  return named
}

# A function's name in messages: main.f()
fn function_shown(f) {
  k = types.kind(f)
  if k == kinds.BOUND {
    return function_shown(load(f + 8))
  }
  sb = core.sb_new()
  if k == kinds.FUNCTION {
    texts.add(sb, load(load(f + 8) + 112))
    core.sb_char(sb, 46)
    texts.add(sb, load(load(f + 8) + 48))
  } else if k == kinds.BUILTIN {
    texts.add(sb, load(load(f + 8) + 48))
  } else if k == kinds.TYPE {
    if bit_and(load32(f + 4), types.OWN) != 0 {
      texts.add(sb, load(f + 72))
      core.sb_char(sb, 46)
    }
    texts.add(sb, load(f + 80))
  } else {
    texts.add(sb, show.repr(f))
    return texts.done(sb)
  }
  texts.add(sb, "()")
  return texts.done(sb)
}

# ---------------------------------------------------------------- arguments and parameters

fn call_function(f, p, n, names) {
  info = load(f + 8)
  plain = load32(info + 60)
  named = load32(info + 64)
  flags = load32(info + 68)
  all = load32(info + 76)
  slots = core.alloc(8 * all)
  for i in 0..<all {
    store(slots + 8 * i, kinds.MISSING)
  }
  mem_copy(slots, p, 8 * core.least(n, plain))
  rest_at = slots + 8 * (plain + named)
  others = 0
  if bit_and(flags, REST) != 0 {
    more = 0
    if n > plain {
      more = n - plain
    }
    t = errors.tuple(more)
    mem_copy(t + 8, p + 8 * plain, 8 * more)
    store(rest_at, t)
    rest_at += 8
  }
  if bit_and(flags, OTHERS) != 0 {
    others = dicts.new()
    store(rest_at, others)
  }
  m = many_names(names)
  if m > 0 {
    take_named(info, slots, p + 8 * n, names, others, m)
  }
  if n > plain and bit_and(flags, REST) == 0 {
    fail_too_many(f, info, n, slots)
  }
  if n < plain {
    # The values for the last parameters.
    given = load(f + 16)
    k = 0
    if given != 0 {
      k = load32(given + 4)
    }
    lost = 0
    i = n
    while i < plain {
      if load(slots + 8 * i) == kinds.MISSING {
        if i >= plain - k {
          store(slots + 8 * i, load(given + 8 + 8 * (i - plain + k)))
        } else {
          lost += 1
        }
      }
      i += 1
    }
    if lost > 0 {
      fail_not_given(info, slots, 0, plain - k, lost, "positional")
    }
  }
  if named > 0 {
    given = load(f + 24)
    lost = 0
    for i in 0..<named {
      if load(slots + 8 * (plain + i)) == kinds.MISSING {
        v = kinds.MISSING
        if given != 0 {
          v = load(given + 8 + 8 * i)
        }
        if v == kinds.MISSING {
          lost += 1
        }
        store(slots + 8 * (plain + i), v)
      }
    }
    if lost > 0 {
      fail_not_given(info, slots, plain, plain + named, lost, "keyword-only")
    }
  }
  core.SELF = f
  return call_table(load32(info + 36), slots)
}

fn take_named(info, slots, p, names, others, m) {
  known = load(info + 80) + 8
  count = load32(info + 60) + load32(info + 64)
  only = load32(info + 72)
  for i in 0..<m {
    name = load(names + 8 + 8 * i)
    v = load(p + 8 * i)
    j = only
    while j < count {
      if load(known + 8 * j) == name {
        break
      }
      j += 1
    }
    if j == count {
      if others != 0 {
        dicts.set_name(others, name, v)
        continue
      }
      fail_name(info, name, names, m)
    }
    if load(slots + 8 * j) != kinds.MISSING {
      errors.fail5(kinds.TYPE_ERROR, load(info + 48), "() got multiple values for argument '", name, "'", "")
    }
    store(slots + 8 * j, v)
  }
}

# There is no parameter with this name.
fn fail_name(info, name, names, m) {
  known = load(info + 80) + 8
  only = load32(info + 72)
  sb = core.sb_new()
  shown = load(info + 48)
  if bit_and(load32(info + 68), IS_BUILTIN) != 0 and load32(info + 100) != LIKE_PYTHON {
    m = 0
    if texts.equal(shown, "sorted") {
      # That is what does it there.
      shown = "sort"
    }
  }
  texts.add(sb, shown)
  found = 0
  for i in 0..<m {
    for j in 0..<only {
      if load(known + 8 * j) == load(names + 8 + 8 * i) {
        if found == 0 {
          texts.add(sb, "() got some positional-only arguments passed as keyword arguments: '")
        } else {
          texts.add(sb, ", ")
        }
        texts.add(sb, load(names + 8 + 8 * i))
        found += 1
      }
    }
  }
  if found > 0 {
    texts.add(sb, "'")
    errors.type_error(texts.done(sb))
  }
  texts.add(sb, "() got an unexpected keyword argument '")
  texts.add(sb, name)
  texts.add(sb, "'")
  count = load32(info + 60) + load32(info + 64) - only
  other = suggest.closest(name, known + 8 * only, count)
  if other != 0 {
    texts.add(sb, ". Did you mean '")
    texts.add(sb, other)
    texts.add(sb, "'?")
  }
  errors.type_error(texts.done(sb))
}

fn fail_too_many(f, info, n, slots) {
  plain = load32(info + 60)
  named = load32(info + 64)
  with_value = 0
  if bit_and(load32(info + 68), IS_BUILTIN) != 0 {
    with_value = plain - load32(info + 56)
    if bit_and(load32(info + 68), HIDDEN) != 0 {
      plain += 1
      n += 1
    }
  } else if load(f + 16) != 0 {
    with_value = load32(load(f + 16) + 4)
  }
  sb = core.sb_new()
  texts.add(sb, load(info + 48))
  texts.add(sb, "() takes ")
  if with_value > 0 {
    texts.add(sb, "from ")
    core.sb_int(sb, plain - with_value)
    texts.add(sb, " to ")
  }
  core.sb_int(sb, plain)
  texts.add(sb, " positional argument")
  if plain != 1 or with_value > 0 {
    texts.add(sb, "s")
  }
  texts.add(sb, " but ")
  core.sb_int(sb, n)
  k = 0
  for i in 0..<named {
    if load(slots + 8 * (load32(info + 60) + i)) != kinds.MISSING {
      k += 1
    }
  }
  if k > 0 {
    texts.add(sb, " positional argument")
    if n != 1 {
      texts.add(sb, "s")
    }
    texts.add(sb, " (and ")
    core.sb_int(sb, k)
    texts.add(sb, " keyword-only argument")
    if k != 1 {
      texts.add(sb, "s")
    }
    texts.add(sb, ")")
  }
  if n == 1 and k == 0 {
    texts.add(sb, " was given")
  } else {
    texts.add(sb, " were given")
  }
  errors.type_error(texts.done(sb))
}

fn fail_not_given(info, slots, a, z, lost, kind) {
  names = load(info + 80) + 8
  sb = core.sb_new()
  texts.add(sb, load(info + 48))
  texts.add(sb, "() missing ")
  core.sb_int(sb, lost)
  texts.add(sb, " required ")
  texts.add(sb, kind)
  texts.add(sb, " argument")
  if lost > 1 {
    texts.add(sb, "s")
  }
  texts.add(sb, ": ")
  k = 0
  i = a
  while i < z {
    if load(slots + 8 * i) == kinds.MISSING {
      k += 1
      if k > 1 {
        if lost > 2 {
          texts.add(sb, ",")
        }
        texts.add(sb, " ")
        if k == lost {
          texts.add(sb, "and ")
        }
      }
      texts.add(sb, "'")
      texts.add(sb, load(names + 8 * i))
      texts.add(sb, "'")
    }
    i += 1
  }
  errors.type_error(texts.done(sb))
}

# ---------------------------------------------------------------- built-in functions

fn call_builtin(f, p, n, names) {
  info = load(f + 8)
  if names == 0 and n <= 8 {
    t = load32(info + 4 * n)
    if t != 0 {
      core.SELF = f
      if n == 0 {
        return call_table(t)
      }
      if n == 1 {
        return call_table(t, load(p))
      }
      if n == 2 {
        return call_table(t, load(p), load(p + 8))
      }
      if n == 3 {
        return call_table(t, load(p), load(p + 8), load(p + 16))
      }
    }
  }
  plain = load32(info + 60)
  named = load32(info + 64)
  flags = load32(info + 68)
  all = load32(info + 76)
  how = load32(info + 100)
  if how != LIKE_PYTHON {
    if n > plain and bit_and(flags, REST) == 0 or n < load32(info + 56) and names == 0 {
      fail_builtin(info, n)
    }
  }
  slots = core.alloc(8 * all)
  for i in 0..<all {
    store(slots + 8 * i, kinds.MISSING)
  }
  mem_copy(slots, p, 8 * core.least(n, plain))
  rest_at = slots + 8 * (plain + named)
  others = 0
  if bit_and(flags, REST) != 0 {
    more = 0
    if n > plain {
      more = n - plain
    }
    t = errors.tuple(more)
    mem_copy(t + 8, p + 8 * plain, 8 * more)
    store(rest_at, t)
    rest_at += 8
  }
  if bit_and(flags, OTHERS) != 0 {
    others = dicts.new()
    store(rest_at, others)
  }
  m = many_names(names)
  if m > 0 {
    if load32(info + 72) == plain and named == 0 and others == 0 and how != LIKE_PYTHON {
      errors.fail5(kinds.TYPE_ERROR, load(info + 48), "() takes no keyword arguments", "", "", "")
    }
    take_named(info, slots, p + 8 * n, names, others, m)
  }
  if n > plain and bit_and(flags, REST) == 0 {
    fail_too_many(f, info, n, slots)
  }
  lost = 0
  for i in 0..<load32(info + 56) {
    if load(slots + 8 * i) == kinds.MISSING {
      if how != LIKE_PYTHON {
        fail_argument(info, i)
      }
      lost += 1
    }
  }
  if lost > 0 {
    fail_not_given(info, slots, 0, load32(info + 56), lost, "positional")
  }
  core.SELF = f
  return call_table(load32(info + 36), slots)
}

fn fail_argument(info, i) {
  sb = core.sb_new()
  texts.add(sb, load(info + 40))
  texts.add(sb, "() missing required argument '")
  texts.add(sb, load(load(info + 80) + 8 + 8 * i))
  texts.add(sb, "' (pos ")
  core.sb_int(sb, i + 1)
  texts.add(sb, ")")
  errors.type_error(texts.done(sb))
}

# A built-in function was given n arguments, too few or too many. Methods do
# not count their object.
fn fail_builtin(info, n) {
  how = load32(info + 100)
  needed = load32(info + 56)
  most = load32(info + 60)
  if bit_and(load32(info + 68), METHOD) != 0 {
    n -= 1
    needed -= 1
    most -= 1
  }
  sb = core.sb_new()
  if how == NONE_AT_ALL or how == EXACTLY_ONE {
    texts.add(sb, load(info + 48))
    if how == NONE_AT_ALL {
      texts.add(sb, "() takes no arguments (")
    } else {
      texts.add(sb, "() takes exactly one argument (")
    }
    core.sb_int(sb, n)
    texts.add(sb, " given)")
    errors.type_error(texts.done(sb))
  }
  number = most
  if n < needed {
    number = needed
  }
  if how == EXPECTED or texts.equal(load(info + 40), "int") {
    texts.add(sb, load(info + 40))
    texts.add(sb, " expected ")
    if needed != most {
      if n < needed {
        texts.add(sb, "at least ")
      } else {
        texts.add(sb, "at most ")
      }
    }
    core.sb_int(sb, number)
    texts.add(sb, " argument")
    if number != 1 {
      texts.add(sb, "s")
    }
    texts.add(sb, ", got ")
    core.sb_int(sb, n)
    errors.type_error(texts.done(sb))
  }
  if how == MISSING_ONE and n < needed {
    if bit_and(load32(info + 68), METHOD) != 0 {
      n += 1
    }
    fail_argument(info, n)
  }
  texts.add(sb, load(info + 40))
  texts.add(sb, "() takes ")
  if most == 0 {
    texts.add(sb, "no positional arguments")
    errors.type_error(texts.done(sb))
  }
  if needed == most and load32(info + 64) == 0 {
    texts.add(sb, "exactly ")
  } else if n < needed {
    texts.add(sb, "at least ")
  } else {
    texts.add(sb, "at most ")
  }
  core.sb_int(sb, number)
  if load32(info + 64) > 0 or load32(info + 72) < load32(info + 60) and n < needed {
    texts.add(sb, " positional")
  }
  texts.add(sb, " argument")
  if number != 1 {
    texts.add(sb, "s")
  }
  texts.add(sb, " (")
  core.sb_int(sb, n)
  texts.add(sb, " given)")
  errors.type_error(texts.done(sb))
}

# str.upper(x): x has to be a text.
fn call_unbound(f, p, n, names) {
  g = load(f + 8)
  t = load(f + 16)
  name = load(load(g + 8) + 40)
  if n == 0 {
    if show.is_slot(name, load32(t + 56)) {
      errors.fail5(kinds.TYPE_ERROR, "descriptor '", name, "' of '", load(t + 8), "' object needs an argument")
    }
    errors.fail5(kinds.TYPE_ERROR, "unbound method ", load(load(g + 8) + 48), "() needs an argument", "", "")
  }
  if not types.is_part_of(types.of(load(p)), t) {
    sb = core.sb_new()
    texts.add(sb, "descriptor '")
    texts.add(sb, name)
    texts.add(sb, "' for '")
    texts.add(sb, load(t + 8))
    texts.add(sb, "' objects doesn't apply to a '")
    texts.add(sb, types.name_of(load(p)))
    texts.add(sb, "' object")
    errors.type_error(texts.done(sb))
  }
  q = core.alloc(8 * (n + many_names(names)))
  mem_copy(q, p, 8 * (n + many_names(names)))
  if bit_and(load32(load(g + 8) + 68), INSIDE) != 0 {
    store(q, types.inside(load(p)))
  }
  return call(g, q, n, names)
}

# ---------------------------------------------------------------- methods

# o.name(…) in the program, with 0 to 4 arguments. The site remembers for
# one kind of object which function that was.

fn key(o) {
  if types.kind(o) == kinds.INSTANCE {
    return load(o + 8)
  }
  return types.of(o)
}

# Finds the method, for n arguments, and has the site remember it. Returns
# whether that was possible.
fn look(o, site, n) {
  name = load(site + 16)
  k = types.kind(o)
  if k == kinds.TYPE or k == kinds.MODULE or k == kinds.SUPER or k == kinds.FUNCTION or k == kinds.GENERIC {
    return false
  }
  t = types.of(o)
  f = types.find(t, name)
  if types.kind(f) != kinds.FUNCTION and types.kind(f) != kinds.BUILTIN {
    return false
  }
  if load32(f) == kinds.BUILTIN {
    if bit_and(load32(load(f + 8) + 68), METHOD) == 0 {
      return false
    }
  }
  if k == kinds.INSTANCE {
    if bit_and(load32(t + 4), types.GETS) != 0 or types.has_dict(o) {
      return false
    }
    if types.slot(load(o + 8), name) >= 0 {
      return false
    }
    if load32(f) == kinds.BUILTIN and load(o + 24) != 0 {
      return false
    }
  }
  goal = load32(load(f + 8) + 4 * n + 4)
  if goal == 0 {
    return false
  }
  store(site, key(o))
  store(site + 8, f)
  store32(site + 24, goal)
  # The code itself looks at the kind of the object, which says enough
  # unless there are several types of that kind. (None and True are no
  # objects in memory.)
  if below(o, 8) or k != kinds.INSTANCE and load(types.OF_KIND + 8 * k) == 0 {
    k = -1
  }
  store32(site + 28, k)
  return true
}

# Before a method is called with n arguments: MISSING when the site knows its
# function now, or else what to call.
fn method(o, site, n) {
  if key(o) == load(site) {
    return kinds.MISSING
  }
  if look(o, site, n) {
    return kinds.MISSING
  }
  return types.get(o, load(site + 16))
}

# o.name. For an instance that has the attribute itself the site remembers
# its shape, and at +8 where the value is.
fn field(o, site) {
  name = load(site + 16)
  if types.kind(o) == kinds.INSTANCE {
    s = load(o + 8)
    t = load(s + 8)
    if bit_and(load32(t + 4), types.GETS + types.CLOSED) == 0 and load(s + 48) == 0 {
      i = types.slot(s, name)
      if i >= 0 {
        d = types.find(t, name)
        first = false
        if d != kinds.MISSING {
          first = types.comes_first(d)
        }
        if not first {
          store(site, s)
          store(site + 8, 8 * i)
          return load(load(o + 16) + 8 * i)
        }
      }
    }
  }
  return types.get(o, name)
}

# o.name = v. An attribute that comes new gives the instance another shape:
# the site has the shape before at +24.
fn set_field(o, site, v) {
  name = load(site + 16)
  if types.kind(o) != kinds.INSTANCE {
    types.set(o, name, v)
    return 0
  }
  s = load(o + 8)
  if s == load(site + 24) {
    offset = load(site + 8)
    if offset < 8 * load32(o + 4) {
      store(load(o + 16) + offset, v)
      store(o + 8, load(site))
      return 0
    }
  }
  t = load(s + 8)
  plain = bit_and(load32(t + 4), types.CLOSED) == 0 and load(s + 48) == 0
  if plain {
    if types.find(t, "__setattr__") != kinds.MISSING {
      plain = false
    }
    d = types.find(t, name)
    if d != kinds.MISSING {
      if types.comes_first(d) {
        plain = false
      }
    }
  }
  if not plain or name == "__class__" or name == "__dict__" or load(o + 24) != 0 {
    types.set(o, name, v)
    return 0
  }
  types.set_own(o, name, v)
  after = load(o + 8)
  store(site, after)
  store(site + 8, 8 * types.slot(after, name))
  if after == s {
    s = 0
  }
  store(site + 24, s)
}

fn send0(o, site) {
  if key(o) != load(site) {
    if not look(o, site, 0) {
      return call0(types.get(o, load(site + 16)))
    }
  }
  core.SELF = load(site + 8)
  return call_table(load32(site + 24), o)
}

fn send1(o, site, a) {
  if key(o) != load(site) {
    if not look(o, site, 1) {
      return call1(types.get(o, load(site + 16)), a)
    }
  }
  core.SELF = load(site + 8)
  return call_table(load32(site + 24), o, a)
}

fn send2(o, site, a, b) {
  if key(o) != load(site) {
    if not look(o, site, 2) {
      return call2(types.get(o, load(site + 16)), a, b)
    }
  }
  core.SELF = load(site + 8)
  return call_table(load32(site + 24), o, a, b)
}

fn send3(o, site, a, b, c) {
  if key(o) != load(site) {
    if not look(o, site, 3) {
      return call3(types.get(o, load(site + 16)), a, b, c)
    }
  }
  core.SELF = load(site + 8)
  return call_table(load32(site + 24), o, a, b, c)
}

# ---------------------------------------------------------------- functions as objects

# A function made by def or lambda, with room for n cells after it.
fn new(info, n, values, named) {
  f = core.alloc(40 + 8 * n)
  store32(f, kinds.FUNCTION)
  store32(f + 4, n)
  store(f + 8, info)
  store(f + 16, values)
  store(f + 24, named)
  store(f + 32, 0)
  return f
}

fn function_dict(f) {
  d = load(f + 32)
  if d == 0 {
    d = dicts.new()
    store(f + 32, d)
  }
  return d
}

fn function_own(f, name) {
  if load(f + 32) != 0 {
    v = dicts.get_name(load(f + 32), name)
    if v != kinds.MISSING {
      return v
    }
  }
  info = load(f + 8)
  if name == "__name__" {
    return load(info + 40)
  }
  if name == "__qualname__" {
    return load(info + 48)
  }
  if name == "__doc__" {
    return load(info + 88)
  }
  if name == "__module__" {
    return load(info + 112)
  }
  if name == "__defaults__" {
    if load(f + 16) == 0 {
      return kinds.NONE
    }
    return load(f + 16)
  }
  if name == "__kwdefaults__" {
    return named_values(f)
  }
  if name == "__dict__" {
    return function_dict(f)
  }
  if name == "__annotations__" {
    d = dicts.new()
    dicts.set_name(function_dict(f), name, d)
    return d
  }
  if name == "__code__" {
    c = core.alloc(16)
    store(c, kinds.CODE)
    store(c + 8, info)
    return c
  }
  if name == "__closure__" {
    n = load32(f + 4)
    if n == 0 {
      return kinds.NONE
    }
    t = errors.tuple(n)
    mem_copy(t + 8, f + 40, 8 * n)
    return t
  }
  return kinds.MISSING
}

# The usual values of parameters that are only given by name: a dict.
fn named_values(f) {
  values = load(f + 24)
  if values == 0 {
    return kinds.NONE
  }
  info = load(f + 8)
  names = load(info + 80) + 8 + 8 * load32(info + 60)
  d = dicts.new()
  some = false
  for i in 0..<load32(values + 4) {
    if load(values + 8 + 8 * i) != kinds.MISSING {
      dicts.set_name(d, load(names + 8 * i), load(values + 8 + 8 * i))
      some = true
    }
  }
  if some {
    return d
  }
  return kinds.NONE
}

fn set_named_values(f, d) {
  info = load(f + 8)
  n = load32(info + 64)
  names = load(info + 80) + 8 + 8 * load32(info + 60)
  values = errors.tuple(n)
  for i in 0..<n {
    v = kinds.MISSING
    if d != kinds.NONE {
      v = dicts.get_name(d, load(names + 8 * i))
    }
    store(values + 8 + 8 * i, v)
  }
  store(f + 24, values)
}

fn set_function_own(f, name, v) {
  if name == "__kwdefaults__" {
    set_named_values(f, v)
    return 0
  }
  if name == "__defaults__" {
    if v == kinds.NONE {
      v = 0
    }
    store(f + 16, v)
    return 0
  }
  dicts.set_name(function_dict(f), name, v)
}

# ---------------------------------------------------------------- properties

fn property_get(d, o) {
  f = load(d + 8)
  if f == kinds.NONE {
    fail_property(o, d, "getter")
  }
  return call1(f, o)
}

fn property_set(d, o, name, v) {
  f = load(d + 16)
  if f == kinds.NONE {
    fail_property_of(o, name, "setter")
  }
  call2(f, o, v)
}

fn property_delete(d, o, name) {
  f = load(d + 24)
  if f == kinds.NONE {
    fail_property_of(o, name, "deleter")
  }
  call1(f, o)
}

fn fail_property(o, d, what) {
  # Its name is that under which the class has it.
  mro = load(types.of(o) + 24)
  name = "?"
  for i in 0..<load32(mro + 4) {
    members = load(load(mro + 8 + 8 * i) + 16)
    p = dicts.first(members)
    while p != 0 {
      if load(p + 16) == d {
        name = load(p + 8)
      }
      p = dicts.next(members, p)
    }
  }
  fail_property_of(o, name, what)
}

fn fail_property_of(o, name, what) {
  sb = core.sb_new()
  if bit_and(load32(types.of(o) + 4), types.OWN) == 0 {
    texts.add(sb, "attribute '")
    texts.add(sb, name)
    texts.add(sb, "' of '")
    texts.add(sb, types.name_of(o))
    texts.add(sb, "' objects is not writable")
    types.fail_attribute(texts.done(sb), o, name)
  }
  texts.add(sb, "property '")
  texts.add(sb, name)
  texts.add(sb, "' of '")
  texts.add(sb, load(types.of(o) + 80))
  texts.add(sb, "' object has no ")
  texts.add(sb, what)
  types.fail_attribute(texts.done(sb), o, name)
}

