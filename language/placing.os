# Puts something from the library (see parts.os) into a program, where the
# cursor is: in the window or the card around it, after the statement there.
# Without a window, there will be one.

import "check"
import "colors"
import "designing"
import "detect"
import "draft"
import "languages"
import "names"
import "parts"
import "permissions"
import "running"
import "swatches"
import "translate"
import "../runtime/designs"
import "../runtime/tones"
import "../runtime/units"

# What shows things inside of a window: a part can go into its block. A button
# does something else with its own.
let SHOWING = ["window", "card", "row", "color", "design"]
let KEYWORDS = [
  "if", "else", "for", "while", "の間", "repeat", "try", "catch", "finally", "fn", "class", "match", "test"
]
let RUNS_INSIDE = ["if", "else", "for", "while", "の間", "repeat", "try", "catch", "finally"]
# What has to go on after one of these, also on the next line.
let UNFINISHED = [
  "+", "-", "*", "/", "^", "=", "+=", "-=", "*=", "/=", "==", "!=", "<", ">", "<=", ">=", "->", "=>", "..", ",",
  ".", ":", "(", "[", "@"
]
let UNFINISHED_WORDS = ["and", "or", "not", "in", "mod", "to"]
# And after one of these comes a value.
let BEFORE_VALUE = UNFINISHED + ["if", "while", "return", "expect", "throw"] + UNFINISHED_WORDS
# Functions that only do something: there is nothing to show.
let COMMANDS = [
  "print", "exit", "sleep", "error", "push", "insert", "sort", "shuffle", "write_text", "append_text", "write_bytes",
  "write_csv"
]

# The program with what `id` names: {edits: [{start, end, text}, …], select:
# [start, end], after}, where `select` is what to write first and `after` the
# end of what was put in, where the next part can go: places in the new
# program. `given` is the name of a file for a picture.
fn added(src, at, id, page, given = nil) {
  p = new_place(src, at, page)
  kind = split(id, ":")[1]
  name = id[len(kind) + 2..len(id)]
  if kind == "part" {
    add_part(p, parts.part_with(name), given)
  } else if kind == "look" {
    change_look(p, name, parts.look_value(name, p.language))
  } else if kind == "word" {
    add_word(p, name)
  } else if kind == "sign" {
    add_sign(p, filter(parts.CALCULATIONS + parts.SIGNS, sign => sign[1] == name)[1])
  } else if kind == "unit" {
    add_unit(p, name)
  } else if kind == "color" {
    add_color(p, name)
  } else {
    add_block(p, name)
  }
  return finished(p)
}

fn new_place(src, at, page) {
  language = detect.seen_language(src, page)
  if language == nil {
    language = page
  }
  d = draft.new_draft(src)
  p = {
    src: src, at: at, draft: d, toks: d.toks, language: language, blocks: blocks_of(d), edits: [], select: nil
  }
  p.is_ended = false
  # What is around everything.
  p.whole = {open: 0, close: nil, owner: "window"}
  return p
}

# In the order of the places. `select` is an edit, a part of its text, and the
# end of what was put in there.
fn finished(p) {
  p.edits = sorted(p.edits, e => e.start)
  chosen = [p.at, p.at, p.at]
  shift = 0
  for e in p.edits {
    if p.select != nil and p.select.edit.start == e.start {
      chosen = map(p.select.part + [get(p.select, "last", len(e.text))], i => e.start + shift + i)
    }
    shift += len(e.text) - (e.end - e.start)
  }
  return {edits: p.edits, select: chosen[1..2], after: max(chosen[2], chosen[3])}
}

fn change(p, start, end, text) {
  e = {start: start, end: end, text: text}
  push(p.edits, e)
  return e
}

# ---------------------------------------------------- how a program is built

# The blocks, in the order in which they begin: the tokens of { and }, `close`
# nil while it is not written yet, and whose block it is: "map" for a value,
# "=>" for a function without a name, nil for a function of the program.
fn blocks_of(d) {
  toks = d.toks
  blocks = []
  open = []
  for i, kind in toks.kinds {
    sign = names.sign_at(toks, i)
    if sign in ["(", "["] {
      push(open, nil)
    } else if sign == "\{" {
      b = {open: i, close: nil, owner: owner_of(d, i)}
      push(blocks, b)
      push(open, b)
    } else if sign in [")", "]", "\}"] and len(open) > 0 {
      b = pop(open)
      if b != nil {
        b.close = i
      }
    }
  }
  return blocks
}

