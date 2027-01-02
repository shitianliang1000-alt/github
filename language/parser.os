# The parser: the tokens of a program as a tree, in any of its languages.
#
# Every node is a map with its kind in `k` and its place in `start` and
# `end`: how many characters are before it, and before what follows it.
#
# Statements: let fn return if while repeat for break continue test expect
#   needs try throw import class block assign expr
# Expressions: num text interp bool nil self name list map neg not and or bin
#   cmp range convert percent call index field method lambda named match
#
# Besides statements that start with their keyword (if cond { … }), those in
# the order of Japanese are read:
#
#   点数 >= 80 なら { … }              if
#   残り > 0 の間 { … }                while
#   3回 繰り返す { … }                 repeat
#   それぞれ 品 を 買い物 から { … }   for … in
#   合計 を 返す                       return
#
# and so are sentences, which name things first and say at the end what to do
# with them: 「こんにちは」を表示する. They can compare in words (点が60以上なら), do
# one thing after the other (数を並べ替えて表示する) and say how (多い順に, 費目ごとに);
# "./data" を 読む許可が必要 is a needs line.
#
# A call that is a statement can have a block after it: button("Add") \{ … },
# row \{ … }, 「追加」ボタン \{ … }. The block is its last argument in order, a
# lambda without parameters that has `block`; the call has `block` too.
#
# Only the first mistake counts. The parser notes it and goes to the end of
# the program, where everything stops by itself; what it was reading is then
# no tree to use.

import "days"
import "languages"
import "lexer"
import "messages"
import "names"
import "natural"
import "sentences"
import "../runtime/units"

# A larger power of a unit is a mistake.
let LARGEST_POWER = 2147483647
# A number has at most about this many digits.
let MOST_DIGITS = 20000
let ASSIGNS = ["=", "+=", "-=", "*=", "/="]
let COMPARES = ["==", "!=", "<", "<=", ">", ">="]
# $2.5 million: words after an amount of money.
let MONEY_WORDS = ["hundred", "thousand", "million", "billion", "trillion"]

# The tree of a program: {tree, mistake, info}, where `mistake` is nil or
# {message, hint, start, end}, and `info` notes how things were written (see
# new_info). `toks` are its tokens (see lexer.os), all of them. In the
# interactive mode the names in `known` have been defined before; `own` has
# them and those of this text.
fn parse(src, toks, keywords, known = {}) {
  found = parsed(src, toks, keywords, known, false)
  if found.mistake == nil {
    return found
  }
  # Perhaps a name in a sentence is not defined: then that is what is wrong.
  other = parsed(src, toks, keywords, known, true)
  if other.mistake == nil {
    return other
  }
  # 1から10, which no sentence has.
  for place in toks.between {
    if found.mistake.start >= place[1] and found.mistake.start <= place[2] {
      found.mistake = {
        message: messages.say("'\{\}' is not a number", [src[place[1] + 1..place[2]]]),
        hint: messages.say("if it is text, put it in quotes: \{\}", ["\"" + src[place[1] + 1..place[2]] + "\""]),
        start: place[1], end: place[2]
      }
      break
    }
  }
  return found
}

fn parsed(src, toks, keywords, known, guessing) {
  own = known + names.defined_in(toks)
  read = sentences.read(src, toks, own, keywords, guessing)
  own = read.own
  p = reader(src, split_words(src, read.toks, own + names.defined_in(read.toks), keywords), keywords, own)
  p.own = own + names.defined_in(read.toks)
  p.guessing = guessing
  if read.mistake != nil {
    p.mistake = read.mistake
    p.i = p.last
  }
  tree = program(p)
  return {tree: tree, mistake: p.mistake, info: p.info, own: own, sentences: read.places}
}

# What a translation needs besides the tree, by where things start:
#   postfix      {kw, at, remove}: a keyword that came last (点 >= 60 なら), to
#                be put at `at`, and the words to take out, [start, end]
#   overrides    a keyword that means another one here (繰り返す … の間)
#   bodies       where the { of an `if`, `while`, `repeat` or `for` is that
#                starts with its keyword
#   returns      where the value of a `return value` ends
#   units        the words that are read as units or number words
#   sentences    {start, end, verb, args}: a call written as a sentence
#   commands     [end of the name, start and end of the arguments] of a call
#                without parentheses
#   blocks       where the names of functions are that have only a block after
#                them: row \{ … }
#   possessives  {start, end, left, member}: 人の名前
#   phrases      {start, end, parts}: Japanese that says in words what other
#                languages write with signs and calls, and what to write for it.
#                The parts are texts, pieces of the program {start, end}, and
#                {fn}, {verb}, {kw} and {permission}, which have a name in each
#                language; {ja} is a text for Japanese only
#   commas       where a comma after なら is, [start, end]
fn new_info() {
  return {
    postfix: [], overrides: {}, bodies: {}, returns: {}, units: {},
    sentences: [], commands: [], blocks: {}, possessives: [], phrases: [], commas: []
  }
}

# What the parser knows as it reads. `i` is the token it is at; `own` has the
# names the program defines, as far as its words show, to take apart words
# written without spaces. `functions`, `methods`, `loops` and `blocks` count
# those it is inside. In the patterns of a match, x => starts a result, not a
# function, and a range may leave an end open: ..<15 °C.
fn reader(src, toks, keywords, own) {
  return {
    src: src, toks: toks, i: 1, last: len(toks.kinds), keywords: keywords,
    own: own, functions: 0, methods: 0, loops: 0, blocks: 0,
    patterns: false, mistake: nil, info: new_info()
  }
}

# The tokens with Japanese words taken apart that are written together.
fn split_words(src, toks, own, keywords) {
  if not ("ja" in keywords.languages) {
    return toks
  }
  return split_phrases(src, split_objects(src, toks, own, keywords), own, keywords)
}

# 点が60以上なら reads as 点 が 60 以上 なら, and 並べ替えて表示する as 並べ替えて 表示する
# (see natural.split_phrase).
fn split_phrases(src, toks, own, keywords) {
  out = lexer.new_tokens()
  for i, k in toks.kinds {
    v = toks.vals[i]
    start = toks.starts[i]
    pieces = nil
    if k == "name" and may_be_phrase(src, toks, i, own) {
      keyword = natural.joining(v)
      if keyword != nil {
        k = "kw"
        v = keyword
      } else {
        pieces = natural.split_phrase(v, own, before_word(out))
      }
    }
    if pieces == nil {
      lexer.add(out, k, v, start, toks.ends[i], toks.spaced[i])
    } else {
      last = toks.ends[i]
      for n, piece in pieces {
        lexer.add(out, piece.kind, piece.val, lexer.after_letters(src, start, last, v, piece.start),
          lexer.after_letters(src, start, last, v, piece.end), n == 1 and toks.spaced[i])
      }
    }
  }
  return out
}

# Whether a word can be one that natural.os takes apart: no name that means
# something already, and none that nothing has to define, such as the name of a
# part or of an argument.
fn may_be_phrase(src, toks, i, own) {
  word = toks.vals[i]
  if has(own, word) or not any(word, languages.has_kana) or lexer.is_quoted(src, toks.starts[i]) or
      languages.canonical(word) != nil or languages.is_constant(word) {
    return false
  }
  if names.sign_at(toks, i - 1) == "." or names.sign_at(toks, i + 1) in [":", "(", "=", "=>"] {
    return false
  }
  if i > 1 and toks.kinds[i - 1] == "num" and units.is_known(word) {
    return false
  }
  return natural.resolve(word, own) == nil or natural.joining(word) != nil
}

# What stands before the next word, for natural.split_phrase.
fn before_word(toks) {
  count = len(toks.kinds)
  if count == 0 {
    return "start"
  }
  k = toks.kinds[count]
  v = toks.vals[count]
  if k == "num" {
    return "number"
  }
  if k in ["money", "date", "text"] {
    return "value"
  }
  if k == "kw" {
    if v in ["true", "false", "nil", "self"] {
      return "value"
    }
    if v in ["を", "in"] {
      return "particle"
    }
    return "start"
  }
  if k == "op" {
    if v in [")", "]"] {
      return "value"
    }
    return "start"
  }
  if k != "name" {
    return "start"
  }
  if v in ["が", "は"] {
    return "topic"
  }
  if v == "より" {
    return "than"
  }
  if natural.is_particle(v) {
    return "particle"
  }
  if natural.goes_on(v) or natural.manner(v) != nil {
    return "going"
  }
  return "value"
}

# The particle を never belongs to a word that the program does not define:
# 合計を返す reads as 合計 を 返す.
fn split_objects(src, toks, own, keywords) {
  out = lexer.new_tokens()
  for i, k in toks.kinds {
    v = toks.vals[i]
    start = toks.starts[i]
    spaced = toks.spaced[i]
    if k != "name" or not contains(v, "を") or has(own, v) or lexer.is_quoted(src, start) {
      lexer.add(out, k, v, start, toks.ends[i], spaced)
    } else {
      rest = v
      for n, piece in split(v, "を") {
        if n > 1 {
          lexer.add(out, "kw", "を", start, start + 1, spaced)
          start += 1
          spaced = false
          rest = rest[2..len(rest)]
        }
        if piece != "" {
          end = lexer.after_letters(src, start, toks.ends[i], rest, len(piece))
          rest = rest[len(piece) + 1..len(rest)]
          keyword = get(keywords.words, piece)
          if keyword == nil {
            lexer.add(out, "name", piece, start, end, spaced)
          } else {
            lexer.add(out, "kw", keyword, start, end, spaced)
          }
          start = end
          spaced = false
        }
      }
    }
  }
  return out
}

# ---------------------------------------------------------------- the tokens

fn kind(p) {
  return p.toks.kinds[p.i]
}

fn val(p) {
  return p.toks.vals[p.i]
}

fn kind_at(p, k) {
  return p.toks.kinds[min(p.i + k, p.last)]
}

fn val_at(p, k) {
  return p.toks.vals[min(p.i + k, p.last)]
}

fn is_at(p, sign) {
  return kind(p) == "op" and val(p) == sign
}

fn sign_at(p, k, sign) {
  return kind_at(p, k) == "op" and val_at(p, k) == sign
}

fn is_kw(p, keyword) {
  return kind(p) == "kw" and val(p) == keyword
}

fn kw_at(p, k, keyword) {
  return kind_at(p, k) == "kw" and val_at(p, k) == keyword
}

fn advance(p) {
  if p.i < p.last {
    p.i += 1
  }
}

# Goes past a sign, or past a keyword, if it is there.
fn eat(p, sign) {
  if is_at(p, sign) {
    advance(p)
    return true
  }
  return false
}

fn eat_kw(p, keyword) {
  if is_kw(p, keyword) {
    advance(p)
    return true
  }
  return false
}

fn skip_lines(p) {
  while kind(p) == "nl" {
    advance(p)
  }
}

# Whether nothing more is in the statement.
fn is_end(k, v) {
  return k == "nl" or k == "eof" or (k == "op" and v == "\}")
}

fn at_end(p) {
  return is_end(kind(p), val(p))
}

fn start_here(p) {
  return p.toks.starts[p.i]
}

# The token before the one the parser is at.
fn before(p) {
  return max(p.i - 1, 1)
}

fn written(p, start, end) {
  return p.src[start + 1..end]
}

fn token_text(p, i) {
  return written(p, p.toks.starts[i], p.toks.ends[i])
}

