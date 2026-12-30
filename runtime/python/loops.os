# raw
# What for loops go through: iterators, ranges and generators.
#
# An iterator:
#   +4    the number of its type (kinds.os)
#   +8    the place in the table of the function that gives the next value,
#         or MISSING at the end
#   +16 to +40  what that function needs
#
# A generator:
#   +4    the number of its type
#   +8    the place of its code, a function of the generator
#   +16   where it goes on: 0 at the start, -1 when it is done, -2 while it
#         runs
#   +24   what was sent to it, +32 an exception that is thrown into it, or 0
#   +40   what is known about its function (calls.os)
#   +48   what it is dealing with (errors.HANDLING) while it waits
#   +56   the iterator of yield from, or 0
#   +64   its variables

import "../core"
import "arith"
import "bytes"
import "calls"
import "dicts"
import "errors"
import "files"
import "kinds"
import "lists"
import "ops"
import "sets"
import "show"
import "texts"
import "types"

let DONE = -1
let RUNNING = -2

# What the generator that has just ended has returned.
var RESULT = 0

fn new(type, place, a, b) {
  it = core.alloc(48)
  store32(it, kinds.ITER)
  store32(it + 4, type)
  store(it + 8, place)
  store(it + 16, a)
  store(it + 24, b)
  store(it + 32, 0)
  store(it + 40, 0)
  return it
}

fn type_of(v) {
  return types.at(load32(v + 4))
}

# The next value, or MISSING at the end.
fn next(it) {
  k = load32(it)
  if k == kinds.ITER {
    return call_table(load(it + 8), it)
  }
  if k == kinds.GENERATOR {
    return resume(it, kinds.NONE, 0)
  }
  if k == kinds.FILE {
    return files.next_line(it)
  }
  return next_of_instance(it)
}

fn next_of_instance(it) {
  f = types.special(it, "__next__")
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return ops.call_own0(f, it)
  } catch e {
    if not errors.is_a(e, kinds.STOP_ITERATION) {
      throw e
    }
    errors.back_to(frame, handling)
    RESULT = load(errors.record_of(e) + 48)
  }
  return kinds.MISSING
}

# An iterator for a value.
fn iter(v) {
  k = types.kind(v)
  if k == kinds.LIST {
    return new(kinds.LIST_ITERATOR_TYPE, place_in_table(next_of_list), v, 0)
  }
  if k == kinds.TUPLE {
    return new(kinds.TUPLE_ITERATOR_TYPE, place_in_table(next_of_tuple), v, 0)
  }
  if k == kinds.RANGE {
    return iter_range(v)
  }
  if k == kinds.ITER or k == kinds.GENERATOR or k == kinds.FILE {
    return v
  }
  if bit_and(k, 31) == kinds.TEXT {
    return new(kinds.TEXT_ITERATOR_TYPE, place_in_table(next_of_text), v, 0)
  }
  if k == kinds.DICT {
    return iter_dict(v, place_in_table(next_key), kinds.KEY_ITERATOR_TYPE)
  }
  if k == kinds.KEYS {
    return iter_dict(load(v + 8), place_in_table(next_key), kinds.KEY_ITERATOR_TYPE)
  }
  if k == kinds.VALUES {
    return iter_dict(load(v + 8), place_in_table(next_value), kinds.VALUE_ITERATOR_TYPE)
  }
  if k == kinds.ITEMS {
    return iter_dict(load(v + 8), place_in_table(next_item), kinds.ITEM_ITERATOR_TYPE)
  }
  if k == kinds.SET or k == kinds.FROZENSET {
    it = new(kinds.SET_ITERATOR_TYPE, place_in_table(next_of_set), v, 0)
    store(it + 32, sets.count(v))
    return it
  }
  if k == kinds.BYTES or k == kinds.BYTEARRAY {
    return new(kinds.BYTES_ITERATOR_TYPE, place_in_table(next_of_bytes), v, 0)
  }
  if k == kinds.MEMORYVIEW {
    return iter(load(v + 8))
  }
  if k == kinds.INSTANCE or k == kinds.TYPE {
    f = types.find(types.of(v), "__iter__")
    if f != kinds.MISSING and f != kinds.NONE {
      if not types.is_usual(f) {
        r = ops.call_own0(f, v)
        if not is_iterator(r) {
          errors.fail_for("iter() returned non-iterator of type '", r, "'")
        }
        return r
      }
    }
    x = types.inside(v)
    if x != v {
      return iter(x)
    }
    if ops.own_method(types.of(v), "__getitem__") != kinds.MISSING {
      return new(kinds.ITER_TYPE, place_in_table(next_by_number), v, 0)
    }
  }
  errors.fail_for("'", v, "' object is not iterable")
}

