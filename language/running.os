# What a program needs to run, for an editor that has several ways to run it:
#
#   input        it asks the person at the keyboard
#   permissions  it asks for permissions, or uses files
#   imports      it uses other files
#   windows      it has windows

import "draft"
import "languages"
import "lexer"
import "names"
import "natural"
import "windows"

let OPENING = map(filter(languages.FUNCTIONS, about => about.permission in ["files.read", "files.write"] and
  about.names[1] != "image"), about => about.names[1])
let WINDOW_FUNCTIONS = map(windows.FUNCTIONS, about => about.names[1])

fn needs_of(d) {
  found = {input: false, permissions: false, imports: false, windows: false}
  look(d, d.toks, found)
  return found
}

fn look(d, toks, found) {
  for i, kind in toks.kinds {
    val = toks.vals[i]
    if kind == "kw" {
      if val == "needs" {
        found.permissions = true
      } else if val == "import" {
        found.imports = true
      }
    } else if kind == "name" {
      name = function_named(d, val)
      if name == "input" {
        found.input = true
      } else if name in OPENING {
        found.permissions = true
      } else if name in WINDOW_FUNCTIONS {
        found.windows = true
      }
    } else if kind == "text" {
      for part in val {
        if part[1] == "code" {
          inside = lexer.new_tokens()
          draft.read(d, part[2], part[3], inside, [])
          look(d, inside, found)
        }
      }
    }
  }
}

# The function of Osumium that a word stands for; nil for the program's names.
fn function_named(d, word) {
  if has(d.own, word) {
    return nil
  }
  name = languages.canonical(word)
  if name == nil {
    known = natural.resolve(word, d.own)
    if known != nil and not known.own {
      return known.name
    }
  }
  return name
}