fn node(k, start) {
  return {k: k, start: start, end: start}
}

# The node ends where the token before ends.
fn finish(p, e) {
  e.end = p.toks.ends[before(p)]
  return e
}

fn name_node(name, start, end) {
  return {k: "name", name: name, start: start, end: end}
}

# --------------------------------------------------------------- mistakes

fn wrong(p, start, end, message, hint = nil) {
  if p.mistake == nil {
    p.mistake = {message: message, hint: hint, start: start, end: end}
    p.i = p.last
  }
}

# The same at a token.
fn wrong_at(p, i, message, hint = nil) {
  wrong(p, p.toks.starts[i], p.toks.ends[i], message, hint)
}

fn unexpected(p, wanted, hint = nil) {
  # x = 1,500 and {x: 1,500}
  if refuse_comma(p, p.i) or refuse_comma(p, p.i - 1) {
    return nil
  }
  # 「)」を書いてください: a sign alone is hard to see between kana.
  if languages.NOW.reader == "ja" and wanted in ["(", ")", "[", "]", "\{", "}", ":", "=", "=>", ","] {
    wanted = "「" + wanted + "」"
  }
  if kind(p) == "eof" {
    message = messages.say("unexpected end of program (expected \{\})", [wanted])
  } else if kind(p) == "nl" {
    message = messages.say("unexpected end of line (expected \{\})", [wanted])
  } else {
    message = messages.say("unexpected '\{\}' (expected \{\})", [token_text(p, p.i), wanted])
    if hint == nil and is_at(p, ":") and p.i > 1 and p.toks.kinds[p.i - 1] == "num" and
        kind_at(p, 1) == "num" {
      start = p.toks.starts[p.i - 1]
      end = p.toks.ends[p.i + 1]
      time = languages.named("time") + "(\"" + written(p, start, end) + "\")"
      hint = messages.say("write a time of day as \{\}", [time])
      if p.mistake == nil {
        wrong_at(p, p.i, message, hint)
        p.mistake.fixes = [{start: start, end: end, text: time}]
        return nil
      }
    }
  }
  wrong_at(p, p.i, message, hint)
}

# 1,500: a comma at the token i, between two numbers without spaces, is a
# mistake here. Whether it is there.
fn refuse_comma(p, i) {
  toks = p.toks
  if i < 2 or i >= p.last or toks.kinds[i] != "op" or toks.vals[i] != "," or
      toks.kinds[i - 1] != "num" or toks.kinds[i + 1] != "num" or
      toks.spaced[i] or toks.spaced[i + 1] {
    return false
  }
  first = toks.vals[i - 1]
  second = toks.vals[i + 1]
  if not all(chars(first + second), c => c >= "0" and c <= "9") {
    return false
  }
  meant = first + "." + second
  if len(first) <= 3 and len(second) == 3 {
    meant = first + second
  }
  m = lexer.comma_mistake(meant)
  wrong(p, toks.starts[i - 1], toks.ends[i + 1], m.message, m.hint)
  return true
}

# [1,500, 2,300]: the spaces say that 1,500 is meant as one number. `commas`
# are the places of those between the values.
fn check_commas(p, commas) {
  toks = p.toks
  if not any(commas, i => toks.spaced[i + 1]) {
    return nil
  }
  for i in commas {
    if toks.kinds[i - 1] == "num" and len(toks.vals[i - 1]) <= 3 and
        toks.kinds[i + 1] == "num" and len(toks.vals[i + 1]) == 3 {
      refuse_comma(p, i)
    }
  }
}

fn never_closed(p, open) {
  wrong_at(p, open, messages.say("this \{\{ is never closed"),
    messages.say("add a \}\} to end the block"))
}

fn expect_sign(p, sign) {
  if not eat(p, sign) {
    unexpected(p, sign)
  }
}

# The name the parser is at. `wanted` says in English what it is for.
fn name_here(p, wanted) {
  if kind(p) == "name" {
    name = val(p)
    advance(p)
    return name
  }
  if kind(p) == "kw" {
    wrong_at(p, p.i,
      messages.say("'\{\}' is a keyword and cannot be used as a name", [token_text(p, p.i)]),
      messages.say("choose a different name, or write \{\}", ["`" + token_text(p, p.i) + "`"]))
  } else {
    unexpected(p, messages.say(wanted))
  }
  return ""
}

# The text the parser is at, without the code in it.
fn text_here(p, wanted) {
  if kind(p) != "text" {
    unexpected(p, messages.say(wanted))
    return ""
  }
  text = plain(val(p))
  advance(p)
  return text
}

fn plain(parts) {
  return join(map(filter(parts, part => part[1] == "lit"), part => part[2]))
}

# ------------------------------------------------------------- statements

fn program(p) {
  tree = []
  skip_lines(p)
  while kind(p) != "eof" {
    push(tree, statement(p))
    end_statement(p)
    skip_lines(p)
  }
  return tree
}

fn end_statement(p) {
  if kind(p) == "nl" {
    advance(p)
  } else if not at_end(p) {
    k = kind(p)
    last = p.toks.kinds[before(p)]
    if is_at(p, "%") {
      wrong_at(p, p.i, messages.say("% means percent here"), messages.say(
        "for the remainder of a division write 10 \{\} 3", [languages.spelled("mod")]
      ))
    } else if k == "name" and last == "num" and not p.toks.spaced[p.i] {
      start = p.toks.starts[before(p)]
      end = p.toks.ends[p.i]
      wrong(p, start, end,
        messages.say("'\{\}' cannot be a name", [written(p, start, end)]),
        messages.say("names cannot start with a digit (e.g. day1, first_day)"))
    } else if k in ["text", "num", "date", "name"] and last == "name" {
      unexpected(p, messages.say("end of line"), messages.say(
        "to call a function, use parentheses: \{\}(…)", [token_text(p, before(p))]
      ))
    } else {
      unexpected(p, messages.say("end of line"))
    }
  }
}

# { … }: a list of statements.
fn block(p) {
  open = p.i
  body = []
  if not eat(p, "\{") {
    unexpected(p, "\{")
    return body
  }
  p.blocks += 1
  skip_lines(p)
  while not is_at(p, "\}") {
    if kind(p) == "eof" {
      never_closed(p, open)
      return body
    }
    push(body, statement(p))
    end_statement(p)
    skip_lines(p)
  }
  advance(p)
  p.blocks -= 1
  return body
}

fn loop_block(p) {
  p.loops += 1
  body = block(p)
  p.loops -= 1
  return body
}

fn statement(p) {
  first = p.i
  s = nil
  if kind(p) == "kw" {
    # test = 3: a keyword where a name is meant
    if names.sign_at(p.toks, first + 1) in ASSIGNS and
        not (val(p) in ["true", "false", "nil", "self", "let", "var"]) {
      name_here(p, "a name")
    }
    s = keyword_statement(p, val(p))
  } else if is_at(p, "\{") and not map_ahead(p) {
    s = node("block", start_here(p))
    s.body = block(p)
  }
  if s == nil {
    s = expression_statement(p)
  }
  s.start = p.toks.starts[first]
  return finish(p, s)
}

# A statement that starts with its keyword; nil if this keyword starts none.
fn keyword_statement(p, keyword) {
  first = p.i
  if keyword == "fn" and kind_at(p, 1) != "name" {
    return nil
  }
  s = node(keyword, start_here(p))
  if keyword == "let" or keyword == "var" {
    advance(p)
    s.k = "let"
    s.constant = keyword == "let"
    s.name = name_here(p, "a name")
    if not eat(p, "=") {
      unexpected(p, "=", messages.say("for example: \{\} = 10", [s.name]))
    }
    skip_lines(p)
    s.value = sentence_or(p, value(p))
  } else if keyword == "fn" {
    advance(p)
    s.name = name_here(p, "a function name")
    parameters(p, s)
    s.body = function_body(p)
  } else if keyword == "return" {
    advance(p)
    check_in_function(p, first)
    s.value = nil
    if not at_end(p) {
      s.value = value(p)
      p.info.returns[p.toks.starts[first]] = p.toks.ends[before(p)]
    }
  } else if keyword == "if" {
    advance(p)
    if_rest(p, s)
  } else if keyword == "while" {
    advance(p)
    s.cond = expression(p)
    eat_kw(p, "の間")
    p.info.bodies[p.toks.starts[first]] = start_here(p)
    s.body = loop_block(p)
  } else if keyword == "repeat" {
    advance(p)
    s.count = nil
    if not is_at(p, "\{") {
      s.count = expression(p)
      if eat_kw(p, "の間") {
        s.k = "while"
        s.cond = s.count
        p.info.overrides[p.toks.starts[first]] = "while"
      } else {
        p.info.bodies[p.toks.starts[first]] = start_here(p)
      }
    }
    s.body = loop_block(p)
  } else if keyword == "for" {
    advance(p)
    for_rest(p, s)
  } else if keyword == "break" or keyword == "continue" {
    advance(p)
    if p.loops == 0 {
      wrong_at(p, first, messages.say("\{\} / \{\} can only be used inside a loop",
        [languages.spelled("break"), languages.spelled("continue")]))
    }
  } else if keyword == "test" {
    advance(p)
    check_at_top(p, first, "\{\} blocks must be at the top level")
    s.name = text_here(p, "a test name (string)")
    s.body = block(p)
  } else if keyword == "expect" or keyword == "throw" {
    advance(p)
    s.e = expression(p)
  } else if keyword == "needs" {
    advance(p)
    check_at_top(p, first, "\{\} must be written at the top level of the file")
    s.permission = name_here(p, "a permission (e.g. files.read)")
    while eat(p, ".") {
      s.permission = s.permission + "." + name_here(p, "a permission name")
    }
    s.folder = nil
    if kind(p) == "text" {
      s.folder = text_here(p, "")
    }
  } else if keyword == "try" {
    advance(p)
    try_rest(p, s)
  } else if keyword == "import" {
    advance(p)
    s.path = text_here(p, "a file name (string)")
    s.alias = nil
    if eat_kw(p, "as") {
      s.alias = name_here(p, "a name")
    }
  } else if keyword == "class" {
    advance(p)
    check_at_top(p, first, "\{\} definitions must be at the top level")
    class_rest(p, s)
  } else {
    return nil
  }
  return s
}

fn check_in_function(p, first) {
  if p.functions == 0 {
    wrong_at(p, first, messages.say("\{\} can only be used inside a function",
      [languages.spelled("return")]))
  }
}

fn check_at_top(p, first, message) {
  if p.functions > 0 or p.blocks > 0 {
    wrong_at(p, first, messages.say(message, [languages.spelled(p.toks.vals[first])]))
  }
}

# After if: the condition, what to do then, and what follows.
fn if_rest(p, s) {
  keyword = p.toks.starts[before(p)]
  s.cond = expression(p)
  if eat_kw(p, "then") {
    s.then = then_part(p)
  } else {
    p.info.bodies[keyword] = start_here(p)
    s.then = block(p)
  }
  s.els = else_part(p)
}

# 点 >= 60 なら …: the same, where the condition e came first.
fn then_rest(p, e) {
  s = node("if", e.start)
  s.cond = e
  if sign_at(p, 1, "\{") {
    note_postfix(p, "if", e, 1)
  } else {
    # Without a block, the word after the condition stays.
    note_postfix(p, "if", e, 0)
  }
  advance(p)
  s.then = then_part(p)
  s.els = else_part(p)
  return finish(p, s)
}

