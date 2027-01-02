# `osumium translate`: the same program, in another of the seven languages.
#
# Keywords, the names of built-in functions and the names of permissions are
# written anew. What the program chose itself stays as it is: names, texts,
# comments, units and layout. The result means the same: whatever could be a
# name of the program's is left alone, a name that is a keyword in the new
# language is put in backticks, and Japanese word order is turned around:
#
#   if score >= 60 { … }   ⇄  もし score >= 60 なら { … }
#   return x * 2           ⇄  x * 2 を 返す
#   while n < 10 { … }     ⇄  n < 10 の間 { … }
#   repeat 3 { … }         ⇄  3回 繰り返す { … }
#   for x in xs { … }      ⇄  それぞれ x を xs から { … }
#
# Natural wording is written the usual way: 「こんにちは」を表示する becomes
# print(「こんにちは」).

import "designing"
import "detect"
import "languages"
import "lexer"
import "names"
import "natural"
import "parser"
import "permissions"
import "rephrase"
import "tree"
import "../runtime/designs"
import "../runtime/units"

# Pi in each language, in the order of words.LANGUAGES.
let PI = ["pi", "円周率", "圆周率", "원주율", "pi", "pi", "pi"]

# {text, mistake}: the program src in the language `into`, or what is wrong with
# it. `load(file)` gives the text of a file that the program imports, or nil;
# `folder` is where the program is. With `standard`, the program stays in its
# language and is written the usual way.
fn translate(src, into, load, folder, standard = false) {
  keywords = detect.keywords_of(src)
  found = lexer.tokenize(src, 0, len(src), keywords)
  if found.mistake != nil {
    return {text: nil, mistake: found.mistake}
  }
  parsed = parser.parse(src, found.toks, keywords)
  if parsed.mistake != nil {
    return {text: nil, mistake: parsed.mistake}
  }
  own = parsed.own
  # Sentences of the phrasebook: as code for another language, in the usual words
  # with `standard`, and else as they are.
  kept = []
  if "ja" in keywords.languages {
    if standard or into != "ja" {
      if standard {
        src = rephrase.as_usual(src, found.toks, own, keywords)
      } else {
        src = rephrase.as_code(src, found.toks, own, keywords)
      }
      found = lexer.tokenize(src, 0, len(src), keywords)
      if found.mistake == nil {
        parsed = parser.parse(src, found.toks, keywords)
      }
      if found.mistake != nil or parsed.mistake != nil {
        return {text: nil, mistake: first_of(found.mistake, parsed.mistake)}
      }
      own = parsed.own
    }
    if standard or into == "ja" {
      kept = rephrase.ranges(src, found.toks, own, keywords)
    }
  }
  runs = []
  add_runs(src, parser.split_words(src, found.toks, own, keywords), own, keywords, runs)
  known = names_of_program(parsed.tree, load, folder)
  properties = properties_in(parsed.tree, own)
  # The words of the result decide which keywords it has, so names that need
  # backticks may show only in the result.
  used = [into]
  while true {
    t = {
      src: src, to: into, own: own, known: known, info: parsed.info, properties: properties,
      keywords: languages.keywords_in(used), langs: used, skip: {}, kept: kept,
      commands: {}, edits: [], standard: standard
    }
    out = with_pragma(write(t, runs, standard), into)
    more = filter(detect.languages_of(out), l => not (l in used))
    if len(more) == 0 {
      return {text: out, mistake: nil}
    }
    used = used + more
  }
}

fn first_of(a, b) {
  if a == nil {
    return b
  }
  return a
}

# The tokens of the program and of the code in every { } of its texts.
fn add_runs(src, toks, own, keywords, runs) {
  push(runs, toks)
  for i, kind in toks.kinds {
    if kind != "text" {
      continue
    }
    for part in toks.vals[i] {
      if part[1] == "code" {
        inner = lexer.tokenize(src, part[2], part[3], keywords)
        split_up = parser.split_words(src, inner.toks, own, keywords)
        add_runs(src, split_up, own, keywords, runs)
      }
    }
  }
}

# --------------------------------------------------- the names of a program

