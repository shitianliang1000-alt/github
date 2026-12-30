# raw
# How a program written in Python starts and ends.

import "../core"
import "../linux"
import "arith"
import "calls"
import "dicts"
import "errors"
import "files"
import "kinds"
import "loops"
import "ops"
import "show"
import "signals"
import "texts"
import "trace"
import "types"

# What the program wants to be called at the end, or 0: a list of tuples
# (function, arguments, dict with names).
var AT_END = 0
# With threads: what waits for them when the statements have ended, or 0.
var WAIT = 0
# Whether somebody has pressed Ctrl+C, and nothing has dealt with it.
var INTERRUPTED = 0

fn begin() {
  core.rt_start()
  errors.begin()
  types.begin()
  files.begin()
  signals.begin()
}

# Runs the code of the main file, whose place in the table this is.
fn run(place) {
  code = 0
  try {
    call_table(place)
  } catch e {
    code = code_after(e)
  }
  leave(code)
}

# The exit code after an exception that nothing has dealt with. What it says
# goes to standard error.
fn code_after(e) {
  errors.caught(e, errors.FRAMES + 8)
  if errors.is_a(e, kinds.SYSTEM_EXIT) {
    return code_of(load(errors.record_of(e) + 48))
  }
  report(e)
  if errors.is_a(e, kinds.KEYBOARD_INTERRUPT) {
    INTERRUPTED = 1
    return 130
  }
  return 1
}

fn report(e) {
  core.out_flush()
  t = 0
  try {
    t = shown(e)
  } catch x {
    t = texts.join2(load(types.of(e) + 8), "\n")
  }
  files.write_text(files.STDERR, t)
}

fn shown(e) {
  return texts.join2(trace.text_of(e), trace.explanation_of(e))
}

# What sys.exit was given.
fn code_of(v) {
  if v == kinds.NONE {
    return 0
  }
  n = arith.whole(types.inside(v))
  if n != kinds.MISSING {
    return bit_and(core.plain_whole(n), 255)
  }
  core.out_flush()
  files.write_text(files.STDERR, texts.join2(show.text(v), "\n"))
  return 1
}

fn leave(code) {
  if WAIT != 0 {
    try {
      calls.call0(WAIT)
    } catch e {
      report(errors.caught(e, errors.FRAMES + 8))
    }
  }
  while AT_END != 0 {
    n = load32(AT_END + 4)
    if n == 0 {
      break
    }
    store32(AT_END + 4, n - 1)
    f = load(load(AT_END + 16) + 8 * (n - 1))
    try {
      calls.call_all(load(f + 8), load(f + 16), load(f + 24))
    } catch e {
      core.out_flush()
      t = texts.join2("Exception ignored in atexit callback ", show.repr(load(f + 8)))
      files.write_text(files.STDERR, texts.join2(t, ":\n"))
      report(errors.caught(e, errors.FRAMES + 8))
    }
  }
  if loops.TELL != 0 {
    call_table(loops.TELL, 0)
  }
  end_quickly(code)
}

# Without anything else that the program has asked for.
fn end_quickly(code) {
  try {
    files.flush_all()
    if files.STDOUT != files.OUTPUT and types.kind(files.STDOUT) == kinds.FILE {
      files.flush(files.STDOUT)
    }
  } catch e {
    code = 120
  }
  core.out_flush()
  if NATIVE == 1 {
    if INTERRUPTED == 1 {
      # The shell wants to know that it was that.
      linux.set_answer(2, 0)
      system(62, system(39), 2)
    }
  }
  host_exit(code)
}
