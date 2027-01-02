# osumium check and osumium fix: look for mistakes in programs without running them,
# and mend those that they can.

import "../language/check"
import "../language/detect"
import "../language/explain" as explaining
import "../language/languages"
import "../language/mend"
import "../language/messages"
import "../language/permissions"
import "../language/rewrite"
import "../language/tree"
import "asking"
import "common"
import "diff"
import "gen"
import "problems"
import "reader"
import "scripts"

# ---------------------------------------------------------------- osumium check

# Looks at the programs that are named, or at all of them in this folder, and
# returns the number that the command ends with. `runtime` is the folder of
# the runtime.
fn check_all(o, runtime) {
  files = common.programs(o.files)
  # What is found; `shown` are the files whose mistakes have been shown
  # already, because another program imports them, and `languages` are those
  # of the messages.
  found = {errors: 0, warnings: 0, shown: {}, languages: {}}
  for file in files {
    text = common.text_of(file)
    if scripts.kind(file, text) != nil {
      # Its mistakes end the command.
      scripts.compile(file, text, o.language, runtime, false)
    } else {
      look_at(file, text, o, found)
    }
  }
  common.speak_like(found.languages, o)
  if found.errors == 0 and found.warnings == 0 {
    told = messages.say("✓ no problems found (\{\} files)", [len(files)])
    if messages.is_one(len(files)) {
      told = messages.say("✓ no problems found (\{\} file)", [len(files)])
    }
    print(problems.good(told))
    return 0
  }
  complain(messages.listed([messages.errors(found.errors), messages.warnings(found.warnings)]))
  if found.errors > 0 {
    return 1
  }
  return 0
}

fn look_at(file, text, o, found) {
  front = reader.new_reader(common.asked(o), common.system_language(), true)
  front.given[file] = text
  front.found = found
  try {
    gen.look_over(file, front)
  } catch reason {
    if reason != reader.STOP {
      error(reason)
    }
  }
  found.languages[languages.NOW.reader] = true
}

# ---------------------------------------------------------------- osumium fix

# Mends the program o.file, shows what is different, and writes it only when
# the user says so. Returns the number that the command ends with.
fn fix(o) {
  file = o.file
  old = common.text_of(file)
  if scripts.kind(file, old) != nil {
    common.wrong("osumium \{\} is for programs in Osumium, and \{\} is none", ["fix", file])
  }
  look = text => check.look_at(text, common.system_language(), common.asked(o))
  mended = mend.mend(old, common.system_language(), common.asked(o))
  text = mended.text
  for change in mended.made {
    complain("  " + about_change(change))
  }
  usual = usual_form(text, look(text).own, file)
  natural = usual != text
  if natural and o.standard {
    text = usual
    complain("  " + messages.say("wrote natural wording the usual way"))
  }
  left = look(text)
  if o.ai and len(left.problems) > 0 {
    answer = asking.mend(text, o)
    if answer != nil {
      text = answer
    }
    left = look(text)
  }
  difference = diff.unified(file, old, text)
  if difference == "" and len(left.problems) + len(left.warnings) == 0 {
    print(problems.good(messages.say("✓ nothing to fix")))
    if natural {
      complain(messages.say(
        "natural wording in this program runs as it is; to write it the usual way: osumium fix \{\} --standard",
        [file]))
    }
    return 0
  }
  if difference != "" {
    print(join(map(split(problems.seen(difference), "\n"), in_color), "\n"))
    before = look(old)
    if before.mistake != nil {
      before = look(mended.text)
    }
    more = new_permissions(before, look(text))
    if len(more) > 0 {
      complain(problems.bad(messages.say(
        "careful: the new version does more than the old one: \{\}", [join(more, ", ")]), 2))
    }
  }
  for problem in left.warnings + left.problems {
    problems.show(problem, file, text)
  }
  if difference != "" {
    save(text, o)
  } else if len(left.problems) == 0 {
    complain(messages.listed([messages.errors(0), messages.warnings(len(left.warnings))]))
  }
  if len(left.problems) > 0 {
    return 1
  }
  return 0
}

# A text in one line, or only its first line and … if that would be long.
fn in_one_line(text) {
  lines = filter(split(problems.seen(text), "\n"), line => trim(line) != "")
  if len(lines) < 2 {
    return replace(problems.seen(text), "\n", "")
  }
  line = join(map(lines, trim), " ")
  if len(line) > 80 {
    return trim(lines[1]) + " …"
  }
  return line
}

fn about_change(change) {
  before = in_one_line(change.before)
  after = in_one_line(change.after)
  if trim(before + after) != "" {
    before = trim(before)
    after = trim(after)
  }
  if before == "" {
    return messages.say("line \{\}: added '\{\}'", [change.line, after])
  }
  if after == "" {
    return messages.say("line \{\}: removed '\{\}'", [change.line, before])
  }
  return messages.say("line \{\}: '\{\}' → '\{\}'", [change.line, before, after])
}

fn save(text, o) {
  if o.out == nil and not o.write {
    return complain(messages.say("to save the changes: osumium fix \{\} --write", [o.file]))
  }
  target = o.file
  if o.out != nil {
    target = o.out
  }
  try {
    write_text(target, text)
  } catch reason {
    complain(messages.say("error") + "[" + messages.say("file") + "]: " + reason)
    exit(1)
  }
  complain(problems.good(messages.say("✓ saved \{\}", [target]), 2))
}

# A line of the differences: what comes in is green, and what goes is red.
fn in_color(line) {
  if starts_with(line, "---") or starts_with(line, "+++") {
    return problems.painted(line, "1", 1)
  }
  if starts_with(line, "@@") {
    return problems.painted(line, "36", 1)
  }
  if starts_with(line, "+") {
    return problems.good(line)
  }
  if starts_with(line, "-") {
    return problems.bad(line)
  }
  return line
}

# The program with natural wording written the usual way, in the language `own`
# that its words are in, or that of its letters. It stays as it is when it
# cannot be read.
fn usual_form(text, own, file) {
  language = detect.message_language(text, own)
  if language == nil {
    language = "en"
  }
  written = rewrite.translate(
    text, language, common.text_if_there, tree.before_name(file), true)
  if written.mistake != nil {
    return text
  }
  return written.text
}

# What the new version asks for and the old one does not, as it is written in
# the program, and the files that only the new one uses. Both are what
# check.look_at finds out.
fn new_permissions(old, new) {
  before = map(needs_of(old), need => [need.what, need.folder])
  writer = languages.NOW.writer
  more = map(filter(needs_of(new), need => not ([need.what, need.folder] in before)), need => {
    name = permissions.name_of(need.what, writer)
    if need.folder == nil { name } else { name + " \"" + need.folder + "\"" }
  })
  if keeps_to_folders(new) or new.mistake != nil {
    return more
  }
  known = []
  if old.mistake == nil and not keeps_to_folders(old) {
    known = explaining.files_used(old)
  }
  return more + filter(explaining.files_used(new), use => not (use in known))
}

# Whether a program says in needs lines which folders it uses.
fn keeps_to_folders(c) {
  return any(needs_of(c), need => need.what != "env")
}

fn needs_of(c) {
  if c.mistake != nil {
    return []
  }
  return map(filter(c.tree, node => node.k == "needs"), node => {
    what: permissions.known(node.permission), folder: node.folder
  })
}
