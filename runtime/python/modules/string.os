# raw
# Python's module string: only capwords is a function; the rest are texts
# in ../../../compiler/python/modules.os.

import "../../core"
import "../errors"
import "../kinds"
import "../lists"
import "../loops"
import "../strings"
import "../types"

# The words of a text with a capital each, with one `sep` between them.
fn capwords(t, sep) {
  if sep == kinds.NONE {
    sep = kinds.MISSING
  }
  words = strings.s_split(strings.want(t, "capwords() argument 1"), sep, kinds.MISSING)
  l = lists.new(load32(words + 4))
  for i in 0..<load32(words + 4) {
    core.lpush(l, strings.s_capitalize(load(load(words + 16) + 8 * i)))
  }
  if sep == kinds.MISSING {
    sep = " "
  }
  return strings.s_join(sep, l)
}
