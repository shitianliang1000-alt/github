# Japanese sentences as the code that they stand for, by the phrasebook.
#
#   食費の明細 = 今月の明細から、費目が「食費」の行だけを取り出す
#   食費の明細 = 絞り込み(今月の明細, その行 => その行.費目 == 「食費」)
#
# `read` takes the tokens of a program and gives those of the code. Tokens that
# are made for it stand where the sentence does, so that mistakes show that, and
# what the program wrote keeps its own place. What is no sentence of the
# phrasebook stays as it is.
#
# A line is matched letter by letter, because words have no spaces between them.
# Where that can be done in several ways, these count, in this order: the
# fewest parts of something that Osumium has to guess (明細の金額), the longest
# names first, and the fewest letters in names of columns. A program that can
# still be read in two ways is a mistake.
#
# Names may be in { }, as in 「{名前}さん」: {今月の明細}を表で表示する.

import "languages"
import "lexer"
import "messages"
import "names"
import "natural"
import "phrasebook"
import "../runtime/units"

# What stands in a line for a token that is no word: a character that nobody
# types, with the number of the token's place in `solids`.
let SOLID = 57344
# The longest name that is looked for.
let LONGEST = 60
# How much can be said of one value, one after another.
let DEEPEST = 4
# The parameters in code, by what the phrasebook calls them.
let PARAMETERS = {"値": "その値", "行": "その行", "仲間": "集まり"}
let VALUES = "ABDE"
let NOT_IN_COLUMN = "をがはへ"
# After these a column's name can end.
let AFTER_COLUMN = "をがはにとでの"
# These words too: 残高より大きい.
let BEFORE_MORE = keys(phrasebook.WORDS["以上"]) + ["なら", "だった", "から", "まで"]

# ------------------------------------------------------------- the phrasebook

# The rows, ready for matching: made when the first Japanese program is read.
let BOOK = {made: false}

fn book() {
  if not BOOK.made {
    BOOK.made = true
    BOOK.nouns = rows_of(phrasebook.NOUNS)
    BOOK.values = rows_of(phrasebook.VALUES)
    BOOK.doing = rows_of(phrasebook.DOING)
    BOOK.cases = rows_of(phrasebook.CASES)
    BOOK.patterns = rows_of(phrasebook.PATTERNS)
    BOOK.conditions = []
    for row in phrasebook.CONDITIONS {
      add_condition(row)
    }
    BOOK.chained = []
    for form in BOOK.values {
      add_chained(form)
    }
  }
  return BOOK
}

# One form for each sentence of each row: {row, pieces, sure, old, number},
# where `sure` are the words that a line must have.
fn rows_of(rows) {
  forms = []
  for row in rows {
    for number, said in row.say {
      push(forms, form_of(row, said, number))
    }
  }
  return forms
}

fn form_of(row, said, number) {
  old = starts_with(said, "=")
  if old {
    said = said[2..len(said)]
  }
  return ready({row: row, pieces: pieces_of(said), old: old, number: number, no: false})
}

fn ready(form) {
  form.sure = []
  for k, piece in form.pieces {
    if has(piece, "words") and len(piece.words) == 1 {
      word = piece.words[1]
      if k == 2 and starts_with(word, "を") {
        # Not in 並べて表にする.
        word = word[2..len(word)]
      }
      push(form.sure, word)
    }
  }
  return form
}

# "<A>を[すぐ|]返す" as pieces: {slot}, {table} or {words}; without its 、, unless
# `commas` is true.
fn pieces_of(said, commas = false) {
  pieces = []
  word = ""
  i = 1
  if not commas {
    said = replace(said, "、", "")
  }
  while i <= len(said) {
    c = said[i]
    if c == "<" or c == "[" {
      if word != "" {
        push(pieces, {words: [word]})
        word = ""
      }
      close = ">"
      if c == "[" {
        close = "]"
      }
      end = i
      while said[end] != close {
        end += 1
      }
      inside = said[i + 1..end - 1]
      if c == "[" {
        push(pieces, {words: split(inside, "|")})
      } else if has(phrasebook.WORDS, inside) {
        push(pieces, {slot: inside, table: phrasebook.WORDS[inside]})
      } else {
        push(pieces, {slot: inside})
      }
      i = end
    } else {
      word += c
    }
    i += 1
  }
  if word != "" {
    push(pieces, {words: [word]})
  }
  return pieces
}

# A condition as it stands before something else, and with なら (`ends`).
fn add_condition(row) {
  for number, said in row.say {
    plain = form_of(row, said, number)
    add_verbs(plain, get(row, "verbs"), false)
    if has(row, "no") {
      add_verbs(plain, row.no, true)
    }
  }
}

fn add_verbs(plain, verbs, no) {
  if verbs == nil {
    push(BOOK.conditions, plain + {ends: false, verb: false})
    push(BOOK.conditions, ready(plain + {
      pieces: plain.pieces + [{words: phrasebook.IF_NOUN}], ends: true, verb: false
    }))
    return nil
  }
  ends = []
  for verb in verbs {
    for ending in phrasebook.IF_VERB {
      push(ends, verb + ending)
    }
    ends = ends + if_forms(verb)
  }
  push(BOOK.conditions, ready(plain + {
    pieces: plain.pieces + [{words: verbs}], ends: false, verb: true, no: no
  }))
  push(BOOK.conditions, ready(plain + {
    pieces: plain.pieces + [{words: ends}], ends: true, verb: true, no: no
  }))
}

# あれば and あったら for ある, なければ and なかったら for ない.
fn if_forms(verb) {
  stem = verb[1..len(verb) - 1]
  if verb[-1] == "い" {
    return [stem + "ければ", stem + "かったら"]
  }
  if ends_with(verb, "いる") {
    return [stem + "れば", stem + "たら"]
  }
  return [stem + "れば", stem + "ったら"]
}

# 並べて for 並べる: a sentence that another one goes on from.
fn add_chained(form) {
  last = form.pieces[-1]
  if not has(last, "words") {
    return nil
  }
  words = []
  for word in last.words {
    words = words + going_on(word)
  }
  if len(words) > 0 {
    pieces = form.pieces[1..len(form.pieces) - 1] + [{words: words}]
    push(BOOK.chained, ready(form + {pieces: pieces, old: false, chained: true}))
  }
}

# The forms of a verb that something follows: 取り出して, 取り出し.
let GOING = {
  "す": ["して", "し"], "ぐ": ["いで", "ぎ"], "ぶ": ["んで", "び"], "く": ["いて", "き"]
}

fn going_on(verb) {
  if verb == "" {
    return []
  }
  stem = verb[1..len(verb) - 1]
  if ends_with(verb, "する") {
    stem = verb[1..len(verb) - 2]
    return [stem + "して", stem + "し"]
  }
  if verb[-1] == "る" {
    return [stem + "て", stem]
  }
  return map(get(GOING, verb[-1], []), ending => stem + ending)
}

# ------------------------------------------------------------------ the code

# The code of a row as tokens: {kind, val}, where the kinds are those of
# tokens, and "slot", "table", "fn" and "parameter".
let CODES = {}