# What follows then and else: { … }, or one thing to do. A value there is the
# value of the whole.
fn way(p) {
  if at_end(p) {
    unexpected(p, "\{")
    return []
  }
  if is_at(p, "\{") and not starts_map(p) {
    return block(p)
  }
  p.blocks += 1
  s = statement(p)
  p.blocks -= 1
  return [s]
}

# At { after then or else: whether it starts a map with something in it.
fn starts_map(p) {
  return key_at(p, past_lines(p))
}

# The statements after else, which may start the next line; nil without it.
# What comes after `then`. Another if needs a block (or parentheses) there:
# nobody can see whose else it is in `if a then if b then x else y`.
fn then_part(p) {
  skip_comma(p)
  start = p.i
  made = way(p)
  if len(made) == 1 and made[1].k == "if" and not get(made[1], "gives", false) and
      not (p.toks.kinds[start] == "op" and p.toks.vals[start] == "\{") and p.mistake == nil {
    wrong_at(p, start, messages.say("unexpected '\{\}' (expected \{\})", [token_text(p, start), "\{"]), nil)
  }
  return made
}

fn else_part(p) {
  back = p.i
  skip_lines(p)
  if not eat_kw(p, "else") {
    p.i = back
    return nil
  }
  skip_comma(p)
  return way(p)
}

# 点が60以上なら、「合格」を表示する: Japanese has a comma there.
fn skip_comma(p) {
  if is_at(p, ",") {
    push(p.info.commas, [start_here(p), p.toks.ends[p.i]])
    advance(p)
  }
}

# Where an if stands for a value, there has to be one in any case.
fn check_else(p, e) {
  if e.els == nil {
    # 点 >= 60 なら 「合格」 has no もし.
    keyword = "then"
    if p.toks.vals[index_of(p.toks.starts, e.start)] == "if" {
      keyword = "if"
    }
    wrong(p, e.start, e.end,
      messages.say("this \{\} gives a value, so it needs an \{\} too",
        [languages.spelled(keyword), languages.spelled("else")]),
      messages.say("for example: \{\}", [languages.choice_for_example()]))
  } else if len(e.els) == 1 and e.els[1].k == "if" {
    check_else(p, e.els[1])
  }
}

fn for_rest(p, s) {
  keyword = p.toks.starts[before(p)]
  s.a = name_here(p, "a loop variable")
  s.b = nil
  if eat(p, ",") {
    s.b = name_here(p, "a second loop variable")
  }
  remove = []
  if is_kw(p, "を") {
    push(remove, [start_here(p), p.toks.ends[p.i]])
    advance(p)
  }
  if eat_kw(p, "in") {
    s.iter = expression(p)
    p.info.bodies[keyword] = start_here(p)
  } else {
    # それぞれ x を リスト から { … }
    iter_start = start_here(p)
    s.iter = expression(p)
    in_span = [start_here(p), p.toks.ends[p.i]]
    push(remove, in_span)
    push(p.info.postfix, {kw: "in", at: iter_start, remove: remove})
    if not eat_kw(p, "in") {
      unexpected(p, languages.spelled("in"), messages.say("for example: \{\}",
        [languages.for_example(messages.say("items"))]))
    }
  }
  s.body = loop_block(p)
}

fn try_rest(p, s) {
  s.body = block(p)
  s.name = nil
  s.handler = nil
  s.finally = nil
  skip_lines(p)
  if eat_kw(p, "catch") {
    if kind(p) == "name" {
      s.name = name_here(p, "")
    }
    s.handler = block(p)
    # `finally` may be on the next line.
    back = p.i
    skip_lines(p)
    if not is_kw(p, "finally") {
      p.i = back
      return nil
    }
  } else if not is_kw(p, "finally") {
    unexpected(p, languages.spelled("catch") + " / " + languages.spelled("finally"))
  }
  eat_kw(p, "finally")
  s.finally = block(p)
}

# class Name(Parent) { fields and methods }
fn class_rest(p, s) {
  s.name = name_here(p, "a class name")
  s.parent = nil
  s.fields = []
  s.methods = []
  if eat(p, "(") {
    skip_lines(p)
    s.parent = expression(p)
    skip_lines(p)
    if not eat(p, ")") {
      unexpected(p, ")", messages.say("the parent class goes in ( ) and the fields inside " +
        "\{\{ \}\}: \{\} \{\} \{\{ x, y \}\}", [languages.spelled("class"), s.name]))
    }
  }
  open = p.i
  if not eat(p, "\{") {
    unexpected(p, "\{")
  }
  taken = {}
  skip_lines(p)
  while not is_at(p, "\}") {
    if kind(p) == "eof" {
      never_closed(p, open)
      return nil
    }
    if is_kw(p, "fn") {
      push(s.methods, class_method(p, taken))
    } else {
      push(s.fields, class_field(p, taken))
      while eat(p, ",") {
        skip_lines(p)
        push(s.fields, class_field(p, taken))
      }
    }
    if kind(p) == "nl" {
      skip_lines(p)
    } else if not is_at(p, "\}") {
      unexpected(p, messages.say("end of line"),
        messages.say("put each field and method on its own line"))
    }
  }
  advance(p)
}

fn class_method(p, taken) {
  m = node("fn", start_here(p))
  advance(p)
  m.name = member_name(p, taken, "a method name")
  parameters(p, m)
  p.methods += 1
  m.body = function_body(p)
  p.methods -= 1
  return finish(p, m)
}

fn class_field(p, taken) {
  f = node("let", start_here(p))
  f.constant = eat_kw(p, "let")
  if not f.constant {
    eat_kw(p, "var")
  }
  f.name = member_name(p, taken, "a field name, or a method")
  f.value = nil
  if eat(p, "=") {
    skip_lines(p)
    f.value = expression(p)
  }
  return finish(p, f)
}

fn member_name(p, taken, wanted) {
  at = p.i
  name = name_here(p, wanted)
  if has(taken, name) {
    wrong_at(p, at, messages.say("'\{\}' is already defined in this class", [name]))
  }
  taken[name] = true
  return name
}

# (a, b, c = 1): the parameters of the function f. `defaults` has nil for
# those that must be given.
fn parameters(p, f) {
  f.params = []
  f.defaults = []
  expect_sign(p, "(")
  skip_lines(p)
  while not is_at(p, ")") {
    at = p.i
    name = name_here(p, "a parameter name")
    if name in f.params {
      wrong_at(p, at, messages.say("duplicate parameter \{\}", [name]))
    }
    default = nil
    if eat(p, "=") {
      default = expression(p)
    } else if any(f.defaults, d => d != nil) {
      wrong_at(p, at,
        messages.say("parameters with a default value must come after the others"))
    }
    push(f.params, name)
    push(f.defaults, default)
    skip_lines(p)
    if not eat(p, ",") {
      break
    }
    skip_lines(p)
  }
  expect_sign(p, ")")
}

# After the parameters: { … }, or => and one value. The loops around it are
# not those of its break and continue.
fn function_body(p) {
  loops = p.loops
  blocks = p.blocks
  p.functions += 1
  p.loops = 0
  if eat(p, "=>") {
    skip_lines(p)
    if is_at(p, "\{") and not map_ahead(p) {
      body = block(p)
    } else {
      e = value(p)
      body = [{k: "expr", e: e, start: e.start, end: e.end}]
    }
  } else {
    body = block(p)
  }
  p.functions -= 1
  p.loops = loops
  p.blocks = blocks
  return body
}

# At {: whether it starts a map ({ or { and key:), not a block.
fn map_ahead(p) {
  k = past_lines(p)
  return sign_at(p, k, "\}") or key_at(p, k)
}

# At \{: how far it is to what comes first after it.
fn past_lines(p) {
  k = 1
  while kind_at(p, k) == "nl" {
    k += 1
  }
  return k
}

# Whether the key of a map is k tokens on.
fn key_at(p, k) {
  return kind_at(p, k) in ["name", "text", "num", "kw"] and sign_at(p, k + 1, ":")
}

# A statement that starts with a value: an assignment, a call, or one in the
# order of Japanese. Its caller gives it its place.
fn expression_statement(p) {
  first = p.i
  e = expression(p)
  if kind(p) == "op" and val(p) in ASSIGNS {
    if not (e.k in ["name", "index", "field"]) {
      wrong(p, e.start, e.end, messages.say("cannot assign to this"), messages.say(
        "the left side must be a name, an element (xs[1]) or a field (person.name); " +
        "to compare use =="
      ))
    }
    s = node("assign", e.start)
    s.target = e
    s.op = nil
    if not is_at(p, "=") and kind(p) == "op" {
      s.op = val(p)[1]
    }
    advance(p)
    skip_lines(p)
    s.value = sentence_or(p, value(p))
    return s
  }
  if is_kw(p, "then") {
    return then_rest(p, e)
  }
  permission = permission_said(p, e)
  if permission != nil {
    return needs_said(p, e, permission)
  }
  if is_kw(p, "の間") {
    words = 1
    if kw_at(p, 1, "repeat") {
      words = 2
    }
    note_postfix(p, "while", e, words)
    repeat words {
      advance(p)
    }
    s = node("while", e.start)
    s.cond = e
    s.body = loop_block(p)
    return s
  }
  if is_kw(p, "repeat") {
    note_postfix(p, "repeat", e, 1)
    advance(p)
    s = node("repeat", e.start)
    s.count = e
    s.body = loop_block(p)
    return s
  }
  if is_kw(p, "を") and kw_at(p, 1, "throw") {
    # 「エラー」を 投げる
    note_postfix(p, "throw", e, 2)
    advance(p)
    advance(p)
    s = node("throw", e.start)
    s.e = e
    return s
  }
  s = node("expr", e.start)
  s.e = e
  if is_kw(p, "を") and not kw_at(p, 1, "return") {
    s.e = sentence(p, e, false)
  } else if function_follows(p, e) {
    s.e = text_first(p, e)
  } else if sentence_follows(p, e) {
    s.e = sentence(p, e, false)
  } else if e.k == "name" and value_follows(p) {
    s.e = command(p, e)
  } else if is_kw(p, "を") or is_kw(p, "return") {
    # 合計 を 返す
    words = 1
    if is_kw(p, "を") and kw_at(p, 1, "return") {
      words = 2
    }
    note_postfix(p, "return", e, words)
    eat_kw(p, "を")
    if not eat_kw(p, "return") {
      unexpected(p, languages.spelled("return"))
    }
    check_in_function(p, first)
    s.k = "return"
    s.value = e
    return s
  }
  if s.e.k in ["assign", "block", "import"] {
    # 数 を 多い順に 並べる: the sentence is a statement of another kind.
    return s.e
  }
  if is_kw(p, "return") and p.mistake == nil {
    # 数を並べ替えて返す
    note_postfix(p, "return", e, 1)
    advance(p)
    check_in_function(p, first)
    s.k = "return"
    s.value = s.e
    return s
  }
  if is_at(p, "\{") and takes_block(p, s.e) {
    s.e = with_block(p, s.e)
  }
  return s
}

# --------------------------------------------- blocks after calls

# Whether the \{ at the parser starts a block for the call before it, or for
# the function: row \{ … }. In f \{a: 1} it is a map, which has to be in
# parentheses.
fn takes_block(p, e) {
  return e.k in ["call", "method", "name", "field"] and not key_at(p, past_lines(p))
}

