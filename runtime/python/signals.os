# raw
# Signals of the system, such as Ctrl+C. One may come at any moment:
# linux.fault notes it, and the program looks at it when it calls a function,
# when it begins another round of a loop, and when it waits for something.
# Where a program does not run on Linux itself, a signal does what it usually
# does: Ctrl+C ends the program.

import "../core"
import "../linux"
import "calls"
import "errors"
import "kinds"

# What the program wants for each signal: a function that is called, USUAL for
# what usually happens, NOTHING, or 0 when it has not said anything.
var ANSWERS = 0
# When the program has threads (modules/threads.os), the places in the table
# of what lets others go on: TURN when there is time for that, SLEEP and POLL
# where this one waits. While HOLD is not 0, they go on only when it waits.
var TURN = 0
var SLEEP = 0
var POLL = 0
var HOLD = 0
# Whether it is another thread than the first one that runs now.
var ELSEWHERE = 0
# How many millionths of a second a thread works until others go on, and in a
# module how many rounds of loops there are until somebody looks.
var INTERVAL = 5000
var ROUNDS = 20000
# In tests: others go on whenever somebody has looked so many times.
let OFTEN = 0
let USUAL = 1
let NOTHING = 3

fn begin() {
  if NATIVE == 1 {
    # A program that was started with & does not listen to Ctrl+C.
    if linux.answer_to(2) == 0 {
      linux.listen(2)
    }
  }
}

# The place with what is called for signal n (1 to 64).
fn place_of(n) {
  if ANSWERS == 0 {
    ANSWERS = core.alloc(8 * 65)
    mem_fill(ANSWERS, 0, 8 * 65)
  }
  return ANSWERS + 8 * n
}

# Does what has to be done about the signals that have come.
fn look() {
  if NATIVE == 1 {
    came = linux.take_signals(errors.room_for(errors.DEPTH))
    if TURN != 0 {
      came = call_table(TURN, came)
    }
    deal_with(came)
    if OFTEN != 0 {
      core.ROOM_FOR_CALLS = 0
    }
  } else {
    ROUNDS = 4 * INTERVAL + 1
    if OFTEN != 0 {
      ROUNDS = 1
    }
    if TURN != 0 {
      call_table(TURN, 0)
    }
  }
  return 0
}

fn deal_with(came) {
  if NATIVE == 1 {
    n = 1
    while came != 0 and n <= 64 {
      bit = shift_left(1, bit_and(n, 63))
      if bit_and(came, bit) != 0 {
        came -= bit
        if came != 0 {
          # The next chance for the others comes soon.
          core.SIGNALS = bit_or(core.SIGNALS, came)
          core.ROOM_FOR_CALLS = 0
        }
        answer(n)
        return 0
      }
      n += 1
    }
  }
  return 0
}

# Whether something has been done about it.
fn answer(n) {
  f = load(place_of(n))
  if f > 7 {
    calls.call2(f, core.small(n), kinds.NONE)
    return 1
  }
  if f == 0 and n == 2 {
    errors.raise(errors.make(kinds.KEYBOARD_INTERRUPT, errors.tuple(0)))
  }
  return bit_and(shift_right(f, 1), 1)
}

# ---------------------------------------------------------------- waiting for something

# As the system's call `poll`: until something can be done with one of the n
# files at p, but not longer than so many milliseconds (below 0: for ever).
fn poll(p, n, limit) {
  if POLL != 0 {
    return call_table(POLL, p, n, limit)
  }
  return system(7, real(p), n, limit)
}

# Before something is read from a file: other threads go on until there is
# something. Without any, the system waits itself.
fn before_reading(file) {
  if POLL != 0 {
    p = core.alloc(8)
    store32(p, file)
    store32(p + 4, 1)
    call_table(POLL, p, 1, -1)
  }
}

# The same before this one waits for the end of another program.
fn before_the_end(child) {
  if NATIVE == 1 {
    if POLL != 0 {
      file = system(434, child, 0)
      if file >= 0 {
        before_reading(file)
        system(3, file)
      }
    }
  }
}
