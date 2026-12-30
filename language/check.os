# What is wrong with a program before it runs: names that it never defines,
# functions that need a permission it does not ask for, and slips (see
# slips.os). Most problems come with the change that mends them.
#
# A problem is {level, about, kind, message, hint, start, end, fixes}, where
# `level` is "error" or "warning", `about` the kind of the problem and `kind`
# the same as its reader calls it. Each fix is {start, end, text}: the text to
# write in place of what is there. All fixes of a problem go together.

import "alike"
import "days"
import "designing"
import "elsewhere"
import "detect"
import "doubts"
import "habits"
import "kana"
import "languages"
import "lexer"
import "matrices"
import "messages"
import "missing"
import "names"
import "natural"
import "parser"
import "permissions"
import "positions"
import "slips"
import "spelling"
import "tree"
import "../runtime/designs"
import "../runtime/tones"
import "../runtime/units"
import "windows"
import "words"

# Stands between the inputs of the interactive mode: nothing that anybody types.
let INPUT_END = from_code_point(30)
# The names for matrices that no other word is mistaken for.
let MATRIX_FUNCTIONS = filter(
  map(matrices.FUNCTIONS, about => about.name), name => len(name) > 4
)

# The problems of a program, for a reader of `page` when the program itself
# does not tell which language its reader knows.
fn problems_of(src, page) {
  c = look_at(src, page)
  return c.problems + c.warnings
}

# Reads a program and looks for its problems: {tree, problems, warnings, names,
# own, …}, where `names` are the keys of a map. `page` and `asked` are the
# languages for messages, as in detect.begin.
fn look_at(src, page, asked = nil) {
  c = detect.begin(src, page, asked)
  c.problems = []
  c.warnings = []
  if c.mistake == nil {
    found = parser.parse(src, c.toks, c.keywords)
    c.mistake = found.mistake
    c.tree = found.tree
  }
  if c.mistake != nil {
    add_mistake(c)
  } else {
    check_tree(c)
  }
  return c
}

# What to change in a program whose positions are all counted from 0.
fn from_zero(c, made) {
  return positions.from_zero(c.src, c.tree, made, c.asks)
}

fn add_mistake(c) {
  m = c.mistake
  problem = add_problem(c, "error", "syntax", m.message, m.hint, m.start, m.end)
  problem.fixes = get(m, "fixes", [])
  found = missing.fences(c.src, m.start)
  if found == nil {
    found = habits.in_mistake(c.src, c.toks, m)
  }
  if found == nil {
    meant = comparison_meant(c.toks, m.start)
    if meant != nil {
      found = {hint: messages.say("did you mean '\{\}'?", [meant.text]), fixes: [meant]}
    }
  }
  if found == nil and len(problem.fixes) == 0 {
    found = missing.in_mistake(c.src, c.toks, m)
  }
  if found != nil {
    problem.hint = found.hint
    problem.fixes = found.fixes
    # Where it really went wrong, if that is further up.
    problem.start = get(found, "start", problem.start)
    problem.end = get(found, "end", problem.end)
  }
}

fn add_problem(c, level, kind, message, hint, start, end) {
  problem = {
    level: level, about: kind, kind: messages.say(kind), message: message,
    hint: hint, start: start, end: end, fixes: []
  }
  if level == "warning" {
    push(c.warnings, problem)
  } else {
    push(c.problems, problem)
  }
  return problem
}

# In a condition, = asks whether two things are equal, which is written ==.
# The change that a mistake at `start` needs then, or nil: it is about
# something else.
fn comparison_meant(toks, start) {
  i = index_of(toks.starts, start)
  if i == nil or toks.kinds[i] != "op" or toks.vals[i] != "=" {
    return nil
  }
  k = i - 1
  while k > 0 and not (toks.kinds[k] == "kw" and toks.vals[k] in ["if", "while"]) {
    if toks.kinds[k] == "nl" or toks.vals[k] == "\{" {
      return nil
    }
    k -= 1
  }
  if k == 0 {
    return nil
  }
  # Some languages have === and =< too.
  if toks.vals[i - 1] in ["==", "!="] and toks.ends[i - 1] == start {
    return {start: toks.starts[i - 1], end: toks.ends[i], text: toks.vals[i - 1]}
  }
  if toks.vals[i + 1] == "<" and toks.starts[i + 1] == toks.ends[i] {
    return {start: start, end: toks.ends[i + 1], text: "<="}
  }
  return {start: start, end: toks.ends[i], text: "=="}
}

# ------------------------------------------------- inputs of the interactive mode

# Looks at the last of these inputs, which have been typed one after the other:
# {text, languages}, where `languages` are more whose keywords it may use. It
# knows the names that the others define, and those have no mistakes. Returns
# what look_at returns, for a program that has all of them:
#   src     their texts, with INPUT_END between them
#   tree    the statements of all, each with the number of its input (`part`)
#   start   where the last one starts in `src`. The problems are only about
#           that, and their places are places in its own text
fn look_at_inputs(inputs, page, asked = nil) {
  last = inputs[-1]
  before = spoken_before(inputs, asked)
  if before.reader != nil {
    page = before.reader
  }
  # The keywords of each input, and the names that it may have from others.
  read = []
  defined = {}
  for x in inputs {
    keywords = detect.keywords_of(x.text, x.languages, defined)
    push(read, keywords)
    defined = defined + names.defined_in(lexer.tokenize(x.text, 0, len(x.text), keywords).toks)
  }
  c = detect.begin(last.text, page, asked, last.languages, defined)
  if c.own == nil and before.own != nil {
    languages.written_in(before.own)
  }
  c.problems = []
  c.warnings = []
  if c.mistake != nil {
    add_mistake(c)
    return c
  }
  src = join(map(inputs, x => x.text), INPUT_END)
  nodes = []
  known = {}
  start = 0
  for k, x in inputs {
    c.start = start
    end = start + len(x.text)
    toks = lexer.tokenize(src, start, end, read[k]).toks
    found = parser.parse(src, toks, read[k], known)
    if found.mistake != nil {
      c.mistake = in_input(found.mistake, start)
      add_mistake(c)
      return c
    }
    for node in found.tree {
      node.part = k
    }
    nodes = nodes + found.tree
    known = found.own
    start = end + 1
  }
  c.src = src
  c.tree = nodes
  # A function may use names that a later input defines.
  c.later = {}
  c.inputs = inputs
  tree.walk(filter(nodes, node => node.part == len(inputs)), node => {
    if node.k in ["fn", "class", "lambda"] {
      tree.walk([node], inside => { c.later[str(inside.start)] = true })
    }
  })
  check_tree(c)
  c.problems = map(filter(c.problems, p => p.start >= c.start), p => in_input(p, c.start))
  c.warnings = []
  return c
}

