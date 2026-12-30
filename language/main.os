# Answers one question an editor has about a program (see editor.os):
#
#   main.os colors en 0 PROGRAM
#
# The arguments are the question, the language of the person reading, the
# place of the cursor and the text of the program; then for `translate` and
# `parts` the language that it should be in, for `explain` the names and the
# texts of files that it imports, and for `add` what to put in, perhaps with
# the name of a file.

import "editor"

question = args()[1]
language = args()[2]
place = num(args()[3])
src = args()[4]
if question == "colors" {
  print(editor.color_list(src))
} else if question == "swatches" {
  print(editor.swatch_list(src))
} else if question == "problems" {
  print(editor.problem_list(src, language))
} else if question == "program" {
  print(editor.program_json(src))
} else if question == "mend" {
  print(editor.mended(src, language))
} else if question == "complete" {
  print(editor.completion(src, language, place))
} else if question == "help" {
  print(editor.help_at(src, language, place))
} else if question == "signature" {
  print(editor.signature_json(src, language, place))
} else if question == "definition" {
  print(editor.definition_json(src, language, place))
} else if question == "symbols" {
  print(editor.symbol_list(src))
} else if question == "needs" {
  print(editor.needs_json(src))
} else if question == "language" {
  print(editor.language_json(src, language))
} else if question == "explain" {
  print(editor.explanation(src, language, args()[5..len(args())]))
} else if question == "parts" {
  print(editor.library_json(args()[5], language))
} else if question == "lesson" {
  print(editor.lesson_json(language))
} else if question == "add" {
  print(editor.addition_json(src, language, place, args()[5], args()[6..len(args())]))
} else if question == "look" {
  print(editor.look_json(src, language, place))
} else if question == "translate" {
  print(editor.translation(src, language, args()[5]))
} else {
  error("nobody knows the question " + question)
}
