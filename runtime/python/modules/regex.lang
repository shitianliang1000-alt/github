# raw
# The matcher of Python's module re. ../library/re/_compiler.py makes the code
# of a pattern: numbers of 4 bytes in a bytes object.
#
# Code: how many groups, how many registers, what is known about the first
# character (see search), how many characters a match has at least, and then
# from START on the instructions. Each is its number and what is listed below;
# places are counted in numbers from the beginning of the code.
#
# A match goes through the code and the text. Where there is a choice, the way
# that is not taken goes on a stack; when something does not fit, the last of
# them is tried. What changes in a register on the way is put there too, so
# that it is as before then.

import "../../core"
import "../bytes"
import "../errors"
import "../kinds"
import "../letters"
import "../lists"
import "../texts"

let START = 5
# How a match ends: it is one.
let DONE = 1
# One character: this one (c); this one, small or large (c in its small form);
# any but the end of a line; any; one of a set (see is_in).
let CHAR = 2
let CHAR_ANY_CASE = 3
let ANY = 4
let ALL = 5
let SET = 6
# Go on there (place); there, and if that does not fit there (place, place).
let JUMP = 7
let SPLIT = 8
# Keep the position in a register (number); the same for the end of a group.
let KEEP = 9
let CLOSE = 10
# A place in the text, without a character (which: see is_at).
let AT = 11
# One character several times: at least, at most, how (0 as often as possible,
# 1 as seldom as possible, 2 as often as possible and no other way), where it
# goes on; the instruction for the character comes after it.
let MANY = 12
# The same for more than one character. COUNT sets the two registers from
# this one on: how often, and where the last round began. ROUND: register, at
# least, at most, how, where a round begins; it goes on after it.
let COUNT = 13
let ROUND = 14
# Look at what comes, or what was before (register, whether it has to be
# different, how many characters back, where it goes on if so); its end
# (register, whether different).
let LOOK = 15
let SEEN = 16
# Inside, only the first way that fits counts (register).
let ONCE = 17
let ONCE_DONE = 18
# What a group has found, again (group, case: 1 small and large letters are
# the same, 2 only those of ASCII).
let AGAIN = 19
# If a group has found something it goes on, else there (group, place, the
# register that says where it begins: another one inside of the group).
let IF_GROUP = 20
let FAIL = 21

let NO_LIMIT = 4294967295

# What is on the stack: 32 bytes for each way or register. The last number
# says what it is.
let WAY = 0
let REGISTER = 1
let FEWER = 2
let MORE = 3
let ROUND_MORE = 4

var CODE = 0
# The characters of the text: the first, the one after the last (what a match
# may use), and the first one that a match may begin with.
var TEXT = 0
var END = 0
# Registers: for each group where it begins and ends (0: nothing), then the
# number of the last group, and those of loops and so on.
var REGISTERS = 0
var ROOM = 0
var STACK = 0
var LIMIT = 0

fn begin(code, text, end) {
  CODE = load(code + 16)
  TEXT = texts.chars(text)
  END = TEXT + 4 * end
  n = 8 * load32(CODE + 4)
  if n > ROOM {
    ROOM = 2 * n
    REGISTERS = core.alloc(ROOM)
  }
  if STACK == 0 {
    STACK = core.alloc(8192)
    LIMIT = STACK + 8192
  }
}

# Puts something on the stack; what comes back is where its next place is.
fn put(top, a, b, c, kind) {
  if top == LIMIT {
    n = LIMIT - STACK
    p = core.alloc(2 * n)
    mem_copy(p, STACK, n)
    STACK = p
    LIMIT = p + 2 * n
    top = p + n
  }
  store(top, a)
  store(top + 8, b)
  store(top + 16, c)
  store(top + 24, kind)
  return top + 32
}

# ---------------------------------------------------------------- characters

fn small(c) {
  if c < 128 {
    if below(c - 65, 26) {
      return c + 32
    }
    return c
  }
  return letters.lower_of(letters.upper_of(c))
}

fn is_word(c, ascii) {
  if c < 128 {
    return below(c - 97, 26) or below(c - 65, 26) or below(c - 48, 10) or c == 95
  }
  if ascii == 1 {
    return false
  }
  return letters.is_alpha(c) or letters.is_decimal(c) or letters.is_digit(c) or letters.is_numeric(c)
}