fn with_block(p, e) {
  b = node("lambda", start_here(p))
  b.params = []
  b.defaults = []
  b.block = true
  if e.k == "name" or e.k == "field" {
    p.info.blocks[p.toks.starts[before(p)]] = true
  }
  b.body = function_body(p)
  finish(p, b)
  if e.k == "name" {
    e = {k: "call", f: e, args: [], start: e.start, end: 0}
  } else if e.k == "field" {
    e = {k: "method", a: e.a, name: e.name, args: [], start: e.start, end: 0}
  }
  insert(e.args, len(filter(e.args, a => a.k != "named")) + 1, b)
  e.block = true
  return finish(p, e)
}

# Whether a text has the function after it that the block then is for:
# 「追加」ボタン \{ … }, 「割り勘」の画面 \{ … }.
fn function_follows(p, e) {
  if not (e.k in ["text", "interp"]) or kind(p) != "name" {
    return false
  }
  if val(p) == "の" {
    return kind_at(p, 1) == "name" and sign_at(p, 2, "\{")
  }
  return sign_at(p, 1, "\{") and is_callable(p, without_no(p, val(p)))
}

# の画面 → 画面
fn without_no(p, word) {
  if starts_with(word, "の") and len(word) > 1 and not is_name(p, word) {
    return word[2..len(word)]
  }
  return word
}

fn text_first(p, e) {
  if val(p) == "の" {
    advance(p)
  }
  end = p.toks.ends[p.i]
  word = without_no(p, val(p))
  advance(p)
  return call_of(p, e, [{value: e}, {role: "object"}], name_node(word, end - len(word), end))
}

# The next `count` tokens end a statement that `keyword` should start.
fn note_postfix(p, keyword, e, count) {
  remove = []
  for k in 0..<count {
    i = min(p.i + k, p.last)
    push(remove, [p.toks.starts[i], p.toks.ends[i]])
  }
  push(p.info.postfix, {kw: keyword, at: e.start, remove: remove})
}

# --------------------------------------------- natural wording (natural.os)

# Whether a word is a name already: the program's, that of a function or a
# constant.
fn is_name(p, word) {
  return has(p.own, word) or languages.canonical(word) != nil or languages.is_constant(word)
}

# Whether a word could name a function: a name, or another word or a form of
# a verb for one (見せる, 表示する).
fn is_callable(p, word) {
  return is_name(p, word) or natural.resolve(word, p.own) != nil
}

# Whether the statement ends k tokens on, but for words that only make it
# polite.
fn ends_after(p, k) {
  while kind_at(p, k) == "name" and natural.is_helper(val_at(p, k)) {
    k += 1
  }
  # 点が60以上なら「合格」を表示する でなければ …
  return is_end(kind_at(p, k), val_at(p, k)) or kw_at(p, k, "else")
}

# The particle at the parser: nil, or {role, verb}, where `verb` is the one
# written right after it (と表示する is と and 表示する), or nil.
fn particle_here(p) {
  if kind(p) == "kw" {
    word = val(p)
    if word == "in" {
      # から, 에서
      word = token_text(p, p.i)
    }
    if natural.is_particle(word) {
      return {role: natural.PARTICLES[word], verb: nil}
    }
  } else if kind(p) == "name" and not lexer.is_quoted(p.src, p.toks.starts[p.i]) {
    word = val(p)
    if natural.is_particle(word) {
      return {role: natural.PARTICLES[word], verb: nil}
    }
    if is_name(p, word) or units.is_known(word) {
      return nil
    }
    particle = natural.leading_particle(word)
    if particle != nil {
      rest = word[len(particle) + 1..len(word)]
      if is_callable(p, rest) and ends_after(p, 1) {
        return {role: natural.PARTICLES[particle], verb: rest}
      }
    }
  }
  return nil
}

# Takes apart a word that is no name but runs names, numbers and particles
# together (リストに5, 변수를). The parts go to `items`, as {value} and
# {role}; anything else goes there whole.
fn take_apart(p, e, items) {
  if e.k == "name" and not is_name(p, e.name) and not units.is_known(e.name) and
      not lexer.is_quoted(p.src, e.start) {
    pieces = natural.split_glued(e.name, p.own)
    if pieces != nil {
      for piece in pieces {
        text = e.name[piece.start + 1..piece.end]
        start = lexer.after_letters(p.src, e.start, e.end, e.name, piece.start)
        end = lexer.after_letters(p.src, e.start, e.end, e.name, piece.end)
        if piece.kind == "particle" {
          push(items, {role: natural.PARTICLES[text]})
        } else if piece.kind == "number" {
          push(items, {value: number_node(text, start, end)})
        } else {
          push(items, {value: name_node(text, start, end)})
        }
      }
      return nil
    }
  }
  push(items, {value: e})
}

# Whether e starts a sentence: a particle is next (x を …), or it is a word
# that ends with one (リストに).
fn sentence_follows(p, e) {
  # x を 返す and 「エラー」を 投げる are no calls.
  if is_kw(p, "を") and (kw_at(p, 1, "return") or kw_at(p, 1, "throw")) {
    return false
  }
  if particle_here(p) != nil {
    return true
  }
  if at_end(p) {
    return false
  }
  if manner_of(p, e) != nil {
    # 費目ごとに 明細の金額 を 合計する
    return true
  }
  items = []
  take_apart(p, e, items)
  return len(items) > 1 and has(items[-1], "role")
}

fn sentence_or(p, e) {
  if sentence_follows(p, e) {
    return sentence(p, e, true)
  }
  return e
}

# A call written as a sentence, whose first thing is `first`: リスト に 5 を
# 追加する, "안녕"을 출력하세요. Japanese can do more with what comes out: 数を
# 多い順に並べて表示する. `gives` is whether its value is needed. A sentence that is
# a statement can also be an assignment or a block of several calls.
fn sentence(p, first, gives) {
  items = []
  take_item(p, first, items)
  # What comes before the last call because it gives nothing: 果物に「みかん」を
  # 追加して 表示する.
  done = []
  e = nil
  parts = nil
  single = true
  while true {
    verb = verb_here(p, first, items)
    if verb == nil {
      return first
    }
    if not verb.more {
      while kind(p) == "name" and natural.is_helper(val(p)) {
        advance(p)
      }
    }
    if single and not verb.more and is_plain_call(p, items, verb, gives) {
      return call_of(p, first, items, verb)
    }
    single = false
    made = said(p, first, items, verb, gives or verb.more)
    if made == nil or p.mistake != nil {
      return first
    }
    e = made.e
    parts = made.parts
    if not verb.more {
      break
    }
    eat(p, ",")
    if is_kw(p, "return") {
      break
    }
    if made.changes == nil {
      items = [{value: e, parts: parts}, {role: "object"}]
    } else if gives or not (made.changes.k in ["name", "text", "num"]) {
      wrong(p, verb.start, verb.end,
        messages.say("'\{\}' gives no value, so nothing can be calculated with it", [verb.name]))
      return first
    } else {
      push(done, {e: e, parts: parts})
      items = [{value: made.changes}, {role: "object"}]
    }
  }
  if len(done) > 0 {
    all = map(done, part => statement_of(part.e)) + [statement_of(e)]
    e = {k: "block", body: all, start: first.start, end: e.end}
    parts = ["\{ "] + join_parts(map(done, part => part.parts) + [parts], "; ") + [" \}"]
  }
  finish(p, e)
  if is_kw(p, "return") {
    parts = parts + [{ja: " を"}]
  }
  push(p.info.phrases, {start: first.start, end: e.end, parts: parts})
  return e
}

fn statement_of(e) {
  if e.k in ["assign", "block", "import"] {
    return e
  }
  return {k: "expr", e: e, start: e.start, end: e.end}
}

# Reads up to the next verb, which is a node with its name and `more`: whether
# something else follows it (並べて 表示する). What comes before it goes to
# `items`. nil after a mistake.
fn verb_here(p, first, items) {
  while true {
    if not has(items[-1], "role") and not has(items[-1], "manner") {
      particle = particle_here(p)
      if particle == nil {
        unexpected(p,
          messages.say("a particle (を, に, と, 을/를 …) or the end of the line"))
        return nil
      }
      push(items, {role: particle.role})
      if particle.verb != nil {
        end = p.toks.ends[p.i]
        verb = name_node(particle.verb, end - len(particle.verb), end)
        verb.more = false
        advance(p)
        return verb
      }
      advance(p)
    }
    verb = name_node(token_text(p, p.i), start_here(p), p.toks.ends[p.i])
    if kind(p) == "name" {
      verb.name = val(p)
    }
    verb.more = false
    if kind(p) == "name" and not natural.is_particle(val(p)) and
        (ends_after(p, 1) or sign_at(p, 1, "\{")) {
      advance(p)
      return verb
    }
    if is_kw(p, "import") and ends_after(p, 1) {
      # 読み込む
      advance(p)
      return verb
    }
    if kind(p) == "name" and natural.goes_on(val(p)) and natural.is_verb(val(p), p.own) and
        not (has(p.own, val(p)) and natural.is_particle(str(val_at(p, 1)))) {
      verb.more = true
      advance(p)
      return verb
    }
    if at_end(p) {
      wrong_at(p, before(p), messages.say("the function to call is missing at the end"),
        messages.say("for example: \{\}", [sentence_example()]))
      return nil
    }
    take_item(p, expression(p), items)
    if p.mistake != nil {
      return nil
    }
  }
}

# A thing of a sentence, or how it is done: 多い順に, 費目ごとに.
fn take_item(p, e, items) {
  found = manner_of(p, e)
  if found == nil and e.k == "name" and kind(p) == "name" and
      val(p) in natural.EACH + natural.IN_ORDER {
    # 費目 ごとに
    found = natural.manner(e.name + val(p))
    advance(p)
  }
  if found != nil {
    push(items, {manner: found, start: e.start, end: p.toks.ends[before(p)]})
  } else {
    take_apart(p, e, items)
  }
}

# What natural.manner says about 多い順に, and also about 金額 の 多い順に.
fn manner_of(p, e) {
  if e.k == "name" {
    if has(p.own, e.name) or lexer.is_quoted(p.src, e.start) {
      return nil
    }
    return natural.manner(e.name)
  }
  if e.k == "field" and e.a.k == "name" {
    found = natural.manner(e.name)
    if found == nil or found.k == "reverse" {
      return nil
    }
    column = split(e.a.name, "の")
    if found.by != nil {
      column = column + found.by
    }
    return found + {by: column}
  }
  return nil
}

# The built-in function that a word stands for, by its English name; nil when
# it is one of the program's or none.
fn built_in(p, word) {
  if has(p.own, word) {
    return nil
  }
  known = languages.canonical(word)
  if known == nil {
    reading = natural.resolve(word, p.own)
    if reading != nil and not reading.own {
      known = reading.name
    }
  }
  return known
}

# Whether a sentence is a call of the function at its end, with the things in
# it as its arguments.
fn is_plain_call(p, items, verb, gives) {
  if any(items, item => has(item, "manner")) {
    return false
  }
  if has(p.own, verb.name) {
    return true
  }
  known = built_in(p, verb.name)
  return not (known == nil and natural.is_form_of(verb.name, natural.LOADING)) and
    not (known == "sort" and gives)
}

# ------------------------------------- what is done, one thing after another