fn owner_of(d, i) {
  toks = d.toks
  if names.brace_at(toks, i) == "map" {
    return "map"
  }
  before = names.sign_at(toks, i - 1)
  if before == "=>" {
    return "=>"
  }
  if before in ["=", "(", "[", ",", ":"] {
    return "map"
  }
  depth = 0
  k = i - 1
  while k > 0 and depth >= 0 {
    sign = names.sign_at(toks, k)
    val = toks.vals[k]
    if sign in [")", "]", "\}"] {
      depth += 1
    } else if sign in ["(", "[", "\{"] {
      depth -= 1
    } else if depth == 0 {
      if toks.kinds[k] == "nl" {
        break
      }
      if toks.kinds[k] == "kw" and val in KEYWORDS {
        return val
      }
      if toks.kinds[k] == "name" {
        owner = function_at(d, k)
        if owner in SHOWING or owner in ["button", "timer"] {
          return owner
        }
      }
    }
    k -= 1
  }
  return nil
}

# The function of Osumium that a token names, by its English name; nil when it is
# something else.
fn function_at(d, i) {
  return running.function_named(d, word_at(d, i).word)
}

# The word of a token, and the place where what comes before it ends: の画面 in
# 「割り勘」の画面, 合計を表示する.
fn word_at(d, i) {
  word = d.toks.vals[i]
  start = d.toks.starts[i]
  if not has(d.own, word) {
    for k in 1..len(word) - 1 {
      if word[k] in ["を", "の"] {
        return {word: word[k + 1..len(word)], end: start + k - 1, particle: true}
      }
    }
  }
  return {word: word, end: start, particle: false}
}

# Whether a place is inside a block.
fn is_inside(p, b) {
  toks = p.toks
  return toks.ends[b.open] <= p.at and (b.close == nil or p.at <= toks.starts[b.close])
}

# The statements of a block: [first token, last token] of each.
fn statements_in(p, b) {
  toks = p.toks
  found = []
  i = b.open + 1
  stop = len(toks.kinds)
  if b.close != nil {
    stop = b.close - 1
  }
  while i <= stop {
    if toks.kinds[i] == "nl" {
      i += 1
    } else {
      last = end_of(toks, i, stop)
      push(found, [i, last])
      i = last + 1
    }
  }
  return found
}

# The last token of the statement that begins with token i.
fn end_of(toks, i, stop) {
  depth = 0
  last = i
  while i <= stop {
    sign = names.sign_at(toks, i)
    if toks.kinds[i] == "nl" {
      if depth == 0 and not goes_on(toks, i, stop) {
        return last
      }
    } else {
      last = i
      if sign in ["(", "[", "\{"] {
        depth += 1
      } else if sign in [")", "]", "\}"] {
        depth -= 1
      }
    }
    i += 1
  }
  return last
}

# Whether a statement goes on after the end of a line.
fn goes_on(toks, i, stop) {
  if names.sign_at(toks, i - 1) in UNFINISHED or toks.vals[i - 1] in UNFINISHED_WORDS and toks.kinds[i - 1] == "kw" {
    return true
  }
  return i < stop and toks.kinds[i + 1] == "kw" and toks.vals[i + 1] in ["else", "catch", "finally"]
}

# The statement in a block that the place is in or after; nil if it is before
# them all.
fn statement_before(p, b) {
  found = nil
  for s in statements_in(p, b) {
    if p.toks.starts[s[1]] < p.at {
      found = s
    }
  }
  return found
}

fn line_start(src, at) {
  while at > 0 and src[at] != "\n" {
    at -= 1
  }
  return at
}

fn line_end(src, at) {
  while at < len(src) and src[at + 1] != "\n" {
    at += 1
  }
  return at
}

# The spaces that a line begins with.
fn indent_at(src, at) {
  start = line_start(src, at)
  end = start
  while end < len(src) and src[end + 1] in [" ", "\t", "　"] {
    end += 1
  }
  return src[start + 1..end]
}

# How far in the statements of a block are.
fn indent_in(p, b) {
  for s in statements_in(p, b) {
    start = p.toks.starts[s[1]]
    if trim(p.src[line_start(p.src, start) + 1..start]) == "" {
      return indent_at(p.src, start)
    }
  }
  if b.open == 0 {
    return ""
  }
  return indent_at(p.src, p.toks.starts[b.open]) + "  "
}

fn indented(code, indent) {
  lines = []
  for line in split(code, "\n") {
    if line != "" {
      line = indent + line
    }
    push(lines, line)
  }
  return join(lines, "\n")
}

# -------------------------------------------------------------- where it goes

