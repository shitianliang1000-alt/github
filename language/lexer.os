# The lexer: the text of a program as tokens, in any of its languages.
#
# It is forgiving about how people type, above all on Japanese and Chinese
# keyboards: full-width letters and digits (ｘ＝１２), 、 as a comma, 。 at
# the end of a statement, × ÷ − ≠ ≤ ≥ → and 〜 for a range all work. Texts
# are written with "…", '…', 「…」, 『…』, “…” or ‘…’. A name in backticks,
# `si`, is one in every language, also where si is a keyword.
#
# The tokens are kept in lists side by side, one place per token:
#   kinds   "num", "date", "money" ($5), "text", "name", "kw", "op", "nl" (the end
#           of a statement) or "eof"
#   vals    the digits, the name, the keyword (see languages.os) or the
#           operator; for "money", [sign, digits]; for "text", its parts:
#           ["lit", text] and ["code", start, end] for each {…}
#   starts  how many characters are before the token
#   ends    the same for its end: the token is src[start + 1..end]
#   spaced  whether a space or the start of a line comes right before it

import "days"
import "languages"
import "letters"
import "../runtime/marks"
import "messages"
import "spelling"
import "../runtime/units"
import "unseen"

let BOM = 65279
let QUOTES = {"\"": "\"", "'": "'", "「": "」", "『": "』", "“": "”", "‘": "’"}
# What is around a name that would be read in another way without it.
let QUOTE = "`"
# The signs of money that stand before a number, by their first character: $5,
# R$ 5.
let MONEY = {
  "$": "$", "¥": "¥", "€": "€", "£": "£", "₩": "₩", "₹": "₹", R: "R$", U: "US$"
}
# The spaces that people put between such a sign and the number.
let GAPS = [" ", from_code_point(0xa0), from_code_point(0x202f), from_code_point(0x3000)]
# The signs that have a usual one: [the usual sign, how many characters].
let SIGNS = {
  "(": "(", ")": ")", "[": "[", "]": "]", "\{": "\{", "\}": "\}", ",": ",",
  ":": ":", ".": ".", "+": "+", "-": "-", "*": "*", "・": "*", "·": "*",
  "/": "/", "^": "^", "%": "%", "@": "@", "=": "=", "!": "!", "<": "<",
  ">": ">",
  "≠": "!=", "≤": "<=", "≦": "<=", "≥": ">=", "≧": ">=", "→": "->",
  "⇒": "=>", "〜": "..", "~": ".."
}
# The katakana of half the width (ﾃﾞｰﾀ), from ｦ on, as the usual ones.
let KANA = "ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン\u{3099}\u{309a}"
# Where a line ends for whoever sees it, in some texts that were copied.
let LINE_ENDS = [from_code_point(0x2028), from_code_point(0x2029)]
# Strokes that are longer than a minus, as word processors and some keyboards
# write them.
let STROKES = "‒–—―─━"

let PAIRS = {
  "..": "..", "+=": "+=", "->": "->", "-=": "-=", "**": "^", "*=": "*=",
  "/=": "/=", "==": "==", "=>": "=>", "!=": "!=", "<=": "<=", ">=": ">=",
  "&&": "&&", "||": "||"
}
let ESCAPES = {n: "\n", t: "\t", r: "\r", "0": from_code_point(0)}
let AS_THEY_ARE = "\\\"'\{\}」』”’"
let HEX = "0123456789abcdefABCDEF"
let DIGITS = {"16": HEX, "8": "01234567", "2": "01"}
let BASES = {x: "16", X: "16", o: "8", O: "8", b: "2", B: "2"}

fn new_tokens() {
  return {kinds: [], vals: [], starts: [], ends: [], spaced: [], between: []}
}

fn add(toks, kind, val, start, end, spaced) {
  push(toks.kinds, kind)
  push(toks.vals, val)
  push(toks.starts, start)
  push(toks.ends, end)
  push(toks.spaced, spaced)
}