fn code_of(code) {
  if not has(CODES, code) {
    CODES[code] = made_code(code)
  }
  return CODES[code]
}

fn made_code(code) {
  # <A> is written as a name for the lexer, and so are @sum and $行.
  text = ""
  i = 1
  while i <= len(code) {
    c = code[i]
    if c == "<" {
      end = index_of(code[i..len(code)], ">")
      if end != nil {
        inside = code[i + 1..i + end - 2]
        turned = ends_with(inside, "~")
        if turned {
          inside = inside[1..len(inside) - 1]
        }
        if has(phrasebook.WORDS, inside) or is_slot(inside) {
          text += " slot_" + inside + " "
          if turned {
            text = text[1..len(text) - len(inside) - 7] + " turn_" + inside + " "
          }
          i += end
          continue
        }
      }
    } else if c == "@" {
      text += "call_"
      i += 1
      continue
    } else if c == "$" {
      text += "given_"
      i += 1
      continue
    }
    text += c
    i += 1
  }
  toks = lexer.tokenize(text, 0, len(text), languages.keywords_in([])).toks
  out = []
  for k, kind in toks.kinds {
    val = toks.vals[k]
    if kind == "name" and contains(val, "_") {
      at = index_of(val, "_")
      push(out, {kind: val[1..at - 1], val: val[at + 1..len(val)]})
    } else if kind != "eof" {
      push(out, {kind: kind, val: val})
    }
  }
  # Whether it has to be in parentheses inside of something else.
  depth = 0
  loose = false
  for token in out {
    if token.kind == "op" {
      if token.val in ["(", "["] {
        depth += 1
      } else if token.val in [")", "]"] {
        depth -= 1
      } else if depth == 0 and token.val != "." {
        loose = true
      }
    } else if token.kind == "kw" and depth == 0 or token.kind in ["slot", "turn"] and depth == 0 and
        has(phrasebook.WORDS, token.val) and token.val in ["以上", "未満"] {
      loose = true
    }
  }
  return {toks: out, loose: loose}
}

fn is_slot(name) {
  return name in ["A", "B", "D", "E", "n", "m", "歩", "T", "T2", "c", "d", "v", "w", "u", "K", "C", "R"]
}

# --------------------------------------------------------------- a program

# The tokens of a program with the sentences in it as code: {toks, mistake,
# own, places}, where `own` has the names of the program, also those that sentences
# give, and `places` are the sentences: {start, end, toks, made}. With `guessing`
# a name that the program does not define is one too. `places` has the sentences
# that parser.os reads too when `every` is true.
fn read(src, toks, own, keywords, guessing = false, every = false) {
  nothing = {toks: toks, mistake: nil, own: own, places: []}
  if not ("ja" in keywords.languages) {
    return nothing
  }
  book()
  again = true
  while again {
    r = reader(src, toks, own, keywords, guessing, every)
    statements(r, 1, len(toks.kinds) + 1, false)
    if r.mistake != nil {
      return nothing + {mistake: r.mistake}
    }
    # A function above can use a name that a sentence below gives.
    again = false
    found = names.defined_in(r.out) + map(names.imported(r.out), at => true)
    for name, how in found {
      if not has(own, name) and not is_parameter(name) {
        own = own + {name: how}
        own[name] = how
        again = true
      }
    }
  }
  if len(r.places) == 0 {
    return nothing + {own: own}
  }
  return {toks: r.out, mistake: nil, own: own, places: r.places}
}

# The same for code that is a value, as in the { } of a text.
fn read_value(src, toks, own, keywords, guessing = false, every = false) {
  nothing = {toks: toks, mistake: nil, own: own, places: []}
  if not ("ja" in keywords.languages) {
    return nothing
  }
  book()
  r = reader(src, toks, own, keywords, guessing, every)
  last = len(toks.kinds)
  value(r, 1, last)
  copy(r, last)
  if r.mistake != nil {
    return nothing + {mistake: r.mistake}
  }
  return {toks: r.out, mistake: nil, own: own, places: r.places}
}

fn is_parameter(name) {
  return any(values(PARAMETERS), word => starts_with(name, word))
}

# What is known while reading. `close` has the place of the bracket that closes
# each one, `labels` what the numbers by name in a value are of: 金額.
fn reader(src, toks, own, keywords, guessing, every) {
  r = {
    src: src, toks: toks, own: own, keywords: keywords, guessing: guessing, every: every,
    out: lexer.new_tokens(), close: {}, labels: {}, places: [], mistake: nil,
    functions: names.after(toks, "fn"), parameters: {}, inside: 0, unborn: nil
  }
  for short, word in PARAMETERS {
    name = word
    n = 1
    while has(own, name) {
      n += 1
      name = word + n
    }
    r.parameters[short] = name
  }
  open = []
  for i, kind in toks.kinds {
    if kind == "op" {
      if toks.vals[i] in ["(", "[", "\{"] {
        push(open, i)
      } else if toks.vals[i] in [")", "]", "\}"] and len(open) > 0 {
        r.close[str(pop(open))] = i
      }
    }
  }
  return r
}

fn is_op(r, i, sign) {
  return i >= 1 and i <= len(r.toks.kinds) and r.toks.kinds[i] == "op" and r.toks.vals[i] == sign
}

fn kind_of(r, i) {
  if i < 1 or i > len(r.toks.kinds) {
    return "eof"
  }
  return r.toks.kinds[i]
}

# The place after the bracket that closes the one at i.
fn past(r, i) {
  return get(r.close, str(i), len(r.toks.kinds)) + 1
}

fn copy(r, i) {
  t = r.toks
  lexer.add(r.out, t.kinds[i], t.vals[i], t.starts[i], t.ends[i], t.spaced[i])
}

# Statements from i on, before `stop`. Those of a match are its cases.
fn statements(r, i, stop, cases) {
  while i < stop and r.mistake == nil {
    if kind_of(r, i) in ["nl", "eof"] or is_op(r, i, ",") {
      copy(r, i)
      i += 1
    } else {
      i = statement(r, i, stop, cases)
    }
  }
}

# Reads one statement, or its first part up to the \{ … \} after it. Returns
# where the next one starts.
fn statement(r, i, stop, cases) {
  end = i
  arrow = nil
  while end < stop and (kind_of(r, end) != "nl" or goes_on(r, i, end)) and kind_of(r, end) != "eof" {
    if is_op(r, end, "\{") and starts_block(r, i, end) {
      break
    }
    if is_op(r, end, "=>") and arrow == nil {
      arrow = end
    }
    if cases and arrow != nil and is_op(r, end, ",") {
      break
    }
    if is_op(r, end, "(") or is_op(r, end, "[") or is_op(r, end, "\{") {
      end = past(r, end)
    } else {
      end += 1
    }
  }
  end = min(end, stop)
  open = end < stop and is_op(r, end, "\{")
  first = len(r.out.kinds)
  if cases and arrow != nil {
    if not attempt(r, i, arrow, BOOK.patterns, false) {
      copy_all(r, i, arrow)
    }
    copy(r, arrow)
    if arrow + 1 < end {
      one_statement(r, arrow + 1, end, open)
    }
  } else if cases and not open and attempt(r, i, end, BOOK.cases, false) {
    # 80以上なら「優」
  } else {
    one_statement(r, i, end, open)
  }
  if not open {
    return max(end, i + 1)
  }
  is_match = false
  for k in first + 1..len(r.out.kinds) {
    if r.out.kinds[k] == "kw" {
      is_match = r.out.vals[k] == "match"
    }
  }
  copy(r, end)
  last = past(r, end) - 1
  statements(r, end + 1, last, is_match)
  if last <= len(r.toks.kinds) and is_op(r, last, "\}") {
    copy(r, last)
  }
  return last + 1
}

