# raw
# The with statement of Python.

import "arith"
import "calls"
import "errors"
import "kinds"
import "ops"
import "texts"
import "types"

# What the code calls at the end: __exit__ of the object that enter() got
# last, a method that has the object with it.
var EXIT = 0

# The start of `with v`: what __enter__ returns.
fn enter(v) {
  t = types.of(v)
  start = types.find(t, "__enter__")
  exit = types.find(t, "__exit__")
  if start == kinds.MISSING or exit == kinds.MISSING {
    more = ""
    if start != kinds.MISSING {
      more = " (missed __exit__ method)"
    }
    errors.fail5(kinds.TYPE_ERROR, "'", types.name_of(v), "' object does not support the context manager protocol", more, "")
  }
  exit = types.bind(exit, v, t)
  r = calls.call0(types.bind(start, v, t))
  EXIT = exit
  return r
}

# The end when nothing was raised.
fn leave(exit) {
  return calls.call3(exit, kinds.NONE, kinds.NONE, kinds.NONE)
}

# The end after the exception e: whether __exit__ says that it is dealt with.
fn leave_with(exit, e) {
  trace = load(errors.record_of(e) + 16)
  if trace == 0 {
    trace = kinds.NONE
  }
  return ops.truth(calls.call3(exit, types.of(e), e, trace))
}
