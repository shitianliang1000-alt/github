# raw
# What eval needs of the runtime: functions that are made while a program
# runs, and the steps of its expressions in tracebacks.

import "../../core"
import "../calls"
import "../dicts"
import "../errors"
import "../kinds"
import "../ops"
import "../texts"
import "../trace"

# A record like those that the compiler makes (calls.os), with one for the
# file behind it (trace.os). `shape` is a tuple:
#
#   its name, its name with those of what is around it, the names of its
#   parameters (a tuple), how many can not be given by name, how many plain
#   ones there are, how many are only given by name, 1 for *args and 2 for
#   **kwargs, the line, the path of the file
#
# `variables` is the dict of the variables of the file, `names` those of the
# expression, and `usual` whether it can use the built-in names.
fn record(shape, variables, names, usual) {
  info = core.alloc(calls.INFO_SIZE + 32)
  mem_fill(info, 0, calls.INFO_SIZE + 32)
  parts = shape + 8
  all = load(parts + 16)
  plain = core.untag(load(parts + 32))
  store32(info + 36, place_in_table(run))
  store(info + 40, load(parts))
  store(info + 48, load(parts + 8))
  store32(info + 60, plain)
  store32(info + 64, core.untag(load(parts + 40)))
  store32(info + 68, core.untag(load(parts + 48)) + calls.MADE)
  store32(info + 72, core.untag(load(parts + 24)))
  store32(info + 76, load32(all + 4))
  store(info + 80, all)
  store32(info + 96, core.untag(load(parts + 56)))
  store(info + 104, names)
  module = dicts.get_name(variables, "__name__")
  if module == kinds.MISSING {
    module = "builtins"
  }
  store(info + 112, module)
  store(info + 120, load(parts + 64))
  store(info + 128, 1)
  store(info + 136, core.untag(usual))
  store(info + 144, variables)
  return info
}

# An exception goes through an expression that eval has read.
fn add(e, shape, line, variables, names, usual) {
  r = errors.record_of(e)
  store(r + 16, errors.trace(record(shape, variables, names, usual), core.untag(line), load(r + 16)))
  return kinds.NONE
}

# A generator is one that eval has made.
fn as_generator(g, shape, variables) {
  store(g + 40, record(shape, variables, load(shape + 24), 3))
  return g
}

# A function with the parameters of `shape`. `body` gets a tuple with the
# values of all, `values` are the usual ones of the last plain parameters (a
# tuple) and `named` those of parameters that are only given by name (a dict).
fn new(body, shape, values, named, variables) {
  info = record(shape, variables, load(shape + 24), 3)
  given = load32(values + 4)
  store32(info + 56, load32(info + 60) - given)
  if given == 0 {
    values = 0
  }
  n = load32(info + 64)
  own = 0
  if n > 0 {
    own = errors.tuple(n)
    names = load(info + 80) + 8 + 8 * load32(info + 60)
    for i in 0..<n {
      store(own + 8 + 8 * i, dicts.get_name(named, load(names + 8 * i)))
    }
  }
  f = calls.new(info, 1, values, own)
  # The body is no variable of a function around it.
  store32(f + 4, 0)
  store(f + 40, body)
  return f
}

fn run(slots) {
  f = core.SELF
  n = load32(load(f + 8) + 76)
  t = errors.tuple(n)
  mem_copy(t + 8, slots, 8 * n)
  return calls.call1(load(f + 40), t)
}
