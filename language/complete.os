# What can be written where the cursor is: the words that fit what is being
# typed there, the best ones first.
#
# Each is an item {label, kind, insert, select, detail, doc}. The list shows
# `label`; `insert` is written in place of the word being typed, and then the
# characters from select[1] to select[2] of it are selected. `detail` is a
# signature, the shape of an outline or an English word, and `doc` says what
# the item is for.
#
# Kinds: keyword outline builtin function class name constant unit color
# property value.

import "colors"
import "designing"
import "detect"
import "draft"
import "kana"
import "languages"
import "lexer"
import "matrices"
import "windows"
import "names"
import "natural"
import "outlines"
import "swatches"
import "symbols"
import "translate"
import "../runtime/designs"
import "../runtime/tones"
import "../runtime/units"
import "words"

# The list is not longer than this.
let MOST = 60

# The items for the place after `at` characters, for a reader of `page`:
# {start, end, items}. They replace src[start + 1..end].
fn suggest(src, at, page) {
  program = detect.begin(src, page)
  d = draft.new_draft(src)
  # The word being typed. Digits before it are not part of it: in 3k the unit
  # is being typed.
  start = at
  while start > 0 and lexer.is_in_name(lexer.usual(src[start])) {
    start -= 1
  }
  glued = false
  while start < at and (lexer.is_digit(src[start + 1]) or (glued and src[start + 1] == "_")) {
    glued = true
    start += 1
  }
  around = surroundings(d, start, at)
  if around.labelled and at > start + 1 and src[start + 1] == "の" {
    # 「割り勘」の画
    start += 1
  }
  # Whether the word stands after a backtick: `si
  quoted = start > 0 and lexer.usual(src[start]) == lexer.QUOTE
  s = {
    draft: d, typed: lower(lexer.name_at(src, start, at)),
    quoted: quoted, close: at == len(src) or lexer.usual(src[at + 1]) != lexer.QUOTE,
    after_number: around.number or glued, for_unit: around.unit, dot: around.dot,
    parens: around.parens, labelled: around.labelled, blocks: ends_here(src, at),
    language: program.own, found: []
  }
  if s.language == nil {
    # A program that has just begun: the first letters can tell.
    s.language = page
    used = languages.letters_of(src)
    if len(used) > 0 and not (page in used) {
      s.language = used[1]
    }
  }
  named = swatches.typed_from(d, at)
  if named != nil {
    # color("gr, align: "c
    start = named.start
    s.typed = lower(src[start + 1..at])
    if named.kind == "color" {
      offer_colors(s)
    } else {
      offer_values(s, named.kind)
    }
  } else if quoted {
    offer_own_names(s, lexer.name_at(src, start, at))
  } else if not around.silent {
    if s.for_unit or s.after_number {
      offer_units(s)
    }
    if not s.for_unit and not s.dot {
      offer_keywords(s)
      if not s.after_number {
        offer_outlines(s)
      }
    }
    if not s.for_unit and not s.after_number {
      if not s.dot {
        offer_design(s, start)
      }
      offer_own_names(s, lexer.name_at(src, start, at))
      offer_functions(s)
      if not s.dot {
        offer(s, translate.pi_in(s.language), "constant", ["pi"], false, 4,
          {detail: "π = 3.14159…"})
      }
    }
  }
  return {start: start, end: at, items: best(s.found)}
}

# Whether nothing follows in the line but the end of a block, so that a block
# can be put there.
fn ends_here(src, at) {
  while at < len(src) and src[at + 1] in [" ", "\t"] {
    at += 1
  }
  return at == len(src) or src[at + 1] in ["\n", "\r", "\}"]
}

