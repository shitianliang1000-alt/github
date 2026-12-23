# raw
# signal.h: a program can say what to do at a signal, and raise one.
# Signals that come from outside do what they do without that.

import "../core"
import "start"

let MOST = 65
var ACTIONS = 0

fn c_signal(n, f) {
  if n < 1 or n >= MOST {
    store32(start.ERRNO, 22)
    return -1
  }
  if ACTIONS == 0 {
    ACTIONS = core.alloc(8 * MOST)
    mem_fill(ACTIONS, 0, 8 * MOST)
  }
  before = load(ACTIONS + 8 * n)
  store(ACTIONS + 8 * n, f)
  return before
}

fn c_raise(n) {
  f = 0
  if ACTIONS != 0 and n > 0 and n < MOST {
    f = load(ACTIONS + 8 * n)
  }
  # 0 is SIG_DFL, and 1 is SIG_IGN.
  if f == 1 {
    return 0
  }
  if f == 0 {
    if n == 17 or n == 18 or n == 23 or n == 28 {
      return 0
    }
    core.out_flush()
    host_exit(128 + n)
  }
  call_table(f, n)
  return 0
}

fn c_kill(pid, n) {
  if pid == system(39) {
    return c_raise(n)
  }
  result = system(62, pid, n)
  if result < 0 {
    store32(start.ERRNO, 0 - result)
    return -1
  }
  return 0
}

fn c_strsignal(n) {
  if n == 1 {
    return start.c_text("Hangup")
  }
  if n == 2 {
    return start.c_text("Interrupt")
  }
  if n == 3 {
    return start.c_text("Quit")
  }
  if n == 4 {
    return start.c_text("Illegal instruction")
  }
  if n == 6 {
    return start.c_text("Aborted")
  }
  if n == 8 {
    return start.c_text("Floating point exception")
  }
  if n == 9 {
    return start.c_text("Killed")
  }
  if n == 10 {
    return start.c_text("User defined signal 1")
  }
  if n == 11 {
    return start.c_text("Segmentation fault")
  }
  if n == 12 {
    return start.c_text("User defined signal 2")
  }
  if n == 13 {
    return start.c_text("Broken pipe")
  }
  if n == 14 {
    return start.c_text("Alarm clock")
  }
  if n == 15 {
    return start.c_text("Terminated")
  }
  return start.c_text("Unknown signal")
}
