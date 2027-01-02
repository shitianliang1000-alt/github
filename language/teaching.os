# The text that teaches an AI to write programs in Osumium, which `osumium help ai`
# prints. It is in English, and its programs are in the language of the person
# who asks. language/teaching.txt has it, with marks in it:
#
#   ‹name›           a word from the table at the end of that file
#   ⟦code⟧           code in a line of text
#   %functions a b   what these functions do, one in each line
#   %names … : a b   only their names
#   %sentences a b   the Japanese sentences for these functions and keywords
#   %only ja         what comes up to %end is only for this language, and its
#                    programs are written in it; %except ja is for the others
#
# language/make_words.os makes language/lesson.os of it.

import "languages"
import "lesson"
import "phrasebook"
import "rewrite"
import "translate"

# Stands for "…" while code is translated.
let ANYTHING = "anything_at_all"

fn text(language) {
  own = {}
  for row in lesson.WORDS {
    own[row[1]] = row[languages.place(language)]
  }
  out = []
  program = nil
  # After %only: true when that is this language. After %except: false for it.
  here = true
  written = false
  for line in lesson.LINES {
    if starts_with(line, "%only ") {
      written = true
      here = ends_with(line, " " + language)
      continue
    } else if starts_with(line, "%except ") {
      here = not ends_with(line, " " + language)
      continue
    } else if line == "%end" {
      written = false
      here = true
      continue
    } else if not here {
      continue
    }
    line = with_words(line, own)
    if program != nil {
      if line == "```" {
        if written {
          out = out + program
        } else {
          push(out, program_in(join(program, "\n"), language))
        }
        push(out, line)
        program = nil
      } else {
        push(program, line)
      }
    } else if starts_with(line, "```osumium") {
      push(out, "```osumium")
      program = []
    } else if starts_with(line, "```") {
      push(out, split(line, " ")[1])
    } else if starts_with(line, "%functions ") {
      for english in split(line, " ")[2..-1] {
        push(out, about(languages.ABOUT[english], language))
      }
    } else if starts_with(line, "%sentences ") {
      for name in split(line, " ")[2..-1] {
        said = map(phrasebook.SHOWN[name], sentence => "`" + sentence + "`")
        push(out, "- " + name + ": " + join(said, ", "))
      }
    } else if starts_with(line, "%names ") {
      parts = split(line[8..len(line)], ": ")
      names = map(split(parts[2], " "), english => "`" + languages.name_in(english, language) + "`")
      push(out, parts[1] + ": " + join(names, ", ") + ".")
    } else {
      push(out, with_code(line, language))
    }
  }
  return join(out, "\n")
}

fn with_words(line, own) {
  pieces = split(line, "‹")
  out = [pieces[1]]
  for piece in pieces[2..-1] {
    end = index_of(piece, "›")
    word = piece[1..end - 1]
    if not has(own, word) {
      error("language/teaching.txt has no word for ‹" + word + "›")
    }
    push(out, own[word])
    push(out, piece[end + 1..len(piece)])
  }
  return join(out)
}

fn with_code(line, language) {
  pieces = split(line, "⟦")
  out = [pieces[1]]
  for piece in pieces[2..-1] {
    end = index_of(piece, "⟧")
    push(out, "`" + in_language(piece[1..end - 1], language) + "`")
    push(out, piece[end + 1..len(piece)])
  }
  return join(out)
}

# Code in a line of text may be a part of a program: "for i in 1..3 \{", or
# "repeat 3 \{ … \}". What cannot be read as one is written word by word.
fn in_language(code, language) {
  if language == "en" {
    return code
  }
  whole = replace(code, "…", ANYTHING)
  is_open = ends_with(whole, "\{")
  if is_open {
    whole = whole + "\n\}"
  }
  made = rewrite.translate(whole, language, no_file, "").text
  if made == nil {
    return translate.translated(code, language, {})
  }
  lines = filter(split_lines(made), line => not starts_with(line, "# lang:"))
  if is_open {
    pop(lines)
  }
  return replace(join(lines, "\n"), ANYTHING, "…")
}

fn program_in(src, language) {
  if language == "en" {
    return src
  }
  made = rewrite.translate(src, language, no_file, "")
  if made.mistake != nil {
    error(made.mistake.message + "\n" + src)
  }
  return made.text
}

fn no_file(name) {
  return nil
}

fn about(entry, language) {
  return "- `" + languages.signature(entry, language) + "`: " + entry.en
}
