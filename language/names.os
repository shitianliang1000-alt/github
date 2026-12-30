# The names a program defines, read from its tokens: what is assigned
# (x = …), declared (定数 x, 関数 f, クラス C), looped over, caught, imported
# as, the parameters of functions, the fields of classes and the keys of
# maps. That is enough to take apart words written without spaces, like
# リストに5 (リスト, に, 5), also in a program that is half written.

import "tree"

let BEFORE_NAME = ["let", "var", "fn", "for", "catch", "as", "class"]
let BEFORE_FIELD = ["\{", ",", "let", "var"]

# The names, as the keys of a map. Its values are true, "key" for one that is
# only written like the key of a map (x: 1), and "arrow" for one that only
# stands before => without parentheses.
fn defined_in(toks) {
  names = {}
  kinds = toks.kinds
  vals = toks.vals
  count = len(kinds)
  # How deep in { } the fields of each class around are.
  classes = []
  depth = 0
  # The brackets that are open, "map" for the { of one.
  open = []
  for i, kind in kinds {
    val = vals[i]
    if kind == "name" {
      next = sign_at(toks, i + 1)
      if next == "=" {
        names[val] = true
      } else if next == ":" {
        # In f(size: 20) it is something that f has.
        if len(open) > 0 and open[-1] == "map" {
          names[val] = get(names, val, "key")
        }
      } else if next == "=>" {
        if get(names, val) != true {
          names[val] = "arrow"
        }
      } else if len(classes) > 0 and classes[-1] == depth and i > 1 {
        # クラス 口座 { 持ち主, 残高 = 0 }
        if kinds[i - 1] == "nl" or vals[i - 1] in BEFORE_FIELD {
          names[val] = true
        }
      }
    } else if kind == "kw" and val in BEFORE_NAME {
      if i < count and kinds[i + 1] == "name" {
        names[vals[i + 1]] = true
      }
      if val == "for" and sign_at(toks, i + 2) == "," and i + 3 <= count {
        if kinds[i + 3] == "name" {
          names[vals[i + 3]] = true
        }
      }
      if val == "class" {
        push(classes, depth + 1)
      }
    } else if kind == "op" {
      if val in ["(", "["] {
        push(open, val)
      } else if val == "\{" {
        push(open, brace_at(toks, i))
      } else if val in [")", "]", "\}"] and len(open) > 0 {
        pop(open)
      }
      if val == "(" {
        note_parameters(toks, i, names)
      } else if val == "\{" {
        depth += 1
      } else if val == "\}" {
        if len(classes) > 0 and classes[-1] == depth {
          pop(classes)
        }
        depth = max(depth - 1, 0)
      }
    }
  }
  return names
}

# What a { begins: "map" for \{a: 1\}, or a block.
fn brace_at(toks, i) {
  i += 1
  while i < len(toks.kinds) and toks.kinds[i] == "nl" {
    i += 1
  }
  if sign_at(toks, i + 1) == ":" {
    return "map"
  }
  return "\{"
}

# The operator at a place among the tokens; nil if there is something else.
fn sign_at(toks, i) {
  if i >= 1 and i <= len(toks.kinds) and toks.kinds[i] == "op" {
    return toks.vals[i]
  }
  return nil
}

# Whether a token is the first of a statement.
fn is_first(toks, i) {
  return i == 1 or toks.kinds[i - 1] == "nl" or sign_at(toks, i - 1) in ["\{", "\}", ";"]
}

# Whether a name is called with only a block: row \{ … }
fn is_before_block(toks, i) {
  return sign_at(toks, i + 1) == "\{" and is_first(toks, i)
}

# At "(": the names in it are parameters after 関数 f and before =>.
fn note_parameters(toks, i, names) {
  kinds = toks.kinds
  vals = toks.vals
  of_function = false
  if i > 1 {
    if kinds[i - 1] == "kw" {
      of_function = vals[i - 1] == "fn"
    } else if kinds[i - 1] == "name" and i > 2 {
      of_function = kinds[i - 2] == "kw" and vals[i - 2] == "fn"
    }
  }
  inside = []
  level = 0
  j = i + 1
  while j <= len(kinds) {
    if kinds[j] == "op" {
      sign = vals[j]
      if sign in "([\{" {
        level += 1
      } else if sign in ")]\}" {
        if sign == ")" and level == 0 {
          break
        }
        level = max(level - 1, 0)
      }
    } else if kinds[j] == "name" and level == 0 {
      if sign_at(toks, j - 1) == "(" or sign_at(toks, j - 1) == "," {
        push(inside, vals[j])
      }
    }
    j += 1
  }
  if of_function or sign_at(toks, j + 1) == "=>" {
    for name in inside {
      names[name] = true
    }
  }
}

# The names of the files a program imports, tax for import "lib/tax.os" or
# what is after `as`, and the token of each.
fn imported(toks) {
  found = {}
  for i, kind in toks.kinds {
    if kind == "text" and i > 1 {
      parts = toks.vals[i]
      if toks.kinds[i - 1] == "kw" and toks.vals[i - 1] == "import" and
          len(parts) == 1 and parts[1][1] == "lit" {
        alias = nil
        at = i
        if i + 2 <= len(toks.kinds) and toks.vals[i + 1] == "as" {
          alias = toks.vals[i + 2]
          at = i + 2
        }
        found[tree.import_name({path: parts[1][2], alias: alias})] = at
      }
    }
  }
  return found
}

# The names right after a keyword.
fn after(toks, keyword) {
  found = {}
  for i, kind in toks.kinds {
    if kind == "name" and i > 1 {
      if toks.kinds[i - 1] == "kw" and toks.vals[i - 1] == keyword {
        found[toks.vals[i]] = true
      }
    }
  }
  return found
}
