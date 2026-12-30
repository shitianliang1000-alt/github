# raw
# locale.h: there is only the locale "C".

import "../core"
import "start"

var ABOUT = 0

fn c_setlocale(category, name) {
  if name == 0 or load8(name) == 0 or load8(name) == 67 and load8(name + 1) == 0 {
    return start.c_text("C")
  }
  return start.c_text("C")
}

fn c_localeconv() {
  if ABOUT == 0 {
    ABOUT = core.alloc(32)
    store(ABOUT, start.c_text("."))
    store(ABOUT + 8, start.c_text(""))
    store(ABOUT + 16, start.c_text(""))
    store(ABOUT + 24, start.c_text(""))
  }
  return ABOUT
}
