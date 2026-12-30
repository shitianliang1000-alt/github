# The parameters of the function whose arguments are being written: which
# there are, and which one is next.

import "designing"
import "detect"
import "draft"
import "languages"
import "names"
import "natural"
import "symbols"
import "../runtime/designs"

# {shapes, shape, active, doc}, or nil outside of the parentheses of a call.
# Each shape is one way to call the function: {label, params}, where `params`
# has the start and end of each parameter in the label. `shape` is the one
# that fits so far, and `active` the parameter the cursor is at; it is more
# than there are when too many are given.
fn signature_at(src, at, page) {
  program = detect.begin(src, page)
  d = draft.new_draft(src)
  toks = draft.tokens_at(d, at)
  call = call_around(toks, at)
  if call == nil {
    return nil
  }
  language = program.own
  if language == nil {
    language = page
  }
  found = shapes_of(d, toks.vals[call.name], language)
  if found == nil {
    return nil
  }
  active = call.commas + 1
  if names.sign_at(toks, call.name - 1) == "." and found.kind != "method" {
    # xs.map(f): the first argument is before the point.
    active += 1
  }
  found.shape = 1
  for i, shape in found.shapes {
    if active <= len(shape.params) or ends_with(shape.label, "…)") {
      found.shape = i
      break
    }
  }
  shape = found.shapes[found.shape]
  if call.named != nil {
    for i, place in shape.params {
      if parameter_name(shape.label[place[1] + 1..place[2]]) == call.named {
        active = i
      }
    }
  }
  if ends_with(shape.label, "…)") {
    active = min(active, len(shape.params))
  }
  if call.named != nil and designs.property(call.named) != nil {
    if designing.thing_of(toks.vals[call.name], d.own) != nil {
      # heading("Menu", size: 34)
      active = len(shape.params)
      found.doc = designing.told(designs.property(call.named))
    }
  }
  found.active = active
  return found
}

# The call that a place is in the arguments of: {name, commas, named}, where
# `name` is the token of the function's name, `commas` how many are before the
# place, and `named` the name of the argument when it is given by name.
fn call_around(toks, at) {
  i = len(toks.kinds)
  while i > 0 and toks.ends[i] > at {
    i -= 1
  }
  depth = 0
  commas = 0
  named = nil
  while i > 0 {
    sign = names.sign_at(toks, i)
    if sign == nil {
      i -= 1
      continue
    }
    if sign in [")", "]", "\}"] {
      depth += 1
    } else if sign in ["(", "[", "\{"] {
      if depth > 0 {
        depth -= 1
      } else if sign == "(" and is_called(toks, i - 1) {
        return {name: i - 1, commas: commas, named: named}
      } else {
        # Inside a list or a map among the arguments.
        commas = 0
        named = nil
      }
    } else if depth == 0 and sign == "," {
      commas += 1
    } else if depth == 0 and sign == ":" and commas == 0 and i > 1 {
      if toks.kinds[i - 1] == "name" {
        named = toks.vals[i - 1]
      }
    }
    i -= 1
  }
  return nil
}

# Whether a token is the name of a function that is called, not of one that
# is defined.
fn is_called(toks, i) {
  if i < 1 or toks.kinds[i] != "name" {
    return false
  }
  return i == 1 or toks.kinds[i - 1] != "kw" or not (toks.vals[i - 1] in ["fn", "class"])
}

# The ways to call a function, and what it does: {shapes, kind, doc}.
fn shapes_of(d, name, language) {
  if has(d.own, name) {
    at = draft.made_at(d.toks, name)
    if at == nil {
      return nil
    }
    all = symbols.symbols_of(d)
    kind = symbols.kind_at(all, d.toks.starts[at])
    params = draft.pieces_after(d, at)
    if kind == "class" {
      params = fields_of(d, name, 10)
    }
    doc = draft.definition_of(d, name).doc
    return {shapes: [shape_of(name, params)], kind: kind, doc: doc}
  }
  english = languages.canonical(name)
  if english == nil {
    known = natural.resolve(name, {})
    if known == nil {
      return nil
    }
    english = known.name
  }
  about = languages.ABOUT[english]
  shown = languages.name_in(english, language)
  shapes = []
  doc = about.en
  more = "name: value, …"
  if languages.NOW.reader == "ja" {
    doc = about.ja
    more = "項目: 値, …"
  }
  for sig in split(about.sig, " / ") {
    if contains(sig, "(") {
      sig = sig[index_of(sig, "(") + 1..index_of(sig, ")") - 1]
    } else {
      # row \{ … \}
      sig = ""
    }
    params = filter(split(sig, ", "), p => p != "")
    if designing.thing_of(name, d.own) != nil and not (english in ["print", "design"]) {
      # Its design can follow: heading("Menu", size: 34)
      push(params, more)
    }
    push(shapes, shape_of(shown, params))
  }
  return {shapes: shapes, kind: "builtin", doc: doc}
}

# f(a, b = 1) from its name and its parameters.
fn shape_of(name, params) {
  label = name + "("
  places = []
  for i, param in params {
    if i > 1 {
      label = label + ", "
    }
    push(places, [len(label), len(label) + len(param)])
    label = label + param
  }
  return {label: label + ")", params: places}
}

# The fields that an object of a class is made from, with the values some of
# them have: those of the class it takes over from come first. `deep` ends
# classes that take over from each other.
fn fields_of(d, name, deep) {
  at = draft.made_at(d.toks, name)
  if at == nil or deep == 0 {
    return []
  }
  fields = []
  if names.sign_at(d.toks, at + 1) == "(" and at + 2 <= len(d.toks.kinds) {
    fields = fields_of(d, d.toks.vals[at + 2], deep - 1)
  }
  for symbol in symbols.inside_of(symbols.symbols_of(d), d.toks.starts[at]) {
    if symbol.kind == "field" {
      text = trim(d.src[symbol.start + 1..symbol.end])
      place = index_of(map(fields, parameter_name), symbol.name)
      if place == nil {
        push(fields, text)
      } else {
        fields[place] = text
      }
    }
  }
  return fields
}

# digits for "digits?" and "digits = 0".
fn parameter_name(param) {
  name = ""
  for c in param {
    if c in "=?: " {
      break
    }
    name = name + c
  }
  return name
}