# The parameters of the functions that a phrase stands for: 行 => 行.費目.
let ROW = "行"
let PART = "仲間"
let ITEM = "並べる値"
# Functions that make one value of many.
let REDUCING = ["sum", "avg", "median", "min", "max", "count", "len", "any", "all", "first", "last"]
# Those that give nothing, with the argument that the next verb is about: after
# 果物 に 「みかん」 を 追加して it is 果物.
let CHANGING = {
  push: 1, insert: 1, remove: 1, shuffle: 1, print: 1, show_big: 1, table: 1, write_text: 2,
  append_text: 2, write_bytes: 2, write_csv: 2
}

fn span_of(node) {
  return {start: node.start, end: node.end}
}

fn join_parts(lists, between) {
  out = []
  for i, parts in lists {
    if i > 1 {
      push(out, between)
    }
    out = out + parts
  }
  return out
}

# A call that a phrase stands for. Its name is one that means the built-in
# function in this program.
fn call_made(p, english, args, place) {
  name = english
  for language in ["ja"] + languages.words.LANGUAGES {
    if not has(p.own, languages.name_in(english, language)) {
      name = languages.name_in(english, language)
      break
    }
  }
  return {
    k: "call", f: name_node(name, place.start, place.end), args: args, start: place.start,
    end: place.end
  }
}

# x => x.a.b, and what it is written like.
fn function_made(name, make, place) {
  e = make(name_node(name, place.start, place.end))
  return {
    k: "lambda", params: [name], defaults: [nil],
    body: [{k: "expr", e: e, start: place.start, end: place.end}], start: place.start,
    end: place.end
  }
}

fn column_of(e, column) {
  for name in column {
    e = {k: "field", a: e, name: name, start: e.start, end: e.end}
  }
  return e
}

fn column_function(name, column, place) {
  return {
    e: function_made(name, x => column_of(x, column), place),
    parts: [name + " => " + join([name] + column, ".")]
  }
}

# What a verb with its things does: {e, parts, changes}, where `changes` is
# what the next verb is about when this one gives nothing. nil after a mistake.
fn said(p, first, items, verb, gives) {
  ways = filter(items, item => has(item, "manner"))
  things = filter(items, item => not has(item, "manner"))
  if len(ways) > 1 {
    m = ways[2]
    wrong(p, m.start, m.end,
      messages.say("'\{\}' needs a verb of its own", [written(p, m.start, m.end)]),
      messages.say("for example: \{\}", ["費目ごとに 合計して 多い順に 並べる"]))
    return nil
  }
  args = ordered_args(p, first, things, verb)
  if args == nil {
    return nil
  }
  place = span_of(verb)
  known = built_in(p, verb.name)
  if known == nil and not has(p.own, verb.name) and natural.is_form_of(verb.name, natural.LOADING) {
    return loaded(p, args, verb, gives)
  }
  if len(ways) == 0 {
    if known == "sort" and gives {
      return sorted_call(p, args[1], nil, place)
    }
    return named_call(p, args, verb, known)
  }
  manner = ways[1].manner
  if len(args) == 0 {
    wrong(p, first.start, first.end, messages.say("what to '\{\}' is missing", [verb.name]))
    return nil
  }
  # What is put in order is what stands with を.
  at = index_of(map(args, arg => arg.role), "object")
  if at == nil {
    at = 1
  }
  if manner.k == "each" {
    made = each_part(p, args[at], manner.by, verb, known)
    if made == nil or made.whole {
      return made
    }
  } else if manner.k == "reverse" {
    made = {
      e: call_made(p, "reverse", [args[at].value], place),
      parts: [{fn: "reverse"}, "("] + args[at].parts + [")"], changes: nil
    }
  } else {
    made = sorted_call(p, args[at], manner, place)
  }
  if manner.k != "each" and known in ["sort", "sorted", "reverse"] {
    target = args[at].value
    if not gives and target.k in ["name", "field", "index"] and not has(args[at], "made") {
      # 数 を 多い順に 並べる
      made.e = {
        k: "assign", target: target, op: nil, value: made.e, start: target.start, end: verb.end
      }
      made.parts = args[at].parts + [" = "] + made.parts
    }
    return made
  }
  args[at] = args[at] + {value: made.e, parts: made.parts}
  return named_call(p, args, verb, known)
}

fn named_call(p, args, verb, known) {
  e = {k: "call", f: verb, args: map(args, arg => arg.value), start: verb.start, end: verb.end}
  parts = [{verb: verb.name}, "("] + join_parts(map(args, arg => arg.parts), ", ") + [")"]
  changes = nil
  if known != nil and has(CHANGING, known) and len(args) >= CHANGING[known] {
    changes = args[CHANGING[known]].value
  }
  return {e: e, parts: parts, changes: changes}
}

# A sorted copy: 並べ替えた(支出, 並べる値 => 並べる値, "降順"). The function makes
# a map come in the order of its values, not of its keys.
fn sorted_call(p, arg, way, place) {
  given = [arg.value]
  parts = [{fn: "sorted"}, "("] + arg.parts
  if way != nil {
    if way.by == nil {
      by = {e: function_made(ITEM, x => x, place), parts: [ITEM + " => " + ITEM]}
    } else {
      by = column_function(ROW, way.by, place)
    }
    push(given, by.e)
    parts = parts + [", "] + by.parts
    if way.down {
      push(given, {k: "text", v: "降順", start: place.start, end: place.end})
      push(parts, ", \"降順\"")
    }
  }
  return {e: call_made(p, "sorted", given, place), parts: parts + [")"], changes: nil}
}

# 明細の金額 を 費目ごとに 合計する: グループ分け(明細, 行 => 行.費目, 仲間 =>
# 合計(仲間.金額)). `whole` is whether that is all the verb does.
fn each_part(p, arg, column, verb, known) {
  place = span_of(verb)
  rows = arg.value
  row_parts = arg.parts
  amount = []
  while rows.k == "field" and not has(arg, "made") {
    # 明細の金額: the rows are 明細.
    amount = [rows.name] + amount
    rows = rows.a
    row_parts = [span_of(rows)]
  }
  key = column_function(ROW, column, place)
  given = [rows, key.e]
  parts = [{fn: "group"}, "("] + row_parts + [", "] + key.parts
  dividing = known == nil and natural.is_form_of(verb.name, natural.DIVIDING) or known == "group"
  if known == nil and not has(p.own, verb.name) and natural.is_form_of(verb.name, natural.ADDING_UP) {
    known = "sum"
  }
  reducing = known in REDUCING or known == nil and not dividing
  if reducing {
    if known == "count" {
      known = "len"
    }
    if known != "len" and len(amount) == 0 and known != nil {
      wrong(p, rows.start, verb.end, messages.say("what to '\{\}' is missing", [verb.name]),
        messages.say("for example: \{\}", [written(p, rows.start, rows.end) + "の金額 を " +
          join(column, "の") + "ごとに " + verb.name]))
      return nil
    }
    if known == "len" {
      amount = []
    }
    inside = x => {
      if known == nil {
        f = verb
      } else {
        f = call_made(p, known, [], place).f
      }
      return {
        k: "call", f: f, args: [column_of(x, amount)], start: place.start, end: place.end
      }
    }
    push(given, function_made(PART, inside, place))
    name = {verb: verb.name}
    if known != nil {
      name = {fn: known}
    }
    parts = parts + [", " + PART + " => ", name, "(" + join([PART] + amount, ".") + ")"]
  } else if len(amount) > 0 {
    by = column_function(PART, amount, place)
    push(given, by.e)
    parts = parts + [", "] + by.parts
  }
  return {
    e: call_made(p, "group", given, place), parts: parts + [")"], changes: nil,
    whole: reducing or dividing
  }
}

# "./data/家計簿.csv" を 読み込む: the name of the file says how. A program is
# imported.
fn loaded(p, args, verb, gives) {
  place = span_of(verb)
  file = args[1].value
  name = nil
  if file.k == "text" {
    name = file.v
  } else if file.k == "interp" and has(file.parts[-1], "lit") {
    name = file.parts[-1].lit
  }
  if name == nil or not contains(name, ".") or len(args) > 1 {
    wrong(p, verb.start, verb.end,
      messages.say("the name of the file does not show how to read it"),
      messages.say("write \{\} or \{\}",
        [languages.named("read_csv") + "(…)", languages.named("read_text") + "(…)"]))
    return nil
  }
  ending = lower(split(name, ".")[-1])
  if ending == "os" and file.k == "text" and not gives {
    e = {k: "import", path: name, alias: nil, start: file.start, end: verb.end}
    return {e: e, parts: [{kw: "import"}, " "] + args[1].parts, changes: nil}
  }
  english = "read_text"
  if ending in ["csv", "tsv"] {
    english = "read_csv"
  }
  e = call_made(p, english, [file], place)
  parts = [{fn: english}, "("] + args[1].parts + [")"]
  if ending == "json" {
    e = call_made(p, "json_parse", [e], place)
    parts = [{fn: "json_parse"}, "("] + parts + [")"]
  }
  return {e: e, parts: parts, changes: nil}
}

# ------------------------------------------- comparing in words

# Whether the parser is at this word, and the program has no such name.
fn at_word(p, word) {
  return kind(p) == "name" and val(p) == word and not has(p.own, word) and
    not lexer.is_quoted(p.src, start_here(p))
}

# 点 が 60 以上, 点 が 60 より 大きい, 天気 が 「雨」: what is compared is `first`,
# and the parser is at が.
fn compared(p, first) {
  advance(p)
  other = conversion(p)
  sign = compared_by(p)
  tail = []
  if sign == nil {
    if is_kw(p, "else") {
      # 天気が「雨」でなければ is not the else of anything.
      p.toks.vals[p.i] = "then"
      sign = "!="
      tail = [{ja: " " + languages.spelled_in("then", "ja")}]
    } else if kind(p) == "kw" and val(p) in ["then", "の間", "and", "or"] or is_at(p, ")") {
      sign = "=="
    } else {
      unexpected(p, messages.say("a word that compares (以上, 未満, より大きい …)"),
        messages.say("for example: \{\}", ["点が60以上なら \{ … \}"]))
      return first
    }
  }
  e = {k: "cmp", items: [first, other], ops: [sign], start: first.start, end: 0}
  parts = [span_of(first), " " + sign + " ", span_of(other)]
  if sign in [">=", ">", "<=", "<"] and (at_word(p, "で") or kind(p) == "num") {
    # 80以上90未満, 80以上で90未満
    if at_word(p, "で") {
      advance(p)
    }
    last = conversion(p)
    second = compared_by(p)
    if second == nil {
      unexpected(p, messages.say("a word that compares (以上, 未満, より大きい …)"))
      return first
    }
    turned = {">=": "<=", ">": "<", "<=": ">=", "<": ">"}[sign]
    e = {k: "cmp", items: [other, first, last], ops: [turned, second], start: first.start, end: 0}
    parts = [
      span_of(other), " " + turned + " ", span_of(first), " " + second + " ", span_of(last)
    ]
  }
  finish(p, e)
  end = e.end
  if len(tail) > 0 {
    end = p.toks.ends[p.i]
  }
  push(p.info.phrases, {start: e.start, end: end, parts: parts + tail})
  return e
}

