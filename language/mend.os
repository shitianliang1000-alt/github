# Mending a program: the changes that its mistakes come with. Those of warnings
# are left to the person: the program would do something else than before.

import "check"
import "positions"

# One fix can show the next problem, but it has to end.
let ROUNDS = 100

# The program with everything mended that can be: {text, made}, where `made`
# are the changes that it took, each {line, before, after} with its line in the
# new text, in the order of the text. `page` and `asked` are the languages for
# messages, as in check.look_at.
fn mend(src, page, asked = nil) {
  made = []
  from_zero = positions.is_from_elsewhere(src)
  for round in 1..ROUNDS {
    fixes = []
    told = []
    look = check.look_at(src, page, asked)
    if from_zero and look.mistake == nil {
      # Now that the program can be read, once.
      from_zero = false
      fixes = check.from_zero(look, made)
    }
    if len(fixes) == 0 {
      for problem in look.problems {
        # One change may mend several problems.
        if not (problem.fixes in told) {
          push(told, problem.fixes)
          fixes = fixes + problem.fixes
        }
      }
    }
    next = apply(src, fixes, made)
    if next.text == src {
      break
    }
    src = next.text
    made = made + next.made
  }
  made = sorted(made, change => change.at)
  for change in made {
    change.line = len(split(src[1..change.at], "\n"))
  }
  return {text: src, made: made}
}

# The text with the fixes made, but for those that overlap others. A change
# says where it is in the new text, what was there, and what is there now. The
# changes made before move with the text.
fn apply(src, fixes, before) {
  out = []
  at = 0
  made = []
  size = 0
  places = map(before, change => change.at)
  for fix in sorted(fixes, f => f.start * 1000000000 + f.end) {
    if fix.start >= at {
      push(out, src[at + 1..fix.start])
      push(out, fix.text)
      size += fix.start - at
      # Where the first letter is.
      spaces = len(fix.text) + 1 - len(trim(fix.text + "."))
      if trim(fix.text) == "" {
        spaces = 0
      }
      push(made, {at: size + spaces, before: src[fix.start + 1..fix.end], after: without_end(fix.text)})
      size += len(fix.text)
      at = fix.end
      for i, change in before {
        if places[i] > fix.start {
          change.at += len(fix.text) - (fix.end - fix.start)
        }
      }
    }
  }
  push(out, src[at + 1..len(src)])
  return {text: join(out), made: made}
}

# A new line of the program without the end of the line.
fn without_end(text) {
  while ends_with(text, "\n") {
    text = text[1..-2]
  }
  return text
}
