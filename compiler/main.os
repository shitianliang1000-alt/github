# The osumium command: runs programs written in Osumium, Python and C, makes files
# out of them that run without it, and looks for mistakes in them.
#
#   osumium FILE [arguments]          runs a program: .os, .py or .c
#   osumium                           runs what is typed, line by line, and shows
#                                     its value (session.os); what comes from
#                                     another program or a file is one program
#   osumium build FILE [OUTPUT]       makes an executable for Linux on x86-64, a
#                                     page for browsers when OUTPUT ends in
#                                     .html, or a WebAssembly module when it ends
#                                     in .wasm (--with FILES puts files or a
#                                     folder into the page)
#   osumium check [FILES]             only looks for mistakes: in these files, or
#                                     in all programs in this folder
#   osumium fix FILE                  mends mistakes and shows what it changed
#                                     (--write saves it, or -o FILE; --standard
#                                     also writes natural wording the usual way,
#                                     and --ai asks the AI of OSUMIUM_AI to mend the
#                                     rest)
#   osumium write WORDS [-o FILE]     has an AI on this computer write a program
#                                     from ordinary words (or from a file with
#                                     them), shows it, and asks before it runs
#   osumium test [FILES]              runs the `test` blocks of these files, or of
#                                     all programs in this folder
#   osumium explain FILE              tells what a program would do, without
#                                     running it
#   osumium eval CODE                 runs a line of code and shows its value
#   osumium translate FILE --to CODE  writes a .os program in another language:
#                                     en ja zh ko es fr pt (-o FILE saves it)
#   osumium help NAME                 tells about a function, a keyword, a unit or
#                                     a command, by its name in any language
#
# Before the file there may be:
#
#   --allow, -y          the program may do what it asks for in its `needs`
#                        lines; without this the command asks
#   --lang ja            the language of messages: en ja zh ko es fr pt, or
#                        none for only what Python or gcc says
#   --runtime FOLDER     where the parts are that programs need (runtime/)
#   -i                   runs line by line also what is not typed
#
# It ends with the number that the program ends with, or with 1 for mistakes
# in the program, 2 for a mistake in how the command was used, and 3 when the
# program may not do what it asks for.

needs files.read "/"
needs files.write "/"
needs env
needs programs.run

import "../language/check" as check
import "../language/detect" as detect
import "../language/explain" as explain
import "../language/help" as help
import "../language/unseen" as unseen
import "../language/languages" as languages
import "../language/messages" as messages
import "../language/rewrite" as rewrite
import "../language/teaching" as teaching
import "../language/tree" as tree
import "asking"
import "cache"
import "checking"
import "common"
import "gen"
import "packing"
import "page"
import "permissions"
import "problems"
import "reader"
import "scripts"
import "session"
import "speak"
import "testing"
import "usage"

# The words that say what to do. A file with such a name is ./run.
let COMMANDS = {
  run: "run", "実行": "run", build: "build",
  test: "test", "テスト": "test",
  check: "check", "チェック": "check", "確認": "check",
  fix: "fix", "直す": "fix", "修正": "fix",
  write: "write", "書く": "write", "書いて": "write",
  explain: "explain", "説明": "explain",
  help: "help", "ヘルプ": "help",
  eval: "eval", "計算": "eval",
  translate: "translate", "翻訳": "translate"
}
# The options with something after them, and those without, by the name that
# read_words gives them.
let WITH_VALUE = {
  "--lang": "language", "-l": "language", "--runtime": "runtime",
  "--to": "to", "-t": "to", "--output": "out", "-o": "out",
  "--with": "added"
}
let ALONE = {
  "--allow": "allow", "--yes": "allow", "-y": "allow",
  "--write": "write", "-w": "write", "--standard": "standard", "--ai": "ai",
  "--interactive": "interactive", "-i": "interactive",
  # Only this command says these, to itself (testing.os, session.os).
  "--counted": "counted", "--session": "session"
}
# What a program is called that comes from the command line, and one that comes
# in from somewhere else.
let CODE = "<eval>"
let TYPED = "<stdin>"
let WRITTEN = "<AI>"

