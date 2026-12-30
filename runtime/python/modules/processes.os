# raw
# Starts other programs and talks with them, for the module subprocess (the
# hidden module _processes). Where a program does not run on Linux itself,
# the host runs the other program from its start to its end instead
# (call 1020 of ../../../host/system.mjs).

import "../../core"
import "../../linux"
import "../bytes"
import "../errors"
import "../files"
import "../kinds"
import "../lists"
import "../signals"
import "../texts"
import "system"

# Whether a program that was started runs beside this one.
fn beside() {
  return core.truth(NATIVE == 1)
}

fn pair(a, b) {
  return errors.tuple2(core.small(a), core.small(b))
}

# Two files: what is written to the second one can be read from the first.
fn pipe() {
  ends = core.alloc(8)
  r = system(293, real(ends), 524288)
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  return pair(load32(ends), load32(ends + 4))
}

var DEAF = 0

# Starts a program: `paths` are the names under which it may be, `words` what
# it gets, `names` its variables, `folder` where it works (or None), and
# `ends` three numbers of files for its input, output and errors (-1: those
# of this program). Returns its number, or what did not work: the number of
# the error, and 1 when that was the folder.
fn start(paths, words, names, folder, ends, session) {
  if NATIVE == 1 {
    places = system.addresses(paths)
    words = system.addresses(words)
    names = system.addresses(names)
    where = 0
    if folder != kinds.NONE {
      where = files.path_of(folder)
    }
    given = core.alloc(24)
    for i in 0..<3 {
      store(given + 8 * i, system.number(load(ends + 8 + 8 * i)))
    }
    alone = session == kinds.TRUE
    if DEAF == 0 {
      # Whoever writes to a program that has ended gets an error, instead of
      # being ended too (what signal 13 does).
      DEAF = 1
      linux.set_answer(13, 1)
    }
    # Through this pipe the new program tells what it could not do. It is
    # closed when that program begins.
    line = core.alloc(8)
    r = system(293, real(line), 524288)
    if r < 0 {
      files.fail(r, kinds.MISSING)
    }
    told = core.alloc(16)
    usual = core.alloc(32)
    mem_fill(usual, 0, 32)
    core.out_flush()
    child = system(57)
    if child == 0 {
      become(places, words, names, where, given, alone, load32(line + 4), told, usual)
    }
    system(3, load32(line + 4))
    n = -4
    if child > 0 {
      while n == -4 {
        n = system(0, load32(line), real(told), 16)
      }
    }
    system(3, load32(line))
    if child < 0 {
      files.fail(child, kinds.MISSING)
    }
    if n == 16 {
      while system(61, child, 0, 0, 0) == -4 {
      }
      return pair(load(told), load(told + 8))
    }
    return core.small(child)
  }
  return kinds.NONE
}

# In the new program: goes on as the one that was asked for. Nothing here
# may take memory.
fn become(places, words, names, where, given, alone, line, told, usual) {
  if NATIVE == 1 {
    # A number that goes to another place first gets out of the way.
    for i in 0..<3 {
      file = load(given + 8 * i)
      if file >= 0 and file < 3 and file != i {
        store(given + 8 * i, system(72, file, 1030, 3))
      }
    }
    for i in 0..<3 {
      file = load(given + 8 * i)
      if file == i {
        # It stays open.
        system(72, file, 2, 0)
      } else if file >= 0 {
        system(33, file, i)
      }
    }
    store(told, 0)
    store(told + 8, 0)
    if where != 0 {
      r = system(80, real(where))
      if r < 0 {
        store(told, 0 - r)
        store(told + 8, 1)
      }
    }
    if load(told) == 0 {
      if alone {
        system(112)
      }
      system(13, 13, real(usual), 0, 8)
      # All other files are closed.
      system(436, 3, 4294967295, 4)
      store(told, 2)
      while load(places) != 0 {
        r = 0 - system(59, load(places), real(words), real(names))
        if r != 2 and r != 20 {
          store(told, r)
        }
        places += 8
      }
    }
    system(1, line, real(told), 16)
    system(231, 255)
  }
}

# What the system says about the end of a program, or -1 while it runs.
fn wait(child, block) {
  status = core.alloc(8)
  store(status, 0)
  how = 1
  if block == kinds.TRUE {
    how = 0
    signals.before_the_end(system.number(child))
  }
  r = system(61, system.number(child), real(status), how, 0)
  while r == -4 {
    signals.look()
    r = system(61, system.number(child), real(status), how, 0)
  }
  if r == 0 {
    return core.small(-1)
  }
  if r < 0 {
    # Somebody else has asked already.
    return core.small(0)
  }
  return core.small(load32(status))
}

# Waits until something can be read from one of the first files, or written
# to one of the others: a list of those. It waits so many milliseconds, or
# for ever when that is below 0.
fn ready(read, write, limit) {
  n = load32(read + 4)
  m = load32(write + 4)
  p = core.alloc(8 * (n + m) + 8)
  for i in 0..<n + m {
    if i < n {
      store32(p + 8 * i, system.number(core.lget(read, i)))
      store32(p + 8 * i + 4, 1)
    } else {
      store32(p + 8 * i, system.number(core.lget(write, i - n)))
      store32(p + 8 * i + 4, 4)
    }
  }
  core.out_flush()
  r = signals.poll(p, n + m, system.number(limit))
  found = lists.new(4)
  if r == -4 {
    signals.look()
  }
  if r > 0 {
    for i in 0..<n + m {
      if load32(p + 8 * i + 4) >= 65536 {
        core.lpush(found, core.small(load32(p + 8 * i)))
      }
    }
  }
  return found
}

# For the host: runs a program from its start to its end. `ways` are three
# numbers for its input, output and errors (0: that of this program, 1: the
# bytes of `input`, or kept, 2: nothing, -1: errors go where the output goes,
# and 3 + n for file n). Returns what the system says about the end, or an
# error below 0, whether the time was over, and what was kept.
fn run(words, names, folder, input, ways, shell, limit) {
  p = core.alloc(128)
  mem_fill(p, 0, 128)
  store(p, system.addresses(words))
  store(p + 8, system.addresses(names))
  if folder != kinds.NONE {
    store(p + 16, files.path_of(folder))
  }
  b = bytes.want(input)
  store(p + 24, load(b + 16))
  store(p + 32, load32(b + 4))
  for i in 0..<3 {
    store(p + 40 + 8 * i, system.number(load(ways + 8 + 8 * i)))
  }
  if shell == kinds.TRUE {
    store(p + 64, 1)
  }
  store(p + 72, system.number(limit))
  core.out_flush()
  r = system(1020, p)
  t = errors.tuple(4)
  store(t + 8, core.small(r))
  store(t + 16, kinds.FALSE)
  for i in 0..<2 {
    n = 0
    if r >= 0 {
      n = load(p + 88 + 8 * i)
    }
    kept = bytes.new(kinds.BYTES, n)
    if n > 0 {
      system(1021, i, load(kept + 16))
    }
    store(t + 24 + 8 * i, kept)
  }
  if r >= 0 {
    store(t + 8, core.small(load(p + 80)))
    store(t + 16, core.truth(load(p + 104) != 0))
  }
  return t
}
