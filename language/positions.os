# Positions in programs of people who count from 0, as Python, JavaScript and C
# do: what has to change where Osumium counts from 1.

import "languages"
import "tree"

# Functions of Osumium that tell another function where an item is.
let TELL_WHERE = ["map", "filter", "any", "all", "count"]
# Functions whose second argument is a position.
let TAKE_A_POSITION = ["insert", "pop"]
# How lines start that nobody writes in Osumium; the second ones are only sure of
# a line that ends as in C.
let STARTS = ["const ", "console.log(", "#include", "System.out."]
let DECLARED = ["public ", "private ", "using ", "int ", "float ", "double ", "String ", "char ", "auto ", "for ("]
# Lines that end with a colon in Python, by how they start.
let BLOCKS = [
  "def ", "for ", "while ", "if ", "elif ", "else:", "try:", "except", "finally:", "with ", "class ", "async "
]

# Whether a program is written in another language, so that all of its
# positions are counted from 0. One slip is not enough.
fn is_from_elsewhere(src) {
  found = false
  for line in split(src, "\n") {
    text = trim(line)
    if ends_with(text, "\{") and any(["if ", "for ", "while "], word => starts_with(text, word)) and
        text[index_of(text, " ") + 1] != "(" {
      # A block of Osumium: the rest may be too.
      return false
    }
    if ends_with(text, ":") and any(BLOCKS, start => starts_with(text, start)) or
        starts_with(text, "import ") and not contains(text, "\"") or
        starts_with(text, "from ") and contains(text, " import ") or
        any(STARTS, start => starts_with(text, start)) or
        any([";", "\{"], sign => ends_with(text, sign)) and any(DECLARED, start => starts_with(text, start)) or
        any(["(f\"", " f\"", "(f'", " f'", "(`", " `"], sign => contains(text, sign)) {
      found = true
    }
  }
  return found
}

# The whole number that a node shows, or nil.
fn whole(src, node) {
  if node.k != "num" or node.unit != nil {
    return nil
  }
  text = src[node.start + 1..node.end]
  if text == "" or not all(chars(text), c => c in "0123456789") {
    return nil
  }
  return num(text)
}

fn change(start, end, text) {
  return {start: start, end: end, text: text}
}

# What to change in a whole program of another language: its written positions,
# and the numbers that a function gets beside each item. `made` are the changes
# that have been made so far, as mend.os keeps them: a position that one of
# them wrote is right already. `asks` is as in elsewhere.os.
fn from_zero(src, nodes, made, asks) {
  found = []
  # Where functions end that get the pairs of a map: [1] is the value there.
  of_pairs = [0]
  tree.walk(nodes, node => {
    if node.k == "index" and node.start >= of_pairs[1] {
      n = whole(src, node.b)
      if n != nil and not is_ours(made, node.b.start, "[" + str(n) + "]") {
        push(found, change(node.b.start, node.b.end, str(n + 1)))
      }
    }
    if node.k in ["call", "method"] {
      items = node.args
      if node.k == "method" {
        items = [node.a] + node.args
      }
      english = asks.english(node)
      if len(items) > 1 and english != nil {
        if english in ["sort", "sorted"] and items[2].k == "lambda" and is_pairs(items[1]) {
          of_pairs[1] = items[2].end
        }
        n = whole(src, items[2])
        if english in TAKE_A_POSITION and n != nil {
          push(found, change(items[2].start, items[2].end, str(n + 1)))
        }
        if english in TELL_WHERE and items[2].k == "lambda" and len(items[2].params) == 2 and
            not asks.is_map(items[1]) {
          changes = uses(src, items[2].body, items[2].params[2])
          if changes != nil {
            for c in changes {
              push(found, c)
            }
          }
        }
      }
    }
  })
  return found
}

# Object.entries(m)
fn is_pairs(node) {
  return node.k == "method" and node.name == "entries" and node.a.k == "name" and node.a.name == "Object"
}

# Whether a place is in a text that an earlier change wrote by itself.
fn is_ours(made, at, text) {
  return any(made, m => at >= m.at and at < m.at + len(m.after) and contains(m.after, text) and
    not contains(m.before, text))
}

