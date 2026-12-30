# raw
# Threads, for the hidden module _threads (../library/threading.py). One of
# them runs at a time, as in Python itself: another one goes on when this one
# waits for something, and when it has run for 5 milliseconds while others
# want to go on.
#
# For the system the program is still only one thread. Each of ours has a
# stack of its own, and to go on with another one is to go on with its stack.
# In a WebAssembly module the host does that (`host_change`), if it can.
#
# So nothing here happens at the same time as anything else. Threads change in
# the functions of this file, and only there; the program gets here when it
# waits (`sleep`, `pause`, `poll`), and through signals.look.

import "../../core"
import "../../heap"
import "../../linux"
import "../begin"
import "../calls"
import "../errors"
import "../files"
import "../format"
import "../kinds"
import "../lists"
import "../loops"
import "../show"
import "../signals"
import "../texts"
import "../trace"
import "making"
import "system"

# What is known about a thread: a block in the list heap.STACKS. That file
# says what the first 40 bytes are.
let STACK_NOW = 8
let STACK_END = 16
let REGION = 24
let REGION_SIZE = 32
let GUARD_AT = 40
# Whether it goes on when it is its turn, or waits.
let STATE = 48
let GOES_ON = 0
let WAITS = 1
let IS_OVER = 2
# When it goes on at the latest, or 0; and the files that it waits for: how
# many, and where they are (as for poll).
let UNTIL = 56
let FILES = 64
let FILES_AT = 72
# The thread after it of those that want to go on.
let AFTER = 80
# Whether somebody has woken it.
let WOKEN = 88
# What it does: a function without arguments. Its name, for messages.
let DOES = 96
let NAME = 104
# What it has in the variables of making.EACH.
let OWN = 112
# Variables of the runtime that belong to what runs.
let KEPT = 120
let SIZE = 288

# The thread that runs, and the first one; 0 before `prepare`.
var NOW = 0
var MAIN = 0
var ALIVE = 0
# Those that want to go on, in this order.
var FIRST = 0
var LAST = 0
# How many wait for a time or for files, and how often threads have changed.
var SLEEPING = 0
var CHANGES = 0
# The one that has just ended: its stack is still in use for a moment.
var OVER = 0
# The one that ran before this one, if it has not ended.
var BEFORE = 0
# Stacks to use again: how many, and the first one, which has the next one at
# its start.
var UNUSED = 0
var MANY_UNUSED = 0
# Signals for the first thread, which deals with all of them.
var LEFT = 0
# How large the stacks of new threads are, and what the program has asked for.
var ROOM = 67108864
var ASKED = 0
# In a module: when others had their turn.
var SINCE = 0
# In tests: how often somebody has looked.
var LOOKED = 0

let BILLION = 1000000000
# The room for errors.FRAMES at the start of a region.
let FOR_FRAMES = 8003584
let SIGNAL = 26
# How many functions may be running in a thread of a module.
let DEEP = 20000

fn prepare() {
  if NOW != 0 {
    return 0
  }
  t = core.alloc(SIZE)
  mem_fill(t, 0, SIZE)
  store(t + NAME, "MainThread")
  if NATIVE == 1 {
    store(t + STACK_END, linux.STACK_END)
    store(t + GUARD_AT, linux.GUARD_AT)
  }
  heap.STACKS = t
  NOW = t
  MAIN = t
  ALIVE = 1
  making.THREAD = t
  making.THREAD_NAME = load(t + NAME)
}

fn now() {
  p = core.alloc_plain(16)
  system(228, 1, real(p))
  return load(p) * BILLION + load(p + 8)
}

# ---------------------------------------------------------------- from one to another

# Notes what belongs to the thread that runs.
fn put_away(t) {
  store(t + KEPT, errors.FRAMES)
  store(t + KEPT + 8, errors.FRAME)
  store(t + KEPT + 16, errors.HANDLING)
  store(t + KEPT + 24, core.HANDLER)
  store(t + KEPT + 32, loops.RESULT)
  store(t + KEPT + 40, show.OPEN)
  store(t + KEPT + 48, format.VALUES)
  store(t + KEPT + 56, format.USED)
  store(t + KEPT + 64, format.MANY)
  store(t + KEPT + 72, format.SINGLE)
  store(t + KEPT + 80, format.NEXT)
  store(t + KEPT + 88, trace.SB)
  store(t + KEPT + 96, trace.SEEN)
  store(t + KEPT + 104, trace.MARGIN_FIRST)
  store(t + KEPT + 112, trace.LINES)
  store(t + KEPT + 120, trace.MANY_LINES)
  store(t + KEPT + 128, core.SELF)
  if NATIVE == 0 {
    store(t + KEPT + 136, heap.BUSY)
    if heap.BUSY != 0 {
      heap.HELD = heap.HELD + 1
    }
    store(t + STACK_NOW, heap.FRAMES)
    store(t + STACK_END, heap.FIRST_FRAMES)
    store(t + REGION, heap.FRAME_BLOCKS)
    store(t + REGION_SIZE, heap.PIECES)
  }
}

