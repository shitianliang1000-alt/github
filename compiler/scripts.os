# Programs in Python and C for the osumium command. Mistakes in them are shown the
# way that Python and gcc show them, and the command ends.

import "c/code" as c_code
import "c/messages" as c_messages
import "c/parser" as c_parser
import "c/source" as c_source
import "common"
import "python/code" as python_code
import "python/program" as python_program
import "python/source" as python_source
import "speak"

# The language of a program that is not written in Osumium: "python", "c", or nil.
# Programs that Unix starts by their first line may have any name.
fn kind(path, text) {
  first = split(text, "\n")[1]
  if ends_with(path, ".py") or starts_with(first, "#!") and contains(first, "python") {
    return "python"
  }
  if ends_with(path, ".c") {
    return "c"
  }
}

# The bytes of the program: an executable with `as_native`, or a module.
# `asked` is the language for messages that the user wants, or nil.
fn compile(path, text, asked, runtime, as_native) {
  spoken = speak.language_for(asked, text, common.system_language())
  if kind(path, text) == "python" {
    return python(path, text, spoken, runtime, as_native)
  }
  return c(path, text, spoken, runtime, as_native)
}

fn python(path, text, spoken, runtime, as_native) {
  place = common.full_path(path)
  s = python_source.new_state(place, place)
  s.speak = spoken
  s.tell = complain
  p = python_program.read_program(s, text, runtime + "/python/library", common.drive() != "")
  return python_code.compile(p, runtime, as_native)
}

fn c(path, text, spoken, runtime, as_native) {
  s = c_source.new_state(runtime + "/c/include")
  s.speak = spoken
  s.tell = complain
  p = c_parser.parse(s, c_source.read(s, path, text))
  if s.errors > 0 {
    c_messages.show(s)
    exit(1)
  }
  bytes = c_code.compile(p, s, runtime, as_native)
  c_messages.show(s)
  if bytes == nil {
    exit(1)
  }
  return bytes
}
