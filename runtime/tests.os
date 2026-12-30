# raw
# The tests of a program, for `osumium test`. First the program itself runs, and
# each `test` block that it comes to is only noted. Then these run, one after
# the other. What they write is kept, and shown only for a test that fails.
# In the end the command learns how many passed and how many failed
# (b_start_again in command.os).

import "core"

# For each test its name, a function with what is in the block, and its place.
var TESTS = 0
# The one that is running, from 0, or -1 for the program itself.
var RUNNING = -1
var PASSED = 0
var FAILED = 0
# Room for what is written, when it is not in use.
var ROOM = 0

fn b_test(name, body) {
  core.lpush(TESTS, name)
  core.lpush(TESTS, body)
  core.lpush(TESTS, core.small(core.LINE))
  return core.NIL
}

# Before the program itself runs.
fn rt_ready() {
  TESTS = core.list_new(12)
  ROOM = core.keeping_room(4096)
  core.ERRORS_ON = 1
  keep()
  return core.NIL
}

# From here on, what is written is kept.
fn keep() {
  core.out_flush()
  store(ROOM + 8, 0)
  core.KEPT = ROOM
}

# What was written since then. From here on it goes out again.
fn kept() {
  core.out_flush()
  ROOM = core.KEPT
  core.KEPT = 0
  core.OUT_FD = 1
  return core.utf8_decode(ROOM + 16, load(ROOM + 8), 0)
}

# The program itself did not get to its end: e says why.
fn rt_failed(e) {
  kept()
  out_mark("31", "✗")
  core.out_text(said("the file itself failed before the tests"))
  core.out_byte(10)
  if load(e + 8) == 0 {
    core.out_text("    ")
    core.out_text(named("exit"))
    core.out_byte(40)
    core.out_int(core.untag(load(e + 40)))
    core.out_text(")\n")
  } else {
    show_mistake(e)
  }
  FAILED = 1
  tell()
  return core.NIL
}

fn rt_run_tests() {
  kept()
  RUNNING = 0
  go_on()
  return core.NIL
}

# Runs this test and those after it.
fn go_on() {
  while RUNNING < core.llen(TESTS) {
    keep()
    done(mistake_in(core.lget(TESTS, RUNNING + 1)))
  }
  tell()
}

# A test has come to its end, or to the mistake e.
fn done(e) {
  written = kept()
  if e == 0 {
    PASSED += 1
    about_test("32", "✓")
  } else {
    FAILED += 1
    about_test("31", "✗")
    show_mistake(e)
    if core.tlen(written) > 0 {
      core.out_text("    ")
      core.out_text(said("--- output of this test ---"))
      core.out_byte(10)
      out_indented(written)
    }
  }
  # Somebody may be waiting for a slow one.
  core.out_flush()
  RUNNING += 3
}

fn about_test(color, mark) {
  out_mark(color, mark)
  core.out_text(core.lget(TESTS, RUNNING))
  core.out_byte(10)
}

fn out_mark(color, mark) {
  core.PAINTS = core.has_colors(1)
  core.out_text("  ")
  core.paint(color)
  core.out_text(mark)
  core.paint("0")
  core.out_byte(32)
}

# What goes wrong in a test, or 0.
fn mistake_in(body) {
  try {
    core.call0(body)
  } catch e {
    if load(e + 8) == 0 {
      core.LINE = core.untag(core.lget(TESTS, RUNNING + 2))
      e = core.new_error(said("test"),
        core.say2(said("\{}(\{}) was called during the test"), named("exit"),
          core.show(load(e + 40))), 0, core.MISSING)
    }
    return e
  }
  return 0
}

# Shows a mistake as usual, but under the name of the test.
fn show_mistake(e) {
  keep()
  core.show_thrown(e)
  out_indented(kept())
}

# Writes t with four spaces before each line.
fn out_indented(t) {
  n = core.tlen(t)
  i = 0
  while i < n {
    end = i
    while end < n and core.tchar(t, end) != 10 {
      end += 1
    }
    if end > i {
      core.out_text("    ")
      core.out_text(core.text_part(t, i, end - i))
    }
    core.out_byte(10)
    i = end + 1
  }
}

# The calls were nested too deeply (core.rt_too_deep). The program cannot catch
# that, but the other tests still run.
fn rt_too_deep(e) {
  if NATIVE == 1 {
    # The system waits for the end of what it called here before it tells of
    # the next signal 11: it need not.
    signals = core.alloc(8)
    store(signals, 1024)
    system(14, 1, real(signals), 0, 8)
    throw e
  }
  # The host has left all calls.
  if RUNNING < 0 {
    rt_failed(e)
  }
  done(e)
  go_on()
}

# There is no memory left for the other tests (core.no_more_memory).
fn rt_out_of_memory(e) {
  if RUNNING < 0 {
    rt_failed(e)
  }
  done(e)
  if RUNNING < core.llen(TESTS) {
    core.out_text("  ")
    core.out_text(said("the tests after this one did not run"))
    core.out_byte(10)
  }
  tell()
}

# Tells the command how many tests passed and failed, and ends the program: an
# executable through file 3, and a module with the number that it ends with.
fn tell() {
  core.out_flush()
  if NATIVE == 1 {
    numbers = core.alloc(16)
    store(numbers, PASSED)
    store(numbers + 8, FAILED)
    system(1, 3, real(numbers), 16)
    if FAILED > 0 {
      host_exit(1)
    }
    host_exit(0)
  } else {
    host_exit(1073741824 + 32768 * at_most(PASSED, 32767) + at_most(FAILED, 32767))
  }
  unreachable()
}

fn at_most(n, limit) {
  if n > limit {
    return limit
  }
  return n
}
