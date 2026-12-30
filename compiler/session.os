# The interactive mode: what somebody types runs at once and shows its value.
# `osumium` alone does this in a terminal, and `osumium -i` everywhere.
#
# Each input is a program of its own. For each this command starts itself
# again (--session), reads all inputs so far as one program in which only the
# new one runs (../language/check.os, gen.os), and goes on as that. The
# values of the variables go from one of these programs to the next in a piece
# of memory (../runtime/keeping.os). So whatever goes wrong in an input does
# not end the session, and neither does Ctrl-C.

import "../language/check"
import "../language/languages"
import "../language/messages"
import "../language/rewrite"
import "../runtime/units"
import "common"
import "gen"
import "reader"
import "speak"
import "usage"

# What the programs hand on, by the numbers of ../runtime/slots.os. What an
# input leaves is first apart from what was there before it: NEXT further on.
let INPUTS = 0
let KEPT = [1, 2, 3]
let NAMES = 2
let FILES = 3
let NEXT = 3
let RESULT = 7
# What the inputs are called as the file of a program.
let INPUT = "<input>"

# The commands, each with its names in the languages of speak.LANGUAGES.
let COMMANDS = {
  help: ["h help", "ヘルプ", "帮助", "도움말", "ayuda", "aide", "ajuda"],
  units: ["units", "単位", "单位", "단위", "unidades", "unités", "unidades"],
  lang: ["lang", "言語", "语言", "언어", "idioma", "langue", "idioma"],
  reset: ["reset", "リセット", "重置", "초기화", "reiniciar", "réinitialiser", "reiniciar"],
  quit: ["q quit exit", "終了 おわり", "退出", "종료 끝", "salir", "quitter", "sair"]
}
# What the help shows: a line to type, its value, and what is said about it.
let EXAMPLES = [
  ["0.1 + 0.2", "0.3", "decimals are exact"],
  ["1500 W * 3 h -> kWh", "4.5 kWh", "with units"],
  ["$20 + 15%", "$23", ""],
  ["xs = [3, 1, 2]", "", ""],
  ["sorted(xs)", "[1, 2, 3]", ""],
  ["fn double(x) \{ x * 2 \}", "", "a block can have several lines"]
]
let DIMENSIONS = [
  "length", "area", "volume", "mass", "time", "speed", "temperature", "energy",
  "power", "data size"
]

# ---------------------------------------------------------------- the session

# Reads and runs one input after the other. Returns the number that the command
# ends with. `about` tells about functions and so on, as `osumium help` does.
fn talk(o, about) {
  if not make_slots() {
    common.wrong("there is no memory for the interactive mode")
  }
  print("Osumium " + usage.VERSION + " — " + messages.say("write in English, 日本語, 中文, 한국어, español, français or português. :help for help, :quit to leave"))
  # What counts so far, the languages whose keywords are known besides those
  # that the letters tell, and an input that is not finished.
  s = {inputs: [], languages: [], typed: ""}
  if common.asked(o) != nil {
    s.languages = [o.language]
  }
  shown = is_terminal(0)
  while true {
    prompt = "> "
    if s.typed != "" {
      prompt = "… "
    }
    line = read_typed(prompt)
    if line == nil {
      print("")
      return 0
    }
    if line == false {
      # Ctrl-C.
      print("")
      s.typed = ""
      continue
    }
    if not shown {
      print(line)
    }
    word = trim(line)
    if s.typed == "" and (starts_with(word, ":") or starts_with(word, "：")) {
      if obey(s, trim(word[2..len(word)]), o, about) {
        return 0
      }
      continue
    }
    if s.typed != "" {
      s.typed += "\n"
    }
    s.typed += replace(line, check.INPUT_END, "")
    far = check.how_far(s.typed)
    if far == "open" {
      continue
    }
    asked = languages.asked_for(s.typed)
    if asked != nil {
      s.languages = asked
    }
    if far == "whole" {
      ending = run_next(s, o)
      if ending != nil {
        return ending
      }
    }
    s.typed = ""
  }
}

# Runs what has been typed. Returns the number that the session ends with when
# the input ends it, or nil.
fn run_next(s, o) {
  inputs = s.inputs + [{text: s.typed, languages: s.languages}]
  texts = []
  for x in inputs {
    push(texts, x.text)
    push(texts, join(x.languages, " "))
  }
  slot_put(INPUTS, packed(texts))
  slot_put(RESULT, "")
  start_input(["--session"] + common.handed_on(o))
  result = slot_text(RESULT)
  if result == "done" {
    s.inputs = inputs
    for slot in KEPT {
      swap_slots(slot, slot + NEXT)
    }
  } else if starts_with(result, "exit ") {
    return num(result[6..len(result)])
  }
}

# In the command that has been started for an input: makes a program of all
# inputs so far. Returns that and what messages call it.
fn compiled(o, runtime, as_native) {
  texts = unpacked(slot_text(INPUTS))
  inputs = []
  for i, text in texts {
    if i mod 2 == 1 {
      push(inputs, {text: text, languages: filter(split(texts[i + 1], " "), code => code != "")})
    }
  }
  front = reader.new_reader(common.asked(o), common.system_language(), true)
  front.given[INPUT] = ""
  files = unpacked(slot_text(FILES))
  for i, path in files {
    if i mod 2 == 1 {
      front.given[path] = files[i + 1]
    }
  }
  front.session = gen.what_is_kept(slot_text(NAMES)) + {
    path: INPUT, shown: INPUT, inputs: inputs, part: len(inputs), start: 0
  }
  program = gen.compile(INPUT, runtime, as_native, false, front)
  files = []
  for path, text in front.texts {
    if path != INPUT {
      push(files, path)
      push(files, text)
    }
  }
  slot_put(FILES + NEXT, packed(files))
  return {program: program, name: front.session.shown}
}

