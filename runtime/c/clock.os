# raw
# The functions of sys/time.h.

import "../core"

fn c_gettimeofday(into, zone) {
  if into != 0 {
    system(228, 0, real(into))
    store(into + 8, load(into + 8) / 1000)
  }
  if zone != 0 {
    store(zone, 0)
  }
  return 0
}
