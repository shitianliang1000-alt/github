# What a program means: its tree as a text, with the names of Osumium in English
# and without places. Programs with the same text do the same, so this is what
# tells whether a translation kept the meaning. For a program with a mistake it
# starts with "MISTAKE".

import "designing"
import "detect"
import "languages"
import "natural"
import "parser"
import "permissions"
import "tree"
import "../runtime/designs"
import "../runtime/units"

fn of(src) {
  c = detect.begin(src, "en")
  if c.mistake != nil {
    return "MISTAKE " + c.mistake.message + " at " + str(c.mistake.start)
  }
  found = parser.parse(src, c.toks, c.keywords)
  if found.mistake != nil {
    return "MISTAKE " + found.mistake.message + " at " + str(found.mistake.start)
  }
  w = {
    own: tree.defined_in(found.tree),
    fields: tree.members_of(found.tree, true) + tree.keys_of(found.tree)
  }
  return block(w, found.tree)
}

fn block(w, nodes) {
  return "\{" + join(map(nodes, node => shown(w, node)), "; ") + "\}"
}

fn maybe(w, node) {
  if node == nil {
    return "-"
  }
  return shown(w, node)
}

fn list_of(w, nodes) {
  return join(map(nodes, node => maybe(w, node)), " ")
}

fn quoted(text) {
  return "\"" + replace(replace(text, "\\", "\\\\"), "\n", "\\n") + "\""
}

# A name where a value is read.
fn value_name(w, name) {
  if has(w.own, name) {
    return name
  }
  english = languages.canonical(name)
  if english != nil {
    return "@" + english
  }
  if languages.is_constant(name) {
    return "@pi"
  }
  return "?" + name
}

# The name of a function that is called.
fn called_name(w, name) {
  if has(w.own, name) or languages.canonical(name) != nil {
    return value_name(w, name)
  }
  found = natural.resolve(name, w.own)
  if found == nil {
    return "?" + name
  }
  if found.own {
    return found.name
  }
  return "@" + found.name
}

# x.name: a field, or a function.
fn member_name(w, name, called) {
  if has(w.fields, name) or has(w.own, name) {
    return name
  }
  if called {
    return called_name(w, name)
  }
  english = languages.canonical(name)
  if english != nil {
    return "@" + english
  }
  return name
}

fn unit_text(terms) {
  if terms == nil {
    return ""
  }
  return " [" + join(map(terms, t => t[1].name + "^" + str(t[2])), " ") + "]"
}

fn function_text(w, f) {
  out = "("
  for i, p in f.params {
    if i > 1 {
      out += " "
    }
    out += p
    if f.defaults[i] != nil {
      out += "=" + shown(w, f.defaults[i])
    }
  }
  return out + ") " + block(w, f.body)
}

fn given(w, e) {
  if e.k == "named" and designs.property(e.name) != nil {
    return "@" + designs.property(e.name) + ": " + shown(w, e.a)
  }
  return maybe(w, e)
}

