# raw
# What the module signal needs (the hidden module _signals).

import "../../core"
import "../../linux"
import "../errors"
import "../files"
import "../kinds"
import "../signals"
import "system"

# What happens when signal n comes: 0 what usually happens, 1 nothing, and
# otherwise this function is called.
fn set(n, f) {
  if signals.ELSEWHERE == 1 {
    errors.value_error("signal only works in main thread of the main interpreter")
  }
  n = system.number(n)
  how = 2
  if f == core.small(0) {
    how = 0
    f = signals.USUAL
  } else if f == core.small(1) {
    how = 1
    f = signals.NOTHING
  }
  if n == 9 or n == 19 {
    # Nobody can do anything about these.
    files.fail(-22, kinds.MISSING)
  }
  if NATIVE == 1 {
    if how < 2 {
      r = linux.set_answer(n, how)
      if r < 0 {
        files.fail(r, kinds.MISSING)
      }
    } else {
      linux.listen(n)
    }
  }
  store(signals.place_of(n), f)
  return kinds.NONE
}

# Starts one of the clocks that send a signal: after so many millionths of a
# second, and then again and again. Returns what was left of it.
fn timer(which, first, again) {
  p = core.alloc(64)
  store(p, system.number(again) / 1000000)
  store(p + 8, system.number(again) mod 1000000)
  store(p + 16, system.number(first) / 1000000)
  store(p + 24, system.number(first) mod 1000000)
  r = system(38, system.number(which), real(p), real(p + 32))
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  return left(p + 32)
}

fn time_left(which) {
  p = core.alloc(32)
  r = system(36, system.number(which), real(p), 0)
  if r < 0 {
    files.fail(r, kinds.MISSING)
  }
  return left(p)
}

fn left(p) {
  return errors.tuple2(core.small(load(p + 16) * 1000000 + load(p + 24)), core.small(load(p) * 1000000 + load(p + 8)))
}

# Waits until a signal comes.
fn pause() {
  core.out_flush()
  r = system(34)
  if r != -4 {
    files.fail(r, kinds.MISSING)
  }
  signals.look()
  return kinds.NONE
}
