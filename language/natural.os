# Natural wording: the many ways people say the same thing.
#
# - Other words for a function: 見せる(x) and show(x) print, xs.append(4)
#   adds to a list (the `others` in words.FUNCTIONS).
# - The endings of verbs, on built-in functions and on the program's own:
#   表示する(x), 表示して(x), 見せて(x), 출력하세요(x), imprime(x),
#   affichez(x) (`plain_forms`).
# - Japanese and Korean sentences that name things first and mark them with
#   particles: 「こんにちは」を表示する, リスト に 5 を 追加する,
#   "안녕"을 출력하세요. Words written together, like リストに5, are taken
#   apart by `split_glued`, and 人の名前 by `split_no`.
#
# A word is read this way only when it is not a name already: the program's
# own names and those of the built-in functions come first. `own` has the
# program's names, as the keys of a map.

import "languages"
import "letters"
import "words"

# The function each other word stands for.
let OTHERS = {}

for about in words.FUNCTIONS {
  for word in about.others {
    OTHERS[word] = about.names[1]
  }
}

# Names from spreadsheets or other languages whose meaning differs from the
# lowercase function in Lang: LOG(100) is base 10 in Excel, not natural log;
# INDEX(xs, i) is xs[i], not index_of; VALUE("123") parses text, not strips a
# unit; ROWS(t) counts rows, not the UI layout function row.
let DO_NOT_GUESS = ["LOG", "INDEX", "VALUE", "ROWS"]

# What a word that is not a name stands for: {own, name}, one of the
# program's names or a built-in function by its English name. nil if it is
# nothing Osumium knows.
fn resolve(word, own) {
  if word in DO_NOT_GUESS {
    return nil
  }
  found = get(OTHERS, word)
  if found != nil {
    return {own: false, name: found}
  }
  for plain in plain_forms(word) {
    if has(own, plain) {
      return {own: true, name: plain}
    }
    found = languages.canonical(plain)
    if found == nil {
      found = get(OTHERS, plain)
    }
    if found != nil {
      return {own: false, name: found}
    }
  }
  return nil
}

# Whether a word is a field or a function of something: one of the program's
# names, a built-in function, or another word for one.
fn is_member(word, own) {
  return has(own, word) or languages.canonical(word) != nil or resolve(word, own) != nil
}

# ------------------------------------------------------- endings of verbs

# The u, i, e and o forms of each consonant: 書く, 書き, 書け, 書こ.
let ROWS = [
  "くきけこ", "ぐぎげご", "すしせそ", "つちてと", "ぬにねの", "ふひへほ",
  "ぶびべぼ", "むみめも", "るりれろ", "ういえお"
]
let I = 2
let E = 3
let O = 4
# Endings that make a verb of a noun: 表示する, 表示して, 표시합니다.
let SURU = [
  "してください", "してくれ", "しなさい", "しましょう", "すること", "させる",
  "します", "しよう", "しろ", "せよ", "して", "する"
]
let HADA = [
  "해주십시오", "해주세요", "하십시오", "해줘요", "하세요", "합니다", "하시오",
  "해줘", "해요", "해라", "하기", "하다", "하라", "하자", "한다", "하고", "해"
]
# Those of 주다, to give, as in "show me": 보여주세요 is 보여주기.
let JUDA = ["주십시오", "주세요", "줍니다", "줘요", "주다", "주라", "주자", "줘"]
let POLITE = [
  ["てください", "て"], ["でください", "で"], ["てくれ", "て"],
  ["でくれ", "で"], ["なさい", "ます"], ["ましょう", "ます"]
]
# The te form: 書いて, 泳いで, 出して, 待って, 読んで, 見せて.
let TE = [
  ["いて", "く"], ["いで", "ぐ"], ["して", "す"], ["って", "うつる"],
  ["んで", "むぶぬ"], ["て", "る"]
]
# Making something into something: 数値にする, 文字列に変換.
let INTO = ["に変換", "に変える", "に変えて", "に"]
# Spanish, Portuguese and French: imprime is imprimir, mostre mostrar,
# affiche afficher, choisis choisir, écris écrire; English: prints is print.
let LATIN = [
  ["iendo", ["er", "ir"]], ["ando", ["ar"]], ["issez", ["ir"]],
  ["issons", ["ir"]], ["ez", ["er"]], ["ons", ["er"]], ["ad", ["ar"]],
  ["ed", ["er"]], ["id", ["ir"]], ["is", ["ir"]], ["a", ["ar", "ir", "er"]],
  ["e", ["ir", "er", "ar"]], ["an", ["ar"]], ["en", ["er", "ir"]],
  ["s", ["re", ""]]
]