# ------------------------------------------------------------- characters

# A sign the way people with other keyboards write it, as the usual one.
fn usual(c) {
  n = code_point(c)
  if n < 128 {
    return c
  }
  if n >= 65281 and n <= 65374 {
    return from_code_point(n - 65248)
  }
  if n >= 65382 and n <= 65439 {
    return KANA[n - 65381]
  }
  if n == 12288 or n == 160 {
    return " "
  }
  if n == 65509 {
    return "¥"
  }
  if n == 8722 or n == 8208 or n == 65123 {
    return "-"
  }
  if n == 215 {
    return "*"
  }
  if n == 247 {
    return "/"
  }
  if n == 12289 {
    return ","
  }
  return c
}

fn is_digit(c) {
  return c >= "0" and c <= "9" and c != ""
}

fn starts_name(c) {
  return c in "_°℃℉" or letters.is_letter(code_point(c))
}

fn is_in_name(c) {
  n = code_point(c)
  return c in "_°℃℉" or letters.is_letter(n) or letters.is_number(n) or letters.is_mark(n)
}

# ----------------------------------------------------------------- reading

# What the lexer knows as it reads src[start + 1..end]: `i` is how many
# characters are before the one it is at, and `start` where the token it is
# in starts.
fn reader(src, start, end, keywords) {
  return {
    src: src, i: start, end: end, keywords: keywords.words,
    toks: new_tokens(), open: [], spaced: true, start: start, mistake: nil
  }
}

# The character k places on, as it is written; "" after the end.
fn raw(lx, k) {
  if lx.i + k >= lx.end {
    return ""
  }
  return lx.src[lx.i + k + 1]
}

fn at(lx, k) {
  c = raw(lx, k)
  if c == "" {
    return c
  }
  return usual(c)
}

# The tokens of src[start + 1..end], up to the first mistake: {toks,
# mistake, start}. `mistake` is nil or {message, hint, start, end}, with
# `open` when the text ends in the middle of a string, and
# `start` is where the token that has it starts. Without a mistake the last
# token is "eof".
fn tokenize(src, start, end, keywords) {
  lx = reader(src, start, end, keywords)
  if raw(lx, 0) != "" and code_point(raw(lx, 0)) == BOM {
    lx.i += 1
  }
  while lx.i < end and lx.mistake == nil {
    token(lx, at(lx, 0))
  }
  if lx.mistake == nil {
    add(lx.toks, "eof", nil, end, end, true)
  }
  return {toks: lx.toks, mistake: lx.mistake, start: lx.start}
}

fn wrong(lx, start, end, message, hint = nil) {
  lx.mistake = {message: message, hint: hint, start: start, end: end}
}

# The token that starts at lx.start and ends before the next character.
fn put(lx, kind, val) {
  add(lx.toks, kind, val, lx.start, lx.i, lx.spaced)
  lx.spaced = false
}

