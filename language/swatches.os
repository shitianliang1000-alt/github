# The colors that a program names: color("green"). An editor shows each one
# beside its name, and offers the names while somebody writes one.

import "designing"
import "draft"
import "languages"
import "natural"
import "../runtime/tones"

# The colors of a program, given as a draft, with their places between the
# quotes: [[start, end, "#rrggbb"], …].
fn swatches_in(d) {
  toks = d.toks
  found = []
  for i, kind in toks.kinds {
    if kind == "text" and is_color(d, i - 1) {
      start = toks.starts[i] + 1
      end = toks.ends[i] - 1
      lab = tones.find(d.src[start + 1..end])
      if lab != nil {
        push(found, [start, end, tones.digits_of(lab)])
      }
    }
  }
  return found
}

# Where a word starts that is being written at a place, as the value of
# something that has words of its own, and which ones: {start, kind}, where
# `kind` is "color", "font", "align" or "theme". Otherwise nil.
fn typed_from(d, at) {
  toks = d.toks
  for i, kind in toks.kinds {
    if kind == "text" and toks.starts[i] < at and at < toks.ends[i] {
      return typed_after(d, i - 1, toks.starts[i])
    }
  }
  for part in d.broken {
    # The text has no end yet.
    if part[3] == "s" and part[1] < at and at <= part[2] {
      i = len(toks.kinds)
      while i > 0 and toks.ends[i] > part[1] {
        i -= 1
      }
      return typed_after(d, i, part[1])
    }
  }
  return nil
}

fn typed_after(d, i, start) {
  kind = designing.words_for(designing.valued_by(d.toks, i, d.own))
  if is_color(d, i) {
    kind = "color"
  }
  if kind == nil {
    return nil
  }
  return {start: start + 1, kind: kind}
}

# Whether a text after token i names a color, alone or in a list:
# color("red"), color "red" \{ … }, color(["red", "yellow"]), background: "red".
fn is_color(d, i) {
  toks = d.toks
  if designing.words_for(designing.valued_by(toks, i, d.own)) == "color" {
    return true
  }
  while i > 0 and (toks.kinds[i] == "text" or toks.kinds[i] == "op" and toks.vals[i] in ["(", "[", ","]) {
    i -= 1
  }
  return i > 0 and toks.kinds[i] == "name" and not has(d.own, toks.vals[i]) and
    meant_by(toks.vals[i]) == "color"
}

fn meant_by(name) {
  english = languages.canonical(name)
  if english == nil {
    reading = natural.resolve(name, {})
    if reading != nil {
      english = reading.name
    }
  }
  return english
}