# The words after what something is compared with, as the sign they stand for;
# nil when there are none.
fn compared_by(p) {
  if is_kw(p, "を") and kind_at(p, 1) == "name" and has(natural.PASSES, val_at(p, 1)) {
    advance(p)
    sign = natural.PASSES[val(p)]
    advance(p)
    return sign
  }
  if kind(p) != "name" {
    return nil
  }
  word = val(p)
  if word == "より大きい" {
    # 60超
    advance(p)
    return ">"
  }
  if has(natural.COMPARES, word) {
    advance(p)
    return natural.COMPARES[word]
  }
  if word == "より" and kind_at(p, 1) == "name" and natural.size_word(val_at(p, 1)) != nil {
    advance(p)
    sign = natural.size_word(val(p))
    advance(p)
    return sign
  }
  if word in ["と", "に"] and kind_at(p, 1) == "name" and has(natural.SAME, val_at(p, 1)) {
    advance(p)
    sign = natural.SAME[val(p)]
    advance(p)
    return sign
  }
  return nil
}

# ------------------------------------------- permissions and moments in words

# "./data" を 読む許可が必要: the permission that the rest of the statement asks
# for, or nil.
fn permission_said(p, e) {
  if not (e.k == "text" or e.k == "name" and e.name in ["ファイル", "環境変数"]) or at_end(p) {
    return nil
  }
  told = ""
  k = 0
  while not is_end(kind_at(p, k), val_at(p, k)) {
    if not (kind_at(p, k) in ["name", "kw"]) {
      return nil
    }
    told += token_text(p, min(p.i + k, p.last))
    k += 1
  }
  permission = natural.permission_asked(told)
  if permission != nil and e.k == "name" and e.name == "環境変数" {
    return "env"
  }
  return permission
}

fn needs_said(p, e, permission) {
  s = node("needs", e.start)
  if p.functions > 0 or p.blocks > 0 {
    wrong(p, e.start, e.end, messages.say("\{\} must be written at the top level of the file",
      [languages.spelled("needs")]))
  }
  while not at_end(p) {
    advance(p)
  }
  s.permission = permission
  s.folder = nil
  parts = [{kw: "needs"}, " ", {permission: permission}]
  if e.k == "text" {
    s.folder = e.v
    parts = parts + [" ", span_of(e)]
  }
  finish(p, s)
  push(p.info.phrases, {start: s.start, end: s.end, parts: parts})
  return s
}

# 今の時刻, 今日の日付: what they are is `which` (see natural.MOMENTS).
fn moment(p, which, start, end) {
  place = {start: start, end: end}
  if which == "today" {
    e = call_made(p, "today", [], place)
    parts = [{fn: "today"}, "()"]
  } else {
    part = "文字列"
    if which == "weekday" {
      part = "曜日"
    }
    e = {k: "field", a: call_made(p, "now", [], place), name: part, start: start, end: end}
    parts = [{fn: "now"}, "()." + part]
    if which == "clock" {
      # The time in 2026-12-31 09:30:00
      e = {
        k: "index", a: e,
        b: joined("range", "..", number_node("12", start, end), number_node("16", start, end)),
        start: start, end: end
      }
      push(parts, "[12..16]")
    }
  }
  push(p.info.phrases, {start: start, end: end, parts: parts})
  return e
}

fn sentence_example() {
  if languages.NOW.writer == "ko" {
    return "x 를 " + languages.name_in("print", "ko")
  }
  return "「こんにちは」と表示する"
}

# The things of a sentence in the order in which the function at its end takes
# them, each with its `role` and `parts`: things and particles take turns in
# `items`. nil after a mistake.
fn ordered_args(p, first, items, verb) {
  args = []
  want_value = true
  shows = built_in(p, verb.name) in natural.SHOWING
  for item in items {
    if has(item, "role") == want_value {
      if want_value {
        wrong(p, first.start, first.end, messages.say("two particles in a row"))
      } else {
        wrong(p, item.value.start, item.value.end,
          messages.say("a particle (を, に, と, 을/를 …) is missing before this"))
      }
      return nil
    }
    if want_value {
      e = item.value
      if shows and e.k == "name" and not lexer.is_quoted(p.src, e.start) {
        # 時刻を表示する shows the time, not the function.
        which = get(natural.SHOWN_MOMENTS, str(built_in(p, e.name)))
        if which != nil {
          e = moment(p, which, e.start, e.end)
        }
      }
      arg = {value: e, parts: [span_of(e)], role: ""}
      if has(item, "parts") {
        arg.parts = item.parts
        arg.made = true
      }
      push(args, arg)
    } else {
      args[-1].role = item.role
    }
    want_value = not want_value
  }
  # Some functions have an order of their own for the things their particles
  # mark: 5 を リスト に 追加する is push(リスト, 5).
  known = built_in(p, verb.name)
  if known != nil {
    order = natural.arrange(known, map(args, arg => arg.role))
    if order != nil {
      return map(order, i => args[i])
    }
  }
  return args
}

# The call that a sentence stands for.
fn call_of(p, first, items, verb) {
  given = ordered_args(p, first, items, verb)
  if given == nil {
    return first
  }
  args = map(given, arg => arg.value)
  e = {k: "call", f: verb, args: args, start: first.start, end: 0}
  finish(p, e)
  push(p.info.sentences, {
    start: e.start, end: e.end, verb: {start: verb.start, end: verb.end},
    args: map(args, a => {start: a.start, end: a.end})
  })
  return e
}

# Whether the next token can start the argument of a call that is written
# without parentheses: print "hi", 表示 x.
fn value_follows(p) {
  k = kind(p)
  if k in ["text", "num", "date", "money"] {
    return true
  }
  if k == "kw" {
    return val(p) in ["true", "false", "nil", "self", "not"]
  }
  if k == "name" {
    return not natural.is_helper(val(p)) and particle_here(p) == nil
  }
  return is_at(p, "[")
}

fn command(p, f) {
  e = {k: "call", f: f, args: [], start: f.start, end: f.end}
  first = start_here(p)
  while true {
    if kind(p) == "name" and sign_at(p, 1, ":") {
      push(e.args, named_value(p, false))
    } else {
      push(e.args, value(p))
    }
    if not eat(p, ",") {
      finish(p, e)
      push(p.info.commands, [f.end, first, e.end])
      return e
    }
    skip_lines(p)
  }
}

# name: value, among the arguments of a call. Inside parentheses the value
# may be on the next line.
fn named_value(p, inside) {
  e = node("named", start_here(p))
  e.name = name_here(p, "a name")
  advance(p)
  if inside {
    skip_lines(p)
  }
  e.a = value(p)
  return finish(p, e)
}

# 人の名前, リストの長さ: one of the program's names and a field or a function
# of it, joined with の. They read as 人.名前 and リスト.長さ. nil when the word
# is not one.
fn possessive(p, word, start) {
  cuts = natural.split_no(word, p.own)
  if cuts == nil {
    cuts = natural.split_no(word, p.own, true)
  }
  if cuts == nil {
    return nil
  }
  last = lexer.end_of_name(p.src, start)
  place = n => lexer.after_letters(p.src, start, last, word, n)
  e = name_node(word[1..cuts[1]], start, place(cuts[1]))
  for i, cut in cuts {
    end = len(word)
    if i < len(cuts) {
      end = cuts[i + 1]
    }
    push(p.info.possessives, {
      start: start, end: place(end), left: {start: e.start, end: e.end},
      member: {start: place(cut + 1), end: place(end)}
    })
    e = {k: "field", a: e, name: word[cut + 2..end], start: start, end: place(end)}
  }
  return e
}

# ------------------------------------------------------------ expressions

# An expression, or in Japanese a choice between two: 点 >= 60 なら 「合格」
# でなければ 「不合格」.
fn value(p) {
  e = expression(p)
  if not is_kw(p, "then") {
    return e
  }
  e = then_rest(p, e)
  e.gives = true
  check_else(p, e)
  return e
}

# a, with the operator op and b after it.
fn joined(k, op, a, b) {
  return {k: k, op: op, a: a, b: b, start: a.start, end: b.end}
}

fn expression(p) {
  left = and_expression(p)
  while is_kw(p, "or") or is_at(p, "||") {
    advance(p)
    skip_lines(p)
    left = joined("or", nil, left, and_expression(p))
  }
  return left
}

fn and_expression(p) {
  left = not_expression(p)
  while is_kw(p, "and") or is_at(p, "&&") {
    advance(p)
    skip_lines(p)
    left = joined("and", nil, left, not_expression(p))
  }
  return left
}

fn not_expression(p) {
  if is_kw(p, "not") or is_at(p, "!") {
    e = node("not", start_here(p))
    advance(p)
    e.a = not_expression(p)
    e.end = e.a.end
    return e
  }
  return comparison(p)
}

fn compares(p) {
  if kind(p) == "op" {
    return val(p) in COMPARES
  }
  # から only ends the head of a loop: それぞれ x を xs から { … }
  return is_kw(p, "in") and languages.keyword_in(token_text(p, p.i), "ja") != "in"
}

# a < b, and a < b < c.
fn comparison(p) {
  first = conversion(p)
  if at_word(p, "が") or at_word(p, "は") {
    return compared(p, first)
  }
  if is_kw(p, "not") and kw_at(p, 1, "in") {
    # x not in xs
    advance(p)
    advance(p)
    skip_lines(p)
    inside = {k: "cmp", items: [first, conversion(p)], ops: ["in"], start: first.start}
    finish(p, inside)
    return {k: "not", a: inside, start: first.start, end: inside.end}
  }
  if not compares(p) {
    return first
  }
  e = {k: "cmp", items: [first], ops: [], start: first.start, end: first.end}
  while compares(p) {
    push(e.ops, val(p))
    advance(p)
    skip_lines(p)
    push(e.items, conversion(p))
  }
  e.end = e.items[-1].end
  return e
}

fn conversion(p) {
  e = range_expression(p)
  while is_at(p, "->") or is_kw(p, "to") {
    advance(p)
    e = {k: "convert", a: e, unit: unit_target(p), start: e.start, end: 0}
    finish(p, e)
  }
  return e
}

fn range_expression(p) {
  left = addition(p)
  if not (is_at(p, "..") or is_at(p, "..<")) {
    return left
  }
  return range_from(p, left)
}

# After the first end of a range, or without it: ..<15 °C.
fn range_from(p, left) {
  op = val(p)
  open = {k: "nil", start: start_here(p), end: p.toks.ends[p.i]}
  advance(p)
  if left == nil {
    return joined("range", op, open, addition(p))
  }
  if p.patterns and (is_at(p, "=>") or is_at(p, ",")) {
    # 25 °C.. =>
    return joined("range", op, left, open)
  }
  return joined("range", op, left, addition(p))
}

fn addition(p) {
  left = multiplication(p)
  while is_at(p, "+") or is_at(p, "-") {
    op = val(p)
    advance(p)
    skip_lines(p)
    left = joined("bin", op, left, multiplication(p))
  }
  return left
}

fn multiplication(p) {
  left = signed(p)
  while is_at(p, "*") or is_at(p, "/") or is_at(p, "@") or is_kw(p, "mod") {
    op = val(p)
    i = p.i
    fraction = op == "/" and i > 1 and p.toks.kinds[i - 1] == "num" and kind_at(p, 1) == "num" and
      not p.toks.spaced[i] and not p.toks.spaced[i + 1]
    advance(p)
    skip_lines(p)
    right = signed(p)
    if fraction {
      no_unit_after(p, i, right)
    }
    left = joined("bin", op, left, right)
  }
  return left
}