fn token(lx, c) {
  start = lx.i
  lx.start = start
  money = money_at(lx, 0)
  if money != nil {
    amount(lx, money)
  } else if starts_name(c) {
    most = first_word(lx)
    if lx.mistake != nil {
      return nil
    }
    if most == nil {
      most = before_amount(lx)
    }
    word = word_at(lx, most)
    keyword = get(lx.keywords, word)
    if keyword == nil {
      put(lx, "name", word)
    } else {
      put(lx, "kw", keyword)
    }
  } else if c == "\n" or c == "。" or c in LINE_ENDS {
    lx.i += 1
    end_line(lx)
  } else if c == ";" {
    lx.i += 1
    put(lx, "nl", nil)
    lx.spaced = true
  } else if trim(c) == "" {
    lx.i += 1
    lx.spaced = true
  } else if c == "#" {
    while lx.i < lx.end and raw(lx, 0) != "\n" {
      lx.i += 1
    }
    look_for_unseen(lx, start, false)
  } else if c == "/" and at(lx, 1) == "/" {
    # Not a comment: 7 // 2 must not quietly become 7.
    wrong(lx, start, start + 2, messages.say("// is not used in Osumium"), messages.say(
      "comments start with #; for whole-number division write \{\}(a / b)",
      [languages.named("floor")]
    ))
  } else if is_digit(c) {
    if date_here(lx) {
      return nil
    }
    digits = number_at(lx)
    check_commas(lx, digits, false)
    if lx.mistake == nil {
      put(lx, "num", digits)
    }
  } else if has(QUOTES, c) {
    # The quote as it is written: ＂ is no quote that ends with ".
    parts = text_at(lx, raw(lx, 0))
    if lx.mistake == nil {
      look_for_unseen(lx, start, true)
    }
    if lx.mistake == nil {
      put(lx, "text", parts)
    }
  } else if c == QUOTE {
    quoted_name(lx)
  } else {
    sign(lx, c)
  }
}

# The sign of money k characters from here, or nil.
fn money_at(lx, k) {
  money = get(MONEY, at(lx, k))
  if money == nil or len(money) == 1 {
    return money
  }
  if all(2..len(money), n => at(lx, k + n - 1) == money[n]) {
    return money
  }
}

fn is_money(word) {
  return get(MONEY, word[1]) == word
}

# $5, or the sign alone. $ 5 is $5, but in 5 $ the sign belongs to the 5.
fn amount(lx, money) {
  lx.i += len(money)
  gap = 0
  if not after_amount(lx.toks) {
    while at(lx, gap) in GAPS {
      gap += 1
    }
  }
  if is_digit(at(lx, gap)) {
    lx.i += gap
    digits = number_at(lx)
    check_commas(lx, digits, true)
    if lx.mistake == nil {
      put(lx, "money", [money, digits])
    }
  } else {
    put(lx, "name", money)
  }
}

# Whether the last token is one that a sign for money may follow: 5 $, 5万 $,
# x -> $.
fn after_amount(toks) {
  if len(toks.kinds) == 0 {
    return false
  }
  return toks.kinds[-1] in ["num", "money", "name"] or toks.vals[-1] == "->"
}

# The end of a line ends a statement, but not inside ( ) and [ ], and not
# twice.
fn end_line(lx) {
  kinds = lx.toks.kinds
  inside = len(lx.open) > 0 and lx.open[-1] != "\{"
  if not inside and len(kinds) > 0 and kinds[-1] != "nl" {
    put(lx, "nl", nil)
  }
  lx.spaced = true
}

fn quoted_name(lx) {
  start = lx.i
  lx.i += 1
  name = word_at(lx, nil)
  if at(lx, 0) == QUOTE and name != "" and starts_name(name[1]) {
    lx.i += 1
    put(lx, "name", name)
  } else {
    wrong(lx, start, start + 1, messages.say("unexpected character '\{\}'", [QUOTE]),
      messages.say("\{\} is a name; texts are written in quotes: \{\}", ["`…`", "\"…\""]))
  }
}

# Whether the name that starts here is in backticks: it is never taken apart,
# nor read as natural wording.
fn is_quoted(src, start) {
  return start < len(src) and usual(src[start + 1]) == QUOTE
}

# 割合が0.5以上, 締切が2027-01-01より前: how long the word is that a number or a date
# follows without a space, when it has signs in it that no name has. nil when
# the whole word is one.
fn before_amount(lx) {
  k = 1
  while at(lx, k) != "" and is_in_name(at(lx, k)) {
    if is_digit(at(lx, k)) and at(lx, k - 1) in ["が", "は", "を", "に", "と"] {
      size = 1
      while is_digit(at(lx, k + size)) {
        size += 1
      }
      mark = at(lx, k + size)
      if is_digit(at(lx, k + size + 1)) and (mark in [".", ","] or
          size == 4 and mark in ["-", "年"]) {
        return k
      }
      k += size
    } else {
      k += 1
    }
  }
  return nil
}