# What people answer when a program may run, in lower case.
let YES = [
  "y", "yes", "ok", "ｙ", "はい", "許可", "是", "好", "예", "네", "s", "sí",
  "si", "o", "oui", "sim"
]

let wrong = common.wrong

# What the words after `osumium` mean: {todo, file, files, language, runtime,
# allow, …}. `files` are all words that are no options. `mistake` is what is
# wrong with them, as a message and its values: it is said when their language
# is known.
fn read_words(words) {
  o = {
    todo: nil, file: nil, files: [], language: nil, runtime: nil, allow: false,
    to: nil, out: nil, write: false, standard: false, ai: false, counted: false,
    interactive: false, session: false, added: [], mistake: nil
  }
  i = 1
  while i <= len(words) {
    w = words[i]
    i += 1
    parts = split(w, "=")
    if starts_with(w, "--") and len(parts) > 1 and has(WITH_VALUE, parts[1]) {
      set_option(o, parts[1], join(parts[2..-1], "="))
    } else if has(WITH_VALUE, w) {
      if i > len(words) {
        mistaken(o, "\{\} needs something after it", [w])
        break
      }
      set_option(o, w, words[i])
      i += 1
    } else if has(ALONE, w) {
      o[ALONE[w]] = true
    } else if w == "--version" or w == "-V" {
      print("Osumium " + usage.VERSION)
      exit(0)
    } else if w == "--help" or w == "-h" {
      # osumium check --help is about `check`.
      if o.todo in values(COMMANDS) {
        push(o.files, o.todo)
      }
      o.todo = "help"
    } else if w == "-e" and o.todo == nil {
      o.todo = "eval"
    } else if o.todo == nil and has(COMMANDS, w) {
      o.todo = COMMANDS[w]
    } else if looks_like_option(w) {
      mistaken(o, "there is no option \{\}", [w])
    } else {
      push(o.files, w)
      if o.todo in [nil, "run"] {
        # The rest is for the program.
        o.todo = "run"
        o.files = o.files + words[i..len(words)]
        break
      }
    }
  }
  if o.language == nil {
    asked = env("OSUMIUM_MESSAGES")
    if asked == nil {
      # From the time when Osumium was called Kotoba.
      asked = env("KOTOBA_LANG")
    }
    if asked != nil {
      o.language = speak.called(asked)
    }
  } else if o.language != speak.NONE {
    o.language = speak.called(o.language)
    if o.language == nil {
      mistaken(o, "\{\} is one of \{\}", ["--lang", usage.CODES + " " + speak.NONE])
    }
  }
  if len(o.files) > 0 {
    o.file = o.files[1]
  } else if o.todo in [nil, "run"] {
    o.todo = nil
  } else if o.todo == "eval" {
    mistaken(o, "osumium eval needs something to calculate, as in: osumium eval \{\}", [usage.SUM])
  } else if not (o.todo in ["check", "test", "help", "write"]) {
    mistaken(o, "osumium \{\} needs the name of a file. See osumium --help", [o.todo])
  }
  # Whoever says nothing about what to do gets the interactive mode.
  most = get({build: 2, explain: 1, fix: 1, translate: 1}, str(o.todo))
  if most != nil and len(o.files) > most {
    mistaken(o, "what is \{\} for? See osumium --help", [o.files[most + 1]])
  }
  if len(o.added) > 0 and not is_page(o) {
    mistaken(o, "\{\} is only for pages (.html)", ["--with"])
  }
  return o
}

# Some options can be said more than once.
fn set_option(o, word, value) {
  name = WITH_VALUE[word]
  if name == "added" {
    push(o.added, value)
  } else {
    o[name] = value
  }
}

# Only the first mistake counts.
fn mistaken(o, text, values) {
  if o.mistake == nil {
    o.mistake = [text, values]
  }
}

# --what and -w look like options; -5 and -$5 are for `osumium eval`.
fn looks_like_option(w) {
  return starts_with(w, "--") or (starts_with(w, "-") and len(w) > 1
    and contains("abcdefghijklmnopqrstuvwxyz", lower(w[2])))
}