# What may come at a place: nothing (`silent`) in a text or a comment, a unit
# after a number (`number`) or where one has to come (`unit`), a field or a
# function after a point (`dot`). In a sentence such as 「やあ」を表示する
# functions have no parentheses (`parens`). `labelled` tells that a text is
# right before it: 「追加」ボタン.
fn surroundings(d, start, at) {
  around = {
    silent: false, unit: false, number: false, dot: false, parens: true, labelled: false
  }
  painted = colors.paint(d)
  for c in painted {
    if c[1] < at and at <= c[2] {
      if c[3] == "c" or (c[3] == "s" and (at < c[2] or c in d.broken)) {
        around.silent = true
      }
    }
  }
  toks = draft.tokens_at(d, start)
  i = last_before(toks, start)
  if i > 0 {
    kind = toks.kinds[i]
    val = toks.vals[i]
    if kind == "num" or kind == "money" {
      around.number = true
    } else if kind == "op" {
      touching = toks.ends[i] == start
      around.dot = touching and val == "."
      around.unit = val == "->"
      if touching and (val == "/" or val == "*") {
        # km/ …
        k = last_before(toks, toks.starts[i])
        if k > 0 and toks.kinds[k] == "name" {
          around.unit = any(painted, c => c[1] == toks.starts[k] and c[3] == "u")
        }
      }
    } else if kind == "kw" {
      around.unit = val == "to"
      around.parens = val != "を"
    } else if kind == "name" {
      around.parens = not natural.is_particle(val)
    }
    around.labelled = kind == "text"
  }
  if at < len(d.src) and d.src[at + 1] == "(" {
    around.parens = false
  }
  return around
}

# The last token that ends at a place or before it; 0 if there is none.
fn last_before(toks, at) {
  i = len(toks.kinds)
  while i > 0 and toks.ends[i] > at {
    i -= 1
  }
  return i
}

# ------------------------------------------------------------ what fits

# Puts an item in the list if it fits what is typed. It is also found by its
# `aliases`. A shy item only comes when its own first letters are typed:
# words of another language than the program's, and other spellings.
fn offer(s, label, kind, aliases, shy, rank, more) {
  fit = fit_of(lower(label), aliases, s.typed, shy)
  if fit != nil {
    item = {
      label: label, kind: kind, insert: label, select: [len(label), len(label)],
      detail: "", doc: ""
    } + more
    order = ((fit * 2 + one_if(shy)) * 10 + rank) * 1000000 + len(label)
    push(s.found, {order: order, item: item})
  }
}

fn one_if(yes) {
  if yes {
    return 1
  }
  return 0
}

# How well a label fits: 0 is best, nil not at all.
fn fit_of(label, aliases, typed, shy) {
  if typed == "" {
    if shy {
      return nil
    }
    return 1
  }
  if label == typed {
    return 0
  }
  if starts_with(label, typed) {
    return 1 + one_if(shy)
  }
  if shy {
    return nil
  }
  if any(aliases, alias => starts_with(lower(alias), typed)) or is_read_like(label, typed) {
    return 2
  }
  # The letters typed, in their order: rdt is read_text.
  if label[1] != typed[1] {
    return nil
  }
  k = 1
  for c in label {
    if k <= len(typed) and c == typed[k] {
      k += 1
    }
  }
  if k > len(typed) {
    return 3
  }
  return nil
}

# Whether a word is read as it is typed: 画面 as がめん.
fn is_read_like(label, typed) {
  if not kana.is_kana(typed) {
    return false
  }
  read = kana.in_hiragana(typed)
  return any(kana.readings(label), reading => starts_with(reading, read))
}

# The items in order, each only once.
fn best(found) {
  found = sorted(sorted(found, f => f.item.label), f => f.order)
  items = []
  seen = {}
  for f in found {
    item = f.item
    id = join([item.label, item.kind, item.insert], "\n")
    if not has(seen, id) {
      seen[id] = true
      push(items, item)
      if len(items) == MOST {
        break
      }
    }
  }
  return items
}

# ------------------------------------------------------- what there is

fn offer_units(s) {
  # With nothing typed yet, only the shortest ones.
  many = s.typed == "" and not s.for_unit
  for name, theirs in units.every_name() {
    foreign = theirs != nil and not (s.language in theirs)
    offer(s, name, "unit", [], foreign or many and len(name) > 1, 0, {})
  }
}