# SET: its size in numbers; 1 if it is all others, + 2 if small and large are
# the same; 128 bits for the first characters; how many ranges and these; how
# many kinds and these: 1 digits, 2 spaces, 3 letters of words, + 8 for all
# others, + 16 for those of ASCII only.
fn is_in(pc, c) {
  flags = load32(pc + 8)
  if c < 128 {
    found = bit_and(shift_right(load32(pc + 12 + 4 * shift_right(c, 5)), bit_and(c, 31)), 1)
    return found != bit_and(flags, 1)
  }
  found = is_far(pc + 28, c)
  if not found and bit_and(flags, 2) != 0 {
    a = letters.lower_of(c)
    b = letters.upper_of(c)
    if a < 128 or b < 128 {
      if b < 128 {
        a = b
      }
      found = bit_and(shift_right(load32(pc + 12 + 4 * shift_right(a, 5)), bit_and(a, 31)), 1) == 1
    } else {
      found = is_far(pc + 28, a) or is_far(pc + 28, b) or is_far(pc + 28, letters.lower_of(b))
    }
  }
  return found != (bit_and(flags, 1) == 1)
}

fn is_far(p, c) {
  n = load32(p)
  p += 4
  for i in 0..<n {
    if c >= load32(p) and c <= load32(p + 4) {
      return true
    }
    p += 8
  }
  n = load32(p)
  p += 4
  for i in 0..<n {
    k = load32(p)
    ascii = bit_and(shift_right(k, 4), 1)
    x = bit_and(k, 7)
    found = false
    if x == 3 {
      found = is_word(c, ascii)
    } else if ascii == 0 {
      if x == 1 {
        found = letters.is_decimal(c)
      } else {
        found = letters.is_space(c)
      }
    }
    if found != (bit_and(k, 8) != 0) {
      return true
    }
    p += 4
  }
  return false
}

# Whether a character fits the instruction for one character at pc.
fn fits(pc, c) {
  op = load32(pc)
  if op == CHAR {
    return c == load32(pc + 4)
  }
  if op == SET {
    return is_in(pc, c)
  }
  if op == ANY {
    return c != 10
  }
  if op == CHAR_ANY_CASE {
    return small(c) == load32(pc + 4)
  }
  return true
}

# How many characters from p on fit, at most n.
fn count(pc, p, n) {
  end = END
  if n < (end - p) / 4 {
    end = p + 4 * n
  }
  start = p
  op = load32(pc)
  if op == ALL {
    return (end - p) / 4
  }
  if op == ANY {
    while p < end {
      if load32(p) == 10 {
        break
      }
      p += 4
    }
  } else if op == CHAR {
    c = load32(pc + 4)
    while p < end {
      if load32(p) != c {
        break
      }
      p += 4
    }
  } else {
    while p < end {
      if not fits(pc, load32(p)) {
        break
      }
      p += 4
    }
  }
  return (p - start) / 4
}

# 0 the beginning of the text, 1 of a line, 2 the end (or before the last end
# of a line), 3 the end of a line, 4 the end of the text, 5 where a word
# begins or ends, 6 where none does; + 8 with letters of ASCII only.
fn is_at(p, which) {
  k = bit_and(which, 7)
  if k == 0 {
    return p == TEXT
  }
  if k == 1 {
    if p == TEXT {
      return true
    }
    return load32(p - 4) == 10
  }
  if k == 2 {
    if p == END {
      return true
    }
    return p + 4 == END and load32(p) == 10
  }
  if k == 3 {
    if p == END {
      return true
    }
    return load32(p) == 10
  }
  if k == 4 {
    return p == END
  }
  if TEXT == END {
    return false
  }
  ascii = shift_right(which, 3)
  before = false
  if p > TEXT {
    before = is_word(load32(p - 4), ascii)
  }
  after = false
  if p < END {
    after = is_word(load32(p), ascii)
  }
  return (before != after) == (k == 5)
}

# ---------------------------------------------------------------- one match

