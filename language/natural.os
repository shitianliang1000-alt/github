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
# - Japanese that compares and orders in words: 点が60以上なら, 数を多い順に
#   並べて表示する, 明細の金額 を 費目ごとに 合計する. `split_phrase` takes such
#   words apart, and parser.os reads what they say.
#
# A word is read this way only when it is not a name already: the program's
# own names and those of the built-in functions come first. `own` has the
# program's names, as the keys of a map.

import "languages"
import "letters"
import "words"
import "../runtime/units"

# The function each other word stands for.
let OTHERS = {}

for about in words.FUNCTIONS {
  for word in about.others {
    OTHERS[word] = about.names[1]
  }
}

# What a word that is not a name stands for: {own, name}, one of the
# program's names or a built-in function by its English name. nil if it is
# nothing Osumium knows.
fn resolve(word, own) {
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
# characters are before each の that joins two parts; nil if it is not so. With
# `any_part` the part can have any name, as the columns of a CSV file do, which
# no program shows: 明細の金額.
fn split_no(word, own, any_part = false) {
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
      cuts = cuts_after(word, joints, k, own, any_part)
      if cuts != nil {
        return cuts
      }
    }
    k -= 1
  }
  return nil
}

fn cuts_after(word, joints, k, own, any_part) {
  cuts = [joints[k]]
  start = joints[k] + 1
  for next in joints[k + 1..len(joints)] {
    if next == start {
      return nil
    }
    if any_part or is_member(word[start + 1..next], own) {
      push(cuts, next)
      start = next + 1
    }
  }
  if start < len(word) and (any_part or is_member(word[start + 1..len(word)], own)) {
    return cuts
  }
  return nil
}

# ------------------------------------------- comparing and ordering in words

# 点 が 60 以上: the words after what something is compared with.
let COMPARES = {
  "以上": ">=", "以下": "<=", "未満": "<", "以降": ">=", "以後": ">=", "以前": "<=",
  "でない": "!=", "ではない": "!=", "じゃない": "!="
}
# 点 が 60 より 大きい, and 大きければ: these without their い.
let MORE = ["大き", "多", "高", "長", "重", "遅", "新し", "広", "強"]
let LESS = ["小さ", "少な", "低", "安", "短", "軽", "早", "古", "狭", "弱"]
let SIDES = {"上": ">", "後": ">", "あと": ">", "下": "<", "前": "<"}
# 点 が 60 を 超える, 60 を 下回ったら.
let PASSES = {
  "超える": ">", "超えた": ">", "超え": ">", "上回る": ">", "上回った": ">", "上回っ": ">",
  "下回る": "<", "下回った": "<", "下回っ": "<", "上回": ">", "下回": "<"
}
# Those that an ending follows.
let STEMS = ["超え", "上回っ", "下回っ", "上回", "下回", "等し", "違", "異な"]
# 点 が 60 と 同じ, 名前 が 「花子」 と 違う.
let SAME = {
  "等しい": "==", "等し": "==", "同じ": "==", "違う": "!=", "異なる": "!=", "違": "!=", "異な": "!="
}
# What stands for なら. The first ones end a verb or an adjective, so they come
# only right after its stem: 大きければ, 超えたら, 違えば, 異なれば.
let IF_ENDINGS = ["ければ", "かったら", "たら", "えば", "れば"]
let IF_WORDS = [
  "であるならば", "であるなら", "であれば", "だったら", "の場合には", "の場合は", "の場合", "のときには",
  "のときは", "のとき", "の時は", "の時", "ならば", "なら"
]
let AFTER_ADJECTIVES = ["場合には", "場合は", "場合", "ときは", "とき", "時は", "時"]
let DURING = ["のあいだ", "の間は", "の間"]
let JOINS = {"かつ": "and", "または": "or"}
let REPEATING = ["繰り返す", "くりかえす"]
# The time of day and the date, as people call them.
let MOMENTS = {
  "今の時刻": "clock", "いまの時刻": "clock", "現在の時刻": "clock", "今の時間": "clock",
  "現在の時間": "clock", "今の日時": "moment", "現在の日時": "moment", "現在日時": "moment",
  "今": "moment", "いま": "moment", "現在": "moment", "今日の日付": "today", "今の日付": "today",
  "現在の日付": "today", "本日": "today", "今日の曜日": "weekday"
}
# The same for names of functions, which mean what they give only in a
# sentence that shows something: 時刻を表示する.
let SHOWN_MOMENTS = {now: "clock", time: "clock", today: "today", date: "today"}
let SHOWING = ["print", "show_big"]