fn offer_colors(s) {
  for i, one in tones.colors() {
    offer(s, tones.names_in(s.language)[i], "color", tones.names_of(one), false, i, {detail: one[1]})
  }
}

fn offer_values(s, kind) {
  for i, word in designs.words_in(kind, s.language) {
    spelled = designs.names_of(designs.VALUES[kind][i])
    more = {}
    if s.language != "en" {
      more = {detail: spelled[1]}
    }
    offer(s, word, "value", spelled, false, i, more)
  }
}

# What a window, or something in it, can be given to look different: after
# window("Menu", and heading("Tea", size: 20,
fn offer_design(s, start) {
  toks = s.draft.toks
  i = last_before(toks, start)
  if not (names.sign_at(toks, i) in ["(", ","]) {
    return nil
  }
  call = designing.call_before(toks, i, s.draft.own)
  if call == nil {
    return nil
  }
  if call.thing == "design" and len(call.given) == 0 {
    # design(button, …)
    for thing in designs.THINGS {
      name = languages.name_in(thing, s.language)
      if not has(s.draft.own, name) {
        about = languages.ABOUT[thing]
        doc = about.en
        if languages.NOW.reader == "ja" {
          doc = about.ja
        }
        offer(s, name, "builtin", [thing] + about.others, false, 0, {detail: name, doc: doc})
      }
    }
  }
  # What a function needs comes first.
  rank = -1
  if call.first and call.thing != "design" or call.thing == "print" {
    rank = 4
  }
  given = map(call.given, designs.property)
  for i, one in designs.PROPERTIES {
    english = designs.first_of(one[2])
    if designing.fits(english, call.thing) and not (english in given) {
      name = designs.name_in(one[2], s.language)
      value = designing.ABOUT[english].offer
      if value == "\"\"" {
        value = join(quotes_in(s.language))
        select = [len(name) + 3, len(name) + 3]
      } else {
        if value == "true" {
          value = languages.spelled_in("true", s.language)
        }
        select = [len(name) + 2, len(name) + 2 + len(value)]
      }
      offer(s, name, "property", designs.names_of(one[2]), false, rank + i / 100, {
        insert: name + ": " + value, select: select, detail: designing.shape_of(english, s.language),
        doc: designing.told(english)
      })
    }
  }
}

# Those of the program's language, and the English ones, which work in every
# program, once they are typed.
fn offer_keywords(s) {
  for keyword in keys(languages.ROWS) {
    english = languages.spellings(keyword, "en")
    more = {}
    if s.language != "en" {
      more = {detail: join(english, " / ")}
    }
    for n, word in languages.spellings(keyword, s.language) {
      offer(s, word, "keyword", english, n > 1 or s.after_number, 1, more)
    }
    if s.language != "en" {
      for word in english {
        offer(s, word, "keyword", [], true, 1, {})
      }
    }
  }
}

fn offer_outlines(s) {
  for o in outlines.outlines_in(s.language) {
    offer(s, o.word, "outline", [languages.spelled_in(o.keyword, "en")], false, 2,
      {insert: o.text, select: o.select, detail: o.shape})
  }
}

fn offer_own_names(s, typed) {
  d = s.draft
  after_point = d.own
  if s.dot {
    after_point = members_of(d)
  }
  for name in sorted(keys(d.own)) {
    # Not the word being typed itself.
    if has(after_point, name) and (name != typed or count(d.toks.vals, name) > 1) {
      kind = "name"
      word = written(s, name)
      more = {insert: word, select: [len(word), len(word)]}
      if has(d.classes, name) {
        kind = "class"
      } else if has(d.functions, name) {
        kind = "function"
      }
      if kind != "name" {
        made = draft.definition_of(d, name)
        if kind == "function" {
          more += call_of(word, len(made.params) > 0, s.parens)
          more.detail = name + "(" + join(made.params, ", ") + ")"
        }
        more.doc = made.doc
      }
      offer(s, name, kind, [], false, 0, more)
    }
  }
}