# The names that a translation must not touch, and must not give to anything
# else: what the program defines; what x.name() may find in a map or an
# object; the words after a point; the methods that Osumium calls by itself; the
# names of imported files; and whether one of those cannot be read.
fn names_of_program(statements, load, folder) {
  n = {
    defined: {}, members: {}, fields: {}, special: {}, modules: {},
    unknown: false
  }
  add_parts(n, statements)
  add_all(n.defined, keys(tree.defined_in(statements)))
  add_all(n.defined, keys(tree.members_of(statements, true)))
  for s in statements {
    if s.k == "import" {
      n.modules[tree.import_name(s)] = true
    }
  }
  add_special(n, statements)
  add_all(n.special, keys(n.special))
  add_imports(n, statements, load, folder, {})
  add_all(n.members, keys(n.defined))
  return n
}

# Where a program names what it gives to the design of its windows, and what
# each of these names stands for.
fn properties_in(statements, own) {
  found = {}
  tree.walk(statements, node => note_properties(node, own, found))
  return found
}

fn note_properties(node, own, found) {
  if node.k == "call" and node.f.k == "name" and designing.thing_of(node.f.name, own) != nil {
    for e in node.args {
      if e.k == "named" and designs.property(e.name) != nil {
        found[e.start] = designs.property(e.name)
      }
    }
  }
}

fn add_all(set, more) {
  for name in more {
    set[name] = true
  }
}

fn add_special(n, statements) {
  for s in statements {
    if s.k != "class" {
      continue
    }
    for m in s.methods {
      if is_special(m.name) {
        n.special[m.name] = true
        n.members[m.name] = true
      }
    }
  }
}

fn is_special(name) {
  return name in tree.INIT or languages.canonical(name) == "str"
}

# Everything that may be the name of a part of something.
fn add_parts(n, statements) {
  tree.walk(statements, node => note_part(n, node))
}

fn note_part(n, node) {
  k = node.k
  if k == "text" {
    n.members[node.v] = true
  } else if k == "interp" {
    for part in node.parts {
      if has(part, "lit") {
        n.members[part.lit] = true
      }
    }
  } else if k == "map" {
    add_all(n.members, node.keys)
  } else if k == "field" {
    n.members[node.name] = true
    n.fields[node.name] = true
  } else if k == "method" {
    n.fields[node.name] = true
  }
}

# The same for the files that the program imports, and those that they import.
fn add_imports(n, statements, load, folder, seen) {
  for s in statements {
    if s.k != "import" {
      continue
    }
    file = tree.beside(folder, s.path)
    if has(seen, file) {
      continue
    }
    seen[file] = true
    parsed = nil
    text = load(file)
    if text != nil {
      keywords = detect.keywords_of(text)
      found = lexer.tokenize(text, 0, len(text), keywords)
      if found.mistake == nil {
        parsed = parser.parse(text, found.toks, keywords)
      }
    }
    if parsed == nil or parsed.mistake != nil {
      n.unknown = true
      continue
    }
    add_parts(n, parsed.tree)
    add_all(n.members, keys(tree.defined_in(parsed.tree)))
    add_all(n.members, keys(tree.members_of(parsed.tree, true)))
    add_special(n, parsed.tree)
    add_imports(n, parsed.tree, load, tree.before_name(file), seen)
  }
}

# ------------------------------------------------------------------ edits

fn set(t, start, end, text) {
  push(t.edits, {start: start, end: end, text: text})
}

fn insert(t, at, text) {
  set(t, at, at, text)
}

fn char_at(t, i) {
  if i < 0 or i >= len(t.src) {
    return ""
  }
  return t.src[i + 1]
}

fn is_blank(c) {
  return c == " " or c == "\t"
}

# Takes out a word that starts a phrase, with the spaces after it.
fn delete_leading(t, start, end) {
  e = end
  while is_blank(char_at(t, e)) {
    e += 1
  }
  set(t, start, e, "")
}

# Takes out a word that ends a phrase, with the spaces before it.
fn delete_trailing(t, start, end) {
  s = start
  while s > 0 and is_blank(char_at(t, s - 1)) {
    s -= 1
  }
  if s == 0 or char_at(t, s - 1) == "\n" {
    # Nothing before it on the line: the spaces after it go instead.
    delete_leading(t, start, end)
  } else {
    set(t, s, end, "")
  }
}