# 多い順に, 名前順に, 金額の高い順に.
let IN_ORDER = ["順番に", "順番で", "順に", "順で"]
let PLAIN_ORDERS = {
  "昇": "asc", "降": "desc", "逆": "reverse", "五十音": "asc", "あいうえお": "asc", "辞書": "asc",
  "アルファベット": "asc"
}
# 費目ごとに, 店別に.
let EACH = ["ごとに", "毎に", "別に"]
# No column is called so: these are particles, and verbs that go on.
let NOT_IN_COLUMN = [
  "が", "は", "を", "に", "へ", "して", "えて", "べて", "けて", "んで", "って"
]
# What is done with each part: these only put them together.
let DIVIDING = ["分ける", "まとめる", "分類", "仕分ける", "仕分け", "グループ分け", "グループ化"]
let ADDING_UP = ["集計"]
let LOADING = ["読み込む", "読み込み", "読込む", "読込", "読みこむ"]
# "./data" を 読む許可が必要: what is said between the folder and its end.
let ASKING = [
  "許可が必要です", "許可が必要", "許可が要ります", "許可が要る", "許可がほしい", "許可が欲しい",
  "許可をください", "許可を求めます", "許可を求める", "権限が必要です", "権限が必要"
]
let IN_FOLDER = ["の中のファイル", "のファイル", "の中身", "の中", "フォルダ", "のフォルダ"]
let PERMISSIONS = {
  "読む": "files.read", "読み取る": "files.read", "読み込む": "files.read", "見る": "files.read",
  "書く": "files.write", "書き込む": "files.write", "書き出す": "files.write",
  "保存する": "files.write"
}

# Whether a word stands for なら, の間, かつ or または where it is written alone:
# の場合. The keyword it is, or nil.
fn joining(word) {
  if word in IF_WORDS {
    return "then"
  }
  if word in DURING {
    return "の間"
  }
  return get(JOINS, word)
}

# Whether a word only compares or joins, so that it is no unit of the number
# before it: 60 以上.
fn is_comparing(word) {
  return has(COMPARES, word) or word in ["が", "は", "より", "で"] or
    any(["以上", "以下", "未満"], start => starts_with(word, start))
}

# > for 大きい, < for 少ない and 前; nil for other words.
fn size_word(word) {
  side = get(SIDES, word)
  if side != nil {
    return side
  }
  stem = before(word, "い")
  if stem == nil {
    # 大きければ has its ending taken off.
    stem = word
  }
  if stem in MORE {
    return ">"
  }
  if stem in LESS {
    return "<"
  }
  return nil
}

# What a word such as 多い順に says about how something is done: {k: "order",
# by, down}, {k: "reverse"} or {k: "each", by}, where `by` is the names of the
# column, 日付の年月 as two, or nil. nil for any other word.
fn manner(word) {
  for ending in IN_ORDER {
    stem = before(word, ending)
    if stem != nil {
      return order_said(stem)
    }
  }
  for ending in EACH {
    stem = before(word, ending)
    if stem != nil and is_column(stem) {
      return {k: "each", by: split(stem, "の")}
    }
  }
  return nil
}

fn order_said(stem) {
  known = get(PLAIN_ORDERS, stem)
  if known == "reverse" {
    return {k: "reverse"}
  }
  if known != nil {
    return {k: "order", by: nil, down: known == "desc"}
  }
  for way in [[MORE, true], [LESS, false]] {
    for adjective in way[1] {
      word = adjective + "い"
      if stem == word {
        return {k: "order", by: nil, down: way[2]}
      }
      # 金額の多い順, 金額が多い順
      for joint in ["の", "が"] {
        column = before(stem, joint + word)
        if column != nil and is_column(column) {
          return {k: "order", by: split(column, "の"), down: way[2]}
        }
      }
    }
  }
  if is_column(stem) and size_word(stem) == nil {
    return {k: "order", by: split(stem, "の"), down: false}
  }
  return nil
}

fn is_column(word) {
  return not any(NOT_IN_COLUMN, particle => contains(word, particle)) and
    not ("" in split(word, "の"))
}

# Whether a verb is one of these in any of its forms: 分けて is 分ける.
fn is_form_of(word, verbs) {
  return word in verbs or any(plain_forms(word), plain => plain in verbs)
}

fn is_verb(word, own) {
  return has(own, word) or languages.canonical(word) != nil or resolve(word, own) != nil or
    is_form_of(word, DIVIDING + ADDING_UP + LOADING)
}