# The plain forms a word may be a form of, the most likely first: 表示して
# is 表示, 見せて 見せる, 取り出して 取り出す, 출력하세요 출력, imprime
# imprimir.
fn plain_forms(word) {
  kana = false
  hangul = false
  latin = false
  letters_only = true
  for c in word {
    n = code_point(c)
    if n < 128 {
      latin = true
    } else if languages.is_kana(n) {
      kana = true
    } else if n >= 44032 and n <= 55215 {
      hangul = true
    }
    if c != "_" and not letters.is_letter(n) {
      letters_only = false
    }
  }
  forms = []
  if kana {
    forms = japanese_forms(word)
  }
  if hangul {
    forms = forms + korean_forms(word)
  }
  if latin and letters_only {
    forms = forms + latin_forms(word)
  }
  return filter(unique(forms), form => form != "" and form != word)
}

# A word without its ending: nil if it does not end so, or is nothing else.
fn before(word, ending) {
  if len(word) > len(ending) and ends_with(word, ending) {
    return word[1..len(word) - len(ending)]
  }
  return nil
}

fn without_last(word) {
  return word[1..len(word) - 1]
}

# The u form of a word that ends in the form `k` of its row: 書き is 書く.
# nil if there is none.
fn u_form(word, k) {
  for row in ROWS {
    if row[k] == word[-1] {
      return without_last(word) + row[1]
    }
  }
  return nil
}

fn japanese_forms(word) {
  # Polite requests and suggestions first become a plain te or masu form.
  all = [word]
  for ending in POLITE {
    stem = before(word, ending[1])
    if stem != nil {
      push(all, stem + ending[2])
    }
  }
  forms = []
  for w in all {
    # 表示する, 表示して and 表示しなさい are 表示.
    for ending in SURU {
      push_some(forms, before(w, ending))
    }
    for verb in dictionary_forms(w) {
      if verb != w {
        push(forms, verb)
      }
      # A verb names its noun too: 並べ替える is 並べ替え, 取り出す 取り出し.
      push_some(forms, before(verb, "る"))
      if len(verb) > 1 {
        for row in ROWS {
          if row[1] == verb[-1] {
            push(forms, without_last(verb) + row[I])
          }
        }
      }
    }
  }
  into = []
  for w in all + forms {
    for ending in INTO {
      push_some(into, before(w, ending))
    }
  }
  return forms + into
}

fn push_some(list, value) {
  if value != nil {
    push(list, value)
  }
}

# The verbs, as a dictionary has them, that a word may be a form of; the word
# itself is the last.
fn dictionary_forms(w) {
  forms = []
  for ending in TE {
    stem = before(w, ending[1])
    if stem != nil {
      for last in ending[2] {
        push(forms, stem + last)
      }
      break
    }
  }
  # 見せます is 見せる, 書きます 書く.
  stem = before(w, "ます")
  if stem != nil {
    push(forms, stem + "る")
    push_some(forms, u_form(stem, I))
  }
  # Commands and suggestions: 見せよう, 書こう, 見せろ, 書け.
  if ends_with(w, "よう") {
    if len(w) > 2 {
      push(forms, before(w, "よう") + "る")
    }
  } else if before(w, "う") != nil {
    push_some(forms, u_form(before(w, "う"), O))
  }
  for ending in ["ろ", "よ"] {
    if before(w, ending) != nil {
      push(forms, before(w, ending) + "る")
    }
  }
  if len(w) > 1 {
    push_some(forms, u_form(w, E))
  }
  push(forms, w)
  return forms
}

fn korean_forms(word) {
  forms = []
  push_some(forms, first_stem(word, HADA, ""))
  push_some(forms, first_stem(word, JUDA, "주기"))
  push_some(forms, first_stem(word, ["으세요", "세요", "어요", "아요", "다"], "기"))
  return forms
}

fn first_stem(word, endings, ending) {
  for e in endings {
    stem = before(word, e)
    if stem != nil {
      return stem + ending
    }
  }
  return nil
}

fn latin_forms(word) {
  small = lower(word)
  forms = [small]
  for ending in LATIN {
    stem = before(small, ending[1])
    if stem != nil and len(stem) >= 2 {
      for other in ending[2] {
        push(forms, stem + other)
      }
    }
  }
  return forms
}

# ---------------------------------------------------------------- particles