# Puts a word just before the { of a block.
fn before_brace(t, brace, word) {
  if brace > 0 and is_blank(char_at(t, brace - 1)) {
    insert(t, brace, word + " ")
  } else {
    insert(t, brace, " " + word + " ")
  }
}

# The edits by where they are; those at one place in the order they were made.
fn in_order(edits) {
  order = []
  by_key = {}
  for n, e in edits {
    key = (e.start * 100000000 + e.end) * 100000000 + n
    push(order, key)
    by_key[key] = e
  }
  return map(sorted(order), key => by_key[key])
}

fn starts_word(text) {
  return text != "" and lexer.is_in_name(text[1])
}

fn ends_word(text) {
  return text != "" and lexer.is_in_name(text[-1])
}

# The program with all changes made.
fn apply(t) {
  src = t.src
  out = []
  last = ""
  pos = 0
  edits = in_order(t.edits)
  # The words that go, by where they start.
  gone = {}
  for e in edits {
    if e.text == "" {
      gone[e.start] = true
    }
  }
  for e in edits {
    if e.start < pos {
      continue
    }
    before = src[pos + 1..e.start]
    push(out, before)
    if before != "" {
      last = before[-1]
    }
    # 点>60なら → si 点>60 entonces: a new word stays a word.
    new = e.start < e.end and starts_word(e.text)
    if new and ends_word(last) {
      push(out, " ")
      last = " "
    }
    push(out, e.text)
    if e.text != "" {
      last = e.text[-1]
    }
    pos = e.end
    if new and ends_word(e.text) and pos < len(src) and lexer.is_in_name(src[pos + 1]) and
        not has(gone, pos) {
      push(out, " ")
      last = " "
    }
  }
  push(out, src[pos + 1..len(src)])
  return join(out)
}

# The text from start to end with the edits made inside it. What is inserted at
# either end belongs to the things around it.
fn edited(t, start, end) {
  inside = filter(t.edits, e => e.start >= start and e.end <= end and
    (e.start != e.end or (e.start > start and e.start < end)))
  out = []
  pos = start
  for e in in_order(inside) {
    if e.start < pos {
      continue
    }
    push(out, t.src[pos + 1..e.start])
    push(out, e.text)
    pos = e.end
  }
  push(out, t.src[pos + 1..end])
  return join(out)
}

# ------------------------------------------------------------- the writing

