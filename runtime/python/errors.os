# raw
# Exceptions of programs written in Python.
#
# An exception is an instance (types.os) that has a record besides its
# attributes:
#
#   +4   1: its context is not shown (raise … from …)
#   +8   args, a tuple
#   +16  the traceback, or 0: +4 a place in the program, +8 the next one,
#        nearer to where it was raised, +16 what is known about the function
#   +24  __cause__, +32 __context__ (0: none), +40 __notes__ (0, or a list)
#   +48  what some kinds have more: value, code, errno …
#   +56  strerror, name …, +64 filename, obj, path …, +72 filename2
#        A SyntaxError has the place of the mistake there: a tuple with the
#        file, the line, the column, the text, the last line and column, and
#        print_file_and_line.
#
# What a function was doing when something was raised is in the frames: a
# record of 8 bytes for each function that runs, with the address of what is
# known about it and the number of the place in it that runs now.

import "../core"
import "arith"
import "calls"
import "dicts"
import "kinds"
import "lists"
import "show"
import "signals"
import "texts"
import "types"

let RECORD_SIZE = 80
# How many functions may be running, and room for how many.
let USUAL_DEPTH = 1000
let MOST_DEPTH = 1000000

# The record of the function that runs. The end of those that may be used is
# core.ROOM_FOR_CALLS.
var FRAMES = 0
var FRAME = 0
var DEPTH = 0
# A thread may have less room than the program itself (modules/threads.os).
var DEEPEST = 1000000
# The exception that an except or finally block is dealing with, or 0.
var HANDLING = 0

fn begin() {
  # Memory that is not used costs nothing.
  FRAMES = core.alloc_plain(8 * MOST_DEPTH + 512)
  FRAME = FRAMES
  store(FRAMES, 0)
  allow(USUAL_DEPTH)
}

fn allow(n) {
  if n > MOST_DEPTH {
    n = MOST_DEPTH
  }
  DEPTH = n
  core.ROOM_FOR_CALLS = room_for(n)
}

fn room_for(n) {
  if n > DEEPEST {
    n = DEEPEST
  }
  return FRAMES + 8 * n + 16
}

# A function was called too deeply, or a signal has come. There is a little
# more room for the functions that deal with it.
fn too_deep() {
  if NATIVE == 1 {
    if core.ROOM_FOR_CALLS == 0 {
      signals.look()
      return 0
    }
  }
  FRAME -= 8
  fail(kinds.RECURSION_ERROR, "maximum recursion depth exceeded")
}

# ---------------------------------------------------------------- small tuples

fn tuple(n) {
  t = core.alloc(8 + 8 * n)
  store32(t, kinds.TUPLE)
  store32(t + 4, n)
  return t
}

fn tuple1(a) {
  t = core.alloc(16)
  store(t, kinds.TUPLE + 4294967296)
  store(t + 8, a)
  return t
}

fn tuple2(a, b) {
  t = core.alloc(24)
  store(t, kinds.TUPLE + 2 * 4294967296)
  store(t + 8, a)
  store(t + 16, b)
  return t
}

# ---------------------------------------------------------------- raising

# An exception of one of the built-in types (kinds.os) with these args.
fn make(type, args) {
  return of_type(types.at(type), args)
}

fn of_type(t, args) {
  e = types.instance(t)
  store(e + 24, record(args))
  return e
}

fn record(args) {
  r = core.alloc(RECORD_SIZE)
  mem_fill(r, 0, RECORD_SIZE)
  store32(r, kinds.RECORD)
  store(r + 8, args)
  return r
}

fn record_of(e) {
  return load(e + 24)
}

fn is_error(v) {
  if bit_and(v, 3) != 0 or below(v, 8) {
    return false
  }
  if load32(v) != kinds.INSTANCE {
    return false
  }
  r = load(v + 24)
  # Instances of classes made from int or float have a number there.
  if r == 0 or bit_and(r, 3) != 0 {
    return false
  }
  return load32(r) == kinds.RECORD
}

# Raises an exception. What is being dealt with now becomes its context.
fn raise(e) {
  h = HANDLING
  if h != 0 and h != e {
    # No exception may be its own context, however far away.
    x = h
    while x != 0 {
      next = load(record_of(x) + 32)
      if next == e {
        store(record_of(x) + 32, 0)
        next = 0
      }
      x = next
    }
    store(record_of(e) + 32, h)
  }
  throw e
}

fn fail(type, text) {
  raise(make(type, tuple1(text)))
}

# The same with a text made of three parts, or of five.
fn fail3(type, a, b, c) {
  sb = core.sb_new()
  texts.add(sb, a)
  texts.add(sb, b)
  texts.add(sb, c)
  fail(type, texts.done(sb))
}

fn fail5(type, a, b, c, d, e) {
  sb = core.sb_new()
  texts.add(sb, a)
  texts.add(sb, b)
  texts.add(sb, c)
  texts.add(sb, d)
  texts.add(sb, e)
  fail(type, texts.done(sb))
}

