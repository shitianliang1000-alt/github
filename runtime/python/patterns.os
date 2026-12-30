# raw
# What the patterns of the match statement look for.

import "../core"
import "calls"
import "classes"
import "dicts"
import "errors"
import "kinds"
import "lists"
import "loops"
import "ops"
import "texts"
import "types"

# [a, b, *c, d]: the address of the parts of v, with `before` ahead of the
# star and `after` behind it (-1: there is no star), or 0 if v is no list of
# that length.
fn sequence(v, before, after) {
  x = types.inside(v)
  k = types.kind(x)
  if k == kinds.LIST or k == kinds.TUPLE {
    n = load32(x + 4)
    if after < 0 {
      if n != before {
        return 0
      }
      if n == 0 {
        # Not 0: it fits.
        return core.alloc(8)
      }
      return ops.items_at(x)
    }
    if n < before + after {
      return 0
    }
    return loops.unpack_rest(x, before, after)
  }
  if k == kinds.RANGE {
    return sequence(lists.to_list(x), before, after)
  }
  if k == kinds.INSTANCE {
    if classes.is_sequence(types.of(v)) {
      return sequence(lists.to_list(v), before, after)
    }
  }
  return 0
}

fn is_mapping(v) {
  if types.kind(types.inside(v)) == kinds.DICT {
    return true
  }
  if types.kind(v) == kinds.INSTANCE {
    return classes.is_mapping(types.of(v))
  }
  return false
}

# {key: …}: the value, or MISSING.
fn item(v, key) {
  x = types.inside(v)
  if types.kind(x) == kinds.DICT {
    return dicts.get(x, key)
  }
  return calls.call2(types.get(v, "get"), key, kinds.MISSING)
}

# {…, **rest}: a new dict without these keys.
fn rest(v, some) {
  d = dicts.new()
  ops.update_dict(d, v)
  for i in 0..<load32(some + 4) {
    key = load(some + 8 + 8 * i)
    p = dicts.find(d, key, ops.hash(key))
    if p != 0 {
      dicts.drop(d, p)
    }
  }
  return d
}

# Point(…), with n patterns without a name.
fn is_a(v, t, n) {
  if not types.is_type(t) {
    errors.type_error("called match pattern must be a class")
  }
  return classes.is_instance(v, t)
}

# What is compared with pattern number i of n without a name.
fn positional(v, t, i, n) {
  if has_one_part(t) {
    if n > 1 {
      fail_too_many(t, 1, n)
    }
    return v
  }
  names = types.get_or(t, "__match_args__")
  most = 0
  if names != kinds.MISSING {
    if types.kind(names) != kinds.TUPLE {
      errors.fail5(kinds.TYPE_ERROR, load(t + 8), ".__match_args__ must be a tuple (got ", types.name_of(names), ")", "")
    }
    most = load32(names + 4)
  }
  if n > most {
    fail_too_many(t, most, n)
  }
  return attribute(v, types.intern(load(names + 8 + 8 * i)))
}

# str(x), int(x) and so on: the pattern is for the value itself.
fn has_one_part(t) {
  k = load32(t + 60)
  if bit_and(load32(t + 4), types.OWN) != 0 {
    if types.get_or(t, "__match_args__") != kinds.MISSING {
      return false
    }
    mro = load(t + 24)
    for i in 0..<load32(mro + 4) {
      u = load(mro + 8 + 8 * i)
      if bit_and(load32(u + 4), types.OWN) == 0 {
        k = load32(u + 60)
        break
      }
    }
  }
  return k >= kinds.INT_TYPE and k <= kinds.FROZENSET_TYPE and k != kinds.COMPLEX_TYPE
}

fn fail_too_many(t, most, n) {
  sb = core.sb_new()
  texts.add(sb, load(t + 8))
  texts.add(sb, "() accepts ")
  core.sb_int(sb, most)
  texts.add(sb, " positional sub-pattern")
  if most != 1 {
    texts.add(sb, "s")
  }
  texts.add(sb, " (")
  core.sb_int(sb, n)
  texts.add(sb, " given)")
  errors.type_error(texts.done(sb))
}

# Point(x = …): the attribute, or MISSING.
fn attribute(v, name) {
  return types.get_or(v, name)
}
