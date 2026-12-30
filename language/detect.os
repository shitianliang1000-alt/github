# Which language a program is written in, judged by the keywords and the names
# of functions it uses: messages show code the way the program would write it,
# and speak the language of the person who wrote it.

import "languages"
import "letters"
import "lexer"
import "names"
import "natural"
import "windows"
import "words"

# The languages in which each name is that of a function, that of the table
# first.
let NAMED = {}
# Those of other words for functions (見せる, show), as far as they are known.
let OTHERS = {}

fn add_word(table, word, language) {
  if not has(table, word) {
    table[word] = []
  }
  if not (language in table[word]) {
    push(table[word], language)
  }
}

for about in words.FUNCTIONS + windows.FUNCTIONS {
  for k, name in about.names {
    if name != "" {
      add_word(NAMED, name, words.LANGUAGES[k])
    }
  }
}
# The table has these for Spanish or Portuguese; they are words of both.
for name in [
  "mostrar", "imprimir", "esperar", "tipo", "sacar", "remover", "agregar", "termina", "intervalo",
  "juntar", "recortar", "eliminar", "unir"
] {
  add_word(NAMED, name, "es")
  add_word(NAMED, name, "pt")
}

# Spanish, French and Portuguese are written with the letters of English.
let LATIN = ["es", "fr", "pt"]
let LATIN_OTHERS = {
  es: [
    "muestra", "muestre", "enseñar", "escribir", "preguntar", "pedir", "tamaño", "largo", "añadir",
    "anadir", "quitar", "borrar", "sumar", "media"
  ],
  fr: [
    "montrer", "imprimer", "écrire", "ecrire", "demander", "taille", "rajouter", "enlever", "effacer",
    "ordonner", "classer", "additionner"
  ],
  pt: [
    "exibir", "exiba", "escrever", "perguntar", "pedir", "comprimento", "acrescentar", "anexar",
    "excluir", "apagar", "classificar", "somar"
  ]
}
for language, others in LATIN_OTHERS {
  for word in others {
    add_word(OTHERS, word, language)
  }
}
for word, name in natural.OTHERS {
  if any(word, languages.has_kana) {
    add_word(OTHERS, word, "ja")
  } else if any(word, languages.has_hangul) {
    add_word(OTHERS, word, "ko")
  } else if not any(word, languages.has_chinese) and not has(OTHERS, word) {
    add_word(OTHERS, word, "en")
  }
}

# The keywords of Spanish, French and Portuguese that English does not have,
# each with the languages that do.
let LATIN_KEYWORDS = {}
for language in LATIN {
  for row in words.KEYWORDS {
    for word in row[languages.place(language)] {
      if languages.keyword_in(word, "en") == nil {
        add_word(LATIN_KEYWORDS, word, language)
      }
    }
  }
}
# Those that somebody could also mean as a name, and forget to define it:
# print(no).
let UNSURE = [
  "si", "se", "en", "em", "et", "ou", "no", "non", "nul", "para", "pour", "dans", "como", "este",
  "vers", "sino", "faux", "variable", "importer"
]

# What tells these three apart in texts, comments and names, when the words of
# Osumium are the same in them.
let WORDING = {
  es: [
    "¿", "¡", "ñ", " hola ", " el ", " los ", " las ", " una ", " del ", " con ", " y ", " cuánto ",
    " días ", " gracias ", " precio "
  ],
  fr: [
    "œ", "ù", "è", " bonjour ", " le ", " les ", " des ", " une ", " du ", " et ", " avec ",
    " combien ", " jours ", " merci ", " prix "
  ],
  pt: [
    "ã", "õ", " olá ", " os ", " uma ", " do ", " da ", " dos ", " com ", " e ", " quanto ", " dias ",
    " obrigado ", " preço "
  ]
}

# Reads the tokens of a program and sets the languages of messages about it,
# for a reader of `page` when the program does not tell which language its
# reader knows: {src, keywords, toks, mistake, own}, where `own` is the
# program's language, or nil. Messages are in `asked` when that is given,
# whatever the program tells. `also` and `defined` are as in keywords_of.
fn begin(src, page, asked = nil, also = [], defined = {}) {
  keywords = keywords_of(src, also, defined)
  found = lexer.tokenize(src, 0, len(src), keywords)
  own = main_language(src, past_mistakes(src, found, len(src), keywords), keywords, page)
  reader = asked
  if reader == nil {
    reader = message_language(src, own)
  }
  if reader == nil {
    reader = page
  }
  languages.read_in(reader)
  if own == nil {
    languages.written_in("en")
  } else {
    languages.written_in(own)
  }
  if found.mistake != nil {
    # Again, to say what is wrong in the right language.
    found = lexer.tokenize(src, 0, len(src), keywords)
  }
  return {src: src, keywords: keywords, toks: found.toks, mistake: found.mistake, own: own}
}

