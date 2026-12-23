# raw
# The dicts of Python.
#
#   +4   how many keys there are
#   +8   how many entries are in use (some may be deleted), +12 room for how
#        many (4 bytes each)
#   +16  where the entries are: 24 bytes each, the hash, the key and the
#        value, in the order in which the keys were added
#   +24  where the index is: 4 bytes a slot, the number of an entry + 1 or 0
#   +32  how many slots it has (a power of 2; 0 when there is no index), +36
#        flags
#
# An entry whose value is MISSING does not count. A deleted one has lost its
# key too. The variables of a module are the entries of its dict: the
# program writes the values itself, so nobody knows how many there are
# (IS_MODULE), and the entries never move: names that come later are in
# another dict, at +24.

import "../core"
import "errors"
import "kinds"
import "ops"
import "texts"
import "types"

let ENTRY = 24
# A dict with up to so many keys has no index.
let FEW = 8
let IS_MODULE = 1
# A number whose multiples are spread well.
let SPREAD = -7046029254386353131

fn new() {
  return with_room(0)
}

fn with_room(n) {
  d = core.alloc(40 + ENTRY * n)
  store(d, kinds.DICT)
  store32(d + 8, 0)
  store32(d + 12, n)
  store(d + 16, d + 40)
  store(d + 24, 0)
  store(d + 32, 0)
  if n > FEW {
    make_index(d, n)
  }
  return d
}

fn count(d) {
  if load32(d + 36) == IS_MODULE {
    n = 0
    p = first(d)
    while p != 0 {
      n += 1
      p = next(d, p)
    }
    return n
  }
  return load32(d + 4)
}

fn slot(h, mask) {
  if shift_right_u(h, 32) == 0 {
    return bit_and(h, mask)
  }
  h = h * SPREAD
  return bit_and(bit_xor(h, shift_right_u(h, 32)), mask)
}

# The entry with this key, or 0.
fn find(d, key, h) {
  entries = load(d + 16)
  slots = load32(d + 32)
  if slots == 0 {
    p = entries
    end = entries + ENTRY * load32(d + 8)
    while p < end {
      if load(p) == h {
        if load(p + 8) == key {
          return p
        }
        if same_key(load(p + 8), key) {
          return p
        }
      }
      p += ENTRY
    }
    rest = load(d + 24)
    if rest == 0 {
      return 0
    }
    return find(rest, key, h)
  }
  index = load(d + 24)
  mask = slots - 1
  i = slot(h, mask)
  while true {
    e = load32(index + 4 * i)
    if e == 0 {
      return 0
    }
    p = entries + ENTRY * (e - 1)
    if load(p) == h {
      if load(p + 8) == key {
        return p
      }
      if same_key(load(p + 8), key) {
        return p
      }
    }
    i = bit_and(i + 1, mask)
  }
}

# {**v}
fn add_mapping(d, v) {
  if types.kind(types.inside(v)) != kinds.DICT {
    if types.kind(v) != kinds.INSTANCE {
      errors.fail_for("'", v, "' object is not a mapping")
    }
  }
  ops.update_dict(d, v)
}

# A variable for locals(), if it has a value.
fn set_if_there(d, name, v) {
  if v != kinds.MISSING {
    set_name(d, name, v)
  }
}

# The hashes are the same already.
fn same_key(a, b) {
  if bit_and(a, 1) == 1 and bit_and(b, 1) == 1 or a == kinds.MISSING {
    return false
  }
  if texts.is_text(a) {
    if texts.is_text(b) {
      return texts.equal(a, b)
    }
  }
  return ops.equal(a, b)
}

# The value, or MISSING.
fn get(d, key) {
  p = find(d, key, ops.hash(key))
  if p == 0 {
    return kinds.MISSING
  }
  return load(p + 16)
}

# The same for a key that is a text of the program or of texts.intern.
fn get_name(d, name) {
  p = find(d, name, texts.hash(name))
  if p == 0 {
    return kinds.MISSING
  }
  return load(p + 16)
}

fn set(d, key, v) {
  put(d, key, ops.hash(key), v)
}

fn set_name(d, name, v) {
  put(d, name, texts.hash(name), v)
}

