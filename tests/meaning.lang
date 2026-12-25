# Translating a program must not change what it means. For each program named
# after this file, its meaning is compared with that of its translations into
# all seven languages. Run by tests/language.mjs.

needs files.read "."

import "../language/meaning" as meaning
import "../language/rewrite" as rewrite
import "../language/words" as words

fn text_if_there(file) {
  if file_exists(file) {
    return read_text(file)
  }
}

programs = 0
translations = 0
for path in args() {
  src = read_text(path)
  want = meaning.of(src)
  if starts_with(want, "MISTAKE") {
    continue
  }
  programs += 1
  pieces = split(path, "/")
  folder = ""
  if len(pieces) > 1 {
    folder = join(pieces[1..len(pieces) - 1], "/") + "/"
  }
  for language in words.LANGUAGES {
    result = rewrite.translate(src, language, text_if_there, folder)
    translations += 1
    if result.mistake != nil {
      print("FAIL " + path + " to " + language + ": " + result.mistake.message)
    } else if meaning.of(result.text) != want {
      print("FAIL " + path + " to " + language + " means something else:\n" + result.text)
    }
  }
}
print("{programs} programs, {translations} translations checked")