# Whether the line that ends here goes on in the next one: 1 +, かつ.
fn goes_on(r, i, end) {
  if end == i {
    return false
  }
  val = r.toks.vals[end - 1]
  if kind_of(r, end - 1) == "op" {
    return not (val in [")", "]", "\}", "\{", "%", ",", ".."])
  }
  return kind_of(r, end - 1) == "kw" and val in ["and", "or", "not", "in"]
}

# Whether the \{ at j starts a block, for a statement that starts at i.
fn starts_block(r, i, j) {
  before = kind_of(r, j - 1)
  if j > i and before == "op" and not (r.toks.vals[j - 1] in [")", "]", "\}", "=>"]) {
    return false
  }
  k = j + 1
  while kind_of(r, k) == "nl" {
    k += 1
  }
  if is_op(r, k + 1, ":") {
    return false
  }
  if is_braced(r, j) {
    # {名前}を表示する, but not if x { y }
    after = kind_of(r, j + 3)
    return after in ["nl", "eof"] and j > i or is_op(r, j + 3, "\}")
  }
  return true
}

# {名前}: one of the program's names in braces.
fn is_braced(r, j) {
  if kind_of(r, j + 1) != "name" or not is_op(r, j + 2, "\}") {
    return false
  }
  return has(r.own, r.toks.vals[j + 1]) or r.guessing and kind_of(r, j + 3) in ["name", "kw"]
}

# A statement, without the block after it when it is `open`.
fn one_statement(r, i, end, open) {
  at = assignment(r, i, end)
  if at != nil {
    copy_all(r, i, at)
    copy(r, at)
    target = nil
    if at - i == 1 or at - i == 2 and kind_of(r, i) == "kw" {
      target = r.toks.vals[at - 1]
    }
    label = nil
    if target != nil and r.toks.vals[at] == "=" and is_unborn(r, target) {
      r.unborn = target
    }
    if open {
      if not attempt(r, at + 1, end, BOOK.doing, true) {
        copy_all(r, at + 1, end)
      }
    } else {
      label = value(r, at + 1, end)
    }
    r.unborn = nil
    if target != nil {
      r.labels[target] = label
    }
    return nil
  }
  if attempt(r, i, end, BOOK.doing, open) {
    return nil
  }
  if kind_of(r, i) == "kw" and i + 1 < end and
      r.toks.vals[i] in ["return", "throw", "expect"] {
    copy(r, i)
    value(r, i + 1, end)
  } else if open or not attempt(r, i, end, BOOK.values, false) {
    copy_all(r, i, end)
  }
}

# Whether the program gives this name for the first time here, and it reads as
# something of another name: 点数の平均 = 点数の平均. What is after the = is then
# that, because the name has no value yet.
fn is_unborn(r, name) {
  return contains(name, "の") and any(1..len(name) - 1, k => name[k] == "の" and has(r.own, name[1..k - 1])) and
    len(filter(1..len(r.out.kinds), k => r.out.kinds[k] == "name" and r.out.vals[k] == name)) < 2
}

# The place of the = of an assignment, or nil.
fn assignment(r, i, end) {
  j = i
  while j < end {
    if kind_of(r, j) == "op" and r.toks.vals[j] in ["=", "+=", "-=", "*=", "/="] {
      return j
    }
    if kind_of(r, j) == "op" and r.toks.vals[j] == "=>" {
      return nil
    }
    if is_op(r, j, "(") or is_op(r, j, "[") or is_op(r, j, "\{") {
      j = past(r, j)
    } else {
      j += 1
    }
  }
  return nil
}

# The tokens before `end` as they are, with what is in their brackets read.
fn copy_all(r, i, end) {
  while i < end and r.mistake == nil {
    if is_op(r, i, "(") or is_op(r, i, "[") or is_op(r, i, "\{") {
      close = min(past(r, i), end) - 1
      group(r, i, close)
      i = close + 1
    } else {
      copy(r, i)
      i += 1
    }
  }
}

fn group(r, i, close) {
  copy(r, i)
  if is_op(r, i, "\{") and starts_block(r, i + 1, i) and not is_braced(r, i) {
    statements(r, i + 1, close, false)
  } else {
    items(r, i + 1, close)
  }
  if close > i {
    copy(r, close)
  }
}

# Values with commas between them, maybe with names: (a, b: c).
fn items(r, i, stop) {
  while i < stop and r.mistake == nil {
    if kind_of(r, i) == "nl" or is_op(r, i, ",") {
      copy(r, i)
      i += 1
      continue
    }
    if is_op(r, i + 1, ":") {
      copy(r, i)
      copy(r, i + 1)
      i += 2
      while kind_of(r, i) == "nl" and i < stop {
        copy(r, i)
        i += 1
      }
    }
    end = i
    arrow = nil
    lines = false
    while end < stop and not is_op(r, end, ",") {
      if is_op(r, end, "=>") and arrow == nil {
        arrow = end
      }
      if kind_of(r, end) == "nl" {
        lines = true
      }
      if is_op(r, end, "(") or is_op(r, end, "[") or is_op(r, end, "\{") {
        end = past(r, end)
      } else {
        end += 1
      }
    }
    end = min(end, stop)
    if arrow != nil {
      copy_all(r, i, arrow)
      copy(r, arrow)
      i = arrow + 1
    }
    if lines or i < end and is_op(r, i, "\{") {
      copy_all(r, i, end)
    } else if i < end {
      value(r, i, end)
    }
    i = max(end, i)
  }
}

# A value. Returns its label.
fn value(r, i, end) {
  if i < end and not attempt(r, i, end, BOOK.values, false) {
    copy_all(r, i, end)
    return label_written(r, i, end)
  }
  if r.mistake == nil and len(r.places) > 0 {
    return r.places[-1].label
  }
  return nil
}

# グループ分け(明細, 行 => 行.費目, 行たち => 合計(行たち.金額)): 金額.
fn label_written(r, i, end) {
  if end - i < 8 or kind_of(r, i) != "name" or languages.canonical(r.toks.vals[i]) != "group" {
    return nil
  }
  if is_op(r, end - 1, ")") and is_op(r, end - 2, ")") and kind_of(r, end - 3) == "name" and
      is_op(r, end - 4, ".") {
    return r.toks.vals[end - 3]
  }
  return nil
}

# -------------------------------------------------------------- one sentence

