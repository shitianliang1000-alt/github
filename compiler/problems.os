# Shows what is wrong with a program before it runs, the way it is shown when
# something goes wrong while it runs (see show_source in ../runtime/core.os):
#
#   error[name]: 'lenn' is never defined
#     --> words.os:1:7
#     |
#   1 | print(lenn("abc"))
#     |       ^^^^
#     = hint: did you mean 'len'?

import "../language/messages"
import "../language/unseen"
import "../runtime/widths"

# `p` is a problem as language/check.os describes it, and `text` the program
# in the file of this name.
fn show(p, name, text) {
  complain(described(p, name, text, (what, how) => painted(what, how, 2)))
}

# `paint` gives a text its color.
fn described(p, name, text, paint) {
  head = messages.say(p.level)
  if p.kind != nil {
    head += "[" + p.kind + "]"
  }
  color = RED
  if p.level == "warning" {
    color = YELLOW
  }
  before = split(text[1..p.start], "\n")
  line = shown_line(text, p.start - len(before[-1]))
  number = str(len(before))
  gap = repeated(" ", len(number))
  column = min(len(before[-1]), len(line))
  if p.end == p.start + 1 and column < len(line) and unseen.is_hidden(code_point(line[column + 1])) {
    line = line[1..column] + "�" + line[column + 2..len(line)]
  }
  line = seen(line)
  marked = line[column + 1..min(column + p.end - p.start, len(line))]
  bar = paint("|", BLUE)
  lines = [
    paint(head, color) + paint(": " + p.message, "1"),
    gap + " " + paint("-->", BLUE) + " " + name + ":" + number + ":" + str(len(before[-1]) + 1),
    gap + " " + bar,
    paint(number + " |", BLUE) + " " + replace(line, "\t", "    "),
    gap + " " + bar + " " + repeated(" ", width(line[1..column])) +
      paint(repeated("^", max(width(marked), 1)), color)
  ]
  if p.hint != nil {
    push(lines, "  = " + paint(messages.say("hint"), "1;36") + ": " + p.hint)
  }
  return join(lines, "\n")
}

# A part of a program as it can be shown: what nobody sees gets a place, and
# nothing turns the letters after it. What makes one picture of several stays.
fn seen(text) {
  return join(map(chars(text), c => {
    if unseen.is_hidden(code_point(c)) and not (c in HARMLESS) { "�" } else { c }
  }))
}

let HARMLESS = ["\t", "\n", "\u{200c}", "\u{200d}", "\u{fe0e}", "\u{fe0f}"]

# Colors of a terminal, the first two bold.
let RED = "1;31"
let YELLOW = "1;33"
let BLUE = "34"

# A text with a color, when what goes to the errors (2) or the output (1) may
# have one.
fn painted(text, color, file) {
  if not has_colors(file) {
    return text
  }
  escape = from_code_point(27)
  return escape + "[" + color + "m" + text + escape + "[0m"
}

# What went well is green, and what did not is red.
fn good(text, file = 1) {
  return painted(text, "32", file)
}

fn bad(text, file = 1) {
  return painted(text, "31", file)
}

# Ends the command because a file is no text.
fn no_text(name) {
  complain("osumium: " + messages.say(
    "'\{}' cannot be read as text (save it as UTF-8, Shift_JIS or UTF-16)", [name]))
  exit(1)
}

# The line of the text that has `start` characters before it.
fn shown_line(text, start) {
  end = start
  while end < len(text) and text[end + 1] != "\n" {
    end += 1
  }
  while end > start and text[end] == "\r" {
    end -= 1
  }
  return text[start + 1..end]
}

fn repeated(text, times) {
  if times < 1 {
    return ""
  }
  return text * times
}

# How many columns of a terminal a text takes. A tab is shown as four spaces.
fn width(text) {
  columns = 0
  for ch in text {
    if ch == "\t" {
      columns += 4
    } else {
      columns += widths.of_letter(code_point(ch))
    }
  }
  return columns
}

# After the problems of a program that is not run because of them.
fn not_run(count) {
  if messages.is_one(count) {
    complain(messages.say("not run: \{\} problem found.", [count]))
  } else {
    complain(messages.say("not run: \{\} problems found.", [count]))
  }
}