fn in_input(place, start) {
  return place + {start: place.start - start, end: place.end - start}
}

# The languages of the inputs before the last one, for one that does not show
# its own: of messages (`reader`) and of keywords (`own`).
fn spoken_before(inputs, asked) {
  found = {reader: nil, own: nil}
  k = len(inputs) - 1
  while k > 0 and (found.own == nil or found.reader == nil) {
    c = detect.begin(inputs[k].text, "en", nil, inputs[k].languages)
    if found.own == nil {
      found.own = c.own
    }
    if found.reader == nil {
      found.reader = detect.message_language(inputs[k].text, c.own)
    }
    k -= 1
  }
  return found
}

# Whether a text is something to run: "open" when it ends in the middle of
# something, so that more has to come, "nothing" when it has only comments, or
# "whole".
fn how_far(text) {
  found = lexer.tokenize(text, 0, len(text), detect.keywords_of(text))
  if found.mistake != nil {
    if get(found.mistake, "open", false) {
      return "open"
    }
    return "whole"
  }
  depth = 0
  for i, kind in found.toks.kinds {
    if kind == "op" {
      if found.toks.vals[i] in ["(", "[", "\{"] {
        depth += 1
      } else if found.toks.vals[i] in [")", "]", "\}"] {
        depth -= 1
      }
    }
  }
  if depth > 0 {
    return "open"
  }
  if all(found.toks.kinds, kind => kind in ["nl", "eof"]) {
    return "nothing"
  }
  return "whole"
}

fn check_tree(c) {
  c.names = tree.defined_in(c.tree)
  c.values = tree.values_in(c.tree, name => languages.canonical(name) != nil)
  c.fields = tree.members_of(c.tree, false)
  # A method obj.save() is the class's own, not the function save, and
  # config.env is what the program calls env in its maps. If it is the
  # function after all, the program stops there for want of permission.
  c.members = tree.members_of(c.tree, true) + tree.keys_of(c.tree)
  c.modules = map(filter(c.tree, node => node.k == "import"), tree.import_name)
  c.known = known_functions(c)
  c.asked = asked_permissions(c)
  c.used = {}
  c.folders = {}
  # The problem each name is in, and what to write in its place.
  c.reported = {}
  c.covered = 0
  c.all_keys = tree.has_all_keys(c.tree)
  # Where loops over the pairs of a map end: for k, v in m.items()
  c.over_pairs = {}
  # Where calls end that are a part of what has an answer already.
  c.answered = {}
  c.maps = {}
  c.maps = tree.names_with(c.tree, value => is_map(c, value))
  c.maps = tree.names_with(c.tree, value => is_map(c, value))
  c.asks = {
    src: c.src, english: node => meaning_of(c, node), is_map: node => is_map(c, node),
    is_free: name => not has(c.names, name) and not has(c.members, name),
    member_end: node => end_of_member(c, node), nodes: c.tree
  }
  # Where names are that check_call has spoken about.
  c.known_calls = {}
  tree.walk(c.tree, node => note_folder(c, node))
  tree.walk(c.tree, node => check_node(c, node))
  check_constants(c)
  tree.walk(c.tree, node => check_import(c, node))
  tree.walk(c.tree, node => check_colors(c, node))
  tree.walk(c.tree, node => check_design(c, node))
  c.places = tree.places_of(c.tree)
  c.own_units = {}
  c.unknown_units = {}
  tree.walk(c.tree, node => note_own_units(c, node))
  tree.walk(c.tree, node => check_units(c, node))
  for need in c.asked {
    if not has(c.used, need.permission) {
      add_problem(c, "warning", "permission", messages.say(
        "the declared permission '\{\}' is never used", [need.permission]
      ), nil, need.start, need.end)
    }
  }
  if has(c, "inputs") {
    return nil
  }
  check_letters(c)
  meant = name => function_of(c, name, reading_of(c, name))
  found = doubts.doubts_in(c.src, c.tree, meant)
  for doubt in found {
    problem = add_problem(c, doubt.level, doubt.about, doubt.message, doubt.hint,
      doubt.start, doubt.end)
    problem.fixes = doubt.fixes
  }
  for slip in slips.slips_in(c.src, c.tree, meant) {
    # print -5: one word about it is enough.
    if not any(found, d => d.start == slip.start and d.end == slip.end) {
      problem = add_problem(c, "warning", slip.about, slip.message, slip.hint, slip.start, slip.end)
      problem.fixes = slip.fixes
    }
  }
}

# Two names of the program that nobody can tell apart: whoever reads it takes
# them for one. One that looks like a built-in function, but is something else,
# is not run at all.
fn check_letters(c) {
  known = {}
  for name in c.names {
    looks = alike.looks(name)
    if looks != name and len(name) > 2 and languages.canonical(name) == nil and
        languages.canonical(looks) != nil {
      note_twin(c, "error", name, looks)
    } else if has(known, looks) {
      note_twin(c, "warning", name, known[looks])
    }
    known[looks] = name
  }
}

fn note_twin(c, level, name, other) {
  for i, kind in c.toks.kinds {
    if kind == "name" and c.toks.vals[i] == name {
      add_problem(c, level, "name",
        messages.say("'\{\}' and '\{\}' look the same, but are two names", [name, other]),
        alike.told(name, other), c.toks.starts[i], c.toks.ends[i])
      return nil
    }
  }
}

# The names of functions in the languages of the program: only those are
# suggested for a name that is misspelled. Those for windows are among them when
# something in the program has a block, as they do.
fn known_functions(c) {
  found = []
  used = c.keywords.languages
  if c.own != nil {
    used = unique(used + [c.own])
  }
  blocks = []
  tree.walk(c.tree, node => {
    if has(node, "block") {
      push(blocks, node)
    }
  })
  functions = words.FUNCTIONS
  if len(blocks) > 0 {
    functions += windows.FUNCTIONS
  }
  for about in functions {
    english = about.names[1]
    for language in used {
      name = languages.name_in(english, language)
      if languages.canonical(name) == english {
        push(found, name)
      }
    }
  }
  return found
}

# The needs lines: [{permission, start, end}, …]. After one that is wrong none
# of them counts.
fn asked_permissions(c) {
  asked = []
  for node in c.tree {
    if node.k == "needs" {
      permission = permissions.known(node.permission)
      if permission == nil {
        add_problem(c, "error", "permission",
          messages.say("unknown permission '\{\}'", [node.permission]),
          messages.say("available: files.read \"folder\", files.write \"folder\", env"),
          node.start, node.end)
        return []
      }
      if permission == "env" and node.folder != nil {
        add_problem(c, "error", "permission", messages.say("\{\} does not take a folder",
          [permissions.line_for(permission, languages.NOW.writer)]), nil, node.start, node.end)
        return []
      }
      push(asked, {permission: permission, start: node.start, end: node.end})
    }
  }
  return asked
}

