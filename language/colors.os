# What each part of a program is, for its color, also in a program that is
# half written. The colors:
#
#   k  keyword                 l  true, false, nil and constants such as pi
#   n  number                  u  unit
#   s  text                    i  the { } of code in a text
#   c  comment                 b  built-in function
#   f  function of its own     t  class of its own
#   m  imported file           p  particle, such as を, that is no keyword here
#   e  a character Osumium does not read

import "draft"
import "languages"
import "lexer"
import "names"
import "natural"
import "../runtime/units"

# The colors of a program in order: [start, end, color].
fn paint(d) {
  # The colors of each word, relative to its start, are found once.
  p = {draft: d, words: {}, called: {}, out: []}
  paint_part(p, 0, len(d.src), d.toks, d.broken)
  out = filter(p.out, c => c[1] < c[2])
  return sorted(out, c => c[1] * 1000000000 + c[2])
}

# The color at a place in the word src[start + 1..end], one of `toks`; nil
# when it has none there.
fn color_at(d, toks, start, end, at) {
  p = {draft: d, words: {}, called: {}, out: []}
  paint_tokens(p, toks)
  for c in p.out {
    if c[1] <= at and at <= c[2] and c[1] >= start and c[2] <= end {
      return c[3]
    }
  }
  return nil
}

# Colors src[start + 1..end], whose tokens and broken parts are given.
fn paint_part(p, start, end, toks, broken) {
  paint_tokens(p, toks)
  taken = map(broken, b => [b[1], b[2]])
  for b in broken {
    push(p.out, b)
  }
  for i, first in toks.starts {
    push(taken, [first, toks.ends[i]])
  }
  if len(broken) > 0 {
    taken = sorted(taken, t => t[1] * 1000000000 + t[2])
  }
  # Comments are in the gaps between the tokens.
  at = start
  for t in taken {
    if t[1] > at {
      paint_comments(p, at, min(t[1], end))
    }
    at = max(at, t[2])
  }
  if end > at {
    paint_comments(p, at, end)
  }
}

fn paint_comments(p, start, end) {
  src = p.draft.src
  i = start
  while i < end {
    c = src[i + 1]
    if c == "#" or c == "＃" {
      stop = draft.line_end(src, i, end)
      push(p.out, [i, stop, "c"])
      i = stop
    } else {
      i += 1
    }
  }
}

fn kind_at(toks, i) {
  if i < 1 or i > len(toks.kinds) {
    return ""
  }
  return toks.kinds[i]
}

fn is_number(toks, i) {
  kind = kind_at(toks, i)
  return kind == "num" or kind == "money"
}

# Whether a word right after a number is its unit: the parser's own rule,
# told from the tokens alone.
fn is_unit_after(word, next) {
  if natural.is_particle(word) or natural.is_helper(word) {
    return false
  }
  if not units.is_known(word) {
    if natural.trailing_particle(word) != nil or natural.leading_particle(word) != nil {
      return false
    }
  }
  return not (next in units.NOT_BEFORE)
}

fn paint_tokens(p, toks) {
  # In 5 km -> min/km, the words after -> are units.
  target = false
  last_unit = -1
  for i, kind in toks.kinds {
    val = toks.vals[i]
    start = toks.starts[i]
    end = toks.ends[i]
    still = false
    if kind == "num" or kind == "money" or kind == "date" {
      push(p.out, [start, end, "n"])
      still = target and i > 1 and names.sign_at(toks, i - 1) == "^"
    } else if kind == "text" {
      paint_text(p, start, end, val)
    } else if kind == "kw" and i > 1 and names.sign_at(toks, i - 1) == "." {
      # The name of a field: node.then
      if names.sign_at(toks, i + 1) == "(" {
        push(p.out, [start, end, "f"])
      }
    } else if kind == "kw" and names.sign_at(toks, i + 1) != ":" {
      if val in ["true", "false", "nil"] {
        push(p.out, [start, end, "l"])
      } else {
        push(p.out, [start, end, "k"])
        still = val == "to"
      }
    } else if kind == "op" {
      if val == "->" {
        still = true
      } else if val in ["/", "*", "^"] {
        still = target
      } else if val == "%" and is_number(toks, i - 1) and not toks.spaced[i] {
        push(p.out, [start, end, "u"])
      }
    } else if kind == "name" {
      sign = nil
      if i > 1 {
        sign = names.sign_at(toks, i - 1)
      }
      next = names.sign_at(toks, i + 1)
      called = next == "(" or names.is_before_block(toks, i)
      joined = sign == "/" or sign == "*"
      unit = is_number(toks, i - 1) and is_unit_after(val, next)
      if target and (joined or sign == "->" or kind_at(toks, i - 1) == "kw" and
          toks.vals[i - 1] == "to") {
        unit = true
      }
      if joined and last_unit == i - 2 and not toks.spaced[i - 1] and not toks.spaced[i] {
        unit = true
      }
      if unit {
        push(p.out, [start, end, "u"])
        last_unit = i
        still = target
      } else if sign == "." {
        # A method or a field: obj.save(), obj.name
        if next == "(" {
          push(p.out, [start, end, "f"])
        }
      } else if lexer.is_quoted(p.draft.src, start) {
        # `si`: a name as it is, never natural wording
        color = known_color(p.draft, val, called)
        if color != nil and color != "" {
          push(p.out, [start, end, color])
        }
      } else {
        if next == "\{" and kind_at(toks, i - 1) == "text" and starts_with(val, "の") {
          # What a block is for, then its function: 「追加」のボタン \{ … }
          start += 1
          val = val[2..len(val)]
        }
        place = n => lexer.after_letters(p.draft.src, start, end, val, n)
        for part in word_colors(p, val, called) {
          push(p.out, [place(part[1]), place(part[2]), part[3]])
        }
      }
    }
    target = still
  }
}

