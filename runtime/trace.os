# raw
# What an error tells about the calls that led to it: "in function: share
# (called at bill.os:12)". Nothing is noted for this while a program runs.
# Only when an error happens, an executable looks through its own stack, and a
# module asks its host, which can see the stack of WebAssembly. Both give the
# places in the code where the functions that are running have called others.
# The table that ../compiler/trace.os makes says which functions and lines
# these are.

import "core"

# How many different calls an error shows, and how many calls are looked at:
# in a recursion that never ends there are very many.
let SHOWN = 8
let MOST = 1000
# How many places a module asks for: those in the runtime are among them.
let MOST_PLACES = 10000
# How many places are remembered with what the table says about them: the same
# few come again and again in a recursion.
let REMEMBERED = 64

# Where the table is. The compiler sets it in an executable; a module gets the
# table from its host.
var TABLE = 0
# In an executable that did something invalid, what the system knows about
# that moment (linux.fault), or 0.
var FAULT = 0
# Where the next number of the table is.
var NEXT = 0
# What the table says about a place: how many words the function has on the
# stack, or -1 when the place is in no function; 1 for one of the program's
# own; and then where its name starts in the table, or 0 for one that errors do
# not name, the number of its file, and the line of the call.
var WORDS = 0
var OWN = 0
var NAME = 0
var FILE = 0
var CALL_LINE = 0
# These five for the places that were looked up last, after the place.
var KNOWN = 0
# The function whose call comes next, and how many calls there were.
var ABOVE = 0
var CALLS = 0

# The calls that lead to this moment, for `show`: +0 how many different ones
# there are, up to SHOWN, +8 how many calls come after those, +16 whether
# there are more than MOST in all, and from +24 on for each: the name of the
# function, the file and the line it was called at, and how many times that
# was in a row.
fn now() {
  t = core.alloc(24 + 32 * SHOWN)
  mem_fill(t, 0, 24 + 32 * SHOWN)
  KNOWN = core.alloc(48 * REMEMBERED)
  mem_fill(KNOWN, 0, 48 * REMEMBERED)
  ABOVE = 0
  CALLS = 0
  if NATIVE == 1 {
    p = return_place() - real(0)
    if FAULT != 0 {
      p = place_of_fault()
      FAULT = 0
      if WORDS < 0 {
        return t
      }
    }
    follow(t, p)
  } else {
    if TABLE == 0 {
      size = host_calls(1, 0, 0)
      if size == 0 {
        return t
      }
      TABLE = core.alloc_plain(size)
      host_calls(1, TABLE, size)
    }
    places = core.alloc_plain(4 * MOST_PLACES)
    n = host_calls(0, places, MOST_PLACES)
    for i in 0..<n {
      if see(t, load32(places + 4 * i)) == 1 {
        return t
      }
    }
    if n == MOST_PLACES {
      store(t + 16, 1)
    }
  }
  return t
}

# Goes through the stack of an executable: at p is where a function returns
# to. That is a place in the one that called it, whose own is after its words.
fn follow(t, p) {
  while see(t, load(p) - 1) == 0 and WORDS >= 0 {
    p += 8 * WORDS + 8
  }
}

# Where the function returns to that did something invalid: there was no room
# left on the stack. It was either calling another one, or at its start, where
# it puts registers on the stack, each with an instruction of one byte, or of
# two when the first is 65.
fn place_of_fault() {
  sp = load(FAULT + 160) - real(0)
  at = load(FAULT + 168)
  start = look_up(at) - real(0)
  if WORDS < 0 {
    return 0
  }
  at -= real(0)
  if load8(at) == 232 or load8(at) == 255 {
    if OWN == 1 {
      ABOVE = NAME
    }
    return sp + 8 * WORDS
  }
  done = 0
  while start < at and done < WORDS {
    size = 1
    if load8(start) == 65 {
      size = 2
    }
    if not is_save(load8(start + size - 1)) {
      return sp + 8 * WORDS
    }
    start += size
    done += 1
  }
  if is_save(load8(start)) or load8(start) == 65 and is_save(load8(start + 1)) {
    return sp + 8 * done
  }
  return sp + 8 * WORDS
}

fn is_save(b) {
  return b >= 80 and b < 88
}

# One more function that is running, from the innermost to the outermost: this
# is the place where it called the one before. Returns 1 when these are enough.
fn see(t, place) {
  look_up(place)
  if OWN == 0 {
    return 0
  }
  if ABOVE != 0 {
    if CALLS == MOST {
      store(t + 16, 1)
      return 1
    }
    CALLS += 1
    add(t)
  }
  ABOVE = NAME
  return 0
}