# ------------------------------------------------------------- permissions

# How a word used as a function is read when it is no name: another word for
# a function (show, 見せる), or a form of a verb (表示して, or 挨拶する for the
# program's own 挨拶). nil when it is a name or nothing Osumium knows.
fn reading_of(c, name) {
  if has(c.names, name) or languages.canonical(name) != nil or languages.is_constant(name) {
    return nil
  }
  return natural.resolve(name, c.names)
}

# The built-in function a name stands for, by its English name, unless the
# program has a name like it.
fn function_of(c, name, reading) {
  if reading != nil and not reading.own {
    return reading.name
  }
  if has(c.names, name) {
    return nil
  }
  return languages.canonical(name)
}

# The same where the name is called. After total = total(xs) the variable is a
# number, and total(ys) means the function.
fn called_function(c, name, reading) {
  if has(c.values, name) {
    return languages.canonical(name)
  }
  return function_of(c, name, reading)
}

# Remembers the folder that each permission is first used for, when the
# program says it: read_text("./notes/a.txt") is for ./notes.
fn note_folder(c, node) {
  if node.k != "call" {
    return nil
  }
  if node.f.k == "name" {
    node.f.called = true
    english = called_function(c, node.f.name, reading_of(c, node.f.name))
    if len(node.args) > 0 and english != nil {
      text = start_of(node.args[1])
      if english == "image" {
        # A drawing needs no permission. What is in a variable can be one, or
        # the name of a file.
        node.f.needs_none = text != nil and
          (starts_with(trim(text), "<") or starts_with(text, "http"))
        node.f.is_open = text == nil
      }
      permission = permissions.needed_by(english)
      if permission != "" and text != nil and not get(node.f, "needs_none", false) and
        not has(c.folders, permission) {
        if english != "list_files" {
          text = folder_of(text)
        }
        c.folders[permission] = text
      }
    }
  }
}

# How a text begins, as far as the program says it: "photos/x" stands for
# "photos/\{name\}.jpg", and nil for what is no text.
fn start_of(node) {
  if node.k == "text" {
    return node.v
  }
  if node.k == "interp" and has(node.parts[1], "lit") {
    return node.parts[1].lit + "x"
  }
  return nil
}

# The folder a file is in: "." for "a.txt".
fn folder_of(path) {
  i = len(path)
  while i > 0 and path[i] == "/" {
    i -= 1
  }
  while i > 0 and path[i] != "/" {
    i -= 1
  }
  while i > 1 and path[i] == "/" {
    i -= 1
  }
  if i == 0 {
    return "."
  }
  return path[1..i]
}

# Only programs in Osumium can be imported. Data is read: `import "prices.csv"`.
let TABLES = ["csv", "tsv"]
let OTHER_DATA = ["txt", "json", "md", "html", "xlsx", "pdf"]
let OTHER_PROGRAMS = ["py", "c", "h", "js"]

fn check_import(c, node) {
  if node.k != "import" {
    return nil
  }
  parts = split(lower(node.path), ".")
  ending = parts[-1]
  if len(parts) == 1 or not (ending in TABLES + OTHER_DATA + OTHER_PROGRAMS) {
    return nil
  }
  hint = nil
  if not (ending in OTHER_PROGRAMS) {
    reader = "read_text"
    if ending in TABLES {
      reader = "read_csv"
    }
    language = c.own
    if language == nil {
      language = "en"
    }
    line = permissions.line_for("files.read", language) + " \"" + folder_of(node.path) + "\""
    hint = messages.say("read data files with \{\} and friends after declaring \{\}",
      [languages.named(reader), line])
  }
  add_problem(c, "error", "file", messages.say("only .os files can be imported (\{\})", [node.path]),
    hint, node.start, node.end)
}

fn use_permission(c, name, permission, node) {
  c.used[permission] = true
  if any(c.asked, need => need.permission == permission) or has(c.reported, permission) {
    return nil
  }
  c.reported[permission] = true
  language = c.own
  if language == nil {
    language = "en"
  }
  line = permissions.line_for(permission, language)
  if permission != "env" {
    line = line + " \"" + get(c.folders, permission, "./data") + "\""
  }
  hint = messages.say("add at the top of the file: \{\}", [line])
  if has(c, "inputs") {
    hint = messages.say("ask for it first: \{\}", [line])
  }
  problem = add_problem(c, "error", "permission", messages.say(
    "using \{\} requires declaring a permission (\{\})",
    [name, permissions.described(permission)]
  ), hint, node.start, node.end)
  at = place_for_needs(c.src)
  push(problem.fixes, {start: at, end: at, text: line + "\n"})
}

# After a first line that starts the file (#!…) or names its languages.
fn place_for_needs(src) {
  at = 0
  for line in split(src, "\n") {
    if not starts_with(trim(line), "#!") and languages.asked_for(line) == nil {
      break
    }
    at = min(at + len(line) + 1, len(src))
  }
  return at
}

# ------------------------------------------------------------------- units

# Warns about 5 KM, which has nothing to do with km, and about x * 100%, which
# is x.
fn check_units(c, node) {
  k = node.k
  if k == "bin" and node.op == "*" {
    if is_everything(node.a) != is_everything(node.b) {
      x = node.a
      if is_everything(x) {
        x = node.b
      }
      add_problem(c, "warning", "unit", messages.say("100% of a number is the number itself"),
        messages.say("to show it as a percentage, write \{\} -> %", [c.src[x.start + 1..x.end]]),
        node.start, node.end)
    }
  } else if (k == "convert" or k == "num") and node.unit != nil {
    for term in node.unit {
      check_unit(c, term[1], node)
    }
  }
}

# A name that the program uses for a thing and for its unit:
# apples = 5 apples.
fn note_own_units(c, node) {
  name = nil
  if node.k == "let" {
    name = node.name
  } else if node.k == "assign" and node.target.k == "name" {
    name = node.target.name
  }
  if name != nil and node.value != nil {
    tree.walk([node.value], part => note_own_unit(c, name, part))
  }
}

fn note_own_unit(c, name, node) {
  if node.k == "num" and node.unit != nil and any(node.unit, term => term[1].name == name) {
    c.own_units[name] = true
  }
}

