# Slips: what runs, but hardly as somebody meant it. A line that does nothing
# with its value, a change that a window undoes when it is drawn again, a value
# with the name of a function, and words that nobody can read.

import "languages"
import "messages"
import "../runtime/designs"
import "../runtime/tones"
import "tree"

# What a window shows to be filled in: changing it is up to the person.
let FIELDS = ["input", "slider", "select", "checkbox"]
# The blocks that run when something happens, not when the window is drawn.
let EVENTS = ["button", "timer"]
# The things in a window that are filled with a color of their own.
let FILLED = ["button", "show_big"]
# What is behind the words of a window that says nothing about it, by day and
# by night: the sheets on which they are hardest to read (see --sheet in
# ../runtime/page/devices.css).
let SHEETS = ["#f3edf7", "#343437"]
# How much words have to stand out: 3 times for large ones.
let READABLE = 3
# The statements that can go on in the next line.
let OPEN_ENDED = ["let", "assign", "expr", "return", "expect", "throw"]
# A longer text is not repeated in a hint.
let LONGEST = 50

# The slips of a program: [{about, message, hint, start, end, fixes}, …].
# `meant` gives the English name of the built-in function that a name stands
# for, or nil.
fn slips_in(src, program, meant) {
  s = {src: src, meant: meant, functions: {}, told: {}, found: []}
  for node in program {
    if node.k == "fn" {
      s.functions[node.name] = node
    } else if node.k == "import" {
      s.functions[tree.import_name(node)] = node
    }
  }
  look_at_values(s, program, false)
  tree.walk(program, node => look_inside(s, node))
  if len(s.functions) > 0 {
    look_at_names(s, program, s.functions)
  }
  return s.found
}

fn look_inside(s, node) {
  for f in tree.functions_of(node) {
    look_at_values(s, f.body, true)
  }
  if node.k == "match" {
    for arm in node.arms {
      look_at_values(s, arm.body, true)
    }
  } else if get(node, "gives", false) {
    look_at_values(s, node.then, true)
    look_at_values(s, tree.some(node.els), true)
  } else if function_in(s, node) == "window" {
    look_at_window(s, node)
    look_at_words(s, node, map(SHEETS, tones.find))
  }
}

fn slip(s, about, node, message, hint, fixes) {
  push(s.found, {
    about: about, message: message, hint: hint, start: node.start, end: node.end, fixes: fixes
  })
}

# A part of the program as it is written, if it is short.
fn written(s, node) {
  text = s.src[node.start + 1..node.end]
  if len(text) > LONGEST or contains(text, "\n") {
    return "…"
  }
  return text
}

# ----------------------------------------------------- values without a use

# Looks for lines that only calculate something. `kept` tells whether the last
# value of these statements is the value of a function.
fn look_at_values(s, nodes, kept) {
  for i, node in nodes {
    last = kept and i == len(nodes)
    k = node.k
    if k == "expr" {
      if not last and is_idle(node.e) {
        before = nil
        if i > 1 and nodes[i - 1].k in OPEN_ENDED {
          before = nodes[i - 1]
        }
        note_idle(s, node.e, before)
      }
    } else if k == "if" {
      look_at_values(s, node.then, last)
      look_at_values(s, tree.some(node.els), last)
    } else if k == "block" {
      look_at_values(s, node.body, last)
    } else if k in ["for", "while", "repeat", "test"] {
      look_at_values(s, node.body, false)
    } else if k == "try" {
      # What it tries may be there only to see whether it is a mistake.
      look_at_values(s, tree.some(node.handler), false)
      look_at_values(s, tree.some(node.finally), false)
    }
  }
}

# Whether an expression only has a value. One with a call can do anything, and
# x.name is a call if x has no such field.
fn is_idle(e) {
  if e.k in ["call", "method", "field", "match", "if"] {
    return false
  }
  return e.k == "lambda" or all(tree.parts_of(e), is_idle)
}

fn note_idle(s, e, before) {
  hint = messages.say("to show it, write \{\}",
    [languages.named("print") + "(" + written(s, e) + ")"])
  fixes = []
  place = e
  sign = sign_before(s, e)
  if before != nil and sign != nil {
    # total = price
    #   + shipping
    written_sign = s.src[sign]
    hint = messages.say("to go on with the line before, put the '\{\}' at its end", [written_sign])
    after = sign
    while s.src[after + 1] in [" ", "\t"] {
      after += 1
    }
    fixes = [
      {start: before.end, end: before.end, text: " " + written_sign},
      {start: sign - 1, end: after, text: ""}
    ]
    place = {start: sign - 1, end: e.end}
  } else if e.k == "cmp" and e.ops == ["=="] and e.items[1].k in ["name", "index"] {
    hint = messages.say("to give it a value, write '\{\}'", ["="])
    fixes = [{start: e.items[1].end, end: e.items[2].start, text: " = "}]
  } else if e.k == "name" and has(s.functions, e.name) {
    if all(s.functions[e.name].defaults, d => d != nil) {
      hint = messages.say("to call the function, write \{\}", [e.name + "()"])
      fixes = [{start: e.end, end: e.end, text: "()"}]
    } else {
      hint = messages.say("to call the function, write \{\}", [e.name + "(…)"])
    }
  } else if e.k == "name" {
    meant = s.meant
    if meant(e.name) != nil {
      hint = messages.say("to call the function, write \{\}", [e.name + "(…)"])
    }
  }
  slip(s, "value", place, messages.say("nothing is done with this value"), hint, fixes)
}