# Writes code as statements of a block: on the empty line where the cursor is,
# or after the statement there. `part` is what to select in the code.
fn write_in(p, b, code, part) {
  src = p.src
  indent = indent_in(p, b)
  before = statement_before(p, b)
  after = 0
  if b.open > 0 {
    after = p.toks.ends[b.open]
  }
  if before != nil {
    after = p.toks.ends[before[2]]
  }
  text = indented(code, indent)
  shift = 0
  start = line_start(src, p.at)
  end = line_end(src, p.at)
  if trim(src[start + 1..end]) == "" and start >= after and is_inside_or_whole(p, b) {
    e = change(p, start, end, text)
  } else {
    end = line_end(src, after)
    rest = trim(src[after + 1..end])
    if b.open == 0 and before == nil {
      # Before everything else, but not before the comments at the top.
      at = place_for_needs(src)
      shift = len(begin_line(p, at))
      e = change(p, at, at, repeated("\n", shift) + text + "\n")
    } else if rest == "" or starts_with(rest, "#") {
      shift = 1
      e = change(p, end, end, "\n" + text)
    } else {
      # window "Hi" \{ print "Hello" \}
      if before != nil and b.open > 0 {
        break_line(p, b, before, indent)
      }
      end = after
      while end < len(src) and src[end + 1] in [" ", ";"] {
        end += 1
      }
      shift = 1
      close = indent
      if src[end + 1] == "\}" and b.open > 0 {
        close = indent_at(src, p.toks.starts[b.open])
      }
      e = change(p, after, end, "\n" + text + "\n" + close)
    }
  }
  choose(p, e, shift, code, indent, part)
}

fn repeated(text, times) {
  return join(map(1..times, i => text))
}

# What has to come before a new line at the end of a program whose last line
# is not ended, the first time that somebody writes there.
fn begin_line(p, at) {
  if at < len(p.src) or at == 0 or p.src[at] == "\n" or p.is_ended {
    return ""
  }
  p.is_ended = true
  return "\n"
}

# A new line for the first statement of a block that is all on one line.
fn break_line(p, b, before, indent) {
  toks = p.toks
  first = statements_in(p, b)[1]
  start = toks.ends[b.open]
  end = toks.starts[first[1]]
  if trim(p.src[start + 1..end]) == "" and not contains(p.src[start + 1..end], "\n") {
    change(p, start, end, "\n" + indent)
  }
}

fn is_inside_or_whole(p, b) {
  return b.open == 0 or is_inside(p, b)
}

# What to select: a part of the code, which is further in now.
fn choose(p, e, shift, code, indent, part) {
  p.select = {
    edit: e, part: map(part, i => shift + further(code, i, indent)), last: shift + len(indented(code, indent))
  }
}

# Where a place in code is once every line is further in.
fn further(code, i, indent) {
  return i + len(indent) * len(split(code[1..i], "\n"))
}

# The block of a window where a part can go: the innermost one around the
# cursor that shows things, or else the last window. nil when there is none.
fn home_of(p) {
  around = filter(p.blocks, b => is_inside(p, b))
  home = nil
  for b in around {
    if home == nil {
      if b.owner == "window" {
        home = b
      }
    } else if b.owner in SHOWING or b.owner in RUNS_INSIDE {
      home = b
    } else {
      break
    }
  }
  if home != nil {
    return home
  }
  all = filter(p.blocks, b => b.owner == "window")
  if len(all) == 0 {
    return nil
  }
  # At its end.
  home = all[-1]
  if home.close == nil {
    p.at = len(p.src)
  } else {
    p.at = p.toks.starts[home.close]
  }
  return home
}

# The first token of the statement at the top of the program that a token is in.
fn top_of(p, i) {
  for s in statements_in(p, p.whole) {
    if s[1] <= i and i <= s[2] {
      return s
    }
  }
  return nil
}

# ---------------------------------------------------------- parts of windows