# Whether the code fits the text from p on. With `whole` it has to go up to
# the end, and it does not end at `not_here`.
fn match_at(p, whole, not_here) {
  first = p
  top = STACK
  regs = REGISTERS
  last_group = regs + 16 * load32(CODE) + 16
  pc = CODE + 4 * START
  while true {
    op = load32(pc)
    if op == CHAR {
      if p < END {
        if load32(p) == load32(pc + 4) {
          p += 4
          pc += 8
          continue
        }
      }
    } else if op == MANY {
      least = load32(pc + 4)
      how = load32(pc + 12)
      item = pc + 20
      next = CODE + 4 * load32(pc + 16)
      if how == 1 {
        if count(item, p, least) == least {
          p += 4 * least
          n = load32(pc + 8)
          if n != NO_LIMIT {
            n -= least
          }
          top = put(top, item, p, n, MORE)
          pc = next
          continue
        }
      } else {
        n = count(item, p, load32(pc + 8))
        if n >= least {
          low = p + 4 * least
          p += 4 * n
          if p > low and how == 0 {
            if load32(next) == CHAR {
              # Only places with this character can be the right ones.
              c = load32(next + 4)
              while p > low {
                if p < END {
                  if load32(p) == c {
                    break
                  }
                }
                p -= 4
              }
            }
            if p > low {
              top = put(top, next, low, p, FEWER)
            }
          }
          pc = next
          continue
        }
      }
    } else if op == SET or op == ANY or op == ALL or op == CHAR_ANY_CASE {
      if p < END {
        if fits(pc, load32(p)) {
          p += 4
          if op == SET {
            pc += 4 * load32(pc + 4)
          } else if op == CHAR_ANY_CASE {
            pc += 8
          } else {
            pc += 4
          }
          continue
        }
      }
    } else if op == KEEP {
      r = regs + 8 * load32(pc + 4)
      if top != STACK {
        top = put(top, r, load(r), 0, REGISTER)
      }
      store(r, p)
      pc += 8
      continue
    } else if op == CLOSE {
      g = load32(pc + 4)
      r = regs + 16 * g + 8
      if top != STACK {
        top = put(top, r, load(r), 0, REGISTER)
        top = put(top, last_group, load(last_group), 0, REGISTER)
      }
      store(r, p)
      store(last_group, g)
      # Where it began counts only now.
      s = regs + 8 * load32(pc + 8)
      if top != STACK {
        top = put(top, r - 8, load(r - 8), 0, REGISTER)
      }
      store(r - 8, load(s))
      pc += 12
      continue
    } else if op == JUMP {
      pc = CODE + 4 * load32(pc + 4)
      continue
    } else if op == SPLIT {
      top = put(top, CODE + 4 * load32(pc + 8), p, 0, WAY)
      pc = CODE + 4 * load32(pc + 4)
      continue
    } else if op == AT {
      if is_at(p, load32(pc + 4)) {
        pc += 8
        continue
      }
    } else if op == DONE {
      if (whole == 0 or p == END) and p != not_here {
        store(regs, first)
        store(regs + 8, p)
        return true
      }
    } else if op == COUNT {
      r = regs + 8 * load32(pc + 4)
      if top != STACK {
        top = put(top, r, load(r), 0, REGISTER)
        top = put(top, r + 8, load(r + 8), 0, REGISTER)
      }
      store(r, 0)
      store(r + 8, 0)
      pc += 8
      continue
    } else if op == ROUND {
      r = regs + 8 * load32(pc + 4)
      n = load(r)
      more = false
      if n < load32(pc + 8) {
        more = true
      } else {
        # A round that has found nothing is the last one.
        can = load32(pc + 12) == NO_LIMIT or n < load32(pc + 12)
        if can and load(r + 8) != p {
          if load32(pc + 16) == 0 {
            top = put(top, pc + 24, p, 0, WAY)
            more = true
          } else {
            top = put(top, pc, p, 0, ROUND_MORE)
          }
        }
      }
      if more {
        if top != STACK {
          top = put(top, r, n, 0, REGISTER)
          top = put(top, r + 8, load(r + 8), 0, REGISTER)
        }
        store(r, n + 1)
        if n >= load32(pc + 8) {
          store(r + 8, p)
        }
        pc = CODE + 4 * load32(pc + 20)
      } else {
        pc += 24
      }
      continue
    } else if op == AGAIN {
      r = regs + 16 * load32(pc + 4)
      if load(r + 8) != 0 {
        a = load(r)
        z = load(r + 8)
        q = p
        same = z - a <= END - p
        if same {
          any_case = load32(pc + 8)
          while a < z {
            x = load32(a)
            y = load32(q)
            if x != y {
              if any_case == 0 or any_case == 2 and bit_or(x, y) > 127 {
                same = false
                break
              }
              if small(x) != small(y) {
                same = false
                break
              }
            }
            a += 4
            q += 4
          }
        }
        if same {
          p = q
          pc += 12
          continue
        }
      }
    } else if op == LOOK {
      # Registers: where it was, and how much was on the stack.
      r = regs + 8 * load32(pc + 4)
      other = load32(pc + 8)
      back = 4 * load32(pc + 12)
      if back > p - TEXT {
        if other == 1 {
          pc = CODE + 4 * load32(pc + 16)
          continue
        }
      } else {
        top = put(top, r, load(r), 0, REGISTER)
        top = put(top, r + 8, load(r + 8), 0, REGISTER)
        store(r, p)
        store(r + 8, top - STACK)
        if other == 1 {
          top = put(top, CODE + 4 * load32(pc + 16), p, 0, WAY)
        }
        p -= back
        pc += 20
        continue
      }
    } else if op == SEEN {
      r = regs + 8 * load32(pc + 4)
      if load32(pc + 8) == 0 {
        p = load(r)
        top = cut(top, STACK + load(r + 8))
        pc += 12
        continue
      }
      # It should not have fitted: back to before it.
      low = STACK + load(r + 8)
      while top > low {
        top -= 32
        if load(top + 24) == REGISTER {
          store(load(top), load(top + 8))
        }
      }
    } else if op == ONCE {
      r = regs + 8 * load32(pc + 4)
      top = put(top, r, load(r), 0, REGISTER)
      store(r, top - STACK)
      pc += 8
      continue
    } else if op == ONCE_DONE {
      top = cut(top, STACK + load(regs + 8 * load32(pc + 4)))
      pc += 8
      continue
    } else if op == IF_GROUP {
      z = load(regs + 16 * load32(pc + 4) + 8)
      if z != 0 and z >= load(regs + 8 * load32(pc + 12)) {
        pc += 16
      } else {
        pc = CODE + 4 * load32(pc + 8)
      }
      continue
    }
    # It does not fit: back to the last way that was not taken.
    while true {
      if top == STACK {
        return false
      }
      top -= 32
      kind = load(top + 24)
      if kind == REGISTER {
        store(load(top), load(top + 8))
      } else if kind == WAY {
        pc = load(top)
        p = load(top + 8)
        break
      } else if kind == FEWER {
        pc = load(top)
        low = load(top + 8)
        p = load(top + 16) - 4
        if load32(pc) == CHAR {
          c = load32(pc + 4)
          while p > low {
            if load32(p) == c {
              break
            }
            p -= 4
          }
        }
        if p > low {
          store(top + 16, p)
          top += 32
        }
        break
      } else if kind == MORE {
        pc = load(top)
        p = load(top + 8)
        n = load(top + 16)
        if n > 0 and p < END {
          if fits(pc, load32(p)) {
            p += 4
            store(top + 8, p)
            if n != NO_LIMIT {
              store(top + 16, n - 1)
            }
            top += 32
            pc = CODE + 4 * load32(pc - 4)
            break
          }
        }
      } else {
        # One round more after all.
        pc = load(top)
        p = load(top + 8)
        r = regs + 8 * load32(pc + 4)
        n = load(r)
        top = put(top, r, n, 0, REGISTER)
        top = put(top, r + 8, load(r + 8), 0, REGISTER)
        store(r, n + 1)
        store(r + 8, p)
        pc = CODE + 4 * load32(pc + 20)
        break
      }
    }
  }
}