fn is_iterator(v) {
  k = types.kind(v)
  if k == kinds.ITER or k == kinds.GENERATOR or k == kinds.FILE {
    return true
  }
  if k == kinds.INSTANCE {
    return types.special(v, "__next__") != kinds.MISSING
  }
  return false
}

fn can_go_through(v) {
  k = types.kind(v)
  if k == 0 or k == kinds.FUNCTION or k == kinds.BUILTIN or k == kinds.BOUND or k == kinds.MODULE or k == kinds.BIG or k == kinds.FLOAT or k == kinds.COMPLEX {
    return false
  }
  if k == kinds.INSTANCE or k == kinds.TYPE {
    if types.find(types.of(v), "__iter__") != kinds.MISSING {
      return true
    }
    x = types.inside(v)
    if x != v {
      return can_go_through(x)
    }
    return ops.own_method(types.of(v), "__getitem__") != kinds.MISSING
  }
  return bit_and(k, 31) == kinds.TEXT or k <= kinds.RANGE or k == kinds.ITER or k == kinds.GENERATOR or k == kinds.FILE or k >= kinds.KEYS and k <= kinds.ITEMS or k == kinds.MEMORYVIEW
}

# ---------------------------------------------------------------- the kinds of iterators

fn next_of_list(it) {
  l = load(it + 16)
  i = load(it + 24)
  if i >= load32(l + 4) {
    store(it + 24, core.MAX_SMALL)
    return kinds.MISSING
  }
  store(it + 24, i + 1)
  return load(load(l + 16) + 8 * i)
}

fn next_of_tuple(it) {
  t = load(it + 16)
  i = load(it + 24)
  if i >= load32(t + 4) {
    return kinds.MISSING
  }
  store(it + 24, i + 1)
  return load(t + 8 + 8 * i)
}

fn next_of_text(it) {
  t = load(it + 16)
  i = load(it + 24)
  if i >= texts.size(t) {
    return kinds.MISSING
  }
  store(it + 24, i + 1)
  return texts.one(texts.at(t, i))
}

fn next_of_bytes(it) {
  t = load(it + 16)
  i = load(it + 24)
  if i >= load32(t + 4) {
    return kinds.MISSING
  }
  store(it + 24, i + 1)
  return core.small(load8(load(t + 16) + i))
}

fn next_by_number(it) {
  i = load(it + 24)
  v = load(it + 16)
  f = types.special(v, "__getitem__")
  store(it + 24, i + 1)
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return ops.call_own1(f, v, core.small(i))
  } catch e {
    if not errors.is_a(e, kinds.INDEX_ERROR) and not errors.is_a(e, kinds.STOP_ITERATION) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  return kinds.MISSING
}

fn iter_dict(d, place, type) {
  if load32(d + 36) == dicts.IS_MODULE {
    # Its entries can be in two places.
    d = dicts.copy(d)
  }
  it = new(type, place, d, 0)
  store(it + 32, load32(d + 4))
  return it
}

# The next entry of the dict, or 0.
fn next_entry(it) {
  d = load(it + 16)
  if load32(d + 4) != load(it + 32) {
    store(it + 32, load32(d + 4))
    errors.fail(kinds.RUNTIME_ERROR, "dictionary changed size during iteration")
  }
  entries = load(d + 16)
  p = dicts.from(d, entries + dicts.ENTRY * load(it + 24))
  if p == 0 {
    store(it + 24, load32(d + 8))
    return 0
  }
  store(it + 24, (p - entries) / dicts.ENTRY + 1)
  return p
}

fn next_key(it) {
  p = next_entry(it)
  if p == 0 {
    return kinds.MISSING
  }
  return load(p + 8)
}

