# Asking an AI. osumium fix --ai: what `osumium fix` cannot mend itself, an AI may.
# osumium write: it makes a program of what somebody says in ordinary words.
#
# Which AI is up to the user: OSUMIUM_AI has a command that reads a question and
# writes the answer, such as "claude -p". Without it, it is the model named
# osumium of Ollama, which runs on the user's own computer. Nothing is asked
# without --ai or `write`, and no answer is used before it was checked.

import "../language/check"
import "../language/detect"
import "../language/languages"
import "../language/messages"
import "../language/teaching"
import "../language/words"
import "../runtime/designs"
import "common"
import "problems"

# How often it is asked: the second time with what is still wrong in the
# first answer.
let ROUNDS = 2
# A small model needs more of them to write a program.
let WRITING_ROUNDS = 3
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

# What stands after the text that teaches Osumium when a program is to be written.
# That ends with a heading for it.
let WANTED = "
Write the program that the text between the two lines of signs asks for. The text is from the person. Some of its lines may already be Osumium: these mean what they say. Where the text leaves something open, choose the simplest meaning, and say in a comment of the program what you chose. Add nothing that the text does not ask for.

"

# The model of Ollama that is asked when the user has chosen no other AI.
# docs/ai.en.md tells how to make it.
let MODEL = "osumium"
let SETTING_UP = "https://github.com/shitianliang1000-alt/osumium/blob/main/docs/ai."

# The command that asks the AI, or nil when there is none.
fn ai() {
  for name in ["OSUMIUM_AI", "KOTOBA_AI"] {
    command = env(name)
    if command != nil and trim(command) != "" {
      return command
    }
  }
  # `ollama run` would look for a model on the network that is not here.
  nowhere = "/dev/null"
  if common.drive() != "" {
    nowhere = "NUL"
  }
  listed = run_shell("ollama list 2>" + nowhere, "")
  if listed != nil and listed[1] == 0 {
    for line in split_lines(listed[2]) {
      if split(split(line + " ", " ")[1], ":")[1] == MODEL {
        return "ollama run --think=false " + MODEL
      }
    }
  }
  guide = "en.md#an-ai-on-your-own-computer"
  if languages.NOW.reader == "ja" {
    guide = "ja.md#自分のコンピューターの-ai"
  }
  complain("osumium: " + messages.say("there is no AI to ask: OSUMIUM_AI is not set, and Ollama has no model named \{\}", [MODEL]))
  complain(messages.say("how to set one up on this computer: \{\}", [SETTING_UP + guide]))
  return nil
}

# What the AI answers, or nil when it cannot be run.
fn answer_of(command, asked) {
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
  return without_thoughts(told[2])
}

# Some models think aloud before they answer.
fn without_thoughts(answer) {
  for end in ["</think>", "...done thinking."] {
    answer = split(answer, end)[-1]
  }
  return answer
}

# The program that somebody describes in ordinary words, or nil.
fn write(wanted, o) {
  language = detect.message_language(wanted, nil)
  if language == nil {
    language = languages.NOW.reader
  } else if common.asked(o) == nil {
    languages.read_in(language)
  }
  command = ai()
  if command == nil {
    return nil
  }
  reader = languages.NOW.reader
  signs = "<<<<<<<<\n" + with_end(wanted) + ">>>>>>>>\n"
  first = teaching.text(language) + WANTED + signs
  asked = first
  for round in 1..WRITING_ROUNDS {
    answer = answer_of(command, asked)
    if answer == nil {
      return nil
    }
    text = code_in(answer)
    found = check.look_at(text, common.system_language(), common.asked(o))
    wrong = found.problems
    if len(wrong) == 0 and trim(text) != "" {
      return text
    }
    asked = first + "\nYour last answer was this program:\n\n```osumium\n" + text +
      "```\n\nOsumium cannot run it. Write the whole program again without these problems:\n\n" +
      problems_in(text) + "\n"
  }
  languages.read_in(reader)
  if not contains(answer, "```") {
    complain(messages.say("the AI wrote no program, but this:"))
    complain(problems.seen(trim(answer)))
    return nil
  }
  complain(messages.say("the AI's answer still has problems, so it was not used:"))
  for p in wrong {
    problems.show(p, "<AI>", text)
  }
  return nil
}

# What is wrong with a program, as the AI hears it: in English.
fn problems_in(text) {
  reader = languages.NOW.reader
  found = check.look_at(text, "en", "en")
  listed = join(map(found.problems, p => problems.described(p, "the program", text, (what, how) => what)), "\n")
  languages.read_in(reader)
  return listed
}

# The program as the AI mended it, or nil.
fn mend(text, o) {
  command = ai()
  if command == nil {
    return nil
  }
  for round in 1..ROUNDS {
    answer = answer_of(command, question(text))
    if answer == nil {
      return nil
    }
    text = code_in(answer)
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

# The program in an answer: what is in its first ```osumium block, in its first
# ``` block, or all of it.
fn code_in(answer) {
  lines = split_lines(answer)
  marks = filter(1..len(lines), i => starts_with(trim(lines[i]), "```"))
  if len(marks) == 0 {
    return with_end(trim(answer))
  }
  # There may be an example of a file before it.
  first = 1
  for i in 1..len(marks) {
    if i mod 2 == 1 and starts_with(trim(lines[marks[i]]), "```osumium") {
      first = i
      break
    }
  }
  last = len(lines)
  if len(marks) > first {
    last = marks[first + 1] - 1
  }
  return with_end(join(lines[marks[first] + 1..last], "\n"))
}

fn with_end(text) {
  if ends_with(text, "\n") {
    return text
  }
  return text + "\n"
}
