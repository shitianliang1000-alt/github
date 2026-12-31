# What the command says about itself: osumium --help, osumium help check, and what
# is wrong with how it was used.

import "../language/languages"
import "../language/messages"
import "../language/unseen"
import "../runtime/widths"
import "common"
import "speak"

let VERSION = "0.1.1"

let CODES = join(speak.LANGUAGES, " ")
let SUM = "\"1500 W * 3 h -> kWh\""

# The commands: the name, what comes after it, what it does, and the values
# for the \{\} in that. Words in capitals stand for something; they have names
# in every language, too.
let COMMANDS = [
  ["", "FILE [ARGUMENTS]", "runs a program: .os, .py or .c", []],
  ["", "", "the interactive mode: runs what you type at once and shows its value", []],
  ["build", "FILE [OUTPUT] [--with FILES]",
    "makes an executable; a page for browsers if \{\} ends in .html (--with puts files or a folder into the page), a module if it ends in .wasm",
    ["OUTPUT"]],
  ["check", "[FILES]",
    "looks for mistakes without running, in these files or in all programs in this folder", []],
  ["fix", "FILE [--write] [-o OUTPUT] [--standard] [--ai]",
    "mends mistakes and shows what changes: --write saves it, -o writes it to another file, --standard also writes natural wording the usual way, --ai asks an AI to mend the rest",
    []],
  ["write", "WORDS [-o OUTPUT]",
    "makes a program of ordinary words (or of a file with them) with an AI on your computer (about 3 GB, downloaded the first time), shows it and what it could do, and asks before it runs; -o also saves it",
    []],
  ["test", "[FILES]", "runs the tests of these files, or of all programs in this folder", []],
  ["explain", "FILE", "tells what a program would do, before it runs", []],
  ["eval", "CODE", "calculates, as in: osumium eval \{\}", [SUM]],
  ["translate", "FILE --to LANGUAGE [-o OUTPUT]",
    "writes a program in another language: \{\}", [CODES]],
  ["help", "NAME",
    "tells about a function, a keyword, a unit or a command, by its name in any language; osumium help ai prints a text that teaches an AI to write programs in Osumium", []]
]

let OPTIONS = [
  ["--allow, -y", "the program may do what it asks for (needs), without a question", []],
  ["--lang LANGUAGE",
    "the language of messages: \{\}, or none for only what Python or gcc says", [CODES]],
  ["--runtime FOLDER", "where the runtime of Osumium is, if not beside the command", []],
  ["-i", "the interactive mode also for lines from a file or another program", []],
  ["--version, -V", "shows the version of Osumium", []]
]

let STAND_INS = [
  "FILE", "FILES", "OUTPUT", "ARGUMENTS", "CODE", "LANGUAGE", "FOLDER", "NAME",
  "WORDS"
]
let GUIDE = "https://github.com/shitianliang1000-alt/osumium/blob/main/docs/guide."
# How wide the text is, as far as it can be broken, and the signs that no line
# begins or ends with.
let COLUMNS = 78
let NOT_FIRST = "、。，；：）」』！？…ー々ぁぃぅぇぉっゃゅょァィゥェォッャュョ"
let NOT_LAST = "（「『"

# Something is wrong with how the command was used.
fn wrong(text, values = []) {
  common.wrong(text, values)
}

fn show_all() {
  print("Osumium " + VERSION + "\n")
  for command in COMMANDS {
    print("  " + called(command) + "\n" + described(command[3], command[4], "      "))
  }
  print("\n" + messages.say("Options, to be written before \{\}:", [named("FILE")]) + "\n")
  for option in OPTIONS {
    print("  " + with_names(option[1]) + "\n" + described(option[2], option[3], "      "))
  }
  guide = "en"
  if languages.NOW.reader == "ja" {
    guide = "ja"
  }
  print("")
  print(messages.say("Exit codes: 1 a mistake or a failed test, 2 used the wrong way, 3 not allowed"))
  print(messages.say("The guide: \{\}", [GUIDE + guide + ".md"]))
}

# About one command; nil if there is none with this name.
fn about(name) {
  for command in COMMANDS {
    if (command[1] == name and name != "") or (command[1] == "" and name == "run") {
      return called(command) + "\n" + described(command[3], command[4], "  ")
    }
  }
}

fn called(command) {
  return join(filter(["osumium", command[1], with_names(command[2])], part => part != ""), " ")
}

fn described(text, values, indent) {
  return broken(messages.say(text, map(values, named)), indent)
}

# FILE → ファイル; other texts stay as they are.
fn named(word) {
  if word in STAND_INS {
    return messages.say(word)
  }
  return word
}

fn with_names(form) {
  words = []
  for word in split(form, " ") {
    bare = replace(replace(word, "[", ""), "]", "")
    push(words, replace(word, bare, named(bare)))
  }
  return join(words, " ")
}

# A text in lines that begin with `indent` and are not too wide. A line ends
# at a space, or between two Japanese or Chinese letters unless the text is a
# list of `words`.
fn broken(text, indent, words = false) {
  lines = []
  line = ""
  # How much of the line there is up to the last place where it can end.
  end = 0
  before = " "
  for c in text {
    if c != " " and (before == " " or not words and can_end(before, c)) {
      end = len(line)
    }
    line += c
    before = c
    if width(indent + line) > COLUMNS and end > 0 {
      push(lines, indent + trim(line[1..end]))
      line = line[end + 1..len(line)]
      end = 0
    }
  }
  if line != "" {
    push(lines, indent + line)
  }
  return join(lines, "\n")
}

fn width(text) {
  return widths.of_text(text)
}

# Whether a line can end between two characters.
fn can_end(before, after) {
  if before == " " {
    return true
  }
  # Korean has spaces between its words.
  if any([before, after], c => width(c) < 2 or languages.has_hangul(c)) {
    return false
  }
  return not contains(NOT_LAST, before) and not contains(NOT_FIRST, after)
}
