# What a program would do, found out from its text before it runs: what it
# asks for, what it does outside, its functions, units, tests and imports.
# What the files do that it imports is part of what it does.

import "detect"
import "effects"
import "languages"
import "messages"
import "permissions"
import "tree"
import "../runtime/units"

# What functions do outside the program, and how that is said, in the order in
# which it is told.
let EFFECTS = {
  read: "reads files", write: "writes files", env: "reads environment variables",
  input: "reads keyboard input", output: "prints to the screen", window: "shows windows",
  random: "uses randomness", time: "uses the clock", exit: "may stop the program"
}
# What the languages call themselves.
let NAMES = {
  en: "English", ja: "日本語", zh: "中文", ko: "한국어", es: "Español",
  fr: "Français", pt: "Português"
}

# The report about a program as text, from what check.look_at finds out. It
# must have no mistake that keeps it from being read. `o` has
#   name      what the program is called, or nil: "This program"
#   load      gives the text of a file, or nil when there is none
#   folder    what is written before the names of the files that it imports:
#             "", or something that ends in "/"
#   where     gives what is shown of a folder in a needs line
#   how_test  tells for a number of tests how many there are and how to run them
#   found     tells how many problems there are, from "1 problem" and "no
#             warnings"
fn report(c, o) {
  program = effects.study(c, o.load, o.folder)
  functions = program.functions
  out = [heading(c, o.name), ""]
  add_part(out, messages.say("Permissions (\{\})", [languages.spelled("needs")]),
    asked_for(c, o.where))
  add_part(out, messages.say("When run"), when_run(program.itself))
  if len(functions) > 0 {
    add_part(out, messages.say("Functions"), map(functions, f => "• " + about_function(f)))
  }
  units = units_in(c)
  if len(units) > 0 {
    add_part(out, messages.say("Units used"), [join(units, "  ")])
  }
  how_test = o.how_test
  add_part(out, messages.say("Tests"), [how_test(len(filter(c.tree, node => node.k == "test")))])
  if len(program.imports) > 0 {
    add_part(out, messages.say("Imports"), map(unique(program.imports), about_import))
  }
  if len(c.problems) > 0 or len(c.warnings) > 0 {
    found = o.found
    push(out, "")
    push(out, "⚠ " + found([messages.problems(len(c.problems)), messages.warnings(len(c.warnings))]))
  }
  return join(out, "\n")
}

fn add_part(out, title, lines) {
  if out[-1] != "" {
    push(out, "")
  }
  push(out, "■ " + title)
  for line in lines {
    push(out, "  " + line)
  }
}

fn heading(c, name) {
  if name == nil {
    name = messages.say("This program")
  }
  lines = split(c.src, "\n")
  if lines[-1] == "" {
    pop(lines)
  }
  used = messages.listed(map(detect.languages_used(c), l => NAMES[l]))
  if messages.is_one(len(lines)) {
    return messages.say("\{\} (\{\} line, written in \{\})", [name, len(lines), used])
  }
  return messages.say("\{\} (\{\} lines, written in \{\})", [name, len(lines), used])
}

fn asked_for(c, where) {
  asked = filter(c.tree, node => node.k == "needs" and permissions.known(node.permission) != nil)
  if len(asked) == 0 {
    return [messages.say("none — it cannot touch files or environment variables.")]
  }
  return map(asked, node => {
    permission = permissions.known(node.permission)
    line = "• " + permissions.described(permission)
    if permission != "env" {
      folder = node.folder
      if folder == nil {
        folder = "."
      }
      line += ": " + where(folder)
    }
    line
  })
}

fn about_import(import_) {
  if import_[2] {
    return "• " + import_[1]
  }
  return "• " + messages.say("\{\} (cannot be read here)", [import_[1]])
}

fn when_run(itself) {
  lines = map(told(itself.does) + not_known(itself), what => "• " + what)
  if len(lines) == 0 {
    lines = [messages.say("it only computes; it does nothing outside.")]
  }
  return lines + [messages.say("network: never (Osumium has no network access)")]
}

# ---------------------------------------------------------------- effects

# The effects in words.
fn told(does) {
  return map(filter(keys(EFFECTS), effect => has(does, effect)),
    effect => messages.say(EFFECTS[effect]))
}

# That it uses files that could not be read.
fn not_known(f) {
  if len(f.unknown) == 0 {
    return []
  }
  return [messages.say("uses \{\}, and what that does is not known here",
    [messages.listed(values(f.unknown))])]
}

fn about_function(f) {
  what = told(f.does)
  changes = sorted(unique(values(f.changes)))
  if len(changes) == 1 {
    push(what, messages.say("changes the outer variable \{\}", changes))
  } else if len(changes) > 1 {
    push(what, messages.say("changes the outer variables \{\}", [messages.listed(changes)]))
  }
  if f.itself and not (split(f.shown, ".")[-1] in tree.INIT) {
    push(what, messages.say("changes the object itself"))
  }
  if f.given {
    push(what, messages.say("changes a list, map or object that it is given"))
  }
  depends = sorted(filter(unique(values(f.depends)), name => not (name in changes)))
  if len(depends) == 1 {
    push(what, messages.say("depends on the outer variable \{\}", depends))
  } else if len(depends) > 1 {
    push(what, messages.say("depends on the outer variables \{\}", [messages.listed(depends)]))
  }
  what = what + not_known(f)
  if len(what) == 0 {
    what = [messages.say("pure: same input, same result")]
  }
  return f.shown + "(" + join(f.params, ", ") + ") — " + messages.listed(what)
}

# ---------------------------------------------------------------- units

# Whether every unit in a program is one that Osumium knows. Any other word
# after a number is a unit of the program's own, and in ordinary words that is
# seldom meant: 7の段の九九 is no amount.
fn knows_units(c) {
  strange = filter(units_in(c), name => name != "%" and not units.is_known(name))
  return len(strange) == 0
}

# The units in a program as they are written, each of them once.
fn units_in(c) {
  # Each with its place. In `1500 W -> kWh` the target comes last.
  found = []
  tree.walk(c.tree, node => {
    if (node.k == "num" or node.k == "convert") and node.unit != nil {
      for term in node.unit {
        push(found, [node.end, units.shown_name(term[1].name)])
      }
    } else if node.k == "percent" {
      push(found, [node.end, "%"])
    }
  })
  return unique(map(sorted(found, u => u[1]), u => u[2]))
}
