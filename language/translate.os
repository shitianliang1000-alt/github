# Writes code with the words of another language, one by one: keywords, the
# names of functions, and pi. The words stay in their order.

import "designing"
import "languages"
import "lexer"
import "../runtime/designs"

# Pi, where it has a name of its own.
let PI = {ja: "円周率", zh: "圆周率", ko: "원주율"}
let READ = languages.keywords_in(["ja"])

# `more` has other words, and what each of them becomes.
fn translated(code, language, more) {
  toks = lexer.tokenize(code, 0, len(code), READ).toks
  out = []
  at = 0
  for i, kind in toks.kinds {
    new = translated_word(kind, toks.vals[i], language, more)
    if designing.property_at(toks, i, more) != nil {
      # heading("Menu", size: 34)
      property = designs.property(toks.vals[i])
      if property != nil {
        new = designs.name_for(property, language)
      }
    }
    if new != nil {
      push(out, code[at + 1..toks.starts[i]])
      push(out, new)
      at = toks.ends[i]
    }
  }
  push(out, code[at + 1..len(code)])
  return join(out)
}

# nil for what stays as it is.
fn translated_word(kind, val, language, more) {
  if kind == "kw" {
    return languages.spelled_in(val, language)
  }
  if kind == "name" {
    if has(more, val) {
      return more[val]
    }
    if languages.is_constant(val) {
      return pi_in(language)
    }
    english = languages.canonical(val)
    if english != nil {
      return languages.name_in(english, language)
    }
  }
  # A text that is one word: test "name".
  if kind == "text" and len(val) == 1 and val[1][1] == "lit" and has(more, val[1][2]) {
    return quoted(more[val[1][2]], language)
  }
  return nil
}

# A text the way it is written in a program in this language.
fn quoted(text, language) {
  text = replace(replace(text, "\\", "\\\\"), "\{", "\\\{")
  if language == "ja" and not contains(text, "」") {
    return "「" + text + "」"
  }
  return "\"" + replace(text, "\"", "\\\"") + "\""
}

fn pi_in(language) {
  return get(PI, language, "pi")
}