fn check_unit(c, unit, node) {
  name = unit.name
  own = unit.kind == "own"
  if any(get(c.places, name, []), p => p[1] <= node.start and node.end <= p[2]) {
    meant = with_the_variable(c.src[node.start + 1..node.end], name)
    hint = nil
    if meant.text != nil {
      hint = messages.say("to calculate with the variable, write \{\}", [meant.text])
    }
    if own and (meant.divides or not has(c.own_units, name)) {
      problem = add_problem(c, "error", "unit",
        messages.say("'\{\}' is a variable of this program, so it cannot be a unit", [name]),
        hint, node.start, node.end)
      if meant.text != nil {
        push(problem.fixes, {start: node.start, end: node.end, text: meant.text})
      }
      return nil
    }
    if not own and meant.divides {
      add_problem(c, "warning", "unit",
        messages.say("'\{\}' is the unit here, not the variable", [name]),
        hint, node.start, node.end)
    }
  }
  if not own or len(name) == 1 or has(c.unknown_units, name) {
    return nil
  }
  known = units.in_other_case(name)
  if known != nil {
    c.unknown_units[name] = true
    add_problem(c, "warning", "unit",
      messages.say("'\{\}' is not a unit that Osumium knows", [name]),
      messages.say("did you mean '\{\}'?", [known]), node.start, node.end)
  }
}

# How an amount is written if a name in it is meant to be the variable:
# 1000円 / 人数 for 1000円/人数, and 2 * x for 2x; and whether the name stands
# after / or *.
fn with_the_variable(text, name) {
  size = len(name)
  at = 1
  while at + size - 1 <= len(text) {
    if text[at..at + size - 1] != name {
      at += 1
    } else {
      rest = text[at..len(text)]
      amount = text[1..at - 1]
      sign = "*"
      if ends_with(amount, "/") {
        sign = "/"
      }
      if sign == "/" or ends_with(amount, "*") or ends_with(amount, "·") {
        return {divides: true, text: text[1..at - 2] + " " + sign + " " + rest}
      }
      amount = trim(amount)
      if amount != "" and all(chars(amount), c => c >= "0" and c <= "9" or c == "." or c == "_") {
        return {divides: false, text: amount + " * " + rest}
      }
      at += size
    }
  }
  return {divides: false, text: nil}
}

# 100%, 10割.
fn is_everything(node) {
  if node.k == "percent" {
    return node.a.k == "num" and node.a.unit == nil and value_of(node.a) == 100
  }
  if node.k != "num" or node.unit == nil {
    return false
  }
  first = node.unit[1]
  return first[1].kind == "part" and value_of(node) * first[1].scale == 1
}

fn value_of(node) {
  return parser.number_of(node.text) * node.number
}

# ------------------------------------------------------------------- names

fn check_node(c, node) {
  k = node.k
  if check_elsewhere(c, node) {
    return nil
  }
  if k == "for" and node.b != nil and
      (node.iter.k == "method" and len(node.iter.args) == 0 or node.iter.k == "call") {
    c.over_pairs[str(node.iter.end)] = node.a + ", " + node.b
  }
  if k == "for" and node.iter.k == "call" and node.iter.f.k == "name" and not has(c, "inputs") {
    check_loop(c, node, node.iter.f.name)
  }
  if k == "index" or k == "method" {
    check_rows(c, node)
  }
  if k == "index" and positions.whole(c.src, node.b) == 0 and not is_map(c, node.a) {
    problem = add_problem(c, "error", "index", messages.say("positions start at 1 (there is no [0])"),
      messages.say("the first item is [1] and the last is [-1]"), node.b.start, node.b.end)
    problem.fixes = positions.beside(c.src, c.tree, node.a)
  }
  if k == "call" and node.f.k == "name" or k == "method" {
    check_call(c, node)
  }
  if k != "name" and k != "method" and k != "field" {
    return nil
  }
  name = node.name
  of_something = k != "name"
  if of_something and check_path(c, node) {
    return nil
  }
  if of_something and has(c.members, name) {
    return nil
  }
  reading = nil
  if of_something or has(node, "called") {
    reading = reading_of(c, name)
  }
  if k == "method" or has(node, "called") {
    english = called_function(c, name, reading)
  } else {
    english = function_of(c, name, reading)
  }
  if english != nil {
    permission = permissions.needed_by(english)
    if get(node, "is_open", false) {
      c.used[permission] = true
    } else if permission != "" and not get(node, "needs_none", false) {
      use_permission(c, name, permission, node)
    }
    return nil
  }
  if k == "method" and reading == nil and not has(c.names, name) {
    unknown_method(c, node)
  }
  if of_something or reading != nil or has(c.names, name) or languages.is_constant(name) {
    return nil
  }
  if node.end <= c.covered or has(c.known_calls, str(node.start)) {
    # A part of the name in the last problem: デ－タ
    return nil
  }
  if has(c, "inputs") and has(c.later, str(node.start)) {
    return nil
  }
  known = get(c.reported, "name:" + name)
  if known == nil {
    c.reported["name:" + name] = unknown_name(c, name, node)
  } else if known.text != nil {
    push(known.problem.fixes, {start: node.start, end: node.end, text: known.text})
  }
}

# let x = 1 and later x = 2: elsewhere let starts what can change. Looks only at
# names that get their value in one place, besides such changes.
fn check_constants(c) {
  found = {given: {}, changes: [], functions: []}
  tree.walk(c.tree, node => note_given(found, node))
  for node in found.changes {
    name = node.target.name
    places = get(found.given, name, [])
    if len(places) == 1 and places[1].k == "let" and places[1].constant and places[1].start < node.start and
        node.end <= end_of_names(found, places[1]) {
      word = places[1].start
      problem = add_problem(c, "error", "name",
        messages.say(messages.for_constants(), [name, languages.spelled("let")]),
        messages.say("declare it with \{\} \{\} = … to allow changes", [languages.spelled("var"), name]),
        node.target.start, node.target.end)
      i = index_of(c.toks.starts, word)
      if i != nil {
        problem.fixes = [{start: word, end: c.toks.ends[i], text: languages.spelled("var")}]
      }
    }
  }
}

# Where the function (or the file) ends that a name of this place belongs to.
fn end_of_names(found, node) {
  end = nil
  # The functions inside come after those around them.
  for f in found.functions {
    if f.start <= node.start and node.end <= f.end {
      end = f.end
    }
  }
  if end == nil {
    return max(map(found.changes, change => change.end))
  }
  return end
}

fn note_given(found, node) {
  k = node.k
  names_here = tree.names_of(node)
  if k == "assign" {
    names_here = []
    if node.target.k == "name" {
      push(found.changes, node)
    }
  }
  for f in tree.functions_of(node) {
    # The names of a block after a call belong to where it is written.
    if not get(f, "block", false) {
      push(found.functions, f)
    }
    names_here = names_here + f.params
  }
  for name in names_here {
    found.given[name] = get(found.given, name, []) + [node]
  }
}

