# What is missing in a program that Osumium cannot read, or too much in it: a
# comma, a closing bracket, the { of a block, a ; between two statements.

import "habits"
import "languages"
import "messages"

let CLOSERS = {"(": ")", "[": "]", "\{": "\}"}
# Words that end a block elsewhere.
let ENDINGS = split("end End END end; endif end_if fi done endwhile endfor endfunction おわり 終わり", " ")

# What to write instead, for the mistake that keeps a program from being read:
# {hint, fixes}, and {start, end} if the mistake is in another place. nil when
# nothing here fits.
fn in_mistake(src, toks, m) {
  h = habits.at_mistake(src, toks, m)
  if h.i == nil {
    return open_text(h)
  }
  h.wants_block = contains(m.message, "\{") and not habits.sign(h, h.i, "\{")
  if m.message == messages.say("this \{\{ is never closed") {
    return unclosed_block(h)
  }
  for look in [
    text_over_lines, block_below, block_in_line, bracket, semicolon, comma, given_with_colon, condition_after,
    name_with_space, two_statements
  ] {
    found = look(h)
    if found != nil {
      return found
    }
  }
  return nil
}

# --------------------------------------------------------------------- blocks

# if x > 3 with the { in the next line, or with no { at all.
fn block_below(h) {
  if not h.wants_block or not habits.is_line_end(h, h.i) or not has_header(h) {
    return nil
  }
  text = habits.between(h, h.first, h.i - 1) + " \{ … \}"
  before = h.toks.ends[h.i - 1]
  k = h.i
  while k <= len(h.toks.kinds) and h.toks.kinds[k] == "nl" {
    k += 1
  }
  if habits.sign(h, k, "\{") {
    fixes = []
    if trim(h.src[before + 1..h.toks.starts[k]]) == "" {
      fixes = [habits.change(before, h.toks.starts[k], " ")]
    }
    return habits.found_so(text, fixes)
  }
  # The lines further in are the block.
  p = habits.lines_of(h)
  row = habits.row_of(p, h.toks.starts[h.first])
  depth = habits.indentation(p.lines[row])
  last = habits.last_inside(p.lines, row, depth)
  if last == row {
    return habits.found_so(text, [])
  }
  fixes = [habits.change(before, before, " \{")]
  if last < len(p.lines) and trim(p.lines[last + 1]) == "\}" and count_of(h, "\}") > count_of(h, "\{") {
    return habits.found_so(text, fixes)
  }
  if last < len(p.lines) and trim(p.lines[last + 1]) in ENDINGS {
    start = p.starts[last + 1] + len(p.lines[last + 1]) - len(habits.trim_left(p.lines[last + 1]))
    push(fixes, habits.change(start, start + len(trim(p.lines[last + 1])), "\}"))
  } else {
    push(fixes, closing_line(p, row, last))
  }
  return habits.found_so(text, fixes)
}

fn count_of(h, sign) {
  return len(filter(1..len(h.toks.kinds), k => habits.sign(h, k, sign)))
}

# A line with } after line `last`, as far in as line `row`.
fn closing_line(p, row, last) {
  line = p.lines[row]
  end = p.starts[last] + len(p.lines[last])
  return habits.change(end, end, "\n" + line[1..len(line) - len(habits.trim_left(line))] + "\}")
}

# Whether the line has what stands before a block.
fn has_header(h) {
  if h.i <= h.first {
    return false
  }
  words = ["if", "else", "while", "for", "repeat", "fn", "try", "catch", "finally", "class", "match", "test"]
  return habits.keyword(h, h.first) in words or
    habits.name(h, h.first) != nil and habits.statement_for(habits.name(h, h.first)) != nil or
    habits.keyword(h, h.i - 1) in ["then", "while", "repeat"]
}

# if x > 3 print("a")
fn block_in_line(h) {
  if not h.wants_block or habits.is_line_end(h, h.i) or not has_header(h) or
      habits.name(h, h.i) == nil and habits.keyword(h, h.i) == nil {
    return nil
  }
  last = habits.next_of(h, h.i, [], "else") - 1
  if last < h.i {
    return nil
  }
  before = h.toks.ends[h.i - 1]
  end = h.toks.ends[last]
  text = habits.between(h, h.first, h.i - 1) + " \{ " + habits.between(h, h.i, last) + " \}"
  return habits.found_so(text,
    [habits.change(before, h.toks.starts[h.i], " \{ "), habits.change(end, end, " \}")])
}