# Whether something else is to be done after a verb: 並べ替えて, 読み込んで.
fn goes_on(word) {
  return len(word) > 1 and (ends_with(word, "て") or ends_with(word, "で"))
}

# What a needs line says after its folder, in the words of a sentence:
# を読む許可が必要 is files.read. nil when it says something else. The words
# come without the spaces between them.
fn permission_asked(said) {
  for ending in ASKING {
    rest = before(said, ending)
    if rest == nil {
      continue
    }
    for start in IN_FOLDER {
      if starts_with(rest, start) {
        rest = rest[len(start) + 1..len(rest)]
        break
      }
    }
    if len(rest) > 1 and rest[1] in ["を", "に", "へ", "から"] {
      rest = rest[2..len(rest)]
    } else if starts_with(rest, "から") {
      rest = rest[3..len(rest)]
    }
    if ends_with(rest, "ための") {
      rest = before(rest, "ための")
    }
    return get(PERMISSIONS, rest)
  }
  return nil
}

# Takes apart a word in which Japanese compares, orders or joins what it does:
# 点が60以上なら is 点, が, 60, 以上 and なら, and 並べ替えて表示する is 並べ替えて and
# 表示する. Each piece is {start, end, kind, val}, as in split_glued; kinds are
# those of tokens. `follows` is what comes before the word: "start", "value",
# "number", "particle" or "going" (after 並べて). nil when it says nothing of
# this kind, so that the word stays as it is.
fn split_phrase(word, own, follows) {
  if len(word) < 2 or not any(HINTS, hint => contains(word, hint)) {
    return nil
  }
  if manner(word) != nil and not (follows in ["value", "number"]) {
    return nil
  }
  state = follows
  while true {
    pieces = []
    if phrase_from(word, 0, state, own, pieces) {
      return pieces
    }
    if state == "start" {
      break
    }
    state = "start"
  }
  # What is wrong with 合計額が60以上なら is only that nothing is called 合計額.
  for i in 2..len(word) - 1 {
    rest = []
    if word[i] in ["が", "は"] and phrase_from(word, i, "topic", own, rest) {
      return [piece_of(word, 0, i - 1, "name"), piece_of(word, i - 1, i, "name")] + rest
    }
  }
  if ends_with(word, "が") {
    return [piece_of(word, 0, len(word) - 1, "name"), piece_of(word, len(word) - 1, len(word), "name")]
  }
  for ending in IF_WORDS {
    stem = before(word, ending)
    if stem != nil {
      return [piece_of(word, 0, len(stem), "name"), keyword_piece(len(stem), len(word), "then")]
    }
  }
  return nil
}

# Only words with one of these in them can be such a phrase.
let HINTS = [
  "が", "は", "以", "未満", "より", "なら", "れば", "たら", "場合", "とき", "時", "の間", "のあいだ",
  "かつ", "または", "もし", "ごと", "毎", "別", "順", "て", "で", "同じ", "等し", "違", "異な", "超え",
  "回"
]

fn piece_of(word, start, end, kind) {
  return {start: start, end: end, kind: kind, val: word[start + 1..end], says: false, next: ""}
}

fn keyword_piece(start, end, keyword) {
  return {start: start, end: end, kind: "kw", val: keyword, says: true, next: "start"}
}

# Reads the rest of a word from `at` on, after what `state` says:
#   start      nothing, なら, かつ
#   topic      点が: something to compare with comes now
#   value      a value
#   number     a number, which may have a unit
#   amount     a number with its unit, which may go on: 1時間30分
#   than       より
#   stem       大き, whose ending is ければ
#   compared   以上
#   again      80以上で: another number
#   particle   を, に
#   going      並べて, 多い順に
#   done       the last verb
fn phrase_from(word, at, state, own, pieces) {
  if at == len(word) {
    return state != "stem" and any(pieces, piece => piece.says)
  }
  for piece in choices(word, at, state, own) {
    push(pieces, piece)
    if phrase_from(word, piece.end, piece.next, own, pieces) {
      return true
    }
    pop(pieces)
  }
  return false
}