# Osumium's own functions take no arguments by name, but for how the things of a
# window look: sorted(xs, reverse: true) is sorted(xs, "desc").
fn check_named(c, node) {
  if node.k == "call" {
    called = node.f.name
  } else {
    called = node.name
  }
  english = called_function(c, called, reading_of(c, called))
  if english == nil or english in designs.THINGS + ["window", "design"] or
      node.k == "method" and has(c.members, called) {
    return nil
  }
  given = filter(node.args, arg => arg.k == "named")
  for i, arg in given {
    value = c.src[arg.a.start + 1..arg.a.end]
    found = habits.without_name(english, arg.name, value, c.src[node.start + 1..node.end])
    if found == nil and len(given) == 1 {
      found = {text: value, fixes: [value]}
    }
    problem = add_problem(c, "error", "type",
      messages.say("\{\} does not take arguments by name (\{\}: …)", [called, arg.name]),
      messages.say("give them in order, without names"), arg.start, arg.end)
    if found != nil and len(found.fixes) > 0 {
      start = arg.start
      if found.text == "" {
        # The comma goes too.
        while start > 0 and c.src[start] in [",", " ", "\n"] {
          start -= 1
        }
      }
      problem.fixes = map(found.fixes, one => ({start: start, end: arg.end, text: one}))
    }
  }
}

# Whether a value is surely a map.
fn is_map(c, node) {
  if node.k == "name" {
    return has(c.maps, node.name)
  }
  if node.k in ["call", "method"] {
    english = meaning_of(c, node)
    if english in ["sorted", "filter", "map", "copy", "first", "last"] {
      if node.k == "method" {
        return is_map(c, node.a)
      }
      return len(node.args) > 0 and is_map(c, node.args[1])
    }
    return english == "group"
  }
  return node.k == "map"
}

# What other languages and spreadsheets write in another way. Tells whether
# there was something.
fn check_elsewhere(c, node) {
  if has(c, "inputs") or has(c.answered, str(node.end)) {
    return false
  }
  found = elsewhere.answer(c.asks, node)
  if found == nil {
    return false
  }
  message = found.message
  if message == nil {
    if node.k == "call" {
      name = node.f.name
    } else if node.k == "expr" {
      name = node.e.name
      c.answered[str(node.e.end)] = true
    } else {
      name = node.name
    }
    message = messages.say("'\{\}' is never defined", [name])
  }
  kind = "type"
  if found.message == nil {
    kind = "name"
  }
  hint = get(found, "hint")
  if hint == nil {
    hint = habits.written_so(get(found, "shown", found.text))
  }
  if found.sure {
    problem = add_problem(c, "error", kind, message, hint, found.start, found.end)
    problem.fixes = [{start: found.start, end: found.end, text: found.text}] + get(found, "more", [])
  } else {
    problem = add_problem(c, "error", kind, message, hint, found.start, found.end)
  }
  if node.k == "method" and node.a.k == "name" and node.a.name in habits.NUMBERS {
    c.reported["name:" + node.a.name] = {problem: problem, text: nil}
  }
  if has(found, "answers") {
    c.answered[str(found.answers)] = true
  }
  if node.k == "call" and node.f.k == "name" {
    c.known_calls[str(node.f.start)] = true
  }
  return true
}

# Adds a problem with something that is written another way in Osumium, and that
# way as its hint and its fix.
fn add_other_way(c, kind, message, text, start, end) {
  problem = add_problem(c, "error", kind, message, habits.written_so(text), start, end)
  problem.fixes = [{start: start, end: end, text: text}]
}

# The function that a call means, by its English name, or nil.
fn meaning_of(c, node) {
  if node.k == "call" {
    if node.f.k != "name" {
      return nil
    }
    return called_function(c, node.f.name, reading_of(c, node.f.name))
  }
  if has(c.members, node.name) {
    return nil
  }
  return called_function(c, node.name, reading_of(c, node.name))
}

# replace(format(x, 2), ".", ","), for 1.234,50: the thousands have commas
# already. The same with "{format(x, 2)} €".
fn check_decimals(c, node) {
  if meaning_of(c, node) != "replace" {
    return nil
  }
  given = node.args
  if node.k == "method" {
    given = [node.a] + given
  }
  if len(given) != 3 or given[2].k != "text" or given[2].v != "." or given[3].k != "text" or
      given[3].v != "," {
    return nil
  }
  shown = [given[1]]
  if given[1].k == "interp" {
    shown = map(filter(given[1].parts, part => has(part, "code")), part => part.code)
  }
  calls = filter(shown, e => e.k in ["call", "method"] and meaning_of(c, e) == "format" and
    e.args != [] and e.args[-1].k == "num")
  if len(calls) == 0 {
    return nil
  }
  # The sign goes before the last bracket of each.
  text = c.src[given[1].start + 1..given[1].end]
  for e in reverse(calls) {
    at = e.end - given[1].start - 1
    text = text[1..at] + ", \",\"" + text[at + 1..len(text)]
  }
  add_other_way(c, "value",
    messages.say("\{\} has commas between the thousands already, so this would make \{\} of it",
      ["1,234.50", "1,234,50"]), text, node.start, node.end)
}

# The name of a column in the place of a function: sum(rows, "price") is
# sum(rows.price), and group(rows, "shop") is group(rows, row => row.shop).
fn check_column(c, node) {
  english = meaning_of(c, node)
  if english == nil or not (english in habits.TAKES_COLUMN) {
    return nil
  }
  items = node.args
  if node.k == "method" {
    items = [node.a] + items
  }
  if len(items) < 2 or items[2].k != "text" or not may_have_columns(items[1]) or
      english in ["sort", "sorted"] and habits.is_order(items[2].v) {
    return nil
  }
  key = items[2]
  message = no_function(english)
  if english in ["sum", "avg", "map"] and len(items) == 2 and
      items[1].k in ["name", "field", "call", "method", "index"] {
    text = habits.column_of(c.src[items[1].start + 1..items[1].end], key.v)
    if english != "map" {
      if node.k == "call" {
        text = node.f.name + "(" + text + ")"
      } else {
        text = node.name + "(" + text + ")"
      }
    }
    add_other_way(c, "type", message, text, node.start, node.end)
    return nil
  }
  row = habits.free_row(c.src)
  add_other_way(c, "type", message, row + " => " + habits.column_of(row, key.v), key.start, key.end)
}

# Whether a value may be a list of maps, as far as one can see. sum("a", "b")
# and sorted([3, 1], "up") are told what they need when they run.
fn may_have_columns(node) {
  if node.k == "list" {
    return len(node.items) > 0 and node.items[1].k == "map"
  }
  return node.k in ["name", "field", "call", "method", "index"]
}

fn no_function(english) {
  return messages.say("argument \{\} of \{\} must be \{\} (got \{\})",
    ["2", languages.named(english), messages.say("a function"), messages.say("string")])
}

