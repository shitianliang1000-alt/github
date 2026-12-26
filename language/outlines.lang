# The outlines of blocks, for the words that start them: after `if`, a whole
# if … { … } to fill in, in the language of the program.

import "languages"
import "translate"
import "words"

# In English, and with English words in the order of Japanese where that is
# another one. `select` is the word to write first; without one the cursor
# goes inside the first block.
let OUTLINES = [
  {
    keyword: "if", text: "if condition \{\n  \n\}",
    ja: "if condition then \{\n  \n\}", select: "condition"
  },
  {
    keyword: "if", text: "if condition \{\n  \n\} else \{\n  \n\}",
    ja: "if condition then \{\n  \n\} else \{\n  \n\}", select: "condition"
  },
  {
    keyword: "for", text: "for item in items \{\n  \n\}",
    ja: "for item を items in \{\n  \n\}", select: "item"
  },
  {
    keyword: "while", text: "while condition \{\n  \n\}",
    ja: "condition の間 \{\n  \n\}", select: "condition"
  },
  {
    keyword: "repeat", text: "repeat 3 \{\n  \n\}",
    ja: "3回 repeat \{\n  \n\}", select: "3"
  },
  {
    keyword: "fn", text: "fn name(x) \{\n  return x\n\}",
    ja: "fn name(x) \{\n  x を return\n\}", select: "name"
  },
  {
    keyword: "class",
    text: "class Name \{\n  field = 0\n\n  fn method() \{\n    return self.field\n  \}\n\}",
    ja: "class Name \{\n  field = 0\n\n  fn method() \{\n    self.field を return\n  \}\n\}",
    select: "Name"
  },
  {
    keyword: "try", text: "try \{\n  \n\} catch problem \{\n  print(problem)\n\}", select: nil
  },
  {
    keyword: "match", text: "match x \{\n  1 => print(1)\n  else => print(2)\n\}", select: "x"
  },
  {
    keyword: "test", text: "test \"name\" \{\n  expect 1 + 1 == 2\n\}", select: "name"
  }
]

# The other words of the outlines, in the order of words.LANGUAGES.
let BLANKS = [
  ["condition", "条件", "条件", "조건", "condición", "condition", "condição"],
  ["item", "要素", "元素", "항목", "elemento", "élément", "elemento"],
  ["items", "リスト", "列表", "목록", "elementos", "éléments", "elementos"],
  ["name", "名前", "名字", "이름", "nombre", "nom", "nome"],
  ["Name", "名前", "名字", "이름", "Nombre", "Nom", "Nome"],
  ["field", "項目", "字段", "필드", "campo", "champ", "campo"],
  ["method", "処理", "方法", "메서드", "método", "méthode", "método"],
  ["problem", "問題", "问题", "문제", "problema", "problème", "problema"],
  ["1 s", "1秒", "1秒", "1초", "1 s", "1 s", "1 s"]
]

# The outlines in a language: [{keyword, word, text, select, shape}, …].
# `word` is what each is found by, `select` how many characters are before
# and up to the end of what to select, and `shape` the outline in one line.
fn outlines_in(language) {
  k = languages.place(language)
  own_words = {}
  for row in BLANKS {
    own_words[row[1]] = row[k]
  }
  found = []
  for o in OUTLINES {
    word = word_for(o.keyword, language)
    if word != nil {
      code = o.text
      if language == "ja" {
        code = get(o, "ja", code)
      }
      text = translate.translated(code, language, own_words)
      push(found, {
        keyword: o.keyword, word: word, text: text, shape: shape_of(text),
        select: selection(text, o.select, own_words)
      })
    }
  }
  return found
}

# One of the other words, in a language.
fn blank(word, language) {
  return filter(BLANKS, row => row[1] == word)[1][languages.place(language)]
}

# Japanese has no word for while, but writes の間 after the condition.
fn word_for(keyword, language) {
  own = languages.spellings(keyword, language)
  if len(own) == 0 and keyword == "while" {
    own = languages.spellings("の間", language)
  }
  if len(own) == 0 {
    return nil
  }
  return own[1]
}

fn selection(text, word, own_words) {
  if word == nil {
    at = index_of(text, "\{\n") + 1
    while text[at + 1] == " " {
      at += 1
    }
    return [at, at]
  }
  word = get(own_words, word, word)
  at = index_of(text, word) - 1
  return [at, at + len(word)]
}

# if condition { … } else { … }
fn shape_of(text) {
  return join(filter(split_lines(text), l => l != "" and not starts_with(l, " ")), " … ")
}