# Reads the tokens from i to end - 1 as one sentence of these forms, and adds
# what it means. Whether it is one.
fn attempt(r, i, end, forms, open) {
  if end <= i or forms != BOOK.patterns and not may_be_sentence(r, i, end) {
    return false
  }
  line = line_of(r, i, end)
  found = whole(line, forms, open)
  best = nil
  twins = []
  for way in found {
    if best == nil or is_better(way.cost, best.cost) {
      best = way
      twins = []
    } else if not is_better(best.cost, way.cost) {
      push(twins, way)
    }
  }
  if best == nil or not (line.commas or r.every or r.unborn != nil) and is_known(best.made) and
      not is_hidden(r, best.made) {
    return false
  }
  place = {start: r.toks.starts[i], end: r.toks.ends[end - 1]}
  before = len(r.out.kinds)
  places = len(r.places)
  out = r.out
  r.out = lexer.new_tokens()
  r.inside += 1
  emit(r, line, best.made, place)
  made = r.out
  for twin in twins {
    if r.mistake != nil {
      break
    }
    r.out = lexer.new_tokens()
    emit(r, line, twin.made, place)
    if not same_code(made, r.out) and not (get(twin.made, "k") == "row" and best.made.k == "row") {
      two_ways(r, line, place, best.made, twin.made)
    }
  }
  r.out = out
  r.inside -= 1
  for k, kind in made.kinds {
    lexer.add(out, kind, made.vals[k], made.starts[k], made.ends[k], made.spaced[k])
  }
  r.places = r.places[1..places]
  push(r.places, place + {
    toks: made, made: best.made, line: line, label: label_of(r, line, best.made), first: i, last: end - 1
  })
  return true
}

fn same_code(a, b) {
  return a.kinds == b.kinds and a.vals == b.vals and a.starts == b.starts
}

fn two_ways(r, line, place, a, b) {
  r.mistake = {
    message: messages.say("'\{\}' can be read in two ways", [r.src[place.start + 1..place.end]]),
    hint: nil, start: place.start, end: place.end
  }
}

# Whether there is anything to read: a word with kana that is no name.
fn may_be_sentence(r, i, end) {
  for k in i..end - 1 {
    kind = r.toks.kinds[k]
    word = r.toks.vals[k]
    if kind == "name" and (word == r.unborn or not has(r.own, word)) and (any(word, languages.has_kana) or
        any(["以上", "以下", "未満"], start => starts_with(word, start))) {
      return true
    }
    if kind == "kw" and k > i and word in ["repeat", "then", "else", "return", "throw", "を"] {
      return true
    }
    if kind == "op" and word == "\{" and is_braced(r, k) {
      return true
    }
  }
  return kind_of(r, i) == "kw" and r.toks.vals[i] in ["catch", "test", "if", "else"] and end > i + 1
}

# The letters of these tokens, one after another:
#   text      with a character of its own for each token that is no word
#   tokens    the token of each letter, and `offs`, which letter of it it is
#   words     whether a token starts there, or a 、 was before it
#   solids    what each special character stands for: {kind, from, to}
fn line_of(r, i, end) {
  line = {
    r: r, text: "", tokens: [], offs: [], words: [], solids: [], values: {}, nouns: {},
    conditions: {}, chains: {}, commas: false
  }
  parts = []
  k = i
  while k < end {
    kind = r.toks.kinds[k]
    val = r.toks.vals[k]
    letters = nil
    if kind == "name" and not lexer.is_quoted(r.src, r.toks.starts[k]) {
      letters = val
    } else if kind == "kw" {
      letters = lexer.name_at(r.src, r.toks.starts[k], r.toks.ends[k])
    } else if kind == "num" and all(val, c => c >= "0" and c <= "9") {
      letters = val
    } else if kind == "op" and val == "," {
      k += 1
      line.commas = true
      continue
    } else if kind == "op" and val == "<" {
      letters = "＜"
    }
    if letters != nil {
      push(parts, letters)
      for n in 1..len(letters) {
        push(line.tokens, k)
        push(line.offs, n)
        push(line.words, n == 1)
      }
      k += 1
    } else {
      last = k
      what = kind
      if kind == "op" and val in ["(", "[", "\{"] {
        last = min(past(r, k), end) - 1
        what = val
        if val == "\{" and is_braced(r, k) {
          what = "braced"
        }
      }
      push(line.solids, {kind: what, from: k, to: last, val: val})
      push(parts, from_code_point(SOLID + len(line.solids)))
      push(line.tokens, k)
      push(line.offs, 0)
      push(line.words, true)
      k = last + 1
    }
  }
  line.text = join(parts)
  return line
}

fn solid_at(line, i) {
  if i > len(line.text) or line.offs[i] != 0 {
    return nil
  }
  return line.solids[code_point(line.text[i]) - SOLID]
}

# ------------------------------------------------------------------- costs

fn no_cost() {
  return {guessed: 0, names: [], letters: 0}
}

fn with_cost(a, b) {
  return {guessed: a.guessed + b.guessed, names: a.names + b.names, letters: a.letters + b.letters}
}

fn is_better(a, b) {
  if a.guessed != b.guessed {
    return a.guessed < b.guessed
  }
  for k, name in a.names {
    if k > len(b.names) {
      return false
    }
    other = b.names[k]
    if name[1] != other[1] {
      return name[1] < other[1]
    }
    if name[2] != other[2] {
      return name[2] > other[2]
    }
  }
  if len(a.names) != len(b.names) {
    return true
  }
  return a.letters < b.letters
}

# ---------------------------------------------------------------- matching

# All ways to read the whole line.
fn whole(line, forms, open) {
  ways = []
  ends = way => way.at == len(line.text) + 1
  for form in forms {
    if get(form.row, "open", false) == open and
        not any(get(form.row, "words", []), word => has(line.r.own, word)) {
      ways = ways + filter(ways_of(line, form, 1), ends)
    }
  }
  if forms == BOOK.values {
    for way in values_at(line, 1) {
      if ends(way) {
        push(ways, way)
      }
    }
  }
  return ways
}

fn ways_of(line, form, i) {
  if not all(form.sure, word => contains(line.text, word)) {
    return []
  }
  found = []
  follow(line, form.pieces, 1, i, {}, no_cost(), (at, env, cost) => {
    push(found, {at: at, cost: cost, made: {k: "row", form: form, env: env, from: i, to: at - 1}})
  })
  return found
}

# Matches the pieces from the k-th on, and calls `done` for every way.
fn follow(line, pieces, k, i, env, cost, done) {
  if k > len(pieces) {
    done(i, env, cost)
    return nil
  }
  piece = pieces[k]
  text = line.text
  if has(piece, "words") {
    for word in piece.words {
      if is_at(text, i, word) {
        follow(line, pieces, k + 1, i + len(word), env, cost, done)
      }
    }
    return nil
  }
  slot = piece.slot
  if has(piece, "table") {
    for word, means in piece.table {
      if is_at(text, i, word) {
        next = copy_map(env)
        next[slot] = {k: "word", word: word, means: means}
        follow(line, pieces, k + 1, i + len(word), next, cost, done)
      }
    }
    return nil
  }
  goes = (way) => {
    next = copy_map(env)
    next[slot] = way.made
    follow(line, pieces, k + 1, way.at, next, with_cost(cost, way.cost), done)
  }
  if k == 1 and slot == "A" and len(pieces) > 1 and has(pieces[2], "words") {
    # 並べて表示する: what is before is what を stands after.
    rest = filter(pieces[2].words, word => starts_with(word, "を"))
    if len(rest) > 0 {
      tail = [{words: map(rest, word => word[2..len(word)])}] + pieces[3..len(pieces)]
      for way in chains_at(line, i) {
        next = {A: way.made}
        follow(line, tail, 1, way.at, next, with_cost(cost, way.cost), done)
      }
    }
  }
  for way in slot_ways(line, slot, i, pieces, k) {
    goes(way)
  }
}

