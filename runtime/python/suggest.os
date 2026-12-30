# raw
# "Did you mean …?": the known name that is most like one that is not known.
#
# Two names are as far apart as it costs to change one into the other: 2
# for each character that is put in, left out or another one, and 1 for a
# capital letter instead of a small one.

import "../core"
import "texts"

let MOVE = 2
let CASE = 1
let MOST_NAMES = 750
let LONGEST = 40

# The best name so far, and how far away it is.
var BEST = 0
var AWAY = 0
var ROW = 0

fn start() {
  BEST = 0
  AWAY = 1000000
  ROW = core.alloc(8 * LONGEST)
}

# The closest of the n names at p, or 0.
fn closest(name, p, n) {
  start()
  look(name, p, n)
  return BEST
}

fn look(name, p, n) {
  a = core.utf8_encode(texts.plain(name))
  k = core.BYTES
  for i in 0..<n {
    other = load(p + 8 * i)
    if not texts.is_text(other) {
      continue
    }
    if other == name or texts.equal(other, name) {
      continue
    }
    b = core.utf8_encode(texts.plain(other))
    m = core.BYTES
    # Not more than a third of the characters may be others.
    most = core.least((k + m + 3) * MOVE / 6, AWAY - 1)
    d = distance(a, k, b, m, most)
    if d <= most {
      BEST = other
      AWAY = d
    }
  }
}

# How far two names (bytes) are apart; any number above `most` when that is
# more.
fn distance(a, n, b, m, most) {
  while n > 0 and m > 0 {
    if load8(a) != load8(b) {
      break
    }
    a += 1
    b += 1
    n -= 1
    m -= 1
  }
  while n > 0 and m > 0 {
    if load8(a + n - 1) != load8(b + m - 1) {
      break
    }
    n -= 1
    m -= 1
  }
  if n == 0 or m == 0 {
    return (n + m) * MOVE
  }
  if n > LONGEST or m > LONGEST {
    return most + 1
  }
  if m < n {
    x = a
    a = b
    b = x
    x = n
    n = m
    m = x
  }
  if (m - n) * MOVE > most {
    return most + 1
  }
  for i in 0..<n {
    store(ROW + 8 * i, MOVE * (i + 1))
  }
  result = 0
  for j in 0..<m {
    c = load8(b + j)
    result = j * MOVE
    before = result
    smallest = 1000000
    for i in 0..<n {
      other = before + change(c, load8(a + i))
      before = load(ROW + 8 * i)
      result = core.least(core.least(result, before) + MOVE, other)
      store(ROW + 8 * i, result)
      smallest = core.least(smallest, result)
    }
    if smallest > most {
      return most + 1
    }
  }
  return result
}

fn change(a, b) {
  if a == b {
    return 0
  }
  if small(a) == small(b) {
    return CASE
  }
  return MOVE
}

fn small(c) {
  if c >= 65 and c <= 90 {
    return c + 32
  }
  return c
}
