# raw
# async and await of Python: what async for and async with go through, the
# steps of asynchronous generators, and what is said about a coroutine that
# nobody waits for.

import "../core"
import "calls"
import "contexts"
import "errors"
import "files"
import "kinds"
import "loops"
import "ops"
import "texts"
import "trace"
import "types"

# ---------------------------------------------------------------- async for

fn is_steps(v) {
  if bit_and(v, 7) != 0 or not below(8, v) {
    return false
  }
  return load32(v) == kinds.WAITING and load32(v + 4) == kinds.ASYNC_GENERATOR_TYPE
}

# The start of `async for x in v`.
fn aiter(v) {
  if is_steps(v) {
    return v
  }
  f = types.special(v, "__aiter__")
  if f == kinds.MISSING {
    errors.fail3(kinds.TYPE_ERROR, "'async for' requires an object with __aiter__ method, got ", types.name_of(v), "")
  }
  it = ops.call_own0(f, v)
  if not is_steps(it) and types.special(it, "__anext__") == kinds.MISSING {
    errors.fail3(kinds.TYPE_ERROR, "'async for' received an object from __aiter__ that does not implement __anext__: ", types.name_of(it), "")
  }
  return it
}

# What a round of async for waits for; MISSING when there is nothing more.
fn of_anext(it) {
  if is_steps(it) {
    return step_of(it, kinds.NONE, SEND)
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  w = kinds.MISSING
  try {
    w = ops.call_own0(types.special(it, "__anext__"), it)
  } catch e {
    if not errors.is_a(e, kinds.STOP_ASYNC_ITERATION) {
      throw e
    }
    errors.back_to(frame, handling)
    return kinds.MISSING
  }
  if not loops.can_wait_for(w) {
    errors.fail3(kinds.TYPE_ERROR, "'async for' received an invalid object from __anext__: ", types.name_of(w), "")
  }
  return loops.of_await(w)
}

# As loops.pass_on, for what of_anext has given: RESULT is MISSING when the
# loop is over.
fn pass_on_next(g, w) {
  if w == kinds.MISSING {
    loops.RESULT = kinds.MISSING
    return kinds.MISSING
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  try {
    return loops.pass_on(g, w)
  } catch e {
    if not errors.is_a(e, kinds.STOP_ASYNC_ITERATION) {
      throw e
    }
    errors.back_to(frame, handling)
    loops.RESULT = kinds.MISSING
  }
  return kinds.MISSING
}

# ---------------------------------------------------------------- asynchronous generators

# What a step does first.
let SEND = 0
let THROW = 1
let CLOSE = 2

# What __anext__, asend, athrow and aclose give: something to wait for, which
# lets the generator g go on to its next yield. It is a generator without a
# function of the program: its variables are g, what is sent or thrown first,
# and which of the above it is.
fn step_of(g, v, how) {
  steps = place_in_table(one_step)
  loops.steps_are(steps)
  w = loops.generator(kinds.COROUTINE_TYPE, steps, load(g + 40), 3)
  store(w + 64, g)
  store(w + 72, v)
  store(w + 80, how)
  return w
}

fn one_step(w) {
  g = load(w + 64)
  how = load(w + 80)
  v = load(w + 24)
  error = load(w + 32)
  store(w + 32, 0)
  if load(w + 16) == 0 {
    v = load(w + 72)
    if how != SEND {
      error = v
      v = kinds.NONE
    }
  }
  store(w + 16, -2)
  if how == CLOSE {
    return last_step(w, g, v, error)
  }
  r = loops.resume(g, v, error)
  if r == loops.GIVEN {
    return loops.finish(w, loops.RESULT)
  }
  if r == kinds.MISSING {
    errors.raise(errors.make(kinds.STOP_ASYNC_ITERATION, errors.tuple(0)))
  }
  store(w + 16, 1)
  return r
}

fn last_step(w, g, v, error) {
  if load(g + 16) == -1 {
    return loops.finish(w, kinds.NONE)
  }
  if load(g + 16) == 0 {
    store(g + 16, -1)
    return loops.finish(w, kinds.NONE)
  }
  frame = errors.FRAME
  handling = errors.HANDLING
  r = kinds.MISSING
  try {
    r = loops.resume(g, v, error)
  } catch e {
    if not errors.is_a(e, kinds.GENERATOR_EXIT) and not errors.is_a(e, kinds.STOP_ASYNC_ITERATION) {
      throw e
    }
    errors.back_to(frame, handling)
  }
  if r == loops.GIVEN {
    errors.fail(kinds.RUNTIME_ERROR, "async generator ignored GeneratorExit")
  }
  if r == kinds.MISSING {
    return loops.finish(w, kinds.NONE)
  }
  store(w + 16, 1)
  return r
}

fn m_anext(g) {
  return step_of(g, kinds.NONE, SEND)
}

fn m_asend(g, v) {
  return step_of(g, v, SEND)
}

fn m_athrow(g, type, v, back) {
  return step_of(g, loops.to_throw(type, v), THROW)
}

fn m_aclose(g) {
  return step_of(g, errors.make(kinds.GENERATOR_EXIT, errors.tuple(0)), CLOSE)
}

# ---------------------------------------------------------------- aiter and anext

fn b_aiter(v) {
  if is_steps(v) {
    return v
  }
  f = types.special(v, "__aiter__")
  if f == kinds.MISSING {
    errors.fail_for("'", v, "' object is not an async iterable")
  }
  it = ops.call_own0(f, v)
  if not is_steps(it) and types.special(it, "__anext__") == kinds.MISSING {
    errors.fail3(kinds.TYPE_ERROR, "aiter() returned not an async iterator of type '", types.name_of(it), "'")
  }
  return it
}

fn b_anext(it, usual) {
  w = kinds.MISSING
  if is_steps(it) {
    w = step_of(it, kinds.NONE, SEND)
  } else {
    f = types.special(it, "__anext__")
    if f == kinds.MISSING {
      errors.fail_for("'", it, "' object is not an async iterator")
    }
    w = ops.call_own0(f, it)
  }
  if usual == kinds.MISSING {
    return w
  }
  o = loops.generator(kinds.COROUTINE_TYPE, place_in_table(or_usual), load(loops.of_await(w) + 40), 2)
  store(o + 64, loops.of_await(w))
  store(o + 72, usual)
  return o
}

# The steps of anext(it, usual).
fn or_usual(o) {
  r = pass_on_next(o, load(o + 64))
  if r != kinds.MISSING {
    store(o + 16, 1)
    return r
  }
  if loops.RESULT == kinds.MISSING {
    return loops.finish(o, load(o + 72))
  }
  return loops.finish(o, loops.RESULT)
}

# ---------------------------------------------------------------- async with

# The start of `async with v`: what __aenter__ gives, to be waited for.
# contexts.EXIT is then __aexit__ of v.
fn enter(v) {
  t = types.of(v)
  start = types.find(t, "__aenter__")
  exit = types.find(t, "__aexit__")
  if start == kinds.MISSING or exit == kinds.MISSING {
    more = ""
    if start != kinds.MISSING {
      more = " (missed __aexit__ method)"
    }
    errors.fail5(kinds.TYPE_ERROR, "'", types.name_of(v), "' object does not support the asynchronous context manager protocol", more, "")
  }
  exit = types.bind(exit, v, t)
  r = for_with(calls.call0(types.bind(start, v, t)), "__aenter__")
  contexts.EXIT = exit
  return r
}

fn for_with(v, name) {
  if not loops.can_wait_for(v) {
    errors.fail5(kinds.TYPE_ERROR, "'async with' received an object from ", name, " that does not implement __await__: ", types.name_of(v), "")
  }
  return v
}

fn exit_of() {
  return contexts.EXIT
}

# The end when nothing was raised, and after the exception that is dealt with
# now: what __aexit__ gives, to be waited for.
fn leave(exit) {
  return for_with(contexts.leave(exit), "__aexit__")
}

fn leave_with(exit) {
  e = errors.HANDLING
  back = load(errors.record_of(e) + 16)
  if back == 0 {
    back = kinds.NONE
  }
  return for_with(calls.call3(exit, types.of(e), e, back), "__aexit__")
}

# ---------------------------------------------------------------- forgotten

# What a call of a function with `async` gives: as loops.generator, and in the
# list of those that have not started.
fn coroutine(type, place, info, n) {
  g = loops.generator(type, place, info, n)
  store(g + 32, load(errors.FRAME))
  store(g + 56, loops.NOT_STARTED)
  if loops.NOT_STARTED != 0 {
    store(loops.NOT_STARTED + 48, g)
  } else {
    loops.TELL = place_in_table(tell)
  }
  loops.NOT_STARTED = g
  return g
}

# A statement that is only a call has the value v, which nobody wants. When
# it is a coroutine, `await` is missing there.
fn dropped(v) {
  if bit_and(v, 7) != 0 or not below(8, v) {
    return kinds.NONE
  }
  if load32(v) == kinds.WAITING and load32(v + 4) == kinds.COROUTINE_TYPE and load(v + 16) == 0 and load(v + 32) != 0 {
    warn(v)
    loops.starts(v)
  }
  return kinds.NONE
}

# At the end of the program: what was made and never waited for.
fn tell(nothing) {
  g = loops.NOT_STARTED
  while g != 0 and load(g + 56) != 0 {
    g = load(g + 56)
  }
  while g != 0 {
    warn(g)
    g = load(g + 48)
  }
  return 0
}

fn warn(g) {
  sb = core.sb_new()
  texts.add(sb, "RuntimeWarning: coroutine '")
  texts.add(sb, load(load(g + 40) + 48))
  texts.add(sb, "' was never awaited")
  t = trace.warning(load32(g + 32), load32(g + 36), texts.done(sb))
  core.out_flush()
  files.write_text(files.STDERR, texts.join2(t, "RuntimeWarning: Enable tracemalloc to get the object allocation traceback\n"))
}