fn copy_map(m) {
  return m + {}
}

fn is_at(text, i, word) {
  if word == "" {
    return true
  }
  last = i + len(word) - 1
  return last <= len(text) and text[i] == word[1] and text[i..last] == word
}

fn slot_ways(line, slot, i, pieces, k) {
  if i > len(line.text) {
    return []
  }
  if contains(VALUES, slot) {
    return values_at(line, i)
  }
  if slot in ["n", "m"] {
    return filter(operands(line, i), way => not get(way.made, "amount", false))
  }
  if slot == "歩" {
    return filter(operands(line, i), way => text_of(line, way.made) != "1")
  }
  if slot == "T" or slot == "T2" {
    solid = solid_at(line, i)
    if solid != nil and solid.kind == "text" {
      return [{at: i + 1, cost: no_cost(), made: {k: "raw", parts: [[i, i]]}}]
    }
    return []
  }
  if slot in ["c", "d", "v", "w"] {
    return names_at(line, i, slot in ["v", "w"], pieces, k)
  }
  if slot == "u" {
    return units_at(line, i, pieces, k)
  }
  if slot == "K" or slot == "C" {
    return conditions_at(line, i, slot == "C")
  }
  if slot == "R" {
    return rest_at(line, i)
  }
  return []
}

fn text_of(line, made) {
  if made.k != "raw" {
    return nil
  }
  return join(map(made.parts, part => line.text[part[1]..part[2]]))
}

# The names of a column or new names that can be here, before what follows.
fn names_at(line, i, is_new, pieces, k) {
  found = []
  text = line.text
  if line.offs[i] == 0 or is_digit(text[i]) {
    return found
  }
  end = i
  while end <= len(text) and line.offs[end] != 0 and text[end] != "＜" {
    c = text[end]
    if c == "を" or not is_new and contains(NOT_IN_COLUMN, c) {
      break
    }
    if is_new and c == "と" and get(pieces[min(k + 1, len(pieces))], "words", [""])[1] != "と" and
        get(pieces[min(k + 1, len(pieces))], "words", [""])[1] != "" {
      break
    }
    # A name does not go on after 、 or a space.
    if end > i and line.words[end] and not (is_digit(c) and line.tokens[end] == line.tokens[end - 1]) {
      break
    }
    if k == len(pieces) or comes_next(line, pieces[k + 1], end + 1) {
      push(found, {
        at: end + 1, made: {k: "name", from: i, to: end}, cost: no_cost() + {letters: end - i + 1}
      })
    }
    end += 1
  }
  return found
}

fn comes_next(line, piece, i) {
  if has(piece, "table") {
    return any(keys(piece.table), word => is_at(line.text, i, word))
  }
  if has(piece, "words") {
    return any(piece.words, word => is_at(line.text, i, word))
  }
  return i <= len(line.text)
}

fn is_digit(c) {
  return c >= "0" and c <= "9"
}

fn units_at(line, i, pieces, k) {
  found = []
  end = i
  while end <= len(line.text) and line.offs[end] != 0 {
    word = line.text[i..end]
    if units.is_known(word) {
      push(found, {at: end + 1, made: {k: "raw", parts: [[i, end]]}, cost: no_cost()})
    }
    end += 1
  }
  return found
}

# What a case does: 「優」, 「優」を返す.
fn rest_at(line, i) {
  found = []
  last = len(line.text) + 1
  for form in BOOK.doing {
    if not get(form.row, "open", false) and not (form.row.code == "<A> = <B>") {
      found = found + filter(ways_of(line, form, i), way => way.at == last)
    }
  }
  return found + filter(values_at(line, i), way => way.at == last) + whole_from(line, i, last)
}

fn whole_from(line, i, last) {
  found = []
  for form in BOOK.values {
    found = found + filter(ways_of(line, form, i), way => way.at == last)
  }
  return found
}

# Sentences that go on: 大きい順に並べて.
fn chains_at(line, i) {
  key = str(i)
  if not has(line.chains, key) {
    line.chains[key] = []
    found = []
    for form in BOOK.chained {
      if has(form.row, "file") or has(form.row, "unclear") {
        continue
      }
      found = found + ways_of(line, form, i)
    }
    line.chains[key] = found
  }
  return line.chains[key]
}

# ------------------------------------------------------------ conditions

fn conditions_at(line, i, ends) {
  key = str(i) + str(ends)
  if has(line.conditions, key) {
    return line.conditions[key]
  }
  line.conditions[key] = []
  found = []
  for form in BOOK.conditions {
    if form.ends == ends {
      found = found + ways_of(line, form, i)
    }
  }
  # 年齢が18以上で、しかも会員なら
  if i == 1 or ends {
    for form in BOOK.conditions {
      if form.ends {
        continue
      }
      for way in ways_of(line, form, i) {
        for joint in phrasebook.JOINS {
          for word in joint.say {
            if is_at(line.text, way.at, word) and way.at + len(word) <= len(line.text) {
              for other in conditions_at(line, way.at + len(word), ends) {
                push(found, {
                  at: other.at, cost: with_cost(way.cost, other.cost),
                  made: {k: "both", sign: joint.code, a: way.made, b: other.made}
                })
              }
            }
          }
        }
      }
    }
  }
  line.conditions[key] = found
  return found
}

# ---------------------------------------------------------------- values

# The values that can start at a letter, each as far as it can go.
fn values_at(line, i) {
  key = str(i)
  if has(line.values, key) {
    return line.values[key]
  }
  line.values[key] = []
  found = []
  starts = operands(line, i)
  for form in BOOK.nouns {
    if form.pieces[1].slot == "n" {
      starts = starts + ways_of(line, form, i)
    }
  }
  for way in starts {
    more_of(line, way, 0, found)
  }
  # a + b
  all = []
  for way in found {
    push(all, way)
    solid = solid_at(line, way.at)
    if solid != nil and solid.kind == "op" and
        solid.val in ["+", "-", "*", "/", "==", "!=", ">=", "<=", ">", "^"] {
      for other in values_at(line, way.at + 1) {
        push(all, {
          at: other.at, cost: with_cost(way.cost, other.cost),
          made: {k: "ops", parts: [way.made, {k: "raw", parts: [[way.at, way.at]]}, other.made]}
        })
      }
    }
  }
  line.values[key] = all
  return all
}