# From now on, t is the one that runs.
fn take_out(t) {
  NOW = t
  signals.ELSEWHERE = to_whole(t != MAIN)
  errors.FRAMES = load(t + KEPT)
  errors.FRAME = load(t + KEPT + 8)
  errors.HANDLING = load(t + KEPT + 16)
  core.HANDLER = load(t + KEPT + 24)
  loops.RESULT = load(t + KEPT + 32)
  show.OPEN = load(t + KEPT + 40)
  format.VALUES = load(t + KEPT + 48)
  format.USED = load(t + KEPT + 56)
  format.MANY = load(t + KEPT + 64)
  format.SINGLE = load(t + KEPT + 72)
  format.NEXT = load(t + KEPT + 80)
  trace.SB = load(t + KEPT + 88)
  trace.SEEN = load(t + KEPT + 96)
  trace.MARGIN_FIRST = load(t + KEPT + 104)
  trace.LINES = load(t + KEPT + 112)
  trace.MANY_LINES = load(t + KEPT + 120)
  core.SELF = load(t + KEPT + 128)
  making.THREAD = t
  making.THREAD_NAME = load(t + NAME)
  core.ROOM_FOR_CALLS = errors.room_for(errors.DEPTH)
  if NATIVE == 1 {
    linux.STACK_END = load(t + STACK_END)
    linux.GUARD_AT = load(t + GUARD_AT)
    if core.SIGNALS != 0 {
      # One has come just now.
      core.ROOM_FOR_CALLS = 0
    }
  } else {
    if t == MAIN {
      errors.DEEPEST = errors.MOST_DEPTH
    } else {
      errors.DEEPEST = DEEP
    }
    core.ROOM_FOR_CALLS = errors.room_for(errors.DEPTH)
    heap.BUSY = load(t + KEPT + 136)
    if heap.BUSY != 0 {
      heap.HELD = heap.HELD - 1
    }
    heap.FRAMES = load(t + STACK_NOW)
    heap.FIRST_FRAMES = load(t + STACK_END)
    heap.FRAME_BLOCKS = load(t + REGION)
    heap.PIECES = load(t + REGION_SIZE)
  }
}

fn to_whole(b) {
  if b {
    return 1
  }
  return 0
}

# Goes on with thread t. This returns when another one goes on with this one.
fn go_to(t) {
  from = NOW
  if t == from {
    return 0
  }
  CHANGES += 1
  put_away(from)
  BEFORE = from
  take_out(t)
  if NATIVE == 1 {
    switch_stack(from + STACK_NOW, load(t + STACK_NOW))
  } else {
    # Others may take memory back meanwhile. That this is here has the compiler
    # store what is still needed (compiler/frames.os).
    heap.rt_rest()
    host_change(t, from)
  }
  arrive()
}

# A thread goes on, or begins.
fn arrive() {
  store(NOW + STACK_NOW, 0)
  if OVER != 0 {
    if NATIVE == 1 {
      put_back(load(OVER + REGION), load(OVER + REGION_SIZE))
    }
    OVER = 0
  }
  if making.EACH != 0 {
    swap_values()
  }
  BEFORE = 0
}

# The variables of library modules get the values that they have in this
# thread, and the one that ran before keeps its own. Meanwhile nobody else goes
# on.
fn swap_values() {
  t = NOW
  each = making.EACH
  signals.HOLD = signals.HOLD + 1
  if load(t + OWN) == 0 {
    store(t + OWN, lists.new(4))
  }
  own = load(t + OWN)
  for i in 0..<load32(each + 4) {
    pair = load(load(each + 16) + 8 * i)
    if i >= load32(own + 4) {
      core.lpush(own, calls.call0(load(pair + 16)))
    }
    old = calls.call1(load(pair + 8), load(load(own + 16) + 8 * i))
    if BEFORE != 0 {
      if load(BEFORE + OWN) == 0 {
        store(BEFORE + OWN, lists.new(4))
      }
      others = load(BEFORE + OWN)
      if i < load32(others + 4) {
        store(load(others + 16) + 8 * i, old)
      } else {
        core.lpush(others, old)
      }
    }
  }
  BEFORE = 0
  signals.HOLD = signals.HOLD - 1
  if LEFT != 0 and t == MAIN {
    core.ROOM_FOR_CALLS = 0
  }
}