# The keywords of a program (see languages.keywords_in). `also` are more
# languages whose keywords it can use, and the keys of `defined` more names
# that it has: those of what was typed before it.
fn keywords_of(src, also = [], defined = {}) {
  used = languages_of(src, defined)
  keywords = languages.keywords_in(unique(used + also))
  if any(used, l => l in LATIN) and languages.asked_for(src) == nil {
    # no = 3 in a Spanish program: the name was there first.
    taken = read_latin(src, defined).taken
    keywords.words = filter(keywords.words, (id, word) => not has(taken, word))
  }
  return keywords
}

# The languages whose keywords a program can use, besides English: those that
# it names. Otherwise the words of its code tell, never its texts and comments,
# so that a word does not turn into a keyword because of them. Kana is Japanese
# and Hangul Korean. When all words are in Chinese characters, the keywords and
# functions among them tell whether they are Chinese or Japanese (打印 or 表示);
# a name that the program defines does not.
fn languages_of(src, defined = {}) {
  found = languages.letters_of(src)
  if languages.asked_for(src) != nil {
    return found
  }
  if len(found) > 0 {
    found = languages_by_letters(src)
  }
  return found + read_latin(src, defined).used
}

fn languages_by_letters(src) {
  ja = words_of(src, "ja")
  used = []
  if any(ja.words, languages.has_kana) {
    used = ["ja"]
  } else if any(ja.words, languages.has_chinese) {
    chinese = uses(ja, "zh", "ja")
    japanese = uses(words_of(src, "zh"), "ja", "zh")
    if chinese and not japanese {
      used = ["zh"]
    } else if japanese and not chinese {
      used = ["ja"]
    } else if chinese or any(ja.words, w => is_word_of(w, "ja")) {
      used = ["zh", "ja"]
    }
  }
  if any(ja.words, languages.has_hangul) {
    push(used, "ko")
  }
  return used
}

# The languages among Spanish, French and Portuguese whose keywords a program
# uses, judged by its words: `used`, all that explain as many of them when
# several do, as si does in Spanish and French. A word is a keyword of theirs
# only when nothing else explains it. The program would be wrong without that,
# so a program in English never changes its meaning: si = 3 stays what it is.
# `taken` has the names that would be such keywords.
fn read_latin(src, defined) {
  if LAST.src == src and len(defined) == 0 {
    return LAST.found
  }
  found = words_of(src, "en")
  taken = {}
  for name, how in found.own + map(defined, (yes, name) => true) {
    if how == true and has(LATIN_KEYWORDS, name) and not is_also_keyword(found, name) {
      taken[name] = true
    }
  }
  clues = {}
  is_sure = false
  for c in found.latin {
    if not has(taken, c.word) and get(found.own, c.word) != "arrow" {
      for language in LATIN_KEYWORDS[c.word] {
        add(clues, language)
      }
      is_sure = is_sure or c.beside or not (c.word in UNSURE)
    }
  }
  used = []
  if len(clues) > 0 {
    english = 0
    for word in found.words {
      if not has(found.own, word) and not has(defined, word) {
        of = get(NAMED, word, get(OTHERS, word, []))
        if "en" in of or languages.keyword_in(word, "en") != nil {
          english += 1
        } else {
          for language in filter(of, l => has(clues, l)) {
            add(clues, language)
          }
        }
      }
    }
    most = max(values(clues))
    if is_sure or (most > 1 and most > english) {
      used = filter(LATIN, l => get(clues, l, 0) == most)
    }
  }
  read = {used: used, taken: taken}
  if len(defined) == 0 {
    LAST.src = src
    LAST.found = read
  }
  return read
}

# Whether a program has a name in backticks, and the same word without them
# where a name cannot be: si `si` > 2 { … }.
fn is_also_keyword(found, name) {
  return any(found.latin, c => c.word == name and c.beside) and
    lexer.QUOTE + name + lexer.QUOTE in found.words
}

# What read_latin found last: it is asked about the same program many times.
let LAST = {src: nil, found: nil}

# Whether the words of a program show by themselves that it is in a language,
# and it means the same as with a line # lang: es, so that it needs none.
fn is_clear(src, language) {
  keywords = keywords_of(src)
  if not reads_alike(src, 0, len(src), keywords, languages.keywords_in([language])) {
    return false
  }
  if not (language in LATIN) {
    return language == "en" or language in keywords.languages
  }
  return main_language(src, lexer.tokenize(src, 0, len(src), keywords).toks, keywords) == language
}