# The word at this place, or its first `most` characters.
fn word_at(lx, most) {
  start = lx.i
  end = lx.end
  if most != nil {
    end = start + most
  }
  while lx.i < end and is_in_name(at(lx, 0)) {
    lx.i += 1
  }
  return name_at(lx.src, start, lx.i)
}

# The name at src[start + 1..end], the way it is known in the program: in
# letters of the usual width, each written as one character if there is one.
fn name_at(src, start, end) {
  name = src[start + 1..end]
  if is_usual(name) {
    return name
  }
  name = join(map(name, usual))
  if any(chars(name), c => marks.joins(code_point(c))) {
    return marks.joined(name)
  }
  return name
}

# Whether a name has only letters that most programs have.
fn is_usual(name) {
  for c in name {
    n = code_point(c)
    if n >= 768 and (n < 12353 or n > 40959 and n < 44032 or n > 55203) or n in [12441, 12442] {
      return false
    }
  }
  return true
}

# The place in the program after the first n letters of the name that stands at
# src[start + 1..end]. A letter can take more than one character there.
fn after_letters(src, start, end, name, n) {
  place = start + n
  if end - start != len(name) {
    while place < end and len(name_at(src, start, place + 1)) <= n {
      place += 1
    }
  }
  return place
}

# Where the name ends that starts after `start` characters.
fn end_of_name(src, start) {
  end = start
  while end < len(src) and is_in_name(usual(src[end + 1])) {
    end += 1
  }
  return end
}

# 1時間30分, 3万5000円: how long the first word is, after a number and when the
# amount goes on with another one. nil when the whole word is one.
fn first_word(lx) {
  toks = lx.toks
  if len(toks.kinds) == 0 or toks.kinds[-1] != "num" {
    return nil
  }
  text = ""
  k = 0
  c = at(lx, 0)
  while c != "" and (is_in_name(c) or
      c == "." and is_digit(at(lx, k - 1)) and is_digit(at(lx, k + 1))) {
    text += c
    k += 1
    c = at(lx, k)
  }
  if not any(chars(text), is_digit) {
    return nil
  }
  # 60以上80未満, 1から10まで: no number, but maybe a sentence.
  size = 1
  while not is_digit(text[size + 1]) {
    size += 1
  }
  if not is_digit(text[1]) and any(BETWEEN, word => ends_with(text[1..size], word)) {
    push(toks.between, [toks.starts[-1], lx.i + k])
    return size
  }
  # 17h45, but not 5h2 or 1h30m.
  timed = len(text) == 3 and is_time(text) and is_digit(text[3]) and units.is_ascii(text) and not lx.spaced
  parts = units.parts_of(text)
  if parts != nil and not timed {
    return len(parts[1][2])
  }
  found = units.no_amount(text)
  # After a space h2o is a word like any other, 時30分 is not.
  if timed or found != nil and not (lx.spaced and units.is_ascii(text)) {
    start = toks.starts[-1]
    written = lx.src[start + 1..lx.i + k]
    hint = messages.say("if it is text, put it in quotes: \{\}", ["\"" + written + "\""])
    meant = nil
    if not (found in ["", nil]) {
      meant = units.near(found, spelling.closest, spelling.distance)
    }
    if meant != nil {
      hint = messages.say("did you mean '\{\}'?", [meant])
    }
    message = messages.say("'\{\}' is not a number", [written])
    if is_time(text) {
      wrong_time(lx, start, lx.i + k, message)
    } else {
      wrong(lx, start, lx.i + k, message, hint)
    }
  }
  return nil
}