# A stack that nobody needs any more.
fn put_back(region, size) {
  if MANY_UNUSED < 32 and size == FOR_FRAMES + linux.GUARD + ROOM {
    store(region - real(0), UNUSED)
    UNUSED = region
    MANY_UNUSED += 1
  } else {
    system(11, region, size)
  }
}

# ---------------------------------------------------------------- whose turn it is

fn put_last(t) {
  store(t + AFTER, 0)
  if FIRST == 0 {
    FIRST = t
  } else {
    store(LAST + AFTER, t)
  }
  LAST = t
}

fn put_first(t) {
  store(t + AFTER, FIRST)
  if FIRST == 0 {
    LAST = t
  }
  FIRST = t
}

# A thread that waits goes on when it is its turn.
fn wake(t) {
  if load(t + STATE) == WAITS {
    store(t + STATE, GOES_ON)
    if load(t + UNTIL) != 0 or load(t + FILES) != 0 {
      store(t + UNTIL, 0)
      store(t + FILES, 0)
      SLEEPING -= 1
    }
    put_last(t)
  }
}

# The next one, which is no longer among those that want to go on.
fn next_one() {
  if SLEEPING > 0 and (FIRST == 0 or bit_and(CHANGES, 63) == 0) {
    look_at_sleepers()
  }
  while FIRST == 0 {
    wait_for_any()
    look_at_sleepers()
  }
  t = FIRST
  FIRST = load(t + AFTER)
  store(t + AFTER, 0)
  return t
}

# Wakes those whose time has come, the earliest first, and those whose files
# are ready.
fn look_at_sleepers() {
  if SLEEPING == 0 {
    return 0
  }
  time = now()
  while true {
    best = 0
    t = heap.STACKS
    while t != 0 {
      if load(t + STATE) == WAITS {
        until = load(t + UNTIL)
        if until != 0 and until <= time {
          # Of two with the same time the older one: it is later in the list.
          if best == 0 {
            best = t
          } else if until <= load(best + UNTIL) {
            best = t
          }
        }
      }
      t = load(t)
    }
    if best == 0 {
      break
    }
    wake(best)
  }
  if NATIVE == 1 {
    t = heap.STACKS
    while t != 0 {
      if load(t + STATE) == WAITS and load(t + FILES) != 0 {
        if system(7, real(load(t + FILES_AT)), load(t + FILES), 0) != 0 {
          wake(t)
        }
      }
      t = load(t)
    }
  }
}

# Nobody can go on now: sleeps until the first of them can, or a signal comes.
fn wait_for_any() {
  core.out_flush()
  first = 0
  count = 0
  t = heap.STACKS
  while t != 0 {
    if load(t + STATE) == WAITS {
      until = load(t + UNTIL)
      if until != 0 and (first == 0 or until < first) {
        first = until
      }
      count += load(t + FILES)
    }
    t = load(t)
  }
  p = core.alloc_plain(48 + 8 * count)
  left = 86400 * BILLION
  if first != 0 {
    left = first - now()
    if left < 0 {
      left = 0
    }
  }
  store(p, left / BILLION)
  store(p + 8, left mod BILLION)
  if NATIVE == 0 {
    system(35, real(p), 0)
    return 0
  }
  count = 0
  t = heap.STACKS
  while t != 0 {
    if load(t + STATE) == WAITS and load(t + FILES) != 0 {
      mem_copy(p + 48 + 8 * count, load(t + FILES_AT), 8 * load(t + FILES))
      count += load(t + FILES)
    }
    t = load(t)
  }
  # No signal comes between the question whether there is one and the sleep.
  store(p + 16, -1)
  system(14, 0, real(p + 16), real(p + 24), 8)
  if core.SIGNALS == 0 {
    system(271, real(p + 48), count, real(p), real(p + 24), 8)
  }
  system(14, 2, real(p + 24), 0, 8)
  if core.SIGNALS != 0 {
    came = linux.take_signals(errors.room_for(errors.DEPTH))
    keep(came)
  }
}

