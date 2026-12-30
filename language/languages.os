# The seven languages programs can be written in: which one a program uses,
# and how each spells keywords and the names of functions.
#
# A keyword is known by its English spelling, whatever the program says:
# もし and si are "if". The two that English does not need are known by
# their Japanese spelling: "の間" and "を".

import "matrices"
import "windows"
import "words"

let ENGLISH = "en"
# All functions of Osumium: rows as in words.FUNCTIONS.
let FUNCTIONS = words.FUNCTIONS + matrices.FUNCTIONS + windows.FUNCTIONS

# The language that messages are in, the `reader`'s, and the one the program
# at hand is written in, the `writer`'s, so that messages show keywords the
# way the program does. It is one map for all the files that use it.
let NOW = {reader: ENGLISH, writer: ENGLISH}

fn read_in(language) {
  NOW.reader = language
}

fn written_in(language) {
  NOW.writer = language
}

# The place of a language in the tables.
fn place(language) {
  return index_of(words.LANGUAGES, language)
}

fn id_of(row) {
  for spellings in row {
    if len(spellings) > 0 {
      return spellings[1]
    }
  }
}

# The row of each keyword, and the function each name stands for, in any
# language.
let ROWS = {}
let CANONICAL = {}
# What the table of functions says about each.
let ABOUT = {}
# The keyword of each spelling, for the languages that were asked about.
let WRITTEN = {}
let CONSTANTS = ["pi", "PI", "π", "円周率", "圆周率", "원주율"]

for row in words.KEYWORDS {
  ROWS[id_of(row)] = row
}
for about in FUNCTIONS {
  ABOUT[about.names[1]] = about
  for name in about.names {
    if name != "" and not has(CANONICAL, name) {
      CANONICAL[name] = about.names[1]
    }
  }
}

# ---------------------------------------------------------------- spelling

# How a language spells a keyword: a list, empty if it has no word for it.
fn spellings(keyword, language) {
  return ROWS[keyword][place(language)]
}

# A keyword the way the program at hand spells it.
fn spelled(keyword) {
  return spelled_in(keyword, NOW.writer)
}

# The usual spelling in a language, or in English when it has no word for it.
fn spelled_in(keyword, language) {
  own = spellings(keyword, language)
  if len(own) == 0 {
    own = spellings(keyword, ENGLISH)
  }
  return own[1]
}

# The English name of a function, given its name in any language; nil if
# there is no such function.
fn canonical(name) {
  return get(CANONICAL, name)
}

# The name of a function in a language, given its English one.
fn name_in(english, language) {
  name = ABOUT[english].names[place(language)]
  if name == "" {
    return english
  }
  return name
}

# How a function is called, with its name in a language:
# "remove(list, i) / remove(map, key)".
fn signature(about, language) {
  english = about.names[1]
  return replace(about.sig, english + "(", name_in(english, language) + "(")
}

# The same as the program at hand would write it.
fn named(english) {
  return name_in(english, NOW.writer)
}

# The keyword that a language writes this way; nil if it has none.
fn keyword_in(word, language) {
  if not has(WRITTEN, language) {
    own = {}
    k = place(language)
    for row in words.KEYWORDS {
      for spelling in row[k] {
        if not has(own, spelling) {
          own[spelling] = id_of(row)
        }
      }
    }
    WRITTEN[language] = own
  }
  return get(WRITTEN[language], word)
}

# Whether a word is a constant of Osumium.
fn is_constant(word) {
  return word in CONSTANTS
}

# A loop over a list as the program at hand would write it.
fn for_example(items) {
  wo = spellings("を", NOW.writer)
  if len(wo) > 0 {
    return join([spelled("for"), "x", wo[1], items, spelled("in"), "\{ … \}"], " ")
  }
  return join([spelled("for"), "x", spelled("in"), items, "\{ … \}"], " ")
}

# A choice between two values.
fn choice_for_example() {
  return "y = " + join([spelled("if"), "x > 3", spelled("then"), "10", spelled("else"), "5"], " ")
}

# A loop that runs while a condition holds.
fn while_example(condition) {
  during = spellings("の間", NOW.writer)
  if len(during) > 0 and len(spellings("while", NOW.writer)) == 0 {
    return join([condition, during[1], "\{ … \}"], " ")
  }
  return join([spelled("while"), condition, "\{ … \}"], " ")
}

# ------------------------------------------------- the language of a program

# How a line names the languages of a program, after its #.
let MARKS = ["lang:", "lang =", "lang=", "language:", "言語:", "言語："]
# The line has to be among the first ones.
let FIRST_LINES = 30

# The languages a program names in a line "# lang: es", or nil.
fn asked_for(src) {
  for i, line in split_lines(src) {
    if i > FIRST_LINES {
      break
    }
    line = trim(line)
    if starts_with(line, "#") or starts_with(line, "＃") {
      found = languages_in(lower(trim(line[2..len(line)])))
      if len(found) > 0 {
        return found
      }
    }
  }
  return nil
}

fn languages_in(note) {
  for mark in MARKS {
    if starts_with(note, mark) {
      codes = []
      for code in split(join(split(note[len(mark) + 1..len(note)], ","), " ")) {
        if code in words.LANGUAGES {
          push(codes, code)
        }
      }
      return codes
    }
  }
  return []
}

fn is_kana(c) {
  return c >= 12352 and c <= 12543
}

fn has_kana(text) {
  return any(chars(text), c => is_kana(code_point(c)))
}

fn is_chinese(c) {
  return (c >= 19968 and c <= 40959) or (c >= 13312 and c <= 19903)
}

fn is_hangul(c) {
  return (c >= 44032 and c <= 55215) or (c >= 4352 and c <= 4607)
}

fn has_hangul(text) {
  return any(chars(text), c => is_hangul(code_point(c)))
}

fn has_chinese(text) {
  return any(chars(text), c => is_chinese(code_point(c)))
}

# The languages of the letters in a text, whether they are code or not; for a
# program that names its languages, those. detect.os tells which languages
# the code of a program is in.
fn letters_of(src) {
  asked = asked_for(src)
  if asked != nil {
    return asked
  }
  kana = false
  chinese = false
  hangul = false
  for c in src {
    c = code_point(c)
    if c >= 4352 {
      if is_kana(c) {
        kana = true
      } else if is_chinese(c) {
        chinese = true
      } else if is_hangul(c) {
        hangul = true
      }
    }
  }
  found = []
  if kana {
    push(found, "ja")
  } else if chinese {
    push(found, "zh")
    push(found, "ja")
  }
  if hangul {
    push(found, "ko")
  }
  return found
}

# The keywords of English and some other languages: {words: {spelling:
# keyword}, languages: […]}. When a word is a keyword in two of them, the first
# one counts.
fn keywords_in(languages) {
  languages = unique([ENGLISH] + languages)
  found = {}
  for language in languages {
    k = place(language)
    for row in words.KEYWORDS {
      for word in row[k] {
        if not has(found, word) {
          found[word] = id_of(row)
        }
      }
    }
  }
  return {words: found, languages: languages}
}