# Gives the key a value, and returns its entry.
fn put(d, key, h, v) {
  p = find(d, key, h)
  if p != 0 {
    if load(p + 16) == kinds.MISSING {
      store32(d + 4, load32(d + 4) + 1)
    }
    store(p + 16, v)
    return p
  }
  return append(d, key, h, v)
}

# Adds a key that is not there.
fn append(d, key, h, v) {
  n = load32(d + 8)
  if n == load32(d + 12) {
    if load32(d + 36) == IS_MODULE {
      if load(d + 24) == 0 {
        store(d + 24, new())
      }
      return append(load(d + 24), key, h, v)
    }
    more_room(d)
    n = load32(d + 8)
  }
  p = load(d + 16) + ENTRY * n
  store(p, h)
  store(p + 8, key)
  store(p + 16, v)
  store32(d + 8, n + 1)
  store32(d + 4, load32(d + 4) + 1)
  if load32(d + 32) != 0 {
    into_index(d, h, n + 1)
  } else if n >= FEW and load32(d + 36) != IS_MODULE {
    make_index(d, load32(d + 12))
  }
  return p
}

fn into_index(d, h, e) {
  index = load(d + 24)
  mask = load32(d + 32) - 1
  i = slot(h, mask)
  while load32(index + 4 * i) != 0 {
    i = bit_and(i + 1, mask)
  }
  store32(index + 4 * i, e)
}

# An index for up to n entries.
fn make_index(d, n) {
  slots = 16
  while slots < 2 * n {
    slots = slots * 2
  }
  index = load(d + 24)
  if slots != load32(d + 32) {
    index = core.alloc(4 * slots)
    store(d + 24, index)
    store32(d + 32, slots)
  }
  mem_fill(index, 0, 4 * slots)
  entries = load(d + 16)
  for e in 0..<load32(d + 8) {
    into_index(d, load(entries + ENTRY * e), e + 1)
  }
}

# The entries that are not deleted move together, into more room if they
# need it.
fn more_room(d) {
  used = load32(d + 8)
  n = load32(d + 4)
  old = load(d + 16)
  room = load32(d + 12)
  into = old
  if 4 * n >= 3 * used {
    room = 2 * n
    if room < 4 {
      room = 4
    }
    into = core.alloc(ENTRY * room)
    store(d + 16, into)
    store32(d + 12, room)
  }
  p = old
  end = old + ENTRY * used
  if n == used {
    mem_copy(into, old, ENTRY * n)
  } else {
    while p < end {
      if load(p + 16) != kinds.MISSING {
        store(into, load(p))
        store(into + 8, load(p + 8))
        store(into + 16, load(p + 16))
        into += ENTRY
      }
      p += ENTRY
    }
  }
  store32(d + 8, n)
  if room > FEW {
    make_index(d, room)
  }
}

# Takes the entry out.
fn drop(d, p) {
  if load32(d + 36) == IS_MODULE {
    store(p + 16, kinds.MISSING)
    return 0
  }
  store(p + 8, kinds.MISSING)
  store(p + 16, kinds.MISSING)
  store32(d + 4, load32(d + 4) - 1)
  if load32(d + 4) == 0 {
    clear(d)
  } else {
    # Without those at the end.
    n = load32(d + 8)
    if p == load(d + 16) + ENTRY * (n - 1) and load32(d + 32) == 0 {
      store32(d + 8, n - 1)
    }
  }
}

fn clear(d) {
  if load32(d + 36) == IS_MODULE {
    p = first(d)
    while p != 0 {
      store(p + 16, kinds.MISSING)
      p = next(d, p)
    }
    return 0
  }
  store32(d + 4, 0)
  store32(d + 8, 0)
  if load32(d + 32) != 0 {
    mem_fill(load(d + 24), 0, 4 * load32(d + 32))
  }
}

# The first entry that counts, or 0, and the one after p.
fn first(d) {
  return from(d, load(d + 16))
}

fn next(d, p) {
  return from(d, p + ENTRY)
}