# A value, and what can be said of it: 明細の件数, 点数の2番目.
fn more_of(line, way, depth, found) {
  push(found, way)
  i = way.at
  if depth >= DEEPEST or i > len(line.text) {
    return nil
  }
  solid = solid_at(line, i)
  if solid != nil {
    if solid.kind == "[" or solid.kind == "(" and get(way.made, "calls", false) {
      more_of(line, {
        at: i + 1, cost: way.cost, made: {k: "ops", parts: [way.made, {k: "raw", parts: [[i, i]]}], tight: true}
      }, depth + 1, found)
    } else if solid.kind == "op" and solid.val == "." and i < len(line.text) {
      for end in name_ends(line, i + 1) {
        more_of(line, {
          at: end + 1, cost: way.cost,
          made: {k: "ops", tight: true, parts: [way.made, {k: "raw", parts: [[i, i], [i + 1, end]]}]}
        }, depth + 1, found)
      }
    }
    return nil
  }
  for form in BOOK.nouns {
    pieces = form.pieces
    if pieces[1].slot != "A" or not comes_next(line, pieces[2], i) or
        not all(form.sure, word => contains(line.text, word)) {
      continue
    }
    follow(line, pieces, 2, i, {A: way.made}, way.cost, (at, env, cost) => {
      more_of(line, {at: at, cost: cost, made: {k: "row", form: form, env: env, from: i, to: at - 1}},
        depth + 1, found)
    })
  }
  if line.text[i] == "の" and i < len(line.text) and line.offs[i + 1] != 0 {
    for end in name_ends(line, i + 1) {
      word = line.text[i + 1..end]
      if word == "それぞれ" and not has(line.r.own, word) {
        # 点数のそれぞれに5を足す
        continue
      }
      cost = way.cost
      if has(line.r.functions, word) {
        # 21の倍: a function of the program
        made = {k: "call", f: [i + 1, end], a: way.made}
      } else {
        made = {k: "field", a: way.made, name: [i + 1, end]}
        cost = with_cost(cost, no_cost() + {letters: len(word)})
        if languages.canonical(word) == nil and not has(natural.OTHERS, word) {
          cost.guessed += 1
        }
      }
      more_of(line, {at: end + 1, cost: cost, made: made}, depth + 1, found)
    }
  }
}

# Where a name that starts here can end: before a particle, or at the end.
fn name_ends(line, i) {
  text = line.text
  ends = []
  end = i
  while end <= len(text) and line.offs[end] != 0 {
    if end > i and line.words[end] {
      break
    }
    if end == len(text) or line.offs[end + 1] == 0 or line.words[end + 1] {
      push(ends, end)
      break
    }
    if contains(AFTER_COLUMN, text[end + 1]) or has(line.r.functions, text[i..end]) or
        any(BEFORE_MORE, word => is_at(text, end + 1, word)) {
      push(ends, end)
    }
    if contains("をがは", text[end + 1]) {
      break
    }
    end += 1
  }
  return ends
}

let CONSTANTS = ["はい", "いいえ", "なし", "真", "偽", "無", "無し", "自分"]

# A name, a number, a text, or what is in brackets.
fn operands(line, i) {
  key = str(i)
  if i > len(line.text) {
    return []
  }
  if has(line.nouns, key) {
    return line.nouns[key]
  }
  r = line.r
  text = line.text
  found = []
  add = (at, parts, more, cost) => {
    push(found, {at: at, cost: cost, made: {k: "raw", parts: parts} + more})
  }
  solid = solid_at(line, i)
  if solid != nil {
    if solid.kind in ["text", "date", "money", "(", "[", "\{", "name"] {
      add(i + 1, [[i, i]], {calls: solid.kind == "name"}, no_cost())
    } else if solid.kind == "num" {
      add(i + 1, [[i, i]], {}, no_cost())
      amounts(line, i + 1, [[i, i]], add)
    } else if solid.kind == "braced" {
      size = len(r.toks.vals[solid.from + 1])
      add(i + 1, [[i, i]], {braced: true}, no_cost() + {names: [[i, size]]})
    } else if solid.kind == "op" and solid.val == "-" and i < len(text) {
      for way in operands(line, i + 1) {
        if way.made.k == "raw" {
          add(way.at, [[i, i]] + way.made.parts, {loose: true}, way.cost)
        }
      }
    }
    line.nouns[key] = found
    return found
  }
  if is_digit(text[i]) {
    end = i
    while end < len(text) and is_digit(text[end + 1]) and line.offs[end + 1] != 0 {
      end += 1
    }
    add(end + 1, [[i, end]], {}, no_cost())
    amounts(line, end + 1, [[i, end]], add)
    line.nouns[key] = found
    return found
  }
  # The program's names, and words for values.
  end = i
  while end <= len(text) and end - i < LONGEST and line.offs[end] != 0 and (end == i or not line.words[end]) {
    word = text[i..end]
    calls = end < len(text) and line.offs[end + 1] == 0 and solid_at(line, end + 1).kind == "("
    how = get(r.own, word)
    if how != nil and how != "key" and (calls or word != r.unborn) and not is_particle(line, i, end) {
      add(end + 1, [[i, end]], {calls: calls}, no_cost() + {names: [[i, end - i + 1]]})
    } else if word in CONSTANTS or has(natural.MOMENTS, word) {
      add(end + 1, [[i, end]], {}, no_cost() + {names: [[i, end - i + 1]]})
    } else if calls and (languages.canonical(word) != nil or has(natural.OTHERS, word)) {
      add(end + 1, [[i, end]], {calls: true}, no_cost() + {names: [[i, end - i + 1]]})
    }
    end += 1
  }
  if r.guessing and len(found) == 0 {
    for end in guesses(line, i) {
      add(end, [[i, end - 1]], {}, no_cost() + {guessed: 2, letters: end - i})
    }
  }
  line.nouns[key] = found
  return found
}

# Whether the program's name that is here is only one letter of a word.
fn is_particle(line, i, end) {
  return end == i and line.text[i] in "をがはにとでのへ"
}

# Where a name that nobody has defined may end: before a particle.
fn guesses(line, i) {
  text = line.text
  found = []
  end = i
  while end <= len(text) and line.offs[end] != 0 and (end == i or not line.words[end]) {
    if end > i and contains("をがはにとでか", text[end]) or end > i + 1 and is_at(text, end, "から") {
      push(found, end)
      if contains("をが", text[end]) {
        return found
      }
    }
    end += 1
  }
  if end > i {
    push(found, end)
  }
  return found
}

# The units after a number: 100円, 1時間30分, 20%.
fn amounts(line, i, parts, add) {
  solid = solid_at(line, i)
  if solid != nil {
    if solid.kind == "op" and solid.val == "%" {
      add(i + 1, parts + [[i, i]], {amount: true}, no_cost())
    }
    return nil
  }
  text = line.text
  end = i
  while end <= len(text) and end - i < 8 and line.offs[end] != 0 and not is_digit(text[end]) {
    word = text[i..end]
    unit = units.is_known(word)
    if unit or end - i < 3 and not any(word, languages.has_kana) {
      cost = no_cost()
      if not unit {
        cost.letters = 10
      }
      add(end + 1, parts + [[i, end]], {amount: true}, cost)
      if unit and end < len(text) and is_digit(text[end + 1]) {
        last = end + 1
        while last < len(text) and is_digit(text[last + 1]) and line.offs[last + 1] != 0 {
          last += 1
        }
        amounts(line, last + 1, parts + [[i, end], [end + 1, last]], add)
      }
    }
    end += 1
  }
}

