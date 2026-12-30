# raw
# Lists and tuples of programs written in Python. A list is Osumium's: +4 how
# many items, +8 room for how many, +16 where they are. A tuple has its items
# at +8.

import "../core"
import "arith"
import "calls"
import "dicts"
import "errors"
import "kinds"
import "loops"
import "ops"
import "sets"
import "show"
import "texts"
import "types"

fn new(room) {
  return core.list_new(room)
}

# A list of the n values at p.
fn of(p, n) {
  l = core.list_new(n)
  mem_copy(load(l + 16), p, 8 * n)
  store32(l + 4, n)
  return l
}

fn tuple_of(p, n) {
  t = errors.tuple(n)
  mem_copy(t + 8, p, 8 * n)
  return t
}

fn join2(a, b) {
  n = load32(a + 4)
  m = load32(b + 4)
  l = core.list_new(n + m)
  mem_copy(load(l + 16), load(a + 16), 8 * n)
  mem_copy(load(l + 16) + 8 * n, load(b + 16), 8 * m)
  store32(l + 4, n + m)
  return l
}

fn join_tuples(a, b) {
  n = load32(a + 4)
  m = load32(b + 4)
  if n == 0 {
    return b
  }
  if m == 0 {
    return a
  }
  t = errors.tuple(n + m)
  mem_copy(t + 8, a + 8, 8 * n)
  mem_copy(t + 8 + 8 * n, b + 8, 8 * m)
  return t
}

fn want_room(n, k) {
  if n > 0 and k > 1000000000 / n {
    errors.fail(kinds.MEMORY_ERROR, "")
  }
}

fn repeat_list(l, k) {
  n = load32(l + 4)
  if k < 0 {
    k = 0
  }
  want_room(n, k)
  r = core.list_new(n * k)
  core.mem_repeat(load(r + 16), load(l + 16), 8 * n, k)
  store32(r + 4, n * k)
  return r
}

fn repeat_tuple(t, k) {
  n = load32(t + 4)
  if k < 0 {
    k = 0
  }
  if k == 1 {
    return t
  }
  want_room(n, k)
  r = errors.tuple(n * k)
  core.mem_repeat(r + 8, t + 8, 8 * n, k)
  return r
}

# l *= k
fn multiply(l, k) {
  r = repeat_list(l, k)
  take(l, r)
}

# The list l gets the items of the list r.
fn take(l, r) {
  store32(l + 4, load32(r + 4))
  store32(l + 8, load32(r + 8))
  store(l + 16, load(r + 16))
}

# ---------------------------------------------------------------- from other values

fn to_list(v) {
  k = types.kind(v)
  if k == kinds.LIST {
    return of(load(v + 16), load32(v + 4))
  }
  if k == kinds.TUPLE {
    return of(v + 8, load32(v + 4))
  }
  l = core.list_new(8)
  if k == kinds.DICT {
    p = dicts.first(v)
    while p != 0 {
      core.lpush(l, load(p + 8))
      p = dicts.next(v, p)
    }
    return l
  }
  add_all(l, v)
  return l
}

fn add_all(l, v) {
  it = loops.iter(v)
  if types.kind(v) == kinds.INSTANCE {
    ask_length(v)
  }
  add_rest(l, it)
}

fn add_rest(l, it) {
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return 0
    }
    core.lpush(l, x)
  }
}

# The same as to_list where Python does not ask for the length.
fn taken(v) {
  if types.kind(v) != kinds.INSTANCE {
    return to_list(v)
  }
  l = core.list_new(8)
  add_rest(l, loops.iter(v))
  return l
}