# Whether a program without mistakes has the same tokens with other keywords.
fn reads_alike(src, start, end, keywords, others) {
  a = lexer.tokenize(src, start, end, keywords)
  b = lexer.tokenize(src, start, end, others)
  if a.mistake != nil or b.mistake != nil or a.toks.kinds != b.toks.kinds {
    return false
  }
  for i, kind in a.toks.kinds {
    if kind != "text" {
      if a.toks.vals[i] != b.toks.vals[i] {
        return false
      }
    } else {
      for part in a.toks.vals[i] {
        if part[1] == "code" and not reads_alike(src, part[2], part[3], keywords, others) {
          return false
        }
      }
    }
  }
  return true
}

# The words in the code of a program, read with the keywords of a language,
# and the names it defines: {words, own, latin}. Fields and keys are left out.
# `latin` has the names that Spanish, French or Portuguese have as a keyword,
# and whether each stands where only a keyword does: {word, beside}.
fn words_of(src, language) {
  found = {words: [], own: {}, latin: []}
  add_words(found, src, 0, len(src), languages.keywords_in([language]))
  return found
}

fn add_words(found, src, start, end, keywords) {
  toks = past_mistakes(src, lexer.tokenize(src, start, end, keywords), end, keywords)
  for name, how in names.defined_in(toks) + names.imported(toks) {
    if how != "key" and how != "arrow" {
      found.own[name] = true
    } else if how == "arrow" {
      found.own[name] = get(found.own, name, how)
    }
  }
  for i, kind in toks.kinds {
    if kind == "name" or kind == "kw" {
      if names.sign_at(toks, i - 1) != "." and names.sign_at(toks, i + 1) != ":" {
        word = src[toks.starts[i] + 1..toks.ends[i]]
        push(found.words, word)
        if kind == "name" and has(LATIN_KEYWORDS, word) {
          # In 3 en it is a unit, and in 3 en xs it is not.
          if not is_unit_place(toks, i) or is_value(toks, i + 1, VALUES) {
            push(found.latin, {word: word, beside: is_beside(toks, i)})
          }
        }
      }
    } else if kind == "text" {
      for part in toks.vals[i] {
        if part[1] == "code" {
          add_words(found, src, part[2], part[3], keywords)
        }
      }
    }
  }
}

# Whether a word stands right beside another word or value, as names never do:
# si x > 2, x en xs, } sino {.
fn is_beside(toks, i) {
  return is_value(toks, i + 1, VALUES + ["not", "fn"]) or is_value(toks, i - 1, VALUES) or
    names.sign_at(toks, i - 1) in ["\}", ")", "]"] or names.is_before_block(toks, i)
}

# The keywords that are values.
let VALUES = ["true", "false", "nil", "self"]

fn is_value(toks, i, keywords) {
  if i < 1 or i > len(toks.kinds) {
    return false
  }
  kind = toks.kinds[i]
  return kind in ["name", "num", "date", "money", "text"] or (kind == "kw" and toks.vals[i] in keywords)
}

# Whether a language has a keyword or a function of this name.
fn is_word_of(word, language) {
  return languages.keyword_in(word, language) != nil or language in get(NAMED, word, [])
}

# Whether there is a word that Osumium has in one language and not in the other,
# and that is no name of the program.
fn uses(found, language, other) {
  return any(found.words, word =>
    is_word_of(word, language) and not is_word_of(word, other) and not has(found.own, word))
}

# The tokens that tell which language a program is in: after a mistake it goes
# on with the next line, so that the message about the mistake is in the
# program's language too. `found` is what has been read up to the first one.
fn past_mistakes(src, found, end, keywords) {
  toks = found.toks
  while found.mistake != nil {
    i = found.start
    while i < end and src[i + 1] != "\n" {
      i += 1
    }
    if i == end {
      break
    }
    found = lexer.tokenize(src, i + 1, end, keywords)
    more = found.toks
    for k, kind in more.kinds {
      lexer.add(toks, kind, more.vals[k], more.starts[k], more.ends[k], more.spaced[k])
    }
  }
  return toks
}

# The language that most of a program's words are in; nil when it uses none
# and does not name one. For words that several languages have, that of its
# reader is likely (`page`).
fn main_language(src, toks, keywords, page = nil) {
  best = nil
  counts = words_in(src, toks, keywords, page)
  for language, count in counts {
    if best == nil or count > counts[best] {
      best = language
    }
  }
  if best == nil {
    asked = languages.asked_for(src)
    if asked != nil {
      return asked[1]
    }
    # 「やあ」を表示する: no word of it is in a table, but its letters tell.
    if len(keywords.languages) > 1 {
      return likeliest(keywords.languages[2..len(keywords.languages)], src, page)
    }
  }
  return best
}