# --------------------------------------------------- what parser.os can read

# Whether all of a sentence is for parser.os: its own sentences, and values.
fn is_known(made) {
  k = made.k
  if k == "row" {
    return made.form.old and all(values(made.env), is_known)
  }
  if k == "ops" {
    return all(made.parts, is_known)
  }
  if k == "field" {
    return is_known(made.a)
  }
  if k == "both" {
    return is_known(made.a) and is_known(made.b) and not get(made, "new", true)
  }
  return k in ["word", "name"] or k == "raw" and not get(made, "braced", false)
}

# Whether a function in it has the name of something in the program that is no
# function: 合計 = 合計する(点数), and then 明細を合計する.
fn is_hidden(r, made) {
  if made.k == "ops" {
    return any(made.parts, part => is_hidden(r, part))
  }
  if made.k == "field" {
    return is_hidden(r, made.a)
  }
  if made.k == "both" {
    return is_hidden(r, made.a) or is_hidden(r, made.b)
  }
  if made.k != "row" {
    return false
  }
  return any(values(made.env), part => is_hidden(r, part)) or
    any(code_of(made.form.row.code).toks, token => token.kind == "call" and hides(r, token.val))
}

fn hides(r, english) {
  name = languages.name_in(english, "ja")
  return has(r.own, name) and not has(r.functions, name)
}

# ------------------------------------------------------------- writing code

let BEFORE_ALONE = ["(", "[", ",", "=", "=>", "+=", "-="]
let KEYWORDS_BEFORE = [
  "return", "throw", "expect", "if", "while", "in", "then", "else", "match", "test", "repeat"
]
let AFTER_ALONE = [")", "]", ","]

fn make(r, kind, val, place) {
  spaced = true
  lexer.add(r.out, kind, val, place.start, place.end, spaced)
}

# The place in the program of letters i to j of a line.
fn place_of(line, i, j) {
  r = line.r
  i = max(min(i, len(line.text)), 1)
  j = max(min(j, len(line.text)), 1)
  return {start: edge(line, i, 0), end: edge(line, j, 1)}
}

# The place before (0) or after (1) a letter.
fn edge(line, i, after) {
  r = line.r
  k = line.tokens[i]
  if line.offs[i] == 0 {
    if after == 0 {
      return r.toks.starts[k]
    }
    return r.toks.ends[solid_at(line, i).to]
  }
  word = r.toks.vals[k]
  if r.toks.kinds[k] != "name" {
    return r.toks.starts[k] + line.offs[i] - 1 + after
  }
  return lexer.after_letters(r.src, r.toks.starts[k], r.toks.ends[k], word, line.offs[i] - 1 + after)
}

fn emit(r, line, made, place) {
  if r.mistake != nil {
    return nil
  }
  k = made.k
  if k == "raw" {
    emit_raw(r, line, made)
  } else if k == "ops" {
    for n, part in made.parts {
      wrapped(r, line, part, place, n == 1 and get(made, "tight", false) or n > 1)
    }
  } else if k == "field" {
    wrapped(r, line, made.a, place, true)
    for name in split(line.text[made.name[1]..made.name[2]], "の") {
      here = place_of(line, made.name[1], made.name[2])
      make(r, "op", ".", here)
      make(r, "name", name, here)
    }
  } else if k == "call" {
    here = place_of(line, made.f[1], made.f[2])
    make(r, "name", line.text[made.f[1]..made.f[2]], here)
    make(r, "op", "(", here)
    emit(r, line, made.a, place)
    make(r, "op", ")", here)
  } else if k == "both" {
    wrapped(r, line, made.a, place, true)
    make(r, "kw", made.sign, place)
    wrapped(r, line, made.b, place, true)
  } else if k == "name" {
    here = place_of(line, made.from, made.to)
    make(r, "name", line.text[made.from..made.to], here)
  } else {
    emit_row(r, line, made, place)
  }
}

# In parentheses, when it is code that would be taken apart without them.
fn wrapped(r, line, made, place, among_others) {
  if among_others and is_loose(made) {
    here = reach(line, made, place)
    make(r, "op", "(", here + {end: here.start})
    emit(r, line, made, place)
    make(r, "op", ")", here)
  } else {
    emit(r, line, made, place)
  }
}

fn reach(line, made, place) {
  if made.k == "raw" {
    return place_of(line, made.parts[1][1], made.parts[-1][2])
  }
  if made.k == "row" {
    return place_of(line, made.from, made.to)
  }
  return place
}

fn is_loose(made) {
  if made.k == "raw" {
    return get(made, "loose", false)
  }
  if made.k == "ops" {
    return not get(made, "tight", false)
  }
  if made.k == "row" {
    return made.form.no or code_of(made.form.row.code).loose
  }
  return made.k == "both"
}

fn emit_raw(r, line, made) {
  for part in made.parts {
    solid = solid_at(line, part[1])
    if solid != nil {
      if solid.kind == "braced" {
        copy(r, solid.from + 1)
      } else if solid.to > solid.from {
        group(r, solid.from, solid.to)
      } else {
        copy(r, solid.from)
      }
      continue
    }
    k = line.tokens[part[1]]
    word = line.text[part[1]..part[2]]
    size = part[2] - part[1] + 1
    if line.offs[part[1]] == 1 and (part[2] == len(line.tokens) or line.tokens[part[2] + 1] != k) {
      copy(r, k)
    } else {
      here = place_of(line, part[1], part[2])
      kind = "name"
      val = word
      if is_digit(word[1]) {
        kind = "num"
      } else if not has(r.own, word) and has(r.keywords.words, word) {
        kind = "kw"
        val = r.keywords.words[word]
      }
      spaced = line.offs[part[1]] == 1 and r.toks.spaced[k]
      lexer.add(r.out, kind, val, here.start, here.end, spaced)
    }
  }
}

fn emit_row(r, line, made, place) {
  form = made.form
  row = form.row
  if get(row, "unclear", false) {
    unclear(r, line, made, place)
    return nil
  }
  code = row.code
  if has(row, "file") {
    code = file_code(r, line, made, place)
    if code == nil {
      return nil
    }
  }
  if has(row, "place") and not is_target(made.env[row.place]) {
    r.mistake = {
      message: messages.say("cannot assign to this"), hint: nil, start: place.start, end: place.end
    }
    return nil
  }
  if has(row, "labelled") {
    label = label_of(r, line, made.env.A)
    if label != nil {
      column = line.text[made.env.c.from..made.env.c.to]
      if column != label {
        here = place_of(line, made.env.c.from, made.env.c.to)
        r.mistake = {
          message: messages.say("there is no '\{\}' here, only '\{\}'", [column, label]),
          hint: messages.say("did you mean '\{\}'?", [label]), start: here.start, end: here.end,
          fixes: [here + {text: label}]
        }
        return nil
      }
      code = row.labelled
    }
  }
  toks = code_of(code).toks
  if form.no {
    make(r, "kw", "not", place)
    if code_of(code).loose {
      make(r, "op", "(", place)
    }
  }
  for n, token in toks {
    kind = token.kind
    val = token.val
    if kind == "slot" {
      emit_slot(r, line, made, val, place, toks, n)
    } else if kind == "turn" {
      make(r, "op", phrasebook.TURNED[made.env[val].means], place)
    } else if kind == "call" {
      make(r, "name", name_for(r, val), place)
    } else if kind == "given" {
      make(r, "name", r.parameters[val], place)
    } else {
      make(r, kind, val, place)
    }
  }
  if form.no and code_of(code).loose {
    make(r, "op", ")", place)
  }
}