fn add_part(p, part, given) {
  own = own_words(p, part)
  if given != nil {
    own.FILE = translate.quoted(given, p.language)
    own.Photo = title_of(given)
  }
  code = parts.code_in(part, "code", p.language, own)
  chosen = selected(p, code, get(own, part.select, part.select))
  if part.id == "window" {
    end_window(p, code, chosen)
    return nil
  }
  home = home_of(p)
  file = "photo.jpg"
  if given != nil {
    file = given
  }
  if home == nil {
    if has(part, "permission") {
      ask_for(p, part.permission, file, given != nil)
    }
    # A new window with the part.
    around = parts.part_with("window")
    whole = parts.code_in(around, "code", p.language, own)
    lines = split(whole, "\n")
    indent = "  "
    whole = lines[1] + "\n" + indented(code, indent) + "\n" + lines[-1]
    first = len(lines[1]) + 1
    chosen = map(chosen, i => first + further(code, i, indent))
    if has(part, "before") {
      before = parts.code_in(part, "before", p.language, own) + "\n\n"
      whole = before + whole
      chosen = map(chosen, i => i + len(before))
    }
    end_window(p, whole, chosen)
  } else {
    if has(part, "before") {
      write_above(p, top_of(p, home.open)[1], parts.code_in(part, "before", p.language, own))
    }
    if has(part, "permission") {
      ask_for(p, part.permission, file, given != nil)
    }
    write_in(p, home, code, chosen)
  }
}

# The name of a picture's file as words: "sea view" of "photos/sea_view.jpg".
fn title_of(file) {
  name = split(file, "/")[-1]
  pieces = split(name, ".")
  if len(pieces) > 1 {
    name = join(pieces[1..-2], ".")
  }
  return replace(name, "_", " ")
}

# The words of a part, where names that the program has already get a number.
fn own_words(p, part) {
  own = parts.words_in(p.language)
  n = 1
  while any(get(part, "names", []), name => is_taken(p, numbered(get(own, name, name), n))) {
    n += 1
  }
  for name in get(part, "names", []) {
    own[name] = numbered(get(own, name, name), n)
  }
  for label in get(part, "labels", []) {
    if n > 1 and not (p.language in ["ja", "zh"]) {
      own[label] += " " + str(n)
    } else {
      own[label] = numbered(own[label], n)
    }
  }
  return own
}

fn numbered(name, n) {
  if n == 1 {
    return name
  }
  return name + str(n)
}

fn is_taken(p, name) {
  return has(p.draft.own, name) or has(p.draft.keywords.words, name)
}

# Where a text of the code is, or else a value in it.
fn selected(p, code, text) {
  quoted = translate.quoted(text, p.language)
  at = index_of(code, quoted)
  if at != nil {
    return [at, at + len(quoted) - 2]
  }
  at = index_of(code, text)
  if at == nil {
    return [len(code), len(code)]
  }
  return [at - 1, at - 1 + len(text)]
}

# At the end of the program, and what the program asks for before that if it
# has nothing but comments.
fn end_window(p, code, chosen) {
  end = len(trim_end(p.src))
  before = ""
  if end > 0 {
    before = "\n\n"
  }
  for e in p.edits {
    if e.start >= end {
      before += trim(e.text) + "\n\n"
    }
  }
  p.edits = filter(p.edits, e => e.start < end)
  e = change(p, end, len(p.src), before + code + "\n")
  p.select = {edit: e, part: map(chosen, i => i + len(before))}
}

fn trim_end(text) {
  end = len(text)
  while end > 0 and trim(text[end]) == "" {
    end -= 1
  }
  return text[1..end]
}

# Above a statement at the top of the program: after the last one, when that
# only makes a variable too.
fn write_above(p, first, code) {
  toks = p.toks
  src = p.src
  last = nil
  for s in statements_in(p, p.whole) {
    if s[2] < first {
      last = s
    }
  }
  if last != nil and names.sign_at(toks, last[1] + 1) == "=" {
    end = line_end(src, toks.ends[last[2]])
    change(p, end, end, "\n" + code)
    return nil
  }
  # The comment right above belongs to the window, but not one that the file
  # begins with.
  at = line_start(src, toks.starts[first])
  above = at
  while above > 0 and starts_with(trim(src[line_start(src, above - 1) + 1..above]), "#") {
    above = line_start(src, above - 1)
  }
  if above == 0 {
    above = at
  }
  change(p, above, above, code + "\n\n")
}

# needs files.read ".", unless the program asks for the permission already.
# The folder is that of a file, or nil. A file that somebody has chosen has to
# be in a folder that the program asks for; another one is only an example.
fn ask_for(p, permission, file, is_chosen = false) {
  toks = p.toks
  for i, kind in toks.kinds {
    if kind == "kw" and toks.vals[i] == "needs" and i < len(toks.kinds) {
      line = p.src[toks.starts[i + 1] + 1..line_end(p.src, toks.starts[i + 1])]
      if permissions.known(trim(split(split(line, "\"")[1], "「")[1])) == permission and
          (not is_chosen or is_in(file, folder_after(toks, i))) {
        return nil
      }
    }
  }
  at = place_for_needs(p.src)
  line = begin_line(p, at) + permissions.line_for(permission, p.language)
  if file != nil {
    folder = file
    if contains(file[3..len(file)], ".") {
      folder = check.folder_of(file)
    }
    line += " \"" + folder + "\""
  }
  line += "\n"
  if not starts_with(p.src[at + 1..len(p.src)], languages.spelled_in("needs", p.language)) {
    line += "\n"
  }
  change(p, at, at, line)
}