fn write(t, runs, standard) {
  # Calls without parentheses, by where the name ends.
  command_ends = {}
  for c in t.info.commands {
    command_ends[c[1]] = true
  }
  for toks in runs {
    for i, kind in toks.kinds {
      if kind == "name" and has(command_ends, toks.ends[i]) {
        t.commands[toks.starts[i]] = true
      }
    }
  }
  # Sentences that stay as they are, with the texts in them.
  for toks in runs {
    for i, start in toks.starts {
      if is_kept(t, start, toks.ends[i]) {
        t.skip[start] = true
      }
    }
  }
  # Sentences to write as calls: all of them when standardizing, else those
  # whose language is not the target's. Their particles, verbs and helper
  # words are left to rewrite_sentence.
  sentences = filter(t.info.sentences, s => (standard or sentence_language(t, s) != t.to) and
    not is_kept(t, s.start, s.end))
  for s in sentences {
    for toks in runs {
      for i, kind in toks.kinds {
        a = toks.starts[i]
        b = toks.ends[i]
        if a >= s.start and b <= s.end and
            not any(s.args, x => a >= x.start and b <= x.end) {
          t.skip[a] = true
        }
      }
    }
  }
  # Comparing and ordering in words becomes signs and calls.
  phrases = []
  if standard or t.to != "ja" {
    phrases = filter(t.info.phrases, p => not is_kept(t, p.start, p.end))
  }
  for phrase in phrases {
    leaves = filter(phrase.parts, part => type(part) == "map" and has(part, "start"))
    for toks in runs {
      for i, kind in toks.kinds {
        a = toks.starts[i]
        b = toks.ends[i]
        if a >= phrase.start and b <= phrase.end and
            not any(leaves, x => a >= x.start and b <= x.end) {
          t.skip[a] = true
        }
      }
    }
  }
  if standard or t.to != "ja" {
    for comma in t.info.commas {
      if not is_kept(t, comma[1], comma[2]) {
        set(t, comma[1], comma[2], "")
      }
    }
  }
  # Forms of Japanese with the keyword last become forms with it first.
  if t.to != "ja" {
    for p in t.info.postfix {
      insert(t, p.at, keyword_text(t, p.kw) + " ")
      for r in p.remove {
        delete_trailing(t, r[1], r[2])
        t.skip[r[1]] = true
      }
    }
  }
  for toks in runs {
    for i, kind in toks.kinds {
      process(t, toks, i)
    }
  }
  # Inner parts first, so that an outer one takes their new text. の is
  # Japanese: it stays when translating into Japanese.
  parts = map(sentences, s => {write: rewrite_sentence, it: s})
  if standard or t.to != "ja" {
    parts = parts + map(filter(t.info.possessives, p => not is_kept(t, p.start, p.end)), p => {write: rewrite_possessive, it: p})
    parts = parts + map(phrases, p => {write: rewrite_phrase, it: p})
  }
  order = []
  by_key = {}
  for n, part in parts {
    key = (part.it.end - part.it.start) * 100000000 + n
    push(order, key)
    by_key[key] = part
  }
  for key in sorted(order) {
    part = by_key[key]
    rewrite = part.write
    rewrite(t, part.it)
  }
  if standard {
    # print "hi" → print("hi")
    for c in t.info.commands {
      if not is_kept(t, c[1], c[2]) {
        set(t, c[1], c[2], "(")
        insert(t, c[3], ")")
      }
    }
  }
  return apply(t)
}

# Whether this is in a sentence that stays as it is.
fn is_kept(t, start, end) {
  return any(t.kept, place => start >= place[1] and end <= place[2])
}

fn keyword_text(t, keyword) {
  return languages.spelled_in(keyword, t.to)
}

fn process(t, toks, i) {
  start = toks.starts[i]
  if has(t.skip, start) {
    return nil
  }
  kind = toks.kinds[i]
  if kind == "kw" {
    # node.then, {then: 1}: a keyword as the name of a part
    if is_part_name(toks, i) {
      return nil
    }
    keyword = get(t.info.overrides, start, toks.vals[i])
    if keyword == "needs" {
      needs_line(t, toks, i)
    }
    keyword_at(t, toks, i, keyword)
  } else if kind == "name" {
    name_at(t, toks, i, toks.vals[i])
  } else if kind == "date" {
    # 2026年12月29日 is for those who read it, and 2026-12-29 for everybody.
    own = get(DATES, t.to, "-")
    if not contains(own, usual_mark(t, start)) {
      set(t, start, toks.ends[i], toks.vals[i])
    }
  }
}

# The languages that write dates in words, with what stands after the year.
let DATES = {ja: "-年", zh: "-年", ko: "-년"}

fn usual_mark(t, start) {
  return lexer.usual(t.src[start + 5])
}

fn is_sign(toks, i, sign) {
  return i >= 1 and i <= len(toks.kinds) and toks.kinds[i] == "op" and toks.vals[i] == sign
}

# needs files.read "…": the name of the permission.
fn needs_line(t, toks, i) {
  j = i + 1
  if j > len(toks.kinds) or toks.kinds[j] != "name" {
    return nil
  }
  first = toks.starts[j]
  last = first
  name = ""
  while j <= len(toks.kinds) and toks.kinds[j] == "name" {
    name = name + toks.vals[j]
    last = toks.ends[j]
    t.skip[toks.starts[j]] = true
    if not is_sign(toks, j + 1, ".") {
      break
    }
    name = name + "."
    j += 2
  }
  permission = permissions.known(name)
  if permission != nil {
    new = permissions.NAMES[permission][languages.place(t.to)]
    if new != name {
      set(t, first, last, new)
    }
  }
}