fn next_value(it) {
  p = next_entry(it)
  if p == 0 {
    return kinds.MISSING
  }
  return load(p + 16)
}

fn next_item(it) {
  p = next_entry(it)
  if p == 0 {
    return kinds.MISSING
  }
  return errors.tuple2(load(p + 8), load(p + 16))
}

fn next_of_set(it) {
  s = load(it + 16)
  if sets.count(s) != load(it + 32) {
    store(it + 32, sets.count(s))
    errors.fail(kinds.RUNTIME_ERROR, "Set changed size during iteration")
  }
  p = sets.from(s, load(s + 16) + sets.PLACE * load(it + 24))
  if p == 0 {
    store(it + 24, load(s + 24) + 1)
    return kinds.MISSING
  }
  store(it + 24, (p - load(s + 16)) / sets.PLACE + 1)
  return load(p + 8)
}

# ---------------------------------------------------------------- ranges

fn b_range(a, b, step) {
  a = ops.index(a)
  if b == kinds.MISSING {
    b = a
    a = kinds.ZERO
  } else {
    b = ops.index(b)
  }
  if step == kinds.MISSING {
    step = kinds.ONE
  } else {
    step = ops.index(step)
    if step == kinds.ZERO {
      errors.value_error("range() arg 3 must not be zero")
    }
  }
  return range(a, b, step)
}

fn range(a, b, step) {
  r = core.alloc(40)
  store(r, kinds.RANGE)
  store(r + 8, a)
  store(r + 16, b)
  store(r + 24, step)
  n = 0
  if bit_and(bit_and(bit_and(a, b), step), 1) == 1 {
    x = core.untag(a)
    y = core.untag(b)
    z = core.untag(step)
    if z > 0 and y > x {
      n = (y - x - 1) / z + 1
    } else if z < 0 and y < x {
      n = (x - y - 1) / (0 - z) + 1
    }
  } else {
    up = arith.compare(step, kinds.ZERO) > 0
    c = arith.compare(a, b)
    if up and c < 0 {
      n = arith.add(arith.floor_whole(arith.sub(arith.sub(b, a), kinds.ONE), step), kinds.ONE)
    } else if not up and c > 0 {
      n = arith.add(arith.floor_whole(arith.sub(arith.sub(a, b), kinds.ONE), arith.negate(step)), kinds.ONE)
    } else {
      n = kinds.ZERO
    }
    if bit_and(n, 1) == 0 {
      n = core.small(core.MAX_SMALL)
    }
    n = core.untag(n)
  }
  store(r + 32, n)
  return r
}

# The i-th value, from 0.
fn range_at(r, i) {
  return arith.add(load(r + 8), arith.mul(core.small(i), load(r + 24)))
}

fn iter_range(r) {
  a = load(r + 8)
  step = load(r + 24)
  if bit_and(bit_and(a, step), 1) == 1 {
    it = new(kinds.RANGE_ITERATOR_TYPE, place_in_table(next_of_range), a, step - 1)
    store(it + 32, load(r + 32))
    return it
  }
  it = new(kinds.RANGE_ITERATOR_TYPE, place_in_table(next_of_big_range), a, step)
  store(it + 32, load(r + 32))
  return it
}

fn next_of_range(it) {
  n = load(it + 32)
  if n <= 0 {
    return kinds.MISSING
  }
  store(it + 32, n - 1)
  v = load(it + 16)
  store(it + 16, v + load(it + 24))
  return v
}

fn next_of_big_range(it) {
  n = load(it + 32)
  if n <= 0 {
    return kinds.MISSING
  }
  store(it + 32, n - 1)
  v = load(it + 16)
  store(it + 16, arith.add(v, load(it + 24)))
  return v
}

# r[i]
fn range_item(r, i) {
  if types.kind(i) == kinds.SLICE {
    ops.cut(i, load(r + 32))
    a = range_at(r, ops.FROM)
    step = arith.mul(load(r + 24), core.small(ops.STEP))
    x = range(a, range_at(r, ops.FROM + ops.COUNT * ops.STEP), step)
    store(x + 32, ops.COUNT)
    return x
  }
  x = ops.index_or(i)
  if x == kinds.MISSING {
    errors.fail_for("range indices must be integers or slices, not ", i, "")
  }
  n = ops.plain(x)
  if n < 0 {
    n += load(r + 32)
  }
  if not below(n, load(r + 32)) {
    errors.fail(kinds.INDEX_ERROR, "range object index out of range")
  }
  return range_at(r, n)
}