fn shown(w, node) {
  k = node.k
  if k == "name" {
    return value_name(w, node.name)
  }
  if k == "num" {
    return str(parser.number_of(node.text) * node.number) + unit_text(node.unit)
  }
  if k == "text" {
    return quoted(node.v)
  }
  if k == "interp" {
    parts = []
    for part in node.parts {
      if has(part, "code") {
        push(parts, shown(w, part.code))
      } else {
        push(parts, quoted(part.lit))
      }
    }
    return "(interp " + join(parts, " ") + ")"
  }
  if k == "bool" {
    return str(node.v)
  }
  if k == "date" {
    return node.text
  }
  if k in ["nil", "self", "break", "continue"] {
    return k
  }
  if k in ["neg", "not", "percent"] {
    return "(" + k + " " + shown(w, node.a) + ")"
  }
  if k in ["and", "or", "index"] {
    return "(" + k + " " + shown(w, node.a) + " " + shown(w, node.b) + ")"
  }
  if k == "bin" or k == "range" {
    return "(" + node.op + " " + shown(w, node.a) + " " + shown(w, node.b) + ")"
  }
  if k == "cmp" {
    out = "(cmp " + shown(w, node.items[1])
    for i, op in node.ops {
      out += " " + op + " " + shown(w, node.items[i + 1])
    }
    return out + ")"
  }
  if k == "convert" {
    return "(-> " + shown(w, node.a) + unit_text(node.unit) + ")"
  }
  if k == "list" {
    return "[" + list_of(w, node.items) + "]"
  }
  if k == "map" {
    out = []
    for i, key in node.keys {
      push(out, quoted(key) + ": " + shown(w, node.values[i]))
    }
    return "(map " + join(out, ", ") + ")"
  }
  if k == "call" {
    if node.f.k == "name" {
      f = called_name(w, node.f.name)
    } else {
      f = shown(w, node.f)
    }
    if node.f.k == "name" and designing.thing_of(node.f.name, w.own) != nil {
      # heading("Menu", size: 34): each language has its names for these.
      return "(call " + f + " " + join(map(node.args, e => given(w, e)), " ") + ")"
    }
    return "(call " + f + " " + list_of(w, node.args) + ")"
  }
  if k == "named" {
    return node.name + ": " + shown(w, node.a)
  }
  if k == "field" {
    return "(. " + shown(w, node.a) + " " + member_name(w, node.name, false) + ")"
  }
  if k == "method" {
    return "(. " + shown(w, node.a) + " " + member_name(w, node.name, true) + "() " +
      list_of(w, node.args) + ")"
  }
  if k == "lambda" {
    return "(fn " + function_text(w, node) + ")"
  }
  if k == "match" {
    out = "(match " + shown(w, node.a)
    for arm in node.arms {
      out += " (" + list_of(w, arm.patterns) + " => " + block(w, arm.body) + ")"
    }
    return out + ")"
  }
  # Statements.
  if k == "expr" {
    return shown(w, node.e)
  }
  if k == "let" {
    word = "var"
    if node.constant {
      word = "let"
    }
    return "(" + word + " " + node.name + " " + maybe(w, node.value) + ")"
  }
  if k == "assign" {
    op = node.op
    if op == nil {
      op = ""
    }
    return "(" + op + "= " + shown(w, node.target) + " " + shown(w, node.value) + ")"
  }
  if k == "fn" {
    name = node.name
    return "(fn " + name + " " + function_text(w, node) + ")"
  }
  if k == "return" {
    return "(return " + maybe(w, node.value) + ")"
  }
  if k == "if" {
    out = "(if " + shown(w, node.cond) + " " + block(w, node.then)
    if node.els != nil {
      out += " else " + block(w, node.els)
    }
    return out + ")"
  }
  if k == "while" {
    return "(while " + shown(w, node.cond) + " " + block(w, node.body) + ")"
  }
  if k == "repeat" {
    return "(repeat " + maybe(w, node.count) + " " + block(w, node.body) + ")"
  }
  if k == "for" {
    b = node.b
    if b == nil {
      b = ""
    }
    return "(for " + node.a + " " + b + " in " + shown(w, node.iter) + " " + block(w, node.body) + ")"
  }
  if k == "test" {
    return "(test " + quoted(node.name) + " " + block(w, node.body) + ")"
  }
  if k == "expect" or k == "throw" {
    return "(" + k + " " + shown(w, node.e) + ")"
  }
  if k == "needs" {
    p = permissions.known(node.permission)
    if p == nil {
      p = "?" + node.permission
    }
    folder = node.folder
    if folder == nil {
      folder = "-"
    }
    return "(needs " + p + " " + folder + ")"
  }
  if k == "try" {
    out = "(try " + block(w, node.body)
    if node.handler != nil {
      name = node.name
      if name == nil {
        name = "-"
      }
      out += " catch " + name + " " + block(w, node.handler)
    }
    if node.finally != nil {
      out += " finally " + block(w, node.finally)
    }
    return out + ")"
  }
  if k == "import" {
    alias = node.alias
    if alias == nil {
      alias = "-"
    }
    return "(import " + node.path + " " + alias + ")"
  }
  if k == "block" {
    return block(w, node.body)
  }
  if k == "class" {
    out = "(class " + node.name + " (" + maybe(w, node.parent) + ")"
    for f in node.fields {
      word = "field"
      if f.constant {
        word = "fixed"
      }
      out += " (" + word + " " + f.name + " " + maybe(w, f.value) + ")"
    }
    for m in node.methods {
      name = m.name
      if name in tree.INIT {
        name = "@init"
      } else if languages.canonical(name) == "str" {
        name = "@str"
      }
      out += " (method " + name + " " + function_text(w, m) + ")"
    }
    return out + ")"
  }
  return "???" + k
}