# The folder of a line with `needs`: the text in it.
fn folder_after(toks, i) {
  while i <= len(toks.kinds) and toks.kinds[i] != "nl" {
    if toks.kinds[i] == "text" {
      return join(map(toks.vals[i], part => part[2]), "")
    }
    i += 1
  }
  return "."
}

# Whether a file is in a folder, both as seen from the program's own folder.
fn is_in(file, folder) {
  of_file = steps(file)
  of_folder = steps(folder)
  if all(of_folder, step => step == "..") and of_file[1] != "/" {
    return len(filter(of_file, step => step == "..")) <= len(of_folder)
  }
  return len(of_file) >= len(of_folder) and of_file[1..len(of_folder)] == of_folder
}

# The folders on the way to a file, and its name: "./a/../b/c.png" is b, c.png.
fn steps(path) {
  way = []
  if starts_with(path, "/") {
    push(way, "/")
  }
  for step in split(path, "/") {
    if step == ".." and len(way) > 0 and not (way[-1] in ["..", "/"]) {
      pop(way)
    } else if step != "" and step != "." {
      push(way, step)
    }
  }
  return way
}

# After the comments that the file begins with.
fn place_for_needs(src) {
  at = 0
  while at < len(src) {
    end = line_end(src, at)
    line = trim(src[at + 1..end])
    if line != "" and not starts_with(line, "#") {
      break
    }
    at = min(end + 1, len(src))
  }
  return at
}

# ----------------------------------------------------------- how things look

# What a design would be for: the call around the cursor that can have the
# property, from the inside, or else the last window. {thing, at, first, last}
# are the function and tokens: its name, the first one of the statement, and
# the last one before a block. nil when there is no window.
fn looked_at(p, property) {
  if not any(p.blocks, b => b.owner == "window") {
    return nil
  }
  around = [p.whole] + filter(p.blocks, b => is_inside(p, b))
  for b in reverse(around) {
    for s in statements_in(p, b) {
      if p.toks.starts[s[1]] <= p.at and p.at <= line_end(p.src, p.toks.ends[s[2]]) {
        call = call_in(p, s)
        if call != nil and (property == nil or designing.fits(property, call.thing)) {
          return call
        }
      }
    }
  }
  home = home_of(p)
  if home == nil {
    return nil
  }
  for b in p.blocks {
    if b.owner == "window" and b.open <= home.open {
      home = b
    }
  }
  i = home.open
  while i > 1 and p.toks.kinds[i - 1] != "nl" {
    i -= 1
  }
  return call_in(p, [i, home.open])
}

fn call_in(p, s) {
  toks = p.toks
  last = s[1]
  while last < s[2] and names.sign_at(toks, last + 1) != "\{" {
    if names.sign_at(toks, last + 1) == "(" {
      last = closing(toks, last + 1)
    } else {
      last += 1
    }
  }
  depth = 0
  for i in s[1]..last {
    sign = names.sign_at(toks, i)
    if sign in ["(", "["] {
      depth += 1
    } else if sign in [")", "]"] {
      depth -= 1
    } else if depth == 0 and toks.kinds[i] == "name" {
      read = word_at(p.draft, i)
      thing = designing.thing_of(read.word, p.draft.own)
      if thing != nil {
        call = {thing: thing, at: i, first: s[1], last: last, value: value_before(p, s[1], i, read)}
        if i < last or call.value != nil or i == s[1] {
          return call
        }
      }
    }
  }
  return nil
}

# What a call is given before its name: the places of 「追加」 in 「追加」ボタン,
# and of 合計 / 4 in 合計 / 4 を表示. nil when there is nothing.
fn value_before(p, first, i, read) {
  toks = p.toks
  start = toks.starts[first]
  end = read.end
  if not read.particle and i > first {
    end = toks.ends[i - 1]
    if toks.vals[i - 1] in ["を", "の"] {
      end = toks.starts[i - 1]
    } else if i - 1 != first or toks.kinds[first] != "text" {
      return nil
    }
  }
  if end <= start or trim(p.src[start + 1..end]) == "" {
    return nil
  }
  return [start, start + len(trim_end(p.src[start + 1..end]))]
}

