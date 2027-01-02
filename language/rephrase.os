# The sentences of a program in other words: as the code that they stand for,
# which `osumium translate` needs for a language without them, or as the
# sentence that the phrasebook has first, which is what `osumium fix --standard`
# writes.

import "languages"
import "lexer"
import "phrasebook"
import "sentences"

# The program with its sentences as code.
fn as_code(src, toks, own, keywords) {
  return said_anew(src, toks, own, keywords, false, code_text)
}

# The program with each sentence as the phrasebook has it first.
fn as_usual(src, toks, own, keywords) {
  return said_anew(src, toks, own, keywords, true, usual_text)
}

# Where the sentences are, also those in the \{ \} of texts: [[start, end], …].
fn ranges(src, toks, own, keywords) {
  found = []
  said_anew(src, toks, own, keywords, true, (part, place) => {
    push(found, [place.start, place.end])
    return nil
  })
  return found
}

fn said_anew(src, toks, own, keywords, every, write) {
  read = sentences.read(src, toks, own, keywords, false, every)
  part = {src: src, own: read.own, keywords: keywords, every: every, write: write}
  return replaced(part, toks, read.places, 0, len(src))
}

# The text of the program from start to end, with these sentences in it, and
# those in its texts, written anew.
fn replaced(part, toks, places, start, end) {
  edits = []
  for place in places {
    text = part.write(part, place)
    if text != nil {
      push(edits, {start: place.start, end: place.end, text: text})
    }
  }
  for i, kind in toks.kinds {
    if kind == "text" and not any(places, place => toks.starts[i] >= place.start and toks.ends[i] <= place.end) {
      push(edits, {start: toks.starts[i], end: toks.ends[i],
        text: text_anew(part, toks.vals[i], toks.starts[i], toks.ends[i])})
    }
  }
  out = []
  pos = start
  for e in sorted(edits, e => e.start) {
    push(out, part.src[pos + 1..e.start])
    push(out, e.text)
    pos = e.end
    # もし点が60以上なら\{: if 点 >= 60 \{
    if pos < end and part.src[pos + 1] == "\{" {
      push(out, " ")
    }
  }
  push(out, part.src[pos + 1..end])
  return join(out)
}

# A text in quotes with the code in its \{ \} written anew.
fn text_anew(part, parts, start, end) {
  out = []
  pos = start
  for piece in parts {
    if piece[1] != "code" {
      continue
    }
    inner = lexer.tokenize(part.src, piece[2], piece[3], part.keywords)
    if inner.mistake != nil {
      continue
    }
    read = sentences.read_value(part.src, inner.toks, part.own, part.keywords, false, part.every)
    push(out, part.src[pos + 1..piece[2]])
    push(out, replaced(part, inner.toks, read.places, piece[2], piece[3]))
    pos = piece[3]
  }
  push(out, part.src[pos + 1..end])
  return join(out)
}

# ------------------------------------------------------------------- as code

# No space before and after these.
let NO_SPACE_BEFORE = [")", "]", ",", ".", "[", "..", "..<", ":"]
let NO_SPACE_AFTER = ["(", "[", ".", "..", "..<"]

fn code_text(part, place) {
  toks = place.toks
  out = ""
  for i, kind in toks.kinds {
    val = toks.vals[i]
    old = is_copied(part, toks, i)
    if i > 1 {
      out += between(part, toks, i, old)
    }
    written = part.src[toks.starts[i] + 1..toks.ends[i]]
    if kind == "text" and old {
      out += text_anew(part, val, toks.starts[i], toks.ends[i])
    } else if kind == "text" {
      out += "\"" + join(map(val, piece => piece[2])) + "\""
    } else if old {
      out += written
    } else if kind != "nl" {
      out += str(val)
    }
  }
  return out
}

# Whether a token is from the program, and not made for a sentence.
fn is_copied(part, toks, i) {
  kind = toks.kinds[i]
  written = part.src[toks.starts[i] + 1..toks.ends[i]]
  if written == "" {
    return false
  }
  if kind == "nl" {
    return trim(written) == "" or not any(written, lexer.is_in_name)
  }
  if kind == "op" {
    return not any(written, lexer.is_in_name)
  }
  if kind == "text" {
    return has(lexer.QUOTES, written[1]) and lexer.QUOTES[written[1]] == written[-1]
  }
  if kind == "name" {
    return lexer.name_at(part.src, toks.starts[i], toks.ends[i]) == toks.vals[i]
  }
  if kind == "kw" {
    word = lexer.name_at(part.src, toks.starts[i], toks.ends[i])
    return get(part.keywords.words, word) == toks.vals[i]
  }
  return not any(written, languages.has_kana)
}

