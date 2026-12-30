# osumium fix --ai: what `osumium fix` cannot mend itself, an AI may. Which one is up
# to the user: OSUMIUM_AI has a command that reads a question and writes the
# answer, such as "claude -p", or one for a model on the user's own computer.
# Nothing is asked without --ai, and no answer is used before it was checked.

import "../language/check"
import "../language/languages"
import "../language/messages"
import "../language/words"
import "../runtime/designs"
import "common"
import "problems"

# How often it is asked: the second time with what is still wrong in the
# first answer.
let ROUNDS = 2
let NAMES = ["English", "Japanese", "Chinese", "Korean", "Spanish", "French", "Portuguese"]

let TASK = "Mend this program so that it runs. It is written in Osumium, a programming language whose keywords and built-in functions exist in English, Japanese, Chinese, Korean, Spanish, French and Portuguese.

This program is written mostly in "

let RULES = ".

Rules:
- Make the smallest change that removes the problems listed below.
- Keep the program's human language, its names, texts, comments and layout.
- Do not add `needs` lines (permissions) unless a problem asks for one.
- Answer with the whole mended program in one ``` code block, and nothing else.

Osumium in brief:
- `x = 1` makes or changes a variable; `let x = 1` makes a constant.
- `fn name(a, b = 2) \{ return a + b \}` defines a function; `class Name \{ field = 0 \}` a class.
- Calls use parentheses: `print(x)`; arguments can be named: `f(b: 3)`.
- Blocks: if/else, while, repeat N, for x in xs, match, try/catch/finally, test \"name\" \{ expect … \}.
- Texts are \"…\" or 「…」 and may hold \{expressions\}. Lists [1, 2], maps \{name: \"Ann\"\}.
- Lists and texts begin at 1: `xs[1]` is the first item, `xs[-1]` the last.
- Numbers are exact. A unit follows a number: `5 km`, `3 h`, `€1.65/kWh`; `->` converts.
- `%` is percent; the remainder of a division is `mod`.
- Files and environment variables need a `needs` line at the top: `needs files.read \"./data\"`.
- Japanese may put keywords last: `x を 返す` (return x), `条件 なら \{ … \}` (if).
"

# The program as the AI mended it, or nil.
fn mend(text, o) {
  command = env("OSUMIUM_AI")
  if command == nil {
    command = env("KOTOBA_AI")
  }
  if command == nil or trim(command) == "" {
    complain("osumium: " + messages.say("OSUMIUM_AI is not set"))
    complain(messages.say("set it to a command that reads a question and prints the answer, e.g. OSUMIUM_AI=\"claude -p\" or a local model"))
    return nil
  }
  for round in 1..ROUNDS {
    asked = question(text)
    complain(messages.say("asking the AI (\{\})…", [command]))
    told = run_shell(command, asked)
    if told == nil or told[1] != 0 {
      reason = "sh"
      if told != nil {
        reason = messages.say("exit code \{\}", [told[1]])
      }
      complain("osumium: " + messages.say("the AI could not be run: \{\}", [reason]))
      return nil
    }
    text = code_in(told[2])
    found = check.look_at(text, common.system_language(), common.asked(o))
    wrong = found.problems
    if len(wrong) == 0 {
      complain("  " + messages.say("the AI mended the program (Osumium checked its answer)"))
      return text
    }
  }
  complain(messages.say("the AI's answer still has problems, so it was not used:"))
  for p in wrong {
    problems.show(p, "<AI>", text)
  }
  return nil
}

# What the AI is asked: how Osumium is written, in the program's own language too,
# what is wrong, and the program.
fn question(text) {
  reader = languages.NOW.reader
  found = check.look_at(text, "en", "en")
  listed = join(map(found.problems, p => problems.described(p, "the program", text, (what, how) => what)), "\n")
  languages.read_in(reader)
  language = found.own
  if language == nil {
    language = languages.ENGLISH
  }
  spoken = NAMES[languages.place(language)]
  out = [TASK, spoken, " (", language, ")", RULES]
  if language != languages.ENGLISH {
    push(out, "\nKeywords in " + spoken + ":\n" + join(keywords_in(language), ", ") + "\n")
  }
  push(out, "\nBuilt-in functions in " + spoken + ":\n" + join(functions_in(language), ", ") + "\n")
  if any(languages.ABOUT["window"].names, name => contains(text, name)) {
    push(out, "\nHow things in windows look is given by name, after what they need: `button(\"Add\", background: \"#1a7f5c\", corners: 8) \{ … \}`.\nThese names: " +
      join(designs.names_in(language), ", ") + "\n")
  }
  push(out, "\nProblems:\n" + listed + "\n\nProgram:\n```\n" + with_end(text) + "```\n")
  return join(out)
}

fn keywords_in(language) {
  found = []
  for row in words.KEYWORDS {
    id = languages.id_of(row)
    own = languages.spellings(id, language)
    if len(own) > 0 and own[1] != id {
      push(found, id + " = " + own[1])
    }
  }
  return found
}

fn functions_in(language) {
  return map(languages.FUNCTIONS, about => {
    name = about.names[1]
    own = languages.name_in(name, language)
    if own == name { name } else { own + " (" + name + ")" }
  })
}

# The program in an answer: what is in its first ``` block, or all of it.
fn code_in(answer) {
  lines = split_lines(answer)
  marks = filter(1..len(lines), i => starts_with(trim(lines[i]), "```"))
  if len(marks) == 0 {
    return with_end(trim(answer))
  }
  last = len(lines)
  if len(marks) > 1 {
    last = marks[2] - 1
  }
  return with_end(join(lines[marks[1] + 1..last], "\n"))
}

fn with_end(text) {
  if ends_with(text, "\n") {
    return text
  }
  return text + "\n"
}
