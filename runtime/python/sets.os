# raw
# The sets of Python.
#
#   +4   how many items, +8 how many places are used, those of items that
#        were taken out too
#   +12  where pop looks next
#   +16  where the places are: 16 bytes each, the hash and the item
#   +24  how many there are, less 1 (a power of 2, at least 8)
#   +32  the hash of a frozenset, +40 whether it is known
#
# A place where nothing ever was has 0 and 0 (None as an item has a hash
# that is not 0); one whose item was taken out has -1 and MISSING. Which
# place an item gets, and when there are more places, follows the rules of
# CPython, because programs show their sets in that order.

import "../core"
import "arith"
import "dicts"
import "errors"
import "kinds"
import "loops"
import "ops"
import "texts"
import "types"

let PLACE = 16
let NEAR = 9

fn new(kind) {
  s = core.alloc(48)
  store(s, kind)
  store(s + 8, 0)
  store(s + 24, 7)
  store(s + 40, 0)
  p = core.alloc(8 * PLACE)
  mem_fill(p, 0, 8 * PLACE)
  store(s + 16, p)
  return s
}

fn count(s) {
  return load32(s + 4)
}

fn is_like(k) {
  return k == kinds.SET or k == kinds.FROZENSET or k == kinds.KEYS or k == kinds.ITEMS
}

fn is_view(k) {
  return k == kinds.KEYS or k == kinds.ITEMS
}

fn is_set(v) {
  k = types.kind(v)
  return k == kinds.SET or k == kinds.FROZENSET
}

# The place with this item, or the first empty one on the way to it.
fn find(s, key, h) {
  table = load(s + 16)
  mask = load(s + 24)
  rest = h
  i = bit_and(h, mask)
  while true {
    p = table + PLACE * i
    k = 0
    if i + NEAR <= mask {
      k = NEAR
    }
    while k >= 0 {
      x = load(p)
      if x == 0 and load(p + 8) == 0 {
        return p
      }
      if x == h {
        if load(p + 8) == key {
          return p
        }
        if dicts.same_key(load(p + 8), key) {
          return p
        }
      }
      p += PLACE
      k -= 1
    }
    rest = shift_right_u(rest, 5)
    i = bit_and(i * 5 + 1 + rest, mask)
  }
}

fn has(s, key, h) {
  p = find(s, key, h)
  return load(p) != 0 or load(p + 8) != 0
}

fn put(s, key, h) {
  table = load(s + 16)
  mask = load(s + 24)
  rest = h
  i = bit_and(h, mask)
  free = 0
  p = 0
  looking = true
  while looking {
    p = table + PLACE * i
    k = 0
    if i + NEAR <= mask {
      k = NEAR
    }
    while k >= 0 {
      x = load(p)
      if x == 0 and load(p + 8) == 0 {
        looking = false
        break
      }
      if x == h {
        if load(p + 8) == key {
          return 0
        }
        if dicts.same_key(load(p + 8), key) {
          return 0
        }
      } else if x == -1 {
        free = p
      }
      p += PLACE
      k -= 1
    }
    rest = shift_right_u(rest, 5)
    i = bit_and(i * 5 + 1 + rest, mask)
  }
  store32(s + 4, load32(s + 4) + 1)
  if free != 0 {
    store(free, h)
    store(free + 8, key)
    return 1
  }
  used = load32(s + 8) + 1
  store32(s + 8, used)
  store(p, h)
  store(p + 8, key)
  if used * 5 >= mask * 3 {
    n = load32(s + 4)
    if n > 50000 {
      resize(s, 2 * n)
    } else {
      resize(s, 4 * n)
    }
  }
  return 1
}

# Puts an item that is not there in a table without deleted places.
fn put_new(table, mask, key, h) {
  rest = h
  i = bit_and(h, mask)
  while true {
    p = table + PLACE * i
    k = 0
    if i + NEAR <= mask {
      k = NEAR
    }
    while k >= 0 {
      if load(p) == 0 and load(p + 8) == 0 {
        store(p, h)
        store(p + 8, key)
        return 0
      }
      p += PLACE
      k -= 1
    }
    rest = shift_right_u(rest, 5)
    i = bit_and(i * 5 + 1 + rest, mask)
  }
}