# The colors in a text: the text itself, and the code in its { }.
fn paint_text(p, start, end, parts) {
  at = start
  for part in parts {
    if part[1] == "code" and part[2] > at and part[3] < end {
      push(p.out, [at, part[2] - 1, "s"])
      push(p.out, [part[2] - 1, part[2], "i"])
      toks = lexer.new_tokens()
      broken = []
      draft.read(p.draft, part[2], part[3], toks, broken)
      paint_part(p, part[2], part[3], toks, broken)
      push(p.out, [part[3], part[3] + 1, "i"])
      at = part[3] + 1
    }
  }
  push(p.out, [at, end, "s"])
}

# The colors of a word, relative to its start.
fn word_colors(p, word, called) {
  known = p.words
  if called {
    known = p.called
  }
  if not has(known, word) {
    found = []
    color_word(p.draft, word, 0, called, found)
    known[word] = found
  }
  return known[word]
}

fn color_word(d, word, at, called, out) {
  color = color_of(d, word, called)
  if color != nil {
    if color != "" {
      push(out, [at, at + len(word), color])
    }
    return nil
  }
  # を表示する: a particle written together with what follows.
  particle = natural.leading_particle(word)
  if particle != nil {
    push(out, [at, at + len(particle), "p"])
    color_word(d, word[len(particle) + 1..len(word)], at + len(particle), called, out)
    return nil
  }
  # リストに5: names, numbers and particles written together.
  pieces = natural.split_glued(word, d.own)
  if pieces != nil {
    for piece in pieces {
      color = {number: "n", particle: "p", name: ""}[piece.kind]
      if piece.kind == "name" {
        name = word[piece.start + 1..piece.end]
        if has(d.functions, name) {
          color = "f"
        } else if has(d.classes, name) {
          color = "t"
        }
      }
      if color != "" {
        push(out, [at + piece.start, at + piece.end, color])
      }
    }
    return nil
  }
  # 点が60以上なら, 並べ替えて表示する: words that compare, order or join.
  if any(word, languages.has_kana) {
    # を is never a part of a name that nobody defines (parser.split_objects).
    before = split(word, "を")[1]
    if len(before) < len(word) and before != "" {
      color_word(d, before, at, called, out)
      color_word(d, word[len(before) + 1..len(word)], at + len(before), called, out)
      return nil
    }
    pieces = natural.split_phrase(word, d.own, "start")
    if pieces == nil {
      pieces = natural.split_phrase(word, d.own, "particle")
    }
    if pieces != nil {
      for piece in pieces {
        size = piece.end - piece.start
        color = get(PIECES, piece.kind)
        if natural.is_comparing(piece.val) {
          color = "p"
        }
        if color != nil {
          push(out, [at + piece.start, at + piece.end, color])
        } else if size < len(word) {
          color_word(d, word[piece.start + 1..piece.end], at + piece.start, called, out)
        }
      }
      return nil
    }
  }
  # 변수를: a name with its particle.
  particle = natural.trailing_particle(word)
  if particle != nil {
    size = len(word) - len(particle)
    name = word[1..size]
    if has(d.own, name) or languages.canonical(name) != nil {
      color_word(d, name, at, called, out)
      push(out, [at + size, at + len(word), "p"])
    }
  }
}

# The colors of what natural.split_phrase finds, by the kind of token.
let PIECES = {num: "n", kw: "k", money: "n", date: "n"}

# The color of a whole word: "" when it has none, nil when the word is not
# one that Osumium or the program knows.
fn color_of(d, word, called) {
  color = known_color(d, word, called)
  if color != nil {
    return color
  }
  if natural.is_particle(word) or natural.is_helper(word) {
    return "p"
  }
  # Other words for functions, and verbs with endings: 表示する, show.
  known = natural.resolve(word, d.own)
  if known != nil {
    if known.own {
      return "f"
    }
    return "b"
  }
  return nil
}

# The same for the names of the program and of Osumium alone.
fn known_color(d, word, called) {
  if has(d.modules, word) {
    return "m"
  }
  if has(d.classes, word) {
    return "t"
  }
  if has(d.functions, word) {
    return "f"
  }
  if has(d.names, word) {
    if called {
      return "f"
    }
    return ""
  }
  if languages.canonical(word) != nil {
    return "b"
  }
  if languages.is_constant(word) {
    return "l"
  }
  return nil
}