# Signals that have come: the first thread is going to deal with them.
fn keep(came) {
  bit = shift_left(1, SIGNAL)
  if bit_and(came, bit) != 0 {
    came -= bit
  }
  if came != 0 {
    LEFT = bit_or(LEFT, came)
    if load(MAIN + STATE) == WAITS {
      wake(MAIN)
    }
  }
}

fn deal() {
  if NOW == MAIN and LEFT != 0 {
    came = LEFT
    LEFT = 0
    signals.deal_with(came)
  }
}

# This thread waits until somebody wakes it, until this time (if it is not 0),
# or until something can be done with these files. Whether somebody has woken
# it.
fn wait(until, files, places) {
  if NATIVE == 0 {
    if until == 0 and ALIVE == 1 {
      need_threads()
    }
  }
  t = NOW
  if load(t + WOKEN) == 0 {
    store(t + UNTIL, until)
    store(t + FILES, files)
    store(t + FILES_AT, places)
    store(t + STATE, WAITS)
    if until != 0 or files != 0 {
      SLEEPING += 1
    }
    go_to(next_one())
    if NOW == MAIN {
      deal()
    }
  }
  woken = load(NOW + WOKEN)
  store(NOW + WOKEN, 0)
  return woken
}

# ---------------------------------------------------------------- what the rest of the runtime calls

# time.sleep: so many billionths of a second.
fn sleep(n) {
  if n == 0 {
    look_at_sleepers()
    if FIRST != 0 {
      put_last(NOW)
      go_to(next_one())
      deal()
    }
    return 0
  }
  until = now() + n
  while true {
    wait(until, 0, 0)
    if now() >= until {
      return 0
    }
  }
}

# What the system's call `poll` says: whether something can be done with these
# files now, or in so many milliseconds (below 0: whenever that is).
fn poll(p, n, limit) {
  r = system(7, real(p), n, 0)
  if r != 0 or limit == 0 {
    return r
  }
  until = 0
  if limit > 0 {
    until = now() + limit * 1000000
  }
  while true {
    wait(until, n, p)
    r = system(7, real(p), n, 0)
    if r != 0 {
      return r
    }
    if until != 0 {
      if now() >= until {
        return 0
      }
    }
  }
}

# Signals have come, or a loop has gone round many times in a module: others
# may go on now. Returns the signals that this thread has to deal with.
fn turn(came) {
  mine = 0
  if NATIVE == 1 {
    mine = bit_and(came, shift_left(1, SIGNAL))
    keep(came)
  } else {
    time = now()
    if time - SINCE >= signals.INTERVAL * 1000 {
      SINCE = time
      mine = 1
    }
  }
  if signals.OFTEN != 0 {
    LOOKED += 1
    mine = 0
    if LOOKED mod signals.OFTEN == 0 {
      mine = 1
    }
  }
  if signals.HOLD == 0 and (mine != 0 or LEFT != 0) {
    look_at_sleepers()
    if NOW != MAIN and LEFT != 0 and load(MAIN + STATE) == GOES_ON {
      # The first thread is asked for: it is among those that want to go on.
      mine = 1
    }
    if FIRST != 0 and mine != 0 {
      put_last(NOW)
      go_to(next_one())
    }
  }
  came = 0
  if NOW == MAIN and BEFORE == 0 {
    came = LEFT
    LEFT = 0
  }
  return came
}

# ---------------------------------------------------------------- new threads

# The clock that lets others have their turn: signal 26 whenever the program
# has worked for 5 milliseconds, or never.
fn set_clock(is_on) {
  if NATIVE == 1 {
    p = core.alloc(32)
    mem_fill(p, 0, 32)
    if is_on {
      store(p, signals.INTERVAL / 1000000)
      store(p + 8, signals.INTERVAL mod 1000000)
      mem_copy(p + 16, p, 16)
    }
    system(38, 1, real(p), 0)
  }
}

# Whether there can be more than one thread. A module cannot do that alone: the
# host has to let it wait in one place and go on in another one.
fn can_start() {
  if NATIVE == 0 {
    return core.truth(host_change(-1, 0) == 1)
  }
  return kinds.TRUE
}

fn need_threads() {
  if NATIVE == 0 {
    if host_change(-1, 0) != 1 {
      errors.fail(kinds.NOT_IMPLEMENTED_ERROR, "threads need Node.js 25 or newer here, or the osumium command as a program of its own")
    }
  }
}