# Where the runtime is: next to the command, or one folder further out, as
# in build/osumium here.
fn runtime_folder(asked) {
  if asked != nil {
    return asked
  }
  home = gen.folder_of(own_path())
  for place in [home + "/runtime", home + "/../runtime", home + "/../lib/osumium/runtime"] {
    if file_exists(place + "/core.os") {
      return gen.tidy_path(place)
    }
  }
  wrong("the runtime of Osumium is not next to \{\}: say where it is with --runtime", [own_path()])
}

# ---------------------------------------------------------------- compiling

# The file that `osumium build` is to make, or nil when nobody has said it.
fn output_asked(o) {
  if o.out != nil {
    return o.out
  }
  if len(o.files) > 1 {
    return o.files[2]
  }
  return nil
}

# Whether the command makes a page for browsers.
fn is_page(o) {
  output = output_asked(o)
  return o.todo == "build" and output != nil and ends_with(output, ".html")
}

# The program as {bytes, needs}: an executable or a module, and what it asks
# for. Mistakes in it are shown, and the command ends.
fn compiled(o, runtime, as_native) {
  text = common.text_of(o.file)
  if scripts.kind(o.file, text) != nil {
    return {bytes: scripts.compile(o.file, text, o.language, runtime, as_native), needs: []}
  }
  # A mistake can only be shown with its line in what runs here, or in a page.
  with_text = o.todo != "build" or is_page(o)
  front = reader.new_reader(common.asked(o), common.system_language(), with_text)
  # What comes through a pipe can be read only once.
  front.given[o.file] = text
  return gen.compile(o.file, runtime, as_native, false, front)
}

# A name for what comes out: the file's without what is after the point.
fn output_for(file) {
  for end in [".os", ".py", ".c"] {
    if ends_with(file, end) and len(file) > len(end) {
      return file[1..len(file) - len(end)]
    }
  }
  return file + ".out"
}

fn build(o, runtime) {
  output = output_asked(o)
  if output == nil {
    output = output_for(o.file)
  }
  if is_page(o) {
    program = compiled(o, runtime, false)
    files = packing.files_of(program, o.file, o.added)
    if len(files) > 0 {
      # Whoever gets the page gets them too.
      complain(messages.say("These files are in the page: \{\}", [packing.listed(keys(files))]))
    }
    write_text(output, page.with_program(program.bytes, o.file, files, runtime))
  } else {
    write_bytes(output, compiled(o, runtime, not ends_with(output, ".wasm")).bytes)
  }
}

# ---------------------------------------------------------------- running

# Whether this command is itself an executable, and not a module.
let NATIVE = not ends_with(own_path(), ".wasm")

# Goes on as the program, when it may do what it asks for.
fn run(program, name, arguments, o) {
  approve(program.needs, o)
  run_program(program.bytes, name, arguments)
}

# Runs a file. When nothing has changed since the last time, it is not compiled
# again.
fn run_file(o, runtime) {
  arguments = o.files[2..len(o.files)]
  kept = cache.find(o, runtime)
  if kept != nil {
    languages.read_in(kept.speaks)
    approve(kept.needs, o)
    run_kept(kept.path, kept.hash, o.file, arguments)
  }
  deep_calls()
  watch_files()
  program = compiled(o, runtime, NATIVE)
  cache.keep(program, o, runtime)
  run(program, o.file, arguments, o)
}

# Runs a text that is in no file. With `answers` it shows its value.
fn run_text(name, text, answers, o, runtime) {
  front = reader.new_reader(common.asked(o), common.system_language(), true)
  front.given[name] = text
  front.answers = answers
  run(gen.compile(name, runtime, NATIVE, false, front), name, [], o)
}

# All that comes in, up to its end.
fn all_typed() {
  lines = []
  line = read_typed("")
  while line != nil {
    push(lines, line + "\n")
    line = read_typed("")
  }
  return join(lines)
}

# Goes on as the program o.file, which runs its tests and tells how many there
# were (see testing.os).
fn count_tests(o, runtime) {
  front = reader.new_reader(common.asked(o), common.system_language(), true)
  front.tests = true
  run(gen.compile(o.file, runtime, NATIVE, false, front), o.file, [], o)
}