# A new table for more than n items.
fn resize(s, n) {
  size = 8
  while size <= n {
    size = size * 2
  }
  old = load(s + 16)
  end = old + PLACE * (load(s + 24) + 1)
  if size == 8 and load(s + 24) == 7 and load32(s + 4) == load32(s + 8) {
    return 0
  }
  table = core.alloc(PLACE * size)
  mem_fill(table, 0, PLACE * size)
  store(s + 16, table)
  store(s + 24, size - 1)
  store32(s + 8, load32(s + 4))
  p = old
  while p < end {
    if is_item(p) {
      put_new(table, size - 1, load(p + 8), load(p))
    }
    p += PLACE
  }
}

fn is_item(p) {
  return (load(p) != 0 or load(p + 8) != 0) and load(p) != -1
}

# The first place with an item from p on, or 0.
fn from(s, p) {
  end = load(s + 16) + PLACE * (load(s + 24) + 1)
  while p < end {
    if is_item(p) {
      return p
    }
    p += PLACE
  }
  return 0
}

fn first(s) {
  return from(s, load(s + 16))
}

fn next(s, p) {
  return from(s, p + PLACE)
}

# Takes an item out: whether it was there.
fn take_out(s, key, h) {
  p = find(s, key, h)
  if load(p) == 0 and load(p + 8) == 0 {
    return false
  }
  store(p, -1)
  store(p + 8, kinds.MISSING)
  store32(s + 4, load32(s + 4) - 1)
  return true
}

fn add_item(s, key) {
  put(s, key, ops.hash(key))
}

fn has_item(s, key) {
  x = types.inside(key)
  if types.kind(x) == kinds.SET {
    # A set is looked for as if it was a frozenset.
    return has(s, x, hash(x))
  }
  return has(s, key, ops.hash(key))
}

# ---------------------------------------------------------------- from other values

fn of(kind, v) {
  s = new(kind)
  if v != kinds.MISSING {
    add_all(s, v)
  }
  return s
}

# set(…) and frozenset(…)
fn make_set(v) {
  return of(kinds.SET, v)
}

fn make_frozenset(v) {
  if types.kind(v) == kinds.FROZENSET {
    return v
  }
  return of(kinds.FROZENSET, v)
}

fn add_all(s, v) {
  x = types.inside(v)
  if is_set(x) {
    merge(s, x)
    return 0
  }
  if types.kind(v) == kinds.DICT {
    n = dicts.count(v)
    if (load32(s + 8) + n) * 5 >= load(s + 24) * 3 {
      resize(s, (load32(s + 4) + n) * 2)
    }
    p = dicts.first(v)
    while p != 0 {
      put(s, load(p + 8), load(p))
      p = dicts.next(v, p)
    }
    return 0
  }
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return 0
    }
    add_item(s, x)
  }
}

fn merge(s, other) {
  if s == other or count(other) == 0 {
    return 0
  }
  if (load32(s + 8) + count(other)) * 5 >= load(s + 24) * 3 {
    resize(s, (count(s) + count(other)) * 2)
  }
  if load32(s + 8) == 0 {
    mask = load(s + 24)
    if mask == load(other + 24) and count(other) == load32(other + 8) {
      mem_copy(load(s + 16), load(other + 16), PLACE * (mask + 1))
    } else {
      p = first(other)
      while p != 0 {
        put_new(load(s + 16), mask, load(p + 8), load(p))
        p = next(other, p)
      }
    }
    store32(s + 4, count(other))
    store32(s + 8, count(other))
    return 0
  }
  p = first(other)
  while p != 0 {
    put(s, load(p + 8), load(p))
    p = next(other, p)
  }
}

fn copy(s) {
  r = new(load32(s))
  merge(r, s)
  return r
}

# Any value as a set, for operations with one.
fn as_set(v) {
  x = types.inside(v)
  if is_set(x) {
    return x
  }
  return of(kinds.SET, v)
}

# s becomes what r is.
fn become(s, r) {
  store32(s + 4, load32(r + 4))
  store(s + 8, load32(r + 8))
  store(s + 16, load(r + 16))
  store(s + 24, load(r + 24))
}

