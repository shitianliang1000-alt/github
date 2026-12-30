# raw
# What a WebAssembly module asks its host for, besides what every program
# gets: the same things as the system's calls on Linux, with the same numbers
# (see linux.os), so that the rest of the runtime need not know where it
# runs. An executable does not have this file.
#
# The host finds what the call is given in memory, and puts there what it
# returns: below 0 is an error.

import "core"

# Memory for the numbers that a call gives.
var ROOM = 0

fn call(n, a, b, c, d, e, f) {
  if ROOM == 0 {
    ROOM = core.alloc(64)
  }
  store(ROOM, a)
  store(ROOM + 8, b)
  store(ROOM + 16, c)
  store(ROOM + 24, d)
  store(ROOM + 32, e)
  store(ROOM + 40, f)
  host_system(n, ROOM)
  return load(ROOM)
}