fn closing(toks, i) {
  depth = 0
  while i < len(toks.kinds) {
    sign = names.sign_at(toks, i)
    if sign in ["(", "[", "\{"] {
      depth += 1
    } else if sign in [")", "]", "\}"] {
      depth -= 1
      if depth == 0 {
        break
      }
    }
    i += 1
  }
  return i
}

# The text that a thing begins with, as it is written: "Add" in button "Add".
# nil when it is something else.
fn label_of(p, call) {
  toks = p.toks
  i = call.at + 1
  if call.value != nil {
    i = call.first
  } else if names.sign_at(toks, i) == "(" {
    i += 1
  }
  if i <= call.last and toks.kinds[i] == "text" {
    return p.src[toks.starts[i] + 1..toks.ends[i]]
  }
  return nil
}

# What a design would be for, in the words of the reader: ボタン 「追加」. nil
# without a window.
fn look_name(src, at, page) {
  p = new_place(src, at, page)
  call = looked_at(p, nil)
  if call == nil {
    return nil
  }
  name = parts.name_of(call.thing)
  label = label_of(p, call)
  if label != nil {
    name += " " + label
  }
  return name
}

# A value that is there already is selected, or gets the new one in its place.
fn change_look(p, property, value, instead = false) {
  pair = designs.name_for(property, p.language) + ": "
  chosen = [len(pair), len(pair) + len(value)]
  pair += value
  call = looked_at(p, property)
  if call == nil {
    # A new window that looks so.
    code = parts.code_in(parts.part_with("window"), "code", p.language, parts.words_in(p.language))
    head = split(code, " ")[1]
    title = trim(split(code, "\{")[1][len(head) + 1..-1])
    begin = head + "(" + title + ", "
    end_window(p, begin + pair + ") \{" + split(code, "\{")[2], map(chosen, i => i + len(begin)))
    return nil
  }
  toks = p.toks
  given = value_given(p, call, property)
  if given != nil and instead {
    p.select = {edit: change(p, given[1], given[2], value), part: [0, len(value)]}
    return nil
  } else if given != nil {
    p.select = {edit: change(p, given[1], given[1], ""), part: [0, given[2] - given[1]]}
    return nil
  }
  before = ", "
  after = ")"
  end = toks.ends[call.last]
  if names.sign_at(toks, call.at + 1) == "(" {
    # button("Add")
    last = closing(toks, call.at + 1) - 1
    end = toks.ends[last]
    after = ""
    if last == call.at + 1 {
      before = ""
    } else if names.sign_at(toks, last) == "," {
      before = " "
    }
  } else if call.value != nil {
    # 「追加」ボタン
    start = call.value[1]
    before = languages.name_in(call.thing, p.language) + "(" + p.src[start + 1..call.value[2]] + ", "
    e = change(p, start, end, before + pair + after)
    p.select = {edit: e, part: map(chosen, i => i + len(before))}
    return nil
  } else if call.at < call.last {
    # button "Add"
    change(p, toks.ends[call.at], toks.starts[call.at + 1], "(")
  } else {
    before = "("
  }
  e = change(p, end, end, before + pair + after)
  p.select = {edit: e, part: map(chosen, i => i + len(before))}
}

# The value that a call has for a property already: [start, end].
fn value_given(p, call, property) {
  toks = p.toks
  depth = 0
  i = call.at + 1
  while i <= call.last {
    sign = names.sign_at(toks, i)
    if sign in ["(", "[", "\{"] {
      depth += 1
    } else if sign in [")", "]", "\}"] {
      depth -= 1
    } else if depth <= 1 and toks.kinds[i] == "name" and names.sign_at(toks, i + 1) == ":" {
      if designs.property(toks.vals[i]) == property {
        first = i + 2
        last = first
        inside = 0
        while last <= call.last {
          sign = names.sign_at(toks, last)
          if inside == 0 and sign in [",", ")"] {
            break
          }
          if sign in ["(", "[", "\{"] {
            inside += 1
          } else if sign in [")", "]", "\}"] {
            inside -= 1
          }
          last += 1
        }
        return [toks.starts[first], toks.ends[last - 1]]
      }
    }
    i += 1
  }
  return nil
}

# --------------------------------------------------------------------- words

# The innermost block around the cursor in which there can be statements.
fn place_for_code(p) {
  home = p.whole
  for b in p.blocks {
    if is_inside(p, b) and not (b.owner in ["map", "class", "match"]) {
      home = b
    }
  }
  return home
}