fn type_error(text) {
  fail(kinds.TYPE_ERROR, text)
}

fn value_error(text) {
  fail(kinds.VALUE_ERROR, text)
}

# "object of type 'int' has no len()": with the type of v in the middle.
fn fail_for(a, v, b) {
  fail3(kinds.TYPE_ERROR, a, types.name_of(v), b)
}

# The statement raise: a value that has to be an exception or its type.
fn raise_value(v) {
  raise(as_error(v, "exceptions must derive from BaseException"))
}

fn as_error(v, text) {
  if is_error(v) {
    return v
  }
  if types.is_type(v) {
    if types.is_part_of(v, types.at(kinds.BASE_EXCEPTION)) {
      e = calls.call0(v)
      if not is_error(e) {
        sb = core.sb_new()
        texts.add(sb, "calling ")
        texts.add(sb, show.repr(v))
        texts.add(sb, " should have returned an instance of BaseException, not ")
        texts.add(sb, show.repr(types.of(e)))
        type_error(texts.done(sb))
      }
      return e
    }
  }
  type_error(text)
}

# raise v from cause
fn raise_from(v, cause) {
  e = as_error(v, "exceptions must derive from BaseException")
  r = record_of(e)
  store32(r + 4, 1)
  if cause == kinds.NONE {
    store(r + 24, 0)
  } else {
    store(r + 24, as_error(cause, "exception causes must derive from BaseException"))
  }
  raise(e)
}

# raise without anything
fn raise_again() {
  if HANDLING == 0 {
    fail(kinds.RUNTIME_ERROR, "No active exception to reraise")
  }
  # This function has its place in the traceback already.
  FRAME -= 8
  throw HANDLING
}

# ---------------------------------------------------------------- catching

# An exception has come to the function whose record is `frame`: the
# functions between it and the one that has raised it are over, and are
# noted in the traceback.
fn caught(e, frame) {
  r = record_of(e)
  t = load(r + 16)
  p = FRAME
  while p >= frame {
    if load(p) != 0 {
      t = trace(load32(p), load32(p + 4), t)
    }
    p -= 8
  }
  FRAME = frame
  store(r + 16, t)
  return e
}

fn trace(info, place, next) {
  t = core.alloc(24)
  store32(t, kinds.TRACEBACK)
  store32(t + 4, place)
  store(t + 8, next)
  store(t + 16, info)
  return t
}

# No except block wanted it: it goes on to the function that has called this
# one.
fn go_on(e, frame) {
  FRAME = frame - 8
  throw e
}

# After something was caught in this runtime: the functions that were
# running when it was raised are over, and what they were dealing with too.
fn back_to(frame, handling) {
  FRAME = frame
  HANDLING = handling
}

fn handle(e) {
  HANDLING = e
}

# Whether an except block for this type (or these types) takes e.
fn fits(e, type) {
  if types.is_type(type) {
    if not types.is_part_of(type, types.at(kinds.BASE_EXCEPTION)) {
      fail_not_errors()
    }
    return types.is_part_of(types.of(e), type)
  }
  if bit_and(type, 3) == 0 and below(8, type) {
    if load32(type) == kinds.TUPLE {
      n = load32(type + 4)
      for i in 0..<n {
        x = load(type + 8 + 8 * i)
        ok = false
        if types.is_type(x) {
          ok = types.is_part_of(x, types.at(kinds.BASE_EXCEPTION))
        }
        if not ok {
          fail_not_errors()
        }
      }
      for i in 0..<n {
        if types.is_part_of(types.of(e), load(type + 8 + 8 * i)) {
          return true
        }
      }
      return false
    }
  }
  fail_not_errors()
}

fn fail_not_errors() {
  type_error("catching classes that do not inherit from BaseException is not allowed")
}

# Whether e is an exception of this built-in type.
fn is_a(e, type) {
  return types.is_part_of(types.of(e), types.at(type))
}

# ---------------------------------------------------------------- what is raised often

fn unbound_local(name) {
  sb = core.sb_new()
  texts.add(sb, "cannot access local variable '")
  texts.add(sb, name)
  texts.add(sb, "' where it is not associated with a value")
  raise(make(kinds.UNBOUND_LOCAL_ERROR, tuple1(texts.done(sb))))
}

fn unbound_free(name) {
  sb = core.sb_new()
  texts.add(sb, "cannot access free variable '")
  texts.add(sb, name)
  texts.add(sb, "' where it is not associated with a value in enclosing scope")
  e = make(kinds.NAME_ERROR, tuple1(texts.done(sb)))
  store(record_of(e) + 56, name)
  raise(e)
}

fn no_name(name) {
  sb = core.sb_new()
  texts.add(sb, "name '")
  texts.add(sb, name)
  texts.add(sb, "' is not defined")
  e = make(kinds.NAME_ERROR, tuple1(texts.done(sb)))
  store(record_of(e) + 56, name)
  raise(e)
}

# The dict of the module builtins, when the program may put other things into
# it (the compiler sets this).
var BUILTINS = 0

