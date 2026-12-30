# raw
# What the modules of ../library need that Python itself has no words for
# (the hidden module _osumium): functions that are made while the program runs,
# and the attributes of an object by a list of names.

import "../begin"
import "../../core"
import "../calls"
import "../errors"
import "../kinds"
import "../lists"
import "../signals"
import "../types"

# The values of these attributes: a tuple.
fn values_of(o, names) {
  n = load32(names + 4)
  t = errors.tuple(n)
  for i in 0..<n {
    store(t + 8 + 8 * i, types.get(o, load(names + 8 + 8 * i)))
  }
  return t
}

fn all_interned(names) {
  n = load32(names + 4)
  t = errors.tuple(n)
  for i in 0..<n {
    store(t + 8 + 8 * i, types.intern(load(names + 8 + 8 * i)))
  }
  return t
}

# The __init__ of a data class:
#   named_like  its name, its full name and its module
#   names       all parameters with self, then those only given by name
#   plain       how many of them are plain ones
#   given, more the values for the last plain ones, and those for the others,
#               with `nothing` for the ones that have to be given
#   fields      for each attribute its name, the number of its parameter or
#               -1, and the function that makes its value, or None
#   after       the numbers of the parameters for __post_init__, or None
#   frozen      whether the class lets nobody change attributes
#   made        the value that says that the function makes the attribute
fn data_init(args) {
  about = load(args + 8)
  names = all_interned(load(args + 16))
  plain = core.untag(load(args + 24))
  given = load(args + 32)
  more = load(args + 40)
  nothing = load(args + 48)
  count = load32(names + 4)
  info = core.alloc(calls.INFO_SIZE)
  mem_fill(info, 0, calls.INFO_SIZE)
  store32(info + 36, place_in_table(init))
  store(info + 40, load(about + 8))
  store(info + 48, load(about + 16))
  store(info + 112, load(about + 24))
  store32(info + 56, plain - load32(given + 4))
  store32(info + 60, plain)
  store32(info + 64, count - plain)
  store32(info + 76, count)
  store(info + 80, names)
  store(info + 88, kinds.NONE)
  store(info + 104, names)
  f = core.alloc(48)
  mem_fill(f, 0, 48)
  store32(f, kinds.FUNCTION)
  store32(f + 4, 1)
  store(f + 8, info)
  if load32(given + 4) > 0 {
    store(f + 16, given)
  }
  if count > plain {
    values = errors.tuple(count - plain)
    for i in 0..<count - plain {
      v = load(more + 8 + 8 * i)
      if v == nothing {
        v = kinds.MISSING
      }
      store(values + 8 + 8 * i, v)
    }
    store(f + 24, values)
  }
  plan = errors.tuple(4)
  mem_copy(plan + 8, args + 56, 32)
  store(f + 40, plan)
  return f
}

fn init(slots) {
  plan = load(core.SELF + 40)
  o = load(slots)
  fields = load(plan + 8)
  after = load(plan + 16)
  frozen = load(plan + 24) == kinds.TRUE
  made = load(plan + 32)
  for i in 0..<load32(fields + 4) {
    x = load(fields + 8 + 8 * i)
    place = core.untag(load(x + 16))
    v = made
    if place >= 0 {
      v = load(slots + 8 * place)
    }
    if v == made {
      v = calls.call0(load(x + 24))
    }
    if frozen {
      types.usual_set(o, load(x + 8), v)
    } else {
      types.set(o, load(x + 8), v)
    }
  }
  if after != kinds.NONE {
    n = load32(after + 4)
    t = errors.tuple(n)
    for i in 0..<n {
      store(t + 8 + 8 * i, load(slots + 8 * core.untag(load(after + 8 + 8 * i))))
    }
    calls.call_all(types.get(o, "__post_init__"), t, 0)
  }
  return kinds.NONE
}

# Variables of library modules that are others in each thread: a list of tuples
# of two functions, or 0. The first one sets such a variable and returns what
# it was, and the second one makes what a new thread has there.
var EACH = 0

fn each_thread(swap, make) {
  if EACH == 0 {
    EACH = lists.new(4)
  }
  core.lpush(EACH, errors.tuple2(swap, make))
  return kinds.NONE
}

# The number and the name of the thread that runs (threads.os), or 0.
var THREAD = 0
var THREAD_NAME = 0

fn thread() {
  if THREAD_NAME == 0 {
    return errors.tuple2(core.small(1), "MainThread")
  }
  return errors.tuple2(core.small(THREAD), THREAD_NAME)
}

# Until `let_go`, no other thread goes on unless this one waits.
fn hold() {
  signals.HOLD = signals.HOLD + 1
  return kinds.NONE
}

fn let_go() {
  signals.HOLD = signals.HOLD - 1
  return kinds.NONE
}

# What is called at the end of the program: a list of tuples (function,
# arguments, dict with names).
fn at_end(functions) {
  begin.AT_END = functions
  return kinds.NONE
}
