# normalize(text): the same letters written in the same way.

import "core"
import "marks"

# The half-width signs and katakana from U+FF61 on, as the usual ones.
let KANA = "。「」、・ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン\u{3099}\u{309a}"

fn b_normalize(x) {
  if type(x) != "string" {
    core.rt_bad_arg(1, named("normalize"), said("a string"), x)
  }
  text = core.rt_half(x)
  if all(chars(text), c => code_point(c) < 768) {
    return text
  }
  out = join(map(chars(text), usual_kana))
  if any(chars(out), c => marks.joins(code_point(c))) {
    return marks.joined(out)
  }
  return out
}

fn usual_kana(c) {
  n = code_point(c)
  if n >= 0xFF61 and n <= 0xFF9F {
    return KANA[n - 0xFF60]
  }
  return c
}
