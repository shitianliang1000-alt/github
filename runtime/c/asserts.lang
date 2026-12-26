# raw
# What assert does when its condition is not true.

import "../core"
import "start"

fn c___assert_fail(text, file, line, inside) {
  core.out_to(2)
  start.out_string(load(start.ARGV))
  core.out_text(": ")
  start.out_string(file)
  core.out_byte(58)
  start.out_number(line)
  core.out_text(": ")
  start.out_string(inside)
  core.out_text(": Assertion `")
  start.out_string(text)
  core.out_text("' failed.\n")
  start.explain(load(start.WORDS + 8 * start.ASSERT))
  start.stop(134)
}