# Takes the ways above `low` off the stack; registers still have to be as
# before when something in front of it is tried again.
fn cut(top, low) {
  end = low
  p = low
  while p < top {
    if load(p + 24) == REGISTER {
      if p != end {
        mem_copy(end, p, 32)
      }
      end += 32
    }
    p += 32
  }
  return end
}

# ---------------------------------------------------------------- in a text

fn clear() {
  mem_fill(REGISTERS, 0, 8 * load32(CODE + 4))
}

# The first match from p on. +8 in the code: 1, and the character that each
# match begins with is at +12; 2, and there is the place of an instruction for
# the first character; 3, it can only begin where the text begins.
fn search(p, not_here) {
  known = load32(CODE + 8)
  x = load32(CODE + 12)
  if known == 3 {
    if p != TEXT {
      return false
    }
    clear()
    return match_at(p, 0, not_here)
  }
  last = END - 4 * load32(CODE + 16)
  pc = CODE + 4 * x
  while p <= last {
    if known == 1 {
      while p <= last {
        if load32(p) == x {
          break
        }
        p += 4
      }
      if p > last {
        return false
      }
    } else if known == 2 {
      while p <= last {
        if fits(pc, load32(p)) {
          break
        }
        p += 4
      }
      if p > last {
        return false
      }
    }
    clear()
    if match_at(p, 0, not_here) {
      return true
    }
    p += 4
    not_here = 0
  }
  return false
}