# Whether a number is in the range.
fn range_has(r, n) {
  if core.is_float(n) {
    b = arith.point(n)
    if arith.is_nan(b) or arith.is_infinite(b) {
      return false
    }
    w = arith.to_whole(b)
    if arith.compare(w, n) != 0 {
      return false
    }
    n = w
  }
  if not arith.is_whole(n) or load(r + 32) == 0 {
    return false
  }
  return range_place(r, n) >= 0
}

# Which value of the range n is, from 0, or -1.
fn range_place(r, n) {
  q = arith.floor_whole(arith.sub(n, load(r + 8)), load(r + 24))
  if arith.REST != kinds.ZERO or bit_and(q, 1) == 0 {
    return -1
  }
  q = core.untag(q)
  if q < 0 or q >= load(r + 32) {
    return -1
  }
  return q
}

fn r_index(r, v) {
  n = arith.number(v)
  i = -1
  if n != kinds.MISSING {
    if range_has(r, n) {
      if core.is_float(n) {
        n = arith.to_whole(arith.point(n))
      }
      i = range_place(r, n)
    }
  }
  if i < 0 {
    sb = core.sb_new()
    show.add_repr(sb, v)
    texts.add(sb, " is not in range")
    errors.value_error(texts.done(sb))
  }
  return core.small(i)
}

fn r_count(r, v) {
  n = arith.number(v)
  if n != kinds.MISSING {
    if range_has(r, n) {
      return kinds.ONE
    }
  }
  return kinds.ZERO
}

# ---------------------------------------------------------------- functions that make iterators

fn b_iter(v, last) {
  if last == kinds.MISSING {
    return iter(v)
  }
  if not calls.can_be_called(v) {
    errors.type_error("iter(v, w): v must be callable")
  }
  return new(kinds.CALL_ITERATOR_TYPE, place_in_table(next_of_calls), v, last)
}

fn next_of_calls(it) {
  if load(it + 32) == 1 {
    return kinds.MISSING
  }
  v = calls.call0(load(it + 16))
  if ops.equal(load(it + 24), v) {
    store(it + 32, 1)
    return kinds.MISSING
  }
  return v
}

fn b_next(it, otherwise) {
  if not is_iterator(it) {
    errors.fail_for("'", it, "' object is not an iterator")
  }
  RESULT = kinds.NONE
  if otherwise == kinds.MISSING and load32(it) == kinds.INSTANCE {
    # Its own StopIteration goes on.
    return ops.call_own0(types.special(it, "__next__"), it)
  }
  v = next(it)
  if v == kinds.MISSING {
    if otherwise == kinds.MISSING {
      errors.stop_iteration(RESULT)
    }
    return otherwise
  }
  return v
}

# it.__next__()
fn i_next(it) {
  return b_next(it, kinds.MISSING)
}

fn i_iter(it) {
  return it
}

fn b_enumerate(v, start) {
  if start == kinds.MISSING {
    start = kinds.ZERO
  }
  return new(kinds.ENUMERATE_TYPE, place_in_table(next_with_number), iter(v), ops.index(start))
}

fn next_with_number(it) {
  v = next(load(it + 16))
  if v == kinds.MISSING {
    return v
  }
  i = load(it + 24)
  store(it + 24, arith.add(i, kinds.ONE))
  return errors.tuple2(i, v)
}

fn b_zip(items, strict) {
  n = load32(items + 4)
  all = errors.tuple(n)
  for i in 0..<n {
    v = load(items + 8 + 8 * i)
    if not can_go_through(v) {
      sb = core.sb_new()
      texts.add(sb, "'")
      texts.add(sb, types.name_of(v))
      texts.add(sb, "' object is not iterable")
      errors.type_error(texts.done(sb))
    }
    store(all + 8 + 8 * i, iter(v))
  }
  if strict == kinds.MISSING {
    strict = kinds.FALSE
  }
  return new(kinds.ZIP_TYPE, place_in_table(next_of_all), all, ops.truth(strict))
}

