# What a word in a program is: a unit of length, a function of the program
# defined on line 3, a function of Osumium and how to use it.

import "colors"
import "designing"
import "detect"
import "draft"
import "languages"
import "messages"
import "permissions"
import "phrasebook"
import "natural"
import "rewrite"
import "spelling"
import "translate"
import "../runtime/designs"
import "../runtime/units"
import "words"

# The languages by their own names, in the order of words.LANGUAGES.
let NAMES = ["English", "日本語", "中文", "한국어", "Español", "Français", "Português"]

# How the keywords are used.
let EXAMPLES = {
  let: "let rate = 10%",
  var: "var total = 0",
  fn: "fn double(x) \{ return x * 2 \}",
  if: "if x > 3 \{ print(\"big\") \} else \{ print(\"small\") \}",
  then: "y = if x > 3 then 10 else 5",
  while: "while x < 10 \{ x += 1 \}",
  repeat: "repeat 3 \{ print(\"hello\") \}",
  for: "for x in [1, 2, 3] \{ print(x) \}",
  true: "done = true",
  false: "done = false",
  nil: "answer = nil",
  and: "x > 0 and x < 10",
  or: "x < 0 or x > 10",
  not: "if not done \{ print(\"wait\") \}",
  break: "for x in [1, 2, 3] \{ if x == 2 \{ break \}; print(x) \}",
  continue: "for x in [1, 2, 3] \{ if x == 2 \{ continue \}; print(x) \}",
  test: "test \"a sum\" \{ expect 1 + 2 == 3 \}",
  needs: "needs files.read \"./data\"",
  try: "try \{ print(1 / 0) \} catch problem \{ print(problem) \}",
  throw: "throw \"there is no such day\"",
  import: "import \"shop.os\" as shop",
  to: "1500 W * 3 h to kWh",
  mod: "7 mod 3",
  class: "class Counter \{ n = 0; fn up() \{ self.n += 1 \} \}",
  match: "match day \{ \"Sat\", \"Sun\" => print(\"day off\"); else => print(\"work\") \}",
  finally: "try \{ print(1 / 0) \} finally \{ print(\"done\") \}"
}
# Japanese has no word for `while`: x < 10 の間 { … }.
let SAME = {while: "の間", "の間": "while"}
# Keywords that are shown at work in the example of another one.
let WITH = {
  "return": "fn", "else": "if", "の間": "while", "in": "for", "を": "for", expect: "test",
  catch: "try", as: "import", self: "class"
}

# The word that the place after `at` characters is in, or right after:
# {start, end, text}. nil when there is nothing to say about it.
fn describe(src, at, page) {
  program = detect.begin(src, page)
  d = draft.new_draft(src)
  toks = draft.tokens_at(d, at)
  i = word_at(toks, at)
  if i == nil {
    return nil
  }
  start = toks.starts[i]
  end = toks.ends[i]
  val = toks.vals[i]
  if toks.kinds[i] == "kw" {
    text = about_keyword(val, src[start + 1..end], own_or(program.own, page))
  } else {
    language = own_or(program.own, page)
    design = designing.property_at(toks, i, d.own)
    if design != nil and design.name != nil {
      text = about_property(design.name, language)
    } else {
      text = about_name(d, val, colors.color_at(d, toks, start, end, at), language)
    }
  }
  if text == nil {
    return nil
  }
  return {start: start, end: end, text: text}
}