# The number of a position in the text.
fn number(p) {
  return core.small((p - TEXT) / 4)
}

# code, text, from, to, how (0 at the beginning, 1 anywhere, 2 all of it), and
# whether a match may not be empty where it begins: None, or where the match
# and its groups begin and end (-1: nothing), and the number of the last group.
fn find(args) {
  text = load(args + 16)
  from = core.untag(load(args + 24))
  how = core.untag(load(args + 40))
  begin(load(args + 8), text, core.untag(load(args + 32)))
  p = TEXT + 4 * from
  not_here = 0
  if load(args + 48) == kinds.TRUE {
    not_here = p
  }
  if p > END {
    return kinds.NONE
  }
  if how == 1 {
    found = search(p, not_here)
  } else {
    clear()
    found = match_at(p, how, not_here)
  }
  if not found {
    return kinds.NONE
  }
  n = 2 * load32(CODE) + 2
  t = errors.tuple(n + 1)
  for i in 0..<n {
    v = load(REGISTERS + 8 * i)
    # A group that has not ended has found nothing.
    if load(REGISTERS + 8 * bit_or(i, 1)) == 0 {
      store(t + 8 + 8 * i, core.small(-1))
    } else {
      store(t + 8 + 8 * i, number(v))
    }
  }
  store(t + 8 + 8 * n, core.small(load(REGISTERS + 8 * n)))
  return t
}

fn group_text(text, g) {
  a = load(REGISTERS + 16 * g)
  z = load(REGISTERS + 16 * g + 8)
  if z == 0 {
    return ""
  }
  return texts.part(text, (a - TEXT) / 4, (z - a) / 4)
}

# All matches from one position to another: a list of texts, or of tuples when
# there is more than one group.
fn find_all(code, text, from, end) {
  begin(code, text, core.untag(end))
  l = lists.new(8)
  p = TEXT + 4 * core.untag(from)
  not_here = 0
  groups = load32(CODE)
  while p <= END {
    if not search(p, not_here) {
      break
    }
    if groups < 2 {
      core.lpush(l, group_text(text, groups))
    } else {
      t = errors.tuple(groups)
      for i in 1..groups {
        store(t + 8 * i, group_text(text, i))
      }
      core.lpush(l, t)
    }
    p = load(REGISTERS + 8)
    not_here = 0
    if p == load(REGISTERS) {
      not_here = p
    }
  }
  return l
}

# The text with something else in the place of the first n matches (0: all),
# and how many there were. `parts` is a list of what to put there: texts, and
# the numbers of groups.
fn replace(code, text, parts, n) {
  begin(code, text, texts.size(text))
  sb = core.sb_new()
  n = core.untag(n)
  k = 0
  done = TEXT
  p = TEXT
  not_here = 0
  while p <= END and (n == 0 or k < n) {
    if not search(p, not_here) {
      break
    }
    a = load(REGISTERS)
    p = load(REGISTERS + 8)
    core.sb_chars(sb, done, (a - done) / 4)
    for i in 0..<load32(parts + 4) {
      x = load(load(parts + 16) + 8 * i)
      if bit_and(x, 1) == 1 {
        r = REGISTERS + 16 * core.untag(x)
        if load(r + 8) != 0 {
          core.sb_chars(sb, load(r), (load(r + 8) - load(r)) / 4)
        }
      } else {
        texts.add(sb, x)
      }
    }
    done = p
    not_here = 0
    if p == a {
      not_here = p
    }
    k += 1
  }
  if k == 0 {
    return errors.tuple2(text, core.small(0))
  }
  core.sb_chars(sb, done, (END - done) / 4)
  return errors.tuple2(texts.done(sb), core.small(k))
}

# The code of a pattern from the list of its numbers.
fn pack(l) {
  n = load32(l + 4)
  b = bytes.new(kinds.BYTES, 4 * n)
  p = load(b + 16)
  for i in 0..<n {
    store32(p + 4 * i, core.untag(load(load(l + 16) + 8 * i)))
  }
  return b
}

fn as_text(b) {
  return bytes.as_text(bytes.want(b))
}

# Both forms of a letter, and whether it is one of a kind: for the bits of the
# first characters of a set.
fn small_of(c) {
  return core.small(small(core.untag(c)))
}