fn next_of_all(it) {
  all = load(it + 16)
  n = load32(all + 4)
  if n == 0 {
    return kinds.MISSING
  }
  t = errors.tuple(n)
  for i in 0..<n {
    v = next(load(all + 8 + 8 * i))
    if v == kinds.MISSING {
      if load(it + 24) == 1 {
        want_same_length(all, n, i)
      }
      return v
    }
    store(t + 8 + 8 * i, v)
  }
  return t
}

# zip(strict=True): the i-th has ended, so all others have to end too.
fn want_same_length(all, n, i) {
  sb = core.sb_new()
  if i > 0 {
    texts.add(sb, "zip() argument ")
    core.sb_int(sb, i + 1)
    texts.add(sb, " is shorter than argument")
    if i > 1 {
      texts.add(sb, "s 1-")
      core.sb_int(sb, i)
    } else {
      texts.add(sb, " 1")
    }
    errors.value_error(texts.done(sb))
  }
  j = 1
  while j < n {
    if next(load(all + 8 + 8 * j)) != kinds.MISSING {
      texts.add(sb, "zip() argument ")
      core.sb_int(sb, j + 1)
      texts.add(sb, " is longer than argument")
      if j > 1 {
        texts.add(sb, "s 1-")
        core.sb_int(sb, j)
      } else {
        texts.add(sb, " 1")
      }
      errors.value_error(texts.done(sb))
    }
    j += 1
  }
}

fn b_map(f, items) {
  n = load32(items + 4)
  if n == 0 {
    errors.type_error("map() must have at least two arguments.")
  }
  if n == 1 {
    return new(kinds.MAP_TYPE, place_in_table(next_mapped), iter(load(items + 8)), f)
  }
  all = errors.tuple(n)
  for i in 0..<n {
    store(all + 8 + 8 * i, iter(load(items + 8 + 8 * i)))
  }
  return new(kinds.MAP_TYPE, place_in_table(next_mapped_all), all, f)
}

fn next_mapped(it) {
  v = next(load(it + 16))
  if v == kinds.MISSING {
    return v
  }
  return calls.call1(load(it + 24), v)
}

fn next_mapped_all(it) {
  t = next_of_all_plain(load(it + 16))
  if t == kinds.MISSING {
    return t
  }
  return calls.call(load(it + 24), t + 8, load32(t + 4), 0)
}

fn next_of_all_plain(all) {
  n = load32(all + 4)
  t = errors.tuple(n)
  for i in 0..<n {
    v = next(load(all + 8 + 8 * i))
    if v == kinds.MISSING {
      return v
    }
    store(t + 8 + 8 * i, v)
  }
  return t
}

fn b_filter(f, v) {
  return new(kinds.FILTER_TYPE, place_in_table(next_filtered), iter(v), f)
}

fn next_filtered(it) {
  f = load(it + 24)
  while true {
    v = next(load(it + 16))
    if v == kinds.MISSING {
      return v
    }
    if f == kinds.NONE {
      if ops.truth(v) {
        return v
      }
    } else if ops.truth(calls.call1(f, v)) {
      return v
    }
  }
}

fn b_reversed(v) {
  k = types.kind(v)
  if k == kinds.INSTANCE or k == kinds.TYPE {
    f = ops.own_method(types.of(v), "__reversed__")
    if f != kinds.MISSING {
      return ops.call_own0(f, v)
    }
  }
  if k == kinds.INSTANCE {
    x = types.inside(v)
    if x != v {
      return b_reversed(x)
    }
    if ops.own_method(types.of(v), "__getitem__") != kinds.MISSING {
      return new(kinds.REVERSED_TYPE, place_in_table(next_back_by_number), v, ops.length(v))
    }
  }
  if k == kinds.LIST {
    return new(kinds.LIST_REVERSED_TYPE, place_in_table(next_back_of_list), v, load32(v + 4))
  }
  if k == kinds.RANGE {
    n = load(v + 32)
    r = range(range_at(v, n - 1), range_at(v, -1), arith.negate(load(v + 24)))
    store(r + 32, n)
    return iter_range(r)
  }
  if k == kinds.TUPLE or bit_and(k, 31) == kinds.TEXT or k == kinds.BYTES or k == kinds.BYTEARRAY {
    return new(kinds.REVERSED_TYPE, place_in_table(next_back_by_number), v, ops.length(v))
  }
  if k == kinds.DICT or k == kinds.KEYS or k == kinds.VALUES or k == kinds.ITEMS {
    return iter_back(lists.to_list(v))
  }
  errors.fail_for("'", v, "' object is not reversible")
}

