# raw
# Types with others in brackets, list[int], and `int | None`.
#
# GENERIC (kinds.os): +8 the type, +16 what is in the brackets (a tuple).
# UNION: +8 its types (a tuple).

import "../core"
import "calls"
import "errors"
import "kinds"
import "ops"
import "show"
import "texts"
import "types"

fn new(t, args) {
  g = core.alloc(24)
  store(g, kinds.GENERIC)
  store(g + 8, t)
  store(g + 16, args)
  return g
}

# types.GenericAlias(list, int)
fn b_generic(t, args) {
  if types.kind(args) != kinds.TUPLE {
    args = errors.tuple1(args)
  }
  return new(t, args)
}

fn attribute(o, name) {
  if name == "__origin__" {
    return load(o + 8)
  }
  if name == "__args__" {
    return load(o + 16)
  }
  if name == "__parameters__" {
    return parameters(load(o + 16))
  }
  if name == "__class__" {
    return types.at(kinds.GENERIC_TYPE)
  }
  return types.get_or(load(o + 8), name)
}

fn union_args(u) {
  return load(u + 8)
}

fn union_parameters(u) {
  return parameters(load(u + 8))
}

# ---------------------------------------------------------------- types that are not known yet

# The T of `T = TypeVar("T")` that are in these types, each once: a tuple.
fn parameters(args) {
  l = core.list_new(4)
  collect(l, args)
  n = core.llen(l)
  t = errors.tuple(n)
  mem_copy(t + 8, load(l + 16), 8 * n)
  return t
}

fn collect(l, args) {
  for i in 0..<load32(args + 4) {
    v = load(args + 8 + 8 * i)
    k = types.kind(v)
    if k == kinds.GENERIC {
      collect(l, load(v + 16))
    } else if k == kinds.UNION {
      collect(l, load(v + 8))
    } else if k == kinds.INSTANCE {
      if types.special(v, "__typing_subst__") != kinds.MISSING {
        add_once(l, v)
      } else {
        t = types.get_or(v, "__parameters__")
        if types.kind(t) == kinds.TUPLE {
          for j in 0..<load32(t + 4) {
            add_once(l, load(t + 8 + 8 * j))
          }
        }
      }
    }
  }
}

fn add_once(l, v) {
  for i in 0..<core.llen(l) {
    if core.lget(l, i) == v {
      return 0
    }
  }
  core.lpush(l, v)
}

# list[T][int]
fn item(o, i) {
  open = types.get_or(o, "__parameters__")
  n = load32(open + 4)
  if n == 0 {
    errors.type_error(texts.join2(show.repr(o), " is not a generic class"))
  }
  if types.kind(i) != kinds.TUPLE {
    i = errors.tuple1(i)
  }
  m = load32(i + 4)
  if m != n {
    sb = core.sb_new()
    if m > n {
      texts.add(sb, "Too many arguments for ")
    } else {
      texts.add(sb, "Too few arguments for ")
    }
    texts.add(sb, show.repr(o))
    texts.add(sb, "; actual ")
    core.sb_int(sb, m)
    texts.add(sb, ", expected ")
    core.sb_int(sb, n)
    errors.type_error(texts.done(sb))
  }
  return filled(o, open, i)
}

fn filled(v, open, given) {
  k = types.kind(v)
  if k == kinds.GENERIC {
    return new(load(v + 8), all_filled(load(v + 16), open, given))
  }
  if k == kinds.UNION {
    t = all_filled(load(v + 8), open, given)
    r = load(t + 8)
    for i in 1..<load32(t + 4) {
      r = either(r, load(t + 8 + 8 * i))
    }
    return r
  }
  if k != kinds.INSTANCE {
    return v
  }
  if types.special(v, "__typing_subst__") != kinds.MISSING {
    for i in 0..<load32(open + 4) {
      if load(open + 8 + 8 * i) == v {
        return calls.call2(types.special(v, "__typing_subst__"), v, load(given + 8 + 8 * i))
      }
    }
    return v
  }
  own = types.get_or(v, "__parameters__")
  if types.kind(own) != kinds.TUPLE {
    return v
  }
  if load32(own + 4) == 0 {
    return v
  }
  return ops.item(v, all_filled(own, open, given))
}

# a | b
fn either(a, b) {
  if types.kind(a) == kinds.INSTANCE {
    return calls.call2(types.special(a, "__or__"), a, b)
  }
  if types.kind(b) == kinds.INSTANCE {
    return calls.call2(types.special(b, "__ror__"), b, a)
  }
  return ops.union(a, b)
}

fn all_filled(args, open, given) {
  n = load32(args + 4)
  t = errors.tuple(n)
  for i in 0..<n {
    store(t + 8 + 8 * i, filled(load(args + 8 + 8 * i), open, given))
  }
  return t
}