fn keyword_at(t, toks, i, keyword) {
  s = toks.starts[i]
  e = toks.ends[i]
  text = t.src[s + 1..e]
  if languages.keyword_in(text, t.to) == keyword {
    return nil
  }
  if t.to == "ja" and not t.standard and (languages.has_kana(text) or text in ["間", "時", "場合"]) {
    # の場合, and the ければ of 大きければ
    return nil
  }
  if t.to == "ja" {
    body = get(t.info.bodies, s)
    if keyword == "in" {
      # x in xs: から belongs to それぞれ x を xs から { … } only.
      set(t, s, e, "in")
      return nil
    }
    if keyword == "if" and body != nil {
      set(t, s, e, "もし")
      before_brace(t, body, "なら")
      return nil
    }
    if keyword == "while" and body != nil {
      delete_leading(t, s, e)
      before_brace(t, body, "の間")
      return nil
    }
    if keyword == "repeat" and body != nil {
      inside = []
      j = i + 1
      while j <= len(toks.kinds) and toks.starts[j] < body {
        push(inside, j)
        j += 1
      }
      delete_leading(t, s, e)
      if len(inside) == 1 and toks.kinds[inside[1]] == "num" {
        insert(t, toks.ends[inside[1]], "回")
      }
      before_brace(t, body, "繰り返す")
      return nil
    }
    if keyword == "for" and body != nil {
      set(t, s, e, "それぞれ")
      for j in (i + 1)..len(toks.kinds) {
        if toks.kinds[j] == "kw" and toks.vals[j] == "in" {
          set(t, toks.starts[j], toks.ends[j], "を")
          t.skip[toks.starts[j]] = true
          break
        }
      }
      before_brace(t, body, "から")
      return nil
    }
    if keyword == "return" and has(t.info.returns, s) {
      delete_leading(t, s, e)
      insert(t, t.info.returns[s], " を 返す")
      return nil
    }
  }
  # then, の間 and を only join words: without one in the new language they go.
  if keyword in ["then", "の間", "を"] {
    own = languages.spellings(keyword, t.to)
    if len(own) > 0 {
      set(t, s, e, own[1])
    } else {
      delete_trailing(t, s, e)
    }
    return nil
  }
  set(t, s, e, keyword_text(t, keyword))
}

# Whether a word is the name of a part: x.name, or name: 1 in a map. There the
# parser takes any word, and never asks what it means.
fn is_part_name(toks, i) {
  if is_sign(toks, i - 1, ".") {
    return true
  }
  return is_sign(toks, i + 1, ":") and not in_parentheses(toks, i)
}

# Whether token i is right inside ( … ), not { … } or [ … ].
fn in_parentheses(toks, i) {
  depth = 0
  j = i - 1
  while j >= 1 {
    if toks.kinds[j] == "op" {
      v = toks.vals[j]
      if v == ")" or v == "\}" or v == "]" {
        depth += 1
      } else if (v == "(" or v == "\{" or v == "[") and depth > 0 {
        depth -= 1
      } else if v == "(" {
        return true
      } else if v == "\{" or v == "[" {
        return false
      }
    }
    j -= 1
  }
  return false
}

# 回, 人, 点: a word that only says what is counted.
fn is_counter(name) {
  r = units.resolve(name)
  return r.unit == nil and r.number == 1
}

# 3回 → 3: other languages need not say what is counted. What comes after it
# must not turn into a unit of the number.
fn drop_counter(t, toks, i, name) {
  next_alone = true
  if i < len(toks.kinds) {
    k = toks.kinds[i + 1]
    next_alone = not (k == "name" or k == "num" or k == "money" or
      is_sign(toks, i + 1, "/") or is_sign(toks, i + 1, "*") or is_sign(toks, i + 1, "^"))
  }
  if not (t.to in ["en", "es", "fr", "pt"]) or toks.spaced[i] or i == 1 or
      toks.kinds[i - 1] != "num" or not next_alone or not is_counter(name) {
    return false
  }
  set(t, toks.starts[i], toks.ends[i], "")
  return true
}