# 1/2 h is half an hour to most people, and 1 / (2 h) by the rules of
# calculation, so it has to be written in another way. `i` is the place of
# the / and `e` what comes after it.
fn no_unit_after(p, i, e) {
  if p.mistake != nil or not (e.k == "percent" or e.k == "num" and (
      e.unit != nil or number_of(e.text) * e.number != number_of(p.toks.vals[i + 1]))) {
    return nil
  }
  above = token_text(p, i - 1)
  below = token_text(p, i + 1)
  unit = written(p, p.toks.ends[i + 1], e.end)
  start = p.toks.starts[i - 1]
  wrong(p, start, e.end,
    messages.say("'\{\}' can be read in two ways", [written(p, start, e.end)]),
    messages.say("write \{\} or \{\}",
      [above + unit + " / " + below, above + " / (" + below + unit + ")"]))
}

fn signed(p) {
  if is_at(p, "-") {
    e = node("neg", start_here(p))
    advance(p)
    e.a = signed(p)
    e.end = e.a.end
    return e
  }
  if eat(p, "+") {
    return signed(p)
  }
  base = with_parts(p)
  if not is_at(p, "^") {
    return base
  }
  last = before(p)
  # 3 m ^ x and 3 m² ^ 2: after a unit ^ belongs to the unit (see unit_here).
  after_unit = base.k == "num" and base.unit != nil and p.toks.kinds[last] != "money" and
    p.toks.vals[last] != ")"
  advance(p)
  power = signed(p)
  if after_unit {
    meant = "(" + written(p, base.start, base.end) + ") ^ " + written(p, power.start, power.end)
    wrong(p, base.start, power.end,
      messages.say("'\{\}' can be read in two ways", [written(p, base.start, power.end)]),
      messages.say("did you mean '\{\}'?", [meant]))
  }
  return joined("bin", "^", base, power)
}

# A value and what is taken of it: f(x), xs[1], a.b, 人 の 名前, 10%.
fn with_parts(p) {
  e = value_here(p)
  while true {
    c = {k: "", start: e.start, end: 0}
    if eat(p, "(") {
      c.k = "call"
      c.f = e
      c.args = values_until(p, ")")
    } else if eat(p, "[") {
      c.k = "index"
      c.a = e
      c.b = expression(p)
      expect_sign(p, "]")
    } else if eat(p, ".") {
      c.k = "field"
      c.a = e
      c.name = field_name(p)
      if eat(p, "(") {
        c.k = "method"
        c.args = values_until(p, ")")
      }
    } else if kind(p) == "name" and val(p) == "の" and kind_at(p, 1) == "name" and
        not sign_at(p, 2, "(") {
      # 人 の 名前, リスト の 長さ: the same as 人.名前, リスト.長さ
      advance(p)
      c.k = "field"
      c.a = e
      member = {start: start_here(p), end: p.toks.ends[p.i]}
      c.name = name_here(p, "a name")
      push(p.info.possessives, {
        start: e.start, end: member.end, left: {start: e.start, end: e.end},
        member: member
      })
    } else if eat(p, "%") {
      # In other languages 7 % 3 is a remainder: it must not become 7%.
      if p.toks.spaced[p.i] and (kind(p) == "num" or kind(p) == "name" or is_at(p, "(")) {
        hint = messages.say(
          "for the remainder of a division write 7 \{\} 3 (which is 1)",
          [languages.spelled("mod")]
        )
        if kind(p) == "name" and val(p) in ["of", "de", "do", "da", "du"] {
          # 5% of 200
          hint = messages.say("for a part of something write \{\}", ["200 * 5%"])
        }
        wrong_at(p, before(p), messages.say("% means percent here"), hint)
      }
      c.k = "percent"
      c.a = e
    } else {
      # A chain of calls may go on on the next line: xs\n  .map(f)
      k = 0
      while kind_at(p, k) == "nl" {
        k += 1
      }
      if k == 0 or not sign_at(p, k, ".") {
        return e
      }
      skip_lines(p)
      c = nil
    }
    if c != nil {
      e = finish(p, c)
    }
  }
}

fn field_name(p) {
  if kind(p) == "kw" {
    name = token_text(p, p.i)
    advance(p)
    return name
  }
  if kind(p) == "name" {
    return name_here(p, "a name")
  }
  unexpected(p, messages.say("a name"))
  return ""
}

# The values up to a closing sign. Those of a call may have names: f(1, b: 2).
fn values_until(p, close) {
  values = []
  taken = []
  commas = []
  skip_lines(p)
  while not is_at(p, close) {
    if close == ")" and kind(p) == "name" and sign_at(p, 1, ":") {
      at = p.i
      e = named_value(p, true)
      if e.name in taken {
        wrong_at(p, at, messages.say("'\{\}' is given twice", [e.name]))
      }
      push(taken, e.name)
    } else {
      e = value(p)
      if len(taken) > 0 {
        wrong(p, e.start, e.end,
          messages.say("arguments given by name (name: value) must come last"))
      }
    }
    push(values, e)
    skip_lines(p)
    if not eat(p, ",") {
      break
    }
    push(commas, p.i - 1)
    skip_lines(p)
  }
  skip_lines(p)
  expect_sign(p, close)
  check_commas(p, commas)
  return values
}

# At (: whether => follows the ) that closes it.
fn lambda_ahead(p) {
  depth = 0
  k = 0
  while kind_at(p, k) != "eof" {
    if kind_at(p, k) == "op" {
      if val_at(p, k) == "(" {
        depth += 1
      } else if val_at(p, k) == ")" {
        depth -= 1
        if depth == 0 {
          return sign_at(p, k + 1, "=>")
        }
      }
    }
    k += 1
  }
  return false
}

# $-5 and $x: a sign for money stands before the digits of a number.
fn no_number_after(p, sign) {
  hint = nil
  if is_at(p, "-") and kind_at(p, 1) == "num" {
    hint = messages.say("did you mean '\{\}'?", ["-" + sign + val_at(p, 1)])
  } else if kind(p) == "name" {
    hint = messages.say("did you mean '\{\}'?", [val(p) + " * " + sign + "1"])
  }
  unexpected(p, messages.say("a number"), hint)
}

fn value_here(p) {
  k = kind(p)
  v = val(p)
  start = start_here(p)
  end = p.toks.ends[p.i]
  if k == "num" {
    advance(p)
    return number_here(p, v, nil, start, end)
  }
  if k == "date" {
    advance(p)
    return {k: k, v: days.number_of(v), text: v, start: start, end: end}
  }
  if k == "money" {
    advance(p)
    return number_here(p, v[2], v[1], start, end)
  }
  if k == "text" {
    advance(p)
    return text_node(p, v, start, end)
  }
  if k == "name" {
    advance(p)
    if lexer.is_money(v) {
      no_number_after(p, v)
      return name_node(v, start, end)
    }
    if is_at(p, "=>") and not p.patterns {
      e = node("lambda", start)
      e.params = [v]
      e.defaults = [nil]
      e.body = function_body(p)
      return finish(p, e)
    }
    if is_name(p, v) or not any(v, languages.has_kana) or lexer.is_quoted(p.src, start) or
        natural.manner(v) != nil {
      return name_node(v, start, end)
    }
    if has(natural.MOMENTS, v) and not is_at(p, "(") {
      return moment(p, natural.MOMENTS[v], start, end)
    }
    if contains(v, "の") {
      e = possessive(p, v, start)
      if e != nil {
        return e
      }
    }
    return name_node(v, start, end)
  }
  if k == "kw" {
    e = {k: v, start: start, end: end}
    if v == "true" or v == "false" {
      advance(p)
      e.k = "bool"
      e.v = v == "true"
      return e
    }
    if v == "nil" {
      advance(p)
      return e
    }
    if v == "self" {
      if p.methods == 0 {
        wrong_at(p, p.i, messages.say("'\{\}' can only be used inside a method of a class",
          [token_text(p, p.i)]))
      }
      advance(p)
      return e
    }
    if v == "fn" {
      advance(p)
      e.k = "lambda"
      parameters(p, e)
      e.body = function_body(p)
      return finish(p, e)
    }
    if v == "match" {
      advance(p)
      match_rest(p, e)
      return finish(p, e)
    }
    if v == "if" {
      advance(p)
      if_rest(p, e)
      e.gives = true
      finish(p, e)
      check_else(p, e)
      return e
    }
  }
  if is_at(p, "(") {
    if not p.patterns and lambda_ahead(p) {
      e = node("lambda", start)
      parameters(p, e)
      e.body = function_body(p)
      return finish(p, e)
    }
    advance(p)
    skip_lines(p)
    e = value(p)
    skip_lines(p)
    expect_sign(p, ")")
    e.start = start
    return finish(p, e)
  }
  if eat(p, "[") {
    e = node("list", start)
    e.items = values_until(p, "]")
    return finish(p, e)
  }
  if eat(p, "\{") {
    e = node("map", start)
    map_rest(p, e)
    return finish(p, e)
  }
  if is_at(p, ".") and kind_at(p, 1) == "num" and not p.toks.spaced[p.i + 1] {
    wrong(p, start, p.toks.ends[p.i + 1],
      messages.say("a number needs a digit before the point"),
      messages.say("did you mean '\{\}'?", ["0" + written(p, start, p.toks.ends[p.i + 1])]))
    p.mistake.fixes = [{start: start, end: start, text: "0"}]
    return node("nil", start)
  }
  unexpected(p, messages.say("a value (number, string, name, …)"))
  return node("nil", start)
}

fn map_rest(p, e) {
  e.keys = []
  e.values = []
  skip_lines(p)
  while not is_at(p, "\}") {
    if kind(p) == "name" {
      push(e.keys, val(p))
    } else if kind(p) == "num" {
      # As with m[0x10], a number stands for its text: "16".
      if not is_readable(val(p)) {
        wrong_at(p, p.i, messages.say("'\{\}' is not a valid number", [val(p)]))
        return nil
      }
      push(e.keys, str(number_of(val(p))))
    } else if kind(p) == "text" {
      push(e.keys, plain(val(p)))
    } else if kind(p) == "date" {
      push(e.keys, val(p))
    } else if kind(p) == "kw" {
      push(e.keys, token_text(p, p.i))
    } else {
      unexpected(p, messages.say("a key"))
    }
    advance(p)
    # {price: 1,500}
    if not is_at(p, ":") {
      refuse_comma(p, p.i - 2)
    }
    expect_sign(p, ":")
    skip_lines(p)
    push(e.values, value(p))
    skip_lines(p)
    if not eat(p, ",") {
      break
    }
    skip_lines(p)
  }
  skip_lines(p)
  expect_sign(p, "\}")
}

# After match: x { 1, 2 => a, 3..9 => { … }, else => b }
fn match_rest(p, e) {
  e.a = expression(p)
  e.arms = []
  skip_lines(p)
  open = p.i
  if not eat(p, "\{") {
    unexpected(p, "\{")
  }
  # Where else is among the tokens.
  last = nil
  while true {
    while kind(p) == "nl" or is_at(p, ",") {
      advance(p)
    }
    if eat(p, "\}") {
      return nil
    }
    if kind(p) == "eof" {
      never_closed(p, open)
      return nil
    }
    if last != nil {
      wrong_at(p, last, messages.say("the \{\} case must come last",
        [languages.spelled("else")]))
    }
    arm = {patterns: [], body: []}
    if is_kw(p, "else") or (kind(p) == "name" and val(p) == "_" and sign_at(p, 1, "=>")) {
      last = p.i
      advance(p)
    } else {
      arm.patterns = patterns_here(p)
    }
    hint = messages.say("write each case as: pattern => result")
    if not eat(p, "=>") {
      unexpected(p, "=>", hint)
    }
    skip_lines(p)
    if is_at(p, "\{") and not map_ahead(p) {
      arm.body = block(p)
    } else {
      # A value, or one thing to do: => 「休み」を返す
      p.blocks += 1
      arm.body = [statement(p)]
      p.blocks -= 1
    }
    push(e.arms, arm)
    if not (kind(p) == "nl" or is_at(p, ",") or is_at(p, "\}")) {
      unexpected(p, messages.say("end of line"), hint)
    }
  }
}

