# What Osumium says about programs, in the language of the person reading it.

import "languages"
import "words"

# A message in the reader's language. In the text, {} stands for the next
# value and {0}, {1} … for a given one, so that a translation can put
# them in another order; {{ and }} are braces.
fn say(text, values = []) {
  return fill(template(text), values)
}

# The same without the values.
fn template(text) {
  return in_language(text, languages.NOW.reader)
}

# The same in the language that the program at hand is written in.
fn in_own_words(text) {
  return in_language(text, languages.NOW.writer)
}

fn in_language(text, language) {
  k = languages.place(language)
  others = get(words.MESSAGES, text)
  if k == 1 or others == nil {
    return text
  }
  return others[k - 1]
}

fn fill(text, values) {
  if not contains(text, "\{") and not contains(text, "\}") {
    return text
  }
  out = []
  next = 1
  i = 1
  n = len(text)
  while i <= n {
    c = text[i]
    if (c == "\{" or c == "\}") and i < n and text[i + 1] == c {
      push(out, c)
      i += 2
    } else if c == "\{" {
      if text[i + 1] == "\}" {
        push(out, str(values[next]))
        next += 1
        i += 2
      } else {
        push(out, str(values[code_point(text[i + 1]) - 47]))
        i += 3
      }
    } else {
      push(out, c)
      i += 1
    }
  }
  return join(out)
}

# That a constant cannot be changed, with places for its name and the word that
# makes constants. A program in the reader's language declares it with that
# language's word for "constant" (定数, constante), which nobody has to read
# twice.
fn for_constants() {
  reader = languages.NOW.reader
  if reader != languages.ENGLISH and languages.spelled("let") in languages.spellings("let", reader) {
    return "'\{\}' is a constant and cannot be changed"
  }
  return "'\{\}' is a constant (\{\}) and cannot be changed"
}

# Whether a number of things takes the singular. French counts zero as one.
fn is_one(count) {
  return count == 1 or (count == 0 and languages.NOW.reader == "fr")
}

# "no errors", "1 error", "2 errors".
fn errors(count) {
  if count == 0 {
    return say("no errors")
  }
  if count == 1 {
    return say("1 error")
  }
  return say("\{\} errors", [count])
}

fn warnings(count) {
  if count == 0 {
    return say("no warnings")
  }
  if count == 1 {
    return say("1 warning")
  }
  return say("\{\} warnings", [count])
}

fn problems(count) {
  if count == 0 {
    return say("no problems")
  }
  if count == 1 {
    return say("1 problem")
  }
  return say("\{\} problems", [count])
}

# Things one after another, the way the reader's language lists them.
fn listed(items) {
  if languages.NOW.reader in ["ja", "zh"] {
    return join(items, "、")
  }
  return join(items, ", ")
}