# What `osumium help NAME` says about a function, a keyword, a constant or a unit,
# by its name in any language or by another word for it; nil if there is none.
# Japanese, Chinese and Korean words are explained in their language, unless
# somebody has `chosen` one.
fn topic(name, chosen) {
  if name == "" {
    return nil
  }
  english = languages.canonical(name)
  keyword = nil
  language = nil
  for code in words.LANGUAGES {
    if keyword == nil and languages.keyword_in(name, code) != nil {
      keyword = languages.keyword_in(name, code)
      language = code
    }
  }
  if english == nil and keyword == nil {
    known = natural.resolve(name, {})
    if known != nil {
      english = known.name
    }
  }
  if english != nil {
    language = language_of(name, languages.ABOUT[english])
  }
  letters = languages.letters_of(name)
  if language == nil and len(letters) == 1 {
    language = letters[1]
  }
  if language in ["ja", "zh", "ko"] and not chosen {
    languages.read_in(language)
  }
  if language == nil {
    language = languages.NOW.reader
  }
  parts = []
  if english != nil {
    push(parts, about_function(languages.ABOUT[english], language))
  }
  if keyword != nil {
    push(parts, about_keyword(keyword, name, language))
  }
  if designs.property(name) != nil {
    push(parts, about_property(designs.property(name), language))
  }
  if len(parts) == 0 {
    if languages.is_constant(name) {
      return about_constant(name)
    }
    if units.resolve(name).unit == nil or units.is_known(name) {
      return about_unit(name)
    }
    return nil
  }
  return join(parts, "\n")
}

# The language that a function has this name in.
fn language_of(name, about) {
  for k, own in about.names {
    if own == name {
      return words.LANGUAGES[k]
    }
  }
}

# That nothing is called so, and what may have been meant: a name in English
# or in a language that the reader or the word has.
fn not_known(name) {
  known = []
  for language in unique([languages.ENGLISH, languages.NOW.reader] + languages.letters_of(name)) {
    known = known + keys(languages.keywords_in([language]).words) +
      map(languages.FUNCTIONS, about => languages.name_in(about.names[1], language))
  }
  meant = spelling.closest(name, known)
  if meant == nil {
    return messages.say("there is no function or keyword called '\{\}'", [name])
  }
  return messages.say("there is no function or keyword called '\{\}' (did you mean \{\}?)",
    [name, meant])
}

# The name or keyword at a place, or right before it.
fn word_at(toks, at) {
  found = nil
  for i, kind in toks.kinds {
    if kind == "name" or kind == "kw" {
      if toks.starts[i] <= at and at < toks.ends[i] {
        return i
      }
      if toks.ends[i] == at and found == nil {
        found = i
      }
    }
  }
  return found
}

fn own_or(own, page) {
  if own == nil {
    return page
  }
  return own
}

# A keyword in all languages, and an example in one of them.
fn about_keyword(keyword, word, language) {
  found = []
  for k, code in words.LANGUAGES {
    own = languages.spellings(keyword, code) +
      languages.spellings(get(SAME, keyword, keyword), code)
    if len(own) > 0 {
      push(found, join(unique(own), " / ") + " (" + NAMES[k] + ")")
    }
  }
  example = rewrite.translate(EXAMPLES[get(WITH, keyword, keyword)], language, file => nil, "").text
  # Without the line that says in which language it is.
  example = join(filter(split(example, "\n"), line => line != "" and line[1] != "#"), "\n")
  return join([messages.say("'\{\}' is a keyword: \{\}", [word, join(found, ", ")]),
    messages.say("example: \{\}", [example])] + sentences_with(get(SAME, word, keyword), language), "\n  ")
}

# The Japanese sentences that a function or a keyword stands for.
fn sentences_with(name, language) {
  shown = get(phrasebook.SHOWN, name, [])
  if language != "ja" or len(shown) == 0 {
    return []
  }
  title = "in a sentence: "
  if languages.NOW.reader == "ja" {
    title = "文での書き方: "
  }
  return [title + join(shown, " / ")]
}

# `color` is the one the word has in the editor.
fn about_name(d, name, color, language) {
  if color == "u" {
    return about_unit(name)
  }
  if has(d.own, name) {
    return about_own(d, name)
  }
  if languages.is_constant(name) {
    return about_constant(name)
  }
  english = languages.canonical(name)
  if english == nil {
    known = natural.resolve(name, {})
    if known == nil {
      return nil
    }
    english = known.name
  }
  return about_function(languages.ABOUT[english], language)
}

fn about_constant(name) {
  return name + " = π = 3.14159265358979…"
}

fn about_unit(name) {
  found = units.resolve(name)
  if found.unit == nil {
    if found.number == 1 {
      return name + ": " +
        messages.say("a word for counting: it does not change the number")
    }
    return name + ": × " + str(found.number)
  }
  if found.unit.kind == "own" and not units.is_known(name) {
    return name + ": " +
      messages.say("a unit of this program's own: it adds only to itself")
  }
  dimension = units.raised(found.unit.dimension, found.power)
  return name + ": " + messages.say("a unit of \{\}", [units.described(dimension, messages.say)])
}