# Asks whether a program may do what it needs, and ends the command if not.
fn approve(wanted, o) {
  if len(wanted) == 0 or o.allow {
    return nil
  }
  complain(messages.say("This program asks for permission to:"))
  for need in wanted {
    use = permissions.USES[need.use]
    line = "  • " + messages.say(use.about)
    if use.folder {
      line += ": " + shown_folder(permissions.folder_of(need))
    }
    complain(line)
  }
  # Somebody may have written --allow after the file.
  late = o.todo == "run" and any(o.files[2..len(o.files)], word => get(ALONE, word) == "allow")
  if late {
    complain(messages.say(
      "--allow after the file is for the program; write it before the file: osumium --allow \{\}",
      [o.file]))
  }
  answer = ask(messages.say("Allow? [y/N]") + " ")
  if answer == nil {
    if not late {
      complain(messages.say("To allow this, run again with --allow."))
    }
  } else if lower(trim(answer)) in YES {
    return nil
  } else {
    complain(messages.say("Not allowed, so the program was not run."))
  }
  exit(3)
}

# A folder as the program names it, and where that is.
fn shown_folder(folder) {
  return unseen.visible(folder) + "  (" + unseen.visible(real_folder(folder)) + ")"
}

# ---------------------------------------------------------------- explaining

fn explain_file(o) {
  file = o.file
  text = common.text_of(file)
  if scripts.kind(file, text) != nil {
    wrong("osumium \{\} is for programs in Osumium, and \{\} is none", ["explain", file])
  }
  c = check.look_at(text, common.system_language(), common.asked(o))
  if c.mistake != nil {
    problems.show(c.problems[1], file, text)
    exit(1)
  }
  print(report_on(c, file,
    count => messages.say("\{\} (run with: osumium test \{\})", [count, file]),
    counts => messages.say("\{\} and \{\} (see: osumium check \{\})", counts + [file])))
}

fn report_on(c, file, how_test, found) {
  return explain.report(c, {
    name: file, load: common.text_if_there, folder: tree.before_name(file),
    where: shown_folder, how_test: how_test, found: found
  })
}

# ---------------------------------------------------------------- writing

# Makes a program of ordinary words. It is always shown before it runs, with
# what it asks for, and it only runs when somebody at a terminal says so: --allow is about
# programs that the user knows, and nobody knows this one.
fn write_program(o) {
  wanted = words_wanted(o)
  look = text => check.look_at(text, common.system_language(), common.asked(o))
  c = look(wanted)
  text = wanted
  if len(c.problems) + len(c.warnings) == 0 and explain.knows_units(c) {
    complain(messages.say("Osumium can read this as it is, so no AI was asked."))
  } else {
    common.speak_to_user(o)
    text = asking.write(wanted, o)
    if text == nil {
      exit(1)
    }
    c = look(text)
    complain(messages.say("An AI wrote this program. Read it before you run it:"))
  }
  complain("")
  print(problems.seen(trim(text)))
  complain("")
  name = o.out
  if name == nil {
    name = WRITTEN
  }
  complain(report_on(c, name, count => str(count), counts => messages.listed(counts)))
  for warning in c.warnings {
    problems.show(warning, name, text)
  }
  complain("")
  if o.out != nil {
    checking.save(text, o)
  }
  answer = ask(messages.say("Run it? [y/N]") + " ")
  if answer != nil and lower(trim(answer)) in YES {
    # What it asks for has just been shown.
    o.allow = true
    run_text(name, text, false, o, runtime_folder(o.runtime))
  }
  if answer == nil {
    complain("")
  }
  if o.out == nil {
    complain(messages.say("The program was not run. To keep it, write -o and a name for the file."))
  } else {
    complain(messages.say("The program was not run. To run it: osumium \{\}", [o.out]))
  }
}

