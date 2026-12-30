# A program as it is being written: its tokens, read past its mistakes, and
# the names it defines. The editor asks for this at every key.

import "detect"
import "languages"
import "lexer"
import "names"
import "tree"

let CLOSING = lexer.QUOTES

# The program `src`. Its parts that cannot be read are in `broken`:
# [start, end, color], where the color is that of text for a text that is
# not finished, and "e" for the rest.
fn new_draft(src) {
  d = {src: src, keywords: detect.keywords_of(src), broken: []}
  d.toks = lexer.new_tokens()
  read(d, 0, len(src), d.toks, d.broken)
  d.names = names.defined_in(d.toks)
  d.functions = names.after(d.toks, "fn")
  d.classes = names.after(d.toks, "class")
  d.modules = names.imported(d.toks)
  # All of them, which a name of the program may be.
  d.own = d.names + d.functions + d.classes + map(d.modules, (at, name) => true)
  return d
}

# The tokens around a place: those of the program, or those of the { } in a
# text when the place is inside one.
fn tokens_at(d, at) {
  toks = d.toks
  while true {
    inside = code_around(toks, at)
    if inside == nil {
      return toks
    }
    toks = lexer.new_tokens()
    read(d, inside[2], inside[3], toks, [])
  }
}

# The code in a text that a place is in: ["code", start, end], or nil.
fn code_around(toks, at) {
  for i, kind in toks.kinds {
    if kind == "text" and toks.starts[i] <= at and at <= toks.ends[i] {
      for part in toks.vals[i] {
        if part[1] == "code" and part[2] <= at and at <= part[3] {
          return part
        }
      }
    }
  }
  return nil
}

# Where the program defines a function or a class: {params, doc, line}, where
# `doc` is the comment right above it. nil when it does not.
fn definition_of(d, name) {
  toks = d.toks
  at = made_at(toks, name)
  if at == nil {
    return nil
  }
  lines = split(d.src[1..toks.starts[at - 1]], "\n")
  return {params: parameters_after(toks, at), doc: comment_above(lines), line: len(lines)}
}

# The token with the name of a function or a class where it is defined.
fn made_at(toks, name) {
  for i, kind in toks.kinds {
    if kind == "name" and toks.vals[i] == name and i > 1 {
      if toks.kinds[i - 1] == "kw" and toks.vals[i - 1] in ["fn", "class"] {
        return i
      }
    }
  }
  return nil
}

# The token where the program defines a name: where it says what it is, or
# else where it stands first. nil when it is only in the code of texts.
fn place_of(d, name) {
  at = made_at(d.toks, name)
  if at != nil {
    return at
  }
  if has(d.modules, name) {
    return d.modules[name]
  }
  for i, kind in d.toks.kinds {
    if kind == "name" and d.toks.vals[i] == name {
      return i
    }
  }
  return nil
}

# The parameters after a function's name at token `at` as they are written:
# "count = 2".
fn pieces_after(d, at) {
  toks = d.toks
  pieces = []
  if names.sign_at(toks, at + 1) != "(" {
    return pieces
  }
  depth = 0
  first = at + 2
  for i in at + 2..len(toks.kinds) {
    sign = names.sign_at(toks, i)
    if depth == 0 and sign in [",", ")"] {
      if i > first {
        push(pieces, d.src[toks.starts[first] + 1..toks.ends[i - 1]])
      }
      first = i + 1
      if sign == ")" {
        break
      }
    } else if sign in ["(", "[", "\{"] {
      depth += 1
    } else if sign in [")", "]", "\}"] {
      depth -= 1
    }
  }
  return pieces
}

# Only the names of the parameters after a function's name at token `at`.
fn parameters_after(toks, at) {
  params = []
  if names.sign_at(toks, at + 1) == "(" {
    depth = 0
    i = at + 2
    while i <= len(toks.kinds) {
      sign = names.sign_at(toks, i)
      if sign == nil {
        if depth == 0 and toks.kinds[i] == "name" and
            names.sign_at(toks, i - 1) in ["(", ","] {
          push(params, toks.vals[i])
        }
      } else if sign == ")" and depth == 0 {
        break
      } else if sign in ["(", "[", "\{"] {
        depth += 1
      } else if sign in [")", "]", "\}"] {
        depth -= 1
      }
      i += 1
    }
  }
  return params
}

# The comment that ends right before the last of the lines. A line for the
# computer (#!…, # lang: es) is none.
fn comment_above(lines) {
  doc = []
  i = len(lines) - 1
  while i > 0 {
    line = trim(lines[i])
    if not (starts_with(line, "#") or starts_with(line, "＃")) or
        starts_with(line, "#!") or languages.asked_for(line) != nil {
      break
    }
    insert(doc, 1, trim(line[2..len(line)]))
    i -= 1
  }
  return join(doc, "\n")
}

# Adds the tokens of src[start + 1..end] to `toks`, going on after each
# mistake: a text that is not finished is taken to end with its line, and a
# character Osumium does not read is skipped.
fn read(d, start, end, toks, broken) {
  i = start
  while i < end {
    found = lexer.tokenize(d.src, i, end, d.keywords)
    for k, kind in found.toks.kinds {
      if kind != "eof" {
        t = found.toks
        lexer.add(toks, kind, t.vals[k], t.starts[k], t.ends[k], t.spaced[k])
      }
    }
    if found.mistake == nil or found.start >= end {
      break
    }
    first = d.src[found.start + 1]
    if has(CLOSING, lexer.usual(first)) {
      i = text_end(d.src, found.start, line_end(d.src, found.start, end))
      push(broken, [found.start, i, "s"])
    } else {
      i = min(max(found.mistake.end, found.start + 1), end)
      push(broken, [found.start, i, "e"])
    }
  }
}

fn line_end(src, start, end) {
  while start < end and src[start + 1] != "\n" {
    start += 1
  }
  return start
}

# Where a text that starts at `start` ends: after its closing quote when
# that is on the same line, otherwise with the line.
fn text_end(src, start, end) {
  open = src[start + 1]
  close = get(CLOSING, open, open)
  depth = 0
  i = start + 1
  while i < end {
    c = src[i + 1]
    i += 1
    if c == "\\" {
      i += 1
    } else if c == open and open != close {
      depth += 1
    } else if c == close {
      if depth == 0 {
        return i
      }
      depth -= 1
    }
  }
  return end
}