# ---------------------------------------------------------------- operations with two sets

# a | b, a & b, a - b or a ^ b, for sets and what dicts have like sets.
fn combine(op, a, b) {
  if not is_set(a) {
    a = of(kinds.SET, a)
  }
  if not is_set(b) {
    b = of(kinds.SET, b)
  }
  if op == arith.OR {
    r = copy(a)
    merge(r, b)
    return r
  }
  if op == arith.AND {
    return common(a, b)
  }
  if op == arith.SUB {
    return without(a, b)
  }
  return either(a, b)
}

fn common(a, b) {
  if a == b {
    return copy(a)
  }
  r = new(load32(a))
  if count(b) > count(a) {
    x = a
    a = b
    b = x
  }
  p = first(b)
  while p != 0 {
    if has(a, load(p + 8), load(p)) {
      put(r, load(p + 8), load(p))
    }
    p = next(b, p)
  }
  return r
}

fn without(a, b) {
  if shift_right(count(a), 2) > count(b) {
    r = copy(a)
    remove_all(r, b)
    return r
  }
  r = new(load32(a))
  p = first(a)
  while p != 0 {
    if not has(b, load(p + 8), load(p)) {
      put(r, load(p + 8), load(p))
    }
    p = next(a, p)
  }
  return r
}

fn remove_all(s, other) {
  if s == other {
    s_clear(s)
    return 0
  }
  if shift_right(count(other), 3) > count(s) {
    other = common(s, other)
  }
  p = first(other)
  while p != 0 {
    take_out(s, load(p + 8), load(p))
    p = next(other, p)
  }
  if load32(s + 8) - count(s) > load(s + 24) / 4 {
    n = count(s)
    if n > 50000 {
      resize(s, 2 * n)
    } else {
      resize(s, 4 * n)
    }
  }
}

fn either(a, b) {
  r = new(load32(a))
  merge(r, b)
  turn_all(r, a)
  return r
}

# Items of `other` that are in s are taken out, and the others are added.
fn turn_all(s, other) {
  p = first(other)
  while p != 0 {
    if not take_out(s, load(p + 8), load(p)) {
      put(s, load(p + 8), load(p))
    }
    p = next(other, p)
  }
}

fn relation(op, a, b) {
  if not is_set(a) {
    a = of(kinds.SET, a)
  }
  if not is_set(b) {
    b = of(kinds.SET, b)
  }
  n = count(a)
  m = count(b)
  if op == ops.EQ {
    return n == m and is_in(a, b)
  }
  if op == ops.NE {
    return n != m or not is_in(a, b)
  }
  if op == ops.LT {
    return n < m and is_in(a, b)
  }
  if op == ops.LE {
    return n <= m and is_in(a, b)
  }
  if op == ops.GT {
    return n > m and is_in(b, a)
  }
  return n >= m and is_in(b, a)
}

# Whether all items of a are in b.
fn is_in(a, b) {
  p = first(a)
  while p != 0 {
    if not has(b, load(p + 8), load(p)) {
      return false
    }
    p = next(a, p)
  }
  return true
}

fn same_items(a, b) {
  return relation(ops.EQ, of(kinds.SET, a), of(kinds.SET, b))
}

fn mixed(h) {
  return bit_xor(bit_xor(h, 89869747), shift_left(h, 16)) * 3644798167
}

fn hash(s) {
  if load(s + 40) == 1 {
    return load(s + 32)
  }
  h = 0
  p = first(s)
  while p != 0 {
    h = bit_xor(h, mixed(load(p)))
    p = next(s, p)
  }
  h = bit_xor(h, (count(s) + 1) * 1927868237)
  h = bit_xor(h, bit_xor(shift_right_u(h, 11), shift_right_u(h, 25)))
  h = h * 69069 + 907133923
  if h == -1 {
    h = 590923713
  }
  if load32(s) == kinds.FROZENSET {
    store(s + 32, h)
    store(s + 40, 1)
  }
  return h
}

# ---------------------------------------------------------------- the methods

fn s_add(s, v) {
  add_item(s, v)
  return kinds.NONE
}