# Where the + or - is that a line starts with, or nil. The parser forgets a +
# in front of a value.
fn sign_before(s, e) {
  at = e.start + 1
  if not (s.src[at] in ["-", "－", "−"]) {
    at -= 1
    while at > 0 and s.src[at] in [" ", "\t"] {
      at -= 1
    }
    if at == 0 or not (s.src[at] in ["+", "＋"]) {
      return nil
    }
  }
  k = at - 1
  while k > 0 and s.src[k] in [" ", "\t", "　"] {
    k -= 1
  }
  if k == 0 or s.src[k] != "\n" {
    return nil
  }
  return at
}

# ----------------------------------------------------------------- windows

# The built-in function that a call is for, or nil.
fn function_in(s, node) {
  meant = s.meant
  if node.k == "call" and node.f.k == "name" {
    return meant(node.f.name)
  }
  if node.k == "method" {
    return meant(node.name)
  }
  return nil
}

# The statements in the block after a call; [] if it has none.
fn block_of(node) {
  if not has(node, "block") {
    return []
  }
  return filter(node.args, a => has(a, "block") and a.k == "lambda")[1].body
}

# What the block of a window gives a value to, it gives that value again each
# time the window is drawn: a button in it cannot change it.
fn look_at_window(s, window) {
  d = {set: {}, read: {}}
  draw(s, block_of(window), d)
  if len(d.set) > 0 {
    tree.walk(block_of(window), node => look_at_event(s, node, d.set, window))
  }
}

# Goes through what happens at each drawing, in order. `d.set` has the
# statements that give a value to a name that was not read before.
fn draw(s, nodes, d) {
  for node in nodes {
    if node.k == "assign" and node.target.k == "name" {
      name = node.target.name
      note_reads(s, node.value, d.read)
      if node.op == nil and not has(d.read, name) and not has(d.set, name) {
        d.set[name] = node
      }
    } else if node.k == "expr" and has(node.e, "block") and not (function_in(s, node.e) in EVENTS) {
      draw(s, block_of(node.e), d)
    } else {
      note_reads(s, node, d.read)
    }
  }
}

fn note_reads(s, node, read) {
  if node.k == "name" {
    read[node.name] = true
  }
  if not (has(node, "block") and function_in(s, node) in EVENTS) {
    for part in tree.parts_of(node) {
      note_reads(s, part, read)
    }
  }
}

# The changes in the block of a button that are lost.
fn look_at_event(s, node, set, window) {
  if not (has(node, "block") and function_in(s, node) in EVENTS) {
    return nil
  }
  changes = []
  reads = []
  tree.walk(block_of(node), part => note_change(part, set, changes, reads))
  for change in changes {
    name = change.target.name
    if not any(reads, r => r.name == name and r.start >= change.end) {
      note_lost(s, change, set[name], window)
    }
  }
}

fn note_change(node, set, changes, reads) {
  if node.k == "name" {
    push(reads, node)
  } else if node.k == "assign" and node.target.k == "name" and has(set, node.target.name) {
    push(changes, node)
  }
}

fn note_lost(s, change, first, window) {
  name = change.target.name
  hint = messages.say("put '\{\}' before the window", [written(s, first)])
  fixes = []
  if function_in(s, first.value) in FIELDS and len(first.value.args) > 0 {
    hint = messages.say("to give the field its first value again, write \{\}",
      [languages.named("reset") + "(" + written(s, first.value.args[1]) + ")"])
  } else if is_constant(first.value) and starts_line(s, first) {
    # The line moves to where the window starts.
    line = s.src[first.start + 1..first.end]
    end = first.end
    if end < len(s.src) and s.src[end + 1] == "\n" {
      end += 1
      while end < len(s.src) and s.src[end + 1] in [" ", "\t", "　"] {
        end += 1
      }
    }
    fixes = [
      {start: window.start, end: window.start, text: line + "\n" + indent_of(s, window)},
      {start: first.start, end: end, text: ""}
    ]
  }
  slip(s, "value", change,
    messages.say("this change to '\{\}' is lost: the window sets it again each time", [name]),
    hint, fixes)
}

# Whether a value is the same wherever it is written.
fn is_constant(e) {
  return not (e.k in ["name", "call", "method", "field", "match", "if", "lambda", "self"]) and
    all(tree.parts_of(e), is_constant)
}

fn starts_line(s, node) {
  k = node.start
  while k > 0 and s.src[k] in [" ", "\t", "　"] {
    k -= 1
  }
  return k == 0 or s.src[k] == "\n"
}