# Texts one after the other, each with its length before it: "3:abc0:".
fn packed(texts) {
  return join(map(texts, text => str(len(text)) + ":" + text))
}

fn unpacked(text) {
  found = []
  i = 1
  while i <= len(text) {
    k = i
    while text[k] != ":" {
      k += 1
    }
    end = k + num(text[i..k - 1])
    push(found, text[k + 1..end])
    i = end + 1
  }
  return found
}

# ---------------------------------------------------------------- commands

# Does what a line says that starts with a colon. Whether that ends the
# session.
fn obey(s, line, o, about) {
  words = filter(split(line, " "), word => word != "")
  if len(words) == 0 {
    words = [""]
  }
  rest = words[2..len(words)]
  todo = nil
  common.speak_to_user(o)
  for command, names in COMMANDS {
    for k, some in names {
      if todo == nil and lower(words[1]) in split(some, " ") {
        todo = command
        if common.asked(o) == nil and k > 1 {
          # Who writes it in Japanese wants to read Japanese.
          languages.read_in(speak.LANGUAGES[k])
        }
      }
    }
  }
  if todo == "quit" {
    return true
  }
  if todo == "help" and len(rest) > 0 {
    about(rest, o)
  } else if todo == "help" {
    show_help()
  } else if todo == "units" {
    show_units()
  } else if todo == "reset" {
    s.inputs = []
    for slot in KEPT {
      slot_put(slot, "")
    }
    print(messages.say("All variables are gone."))
  } else if todo == "lang" {
    code = nil
    if len(rest) == 1 {
      code = speak.called(rest[1])
    }
    if code == nil {
      print(messages.say("usage: :lang ja, en, zh, ko, es, fr or pt"))
    } else {
      o.language = code
      s.languages = [code]
      languages.read_in(code)
      print(messages.say("Messages are now in English."))
    }
  } else {
    print(messages.say("no command ':\{\}' (see :help)", [words[1]]))
  }
  return false
}

fn show_help() {
  language = languages.NOW.reader
  print(messages.say("What you type runs at once and shows its value. For example:"))
  rows = []
  for example in EXAMPLES {
    code = rewrite.translate(example[1], language, file => nil, "").text
    # Without the line that says in which language it is.
    code = filter(split_lines(code), line => line != "" and line[1] != "#")[1]
    value = ""
    if example[2] != "" {
      value = "→ " + example[2]
    }
    if example[3] != "" {
      value = trim(value + " (" + messages.say(example[3]) + ")")
    }
    push(rows, [code, value])
  }
  show_rows(rows)
  print("")
  print(messages.say("Commands:"))
  show_rows([
    [":help", messages.say("this help")],
    [":help " + messages.say("NAME"),
      messages.say("tells about a function, a keyword or a unit")],
    [":units", messages.say("shows the units that Osumium knows")],
    [":lang " + messages.say("LANGUAGE"),
      messages.say("the language of messages and keywords: \{\}", [usage.CODES])],
    [":reset", messages.say("forgets all variables")],
    [":quit", messages.say("leaves; Ctrl+D does so, too")],
    ["Ctrl+C", messages.say("stops what is running")]
  ])
}

fn show_units() {
  print(messages.say("Units are written right after a number, and -> converts them. Osumium knows:"))
  rows = []
  for dimension in DIMENSIONS {
    names = []
    if dimension == "temperature" {
      names = map(units.TEMPERATURES, row => row[3])
    } else {
      names = map(filter(units.MEASURES, row => row[1] == dimension), row => row[3])
    }
    push(rows, [messages.say(dimension), some_names(names)])
  }
  push(rows, [messages.say("money"), some_names(map(units.MONEY, row => row[2]))])
  push(rows, [messages.say("parts"), some_names(map(units.PARTS, row => row[2]))])
  show_rows(rows, true)
  print(messages.say("One kind of money is never turned into another by itself."))
  print(messages.say("Every other word can be a unit, too: \{\}", ["3 apples + 2 apples"]))
}

# The names of units for the reader: the sign of each, and the first name in
# the reader's language of each. `rows` are as in ../runtime/units.os.
fn some_names(rows) {
  k = languages.place(languages.NOW.reader) + 1
  signs = []
  names = []
  for row in rows {
    parts = map(split(row, "|"), part => filter(split(part, " "), name => name != ""))
    if len(parts[1]) > 0 {
      push(signs, parts[1][1])
    }
    if k <= len(parts) {
      if len(parts[k]) > 0 {
        push(names, parts[k][1])
      }
    }
  }
  return join(signs + names, " ")
}

# Rows of two columns, the second of which may take several lines. There can
# be a list of `words` in it.
fn show_rows(rows, words = false) {
  wide = max(map(rows, row => usage.width(row[1])))
  indent = "  " + " " * wide + "  "
  for row in rows {
    if row[2] == "" {
      print("  " + row[1])
    } else {
      lines = usage.broken(row[2], indent, words)
      before = "  " + row[1] + " " * (wide - usage.width(row[1])) + "  "
      print(before + lines[len(indent) + 1..len(lines)])
    }
  }
}