# Words between two numbers.
let BETWEEN = [
  "以上", "以上で", "以下", "未満", "から", "より", "と", "か", "は", "が", "を", "に", "で", "の", "へ", "まで",
  "ずつ"
]
let HOURS = ["時", "时", "點", "点", "시", "h", "H"]
let MINUTES = ["分", "분", "min", "mn", "m", ""]

# Whether this, after a number, makes a time of day of it: 17時45分, 17h45.
fn is_time(text) {
  if text == "" or not (text[1] in HOURS) {
    return false
  }
  n = 1
  while n < len(text) and is_digit(text[n + 1]) {
    n += 1
  }
  return n in [2, 3] and text[n + 1..len(text)] in MINUTES
}

# The mistake of a time of day that is not a text.
fn wrong_time(lx, start, end, message) {
  time = languages.named("time") + "(\"" + lx.src[start + 1..end] + "\")"
  wrong(lx, start, end, message, messages.say("write a time of day as \{\}", [time]))
  lx.mistake.fixes = [{start: start, end: end, text: time}]
}

# 1985/04/12 and 9:00: where the digits around a place begin and end, with the
# signs between them.
fn digits_around(src, start, signs) {
  end = start
  while start > 0 and (is_digit(src[start]) or
      src[start] in signs and start > 1 and is_digit(src[start - 1])) {
    start -= 1
  }
  while end < len(src) and (is_digit(src[end + 1]) or
      src[end + 1] in signs and end + 2 <= len(src) and is_digit(src[end + 2])) {
    end += 1
  }
  return [start, end]
}

# 1,000円 and 1,50 €: is that one number or two? Nobody can tell, so it is a
# mistake, and so is 1,000, for 000 is not a number. `first` are the digits
# before the commas, and `money` is whether a sign for money is before them.
fn check_commas(lx, first, money) {
  toks = lx.toks
  after_comma = not lx.spaced and len(toks.kinds) > 1 and toks.vals[-1] == "," and
    toks.kinds[-1] == "op" and not toks.spaced[-1] and toks.kinds[-2] == "num"
  if after_comma or not all(chars(first), is_digit) {
    return nil
  }
  groups = []
  k = 0
  while raw(lx, k) != "" and raw(lx, k) in ",，" and is_digit(at(lx, k + 1)) {
    push(groups, digits_at(lx, k + 1))
    k += 1 + len(groups[-1])
  }
  if len(groups) == 0 {
    return nil
  }
  if len(first) <= 3 and all(groups, g => len(g) == 3) {
    meant = first + join(groups)
    places = digits_at(lx, k + 1)
    if at(lx, k) == "." and places != "" {
      meant += "." + places
      k += 1 + len(places)
    }
  } else if len(groups) == 1 and at(lx, k) != "." {
    meant = first + "." + groups[1]
  } else {
    return nil
  }
  no_number = len(first) <= 3 and any(groups, g => len(g) > 1 and g[1] == "0")
  if money or no_number or unit_at(lx, k) {
    m = comma_mistake(meant)
    wrong(lx, lx.start, lx.i + k, m.message, m.hint)
  }
}

# What is wrong with a comma in a number that is `meant` to be this one.
fn comma_mistake(meant) {
  return {
    message: messages.say("a number has no comma in it"),
    hint: messages.say(
      "write \{\} for one number, or a space after the comma for two values", [meant]
    )
  }
}

fn digits_at(lx, k) {
  digits = ""
  while is_digit(at(lx, k)) {
    digits += at(lx, k)
    k += 1
  }
  return digits
}

# Whether a unit that Osumium knows comes k characters from here.
fn unit_at(lx, k) {
  while at(lx, k) == " " {
    k += 1
  }
  money = money_at(lx, k)
  if money != nil {
    return not is_digit(at(lx, k + len(money)))
  }
  word = ""
  while at(lx, k) != "" and is_in_name(at(lx, k)) and not is_digit(at(lx, k)) {
    word += at(lx, k)
    k += 1
  }
  return at(lx, k) == "%" or word != "" and not units.is_own(word)
}