# The spaces that the line of a node starts with.
fn indent_of(s, node) {
  k = node.start
  while k > 0 and s.src[k] != "\n" {
    k -= 1
  }
  from = k + 1
  while s.src[k + 1] in [" ", "\t", "　"] {
    k += 1
  }
  return s.src[from..k]
}

# ------------------------------------------------- functions that are replaced

# x = … gives x of the program another value, wherever it stands. That is a
# slip when x is one of its functions. `functions` are those that are not
# hidden by a name of the function around.
fn look_at_names(s, nodes, functions) {
  for node in nodes {
    if node.k == "assign" and node.target.k == "name" {
      name = node.target.name
      if has(functions, name) and not has(s.told, name) {
        s.told[name] = true
        message = messages.say("this replaces the function '\{\}'", [name])
        if functions[name].k == "import" {
          message = messages.say("this replaces the imported file '\{\}'", [name])
        }
        slip(s, "name", node.target, message, messages.say("choose another name for the value"), [])
      }
    }
    inner = tree.functions_of(node)
    if len(inner) == 0 or has(node, "block") {
      look_at_names(s, tree.parts_of(node), functions)
    } else {
      for f in inner {
        look_at_names(s, f.body, still_seen(f, functions))
      }
    }
  }
}

fn still_seen(f, functions) {
  hidden = {}
  tree.note_all(hidden, f.params)
  tree.walk(f.body, node => note_hidden(node, hidden))
  seen = {}
  for name, about in functions {
    if not has(hidden, name) {
      seen[name] = about
    }
  }
  return seen
}

fn note_hidden(node, hidden) {
  if node.k != "assign" {
    tree.note_all(hidden, tree.names_of(node))
  }
}

# ----------------------------------------------- words that cannot be read

# Colors that a program writes as codes are used as they are. So words that can
# be read on a bright screen may be lost on a dark one, where whoever wrote the
# program does not see it. `behind` are the colors behind the words by day and
# by night; nil when only the running program knows them.
fn look_at_words(s, node, behind) {
  thing = function_in(s, node)
  if thing != "window" and not (thing in designs.THINGS) and thing != "design" {
    for part in tree.parts_of(node) {
      look_at_words(s, part, behind)
    }
    return nil
  }
  look = look_of(node)
  here = ground_with(look, behind)
  if thing == "design" and not has(node, "block") {
    # That of a window or a card has been counted before; all buttons have one.
    if len(filter(node.args, e => e.k != "named")) > 0 and not has(look, "background") {
      here = nil
    }
  } else if thing in FILLED and not has(look, "background") {
    here = nil
  }
  if has(look, "text_color") and here != nil {
    check_words(s, look.text_color, here)
  }
  body = block_of(node)
  for one in body {
    # design(background: "#24504b") is for all that is in the same block.
    if one.k == "expr" and function_in(s, one.e) == "design" and not has(one.e, "block") {
      if len(filter(one.e.args, e => e.k != "named")) == 0 {
        here = ground_with(look_of(one.e), here)
      }
    }
  }
  for one in body {
    look_at_words(s, one, here)
  }
}

# What a call says about how something looks: {background: e, …}.
fn look_of(node) {
  look = {}
  for e in node.args {
    if e.k == "named" and designs.property(e.name) != nil {
      look[designs.property(e.name)] = e.a
    }
  }
  return look
}

fn ground_with(look, behind) {
  if has(look, "theme") and behind != nil {
    if look.theme.k != "text" {
      return nil
    }
    theme = designs.meant("theme", look.theme.v)
    if theme == "light" {
      behind = [behind[1], behind[1]]
    } else if theme == "dark" {
      behind = [behind[2], behind[2]]
    }
  }
  if not has(look, "background") {
    return behind
  }
  codes = [look.background]
  if codes[1].k == "list" {
    codes = codes[1].items
  }
  if codes[1].k == "text" and designs.meant("ground", codes[1].v) != nil {
    return behind
  }
  if len(codes) == 0 or any(codes, e => not is_code(e)) {
    return nil
  }
  lab = tones.ground_of(map(codes, e => tones.digits_of(tones.find(e.v)))).lab
  return [lab, lab]
}

# "#1a7f5c", with nothing to see through it.
fn is_code(e) {
  return e.k == "text" and starts_with(e.v, "#") and len(e.v) in [4, 7] and tones.find(e.v) != nil
}

fn check_words(s, e, behind) {
  if not is_code(e) {
    return nil
  }
  lab = tones.find(e.v)
  poor = map(behind, one => tones.contrast(lab, one) < READABLE)
  if not poor[1] and not poor[2] {
    return nil
  }
  words = map(["background", "theme"], name => designs.name_for(name, languages.NOW.writer))
  hint = messages.say("say what is behind them with \{\}, or choose a bright or a dark window with \{\}", words)
  if behind[1] == behind[2] {
    message = messages.say("words in '\{\}' can hardly be read on this background", [e.v])
    hint = nil
  } else if poor[1] {
    message = messages.say("words in '\{\}' can hardly be read on a bright screen", [e.v])
  } else {
    message = messages.say("words in '\{\}' can hardly be read on a dark screen", [e.v])
  }
  slip(s, "design", e, message, hint, [])
}