# df.groupby("shop")["price"].sum(), and df[df.price > 5], as in pandas.
fn check_rows(c, node) {
  if node.k == "index" {
    if node.a.k != "name" or not (node.b.k in ["cmp", "and", "or", "not"]) {
      return nil
    }
    row = habits.free_row(c.src)
    condition = ""
    at = node.b.start
    found = false
    tree.walk([node.b], e => {
      if e.k == "name" and e.name == node.a.name {
        condition += c.src[at + 1..e.start] + row
        at = e.end
        found = true
      }
    })
    if found {
      condition += c.src[at + 1..node.b.end]
      text = languages.named("filter") + "(" + node.a.name + ", " + row + " => " + condition + ")"
      add_other_way(c, "type", messages.say("positions must be whole numbers (not \{\})",
        [c.src[node.b.start + 1..node.b.end]]), text, node.start, node.end)
    }
    return nil
  }
  if node.k != "method" or len(node.args) > 0 or node.a.k != "index" or node.a.b.k != "text" {
    return nil
  }
  grouped = node.a.a
  if grouped.k != "method" or len(grouped.args) != 1 or grouped.args[1].k != "text" or
      meaning_of(c, grouped) != "group" {
    return nil
  }
  english = meaning_of(c, node)
  if english in ["sum", "avg", "min", "max", "len"] {
    row = habits.free_row(c.src)
    together = get(habits.MANY, languages.NOW.writer, "rows")
    text = languages.named("group") + "(" + c.src[grouped.a.start + 1..grouped.a.end] + ", " + row + " => " +
      habits.column_of(row, grouped.args[1].v) + ", " + together + " => " + languages.named(english) + "(" +
      habits.column_of(together, node.a.b.v) + "))"
    add_other_way(c, "type", no_function("group"), text, node.start, node.end)
    c.answered[str(grouped.end)] = true
  }
}

# Loops whose numbers are positions, which are counted from 0 elsewhere:
# for i in range(len(xs)), and for i, x in enumerate(xs)
fn check_loop(c, node, name) {
  if has(c.names, name) or languages.canonical(name) != nil or any(node.iter.args, e => e.k == "named") {
    return nil
  }
  given = map(node.iter.args, e => c.src[e.start + 1..e.end])
  if name == "enumerate" and node.b != nil and len(given) == 1 {
    items = given[1]
    hint = habits.written_so(habits.loop_head(node.a + ", " + node.b, items) + " \{ … \}")
  } else if name in habits.RANGES and node.b == nil and len(given) in 1..3 and
      (any(given, habits.is_length) or positions.is_position(node.body, node.a)) {
    items = habits.for_positions(given)
    if items == nil {
      return nil
    }
    hint = messages.say("positions start at 1, and the last one belongs to it: \{\}",
      [habits.loop_head(node.a, items) + " \{ … \}"])
  } else {
    return nil
  }
  changes = positions.uses(c.src, node.body, node.a)
  if changes == nil {
    return nil
  }
  problem = add_problem(c, "error", "name", messages.say("'\{\}' is never defined", [name]), hint,
    node.iter.start, node.iter.end)
  problem.fixes = [{start: node.iter.start, end: node.iter.end, text: items}] + changes
  c.known_calls[str(node.iter.start)] = true
}

# Calls that are written another way elsewhere, where the change is sure.
fn check_call(c, node) {
  if any(node.args, arg => arg.k == "named") {
    check_named(c, node)
  }
  if not has(c.answered, str(node.end)) {
    check_column(c, node)
  }
  check_decimals(c, node)
  if node.k == "method" {
    # ", ".join(names)
    if node.a.k == "text" and len(node.args) == 1 and node.args[1].k != "named" and
        function_of(c, node.name, reading_of(c, node.name)) == "join" {
      list = node.args[1]
      text = node.name + "(" + c.src[list.start + 1..list.end] + ", " +
        c.src[node.a.start + 1..node.a.end] + ")"
      problem = add_problem(c, "error", "type",
        messages.say("argument \{\} of \{\} must be \{\} (got \{\})",
          ["1", node.name, messages.say("a list"), messages.say("string")]),
        habits.written_so(text), node.start, node.end)
      problem.fixes = [{start: node.start, end: node.end, text: text}]
    }
    return nil
  }
  name = node.f.name
  if not has(c.names, name) and len(node.args) == 2 and node.args[2].k == "text" and
      not (node.args[1].k in ["list", "map", "text", "date"]) and languages.canonical(name) == "format" {
    # format(x, ".2f")
    value = node.args[1]
    text = habits.format_with(c.src[value.start + 1..value.end], node.args[2].v)
    if text != nil {
      problem = add_problem(c, "error", "value", messages.say("a \{\} cannot be written in this form",
        [messages.say("number")]), habits.written_so(text), node.start, node.end)
      problem.fixes = [{start: node.start, end: node.end, text: text}]
    }
    return nil
  }
  if has(c.names, name) or languages.canonical(name) != nil {
    return nil
  }
  if has(c.known_calls, str(node.f.start)) {
    return nil
  }
  if name in habits.RANGES and all(node.args, e => e.k != "named") and len(node.args) in 1..3 {
    # range(1, 11)
    meant = habits.for_range(map(node.args, e => c.src[e.start + 1..e.end]))
    problem = add_problem(c, "error", "name", messages.say("'\{\}' is never defined", [name]),
      meant.hint, node.start, node.end)
    if meant.text != nil {
      text = meant.text
      if node.end < len(c.src) and c.src[node.end + 1] in ["[", "."] {
        text = "(" + text + ")"
      }
      problem.fixes = [{start: node.start, end: node.end, text: text}]
    }
    c.known_calls[str(node.f.start)] = true
    return nil
  }
  if name == "enumerate" and len(node.args) == 2 and has(c.over_pairs, str(node.end)) and
      replace(c.src[node.args[2].start + 1..node.args[2].end], " ", "") in ["1", "start:1"] {
    # for i, x in enumerate(xs, 1)
    text = c.src[node.args[1].start + 1..node.args[1].end]
    problem = add_problem(c, "error", "name", messages.say("'\{\}' is never defined", [name]),
      habits.written_so(habits.loop_head(c.over_pairs[str(node.end)], text)), node.start, node.end)
    problem.fixes = [{start: node.start, end: node.end, text: text}]
    c.known_calls[str(node.f.start)] = true
    return nil
  }
  if len(node.args) != 1 {
    return nil
  }
  given = node.args[1]
  text = nil
  if name in habits.WHOLE and (given.k == "text" or given.k == "call" and given.f.k == "name" and
      function_of(c, given.f.name, reading_of(c, given.f.name)) == "input") {
    # int(input("How many? "))
    text = languages.named("num")
    hint = habits.meant(text)
    end = node.f.end
  } else if name == "del" and given.k == "index" {
    # del prices["apple"]
    text = languages.named("remove") + "(" + c.src[given.a.start + 1..given.a.end] + ", " +
      c.src[given.b.start + 1..given.b.end] + ")"
    hint = habits.written_so(text)
    end = node.end
  }
  if text != nil {
    problem = add_problem(c, "error", "name", messages.say("'\{\}' is never defined", [name]),
      hint, node.start, end)
    problem.fixes = [{start: node.start, end: end, text: text}]
    c.known_calls[str(node.f.start)] = true
  }
}