# The \{ that nobody closed: a \} that is less far in than the line of its \{
# belongs to another one.
fn unclosed_block(h) {
  p = habits.lines_of(h)
  open = []
  wrong = nil
  for k, kind in h.toks.kinds {
    if kind == "op" {
      v = h.toks.vals[k]
      if v in habits.STARTS {
        push(open, k)
      } else if v in habits.ENDS and len(open) > 0 {
        row = habits.row_of(p, h.toks.starts[k])
        line = p.lines[row]
        if v == "\}" and starts_with(trim(line), "\}") and
            habits.indentation(line) < habits.indentation(line_of(h, p, open[-1])) {
          wrong = open[-1]
          break
        }
        pop(open)
      }
    }
  }
  if wrong == nil {
    if len(open) == 0 {
      return nil
    }
    wrong = open[-1]
  }
  row = habits.row_of(p, h.toks.starts[wrong])
  last = habits.last_inside(p.lines, row, habits.indentation(p.lines[row]))
  return {
    hint: messages.say("add a \}\} to end the block"), fixes: [closing_line(p, row, last)],
    start: h.toks.starts[wrong], end: h.toks.ends[wrong]
  }
}

fn line_of(h, p, k) {
  return p.lines[habits.row_of(p, h.toks.starts[k])]
}

# ------------------------------------------------------------ lists and calls

# Whether the bracket at `open` holds a list, a map, or the values of a call:
# what commas stand between.
fn is_list(h, open) {
  if habits.sign(h, open, "[") {
    return true
  }
  if habits.sign(h, open, "(") {
    return habits.joined(h, open) and
      (habits.name(h, open - 1) != nil or habits.keyword(h, open - 1) == "fn" or
        habits.sign(h, open - 1, ")") or habits.sign(h, open - 1, "]"))
  }
  # {a: 1}
  k = open + 1
  while k <= len(h.toks.kinds) and h.toks.kinds[k] == "nl" {
    k += 1
  }
  return k < len(h.toks.kinds) and h.toks.kinds[k] in ["name", "text", "num", "date"] and habits.sign(h, k + 1, ":")
}

# A bracket that nobody closed, or one too many.
fn bracket(h) {
  open = habits.opener(h, h.i)
  is_end = false
  if h.toks.kinds[h.i] == "op" {
    is_end = h.toks.vals[h.i] in habits.ENDS
  }
  if open == nil or habits.sign(h, open, "\{") and not is_list(h, open) {
    if not is_end or open != nil and habits.sign(h, h.i, "\}") {
      return nil
    }
    return {
      hint: messages.say("there is no open '\{\}' before it", [opening_of(h.toks.vals[h.i])]),
      fixes: [habits.whole_line(h.src, h.toks.starts[h.i], h.toks.ends[h.i])]
    }
  }
  close = CLOSERS[h.toks.vals[open]]
  # print(1 +: first of all a value is missing.
  if habits.sign(h, habits.next_of(h, open + 1, [], nil), close) or
      not ends_value(h, h.i - 1) and h.i - 1 != open and not habits.sign(h, h.i - 1, ",") {
    return nil
  }
  p = habits.lines_of(h)
  row = habits.row_of(p, h.toks.starts[open])
  hint = messages.say("the '\{0\}' in line \{1\} is never closed", [h.toks.vals[open], row])
  end = h.toks.ends[h.i - 1]
  if is_end and not habits.sign(h, h.i, close) {
    around = habits.opener(h, open)
    if around != nil and CLOSERS[h.toks.vals[around]] == h.toks.vals[h.i] {
      return {hint: hint, fixes: [habits.change(end, end, close)]}
    }
    return {hint: hint, fixes: [habits.change(h.toks.starts[h.i], h.toks.ends[h.i], close)]}
  }
  # if len(xs > 3 \{
  if habits.sign(h, h.i, "\{") and habits.keyword(h, habits.line_start(h, open)) != nil {
    return {hint: hint, fixes: [habits.change(end, end, close)]}
  }
  # The first line after it that is not further in.
  before = open
  for k in open + 1..h.i {
    if h.toks.kinds[k] == "nl" {
      continue
    }
    here = habits.row_of(p, h.toks.starts[k])
    at_end = h.toks.kinds[k] == "eof"
    if at_end or here > habits.row_of(p, h.toks.starts[before]) and
        habits.indentation(p.lines[here]) <= habits.indentation(p.lines[row]) {
      if habits.sign(h, k, close) {
        return nil
      }
      text = close
      if before > open and habits.row_of(p, h.toks.starts[open + 1]) > row {
        line = p.lines[row]
        text = "\n" + line[1..len(line) - len(habits.trim_left(line))] + close
      }
      return {hint: hint, fixes: [habits.change(h.toks.ends[before], h.toks.ends[before], text)]}
    }
    before = k
  }
  return nil
}