fn from(d, p) {
  end = load(d + 16) + ENTRY * load32(d + 8)
  rest = 0
  if load32(d + 36) == IS_MODULE {
    rest = load(d + 24)
    if rest != 0 and (p < load(d + 16) or p > end) {
      return from(rest, p)
    }
  }
  while p < end {
    if load(p + 16) != kinds.MISSING {
      return p
    }
    p += ENTRY
  }
  if rest != 0 {
    return from(rest, load(rest + 16))
  }
  return 0
}

# The last one, or 0.
fn last(d) {
  if load32(d + 36) == IS_MODULE and load(d + 24) != 0 {
    p = last(load(d + 24))
    if p != 0 {
      return p
    }
  }
  start = load(d + 16)
  p = start + ENTRY * load32(d + 8)
  while p > start {
    p -= ENTRY
    if load(p + 16) != kinds.MISSING {
      return p
    }
  }
  return 0
}

fn copy(d) {
  n = count(d)
  r = with_room(n)
  p = first(d)
  while p != 0 {
    append(r, load(p + 8), load(p), load(p + 16))
    p = next(d, p)
  }
  return r
}

# Adds what the dict `other` has.
fn add_all(d, other) {
  p = first(other)
  while p != 0 {
    put(d, load(p + 8), load(p), load(p + 16))
    p = next(other, p)
  }
}

fn equal(a, b) {
  if count(a) != count(b) {
    return false
  }
  p = first(a)
  while p != 0 {
    q = find(b, load(p + 8), load(p))
    if q == 0 {
      return false
    }
    x = load(p + 16)
    y = load(q + 16)
    if x != y {
      if not ops.equal(x, y) {
        return false
      }
    }
    p = next(a, p)
  }
  return true
}

# ---------------------------------------------------------------- what programs call

fn fail_key(key) {
  errors.raise(errors.make(kinds.KEY_ERROR, errors.tuple1(key)))
}

# d[key]
fn item(d, key) {
  p = find(d, key, ops.hash(key))
  if p != 0 {
    v = load(p + 16)
    if v != kinds.MISSING {
      return v
    }
  }
  fail_key(key)
}

fn delete(d, key) {
  p = find(d, key, ops.hash(key))
  if p == 0 {
    fail_key(key)
  }
  drop(d, p)
  return kinds.NONE
}

fn d_get(d, key, otherwise) {
  p = find(d, key, ops.hash(key))
  if p != 0 {
    v = load(p + 16)
    if v != kinds.MISSING {
      return v
    }
  }
  if otherwise == kinds.MISSING {
    return kinds.NONE
  }
  return otherwise
}

fn d_setdefault(d, key, v) {
  if v == kinds.MISSING {
    v = kinds.NONE
  }
  h = ops.hash(key)
  p = find(d, key, h)
  if p != 0 {
    if load(p + 16) != kinds.MISSING {
      return load(p + 16)
    }
  }
  put(d, key, h, v)
  return v
}

fn d_pop(d, key, otherwise) {
  p = find(d, key, ops.hash(key))
  if p != 0 {
    v = load(p + 16)
    if v != kinds.MISSING {
      drop(d, p)
      return v
    }
  }
  if otherwise == kinds.MISSING {
    fail_key(key)
  }
  return otherwise
}

fn d_popitem(d) {
  p = last(d)
  if p == 0 {
    fail_key("popitem(): dictionary is empty")
  }
  t = errors.tuple2(load(p + 8), load(p + 16))
  drop(d, p)
  return t
}

fn d_clear(d) {
  clear(d)
  return kinds.NONE
}

fn d_copy(d) {
  return copy(d)
}

fn view(d, kind) {
  v = core.alloc(16)
  store(v, kind)
  store(v + 8, d)
  return v
}

fn d_keys(d) {
  return view(d, kinds.KEYS)
}

# d.update(…): args and named are what the call has given.
fn d_update(d, args, named) {
  n = load32(args + 4)
  if n > 1 {
    sb = core.sb_new()
    texts.add(sb, "update expected at most 1 argument, got ")
    core.sb_int(sb, n)
    errors.type_error(texts.done(sb))
  }
  if n == 1 {
    ops.update_dict(d, load(args + 8))
  }
  if count(named) > 0 {
    add_all(d, named)
  }
  return kinds.NONE
}

fn d_values(d) {
  return view(d, kinds.VALUES)
}

fn d_items(d) {
  return view(d, kinds.ITEMS)
}