# What was read since `start`, in the usual letters and digits.
fn usual_text(lx, start) {
  return join(map(chars(lx.src[start + 1..lx.i]), usual))
}

# Goes on while the characters are among those given.
fn skip(lx, among) {
  while lx.i < lx.end and at(lx, 0) in among {
    lx.i += 1
  }
}

# 2026-12-29 and 2026年12月29日. Tells whether one starts here: then it is a
# token, or a mistake when there is no such day.
fn date_here(lx) {
  after = get(days.MARKS, at(lx, 4))
  if after == nil or not all(1..3, k => is_digit(at(lx, k))) {
    return false
  }
  worded = after[2] != ""
  parts = [usual_from(lx, 0, 4)]
  k = 5
  for mark in after {
    while worded and at(lx, k) == " " {
      k += 1
    }
    size = 0
    while is_digit(at(lx, k + size)) {
      size += 1
    }
    if size == 0 or size > 2 or size == 1 and not worded {
      return false
    }
    push(parts, usual_from(lx, k, size))
    k += size
    if mark != "" {
      if at(lx, k) != mark {
        return false
      }
      k += 1
    }
  }
  start = lx.i
  lx.i += k
  numbers = map(parts, part => num(part))
  if days.is_day(numbers[1], numbers[2], numbers[3]) {
    put(lx, "date", days.written(numbers[1], numbers[2], numbers[3]))
    return true
  }
  hint = messages.say("to calculate, use spaces: \{\}", [join(parts, " - ")])
  if numbers[2] >= 1 and numbers[2] <= 12 and numbers[1] >= 1 {
    last = days.days_in(numbers[1], numbers[2])
    hint = messages.say("month \{1\} of \{0\} has \{2\} days", [numbers[1], numbers[2], last])
  }
  wrong(lx, start, lx.i, messages.say("there is no such day: \{\}", [lx.src[start + 1..lx.i]]), hint)
  return true
}

fn usual_from(lx, k, size) {
  return join(map(k..<k + size, i => at(lx, i)))
}

fn number_at(lx) {
  start = lx.i
  if at(lx, 0) == "0" and has(BASES, at(lx, 1)) {
    among = DIGITS[BASES[at(lx, 1)]]
    if at(lx, 2) != "" and at(lx, 2) in among {
      lx.i += 2
      skip(lx, among + "_")
      return usual_text(lx, start)
    }
  }
  skip(lx, "0123456789_")
  if at(lx, 0) == "." and is_digit(at(lx, 1)) {
    lx.i += 1
    skip(lx, "0123456789_")
  }
  whole = usual_text(lx, start)
  # 3時間05分 is fine.
  if len(whole) > 1 and whole[1] == "0" and is_digit(whole[2]) and
      (lx.spaced or len(lx.toks.kinds) == 0 or lx.toks.kinds[-1] != "name") {
    short = whole
    while len(short) > 1 and short[1] == "0" and is_digit(short[2]) {
      short = short[2..len(short)]
    }
    message = messages.say("a number does not start with 0: \{\}", [whole])
    around = digits_around(lx.src, start, [":"])
    if start > around[1] and lx.src[start] == ":" {
      wrong_time(lx, around[1], around[2], message)
      return whole
    }
    for between in ["/", "-"] {
      around = digits_around(lx.src, start, [between])
      found = days.as_calculation(lx.src[around[1] + 1..around[2]])
      if found != nil {
        wrong(lx, around[1], around[2], found.message, found.hint)
        if found.meant != nil {
          lx.mistake.fixes = [{start: around[1], end: around[2], text: found.meant}]
        }
        return whole
      }
    }
    # A phone number: 090-1234-5678
    end = lx.i
    while end + 2 <= len(lx.src) and lx.src[end + 1] == "-" and is_digit(lx.src[end + 2]) {
      end += 2
      while end < len(lx.src) and is_digit(lx.src[end + 1]) {
        end += 1
      }
    }
    code = "\"" + lx.src[start + 1..end] + "\""
    wrong(lx, start, lx.i, message,
      messages.say("write \{\} for the number, or \{\} for a code or a phone number", [short, code]))
    if end > lx.i and lx.mistake != nil {
      lx.mistake.fixes = [{start: start, end: end, text: code}]
    }
  }
  # 1.5e9: only when digits follow, so that 2e is 2 and a unit.
  if at(lx, 0) == "e" or at(lx, 0) == "E" {
    k = 1
    if at(lx, 1) == "+" or at(lx, 1) == "-" {
      k = 2
    }
    if is_digit(at(lx, k)) {
      lx.i += k
      skip(lx, "0123456789")
    }
  }
  return usual_text(lx, start)
}