fn add(t) {
  n = load(t)
  if load(t + 8) > 0 {
    store(t + 8, load(t + 8) + 1)
    return 0
  }
  x = t + 24 + 32 * (n - 1)
  if n > 0 and load(x) == ABOVE and load(x + 8) == FILE and load(x + 16) == CALL_LINE {
    store(x + 24, load(x + 24) + 1)
    return 0
  }
  if n == SHOWN {
    store(t + 8, 1)
    return 0
  }
  store(x + 32, ABOVE)
  store(x + 40, FILE)
  store(x + 48, CALL_LINE)
  store(x + 56, 1)
  store(t, n + 1)
  return 0
}

# ---------------------------------------------------------------- the table

# Finds what the table says about a place in the code. Returns where the
# function starts.
fn look_up(place) {
  known = KNOWN + 48 * bit_and(place + shift_right(place, 6), REMEMBERED - 1)
  if load(known) == place {
    WORDS = load(known + 8)
    OWN = load(known + 16)
    NAME = load(known + 24)
    FILE = load(known + 32)
    CALL_LINE = load(known + 40)
    return 0
  }
  WORDS = -1
  OWN = 0
  NEXT = TABLE
  left = number()
  start = number()
  if place < start {
    return 0
  }
  while left > 0 {
    size = number()
    WORDS = number()
    OWN = bit_and(WORDS, 1)
    WORDS = shift_right(WORDS, 1)
    more = 0
    if OWN == 1 {
      more = number()
    }
    if place < start + size {
      if OWN == 1 {
        about(place - start)
      }
      store(known, place)
      store(known + 8, WORDS)
      store(known + 16, OWN)
      store(known + 24, NAME)
      store(known + 32, FILE)
      store(known + 40, CALL_LINE)
      return start
    }
    NEXT += more
    start += size
    left -= 1
  }
  WORDS = -1
  OWN = 0
  return 0
}

# Reads the rest of what is there about one of the program's own functions, up
# to its last call that is not after `at`.
fn about(at) {
  NAME = NEXT
  size = number()
  if size == 0 {
    NAME = 0
  } else if size > 1 {
    NEXT += size - 2
  }
  FILE = number()
  left = number()
  line = 0
  CALL_LINE = 0
  while left > 0 {
    at -= number()
    if at < 0 {
      return 0
    }
    step = number()
    if bit_and(step, 1) == 1 {
      line -= shift_right(step + 1, 1)
    } else {
      line += shift_right(step, 1)
    }
    CALL_LINE = line
    left -= 1
  }
  return 0
}

fn number() {
  n = 0
  shift = 0
  while true {
    b = load8(NEXT)
    NEXT += 1
    n += shift_left(bit_and(b, 127), shift)
    if b < 128 {
      return n
    }
    shift += 7
  }
}

# ---------------------------------------------------------------- showing them

# One line for each, after an error's message.
fn show(t) {
  n = load(t)
  rest = load(t + 8)
  more = load(t + 16)
  for i in 0..<n {
    x = t + 24 + 32 * i
    core.out_text("  = ")
    core.out_text(said("in function"))
    core.out_text(": ")
    show_name(load(x))
    core.out_text(" (")
    core.out_text(said("called at"))
    core.out_byte(32)
    core.out_text(core.lget(core.FILES, 3 * load(x + 8)))
    core.out_byte(58)
    core.out_int(load(x + 16))
    core.out_byte(41)
    times = load(x + 24)
    if times > 1 {
      core.out_text(" ×")
      core.out_int(times)
      if more == 1 and rest == 0 and i == n - 1 {
        core.out_byte(43)
        more = 0
      }
    }
    core.out_byte(10)
  }
  if rest > 0 or more == 1 {
    show_rest(rest, more)
  }
}

fn show_name(p) {
  NEXT = p
  size = number()
  if size == 1 {
    core.out_text(said("anonymous function"))
  } else {
    core.out_text(core.utf8_decode(NEXT, size - 2, 0))
  }
}

# "+" after a number says that there are more.
fn show_rest(rest, more) {
  t = said("\{} more calls")
  if core.is_one(rest) and more == 0 {
    t = said("\{} more call")
  }
  n = core.int_text(rest)
  if more == 1 {
    if rest == 0 {
      n = core.int_text(1)
    }
    n = core.text_join2(n, "+")
  }
  core.out_text("  = … ")
  core.out_text(core.say1(t, n))
  core.out_byte(10)
}