fn between(part, toks, i, old) {
  if old and is_copied(part, toks, i - 1) and toks.starts[i] >= toks.ends[i - 1] {
    gap = part.src[toks.ends[i - 1] + 1..toks.starts[i]]
    if all(split(gap, "\n"), line => trim(line) == "" or starts_with(trim(line), "#")) {
      return gap
    }
  }
  val = toks.vals[i]
  last = toks.vals[i - 1]
  if toks.kinds[i] == "op" and (val in NO_SPACE_BEFORE or val == "%") or
      toks.kinds[i - 1] == "op" and last in NO_SPACE_AFTER and not (toks.kinds[i] == "op" and val == "=>") {
    if val == "[" and toks.kinds[i - 1] in ["op", "kw"] and not (last in ["(", "[", ")", "]"]) {
      return " "
    }
    return ""
  }
  if toks.kinds[i] == "op" and val == "(" and (toks.kinds[i - 1] == "name" or last == ")") {
    return ""
  }
  if last == "-" and toks.kinds[i - 1] == "op" and (i == 2 or toks.kinds[i - 2] == "op" and
      not (toks.vals[i - 2] in [")", "]"])) {
    return ""
  }
  return " "
}

# --------------------------------------------------------- as the usual words

fn usual_text(part, place) {
  written = part.src[place.start + 1..place.end]
  text = said(part, place.line, place.made)
  if text == nil or letters(text) == letters(written) {
    # As it is, but for what is in its texts.
    return inside_anew(part, place)
  }
  return text
}

fn letters(text) {
  return join(filter(chars(text), c => trim(c) != "" and not (c in ["、", ",", "，"])))
}

fn inside_anew(part, place) {
  toks = place.line.r.toks
  out = []
  pos = place.start
  for i in place.first..place.last {
    if toks.kinds[i] == "text" {
      push(out, part.src[pos + 1..toks.starts[i]])
      push(out, text_anew(part, toks.vals[i], toks.starts[i], toks.ends[i]))
      pos = toks.ends[i]
    }
  }
  push(out, part.src[pos + 1..place.end])
  return join(out)
}

# A part of a sentence in the usual words; nil when it has to stay as it is.
fn said(part, line, made) {
  k = made.k
  if k == "raw" {
    return join(map(made.parts, piece => as_written(part, line, piece[1], piece[2])))
  }
  if k == "name" {
    return as_written(part, line, made.from, made.to)
  }
  if k == "field" {
    left = said(part, line, made.a)
    if left == nil {
      return nil
    }
    return left + "の" + as_written(part, line, made.name[1], made.name[2])
  }
  if k == "call" {
    left = said(part, line, made.a)
    if left == nil {
      return nil
    }
    return left + "の" + as_written(part, line, made.f[1], made.f[2])
  }
  if k == "ops" {
    texts = map(made.parts, piece => said(part, line, piece))
    if nil in texts {
      return nil
    }
    if get(made, "tight", false) {
      return join(texts)
    }
    return join(texts, " ")
  }
  if k == "both" {
    a = said(part, line, made.a)
    b = said(part, line, made.b)
    if a == nil or b == nil {
      return nil
    }
    if made.sign == "or" {
      return a + "か、" + b
    }
    if made.a.form.verb {
      return a + "、かつ" + b
    }
    return a + "で、しかも" + b
  }
  if k == "row" {
    return row_said(part, line, made)
  }
  return nil
}

fn as_written(part, line, first, last) {
  place = sentences.place_of(line, first, last)
  toks = line.r.toks
  out = []
  pos = place.start
  for i in line.tokens[first]..line.tokens[last] {
    if toks.kinds[i] == "text" {
      push(out, part.src[pos + 1..toks.starts[i]])
      push(out, text_anew(part, toks.vals[i], toks.starts[i], toks.ends[i]))
      pos = toks.ends[i]
    }
  }
  push(out, part.src[pos + 1..place.end])
  return join(out)
}

fn row_said(part, line, made) {
  form = made.form
  row = form.row
  if get(row, "keep", false) or get(row, "unclear", false) {
    return nil
  }
  if get(row, "made") != nil {
    return said(part, line, made.env[row.made])
  }
  usual = row.say[1]
  if starts_with(usual, "=") {
    usual = usual[2..len(usual)]
  }
  out = []
  pieces = sentences.pieces_of(usual, true)
  for n, piece in pieces {
    if has(piece, "words") {
      word = piece.words[1]
      if "" in piece.words {
        word = ""
      }
      if n == len(pieces) and get(form, "chained", false) {
        word = sentences.going_on(word)[1]
      }
      push(out, word)
      continue
    }
    if not has(made.env, piece.slot) {
      return nil
    }
    value = made.env[piece.slot]
    if value.k == "word" {
      push(out, value.word)
      continue
    }
    text = said(part, line, value)
    if text == nil {
      return nil
    }
    if value.k == "row" and get(value.form, "chained", false) and n < len(pieces) and
        has(pieces[n + 1], "words") and starts_with(pieces[n + 1].words[1], "を") {
      # 並べて + を表で表示する
      pieces[n + 1] = {words: [pieces[n + 1].words[1][2..len(pieces[n + 1].words[1])]]}
    }
    push(out, text)
  }
  if has(form, "verb") {
    push(out, ending(form))
  }
  return join(out)
}

# なら, でなければ, あれば: how a condition ends.
fn ending(form) {
  if not form.verb {
    if form.ends {
      return phrasebook.IF_NOUN[1]
    }
    return ""
  }
  if form.no {
    verb = form.row.no[1]
  } else {
    verb = form.row.verbs[1]
  }
  if not form.ends {
    return verb
  }
  if verb[-1] == "い" or verb in ["ある", "いる"] {
    return sentences.if_forms(verb)[1]
  }
  return verb + phrasebook.IF_VERB[1]
}