fn sign(lx, c) {
  if unseen.is_hidden(code_point(raw(lx, 0))) {
    shown = unseen.visible(raw(lx, 0))
    wrong(lx, lx.i, lx.i + 1,
      messages.say("there is a character here that nobody can see: \{\}", [shown]),
      messages.say("delete it"))
    lx.mistake.fixes = [{start: lx.i, end: lx.i + 1, text: ""}]
    return nil
  }
  op = nil
  size = 1
  next = at(lx, 1)
  if c + next == ".." and at(lx, 2) == "<" {
    op = "..<"
    size = 3
  } else if next != "" and has(PAIRS, c + next) {
    op = PAIRS[c + next]
    size = 2
  } else if has(SIGNS, c) {
    op = SIGNS[c]
  } else {
    hint = nil
    if c == "&" or c == "|" {
      hint = messages.say(
        "for 'and' write \{\} or &&; for 'or' write \{\} or ||",
        [languages.spelled("and"), languages.spelled("or")]
      )
    }
    fixes = []
    if c in STROKES {
      meant = "-"
      if lx.i > 0 and is_katakana(lx.src[lx.i]) and is_katakana(next) {
        meant = "ー"
      }
      hint = messages.say("did you mean '\{\}'?", [meant])
      fixes = [{start: lx.i, end: lx.i + 1, text: meant}]
    }
    wrong(lx, lx.i, lx.i + 1, messages.say("unexpected character '\{\}'", [raw(lx, 0)]), hint)
    lx.mistake.fixes = fixes
    return nil
  }
  if op in ["(", "[", "\{"] {
    push(lx.open, op)
  } else if op in [")", "]", "\}"] and len(lx.open) > 0 {
    pop(lx.open)
  }
  lx.i += size
  put(lx, "op", op)
}

fn is_katakana(c) {
  return c >= "ァ" and c <= "ー"
}

# The word at src[start + 1..] with ー for each minus in it that was meant as one
# (デ－タ), and where it ends: {name, end}.
fn with_strokes(src, start) {
  end = end_of_name(src, start)
  name = name_at(src, start, end)
  while end < len(src) and is_katakana(src[end]) and usual(src[end + 1]) == "-" {
    from = end + 1
    end = end_of_name(src, from)
    name += "ー" + name_at(src, from, end)
  }
  return {name: name, end: end}
}

# Looks for characters in a comment or a text, src[start + 1..lx.i], that make
# the program look like another one: those that turn the direction of the
# letters, and in a comment those that seem to end the line.
fn look_for_unseen(lx, start, is_text) {
  written = lx.src[start + 1..lx.i]
  if is_ascii(written) {
    return nil
  }
  for i, c in chars(written) {
    if unseen.turns(code_point(c)) or not is_text and c in LINE_ENDS {
      shown = unseen.visible(c)
      hint = messages.say("delete it")
      instead = ""
      if is_text {
        hint = messages.say("in a text, write it as \{\}", [shown])
        instead = shown
      }
      place = start + i - 1
      wrong(lx, place, place + 1, messages.say(
        "\{\} is a character that nobody can see: it makes the program look different from what it does",
        [shown]), hint)
      lx.mistake.fixes = [{start: place, end: place + 1, text: instead}]
      return nil
    }
  }
}