fn opening_of(close) {
  for open, sign in CLOSERS {
    if sign == close {
      return open
    }
  }
}

# {name: "Ann"; age: 5}
fn semicolon(h) {
  open = habits.opener(h, h.i)
  k = h.i - 1
  if open == nil or k <= open or not is_list(h, open) or h.toks.kinds[k] != "nl" or
      h.src[h.toks.starts[k] + 1] != ";" {
    return nil
  }
  start = h.toks.starts[k]
  return {hint: habits.meant(","), fixes: [habits.change(start, start + 1, ",")]}
}

# print("a" "b"), and a list with a line that has no comma at its end
fn comma(h) {
  open = habits.opener(h, h.i)
  before = h.i - 1
  while before > 0 and h.toks.kinds[before] == "nl" {
    before -= 1
  }
  if open == nil and without_brackets(h) {
    # print "a" "b"
    open = h.first
  } else if open == nil or not is_list(h, open) {
    return nil
  }
  if before <= open or not ends_value(h, before) or not starts_value(h, h.i) or
      h.toks.ends[before] == h.toks.starts[h.i] {
    return nil
  }
  # [1 2 3]: the others too.
  fixes = [habits.change(h.toks.ends[before], h.toks.ends[before], ",")]
  end = habits.next_of(h, open + 1, [], nil)
  for j in h.i + 1..end - 1 {
    if ends_value(h, j - 1) and h.toks.kinds[j] in ["num", "date", "text", "name"] and
        habits.opener(h, j) == habits.opener(h, h.i) and
        h.toks.ends[j - 1] < h.toks.starts[j] {
      push(fixes, habits.change(h.toks.ends[j - 1], h.toks.ends[j - 1], ","))
    }
  }
  return {
    hint: messages.say("maybe a comma is missing before '\{\}'", [habits.between(h, h.i, h.i)]), fixes: fixes
  }
}

# Whether the statement is a call without brackets that goes on with a value.
fn without_brackets(h) {
  word = habits.name(h, h.first)
  return word != nil and languages.canonical(word) != nil and h.i > h.first + 1 and
    h.toks.kinds[h.i] in ["num", "date", "text", "name"] and not habits.sign(h, h.i + 1, "(") and
    not habits.sign(h, h.first + 1, "=") and not habits.sign(h, h.first + 1, "(")
}

fn ends_value(h, k) {
  return h.toks.kinds[k] in ["num", "date", "text", "name"] or habits.keyword(h, k) in ["true", "false", "nil", "self"] or
    h.toks.kinds[k] == "op" and h.toks.vals[k] in habits.ENDS
}

fn starts_value(h, k) {
  return h.toks.kinds[k] in ["num", "date", "text", "name"] or
    habits.keyword(h, k) in ["true", "false", "nil", "self", "not", "if", "match", "fn"] or
    habits.sign(h, k, "\{") or habits.sign(h, k, "[") or habits.sign(h, k, "(")
}

# ----------------------------------------------------------------- statements

# Whether what is at h.i stands in no bracket but those of blocks.
fn in_statement(h) {
  open = habits.opener(h, h.i)
  return open == nil or habits.sign(h, open, "\{") and not is_list(h, open)
}

# name: "Ann"
fn given_with_colon(h) {
  k = h.i + 1
  if not habits.sign(h, h.i, ":") or h.i - 1 != h.first or habits.name(h, h.first) == nil or
      habits.is_line_end(h, k) or not in_statement(h) or not starts_value(h, k) or
      habits.name(h, k) != nil and habits.name(h, k + 1) != nil {
    return nil
  }
  return {
    hint: habits.meant("="), fixes: [habits.change(h.toks.ends[h.first], h.toks.starts[h.i + 1], " = ")]
  }
}