fn name_at(t, toks, i, name) {
  unit = has(t.info.units, toks.starts[i])
  if unit and drop_counter(t, toks, i, name) {
    return nil
  }
  part = is_part_name(toks, i)
  called = is_sign(toks, i + 1, "(") or (part and has(t.info.blocks, toks.starts[i]))
  defined = i > 1 and toks.kinds[i - 1] == "kw" and toks.vals[i - 1] == "fn"
  new = nil
  if unit or is_sign(toks, i + 1, ":") {
    if has(t.properties, toks.starts[i]) {
      # heading("Menu", size: 34)
      new = designs.name_for(t.properties[toks.starts[i]], t.to)
    }
  } else if defined and has(t.known.special, name) {
    new = special_name(t, name)
  } else if not part {
    new = name_for(t, name, called or has(t.commands, toks.starts[i]) or
      has(t.info.blocks, toks.starts[i]))
  } else if called {
    module = i > 2 and toks.kinds[i - 2] == "name" and has(t.known.modules, toks.vals[i - 2]) and
      not is_sign(toks, i - 3, ".")
    if not module {
      new = method_for(t, name)
    }
  }
  if new == nil {
    new = name
  }
  write_name(t, toks, i, new, part)
}

# Writes a name at the place of a token, in backticks where it would be read as
# a keyword or taken apart.
fn write_name(t, toks, i, name, part) {
  s = toks.starts[i]
  e = toks.ends[i]
  quoted = lexer.is_quoted(t.src, s)
  if part and not is_split(t, name) {
    text = name
  } else if quoted and is_wording(t, name) {
    text = lexer.QUOTE + name + lexer.QUOTE
  } else {
    text = name_text(t, name)
  }
  if toks.vals[i] != name or quoted != starts_with(text, lexer.QUOTE) {
    set(t, s, e, text)
  }
}

fn name_text(t, name) {
  if has(t.keywords.words, name) or is_split(t, name) {
    return lexer.QUOTE + name + lexer.QUOTE
  }
  return name
}

# Would を take this word apart (see parser.split_objects)?
fn is_split(t, name) {
  return contains(name, "を") and "ja" in t.keywords.languages and not has(t.own, name)
}

# Could this word be read as natural wording without its backticks: a
# particle, a helper, or several words in one?
fn is_wording(t, name) {
  if natural.is_particle(name) or natural.is_helper(name) {
    return true
  }
  if has(t.own, name) {
    return false
  }
  return contains(name, "の") or natural.leading_particle(name) != nil or
    natural.split_glued(name, t.own) != nil
}

# The name in the new language of a function or a constant of Osumium, if that is
# what the word means and the program has no other use for it.
fn name_for(t, name, called) {
  defined = t.known.defined
  if has(defined, name) {
    return nil
  }
  english = languages.canonical(name)
  if english != nil {
    new = languages.name_in(english, t.to)
  } else if called {
    # show(x), 表示して(x): written the usual way.
    new = function_name(t, name)
    if new != nil and has(defined, new) {
      return nil
    }
    return new
  } else if name in PI {
    new = PI[languages.place(t.to)]
  } else {
    return nil
  }
  if has(defined, new) {
    return nil
  }
  return new
}

# fn init and fn str in a class: Osumium finds them under their names in any
# language, but x.str() only under the one they have.
fn special_name(t, name) {
  if name in tree.INIT {
    all = tree.INIT
  } else {
    all = map(languages.words.LANGUAGES, l => languages.name_in("str", l))
  }
  if any(all, n => has(t.known.fields, n)) {
    return nil
  }
  return all[languages.place(t.to)]
}

# The same for x.name(), which first looks for a part of x.
fn method_for(t, name) {
  if t.known.unknown or has(t.known.members, name) {
    return nil
  }
  new = function_name(t, name)
  if new != nil and (has(t.known.defined, new) or not has(t.known.members, new)) {
    return new
  }
  return nil
}

# How the name of a function is written in the new language: a built-in in its
# name there, other words and forms of a verb (show, 表示して, 挨拶する) as the
# usual name.
fn function_name(t, word) {
  if has(t.known.defined, word) {
    return word
  }
  english = languages.canonical(word)
  if english != nil {
    return builtin_name(t, english)
  }
  reading = natural.resolve(word, t.known.defined)
  if reading == nil {
    return nil
  }
  if reading.own {
    return reading.name
  }
  return builtin_name(t, reading.name)
}