fn is_ascii(text) {
  return all(chars(text), c => code_point(c) < 128)
}

# ------------------------------------------------------------------- texts

# A text from its opening quote to its closing one: its parts.
fn text_at(lx, open) {
  start = lx.i
  close = get(QUOTES, open, open)
  depth = 0
  parts = []
  said = []
  lx.i += 1
  while true {
    c = raw(lx, 0)
    if c == "" {
      wrong(lx, start, start + 1,
        messages.say("unterminated string (missing \{\})", [close]),
        messages.say("add \{\} at the end of the string", [close]))
      lx.mistake.open = true
      return nil
    }
    lx.i += 1
    if c == "\\" {
      push(said, escaped(lx, start))
      if lx.mistake != nil {
        return nil
      }
    } else if c == open and open != close {
      # 「「」」: they may be inside one another.
      depth += 1
      push(said, c)
    } else if c == close {
      if depth == 0 {
        break
      }
      depth -= 1
      push(said, c)
    } else if (c == "\{" or c == "\}") and raw(lx, 0) == c {
      push(said, c)
      lx.i += 1
    } else if c == "\{" {
      code = lx.i
      skip_code(lx)
      if lx.i >= lx.end {
        wrong(lx, code - 1, code,
          messages.say("a \{\{ inside a string is never closed with \}\}"),
          messages.say("to write a literal \{\{, use \\\{\{ or \{\{\{\{"))
        return nil
      }
      if len(said) > 0 {
        push(parts, ["lit", join(said)])
        said = []
      }
      push(parts, ["code", code, lx.i])
      lx.i += 1
    } else {
      push(said, c)
    }
  }
  if len(said) > 0 or len(parts) == 0 {
    push(parts, ["lit", join(said)])
  }
  return parts
}

# What \\n and the like stand for, after the \\.
fn escaped(lx, start) {
  c = raw(lx, 0)
  lx.i += 1
  if c == "" {
    return ""
  }
  if has(ESCAPES, c) {
    return ESCAPES[c]
  }
  if c in AS_THEY_ARE {
    return c
  }
  if c == "u" and raw(lx, 0) == "\{" {
    first = lx.i + 1
    while lx.i < lx.end and raw(lx, 0) != "\}" {
      lx.i += 1
    }
    digits = lx.src[first + 1..lx.i]
    lx.i += 1
    n = character(digits)
    if n == nil {
      wrong(lx, start, start + 1,
        messages.say("\\u\{\{\{\}\}\} is not a valid character code", [digits]))
      return ""
    }
    return from_code_point(n)
  }
  return "\\" + c
}

# The number of a character, from its digits in base 16; nil if there is no
# such character.
fn character(digits) {
  if digits == "" {
    return nil
  }
  n = 0
  for d in lower(digits) {
    k = index_of(HEX, d)
    if k == nil or n > 1114111 {
      return nil
    }
    n = n * 16 + k - 1
  }
  if n > 1114111 or (n >= 55296 and n <= 57343) {
    return nil
  }
  return n
}

# Goes to the } that ends the code in a text, or to the end.
fn skip_code(lx) {
  depth = 0
  while lx.i < lx.end {
    c = raw(lx, 0)
    if c == "\{" {
      depth += 1
    } else if c == "\}" {
      if depth == 0 {
        return nil
      }
      depth -= 1
    } else if c in "\"'「『" {
      # A } in a text there does not end it.
      lx.i += 1
      while lx.i < lx.end and raw(lx, 0) != QUOTES[c] {
        if raw(lx, 0) == "\\" {
          lx.i += 1
        }
        lx.i += 1
      }
    }
    lx.i += 1
  }
}