# The words that say what the program is to do: those after `write`, what is in
# the file with this name, or what is typed then.
fn words_wanted(o) {
  wanted = join(o.files, " ")
  if len(o.files) == 0 {
    if is_terminal(0) {
      wanted = ask(messages.say("What should the program do?") + " ")
    } else {
      wanted = all_typed()
    }
  } else if len(o.files) == 1 and (is_file(o.file) or ends_with(o.file, ".os") or ends_with(o.file, ".txt")) {
    if o.out != nil and real_folder(o.out) == real_folder(o.file) {
      wrong("-o needs another file: your words are in \{\}", [o.file])
    }
    wanted = common.text_of(o.file)
  }
  if wanted == nil or trim(wanted) == "" {
    wrong("say what the program should do, as in: osumium write \{\}", ["\"" + messages.say("show the times table for 7") + "\""])
  }
  return wanted
}

# ---------------------------------------------------------------- translating

# The line and the column of a place in a text, both from 1.
fn place_in(text, at) {
  lines = split(text[1..at], "\n")
  return str(len(lines)) + ":" + str(len(lines[-1]) + 1)
}

fn translate(o) {
  if not (o.to in languages.words.LANGUAGES) {
    wrong("\{\} is one of \{\}", ["--to", usage.CODES])
  }
  text = common.text_of(o.file)
  detect.begin(text, common.system_language())
  if common.asked(o) != nil {
    languages.read_in(o.language)
  }
  result = rewrite.translate(text, o.to, common.text_if_there, tree.before_name(o.file))
  if result.mistake != nil {
    m = result.mistake
    complain(messages.say("error") + "[" + messages.say("syntax") + "]: " + m.message)
    complain("  --> " + o.file + ":" + place_in(text, m.start))
    if m.hint != nil {
      complain("  = " + messages.say("hint") + ": " + m.hint)
    }
    exit(1)
  }
  if o.out == nil {
    print(result.text)
  } else {
    write_text(o.out, result.text)
  }
}

# ---------------------------------------------------------------- helping

# Tells about each name; returns the number that the command ends with.
fn tell_about(names, o) {
  ending = 0
  said = false
  for name in names {
    common.speak_to_user(o)
    if lower(name) == "ai" {
      print(teaching.text(languages.NOW.reader))
      complain("\n" + messages.say("this text is for an AI: copy all of it, and write below it what the program should do"))
      continue
    }
    command = get(COMMANDS, name, name)
    if command != name and common.asked(o) == nil {
      languages.read_in("ja")
    }
    parts = filter([usage.about(command), help.topic(name, common.asked(o) != nil)], part => part != nil)
    if len(parts) == 0 {
      complain("osumium: " + help.not_known(name))
      ending = 2
    }
    for part in parts {
      if said {
        print("")
      }
      print(part)
      said = true
    }
  }
  return ending
}

# ---------------------------------------------------------------- what to do

o = read_words(args())
common.speak_to_user(o)
if o.mistake != nil {
  wrong(o.mistake[1], o.mistake[2])
}
if o.session or o.todo != "run" {
  deep_calls()
}
if o.session {
  input = session.compiled(o, runtime_folder(o.runtime), NATIVE)
  run(input.program, input.name, [], o)
}
if o.todo == nil {
  runtime = runtime_folder(o.runtime)
  if o.interactive or is_terminal(0) {
    exit(session.talk(o, tell_about))
  }
  text = all_typed()
  if trim(text) != "" {
    run_text(TYPED, text, false, o, runtime)
  }
  usage.show_all()
  exit(2)
}
if o.todo == "help" {
  if len(o.files) > 0 {
    exit(tell_about(o.files, o))
  }
  usage.show_all()
  exit(0)
}
if o.todo == "translate" {
  translate(o)
  exit(0)
}
if o.todo == "explain" {
  explain_file(o)
  exit(0)
}
if o.todo == "write" {
  write_program(o)
  exit(0)
}
if o.todo == "fix" {
  exit(checking.fix(o))
}
if o.todo == "test" and not o.counted {
  exit(testing.test_all(o))
}
runtime = runtime_folder(o.runtime)
if o.todo == "build" {
  build(o, runtime)
} else if o.todo == "check" {
  exit(checking.check_all(o, runtime))
} else if o.todo == "test" {
  count_tests(o, runtime)
} else if o.todo == "eval" {
  run_text(CODE, join(o.files, " "), true, o, runtime)
} else {
  run_file(o, runtime)
}