fn iter_back(l) {
  return new(kinds.LIST_REVERSED_TYPE, place_in_table(next_back_of_list), l, load32(l + 4))
}

fn next_back_of_list(it) {
  i = load(it + 24) - 1
  l = load(it + 16)
  if i < 0 or i >= load32(l + 4) {
    store(it + 24, 0)
    return kinds.MISSING
  }
  store(it + 24, i)
  return load(load(l + 16) + 8 * i)
}

fn next_back_by_number(it) {
  i = load(it + 24) - 1
  if i < 0 {
    return kinds.MISSING
  }
  store(it + 24, i)
  return ops.item(load(it + 16), core.small(i))
}

# ---------------------------------------------------------------- a, b = v

# The address of the n values of v.
fn unpack(v, n) {
  k = types.kind(v)
  if k == kinds.TUPLE or k == kinds.LIST {
    if load32(v + 4) == n {
      return ops.items_at(v)
    }
    if load32(v + 4) > n {
      fail_too_many(n)
    }
    fail_too_few(n, load32(v + 4), "")
  }
  if not can_go_through(v) {
    errors.fail_for("cannot unpack non-iterable ", v, " object")
  }
  p = core.alloc(8 * n)
  it = iter(v)
  for i in 0..<n {
    x = next(it)
    if x == kinds.MISSING {
      fail_too_few(n, i, "")
    }
    store(p + 8 * i, x)
  }
  if next(it) != kinds.MISSING {
    fail_too_many(n)
  }
  return p
}

fn fail_too_many(n) {
  sb = core.sb_new()
  texts.add(sb, "too many values to unpack (expected ")
  core.sb_int(sb, n)
  texts.add(sb, ")")
  errors.value_error(texts.done(sb))
}

fn fail_too_few(n, got, least) {
  sb = core.sb_new()
  texts.add(sb, "not enough values to unpack (expected ")
  texts.add(sb, least)
  core.sb_int(sb, n)
  texts.add(sb, ", got ")
  core.sb_int(sb, got)
  texts.add(sb, ")")
  errors.value_error(texts.done(sb))
}

# The same for a, *b, c = v, with n values before the star and m after it.
fn unpack_rest(v, n, m) {
  if not can_go_through(v) {
    errors.fail_for("cannot unpack non-iterable ", v, " object")
  }
  l = lists.taken(v)
  k = load32(l + 4)
  if k < n + m {
    fail_too_few(n + m, k, "at least ")
  }
  from = load(l + 16)
  p = core.alloc(8 * (n + m + 1))
  mem_copy(p, from, 8 * n)
  store(p + 8 * n, lists.of(from + 8 * n, k - n - m))
  mem_copy(p + 8 * n + 8, from + 8 * (k - m), 8 * m)
  return p
}

# ---------------------------------------------------------------- generators

# What the steps of an asynchronous generator return for a yield, with the
# value in RESULT: everything else is meant for those who run it, because an
# await gives it.
let GIVEN = 8

# The place of the steps of what __anext__ and asend give (see waiting.os).
var STEPS = 0

fn steps_are(place) {
  STEPS = place
}

# A generator with room for n variables. Its code starts when somebody wants
# the first value.
fn generator(type, place, info, n) {
  g = core.alloc(64 + 8 * n)
  store32(g, kinds.GENERATOR)
  if type != kinds.GENERATOR_TYPE {
    store32(g, kinds.WAITING)
  }
  store32(g + 4, type)
  store(g + 8, place)
  store(g + 16, 0)
  store(g + 24, kinds.NONE)
  store(g + 32, 0)
  store(g + 40, info)
  store(g + 48, 0)
  store(g + 56, 0)
  for i in 0..<n {
    store(g + 64 + 8 * i, kinds.MISSING)
  }
  return g
}