# The last token that ends at the cursor or before it; 0 if there is none, and
# nil in the middle of something.
fn token_before(p) {
  toks = p.toks
  found = 0
  for i, kind in toks.kinds {
    if toks.starts[i] < p.at and p.at < toks.ends[i] {
      return nil
    }
    if kind != "eof" and toks.ends[i] <= p.at and toks.ends[i] > toks.starts[i] {
      found = i
    }
  }
  if contains(p.src[line_start(p.src, p.at) + 1..p.at], "#") {
    return nil
  }
  return found
}

# Whether a value can be written where the cursor is: total = ‸, round(‸).
fn is_for_value(p) {
  i = token_before(p)
  if i == nil or i == 0 or not (p.toks.vals[i] in BEFORE_VALUE) or p.toks.kinds[i] == "text" {
    return false
  }
  if i == len(p.toks.kinds) {
    return true
  }
  next = p.toks.kinds[i + 1]
  if p.toks.vals[i] in ["if", "while", "match"] and names.sign_at(p.toks, i + 1) == "\{" {
    return true
  }
  return next in ["nl", "eof"] or next == "op" and not (p.toks.vals[i + 1] in ["(", "[", "\{"])
}

# After a value: total ‸, 5‸.
fn is_after_value(p) {
  i = token_before(p)
  if i == nil or i == 0 or contains(p.src[p.toks.ends[i] + 1..p.at], "\n") {
    return false
  }
  return p.toks.kinds[i] in ["name", "num", "money", "text"] or p.toks.vals[i] in [")", "]", "%"]
}

fn put_in(p, text, part) {
  p.select = {edit: change(p, p.at, p.at, text), part: part}
}

fn add_block(p, id) {
  block = parts.block_with(id)
  own = own_words(p, block)
  code = parts.code_in(block, "code", p.language, own)
  write_in(p, place_for_code(p), code, selected(p, code, get(own, block.select, block.select)))
}

fn add_word(p, english) {
  about = languages.ABOUT[english]
  # The names that the example makes, such as xs = [1, 2]
  own = {}
  lines = split(about.example, "; ")
  for line in lines {
    word = split(line, " ")[1]
    if starts_with(line, word + " = ") {
      n = 1
      while is_taken(p, numbered(word, n)) {
        n += 1
      }
      own[word] = numbered(word, n)
    }
  }
  lines = map(lines, line => translate.translated(line, p.language, own))
  name = languages.name_in(english, p.language)
  if len(lines) == 1 and is_for_value(p) {
    value = lines[1]
    if len(own) > 0 {
      value = split(value, " = ")[2]
    }
    put_in(p, value, first_argument(value, name))
    return nil
  }
  if not (split(split(about.example, "; ")[-1], "(")[1] in COMMANDS) and
      (len(own) == 0 or len(lines) > 1 and not contains(lines[-1], "(")) {
    lines[-1] = languages.name_in("print", p.language) + "(" + lines[-1] + ")"
  }
  permission = get(about, "permission", "")
  if permission == "env" {
    ask_for(p, permission, nil)
  } else if permission != "" {
    ask_for(p, permission, split(about.example, "\"")[2])
  }
  code = join(lines, "\n")
  write_in(p, place_for_code(p), code, first_argument(code, name))
}

# What is between the parentheses of a call, up to the first comma.
fn first_argument(code, name) {
  at = index_of(code, name + "(")
  if at == nil {
    return [len(code), len(code)]
  }
  start = at + len(name)
  depth = 0
  end = start
  quote = nil
  while end < len(code) {
    c = code[end + 1]
    if quote != nil {
      if c == quote {
        quote = nil
      }
    } else if c == "\"" {
      quote = c
    } else if c in "([\{" {
      depth += 1
    } else if c in ")]\}" {
      if depth == 0 {
        break
      }
      depth -= 1
    } else if c == "," and depth == 0 {
      break
    }
    end += 1
  }
  return [start, end]
}

fn add_sign(p, sign) {
  word = parts.word_of(sign[1], p.language)
  lines = split(parts.sign_in(sign, p.language, parts.words_in(p.language)), "; ")
  is_value = sign[1] in ["true", "false", "nil"]
  if sign[1] == "%" and number_at(p) != nil {
    add_unit(p, "%")
  } else if sign[1] in ["=", "let"] {
    add_name(p, sign[1], lines[1])
  } else if is_value and is_for_value(p) {
    put_in(p, word, [len(word), len(word)])
  } else if is_value or sign[3] == "" {
    write_in(p, place_for_code(p), join(lines, "\n"), [0, len(lines[1])])
  } else if sign[1] != "not" and is_after_value(p) {
    if p.src[p.at] != " " {
      word = " " + word
    }
    put_in(p, word + " ", [len(word) + 1, len(word) + 1])
  } else if is_for_value(p) {
    put_in(p, lines[1], [0, len(lines[1])])
  } else {
    show = languages.name_in("print", p.language) + "("
    write_in(p, place_for_code(p), show + lines[1] + ")", [len(show), len(show) + len(lines[1])])
  }
}

