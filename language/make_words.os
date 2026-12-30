# Writes language/words.os: the words of Osumium in its seven languages, and
# every message, as tables for the programs in this folder; and
# language/lesson.os, the text that teaches an AI to write Osumium. From the
# top of the repository:
#
#   osumium language/make_words.os
#
# The words come from docs/reference.md, the messages from
# language/messages.txt and the text from language/teaching.txt, so there is
# one place to change each of them.
needs files.read "."
needs files.write "./language"

let REFERENCE = "docs/reference.md"
let MESSAGES = "language/messages.txt"
let TARGET = "language/words.os"
let TEACHING = "language/teaching.txt"
let LESSON = "language/lesson.os"
let LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"]

# ------------------------------------------------------------ the reference

# The rows of the tables under a heading, without the row of titles: lists of
# cells. The headings are "## …", with "### …" inside some of them.
fn rows_under(text, heading) {
  rows = []
  inside = false
  titles = true
  for line in split_lines(text) {
    if starts_with(line, "## ") {
      inside = line == "## " + heading
    } else if inside {
      if starts_with(line, "| ") {
        if not titles {
          push(rows, split(line[3..len(line) - 2], " | "))
        }
        titles = false
      } else if not starts_with(line, "|--") {
        titles = true
      }
    }
  }
  return rows
}

# The words in a cell that are written `so`.
fn quoted(cell) {
  out = []
  for i, piece in split(cell, "`") {
    if i mod 2 == 0 {
      push(out, plain(piece))
    }
  }
  return out
}

# The names of the functions under each heading of the first table: [["Lists",
# ["push", …]], …].
fn groups(text) {
  lines = []
  names = []
  inside = false
  for line in split_lines(text) {
    if starts_with(line, "## ") {
      inside = contains(line, "/ Built-in functions")
    } else if inside and starts_with(line, "### ") {
      names = []
      # "### 数 / Numbers", "… / Files and environment (need …)"
      title = split(split(line, " / ")[2], " (")[1]
      push(lines, [title, names])
    } else if inside and starts_with(line, "| `") {
      push(names, split(only(line), "(")[1])
    }
  }
  return "[\n" + join(map(lines, group =>
    "  [" + literal(group[1]) + ", " + list_of(group[2]) + "]"
  ), ",\n") + "\n]"
}

fn plain(cell) {
  return replace(cell, "\\|", "|")
}

fn only(cell) {
  words = quoted(cell)
  if len(words) == 0 {
    return ""
  }
  return words[1]
}

# ----------------------------------------------------------- writing tables

# A text the way it is written in a program.
fn literal(text) {
  out = []
  for c in text {
    if c in "\"\\\{\}" {
      push(out, "\\" + c)
    } else if c == "\n" {
      push(out, "\\n")
    } else {
      push(out, c)
    }
  }
  return "\"" + join(out) + "\""
}

fn list_of(texts) {
  return "[" + join(map(texts, literal), ", ") + "]"
}

fn keywords(text) {
  lines = []
  for row in rows_under(text, "キーワード / Keywords") {
    push(lines, "  [" + join(map(row, cell => list_of(quoted(cell))), ", ") + "]")
  }
  return "[\n" + join(lines, ",\n") + "\n]"
}

fn functions(text) {
  about = {}
  for row in rows_under(text, "組み込み関数 / Built-in functions") {
    first = quoted(row[1])
    name = split(first[1], "(")[1]
    permission = ""
    if len(first) > 1 {
      permission = first[2]
    }
    about[name] = {
      sig: first[1], permission: permission, ja: plain(row[2]), en: plain(row[3]),
      example: only(row[4]), result: only(row[5]), others: []
    }
  }
  for row in rows_under(text, "ほかの言い方 / Other words") {
    about[only(row[1])].others = quoted(row[2])
  }
  lines = []
  for row in rows_under(text, "各言語での関数名 / Function names in each language") {
    a = about[only(row[1])]
    push(lines, "  \{\n    names: " + list_of(map(row, only)) + ",\n" +
      "    sig: " + literal(a.sig) + ", permission: " + literal(a.permission) + ",\n" +
      "    ja: " + literal(a.ja) + ",\n    en: " + literal(a.en) + ",\n" +
      "    example: " + literal(a.example) + ", result: " + literal(a.result) + ",\n" +
      "    others: " + list_of(a.others) + "\n  \}")
  }
  return "[\n" + join(lines, ",\n") + "\n]"
}