# print("big") if x > 3
fn condition_after(h) {
  if habits.keyword(h, h.i) != "if" or h.i <= h.first or not in_statement(h) or
      not ends_value(h, h.i - 1) {
    return nil
  }
  last = habits.line_end(h, h.i)
  if last == h.i or habits.sign(h, last, "\{") {
    return nil
  }
  text = habits.between(h, h.i, last) + " \{ " + habits.between(h, h.first, h.i - 1) + " \}"
  return habits.found_so(text, [habits.change(h.toks.starts[h.first], h.toks.ends[last], text)])
}

# total price = 500
fn name_with_space(h) {
  words = []
  k = h.first
  while habits.name(h, k) != nil {
    push(words, habits.name(h, k))
    k += 1
  }
  if len(words) < 2 or not (habits.sign(h, k, "=") or habits.sign(h, k, "+=")) or k < h.i or not in_statement(h) {
    return nil
  }
  # Dog d = new Dog("Pochi")
  if len(words) == 2 and upper(words[1][1]) == words[1][1] and lower(words[1][1]) != words[1][1] and
      lower(words[2][1]) == words[2][1] {
    return {
      hint: messages.say("Osumium needs no types: leave '\{\}' out", [words[1]]),
      fixes: [habits.change(h.toks.starts[h.first], h.toks.starts[h.first + 1], "")]
    }
  }
  whole = words[1]
  between = [""]
  for word in words[2..len(words)] {
    push(between, "")
    if code_point(whole[-1]) < 128 or code_point(word[1]) < 128 {
      between[-1] = "_"
    }
    whole += between[-1] + word
  }
  fixes = []
  for j in 1..len(h.toks.kinds) - len(words) + 1 {
    if all(1..len(words), n => habits.name(h, j + n - 1) == words[n]) {
      for n in 2..len(words) {
        push(fixes, habits.change(h.toks.ends[j + n - 2], h.toks.starts[j + n - 1], between[n]))
      }
    }
  }
  return {hint: messages.say("a name has no spaces in it: write \{\}", [whole]), fixes: fixes}
}

# x = 5 print(x)
fn two_statements(h) {
  k = h.i
  # print("a"), print("b")
  if habits.sign(h, k, ",") and in_statement(h) and habits.sign(h, k - 1, ")") and
      habits.name(h, k + 1) != nil and habits.sign(h, k + 2, "(") {
    return {
      hint: messages.say("put a new line or ; between two statements"),
      fixes: [habits.change(h.toks.starts[k], h.toks.ends[k], ";")]
    }
  }
  if k <= h.first or habits.is_line_end(h, k) or not in_statement(h) or not ends_value(h, k - 1) or
      h.toks.ends[k - 1] == h.toks.starts[k] {
    return nil
  }
  begins = habits.keyword(h, k) in [
    "if", "for", "while", "repeat", "return", "let", "var", "break", "continue", "throw", "try"
  ]
  if habits.name(h, k) != nil {
    begins = habits.sign(h, k + 1, "(") and habits.joined(h, k + 1) or habits.sign(h, k + 1, "=")
  }
  if not begins {
    return nil
  }
  return {
    hint: messages.say("put a new line or ; between two statements"),
    fixes: [habits.change(h.toks.ends[k - 1], h.toks.ends[k - 1], ";")]
  }
}

# ---------------------------------------------------------------------- texts

# print("hello), where the text has no " at its end.
fn open_text(h) {
  # if name == Ann" \{, where a \{ seems to stand in a text
  if h.src[h.start + 1] == "\{" and trim(split(h.src[h.start + 2..len(h.src)] + "\n", "\n")[1]) == "" {
    k = h.start
    while k > 0 and h.src[k] == " " {
      k -= 1
    }
    if k > 0 and h.src[k] in ["\"", "'"] {
      return not_ended(h, k - 1)
    }
  }
  if not (h.src[h.start + 1] in ["\"", "'", "「", "『", "“"]) {
    return nil
  }
  # Every text after the open one looks wrong: from its end to the next start.
  for k in 1..len(h.toks.kinds) {
    if runs_on(h, k) {
      return not_ended(h, h.toks.starts[k])
    }
  }
  return not_ended(h, h.start)
}

# print("hello) and the text goes on to the next " in a later line.
fn text_over_lines(h) {
  for k in [h.i - 1, h.i] {
    if k > 0 and runs_on(h, k) {
      return not_ended(h, h.toks.starts[k])
    }
  }
  return nil
}

