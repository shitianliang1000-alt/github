# raw
# Where a program is at the moment, and the steps that led to an exception:
# what traceback, warnings, logging and inspect need. Functions of the
# modules that Python brings are left out.

import "../../core"
import "../errors"
import "../kinds"
import "../lists"
import "../ops"
import "../texts"
import "../trace"

fn is_own(info, place) {
  return load(trace.file_of(info, place) + 8) != 0
}

# (path, line, name of the function, variables of the file)
fn about(info, place) {
  file = trace.file_of(info, place)
  t = errors.tuple(4)
  store(t + 8, load(file))
  store(t + 16, core.small(trace.line_of(info, place)))
  store(t + 24, load(info + 40))
  store(t + 32, load(file + 24))
  return t
}

# The function of the program that runs, or one of those that called it: 1 is
# the nearest. None when there are fewer.
fn caller(depth) {
  n = ops.plain(ops.index(depth))
  p = errors.FRAME
  while p > errors.FRAMES {
    if load(p) != 0 {
      if is_own(load32(p), load32(p + 4)) {
        n -= 1
        if n <= 0 {
          return about(load32(p), load32(p + 4))
        }
      }
    }
    p -= 8
  }
  return kinds.NONE
}

# What a warning is about that a function gives with `stacklevel=depth`: 1 is
# that function itself, 2 the one that called it. Here the functions of library
# modules count, too, but the line is always one of the program.
fn warned(depth) {
  n = ops.plain(ops.index(depth))
  p = errors.FRAME - 8
  while p > errors.FRAMES {
    if load(p) != 0 {
      n -= 1
      if n <= 0 {
        if is_own(load32(p), load32(p + 4)) {
          return about(load32(p), load32(p + 4))
        }
      }
    }
    p -= 8
  }
  return kinds.NONE
}

# All functions of the program that are running, the first one first.
fn stack() {
  list = lists.new(8)
  p = errors.FRAMES + 8
  while p <= errors.FRAME {
    if load(p) != 0 {
      if is_own(load32(p), load32(p + 4)) {
        core.lpush(list, about(load32(p), load32(p + 4)))
      }
    }
    p += 8
  }
  return list
}

# What a traceback would show for them, without marks.
fn stack_text() {
  sb = core.sb_new()
  p = errors.FRAMES + 8
  while p <= errors.FRAME {
    if load(p) != 0 {
      if is_own(load32(p), load32(p + 4)) {
        texts.add(sb, trace.short_text(load32(p), load32(p + 4)))
      }
    }
    p += 8
  }
  return texts.done(sb)
}

# The steps of a traceback: (path, line, name, variables of the file, last
# line, column, last column, what a traceback shows for it).
fn steps(tb) {
  list = lists.new(8)
  while tb != kinds.NONE and tb != 0 {
    place = load32(tb + 4)
    info = load(tb + 16)
    if is_own(info, place) {
      core.lpush(list, step(info, place))
    }
    tb = load(tb + 8)
  }
  return list
}

fn step(info, place) {
  file = trace.file_of(info, place)
  from = 4096 * trace.line_of(info, place)
  last = from
  if not trace.is_made(info) {
    p = trace.PLACES + 20 * place
    from = load32(p)
    last = load32(p + 4)
  }
  t = errors.tuple(8)
  store(t + 8, load(file))
  store(t + 16, core.small(shift_right(from, 12)))
  store(t + 24, load(info + 40))
  store(t + 32, load(file + 24))
  store(t + 40, core.small(shift_right(last, 12)))
  store(t + 48, core.small(from mod 4096))
  store(t + 56, core.small(last mod 4096))
  store(t + 64, trace.text_of_frame(info, place))
  return t
}

# The last lines of what is shown for an exception.
fn last_lines(e) {
  return trace.text_of_last(e)
}

# All that is shown for an exception.
fn text_of(e) {
  return trace.text_of(e)
}