# One of the program's own names.
fn about_own(d, name) {
  made = draft.definition_of(d, name)
  if made != nil {
    if has(d.classes, name) {
      text = languages.spelled("class") + " " + name
    } else {
      text = languages.spelled("fn") + " " + name + "(" + join(made.params, ", ") + ")"
    }
    if made.doc != "" {
      text = text + "\n  " + join(split(made.doc, "\n"), "\n  ")
    }
    return text + "\n" + defined_on(name, made.line)
  }
  # Where it first gets a value.
  i = draft.place_of(d, name)
  if i == nil {
    return nil
  }
  return defined_on(name, len(split(d.src[1..d.toks.starts[i]], "\n")))
}

# Where the program defines the word at a place: [start, end] of its name
# there, or nil.
fn definition(src, at, page) {
  detect.begin(src, page)
  d = draft.new_draft(src)
  toks = draft.tokens_at(d, at)
  i = word_at(toks, at)
  if i == nil or toks.kinds[i] != "name" {
    return nil
  }
  name = toks.vals[i]
  if not has(d.own, name) {
    # 挨拶する stands for the program's own 挨拶.
    known = natural.resolve(name, d.own)
    if known == nil or not known.own {
      return nil
    }
    name = known.name
  }
  found = draft.place_of(d, name)
  if found == nil {
    return nil
  }
  return [d.toks.starts[found], d.toks.ends[found]]
}

fn defined_on(name, line) {
  return messages.say("'\{\}' is defined on line \{\}", [name, line])
}

# A function of Osumium: how to call it, what it does, an example and what it is
# called in each language.
fn about_function(about, language) {
  japanese = languages.NOW.reader == "ja"
  lines = [languages.signature(about, language)]
  if japanese {
    push(lines, about.ja)
  } else {
    push(lines, about.en)
  }
  if about.permission == "env" {
    push(lines, about_permission(about.permission, japanese))
  }
  if about.example != "" {
    if japanese {
      line = "例: " + translate.translated(about.example, "ja", {})
    } else {
      line = "example: " + about.example
    }
    if about.result != "" {
      line = line + "  → " + about.result
    }
    push(lines, line)
  }
  lines = lines + sentences_with(about.names[1], language)
  own = []
  for k, name in about.names {
    if name != "" {
      push(own, name + " (" + NAMES[k] + ")")
    }
  }
  titles = ["names: ", "other words: "]
  if japanese {
    titles = ["名前: ", "ほかの言い方: "]
  }
  push(lines, titles[1] + join(own, ", "))
  if len(about.others) > 0 {
    push(lines, titles[2] + join(about.others, ", "))
  }
  return join(lines, "\n  ")
}

# What a design can have: heading("Menu", size: 34).
fn about_property(property, language) {
  japanese = languages.NOW.reader == "ja"
  own = []
  others = []
  for k, names in designing.names_of(property) {
    push(own, names[1] + " (" + NAMES[k] + ")")
    others += names[2..len(names)]
  }
  places = designing.places_of(property, language)
  lines = [designing.shape_of(property, language), designing.told(property)]
  if japanese {
    push(lines, "使えるところ: " + join(places, "・"))
    push(lines, "例: " + designing.whole_example(property, language))
    push(lines, "名前: " + join(own, ", "))
  } else {
    push(lines, "for: " + join(places, ", "))
    push(lines, "example: " + designing.whole_example(property, language))
    push(lines, "names: " + join(own, ", "))
  }
  if len(others) > 0 {
    title = "other words: "
    if japanese {
      title = "ほかの言い方: "
    }
    push(lines, title + join(others, ", "))
  }
  return join(lines, "
  ")
}

fn about_permission(permission, japanese) {
  if not japanese {
    return "needs a `needs " + permission + "` line at the top of the program"
  }
  line = permissions.line_for(permission, "ja")
  return "使うには、プログラムの先頭に「" + line + "」と書きます"
}