# --------------------------------------------------------------- messages

# \n is a new line, \\ a backslash.
fn unescape(text) {
  out = []
  i = 1
  while i <= len(text) {
    c = text[i]
    if c == "\\" and i < len(text) {
      i += 1
      c = text[i]
      if c == "n" {
        c = "\n"
      }
    }
    push(out, c)
    i += 1
  }
  return join(out)
}

# {English text: [Japanese, Chinese, …]}. A block of lines "en: …", "ja: …"
# is a message; "#" starts a note.
fn messages(text) {
  lines = []
  seen = {}
  english = nil
  others = []
  for line in split_lines(text + "\n\n") {
    if trim(line) == "" {
      if english != nil {
        check_message(english, others)
        if has(seen, english) {
          error("this message is there twice: " + english)
        }
        seen[english] = true
        push(lines, "  " + literal(english) + ": " + list_of(others))
      }
      english = nil
    } else if not starts_with(line, "#") {
      said = unescape(line[5..len(line)])
      if starts_with(line, "en: ") {
        english = said
        others = []
      } else if starts_with(line, LANGUAGES[len(others) + 2] + ": ") {
        push(others, said)
      } else {
        error("not the next language of a message: " + line)
      }
    }
  }
  return "\{\n" + join(lines, ",\n") + "\n\}"
}

# A message is in every language, with the same values, and with a space at
# its beginning or end where the English has one.
fn check_message(english, others) {
  if len(others) != len(LANGUAGES) - 1 {
    error("this message is not in every language: " + english)
  }
  for i, said in others {
    if shape_of(said) != shape_of(english) {
      error("this message has other values or spaces in " + LANGUAGES[i + 1] + ": " + english)
    }
  }
}

# Which values a message shows, and whether it begins and ends with a space:
# "\{\}" is the next value, "\{1\}" a given one, and "\{\{" a brace.
fn shape_of(text) {
  values = []
  coming = 0
  for piece in split(replace(replace(text, "\{\{", ""), "\}\}", ""), "\{")[2..-1] {
    number = split(piece, "\}")[1]
    if number == "" {
      number = str(coming)
      coming += 1
    }
    push(values, number)
  }
  return [sorted(unique(values)), trim(text[1]) == "", trim(text[-1]) == ""]
}

# The lines of the text for AIs, and the table of its words.
fn lesson(text) {
  parts = split(text, "\n==== words\n")
  rows = []
  seen = {}
  for line in split_lines(parts[2]) {
    row = map(split(line, " | "), trim)
    if len(row) != len(LANGUAGES) or has(seen, row[1]) {
      error("not a word in seven languages, or there twice: " + line)
    }
    seen[row[1]] = true
    push(rows, list_of(row))
  }
  return ["let LINES = [\n  " + join(map(split_lines(parts[1]), literal), ",\n  ") + "\n]",
    "let WORDS = [\n  " + join(rows, ",\n  ") + "\n]"]
}

reference = read_text(REFERENCE)
write_text(TARGET, join([
  "# The words of Osumium in its seven languages, and its messages. Written by",
  "# language/make_words.os from docs/reference.md and language/messages.txt.",
  "# Do not edit it here.",
  "",
  "# The languages, in the order the tables have them.",
  "let LANGUAGES = " + list_of(LANGUAGES),
  "",
  "# How each keyword is written in each language. An empty list: the language",
  "# has no word for it.",
  "let KEYWORDS = " + keywords(reference),
  "",
  "# The built-in functions: the name in each language (\"\" where the English one",
  "# is used), how it is called, the permission it needs, what it does, an",
  "# example with its result, and other words for it.",
  "let FUNCTIONS = " + functions(reference),
  "",
  "# Which of them belong together.",
  "let GROUPS = " + groups(reference),
  "",
  "# What Osumium says: the English text, and the same in the other languages.",
  "let MESSAGES = " + messages(read_text(MESSAGES))
], "\n") + "\n")
write_text(LESSON, join([
  "# The text of language/teaching.txt, for language/teaching.os. Written by",
  "# language/make_words.os. Do not edit it here.",
  "",
  join(lesson(read_text(TEACHING)), "\n\n")
], "\n") + "\n")
print("wrote", TARGET, LESSON)