# What each particle says about the word before it: "object", the thing
# acted on; "goal", where it goes; "source", where it comes from; "with";
# "place", where or by what; "until".
let PARTICLES = {
  "を": "object", "に": "goal", "へ": "goal", "から": "source", "と": "with",
  "で": "place", "まで": "until", "을": "object", "를": "object",
  "에게": "goal", "에": "goal", "으로": "goal", "로": "goal",
  "에서": "source", "와": "with", "과": "with"
}
# Words after a verb that only make it polite: 表示 する, 출력 하세요.
let HELPERS = [
  "する", "して", "します", "しなさい", "してください", "しろ", "せよ", "しよう",
  "しましょう", "하기", "하다", "해", "해요", "하세요", "해주세요", "합니다",
  "하라", "해라", "하자"
]
# Which argument each particle marks, for the functions where that is not
# the order in which they are written.
let FRAMES = {
  push: {goal: 1, object: 2}, remove: {source: 1, object: 2},
  write_text: {goal: 1, object: 2}, append_text: {goal: 1, object: 2}
}

fn is_particle(word) {
  return has(PARTICLES, word)
}

fn is_helper(word) {
  return word in HELPERS
}

# The particle a word starts with, when something follows it: と表示する.
fn leading_particle(word) {
  for size in [2, 1] {
    if len(word) > size and is_particle(word[1..size]) {
      return word[1..size]
    }
  }
  return nil
}

# The particle a word ends with, when something is before it: 변수를.
fn trailing_particle(word) {
  for size in [2, 1] {
    if len(word) > size and is_particle(word[len(word) - size + 1..len(word)]) {
      return word[len(word) - size + 1..len(word)]
    }
  }
  return nil
}

# The order to pass arguments in, from what their particles say: for push,
# ["object", "goal"] (5 を リスト に 追加) gives [2, 1], the second one
# written goes first. nil keeps the order they are written in.
fn arrange(function_name, roles) {
  frame = get(FRAMES, function_name)
  if frame == nil {
    return nil
  }
  order = map(roles, role => 0)
  for i, role in roles {
    slot = get(frame, role)
    if slot == nil or slot > len(order) {
      return nil
    }
    if order[slot] != 0 {
      return nil
    }
    order[slot] = i
  }
  return order
}

# ------------------------------------------------- words written together

# Takes apart a word that runs names, numbers and particles together:
# リストに5 is リスト, に, 5. Each piece is {start, end, kind}, with places as
# in tokens, counted from the start of the word; kinds are "name", "number"
# and "particle". nil when it cannot be read so.
fn split_glued(word, own) {
  pieces = []
  if glued_from(word, 0, own, pieces) {
    return pieces
  }
  return nil
}

fn glued_from(word, start, own, pieces) {
  for piece in operands(word, start, own) {
    push(pieces, piece)
    if piece.end == len(word) {
      if any(pieces, p => p.kind == "particle") {
        return true
      }
    } else {
      for size in [2, 1] {
        end = piece.end + size
        if end <= len(word) and is_particle(word[piece.end + 1..end]) {
          push(pieces, {start: piece.end, end: end, kind: "particle"})
          if end == len(word) or glued_from(word, end, own, pieces) {
            return true
          }
          pop(pieces)
        }
      }
    }
    pop(pieces)
  }
  return false
}

# The numbers and names that can be at a place in a word, long names first.
fn operands(word, start, own) {
  found = []
  end = start
  while end < len(word) and word[end + 1] >= "0" and word[end + 1] <= "9" {
    end += 1
  }
  if end > start {
    push(found, {start: start, end: end, kind: "number"})
  }
  end = len(word)
  while end > start {
    if has(own, word[start + 1..end]) {
      push(found, {start: start, end: end, kind: "name"})
    }
    end -= 1
  }
  return found
}

# 人の名前, リストの長さ: one of the program's names, の, and the field or
# function to take of it, maybe again (会社の社長の名前). Gives how many
# characters are before each の that joins two parts; nil if it is not so.
fn split_no(word, own) {
  joints = []
  for i, c in word {
    if c == "の" {
      push(joints, i - 1)
    }
  }
  # The longest of the program's names that the word starts with counts.
  k = len(joints)
  while k >= 1 {
    if has(own, word[1..joints[k]]) {
      cuts = cuts_after(word, joints, k, own)
      if cuts != nil {
        return cuts
      }
    }
    k -= 1
  }
  return nil
}

fn cuts_after(word, joints, k, own) {
  cuts = [joints[k]]
  start = joints[k] + 1
  for next in joints[k + 1..len(joints)] {
    if next == start {
      return nil
    }
    if is_member(word[start + 1..next], own) {
      push(cuts, next)
      start = next + 1
    }
  }
  if start < len(word) and is_member(word[start + 1..len(word)], own) {
    return cuts
  }
  return nil
}