# The other written positions of the same list, for one that has [0]: whoever
# writes row[0] means the second one with row[1].
fn beside(src, nodes, given) {
  name = src[given.start + 1..given.end]
  found = []
  tree.walk(nodes, node => {
    if node.k == "index" and src[node.a.start + 1..node.a.end] == name {
      n = whole(src, node.b)
      if n != nil {
        push(found, change(node.b.start, node.b.end, str(n + 1)))
      }
    }
  })
  return found
}

# ------------------------------------------------------------------- loops

# Whether the numbers that a loop goes through are positions: rows[i]
fn is_position(nodes, name) {
  found = {yes: false}
  tree.walk(nodes, node => {
    if node.k == "index" and is_sum(node.b, name) {
      found.yes = true
    }
  })
  return found.yes
}

# name, name + 1, 2 + name, name - n
fn is_sum(node, name) {
  if node.k == "name" {
    return node.name == name
  }
  if node.k != "bin" or not (node.op in ["+", "-"]) {
    return false
  }
  if is_sum(node.a, name) {
    return not has_name(node.b, name)
  }
  return node.op == "+" and is_sum(node.b, name) and not has_name(node.a, name)
}

fn has_name(node, name) {
  found = {yes: false}
  tree.walk([node], e => {
    if e.k == "name" and e.name == name {
      found.yes = true
    }
  })
  return found.yes
}

# What to change where `name` is used, which now counts from 1 and not from 0:
# positions stay, name + 1 is name, and name == 0 is name == 1. Nil when the
# program changes it.
fn uses(src, nodes, name) {
  s = {src: src, name: name, changes: [], sure: true}
  for node in nodes {
    look(s, node, nil)
  }
  if not s.sure {
    return nil
  }
  return s.changes
}

fn look(s, node, parent) {
  k = node.k
  if k == "name" {
    if node.name == s.name {
      text = s.name + " - 1"
      if parent != nil and parent.k in ["bin", "cmp", "neg", "not", "convert", "method", "field", "range", "index"] {
        text = "(" + text + ")"
      }
      push(s.changes, change(node.start, node.end, text))
    }
    return nil
  }
  if k == "assign" and node.target.k == "name" and node.target.name == s.name or
      k == "let" and node.name == s.name {
    s.sure = false
    return nil
  }
  if k == "index" {
    look(s, node.a, node)
    if not is_sum(node.b, s.name) and node.b.k != "range" and has_name(node.b, s.name) {
      look(s, node.b, node)
      push(s.changes, change(node.b.end, node.b.end, " + 1"))
    }
    return nil
  }
  if k == "method" {
    look(s, node.a, node)
    for arg in node.args {
      look(s, arg, nil)
    }
    return nil
  }
  if k == "for" and (node.a == s.name or node.b == s.name) {
    look(s, node.iter, node)
    return nil
  }
  if k in ["fn", "lambda"] and s.name in node.params {
    return nil
  }
  if k == "bin" and node.op in ["+", "-"] and is_name(s, node.a) {
    n = whole(s.src, node.b)
    if n != nil {
      note_sum(s, node, n)
      return nil
    }
  }
  if k == "bin" and node.op == "+" and is_name(s, node.b) and whole(s.src, node.a) == 1 {
    push(s.changes, change(node.start, node.end, s.name))
    return nil
  }
  if k == "cmp" and len(node.items) == 2 {
    for i in 1..2 {
      n = whole(s.src, node.items[3 - i])
      if is_name(s, node.items[i]) and n != nil {
        push(s.changes, change(node.items[3 - i].start, node.items[3 - i].end, str(n + 1)))
        return nil
      }
    }
  }
  for part in tree.parts_of(node) {
    look(s, part, node)
  }
}

fn is_name(s, node) {
  return node.k == "name" and node.name == s.name
}

# i + 1 is i now, i + 3 is i + 2, and i - 1 is i - 2.
fn note_sum(s, node, n) {
  if node.op == "-" {
    push(s.changes, change(node.b.start, node.b.end, str(n + 1)))
  } else if n == 1 {
    push(s.changes, change(node.start, node.end, s.name))
  } else if n > 1 {
    push(s.changes, change(node.b.start, node.b.end, str(n - 1)))
  }
}

# The text between two places with changes made in it.
fn with_changes(src, start, end, changes) {
  text = ""
  at = start
  for c in sorted(changes, c => c.start) {
    if c.start >= at and c.end <= end {
      text += src[at + 1..c.start] + c.text
      at = c.end
    }
  }
  return text + src[at + 1..end]
}