# Starts a thread that calls f, and lets it go on at once. Returns its number.
fn start(f, name) {
  prepare()
  need_threads()
  t = core.alloc(SIZE)
  mem_fill(t, 0, SIZE)
  store(t + DOES, f)
  store(t + NAME, name)
  store(t + KEPT + 72, kinds.MISSING)
  if NATIVE == 1 {
    room_for(t)
  } else {
    store(t + KEPT, core.alloc_plain(8 * DEEP + 512))
    heap.new_frames(t + STACK_NOW)
  }
  store(load(t + KEPT), 0)
  store(t + KEPT + 8, load(t + KEPT))
  store(t, heap.STACKS)
  heap.STACKS = t
  ALIVE += 1
  if ALIVE == 2 {
    if signals.TURN == 0 {
      signals.TURN = place_in_table(turn)
      signals.SLEEP = place_in_table(sleep)
      signals.POLL = place_in_table(poll)
      if NATIVE == 1 {
        linux.listen(SIGNAL)
      }
    }
    set_clock(true)
  }
  put_first(NOW)
  go_to(t)
  deal()
  return core.small(t)
}

# A stack for thread t, and what it finds there at first.
fn room_for(t) {
  size = FOR_FRAMES + linux.GUARD + ROOM
  region = UNUSED
  if region != 0 {
    UNUSED = load(region - real(0))
    MANY_UNUSED -= 1
  } else {
    region = system(9, 0, size, 3, 16418, -1, 0)
    if region < 0 {
      errors.fail(kinds.RUNTIME_ERROR, "can't start new thread")
    }
    system(10, region + FOR_FRAMES, linux.GUARD, 0)
  }
  store(t + REGION, region)
  store(t + REGION_SIZE, size)
  store(t + GUARD_AT, region + FOR_FRAMES)
  store(t + KEPT, region - real(0))
  # From its end on: six registers, and where it goes on.
  end = region + size - 64
  store(t + STACK_END, end + 64 - real(0))
  mem_fill(end - 48 - real(0), 0, 48)
  store(end - real(0), function_code(place_in_table(rt_thread)))
  store(t + STACK_NOW, end - 48)
}

# What a new thread does. In a module, the host calls this, and gets the
# number of the one that goes on when this one has ended.
fn rt_thread() {
  arrive()
  try {
    calls.call0(load(NOW + DOES))
  } catch e {
    begin.report(errors.caught(e, errors.FRAMES + 8))
  }
  t = NOW
  store(t + STATE, IS_OVER)
  before = 0
  s = heap.STACKS
  while s != t {
    before = s
    s = load(s)
  }
  if before == 0 {
    heap.STACKS = load(t)
  } else {
    store(before, load(t))
  }
  ALIVE -= 1
  if ALIVE == 1 {
    set_clock(false)
  }
  next = next_one()
  OVER = t
  take_out(next)
  if NATIVE == 1 {
    switch_stack(t + STACK_NOW, load(next + STACK_NOW))
    unreachable()
  }
  return next
}

# ---------------------------------------------------------------- the module _threads

fn me() {
  prepare()
  return core.small(NOW)
}

# Waits until somebody wakes this thread, but not longer than so many
# billionths of a second (below 0: for ever). Whether somebody has woken it.
fn pause(n) {
  prepare()
  n = system.number(n)
  until = 0
  if n >= 0 {
    until = now() + n
  }
  return core.truth(wait(until, 0, 0) != 0)
}

fn b_wake(t) {
  t = system.number(t)
  store(t + WOKEN, 1)
  wake(t)
  return kinds.NONE
}

fn set_name(t, name) {
  t = system.number(t)
  store(t + NAME, name)
  if t == NOW {
    making.THREAD_NAME = name
  }
  return kinds.NONE
}

fn stack_size() {
  return core.small(ASKED)
}

fn set_stack_size(n) {
  ASKED = system.number(n)
  if NATIVE == 1 {
    while UNUSED != 0 {
      region = UNUSED
      UNUSED = load(region - real(0))
      system(11, region, FOR_FRAMES + linux.GUARD + ROOM)
    }
    MANY_UNUSED = 0
  }
  # Osumium's functions need more than Python's own.
  ROOM = 67108864
  if ASKED > ROOM {
    ROOM = bit_and(ASKED + 65535, -65536)
  }
  return kinds.NONE
}

# What is called when the statements of the program have ended.
fn at_end(f) {
  prepare()
  begin.WAIT = f
  return kinds.NONE
}

fn report(e) {
  begin.report(e)
  return kinds.NONE
}
