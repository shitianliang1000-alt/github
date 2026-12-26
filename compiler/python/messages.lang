# Messages about programs written in Python, the way Python shows them, and
# below them an explanation in the reader's language.

import "../speak"
import "hints"

# Shows what is wrong with how the program is written: {kind, text, line,
# col, end_line, end_col}. Lines count from 1, columns from 0.
fn show(s, e) {
  out = []
  if get(s, "within") != nil {
    # The file is one that others import.
    push(out, "Traceback (most recent call last):")
    for u in s.within {
      line = u.at.a.line
      push(out, "  File \"" + u.s.name + "\", line " + line + ", in <module>")
      push(out, "    " + trim(u.s.lines[line]))
    }
  }
  push(out, "  File \"" + s.name + "\", line " + e.line)
  source = ""
  if e.line >= 1 and e.line <= len(s.lines) {
    source = s.lines[e.line]
    if len(source) > 999 {
      source = source[1..999]
    }
  }
  line = strip_end(source)
  shown = strip_start(line)
  spaces = len(line) - len(shown)
  first = e.col + 1
  last = first
  if e.end_line == e.line {
    if e.end_col >= 0 {
      last = e.end_col + 1
    }
  } else {
    last = len(line) + 1
  }
  # The line has one more character: its end.
  if len(source) > 0 {
    if first > len(source) + 1 {
      first = len(line) + 1
    }
    if last > len(source) + 1 {
      last = len(line) + 1
    }
  }
  if first >= last {
    last = first + 1
  }
  from = first - 1 - spaces
  if source != "" or e.line < len(s.lines) {
    push(out, "    " + shown)
    if from >= 0 {
      push(out, "    " + blanks(shown, from) + repeated("^", last - first))
    }
  }
  push(out, e.kind + ": " + e.text)
  hint = hints.of(s.speak, e)
  if hint != nil {
    push(out, hint)
  }
  tell = s.tell
  tell(join(out, "\n"))
}

fn strip_end(line) {
  n = len(line)
  while n >= 1 and line[n] == "\n" {
    n -= 1
  }
  return line[1..n]
}

fn strip_start(line) {
  i = 1
  while i <= len(line) and (line[i] == " " or code_point(line[i]) == 12) {
    i += 1
  }
  return line[i..len(line)]
}

# As much space as the first n characters of a line take.
fn blanks(line, n) {
  out = []
  for i in 1..n {
    if i <= len(line) and line[i] == "\t" {
      push(out, "\t")
    } else {
      push(out, " ")
    }
  }
  return join(out, "")
}

fn repeated(text, n) {
  out = []
  repeat n {
    push(out, text)
  }
  return join(out, "")
}