fn patterns_here(p) {
  around = p.patterns
  p.patterns = true
  found = []
  while true {
    if is_at(p, "..") or is_at(p, "..<") {
      push(found, range_from(p, nil))
    } else {
      push(found, expression(p))
    }
    if not eat(p, ",") {
      break
    }
    skip_lines(p)
  }
  p.patterns = around
  return found
}

# --------------------------------------------------------------- texts

fn text_node(p, parts, start, end) {
  if all(parts, part => part[1] == "lit") {
    return {k: "text", v: plain(parts), start: start, end: end}
  }
  e = {k: "interp", parts: [], start: start, end: end}
  for part in parts {
    if part[1] == "lit" {
      push(e.parts, {lit: part[2]})
    } else if p.mistake == nil {
      push(e.parts, {code: code_in_text(p, part[2], part[3])})
    }
  }
  return e
}

# The code in the { } of a text, at src[start + 1..end].
fn code_in_text(p, start, end) {
  code = trim(written(p, start, end))
  if code == "" {
    wrong(p, start - 1, start + 1, messages.say("empty \{\{ \}\} in a string"),
      messages.say("to write a literal \{\{, use \\\{\{"))
    return node("nil", start)
  }
  found = lexer.tokenize(p.src, start, end, p.keywords)
  if found.mistake != nil {
    m = found.mistake
    wrong(p, m.start, m.end, m.message, m.hint)
    return node("nil", start)
  }
  read = sentences.read_value(p.src, found.toks, p.own, p.keywords, p.guessing)
  if read.mistake != nil {
    m = read.mistake
    wrong(p, m.start, m.end, m.message, m.hint)
    return node("nil", start)
  }
  own = p.own + names.defined_in(read.toks)
  sub = reader(p.src, split_words(p.src, read.toks, own, p.keywords), p.keywords, own)
  sub.guessing = p.guessing
  sub.info = p.info
  sub.functions = p.functions
  sub.methods = p.methods
  skip_lines(sub)
  e = value(sub)
  skip_lines(sub)
  if kind(sub) != "eof" {
    unexpected(sub, "\}")
  }
  m = sub.mistake
  if code[1] in "\"'「『" and (m != nil or e.k == "text") {
    # "{" + "}" reads as one text with " + " in its { }. When what is there
    # starts with a quote and is no real expression, the { was surely meant
    # as a character.
    first = p.mistake == nil
    wrong(p, start - 1, start, messages.say("a \{\{ inside a string starts an expression"),
      messages.say("to write a literal \{\{, use \\\{\{ or \{\{\{\{"))
    if first {
      p.mistake.fixes = [
        {start: start - 1, end: start, text: "\\\{"}, {start: end, end: end + 1, text: "\\\}"}
      ]
    }
  } else if m != nil {
    wrong(p, m.start, m.end, m.message, m.hint)
  }
  return e
}

# ------------------------------------------------------ numbers and units

# A number is {text, number, unit}: its value is that of the text, times
# `number`, which stands for number words and units that became others, in the
# unit (see ../runtime/units.os; nil without one).
fn number_node(text, start, end) {
  return {k: "num", text: text, number: 1, unit: nil, start: start, end: end}
}

# After a number: the units that belong to it. `sign` is that of the money
# before it, or nil.
fn number_here(p, text, sign, start, end) {
  e = number_node(text, start, end)
  if not is_readable(text) {
    wrong(p, start, end, messages.say("'\{\}' is not a valid number", [text]))
    return e
  }
  total = {number: 1, terms: []}
  amount = nil
  if sign == nil and unit_follows(p) {
    amount = amount_in_parts(p, text)
  }
  if amount != nil {
    e.text = "1"
    total = amount
    total.terms = units.after_number(total.terms)
  } else if sign != nil {
    total.terms = [[units.resolve(sign).unit, 1]]
    while kind(p) == "name" and val(p) in MONEY_WORDS {
      p.info.units[start_here(p)] = true
      total.number = total.number * units.resolve(val(p)).number
      advance(p)
    }
  } else if unit_follows(p) {
    add_unit(total, unit_here(p), 1)
    total.terms = units.after_number(total.terms)
  } else {
    return e
  }
  # km/h: / and * between units have no spaces around them.
  while (is_at(p, "/") or is_at(p, "*")) and (kind_at(p, 1) == "name" or is_per_hundred(p, total.terms)) and
      not p.toks.spaced[p.i] and not p.toks.spaced[p.i + 1] {
    power = 1
    if is_at(p, "/") {
      power = -1
    }
    advance(p)
    add_unit(total, unit_here(p), power)
  }
  e.number = total.number
  if len(total.terms) > 0 {
    e.unit = total.terms
  }
  return finish(p, e)
}

# 1時間30分, 3万5000円, 1 h 30 min: an amount in several parts, {number,
# terms}; nil if there is only one.
fn amount_in_parts(p, first) {
  here = p.i
  parts = []
  places = []
  # Where each part ends.
  ends = []
  text = first
  while is_plain(text) {
    word = ""
    place = nil
    if unit_follows(p) {
      word = val(p)
      place = start_here(p)
      advance(p)
    }
    push(places, place)
    push(parts, [number_of(text), word])
    push(ends, p.i)
    if word == "" or kind(p) != "num" or
        contains(written(p, p.toks.ends[p.i - 1], start_here(p)), "\n") {
      break
    }
    text = val(p)
    advance(p)
  }
  if len(parts) > 1 {
    found = units.amount(parts)
    if found.count > 1 {
      for i in 1..found.count {
        if places[i] != nil {
          p.info.units[places[i]] = true
        }
      }
      p.i = ends[found.count]
      return {number: found.number, terms: found.terms}
    }
  }
  p.i = here
  return nil
}

# Digits, maybe with a point: 0x10 and 1e3 are no parts of an amount.
fn is_plain(text) {
  return all(chars(text), c => c >= "0" and c <= "9" or c == "." or c == "_")
}

# The number that digits in a program stand for: 1_000, 2.5e3, 0x1F.
fn number_of(text) {
  small = lower(join(split(text, "_")))
  base = nil
  if len(small) > 2 {
    base = get({"0x": 16, "0o": 8, "0b": 2}, small[1..2])
  }
  if base == nil {
    return num(small)
  }
  total = 0
  for c in chars(small[3..len(small)]) {
    total = total * base + index_of("0123456789abcdef", c) - 1
  }
  return total
}

# Whether a number that is written with an e is one Osumium can hold.
fn is_readable(text) {
  small = lower(text)
  at = index_of(small, "e")
  if at == nil or starts_with(small, "0x") {
    return true
  }
  digits = small[1..at - 1]
  power = small[at + 1..len(small)]
  size = num(join(filter(chars(power), c => c >= "0" and c <= "9")))
  if starts_with(power, "-") {
    size = -size
  }
  point = index_of(digits, ".")
  if point != nil {
    size -= len(join(split(digits[point + 1..len(digits)], "_")))
  }
  return abs(size) <= MOST_DIGITS
}

# Whether the next word is the unit of the number before it.
fn unit_follows(p) {
  if kind(p) != "name" {
    return false
  }
  if p.patterns and sign_at(p, 1, "=>") {
    return true
  }
  word = val(p)
  # 5 と 表示する, 3 に: these are particles, not units.
  if (natural.is_particle(word) or natural.is_helper(word) or natural.is_comparing(word)) and
      not lexer.is_quoted(p.src, p.toks.starts[p.i]) {
    return false
  }
  if not units.is_known(word) and particle_here(p) != nil {
    return false
  }
  return not (kind_at(p, 1) == "op" and val_at(p, 1) in units.NOT_BEFORE)
}

# Whether /100km comes next, after a unit for fuel or energy: 7.2 L/100km is
# how much a car needs. Other numbers after a / are divided by: 1000円/5人.
fn is_per_hundred(p, terms) {
  if len(terms) != 1 or terms[1][2] != 1 or not is_at(p, "/") or kind_at(p, 1) != "num" or
      val_at(p, 1) != "100" or kind_at(p, 2) != "name" {
    return false
  }
  per = units.resolve(val_at(p, 2))
  return per.unit != nil and per.power == 1 and per.unit.dimension == units.DIMENSIONS.length and
    any(["volume", "energy", "mass"], kind => units.DIMENSIONS[kind] == terms[1][1].dimension)
}

# One unit and maybe ^n: {number, terms} (see units.meant), without terms for
# a number word.
fn unit_here(p) {
  one = {number: 1, terms: []}
  if kind(p) == "num" and kind_at(p, 1) == "name" {
    # The 100km of L/100km
    name = val(p) + val_at(p, 1)
    if units.count_in(name) != nil {
      advance(p)
      p.info.units[start_here(p)] = true
      advance(p)
      return units.meant(name, 1)
    }
  }
  if kind(p) != "name" {
    hint = nil
    if is_kw(p, "in") {
      hint = messages.say("for inches write \{\}", ["inch"])
    }
    unexpected(p, messages.say("a unit"), hint)
    return one
  }
  name = val(p)
  p.info.units[start_here(p)] = true
  advance(p)
  found = units.resolve(name)
  power = 1
  sign = 1
  if sign_at(p, 1, "-") {
    sign = -1
  }
  # The ^ of 3 m^2 belongs to the unit, whatever the spaces around it. A
  # number word is no unit (3万^2), and m² has its power already.
  digits = 1
  if sign < 0 {
    digits = 2
  }
  if is_at(p, "^") and kind_at(p, digits) == "num" and found.unit != nil and found.power == 1 {
    text = val_at(p, digits)
    repeat digits + 1 {
      advance(p)
    }
    if not all(chars(text), c => c >= "0" and c <= "9") or num(text) > LARGEST_POWER {
      wrong_at(p, before(p), messages.say("unit powers must be integers"))
      return one
    }
    power = sign * num(text)
  }
  return units.meant(name, power)
}

# The unit `total` times the one that was found, or divided by it.
fn add_unit(total, found, sign) {
  if sign > 0 {
    total.number = total.number * found.number
  } else {
    total.number = total.number / found.number
  }
  all = units.combine(total.terms, found.terms, sign)
  total.number = total.number * all.number
  total.terms = all.terms
}

# After ->: the unit to convert to.
fn unit_target(p) {
  if eat(p, "%") {
    return [[units.resolve("%").unit, 1]]
  }
  first = p.i
  total = {number: 1, terms: []}
  add_unit(total, unit_here(p), 1)
  while is_at(p, "/") or is_at(p, "*") {
    power = 1
    if is_at(p, "/") {
      power = -1
    }
    advance(p)
    add_unit(total, unit_here(p), power)
  }
  if total.number != 1 {
    wrong(p, p.toks.starts[first], p.toks.ends[before(p)],
      messages.say("convert to a unit (a number word alone is not a unit)"))
  }
  return total.terms
}