# Math.max(1, 2) and console.log("Hi"): tells whether a name with points in it
# is one that Osumium has in another way.
fn check_path(c, node) {
  first = node.a
  while first.k == "field" {
    first = first.a
  }
  if first.k != "name" or has(c.names, first.name) or first.name in c.modules {
    return false
  }
  end = end_of_member(c, node)
  path = c.src[node.start + 1..end]
  meant = habits.for_path(path)
  if meant == nil {
    return false
  }
  problem = add_problem(c, "error", "name", messages.say("'\{\}' is never defined", [path]),
    meant.hint, node.start, end)
  problem.fixes = [{start: node.start, end: end, text: meant.text}]
  # One word about Math is enough.
  c.reported["name:" + first.name] = {problem: problem, text: nil}
  return true
}

# Where the name after the point of x.name ends.
fn end_of_member(c, node) {
  at = node.a.end
  while c.src[at + 1] in [" ", "\n", ".", "\t"] {
    at += 1
  }
  return lexer.end_of_name(c.src, at)
}

# An argument as {name, text}, with the name nil for one that has none.
fn argument_of(c, arg) {
  if arg.k == "named" {
    return {name: arg.name, text: c.src[arg.a.start + 1..arg.a.end]}
  }
  return {name: nil, text: c.src[arg.start + 1..arg.end]}
}

# x.items(): nothing has this name. What the program imports might have it, and
# maps whose keys are only known when it runs.
fn unknown_method(c, node) {
  if has(c, "inputs") or len(c.modules) > 0 or not c.all_keys or has(c.answered, str(node.end)) {
    return nil
  }
  end = end_of_member(c, node)
  start = end - len(node.name)
  fixes = []
  hint = nil
  habit = habits.for_name(node.name, true)
  wide = nil
  if node.k == "method" {
    wide = habits.with_width(node.name, c.src[node.a.start + 1..node.a.end],
      map(node.args, arg => c.src[arg.start + 1..arg.end]))
    if node.name in ["to_csv", "toCSV"] {
      wide = habits.to_csv(c.src[node.a.start + 1..node.a.end], map(node.args, arg => argument_of(c, arg)),
        c.src[end + 1..node.end])
    }
  }
  if node.k == "method" and len(node.args) == 0 and node.name in days.PARTS {
    # d.year(), and d.weekday(), which is a number elsewhere.
    hint = habits.written_so(c.src[node.a.start + 1..node.a.end] + "." + node.name)
    if node.name != "weekday" {
      fixes = [{start: end, end: node.end, text: ""}]
    }
  } else if node.k == "method" and has(habits.FIRST_OR_LAST, node.name) and len(node.args) < 2 {
    # df.head(3), and df.head(), which is 5 in pandas
    text = languages.named(habits.FIRST_OR_LAST[node.name]) + "(5)"
    if len(node.args) == 1 {
      text = languages.named(habits.FIRST_OR_LAST[node.name]) + c.src[end + 1..node.end]
    }
    hint = habits.written_so(c.src[node.a.start + 1..start] + text)
    fixes = [{start: start, end: node.end, text: text}]
  } else if wide != nil {
    hint = habits.written_so(wide)
    fixes = [{start: node.start, end: node.end, text: wide}]
  } else if habit != nil {
    hint = habit.hint
    if node.k == "method" and len(node.args) == 0 and has(habits.AS_FIELD, node.name) {
      fixes = [{start: start, end: node.end, text: habits.AS_FIELD[node.name]}]
    }
    if has(c.over_pairs, str(node.end)) and node.name in ["items", "entries", "iteritems"] {
      hint = habits.written_so(
        habits.loop_head(c.over_pairs[str(node.end)], c.src[node.a.start + 1..node.a.end]))
      fixes = [{start: node.a.end, end: node.end, text: ""}]
    }
  } else if node.a.k == "name" and node.a.name in habits.MODULES and not has(c.names, node.a.name) {
    # os.getcwd(): not one of the functions of Osumium under another name.
    hint = nil
  } else {
    meant = spelling.closest_name(node.name, c.known, keys(c.members) + keys(c.names))
    if meant != nil {
      hint = messages.say("did you mean '\{\}'?", [meant])
      if c.src[start + 1..end] == node.name {
        fixes = [{start: start, end: end, text: meant}]
      }
    }
  }
  problem = add_problem(c, "error", "name",
    messages.say("there is no function named '\{\}'", [node.name]), hint, node.start, end)
  problem.fixes = fixes
}

# The names of colors: color("green"), color(["green", "red"]).
fn check_colors(c, node) {
  if node.k != "call" or node.f.k != "name" or len(node.args) == 0 {
    return nil
  }
  if function_of(c, node.f.name, reading_of(c, node.f.name)) != "color" {
    return nil
  }
  named = [node.args[1]]
  if named[1].k == "list" {
    named = named[1].items
  }
  for e in named {
    if e.k == "text" and tones.find(e.v) == nil {
      unknown_color(c, e)
    }
  }
}

# How a window, or something in it, should look: heading("Menu", size: 34).
fn check_design(c, node) {
  if node.k != "call" or node.f.k != "name" {
    return nil
  }
  thing = function_of(c, node.f.name, reading_of(c, node.f.name))
  if not (thing in designs.THINGS) and not (thing in ["window", "design"]) {
    return nil
  }
  for e in node.args {
    if e.k == "named" {
      property = designs.property(e.name)
      if property == nil or not designing.fits(property, thing) {
        unknown_property(c, e, property, thing)
      } else {
        check_value(c, e, property)
      }
    }
  }
}

fn unknown_property(c, e, property, thing) {
  offered = []
  for name in designs.names_in("en") {
    if designing.fits(name, thing) {
      push(offered, designs.name_for(name, languages.NOW.writer))
    }
  }
  meant = nil
  if property == nil {
    meant = spelling.closest(lower(e.name), offered)
    if meant == nil {
      meant = spelling.closest(lower(e.name), keys(designs.KNOWN))
    }
    hint = messages.say("these can be used: \{\}", [messages.listed(offered)])
  } else {
    hint = messages.say("only these have it: \{\}",
      [messages.listed(map(designs.ONLY[property], languages.named))])
  }
  if meant != nil {
    hint = messages.say("did you mean '\{\}'?", [meant])
  }
  problem = add_problem(c, "error", "name",
    messages.say("\{\} has nothing that is called '\{\}'", [languages.named(thing), e.name]),
    hint, e.start, lexer.end_of_name(c.src, e.start))
  if meant != nil {
    push(problem.fixes, {start: problem.start, end: problem.end, text: meant})
  }
}