# Which of several languages a program is in: that of the wording of its texts
# and names, or else its reader's, or else the first.
fn likeliest(found, src, page, own = {}) {
  if len(found) == 1 {
    return found[1]
  }
  told = wording_of(src, own)
  best = nil
  most = -1
  for language in found {
    count = 2 * get(told, language, 0)
    if language == page {
      count += 1
    }
    if count > most {
      best = language
      most = count
    }
  }
  return best
}

# How much the letters and words of a whole program, with its texts and
# comments, speak for each language. The names in `own` say nothing: y = 3 is
# not Spanish.
fn wording_of(src, own = {}) {
  told = {}
  for language in languages.letters_of(src) {
    add(told, language)
  }
  text = " " + join(map(lower(src), c => {
    if letters.is_letter(code_point(c)) or c in "¿¡" {
      c
    } else {
      " "
    }
  })) + " "
  for language, wording in WORDING {
    for part in wording {
      if contains(text, part) and not has(own, trim(part)) {
        add(told, language)
      }
    }
  }
  return told
}

# The language of a program for somebody who looks at it: when none of its
# words is one of Osumium, that of its texts and names. nil when nothing tells.
fn seen_language(src, page) {
  read = begin(src, page)
  if read.own != nil {
    return read.own
  }
  own = names.defined_in(read.toks)
  told = wording_of(src, own)
  if len(told) == 0 {
    return nil
  }
  return likeliest(keys(told), src, page, own)
}

# The languages that the words of a program are in, the first word's first.
# `c` is what begin returned, and has no mistake.
fn languages_used(c) {
  used = keys(words_in(c.src, c.toks, c.keywords, c.own))
  if len(used) > 0 {
    return used
  }
  if c.own != nil {
    return [c.own]
  }
  return ["en"]
}

# How many words of a program are in each language.
fn words_in(src, toks, keywords, page) {
  counts = {}
  # Words that several languages use (ordenar is Spanish and Portuguese) wait
  # until the others have been counted.
  shared = []
  asked = languages.asked_for(src)
  # What the program itself calls 単位 is no function of Osumium.
  own = names.defined_in(toks)
  for i, kind in toks.kinds {
    if kind == "kw" {
      found = languages_with(src[toks.starts[i] + 1..toks.ends[i]], keywords)
      if len(found) > 0 {
        push(shared, found)
      }
    } else if kind == "name" and not has(own, toks.vals[i]) and
        (has(NAMED, toks.vals[i]) or has(OTHERS, toks.vals[i])) {
      # A function's name counts wherever it is when the program has keywords
      # of that language. Otherwise it has to be called, and the program must
      # not name its languages: a variable called texto makes no program
      # Spanish.
      called = names.sign_at(toks, i + 1) == "(" or names.is_before_block(toks, i) or
        (names.is_first(toks, i) and i < len(toks.kinds) and toks.kinds[i + 1] == "text")
      if has(NAMED, toks.vals[i]) and (called or not is_unit_place(toks, i)) {
        push(shared, filter(NAMED[toks.vals[i]],
          l => l in keywords.languages or (called and asked == nil)))
      } else if called and asked == nil and has(OTHERS, toks.vals[i]) {
        push(shared, OTHERS[toks.vals[i]])
      }
    }
  }
  for found in shared {
    if len(found) == 1 {
      add(counts, found[1])
    }
  }
  for found in shared {
    if len(found) > 1 {
      most = max(map(found, l => get(counts, l, 0)))
      add(counts, likeliest(filter(found, l => get(counts, l, 0) == most), src, page))
    }
  }
  return counts
}

fn add(counts, language) {
  counts[language] = get(counts, language, 0) + 1
}

# The languages of a program that have a keyword written this way. One that is
# English too (test in French) counts for the others, and one that Spanish has
# from English (mod, and) for whichever the other words tell. None when it is
# written in full-width letters, which says nothing.
fn languages_with(word, keywords) {
  found = filter(keywords.languages, l => l != "en" and languages.keyword_in(word, l) != nil)
  keyword = languages.keyword_in(word, "en")
  if len(found) == 0 and keyword != nil {
    return ["en"] + filter(LATIN, l => languages.spelled_in(keyword, l) == word)
  }
  return found
}

# After a number or a conversion (35 min, -> min/km) a word is a unit.
fn is_unit_place(toks, i) {
  if i == 1 {
    return false
  }
  kind = toks.kinds[i - 1]
  val = toks.vals[i - 1]
  return kind == "num" or (kind == "op" and val == "->") or (kind == "kw" and val == "to")
}

# The language for messages about a program, when it decides: its own, or
# Japanese or Korean when its texts are in them. nil when it does not.
fn message_language(src, own) {
  if own != nil and own != "en" {
    return own
  }
  used = languages.letters_of(src)
  if len(used) > 0 and used[1] in ["ja", "ko"] {
    return used[1]
  }
  return nil
}