# What a built-in function is called in the new language, or in another one if
# the program uses that name for something of its own.
fn builtin_name(t, english) {
  for l in [t.to] + languages.words.LANGUAGES {
    name = languages.name_in(english, l)
    if not has(t.known.defined, name) {
      return name
    }
  }
  return english
}

# The language of the particles of a sentence: Korean or Japanese.
fn sentence_language(t, s) {
  starts = sorted(map(s.args, a => a.start))
  frame = []
  pos = s.start
  for start in starts {
    a = s.args[index_of(map(s.args, x => x.start), start)]
    if a.start > pos {
      push(frame, t.src[pos + 1..a.start])
    }
    pos = max(pos, a.end)
  }
  push(frame, t.src[pos + 1..s.end])
  if languages.has_hangul(join(frame)) {
    return "ko"
  }
  return "ja"
}

fn drop_edits(t, start, end) {
  t.edits = filter(t.edits, e => not (
    (e.start >= start and e.end <= end and e.start != e.end) or
    (e.start == e.end and e.start > start and e.start < end)))
}

# A sentence as a call: 5 を リスト に 追加する → push(リスト, 5).
fn rewrite_sentence(t, s) {
  verb = t.src[s.verb.start + 1..s.verb.end]
  name = function_name(t, verb)
  if name == nil {
    name = verb
  }
  args = map(s.args, a => edited(t, a.start, a.end))
  text = name_text(t, name) + "(" + join(args, ", ") + ")"
  drop_edits(t, s.start, s.end)
  set(t, s.start, s.end, text)
}

# 人の名前 and リストの長さ as 人.名前 and リスト.長さ, as the parser reads them.
# A key of a map comes first there, so the function is not named outright.
fn rewrite_possessive(t, p) {
  member = t.src[p.member.start + 1..p.member.end]
  text = edited(t, p.left.start, p.left.end) + "." + member
  drop_edits(t, p.start, p.end)
  set(t, p.start, p.end, text)
}

# 点が60以上 as 点 >= 60, 数を多い順に並べる as 数 = sorted(…): what the parser says
# that it stands for.
fn rewrite_phrase(t, p) {
  out = []
  for part in p.parts {
    if type(part) == "string" {
      push(out, part)
    } else if has(part, "start") {
      push(out, edited(t, part.start, part.end))
    } else if has(part, "fn") {
      push(out, name_text(t, builtin_name(t, part.fn)))
    } else if has(part, "verb") {
      name = function_name(t, part.verb)
      if name == nil {
        name = part.verb
      }
      push(out, name_text(t, name))
    } else if has(part, "kw") {
      push(out, keyword_text(t, part.kw))
    } else if has(part, "permission") {
      push(out, permissions.name_of(part.permission, t.to))
    } else if t.to == "ja" {
      push(out, part.ja)
    }
  }
  drop_edits(t, p.start, p.end)
  set(t, p.start, p.end, join(out))
}

# Turns on the keywords of the new language, with a `# lang:` line where the
# words alone do not show it.
fn with_pragma(text, into) {
  lines = split(text, "\n")
  for i in 1..len(lines) - 1 {
    lines[i] = lines[i] + "\n"
  }
  if lines[-1] == "" {
    pop(lines)
  }
  old = nil
  for i, line in lines {
    if i <= 30 and languages.asked_for(line) != nil {
      old = i
      break
    }
  }
  if old != nil {
    remove(lines, old)
  }
  end = "\n"
  if any(lines, l => len(l) >= 2 and l[-2] == "\r") {
    end = "\r\n"
  }
  if detect.is_clear(join(lines), into) {
    return join(lines)
  }
  at = old
  if at == nil {
    # The first line may say what runs the program: #!/usr/bin/env osumium
    at = 1
    if len(lines) > 0 and starts_with(lines[1], "#!") {
      at = 2
    }
  }
  return join(lines[1..at - 1] + ["# lang: " + into + end] + lines[at..len(lines)])
}