# A text as the value of a property has to be a word that it has.
fn check_value(c, e, property) {
  takes = designs.takes(property)
  values = [e.a]
  if e.a.k == "list" {
    values = e.a.items
  }
  for v in values {
    if v.k != "text" {
      continue
    }
    if designing.words_for(property) == "color" {
      if tones.find(v.v) == nil and (takes != "ground" or designs.meant("ground", v.v) == nil) {
        unknown_color(c, v)
      }
    } else if takes in ["align", "theme"] {
      if designs.meant(takes, v.v) == nil {
        unknown_word(c, e, v, takes)
      }
    } else if not (takes in ["font", "text"]) {
      what = "a number"
      if takes in ["switch", "weight"] {
        what = "true or false"
      }
      add_problem(c, "error", "type", messages.say("'\{\}' must be \{\} (got \{\})",
        [e.name, messages.say(what), messages.say("string")]), nil, v.start, v.end)
    }
  }
}

fn unknown_word(c, e, v, takes) {
  offered = designs.words_in(takes, languages.NOW.writer)
  meant = spelling.closest(lower(v.v), offered)
  hint = messages.say("these can be used: \{\}", [messages.listed(offered)])
  if meant != nil {
    hint = messages.say("did you mean '\{\}'?", [meant])
  }
  problem = add_problem(c, "error", "name",
    messages.say("'\{\}' cannot be '\{\}'", [e.name, v.v]), hint, v.start, v.end)
  if meant != nil and v.end - v.start == len(v.v) + 2 {
    push(problem.fixes, {start: v.start + 1, end: v.end - 1, text: meant})
  }
}

fn unknown_color(c, e) {
  # Those that are offered in the language of the program come first.
  offered = tones.names_in(languages.NOW.writer)
  meant = spelling.closest(lower(e.v), offered)
  if meant == nil {
    meant = spelling.closest(lower(e.v), tones.names_of(nil))
  }
  hint = messages.say("the colors are \{\}; any other is written like #1a7f5c",
    [messages.listed(offered)])
  if meant != nil {
    hint = messages.say("did you mean '\{\}'?", [meant])
  }
  problem = add_problem(c, "error", "name", messages.say("there is no color '\{\}'", [e.v]),
    hint, e.start, e.end)
  if meant != nil and e.end - e.start == len(e.v) + 2 {
    push(problem.fixes, {start: e.start + 1, end: e.end - 1, text: meant})
  }
}

# The problem with a name that is never defined, and what to write in its
# place, if that is clear.
fn unknown_name(c, name, node) {
  offered = keys(c.names) + c.known
  # A name that looks the same, but has other letters.
  same = alike.among(name, offered)
  # デ－タ: a stroke that was typed as a minus.
  end = node.end
  if same == nil and node.start < len(c.src) and lexer.is_katakana(c.src[node.end]) {
    whole = lexer.with_strokes(c.src, node.start)
    if whole.name != name and whole.name in offered {
      same = whole.name
      end = whole.end
      c.covered = end
    }
  }
  meant = kana.word_read(name, offered)
  is_read = meant != nil
  if not is_read {
    close = c.known
    if not has(node, "called") {
      close = close + map(["true", "false", "nil"], languages.spelled)
    }
    meant = spelling.closest_name(name, close, keys(c.names))
  }
  # Functions that few programs use have to be closer.
  rare = spelling.closest(name, MATRIX_FUNCTIONS)
  if not is_read and rare != nil and rare[1] == name[1] {
    away = spelling.distance(name, rare)
    if away * 3 <= len(name) and (meant == nil or away < spelling.distance(name, meant)) {
      meant = rare
    }
  }
  hint = nil
  text = nil
  # もしx: a keyword and a name that have run together.
  keyword = keyword_before(name)
  rest = nil
  if keyword != nil {
    rest = name[len(keyword) + 1..len(name)]
  }
  habit = habits.for_name(name, has(node, "called"))
  if same != nil {
    hint = alike.meant(name, same)
    text = same
  } else if habit != nil {
    hint = habit.hint
    text = habit.text
  } else if has(c.fields, name) {
    hint = messages.say("to use the field of the object, write \{\}.\{\}",
      [languages.spelled("self"), name])
  } else if units.is_known(name) {
    hint = messages.say(
      "to use it as a unit, write it right after a number (e.g. 5 \{0\}, €1.65/\{0\})", [name]
    )
  } else if len(c.modules) > 0 and (meant == nil or not has(c.names, meant)) {
    hint = messages.say("if it comes from an imported file, write \{\}.\{\}",
      [c.modules[1], name])
  } else if keyword != nil and (meant == nil or is_known(c, rest)) {
    hint = messages.say("maybe a space is missing between '\{\}' and '\{\}'",
      [keyword, rest])
    text = keyword + " " + rest
  } else if meant != nil {
    hint = messages.say("did you mean '\{\}'?", [meant])
    text = meant
  }
  message = messages.say("'\{\}' is never defined", [name])
  if has(c, "inputs") {
    message = messages.say("'\{\}' is not defined", [name])
    if hint == nil {
      hint = messages.say("give it a value first (e.g. \{\} = 0)", [name])
    }
  }
  problem = add_problem(c, "error", "name", message, hint, node.start, end)
  if text == "" {
    push(problem.fixes, habits.whole_line(c.src, node.start, end))
  } else if text != nil {
    push(problem.fixes, {start: node.start, end: end, text: text})
  }
  return {problem: problem, text: text}
}

fn is_known(c, word) {
  if has(c.names, word) or languages.canonical(word) != nil {
    return true
  }
  # A number: 5, 1e5.
  word = lower(word)
  parts = split(word, "e")
  return word in ["inf", "infinity", "nan"] or (len(parts) <= 2 and all(parts, is_digits))
}

fn is_digits(text) {
  return text != "" and all(chars(text), c => c >= "0" and c <= "9")
}

# The longest keyword of any language that a word starts with; nil when there
# is none. One that has only English letters, or a single one, is no sign that
# a space is missing.
fn keyword_before(word) {
  found = nil
  for row in words.KEYWORDS {
    for spellings in row {
      for keyword in spellings {
        if len(keyword) >= 2 and len(keyword) < len(word) and starts_with(word, keyword) {
          if found == nil or len(keyword) > len(found) {
            if any(chars(keyword), ch => code_point(ch) > 127) {
              found = keyword
            }
          }
        }
      }
    }
  }
  return found
}