fn is_target(made) {
  return made.k in ["field", "raw"] or made.k == "row" and ends_with(made.form.row.code, "]") or
    made.k == "ops" and get(made, "tight", false)
}

fn emit_slot(r, line, made, slot, place, toks, n) {
  part = made.env[slot]
  if part.k == "word" {
    means = part.means
    if slot == "順" {
      make(r, "text", [["lit", means]], place)
    } else if has(languages.ABOUT, means) {
      make(r, "name", name_for(r, means), place)
    } else {
      make(r, "op", means, place)
    }
    return nil
  }
  if slot in ["c", "d"] {
    here = place_of(line, part.from, part.to)
    for k, name in split(line.text[part.from..part.to], "の") {
      if k > 1 {
        make(r, "op", ".", here)
      }
      make(r, "name", name, here)
    }
    return nil
  }
  if slot == "T2" {
    solid = solid_at(line, part.parts[1][1])
    parts = r.toks.vals[solid.from]
    make(r, "name", join(map(filter(parts, p => p[1] == "lit"), p => p[2])),
      place_of(line, part.parts[1][1], part.parts[1][2]))
    return nil
  }
  before = n == 1 or toks[n - 1].kind == "op" and toks[n - 1].val in BEFORE_ALONE or
    toks[n - 1].kind == "kw" and toks[n - 1].val in KEYWORDS_BEFORE
  after = n == len(toks) or toks[n + 1].kind == "op" and toks[n + 1].val in AFTER_ALONE + ["=", "+=", "-=", "=>"] or
    toks[n + 1].kind == "kw" and toks[n + 1].val in ["then", "else"]
  wrapped(r, line, part, place, not (before and after))
}

# A name that means this built-in function in the program.
fn name_for(r, english) {
  for language in ["ja"] + languages.words.LANGUAGES {
    name = languages.name_in(english, language)
    if not has(r.own, name) {
      return name
    }
  }
  return english
}

# What the numbers in a value are of: 金額, in numbers that were added up by 費目.
fn label_of(r, line, made) {
  if made.k == "raw" and len(made.parts) == 1 {
    word = line.text[made.parts[1][1]..made.parts[1][2]]
    if get(made, "braced", false) {
      word = r.toks.vals[solid_at(line, made.parts[1][1]).from + 1]
    }
    return get(r.labels, word)
  }
  if made.k != "row" {
    return nil
  }
  row = made.form.row
  if not has(row, "label") {
    if has(row, "labelled") {
      return label_of(r, line, made.env.A)
    }
    return nil
  }
  if row.label == "d" {
    return line.text[made.env.d.from..made.env.d.to]
  }
  return row.label
}

# 小数第2位で四捨五入する: some keep the second digit, and some do not.
fn unclear(r, line, made, place) {
  digit = text_of(line, made.env.n)
  word = made.env["切り捨てる"].word
  ways = []
  if digit != nil and is_digit(digit) {
    for kept in [num(digit) - 1, num(digit)] {
      if kept > 0 {
        push(ways, "小数第" + kept + "位まで" + word)
      } else {
        push(ways, "1単位で" + word)
      }
    }
  }
  r.mistake = {
    message: messages.say("'\{\}' can be read in two ways", [r.src[place.start + 1..place.end]]),
    hint: nil, start: place.start, end: place.end
  }
  if len(ways) == 2 {
    r.mistake.hint = messages.say("write \{\} or \{\}", ways)
  }
}

# -------------------------------------------------------------------- files

# The ending of a file's name: csv of "data/家計簿.csv", and of a name that the
# program gives only to texts that end so. nil when that is not known.
fn ending_of(r, line, made) {
  if made.k != "raw" or len(made.parts) != 1 {
    return nil
  }
  solid = solid_at(line, made.parts[1][1])
  if solid != nil and solid.kind == "text" {
    return ending_in(r, solid.from)
  }
  if solid != nil and solid.kind == "braced" {
    return ending_named(r, r.toks.vals[solid.from + 1])
  }
  return ending_named(r, line.text[made.parts[1][1]..made.parts[1][2]])
}

fn ending_named(r, name) {
  found = nil
  toks = r.toks
  for i, val in toks.vals {
    if toks.kinds[i] != "name" or val != name {
      continue
    }
    if is_op(r, i + 1, "=") and kind_of(r, i + 2) == "text" and kind_of(r, i + 3) in ["nl", "eof"] {
      ending = ending_in(r, i + 2)
      if ending == nil or found != nil and ending != found {
        return nil
      }
      found = ending
    } else if is_op(r, i + 1, "=") or is_op(r, i + 1, "=>") or is_parameter_at(r, i) {
      return nil
    }
  }
  return found
}

# Whether this name is in the brackets after 関数 and its name.
fn is_parameter_at(r, i) {
  k = i
  while k > 1 and not is_op(r, k, "(") and kind_of(r, k) != "nl" {
    k -= 1
  }
  return k > 2 and is_op(r, k, "(") and kind_of(r, k - 2) == "kw" and r.toks.vals[k - 2] == "fn"
}

fn ending_in(r, i) {
  last = r.toks.vals[i][-1]
  if last[1] != "lit" or not contains(last[2], ".") {
    return nil
  }
  return lower(split(last[2], ".")[-1])
}

fn file_code(r, line, made, place) {
  what = made.form.row.file
  if what == "import" {
    if ending_of(r, line, made.env.T) == "os" {
      return "import <T>"
    }
    r.mistake = {
      message: messages.say("the function to call is missing at the end"), hint: nil,
      start: place.start, end: place.end
    }
    return nil
  }
  file = made.env.A
  if what == "write" {
    file = made.env.B
  }
  ending = ending_of(r, line, file)
  if what == "read" {
    if ending in ["csv", "tsv"] {
      return "@read_csv(<A>)"
    }
    if ending == "json" {
      return "@json_parse(@read_text(<A>))"
    }
    if ending != nil {
      return "@read_text(<A>)"
    }
    ways = ["read_csv", "read_text"]
  } else {
    if ending in ["csv", "tsv"] {
      return "@write_csv(<B>, <A>)"
    }
    if ending == "json" {
      return "@write_text(<B>, @json_text(<A>))"
    }
    if ending != nil {
      return "@write_text(<B>, <A>)"
    }
    ways = ["write_csv", "write_text"]
  }
  r.mistake = {
    message: messages.say("the name of the file does not show how to read it"),
    hint: messages.say("write \{\} or \{\}", map(ways, way => name_for(r, way) + "(…)")),
    start: place.start, end: place.end
  }
  return nil
}