fn s_discard(s, v) {
  take_out(s, v, ops.hash(v))
  return kinds.NONE
}

fn s_remove(s, v) {
  if not take_out(s, v, ops.hash(v)) {
    dicts.fail_key(v)
  }
  return kinds.NONE
}

fn s_pop(s) {
  if count(s) == 0 {
    dicts.fail_key("pop from an empty set")
  }
  mask = load(s + 24)
  i = bit_and(load32(s + 12), mask)
  while not is_item(load(s + 16) + PLACE * i) {
    i = bit_and(i + 1, mask)
  }
  p = load(s + 16) + PLACE * i
  v = load(p + 8)
  store(p, -1)
  store(p + 8, kinds.MISSING)
  store32(s + 4, count(s) - 1)
  store32(s + 12, i + 1)
  return v
}

fn s_clear(s) {
  r = new(kinds.SET)
  become(s, r)
  return kinds.NONE
}

fn s_copy(s) {
  if load32(s) == kinds.FROZENSET {
    return s
  }
  return copy(s)
}

fn s_update(s, others) {
  for i in 0..<load32(others + 4) {
    add_all(s, load(others + 8 + 8 * i))
  }
  return kinds.NONE
}

fn s_union(s, others) {
  r = copy(s)
  s_update(r, others)
  return r
}

fn s_intersection(s, others) {
  r = s
  n = load32(others + 4)
  if n == 0 {
    return copy(s)
  }
  for i in 0..<n {
    v = load(others + 8 + 8 * i)
    x = types.inside(v)
    if is_set(x) {
      r = common(r, x)
    } else {
      old = r
      r = new(load32(s))
      it = loops.iter(v)
      while true {
        x = loops.next(it)
        if x == kinds.MISSING {
          break
        }
        h = ops.hash(x)
        if has(old, x, h) {
          put(r, x, h)
        }
      }
    }
  }
  return r
}

fn s_intersection_update(s, others) {
  become(s, s_intersection(s, others))
  return kinds.NONE
}

fn s_difference(s, others) {
  n = load32(others + 4)
  if n == 0 {
    return copy(s)
  }
  r = s
  for i in 0..<n {
    v = load(others + 8 + 8 * i)
    x = types.inside(v)
    if i == 0 {
      if is_set(x) or types.kind(x) == kinds.DICT {
        r = without(s, as_set(v))
        continue
      }
      r = copy(s)
    }
    remove_these(r, v)
  }
  return r
}

fn remove_these(s, v) {
  x = types.inside(v)
  if is_set(x) {
    remove_all(s, x)
    return 0
  }
  it = loops.iter(v)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return 0
    }
    take_out(s, x, ops.hash(x))
  }
}

fn s_difference_update(s, others) {
  for i in 0..<load32(others + 4) {
    remove_these(s, load(others + 8 + 8 * i))
  }
  return kinds.NONE
}

fn s_symmetric_difference(s, other) {
  return either(s, as_set(other))
}

fn s_symmetric_difference_update(s, other) {
  other = as_set(other)
  if s == other {
    return s_clear(s)
  }
  turn_all(s, other)
  return kinds.NONE
}

fn s_isdisjoint(s, other) {
  x = types.inside(other)
  if is_set(x) {
    p = first(x)
    while p != 0 {
      if has(s, load(p + 8), load(p)) {
        return kinds.FALSE
      }
      p = next(x, p)
    }
    return kinds.TRUE
  }
  it = loops.iter(other)
  while true {
    x = loops.next(it)
    if x == kinds.MISSING {
      return kinds.TRUE
    }
    if has(s, x, ops.hash(x)) {
      return kinds.FALSE
    }
  }
}

fn s_issubset(s, other) {
  return core.truth(relation(ops.LE, s, as_set(other)))
}

fn s_issuperset(s, other) {
  return core.truth(relation(ops.GE, s, as_set(other)))
}

# ---------------------------------------------------------------- {a, *b}

fn new_set() {
  return new(kinds.SET)
}

fn add(s, v) {
  s_add(s, v)
}

fn add_star(s, v) {
  if not loops.can_go_through(v) {
    errors.fail_for("Value after * must be an iterable, not ", v, "")
  }
  add_all(s, v)
}
