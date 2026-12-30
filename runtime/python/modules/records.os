# raw
# Tuples whose items have names too, like sys.version_info and the times of
# the module time: an object of a type of modules.os with a tuple inside.
# The compiler gives the type __match_args__, the names of all items that
# can be seen; there may be more items behind them.

import "../../core"
import "../calls"
import "../errors"
import "../kinds"
import "../show"
import "../texts"
import "../types"

# type is a number of kinds.os.
fn make(type, items) {
  o = types.instance(types.at(type))
  store(o + 24, items)
  return o
}

# sys.version_info(major=3, minor=13, …)
fn show(o) {
  t = types.of(o)
  names = types.find(t, "__match_args__")
  items = load(o + 24)
  sb = core.sb_new()
  texts.add(sb, load(t + 8))
  core.sb_char(sb, 40)
  for i in 0..<load32(items + 4) {
    if i > 0 {
      texts.add(sb, ", ")
    }
    texts.add(sb, load(names + 8 + 8 * i))
    core.sb_char(sb, 61)
    show.add_repr(sb, load(items + 8 + 8 * i))
  }
  core.sb_char(sb, 41)
  return texts.done(sb)
}