# The coroutines that have not started yet, the last one that was made first
# (see coroutine in waiting.os). Until it starts, a coroutine has the one
# made before it at +56, the one made after it at +48, and where it was made
# at +32.
var NOT_STARTED = 0
# The place of what tells about those that are left at the end, or 0.
var TELL = 0

fn starts(g) {
  older = load(g + 56)
  newer = load(g + 48)
  if newer == 0 {
    NOT_STARTED = older
  } else {
    store(newer + 56, older)
  }
  if older != 0 {
    store(older + 48, newer)
  }
  store(g + 32, 0)
  store(g + 48, 0)
  store(g + 56, 0)
}

# Lets a generator go on with a value that is sent to it, or an exception (0
# for none): what it yields, or MISSING when it has ended.
fn resume(g, v, error) {
  state = load(g + 16)
  if state == RUNNING {
    errors.fail3(kinds.VALUE_ERROR, kind_name(g), " already executing", "")
  }
  if state == DONE {
    RESULT = kinds.NONE
    if load32(g + 4) == kinds.COROUTINE_TYPE {
      what = "coroutine"
      if load(g + 8) == STEPS {
        what = "__anext__()/asend()"
        if load(g + 80) != 0 {
          what = "aclose()/athrow()"
        }
      }
      errors.fail3(kinds.RUNTIME_ERROR, "cannot reuse already awaited ", what, "")
    }
    if error != 0 {
      throw error
    }
    return kinds.MISSING
  }
  if state == 0 {
    if load(g + 32) != 0 {
      starts(g)
    }
    if error != 0 {
      store(g + 16, DONE)
      throw error
    }
    if v != kinds.NONE {
      errors.fail3(kinds.TYPE_ERROR, "can't send non-None value to a just-started ", kind_name(g), "")
    }
  }
  store(g + 24, v)
  store(g + 32, error)
  frame = errors.FRAME
  handling = errors.HANDLING
  old = errors.HANDLING
  try {
    return call_table(load(g + 8), g)
  } catch e {
    store(g + 16, DONE)
    what = 0
    if errors.is_a(e, kinds.STOP_ITERATION) {
      what = " raised StopIteration"
    } else if load32(g + 4) == kinds.ASYNC_GENERATOR_TYPE {
      if errors.is_a(e, kinds.STOP_ASYNC_ITERATION) {
        what = " raised StopAsyncIteration"
      }
    }
    if what != 0 {
      errors.caught(e, frame + 8)
      errors.back_to(frame, handling)
      errors.handle(old)
      n = errors.make(kinds.RUNTIME_ERROR, errors.tuple1(texts.join2(kind_name(g), what)))
      r = errors.record_of(n)
      store32(r + 4, 1)
      store(r + 24, e)
      store(r + 32, e)
      throw n
    }
    throw e
  }
  return kinds.MISSING
}

fn kind_name(g) {
  if load32(g + 4) == kinds.COROUTINE_TYPE {
    return "coroutine"
  }
  if load32(g + 4) == kinds.ASYNC_GENERATOR_TYPE {
    return "async generator"
  }
  return "generator"
}

fn g_next(g) {
  return g_send(g, kinds.NONE)
}

fn g_send(g, v) {
  r = resume(g, v, 0)
  if r == kinds.MISSING {
    errors.stop_iteration(RESULT)
  }
  return r
}

# The exception for throw(type, v).
fn to_throw(type, v) {
  if v != kinds.MISSING and v != kinds.NONE and types.is_type(type) {
    if errors.is_error(v) {
      type = v
    } else {
      type = calls.call1(type, v)
    }
  }
  return errors.as_error(type, "exceptions must be classes or instances deriving from BaseException, not that")
}

fn g_throw(g, type, v, trace) {
  r = resume(g, kinds.NONE, to_throw(type, v))
  if r == kinds.MISSING {
    errors.stop_iteration(RESULT)
  }
  return r
}