# Whether token k is a text over several lines with a word at its end, as in
# "hello)⏎print("hello
fn runs_on(h, k) {
  if h.toks.kinds[k] != "text" or not contains(h.src[h.toks.starts[k] + 1..h.toks.ends[k]], "\n") or
      starts_with(h.src[h.toks.starts[k] + 1..h.toks.ends[k]], "\"\"\"") {
    return false
  }
  if k == len(h.toks.kinds) {
    return h.toks.ends[k] == h.start
  }
  return h.toks.ends[k] == h.toks.starts[k + 1] and h.toks.kinds[k + 1] in ["name", "num", "date", "text", "kw"]
}

fn not_ended(h, start) {
  close = h.src[start + 1]
  if close == "「" {
    close = "」"
  } else if close == "『" {
    close = "』"
  } else if close == "“" {
    close = "”"
  }
  p = habits.lines_of(h)
  row = habits.row_of(p, start)
  line = p.lines[row]
  at = start - p.starts[row]
  # print(hello"), where only brackets follow: its first " is missing.
  if at > 0 and close == line[at + 1] and
      all(chars(line[at + 2..len(line)]), c => c == " " or c == "\{" or c in habits.ENDS) {
    from = at
    while from > 0 and not (line[from] in habits.STARTS or line[from] in [",", "=", "+", ";"]) {
      from -= 1
    }
    while line[from + 1] == " " {
      from += 1
    }
    place = p.starts[row] + from
    return {
      hint: messages.say("the text that ends in line \{\} has no \{\} at its start", [row, close]),
      fixes: [habits.change(place, place, close)], start: start, end: start + 1
    }
  }
  # What was opened before the text is closed after it.
  open = 0
  for c in line[1..at] {
    if c in habits.STARTS {
      open += 1
    } else if c in habits.ENDS {
      open -= 1
    }
  }
  end = len(line)
  if line[-1] == "\{" and end > at + 1 {
    end -= 1
  }
  while end > at + 1 and (line[end] == " " or open > 0 and line[end] in habits.ENDS) {
    if line[end] != " " {
      open -= 1
    }
    end -= 1
  }
  place = p.starts[row] + end
  return {
    hint: messages.say("the text that starts in line \{\} has no \{\} at its end", [row, close]),
    fixes: [habits.change(place, place, close)], start: start, end: start + 1
  }
}

# ----------------------------------------------------------- answers of an AI

# An answer that has been pasted as a whole: the program stands between lines
# with ```.
fn fences(src, start) {
  p = habits.lines_of({src: src})
  rows = filter(1..len(p.lines), r => starts_with(trim(p.lines[r]), "```"))
  if len(rows) == 0 or start > p.starts[rows[1]] + len(p.lines[rows[1]]) {
    return nil
  }
  hint = messages.say("the lines with ``` and what is outside them do not belong to the program")
  fixes = []
  block = block_of(p, rows)
  if len(rows) == 1 {
    # Only the last one was copied, or only the first.
    fixes = [habits.change(p.starts[rows[1]], min(p.starts[rows[1] + 1], len(src)), "")]
  } else if block != nil {
    fixes = [habits.change(0, p.starts[block[1] + 1], ""), habits.change(p.starts[block[2]], len(src), "")]
  }
  return {hint: hint, fixes: fixes, start: p.starts[rows[1]], end: p.starts[rows[1]] + len(p.lines[rows[1]])}
}

# Which two of the rows with ``` are around the program: the only two, or those
# of the only block that is said to be Osumium. nil if nobody can say.
fn block_of(p, rows) {
  if len(rows) == 2 {
    return rows
  }
  if len(rows) mod 2 == 1 {
    return nil
  }
  own = filter(1..floor(len(rows) / 2), i => starts_with(lower(trim(p.lines[rows[2 * i - 1]])), "```osumium"))
  if len(own) != 1 {
    return nil
  }
  return [rows[2 * own[1] - 1], rows[2 * own[1]]]
}

# The program in a text that somebody has pasted.
fn program_in(src) {
  found = fences(src, 0)
  if found == nil or len(found.fixes) == 0 {
    return src
  }
  last = found.fixes[-1]
  first = found.fixes[1]
  if len(found.fixes) == 1 {
    return src[1..first.start] + src[first.end + 1..len(src)]
  }
  return src[first.end + 1..last.start]
}