# 5 km, 5キロ, $5
# x = 5, of which the name is selected. A name that is there already gets a =.
fn add_name(p, sign, line) {
  i = token_before(p)
  if sign == "=" and is_after_value(p) and p.toks.kinds[i] == "name" and is_at_begin(p, i) {
    change(p, p.toks.ends[i], p.at, "")
    put_in(p, " = ", [3, 3])
    return nil
  }
  words = split(line, " ")
  first = 0
  if sign == "let" {
    first = len(words[1]) + 1
  }
  name = split(line[first + 1..-1], " ")[1]
  write_in(p, place_for_code(p), line, [first, first + len(name)])
}

# Whether a token is the first one of a statement.
fn is_at_begin(p, i) {
  return i == 1 or p.toks.kinds[i - 1] == "nl" or names.sign_at(p.toks, i - 1) in ["\{", "}"]
}

fn add_unit(p, unit) {
  before = unit in ["$", "¥", "£", "₩", "₹", "R$"]
  number = number_at(p)
  if number != nil {
    text = number.digits + " " + unit
    if before {
      text = unit + number.digits
    } else if is_glued(unit) {
      text = number.digits + unit
    }
    e = change(p, number.start, number.end, text)
    p.select = {edit: e, part: [len(text), len(text)]}
    return nil
  }
  value = "1 " + unit
  chosen = [0, 1]
  if before {
    value = unit + "1"
    chosen = [len(unit), len(unit) + 1]
  } else if is_glued(unit) {
    value = "1" + unit
  }
  if is_for_value(p) {
    put_in(p, value, chosen)
    return nil
  }
  show = languages.name_in("print", p.language) + "("
  write_in(p, place_for_code(p), show + value + ")", map(chosen, i => i + len(show)))
}

# The number that the cursor is at or after, together with the unit that it has
# now. Nil when there is none.
fn number_at(p) {
  toks = p.toks
  for i, kind in toks.kinds {
    if kind in ["num", "money"] {
      start = toks.starts[i]
      digits = p.src[start + 1..toks.ends[i]]
      if kind == "money" {
        digits = trim(digits[len(toks.vals[i][1]) + 1..-1])
      }
      end = toks.ends[last_of_unit(toks, i)]
      between = ""
      if p.at > end {
        between = p.src[end + 1..p.at]
      }
      if start <= p.at and trim(between) == "" and not contains(between, "\n") {
        return {start: start, digits: digits, end: end}
      }
    }
  }
  return nil
}

# The last token of what a number is an amount of: 5 km/h, 3 m^2, 50%.
fn last_of_unit(toks, i) {
  next = i + 1
  most = len(toks.kinds)
  if names.sign_at(toks, next) == "%" and not toks.spaced[next] {
    return next
  }
  if next > most or toks.kinds[next] != "name" or
    not colors.is_unit_after(toks.vals[next], names.sign_at(toks, next + 1)) {
    return i
  }
  while next + 2 <= most and names.sign_at(toks, next + 1) in ["/", "*", "^"] and
    toks.kinds[next + 2] in ["name", "num"] and not toks.spaced[next + 1] and not toks.spaced[next + 2] {
    next += 2
  }
  return next
}

# Whether a unit is written right after the number: 5円, 20°C, 50%.
fn is_glued(unit) {
  return code_point(unit[1]) > 8000 and unit != "€" or unit[1] in "°℃℉%"
}

# In the place of a color that is written at the cursor, or as the color of
# what is there.
fn add_color(p, english) {
  known = map(tones.colors(), one => tones.names_of(one)[1])
  name = tones.names_in(p.language)[index_of(known, replace(english, "_", " "))]
  for found in swatches.swatches_in(p.draft) {
    if found[1] <= p.at and p.at <= found[2] {
      p.select = {edit: change(p, found[1], found[2], name), part: [0, len(name)]}
      return nil
    }
  }
  # For what is at the cursor: a button, a window, or the words of a text.
  call = looked_at(p, nil)
  property = "color"
  if call != nil and call.thing in ["print", "heading"] {
    property = "text_color"
  }
  change_look(p, property, translate.quoted(name, p.language), true)
}