fn g_close(g) {
  state = load(g + 16)
  if state == DONE {
    return kinds.NONE
  }
  if state == 0 {
    if load(g + 32) != 0 {
      starts(g)
    }
    store(g + 16, DONE)
    return kinds.NONE
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  e = errors.make(kinds.GENERATOR_EXIT, errors.tuple(0))
  r = kinds.MISSING
  try {
    r = resume(g, kinds.NONE, e)
  } catch x {
    if not errors.is_a(x, kinds.GENERATOR_EXIT) and not errors.is_a(x, kinds.STOP_ITERATION) {
      throw x
    }
    errors.back_to(frame, handling)
    return kinds.NONE
  }
  if r != kinds.MISSING {
    errors.fail3(kinds.RUNTIME_ERROR, kind_name(g), " ignored GeneratorExit", "")
  }
  if RESULT != kinds.NONE {
    return RESULT
  }
  return kinds.NONE
}

# yield from: gives what was sent, or thrown, to the iterator inside, and
# returns what that yields, or MISSING at its end.
fn pass_on(g, it) {
  error = load(g + 32)
  v = load(g + 24)
  store(g + 24, kinds.NONE)
  if error != 0 {
    store(g + 32, 0)
    if bit_and(load32(it), 31) == kinds.GENERATOR {
      if errors.is_a(error, kinds.GENERATOR_EXIT) {
        g_close(it)
        throw error
      }
      return resume(it, kinds.NONE, error)
    }
    if load32(it) == kinds.INSTANCE {
      f = types.get_or(it, "throw")
      if f != kinds.MISSING {
        return calls.call1(f, error)
      }
    }
    throw error
  }
  if bit_and(load32(it), 31) == kinds.GENERATOR {
    return resume(it, v, 0)
  }
  if v == kinds.NONE {
    RESULT = kinds.NONE
    return next(it)
  }
  f = types.get(it, "send")
  return calls.call1(f, v)
}

# The iterator that `yield from v` goes through.
fn iter_inside(v) {
  if bit_and(v, 7) == 0 and below(8, v) {
    if load32(v) == kinds.WAITING and load32(v + 4) == kinds.COROUTINE_TYPE {
      errors.fail(kinds.TYPE_ERROR, "cannot 'yield from' a coroutine object in a non-coroutine generator")
    }
  }
  return unwrapped(iter(v))
}

# What __await__ of a coroutine gives is an iterator. What is sent and thrown
# goes to the coroutine itself.
fn m_await(c) {
  return new(kinds.ITER_TYPE, place_in_table(next_of_waiting), c, 0)
}

fn next_of_waiting(it) {
  return resume(load(it + 16), kinds.NONE, 0)
}

fn unwrapped(it) {
  if load32(it) == kinds.ITER {
    if load(it + 8) == place_in_table(next_of_waiting) {
      return load(it + 16)
    }
  }
  return it
}

# What comes after a yield: an exception that was thrown into the generator,
# or the value that was sent.
fn sent(g) {
  error = load(g + 32)
  if error != 0 {
    store(g + 32, 0)
    errors.raise(error)
  }
  v = load(g + 24)
  store(g + 24, kinds.NONE)
  return v
}

# The function of a generator has come to its end.
fn finish(g, v) {
  store(g + 16, DONE)
  RESULT = v
  return kinds.MISSING
}

# await v: what is gone through until it has a result.
fn of_await(v) {
  if bit_and(v, 7) == 0 and below(8, v) {
    if load32(v) == kinds.WAITING and load32(v + 4) == kinds.COROUTINE_TYPE {
      return v
    }
  }
  f = types.special(v, "__await__")
  if f == kinds.MISSING {
    errors.fail_for("object ", v, " can't be used in 'await' expression")
  }
  it = ops.call_own0(f, v)
  if not is_iterator(it) {
    if types.of(it) == types.at(kinds.COROUTINE_TYPE) {
      errors.fail(kinds.TYPE_ERROR, "__await__() returned a coroutine")
    }
    errors.fail_for("__await__() returned non-iterator of type '", it, "'")
  }
  return unwrapped(iter(it))
}

# Whether `await v` works.
fn can_wait_for(v) {
  if bit_and(v, 7) == 0 and below(8, v) {
    if load32(v) == kinds.WAITING {
      return load32(v + 4) == kinds.COROUTINE_TYPE
    }
  }
  return types.special(v, "__await__") != kinds.MISSING
}