# What can come next, the most likely first.
fn choices(word, at, state, own) {
  found = []
  rest = word[at + 1..len(word)]
  # Adds the word that is next, when it is.
  add = (text, kind, val, says, next) => {
    if starts_with(rest, text) {
      push(found, {start: at, end: at + len(text), kind: kind, val: val, says: says, next: next})
    }
  }
  if state == "stem" {
    for ending in IF_ENDINGS {
      add(ending, "kw", "then", true, "start")
    }
    return found
  }
  if state in ["value", "number", "amount", "compared"] {
    if state == "number" {
      add_units(rest, add)
    }
    if state == "amount" {
      add_number(rest, add)
    }
    if state != "compared" {
      for text in COMPARES {
        add(text, "name", text, true, "compared")
      }
      add("超", "name", "より大きい", true, "compared")
      add("より", "name", "より", true, "than")
      add("でなければ", "kw", "else", true, "start")
      add("が", "name", "が", true, "topic")
      add("は", "name", "は", true, "topic")
      for text in REPEATING {
        add(text, "kw", "repeat", true, "start")
      }
      for text in PARTICLES {
        if text != "で" and not languages.has_hangul(text) {
          kind = "name"
          val = text
          keyword = languages.keyword_in(text, "ja")
          if keyword != nil {
            kind = "kw"
            val = keyword
          }
          add(text, kind, val, false, "particle")
        }
      }
    } else {
      add("で", "name", "で", true, "again")
      if rest[1] >= "0" and rest[1] <= "9" {
        add_number(rest, add)
      }
    }
    for text in IF_WORDS {
      add(text, "kw", "then", true, "start")
    }
    for text in DURING {
      add(text, "kw", "の間", true, "start")
    }
    if state == "compared" {
      # 0より大きい間, 60より低い場合
      add("間", "kw", "の間", true, "start")
      for text in AFTER_ADJECTIVES {
        add(text, "kw", "then", true, "start")
      }
    }
    for text, keyword in JOINS {
      add(text, "kw", keyword, true, "start")
    }
    return found
  }
  if state == "than" {
    for stem in MORE + LESS {
      add(stem + "い", "name", stem + "い", true, "compared")
      add(stem, "name", stem, true, "stem")
    }
    for text in SIDES {
      add(text, "name", text, true, "compared")
    }
    return found
  }
  if state == "done" {
    return found
  }
  if state == "particle" {
    for text in keys(PASSES) + keys(SAME) {
      if text in STEMS {
        add(text, "name", text, true, "stem")
      } else {
        add(text, "name", text, true, "compared")
      }
    }
  }
  if state == "start" {
    add("もし", "kw", "if", true, "start")
  }
  add_number(rest, add)
  if state != "topic" and state != "again" {
    # 多い順に and the verbs come after what they are about.
    end = 2
    while end <= len(rest) {
      part = rest[1..end]
      if part[-1] in ["に", "で"] and manner(part) != nil {
        add(part, "name", part, true, "going")
      }
      end += 1
    }
    end = len(rest)
    if state == "going" and languages.keyword_in(rest, "ja") == "return" {
      add(rest, "kw", "return", true, "done")
    }
    if is_verb(rest, own) {
      add(rest, "name", rest, state == "going", "done")
    }
    end = len(rest) - 1
    while end > 1 {
      part = rest[1..end]
      if goes_on(part) and is_verb(part, own) {
        add(part, "name", part, true, "going")
      }
      end -= 1
    }
  }
  for text in MOMENTS {
    add(text, "name", text, false, "value")
  }
  end = len(rest)
  while end > 0 {
    if has(own, rest[1..end]) {
      add(rest[1..end], "name", rest[1..end], false, "value")
    }
    end -= 1
  }
  # 行の金額が: a part of one of the program's names, whatever it is called.
  end = 1
  while end < len(rest) {
    if rest[end + 1] == "の" and has(own, rest[1..end]) {
      for last in end + 2..len(rest) {
        add(rest[1..last], "name", rest[1..last], false, "value")
      }
    }
    end += 1
  }
  return found
}

fn add_number(rest, add) {
  size = 0
  while size < len(rest) and rest[size + 1] >= "0" and rest[size + 1] <= "9" {
    size += 1
  }
  if size > 0 {
    add(rest[1..size], "num", rest[1..size], false, "number")
  }
}

# The unit of the number before: known ones, and then any short word that
# something to compare follows (3箱以上).
fn add_units(rest, add) {
  end = len(rest)
  while end > 0 {
    meant = units.resolve(rest[1..end])
    if meant.unit == nil or meant.unit.kind != "own" {
      add(rest[1..end], "name", rest[1..end], false, "amount")
    }
    end -= 1
  }
  for end in 1..min(4, len(rest) - 1) {
    after = rest[end + 1..len(rest)]
    if any(COMPARES, text => starts_with(after, text)) or starts_with(after, "より") {
      add(rest[1..end], "name", rest[1..end], false, "value")
    }
  }
}
