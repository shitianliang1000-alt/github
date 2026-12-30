# What the commands of `osumium` share (main.os): the files that they are about,
# and the language of what they say.

import "../language/languages"
import "../language/messages"
import "gen"
import "problems"
import "speak"

# Folders with what others have written, or what tools have made.
let NOT_OURS = ["target", "node_modules"]

# Something is wrong with how the command was used.
fn wrong(text, values = []) {
  complain("osumium: " + messages.say(text, values))
  exit(2)
}

# The options that also count when the command starts itself again.
fn handed_on(o) {
  words = []
  if o.allow {
    push(words, "--allow")
  }
  if o.language != nil {
    words = words + ["--lang", o.language]
  }
  if o.runtime != nil {
    words = words + ["--runtime", o.runtime]
  }
  return words
}

# ---------------------------------------------------------------- the language

# The language for messages that the user wants, or nil.
fn asked(o) {
  if o.language == speak.NONE {
    return nil
  }
  return o.language
}

# The language of the system.
fn system_language() {
  for name in ["LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE"] {
    setting = env(name)
    if setting != nil and setting != "" {
      language = speak.called(setting)
      if language == nil {
        return "en"
      }
      return language
    }
  }
  return "en"
}

# Messages that are not about a program are in this language.
fn speak_to_user(o) {
  language = asked(o)
  if language == nil {
    language = system_language()
  }
  languages.read_in(language)
}

# What is said after all files is in their language when they had only one:
# `used` has the languages of what was said about them.
fn speak_like(used, o) {
  if len(used) != 1 {
    speak_to_user(o)
  }
}

# ---------------------------------------------------------------- the files

# The drive that names of files are looked for on: "C:" on Windows, and ""
# elsewhere.
fn drive() {
  return split(working_folder(), "/")[1]
}

# Whether a path starts at the top, and not in the working folder.
fn is_whole(path) {
  return starts_with(path, "/") or (drive() != "" and len(path) > 1 and path[2] == ":")
}

# The whole path of a file.
fn full_path(path) {
  if starts_with(path, "/") {
    return drive() + path
  }
  if is_whole(path) {
    return path
  }
  return working_folder() + "/" + path
}

fn text_of(path) {
  if not is_file(path) {
    if file_exists(path) {
      wrong("\{\} is a folder", [path])
    }
    wrong("there is no file \{\}", [path])
  }
  text = text_or_nil(path)
  if text == nil {
    problems.no_text(path)
  }
  return text
}

# The text of a file that a program imports, or nil.
fn text_if_there(file) {
  if is_file(file) {
    return text_or_nil(file)
  }
}

# The programs that somebody names: files, folders with programs in them, or
# nothing for all programs in the folder where the command runs.
fn programs(named) {
  if len(named) == 0 {
    return programs_in(".", {})
  }
  found = []
  for path in named {
    if file_exists(path) and not is_file(path) {
      found = found + programs_in(path, {})
    } else {
      push(found, path)
    }
  }
  return found
}

# The programs in a folder and in those inside it. `seen` are the folders
# where it has been: a link may lead back to one.
fn programs_in(folder, seen) {
  found = []
  place = real_folder(folder)
  if has(seen, place) {
    return found
  }
  seen[place] = true
  while ends_with(folder, "/") and len(folder) > 1 {
    folder = folder[1..-2]
  }
  for name in names_in(folder) {
    path = gen.join_path(folder, name)
    if is_file(path) {
      if gen.is_program(name) {
        push(found, path)
      }
    } else if not starts_with(name, ".") and not (name in NOT_OURS) and file_exists(path) {
      found = found + programs_in(path, seen)
    }
  }
  return found
}

# What is in a folder, or nothing when it cannot be read.
fn names_in(folder) {
  names = []
  try {
    names = list_files(folder)
  } catch problem {
    names = []
  }
  return names
}