# A name that no statement of the file gives a value, where other code may
# have put it into the dict of the file or into that of the built-in names.
fn other_name(dict, name) {
  v = dicts.get_name(dict, name)
  if v == kinds.MISSING and BUILTINS != 0 {
    v = dicts.get_name(BUILTINS, name)
  }
  if v == kinds.MISSING {
    no_name(name)
  }
  return v
}

# assert, with its message or MISSING.
fn not_so(message) {
  args = tuple(0)
  if message != kinds.MISSING {
    args = tuple1(message)
  }
  raise(make(kinds.ASSERTION_ERROR, args))
}

# ---------------------------------------------------------------- making one

# What BaseException.__new__ does, for all kinds: the args are kept, and
# some kinds have names for them.
fn prepare(e, args) {
  r = record(args)
  store(e + 24, r)
  store(r + 48, kinds.NONE)
  store(r + 56, kinds.NONE)
  store(r + 64, kinds.NONE)
  store(r + 72, kinds.NONE)
  named(e, args)
  return e
}

# Gives the names their values: what __init__ of these kinds does.
fn named(e, args) {
  r = record_of(e)
  n = load32(args + 4)
  t = types.of(e)
  if types.is_part_of(t, types.at(kinds.OS_ERROR)) {
    if n >= 2 and n <= 5 {
      store(r + 48, load(args + 8))
      store(r + 56, load(args + 16))
      if n >= 3 {
        store(r + 64, load(args + 24))
      }
      if n == 5 {
        store(r + 72, load(args + 40))
      }
      if n >= 3 {
        # The file is not one of the args.
        store(r + 8, tuple2(load(args + 8), load(args + 16)))
      }
    }
  } else if types.is_part_of(t, types.at(kinds.STOP_ITERATION)) or types.is_part_of(t, types.at(kinds.STOP_ASYNC_ITERATION)) {
    if n > 0 {
      store(r + 48, load(args + 8))
    }
  } else if types.is_part_of(t, types.at(kinds.SYSTEM_EXIT)) {
    if n == 1 {
      store(r + 48, load(args + 8))
    } else if n > 1 {
      store(r + 48, args)
    }
  } else if types.is_part_of(t, types.at(kinds.SYNTAX_ERROR)) {
    if n > 0 {
      store(r + 48, load(args + 8))
    }
    place = tuple(7)
    for i in 0..<7 {
      store(place + 8 + 8 * i, kinds.NONE)
    }
    if n == 2 {
      parts = lists.to_tuple(load(args + 16))
      many = load32(parts + 4)
      if many < 4 or many > 6 {
        most = "most 6"
        if many < 4 {
          most = "least 4"
        }
        fail5(kinds.TYPE_ERROR, "function takes at ", most, " arguments (", show.text(core.small(many)), " given)")
      }
      if many == 5 {
        type_error("end_offset must be provided when end_lineno is provided")
      }
      mem_copy(place + 8, parts + 8, 8 * many)
    }
    store(r + 56, place)
  }
}

# StopIteration with the value that a generator has returned.
fn stop_iteration(v) {
  args = 0
  if v == kinds.NONE {
    args = tuple(0)
  } else {
    args = tuple1(v)
  }
  e = make(kinds.STOP_ITERATION, args)
  store(record_of(e) + 48, v)
  raise(e)
}

# ---------------------------------------------------------------- errors of the system

# The type for a number of the system.
fn type_of_number(n) {
  if n == 2 {
    return kinds.FILE_NOT_FOUND_ERROR
  }
  if n == 1 or n == 13 {
    return kinds.PERMISSION_ERROR
  }
  if n == 17 {
    return kinds.FILE_EXISTS_ERROR
  }
  if n == 20 {
    return kinds.NOT_A_DIRECTORY_ERROR
  }
  if n == 21 {
    return kinds.IS_A_DIRECTORY_ERROR
  }
  if n == 11 or n == 114 or n == 115 {
    return kinds.BLOCKING_IO_ERROR
  }
  if n == 32 or n == 108 {
    return kinds.BROKEN_PIPE_ERROR
  }
  if n == 10 {
    return kinds.CHILD_PROCESS_ERROR
  }
  if n == 103 {
    return kinds.CONNECTION_ABORTED_ERROR
  }
  if n == 111 {
    return kinds.CONNECTION_REFUSED_ERROR
  }
  if n == 104 {
    return kinds.CONNECTION_RESET_ERROR
  }
  if n == 4 {
    return kinds.INTERRUPTED_ERROR
  }
  if n == 3 {
    return kinds.PROCESS_LOOKUP_ERROR
  }
  if n == 110 {
    return kinds.TIMEOUT_ERROR
  }
  return kinds.OS_ERROR
}

# import of something that there is not
fn no_module(name) {
  sb = core.sb_new()
  texts.add(sb, "No module named ")
  texts.add(sb, show.repr(name))
  e = make(kinds.MODULE_NOT_FOUND_ERROR, tuple1(texts.done(sb)))
  store(record_of(e) + 56, name)
  raise(e)
}
