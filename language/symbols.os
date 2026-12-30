# What a program defines, for the list beside it: its functions, its classes
# with their fields and methods, its tests, and the names at its top.
#
# Each is a symbol {name, kind, start, end, name_start, name_end, inside},
# where `inside` has those defined in it. Kinds: function method class field
# test constant variable.

import "names"

fn symbols_of(d) {
  s = {
    toks: d.toks, all: [], known: {},
    # The field that is read, up to the end of its value, and how many blocks
    # were open where it began.
    field: nil, level: 0,
    # The blocks around the token at hand; each has the symbol it belongs to,
    # or nil.
    blocks: [],
    # The symbol whose block comes next, and how many ( are open.
    next: nil, open: 0
  }
  for i, kind in d.toks.kinds {
    val = d.toks.vals[i]
    if kind == "kw" {
      note_keyword(s, i, val)
    } else if kind == "name" {
      note_name(s, i, val)
    } else if kind == "nl" {
      if s.open == 0 {
        s.next = nil
      }
    }
    end_field(s, i, kind, val)
    if kind == "op" {
      note_sign(s, i, val)
    }
  }
  return s.all
}

# A field ends with its line, with a comma, or with the class.
fn end_field(s, i, kind, val) {
  if s.field == nil {
    return nil
  }
  outside = s.open == 0 and len(s.blocks) == s.level
  if outside and (kind == "nl" or kind == "op" and val in [",", ";", "\}"]) {
    s.field = nil
  } else if kind != "nl" {
    s.field.end = s.toks.ends[i]
  }
}

# The kind of the symbol whose name starts at a place.
fn kind_at(all, start) {
  symbol = found_at(all, start)
  if symbol == nil {
    return nil
  }
  return symbol.kind
}

# What is defined in the symbol whose name starts at a place.
fn inside_of(all, start) {
  symbol = found_at(all, start)
  if symbol == nil {
    return []
  }
  return symbol.inside
}

fn found_at(all, start) {
  for symbol in all {
    if symbol.name_start == start {
      return symbol
    }
    inner = found_at(symbol.inside, start)
    if inner != nil {
      return inner
    }
  }
  return nil
}

fn note_keyword(s, i, keyword) {
  toks = s.toks
  if i == len(toks.kinds) {
    return nil
  }
  kind = toks.kinds[i + 1]
  if (keyword == "fn" or keyword == "class") and kind == "name" {
    around = symbol_around(s)
    name = toks.vals[i + 1]
    if keyword == "class" {
      s.next = add_symbol(s, i, i + 1, name, "class")
    } else if around != nil and around.kind == "class" {
      s.next = add_symbol(s, i, i + 1, name, "method")
    } else {
      s.next = add_symbol(s, i, i + 1, name, "function")
    }
    s.open = 0
  } else if keyword == "test" and kind == "text" {
    parts = toks.vals[i + 1]
    if len(parts) > 0 and parts[1][1] == "lit" {
      s.next = add_symbol(s, i, i + 1, parts[1][2], "test")
      s.open = 0
    }
  }
}

fn note_name(s, i, name) {
  toks = s.toks
  before = ""
  if i > 1 {
    before = toks.vals[i - 1]
  }
  at_start = i == 1 or toks.kinds[i - 1] == "nl"
  if len(s.blocks) == 0 {
    # The names at the top of the program, where they first get a value.
    if names.sign_at(toks, i + 1) == "=" and s.open == 0 and not has(s.known, name) {
      if at_start or before == "var" {
        s.known[name] = add_symbol(s, i, i, name, "variable")
      } else if before == "let" {
        s.known[name] = add_symbol(s, i, i, name, "constant")
      }
    }
  } else {
    around = s.blocks[-1]
    if around != nil and s.open == 0 and s.next == nil {
      if around.kind == "class" and (at_start or before in names.BEFORE_FIELD) {
        s.field = add_symbol(s, i, i, name, "field")
        s.level = len(s.blocks)
      }
    }
  }
}

fn note_sign(s, i, sign) {
  if sign == "(" or sign == "[" {
    s.open += 1
  } else if sign == ")" or sign == "]" {
    s.open = max(s.open - 1, 0)
  } else if sign == "\{" {
    if s.open == 0 {
      push(s.blocks, s.next)
      s.next = nil
    } else {
      # A map among the arguments.
      push(s.blocks, nil)
    }
  } else if sign == "\}" and len(s.blocks) > 0 {
    closed = pop(s.blocks)
    if closed != nil {
      closed.end = s.toks.ends[i]
    }
  }
}

# The symbol that the block around belongs to; nil at the top.
fn symbol_around(s) {
  for block in reverse(s.blocks) {
    if block != nil {
      return block
    }
  }
  return nil
}

# Adds what starts at token i and has its name at token k.
fn add_symbol(s, i, k, name, kind) {
  symbol = {
    name: name, kind: kind, start: s.toks.starts[i], end: s.toks.ends[k],
    name_start: s.toks.starts[k], name_end: s.toks.ends[k], inside: []
  }
  around = symbol_around(s)
  if around == nil {
    push(s.all, symbol)
  } else {
    push(around.inside, symbol)
  }
  return symbol
}