# A name of the program: in backticks if it is a keyword too.
fn written(s, name) {
  if s.quoted and s.close {
    return name + lexer.QUOTE
  }
  if not s.quoted and not s.dot and has(s.draft.keywords.words, name) {
    return lexer.QUOTE + name + lexer.QUOTE
  }
  return name
}

# The names that can follow a point: fields, functions, and what is used like
# a field somewhere.
fn members_of(d) {
  found = {} + d.functions
  toks = d.toks
  for i, kind in toks.kinds {
    if kind == "name" {
      if names.sign_at(toks, i - 1) == "." or names.sign_at(toks, i + 1) == ":" {
        found[toks.vals[i]] = true
      }
    }
  }
  if len(d.classes) > 0 {
    note_fields(symbols.symbols_of(d), found)
  }
  return found
}

fn note_fields(all, found) {
  for s in all {
    if s.kind == "field" or s.kind == "method" {
      found[s.name] = true
    }
    note_fields(s.inside, found)
  }
}

fn offer_functions(s) {
  for about in words.FUNCTIONS + for_windows(s) {
    english = about.names[1]
    name = languages.name_in(english, s.language)
    if not has(s.draft.own, name) {
      offer_function(s, about, name, [english] + about.others, false)
      if name != english {
        offer_function(s, about, english, [], true)
      }
    }
  }
  for about in matrices.FUNCTIONS {
    if not has(s.draft.own, about.name) {
      offer_function(s, about, about.name, [], true)
    }
  }
}

# In a program without a window, only the function that makes one.
fn for_windows(s) {
  toks = s.draft.toks
  for i, kind in toks.kinds {
    if kind == "name" {
      name = toks.vals[i]
      if starts_with(name, "の") {
        # 「割り勘」の画面
        name = name[2..len(name)]
      }
      if languages.canonical(name) == "window" and not has(s.draft.own, name) {
        return windows.FUNCTIONS
      }
    }
  }
  return windows.FUNCTIONS[1..1]
}

fn offer_function(s, about, name, aliases, shy) {
  more = call_of(name, not contains(about.sig, "()"), s.parens)
  if about.names[1] == "color" and s.parens and not s.dot {
    # The next thing is to choose one.
    quotes = quotes_in(s.language)
    more = {insert: name + "(" + quotes[1] + quotes[2] + ")", select: [len(name) + 2, len(name) + 2]}
  } else if contains(about.sig, "\{ … \}") and s.parens and not s.dot {
    more = {}
    if s.blocks {
      more = with_block(s, name, about.sig)
    }
  }
  more.detail = about.sig
  if starts_with(about.sig, about.names[1]) {
    more.detail = name + about.sig[len(about.names[1]) + 1..len(about.sig)]
  }
  more.doc = about.en
  if languages.NOW.reader == "ja" {
    more.doc = about.ja
  }
  offer(s, name, "builtin", aliases, shy, 3, more)
}

# A function's name as it is written to call it. The cursor goes between the
# parentheses when it takes arguments, and after them when not.
fn call_of(name, takes, parens) {
  if not parens {
    return {}
  }
  at = len(name) + 2
  if takes {
    at -= 1
  }
  return {insert: name + "()", select: [at, at]}
}

fn quotes_in(language) {
  if language == "ja" {
    return ["「", "」"]
  }
  return ["\"", "\""]
}

# A function with a block after it, to be filled in: button "name" \{ … }.
fn with_block(s, name, sig) {
  head = name
  select = nil
  if contains(sig, "(time)") {
    head += "(" + outlines.blank("1 s", s.language) + ")"
    select = [len(name) + 1, len(name) + 2]
  } else if contains(sig, "(") and not s.labelled {
    quotes = quotes_in(s.language)
    word = outlines.blank("name", s.language)
    head += " " + quotes[1] + word + quotes[2]
    select = [len(name) + 2, len(name) + 2 + len(word)]
  }
  if select == nil {
    at = len(head) + len(" \{\n  ")
    select = [at, at]
  }
  return {insert: head + " \{\n  \n\}", select: select}
}