# Python asks an object of the program for its length before it takes what is
# in it, which is seen when its __len__ writes something or fails.
fn ask_length(v) {
  if types.special(v, "__len__") == kinds.MISSING {
    return 0
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    ops.length(v)
  } catch e {
    if not errors.is_a(e, kinds.TYPE_ERROR) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  return 0
}

# [*v]
fn add_star(l, v) {
  if not loops.can_go_through(v) {
    errors.fail_for("Value after * must be an iterable, not ", v, "")
  }
  add_all(l, v)
}

# A new list with room for n items, which the code fills.
fn ready(n) {
  l = core.list_new(n)
  store32(l + 4, n)
  return l
}

fn to_tuple(v) {
  k = types.kind(v)
  if k == kinds.TUPLE {
    return v
  }
  if k != kinds.LIST {
    v = to_list(v)
  }
  return tuple_of(load(v + 16), load32(v + 4))
}

# The same for a list that nobody else has.
fn as_tuple(l) {
  return tuple_of(load(l + 16), load32(l + 4))
}

# ---------------------------------------------------------------- slices

fn part(o, s) {
  ops.cut(s, load32(o + 4))
  from = ops.FROM
  step = ops.STEP
  n = ops.COUNT
  if load32(o) == kinds.LIST {
    if step == 1 {
      return of(load(o + 16) + 8 * from, n)
    }
    r = core.list_new(n)
    store32(r + 4, n)
    pick(load(r + 16), load(o + 16) + 8 * from, 8 * step, n)
    return r
  }
  if step == 1 {
    if n == load32(o + 4) {
      return o
    }
    return tuple_of(o + 8 + 8 * from, n)
  }
  r = errors.tuple(n)
  pick(r + 8, o + 8 + 8 * from, 8 * step, n)
  return r
}

fn pick(into, from, step, n) {
  for i in 0..<n {
    store(into + 8 * i, load(from))
    from += step
  }
}

fn want_index(l, i, what) {
  x = ops.index_or(i)
  if x == kinds.MISSING {
    errors.fail_for("list indices must be integers or slices, not ", i, "")
  }
  n = ops.plain(x)
  count = load32(l + 4)
  if n < 0 {
    n += count
  }
  if not below(n, count) {
    errors.fail(kinds.INDEX_ERROR, what)
  }
  return n
}

# l[i] = v
fn set_item(l, i, v) {
  if types.kind(i) == kinds.SLICE {
    set_part(l, i, v)
    return 0
  }
  n = want_index(l, i, "list assignment index out of range")
  store(load(l + 16) + 8 * n, v)
}

fn set_part(l, s, v) {
  if not loops.can_go_through(v) {
    if load(s + 24) == kinds.NONE {
      errors.type_error("can only assign an iterable")
    }
    errors.type_error("must assign iterable to extended slice")
  }
  x = taken(v)
  n = load32(x + 4)
  ops.cut(s, load32(l + 4))
  from = ops.FROM
  step = ops.STEP
  k = ops.COUNT
  if step != 1 {
    if n != k {
      sb = core.sb_new()
      texts.add(sb, "attempt to assign sequence of size ")
      core.sb_int(sb, n)
      texts.add(sb, " to extended slice of size ")
      core.sb_int(sb, k)
      errors.value_error(texts.done(sb))
    }
    p = load(l + 16) + 8 * from
    for i in 0..<n {
      store(p, load(load(x + 16) + 8 * i))
      p += 8 * step
    }
    return 0
  }
  replace(l, from, k, load(x + 16), n)
}

# Puts the n values at p in the place of the k from the i-th on.
fn replace(l, i, k, p, n) {
  count = load32(l + 4)
  if i > count {
    i = count
  }
  if n > k {
    want(l, count + n - k)
  }
  q = load(l + 16) + 8 * i
  if n != k {
    mem_copy(q + 8 * n, q + 8 * k, 8 * (count - i - k))
  }
  mem_copy(q, p, 8 * n)
  store32(l + 4, count + n - k)
}

# Room for n items.
fn want(l, n) {
  room = load32(l + 8)
  if n > room {
    if n < 2 * room {
      n = 2 * room
    }
    p = core.alloc(8 * n)
    mem_copy(p, load(l + 16), 8 * load32(l + 4))
    store(l + 16, p)
    store32(l + 8, n)
  }
}

fn delete_item(l, i) {
  if types.kind(i) == kinds.SLICE {
    ops.cut(i, load32(l + 4))
    from = ops.FROM
    step = ops.STEP
    n = ops.COUNT
    if step < 0 {
      from = from + (n - 1) * step
      step = 0 - step
    }
    if step == 1 {
      replace(l, from, n, 0, 0)
      return 0
    }
    if n == 0 {
      return 0
    }
    p = load(l + 16)
    into = from
    count = load32(l + 4)
    k = 0
    for j in from..<count {
      if k < n and j == from + k * step {
        k += 1
      } else {
        store(p + 8 * into, load(p + 8 * j))
        into += 1
      }
    }
    store32(l + 4, into)
    return 0
  }
  n = want_index(l, i, "list assignment index out of range")
  replace(l, n, 1, 0, 0)
}

# ---------------------------------------------------------------- the methods

fn l_append(l, v) {
  core.lpush(l, v)
  return kinds.NONE
}

fn l_extend(l, v) {
  k = types.kind(v)
  if k == kinds.LIST or k == kinds.TUPLE {
    n = load32(v + 4)
    count = load32(l + 4)
    want(l, count + n)
    mem_copy(load(l + 16) + 8 * count, ops.items_at(v), 8 * n)
    store32(l + 4, count + n)
    return kinds.NONE
  }
  add_all(l, v)
  return kinds.NONE
}

fn l_insert(l, i, v) {
  n = ops.plain(i)
  count = load32(l + 4)
  if n < 0 {
    n += count
    if n < 0 {
      n = 0
    }
  }
  if n > count {
    n = count
  }
  place = core.alloc(8)
  store(place, v)
  replace(l, n, 0, place, 1)
  return kinds.NONE
}

fn l_remove(l, v) {
  i = 0
  while i < load32(l + 4) {
    if ops.equal(load(load(l + 16) + 8 * i), v) {
      replace(l, i, 1, 0, 0)
      return kinds.NONE
    }
    i += 1
  }
  errors.value_error("list.remove(x): x not in list")
}

fn l_pop(l, i) {
  count = load32(l + 4)
  if i == kinds.MISSING {
    if count == 0 {
      errors.fail(kinds.INDEX_ERROR, "pop from empty list")
    }
    store32(l + 4, count - 1)
    return load(load(l + 16) + 8 * (count - 1))
  }
  n = ops.plain(i)
  if count == 0 {
    errors.fail(kinds.INDEX_ERROR, "pop from empty list")
  }
  if n < 0 {
    n += count
  }
  if not below(n, count) {
    errors.fail(kinds.INDEX_ERROR, "pop index out of range")
  }
  v = load(load(l + 16) + 8 * n)
  replace(l, n, 1, 0, 0)
  return v
}

fn l_clear(l) {
  store32(l + 4, 0)
  return kinds.NONE
}

fn l_copy(l) {
  return of(load(l + 16), load32(l + 4))
}

fn l_reverse(l) {
  p = load(l + 16)
  q = p + 8 * load32(l + 4) - 8
  while p < q {
    x = load(p)
    store(p, load(q))
    store(q, x)
    p += 8
    q -= 8
  }
  return kinds.NONE
}

fn l_index(l, v, from, end) {
  return find(l, v, from, end)
}

fn t_index(t, v, from, end) {
  return find(t, v, from, end)
}

fn find(l, v, from, end) {
  i = 0
  stop = core.MAX_SMALL
  if from != kinds.MISSING {
    i = ops.plain(from)
    if i < 0 {
      i += load32(l + 4)
      if i < 0 {
        i = 0
      }
    }
  }
  if end != kinds.MISSING {
    stop = ops.plain(end)
    if stop < 0 {
      stop += load32(l + 4)
    }
  }
  while i < stop and i < load32(l + 4) {
    if ops.equal(load(ops.items_at(l) + 8 * i), v) {
      return core.small(i)
    }
    i += 1
  }
  if load32(l) == kinds.TUPLE {
    errors.value_error("tuple.index(x): x not in tuple")
  }
  sb = core.sb_new()
  show.add_repr(sb, v)
  texts.add(sb, " is not in list")
  errors.value_error(texts.done(sb))
}

fn l_count(l, v) {
  n = 0
  i = 0
  while i < load32(l + 4) {
    if ops.equal(load(ops.items_at(l) + 8 * i), v) {
      n += 1
    }
    i += 1
  }
  return core.small(n)
}

fn t_count(t, v) {
  return l_count(t, v)
}

# ---------------------------------------------------------------- sorting

fn l_sort(l, key, down) {
  sort(l, key, down)
  return kinds.NONE
}

fn sorted(v, key, down) {
  l = to_list(v)
  sort(l, key, down)
  return l
}

# Puts the items of a list in order; equal ones stay in the order they were
# in. With `key`, a function, what it gives for each is compared.
#
# The items, each with its key before it if there are keys, are put in order
# in groups of 8, then these are merged two by two, from one place in memory
# to another and back.
fn sort(l, key, down) {
  n = load32(l + 4)
  if down == kinds.MISSING {
    down = false
  } else {
    down = ops.truth(down)
  }
  size = 8
  from = 0
  if key == kinds.MISSING or key == kinds.NONE {
    from = core.alloc(8 * n)
    mem_copy(from, load(l + 16), 8 * n)
  } else {
    size = 16
    from = core.alloc(16 * n)
    for i in 0..<n {
      v = load(load(l + 16) + 8 * i)
      store(from + 16 * i + 8, v)
      store(from + 16 * i, calls.call1(key, v))
      if load32(l + 4) != n {
        errors.value_error("list modified during sort")
      }
    }
  }
  stop = from + size * n
  start = from
  while start < stop {
    sort_group(start, core.least(start + 8 * size, stop), size, down)
    start += 8 * size
  }
  if n > 8 {
    other = core.alloc(size * n)
    width = 8 * size
    while width < size * n {
      start = 0
      while start < size * n {
        middle = core.least(start + width, size * n)
        merge(from + start, from + middle, from + core.least(middle + width, size * n), other + start, size, down)
        start = middle + width
      }
      t = from
      from = other
      other = t
      width = 2 * width
    }
  }
  if size == 8 {
    store(l + 16, from)
    store32(l + 8, n)
    store32(l + 4, n)
    return 0
  }
  p = load(l + 16)
  for i in 0..<n {
    store(p + 8 * i, load(from + 16 * i + 8))
  }
}

# Whether an item with the key x, which is after one with the key y, has to
# be before it.
fn goes_first(x, y, down) {
  if bit_and(bit_and(x, y), 1) == 1 {
    if down {
      return x > y
    }
    return x < y
  }
  if down {
    t = x
    x = y
    y = t
  }
  if core.is_packed(x) and core.is_packed(y) {
    return core.unpacked(x) < core.unpacked(y)
  }
  if texts.is_text(x) and texts.is_text(y) {
    return texts.compare(x, y) < 0
  }
  return ops.is_so(ops.LT, x, y)
}

fn sort_group(start, stop, size, down) {
  p = start + size
  while p < stop {
    x = load(p)
    item = 0
    if size == 16 {
      item = load(p + 8)
    }
    q = p
    while q > start {
      if not goes_first(x, load(q - size), down) {
        break
      }
      store(q, load(q - size))
      if size == 16 {
        store(q + 8, load(q - 8))
      }
      q -= size
    }
    store(q, x)
    if size == 16 {
      store(q + 8, item)
    }
    p += size
  }
}

# Merges the keys from a to b and those from b to stop, both in order, to d.
fn merge(a, b, stop, d, size, down) {
  middle = b
  if b == stop {
    mem_copy(d, a, stop - a)
    return 0
  }
  if not goes_first(load(b), load(b - size), down) {
    # They are in order already.
    mem_copy(d, a, stop - a)
    return 0
  }
  x = load(a)
  y = load(b)
  while true {
    if goes_first(y, x, down) {
      store(d, y)
      if size == 16 {
        store(d + 8, load(b + 8))
      }
      b += size
      d += size
      if b == stop {
        mem_copy(d, a, middle - a)
        return 0
      }
      y = load(b)
    } else {
      store(d, x)
      if size == 16 {
        store(d + 8, load(a + 8))
      }
      a += size
      d += size
      if a == middle {
        mem_copy(d, b, stop - b)
        return 0
      }
      x = load(a)
    }
  }
}
