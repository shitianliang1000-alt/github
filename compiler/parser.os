# The parser: turns tokens into a syntax tree.
#
# Every node is a map with its kind in `k` and the line where it starts in
# `line`.
# Statements: let fn return if while repeat for break continue throw try
#   expect import assign expr pass
# Expressions: int text interp bool nil name list map neg not and or bin
#   cmp chain range call index field method lambda
# A function (fn or lambda) has its `params`, their `defaults` (nil for one
# that must be given), how messages show them (`shown`: "a", "b = 2"), how
# many must be given (`needed`) and its `body`, a list of statements.

import "lexer"

fn parse(src, file) {
  return program(reader(lexer.tokenize(src, file, 1, 1), src, file))
}

# The statements of a file in raw mode. Programs use few of the functions of
# the runtime, so what is in a function is read when something needs it (see
# `body_of`). For this, such a file keeps to one form: a function starts with
# fn at the start of a line and ends with the next line that is only a \}, and
# everything else has one line for each statement.
fn outline(src, file) {
  lines = split(src, "\n")
  stmts = []
  i = 1
  while i <= len(lines) {
    text = lines[i]
    if starts_with(text, "fn ") {
      if not ends_with(text, ") \{") {
        lexer.fail(file, i, "a function of a raw file starts with a line such as fn name(a, b) \{")
      }
      head = split(text[4..len(text)], "(")
      s = node("fn", i)
      s.name = head[1]
      no_params(s)
      if not starts_with(head[2], ")") {
        for n in split(split(head[2], ")")[1], ", ") {
          add_param(s, n, nil, n)
        }
      }
      while i < len(lines) and lines[i] != "\}" {
        i += 1
      }
      s.body = nil
      s.unread = {file: file, lines: lines, last: i}
      push(stmts, s)
    } else if text != "" and not starts_with(text, "#") {
      push(stmts, statement(reader(lexer.tokenize(text, file, i, 1), text, file)))
    }
    i += 1
  }
  return stmts
}

# The statements of a function of a file in raw mode.
fn body_of(def) {
  if def.body == nil {
    u = def.unread
    src = join(u.lines[def.line..u.last], "\n")
    p = reader(lexer.tokenize(src, u.file, def.line, 1), src, u.file)
    def.body = statement(p).body
    skip_nl(p)
    if kind(p) != "eof" {
      unexpected(p, "the end of the function")
    }
    def.unread = nil
  }
  return def.body
}

# What the parser knows as it reads: `i` is the token it is at, `open` the
# lines of the \{ not yet closed, `loops` and `fns` how many loops and
# functions it is inside.
fn reader(toks, src, file) {
  return {
    toks: toks, kinds: toks.kinds, vals: toks.vals, i: 1, src: src, file: file,
    open: [], loops: 0, fns: 0, quoted: nil
  }
}

fn kind(p) {
  return p.kinds[p.i]
}

fn val(p) {
  return p.vals[p.i]
}

fn line(p) {
  return p.toks.lines[p.i]
}

fn kind_at(p, k) {
  j = p.i + k
  if j > len(p.toks.kinds) {
    j = len(p.toks.kinds)
  }
  return p.toks.kinds[j]
}

fn val_at(p, k) {
  j = p.i + k
  if j > len(p.toks.vals) {
    j = len(p.toks.vals)
  }
  return p.toks.vals[j]
}

fn at_op(p, op) {
  return p.vals[p.i] == op and p.kinds[p.i] == "op"
}

fn at_kw(p, word) {
  return p.kinds[p.i] == "kw" and p.vals[p.i] == word
}

fn advance(p) {
  if p.i < len(p.toks.kinds) {
    p.i += 1
  }
}

fn fail(p, message) {
  fail_at(p, line(p), message)
}

fn fail_at(p, line, message) {
  if p.quoted != nil {
    message = "a \{ inside a string starts an expression"
    line = p.quoted
  }
  print("error[syntax]: " + message)
  print("  --> " + p.file + ":" + line)
  exit(1)
}

fn unexpected(p, wanted) {
  k = kind(p)
  found = "end of line"
  if k == "eof" {
    if len(p.open) > 0 {
      fail_at(p, p.open[-1], "this \{ is never closed")
    }
    found = "end of program"
  } else if k != "nl" {
    found = "'" + p.src[p.toks.starts[p.i]..p.toks.ends[p.i]] + "'"
  }
  fail(p, "unexpected " + found + " (expected " + wanted + ")")
}

fn expect_op(p, op) {
  if not at_op(p, op) {
    unexpected(p, op)
  }
  advance(p)
}

fn name(p) {
  if kind(p) != "name" {
    unexpected(p, "a name")
  }
  n = val(p)
  advance(p)
  return n
}

fn skip_nl(p) {
  while kind(p) == "nl" {
    advance(p)
  }
}

fn skip_seps(p) {
  while kind(p) == "nl" or at_op(p, ";") {
    advance(p)
  }
}

fn node(k, line) {
  return {k: k, line: line}
}

# ---------------------------------------------------------------- statements

fn program(p) {
  stmts = []
  skip_seps(p)
  while kind(p) != "eof" {
    push(stmts, statement(p))
    end_statement(p)
  }
  return stmts
}

fn end_statement(p) {
  if kind(p) == "nl" or at_op(p, ";") {
    skip_seps(p)
  } else if not (at_op(p, "\}") or kind(p) == "eof") {
    unexpected(p, "end of line")
  }
}

fn block(p) {
  if not at_op(p, "\{") {
    unexpected(p, "\{")
  }
  push(p.open, line(p))
  advance(p)
  stmts = []
  skip_seps(p)
  while not at_op(p, "\}") {
    if kind(p) == "eof" {
      unexpected(p, "\}")
    }
    push(stmts, statement(p))
    end_statement(p)
  }
  pop(p.open)
  advance(p)
  return stmts
}

fn loop_body(p) {
  p.loops += 1
  body = block(p)
  p.loops -= 1
  return body
}

# The body of a function: a block, or after => an expression, whose value the
# function gives, or a block. break and continue in it are not for the loops
# around it.
fn fn_body(p) {
  loops = p.loops
  p.loops = 0
  p.fns += 1
  body = nil
  if at_op(p, "=>") {
    advance(p)
    skip_nl(p)
    if not at_op(p, "\{") or map_ahead(p) {
      e = expr(p)
      s = node("expr", e.line)
      s.e = e
      body = [s]
    }
  }
  if body == nil {
    body = block(p)
  }
  p.fns -= 1
  p.loops = loops
  return body
}

fn statement(p) {
  ln = line(p)
  if kind(p) == "kw" {
    w = val(p)
    if w == "let" or w == "var" {
      advance(p)
      s = node("let", ln)
      s.name = name(p)
      expect_op(p, "=")
      skip_nl(p)
      s.value = expr(p)
      s.constant = w == "let"
      return s
    }
    if (w == "fn" or w == "function") and kind_at(p, 1) == "name" {
      advance(p)
      s = node("fn", ln)
      s.name = name(p)
      params(p, s)
      s.body = fn_body(p)
      return s
    }
    if w == "return" {
      if p.fns == 0 {
        fail(p, "return can only be used inside a function")
      }
      advance(p)
      s = node("return", ln)
      s.value = nil
      if not (kind(p) == "nl" or at_op(p, ";") or at_op(p, "\}") or kind(p) == "eof") {
        s.value = expr(p)
      }
      return s
    }
    if w == "if" {
      return if_statement(p)
    }
    if w == "while" {
      advance(p)
      s = node("while", ln)
      s.cond = expr(p)
      s.body = loop_body(p)
      return s
    }
    if w == "repeat" {
      advance(p)
      if at_op(p, "\{") {
        s = node("while", ln)
        s.cond = {k: "bool", line: ln, v: true}
        s.body = loop_body(p)
        return s
      }
      s = node("repeat", ln)
      s.count = expr(p)
      s.body = loop_body(p)
      return s
    }
    if w == "for" {
      advance(p)
      s = node("for", ln)
      s.a = name(p)
      s.b = nil
      if at_op(p, ",") {
        advance(p)
        s.b = name(p)
      }
      if not at_kw(p, "in") {
        unexpected(p, "in")
      }
      advance(p)
      s.iter = expr(p)
      s.body = loop_body(p)
      return s
    }
    if w == "break" or w == "continue" {
      if p.loops == 0 {
        fail(p, "break / continue can only be used inside a loop")
      }
      advance(p)
      return node(w, ln)
    }
    if w == "throw" {
      advance(p)
      s = node("throw", ln)
      s.value = expr(p)
      return s
    }
    if w == "try" {
      # try { body } catch name { handler }
      advance(p)
      s = node("try", ln)
      s.body = block(p)
      skip_nl(p)
      if not at_kw(p, "catch") {
        unexpected(p, "catch")
      }
      advance(p)
      s.name = name(p)
      s.handler = block(p)
      s.finally = nil
      return s
    }
    if w == "expect" {
      advance(p)
      s = node("expect", ln)
      start = p.toks.starts[p.i]
      s.e = expr(p)
      s.shown = p.src[start..p.toks.ends[p.i - 1]]
      return s
    }
    if w == "needs" {
      # needs files.read "folder"
      advance(p)
      s = node("needs", ln)
      s.what = name(p)
      while at_op(p, ".") {
        advance(p)
        s.what += "." + name(p)
      }
      s.folder = nil
      if kind(p) == "text" {
        if len(val(p)) > 1 or len(val(p)) == 1 and val(p)[1][1] != "lit" {
          unexpected(p, "a folder (string)")
        }
        s.folder = ""
        if len(val(p)) == 1 {
          s.folder = val(p)[1][2]
        }
        advance(p)
      }
      return s
    }
    if w == "import" {
      advance(p)
      if kind(p) != "text" or len(val(p)) != 1 or val(p)[1][1] != "lit" {
        unexpected(p, "a file name (string)")
      }
      s = node("import", ln)
      s.path = val(p)[1][2]
      advance(p)
      s.alias = stem_of(s.path)
      if at_kw(p, "as") {
        advance(p)
        s.alias = name(p)
      }
      return s
    }
    if w == "test" {
      advance(p)
      advance(p)
      block(p)
      return node("pass", ln)
    }
  }
  if at_op(p, "\{") and not map_ahead(p) {
    # A block by itself.
    s = node("if", ln)
    s.cond = {k: "bool", line: ln, v: true}
    s.then = block(p)
    s.els = nil
    return s
  }
  e = expr(p)
  if kind(p) == "op" and val(p) in ["=", "+=", "-=", "*=", "/="] {
    op = val(p)
    if not (e.k in ["name", "index", "field"]) {
      fail_at(p, ln, "cannot assign to this")
    }
    advance(p)
    skip_nl(p)
    s = node("assign", ln)
    s.target = e
    s.op = nil
    if op != "=" {
      s.op = op[1]
    }
    s.value = expr(p)
    return s
  }
  s = node("expr", ln)
  s.e = e
  return s
}

fn if_statement(p) {
  s = node("if", line(p))
  advance(p)
  s.cond = expr(p)
  if at_kw(p, "then") {
    advance(p)
  }
  s.then = block(p)
  s.els = nil
  # `else` may start the next line.
  j = p.i
  while p.toks.kinds[j] == "nl" {
    j += 1
  }
  if p.toks.kinds[j] == "kw" and p.toks.vals[j] == "else" {
    p.i = j + 1
    if at_kw(p, "if") {
      s.els = [if_statement(p)]
    } else {
      s.els = block(p)
    }
  }
  return s
}

fn no_params(f) {
  f.params = []
  f.defaults = []
  f.shown = []
  f.needed = 0
}

fn add_param(f, name, default, shown) {
  push(f.params, name)
  push(f.defaults, default)
  push(f.shown, shown)
  if default == nil {
    f.needed += 1
  }
}

# (a, b = 2): the parameters of the function f.
fn params(p, f) {
  no_params(f)
  expect_op(p, "(")
  skip_nl(p)
  while not at_op(p, ")") {
    if kind(p) != "name" {
      unexpected(p, "a parameter name")
    }
    n = val(p)
    if n in f.params {
      fail(p, "duplicate parameter " + n)
    }
    if f.needed < len(f.params) and not (kind_at(p, 1) == "op" and val_at(p, 1) == "=") {
      fail(p, "parameters with a default value must come after the others")
    }
    advance(p)
    if at_op(p, "=") {
      advance(p)
      skip_nl(p)
      start = p.toks.starts[p.i]
      default = expr(p)
      add_param(f, n, default, n + " = " + p.src[start..p.toks.ends[p.i - 1]])
    } else {
      add_param(f, n, nil, n)
    }
    skip_nl(p)
    if not at_op(p, ",") {
      break
    }
    advance(p)
    skip_nl(p)
  }
  expect_op(p, ")")
}

# ---------------------------------------------------------------- expressions

fn expr(p) {
  return or_expr(p)
}

fn or_expr(p) {
  left = and_expr(p)
  while at_kw(p, "or") or at_op(p, "||") {
    e = node("or", left.line)
    advance(p)
    skip_nl(p)
    e.a = left
    e.b = and_expr(p)
    left = e
  }
  return left
}

fn and_expr(p) {
  left = not_expr(p)
  while at_kw(p, "and") or at_op(p, "&&") {
    e = node("and", left.line)
    advance(p)
    skip_nl(p)
    e.a = left
    e.b = not_expr(p)
    left = e
  }
  return left
}

fn not_expr(p) {
  if at_kw(p, "not") or at_op(p, "!") {
    e = node("not", line(p))
    advance(p)
    e.a = not_expr(p)
    return e
  }
  return cmp_expr(p)
}

fn cmp_op(p) {
  if kind(p) == "op" and val(p) in ["==", "!=", "<", "<=", ">", ">="] {
    return val(p)
  }
  if at_kw(p, "in") {
    return "in"
  }
  return nil
}

fn cmp_expr(p) {
  left = range_expr(p)
  op = cmp_op(p)
  if op == nil {
    return left
  }
  e = node("cmp", left.line)
  advance(p)
  skip_nl(p)
  e.op = op
  e.a = left
  e.b = range_expr(p)
  if cmp_op(p) == nil {
    return e
  }
  # a < b < c
  chain = node("chain", left.line)
  chain.items = [left, e.b]
  chain.ops = [op]
  while cmp_op(p) != nil {
    push(chain.ops, cmp_op(p))
    advance(p)
    skip_nl(p)
    push(chain.items, range_expr(p))
  }
  return chain
}

fn range_expr(p) {
  left = add_expr(p)
  if at_op(p, "..") or at_op(p, "..<") {
    e = node("range", left.line)
    e.inclusive = val(p) == ".."
    advance(p)
    e.a = left
    e.b = add_expr(p)
    return e
  }
  return left
}

fn add_expr(p) {
  left = mul_expr(p)
  while at_op(p, "+") or at_op(p, "-") {
    e = node("bin", left.line)
    e.op = val(p)
    advance(p)
    skip_nl(p)
    e.a = left
    e.b = mul_expr(p)
    left = e
  }
  return left
}

fn mul_expr(p) {
  left = unary(p)
  while at_op(p, "*") or at_op(p, "/") or at_op(p, "@") or at_kw(p, "mod") or at_op(p, "%") {
    if at_op(p, "%") {
      fail(p, "% means percent, which the compiler does not have yet; for the remainder write mod")
    }
    e = node("bin", left.line)
    e.op = val(p)
    advance(p)
    skip_nl(p)
    e.a = left
    e.b = unary(p)
    left = e
  }
  return left
}

fn unary(p) {
  if at_op(p, "-") {
    e = node("neg", line(p))
    advance(p)
    e.a = unary(p)
    return e
  }
  if at_op(p, "+") {
    advance(p)
    return unary(p)
  }
  return power(p)
}

fn power(p) {
  base = postfix(p)
  if at_op(p, "^") {
    e = node("bin", base.line)
    e.op = "^"
    advance(p)
    e.a = base
    e.b = unary(p)
    return e
  }
  return base
}

fn postfix(p) {
  e = primary(p)
  while true {
    if at_op(p, "(") {
      c = node("call", e.line)
      advance(p)
      c.f = e
      c.names = []
      c.args = arguments(p, ")", c.names)
      e = c
    } else if at_op(p, "[") {
      c = node("index", e.line)
      advance(p)
      skip_nl(p)
      c.a = e
      c.i = expr(p)
      skip_nl(p)
      expect_op(p, "]")
      e = c
    } else if at_op(p, ".") {
      advance(p)
      if kind(p) != "name" and kind(p) != "kw" {
        unexpected(p, "a name")
      }
      field = val(p)
      advance(p)
      if at_op(p, "(") {
        c = node("method", e.line)
        advance(p)
        c.a = e
        c.name = field
        c.names = []
        c.args = arguments(p, ")", c.names)
        e = c
      } else {
        c = node("field", e.line)
        c.a = e
        c.name = field
        e = c
      }
    } else if kind(p) == "nl" {
      # A chain of calls may go on on the next line: xs\n  .map(f)
      j = p.i
      while p.toks.kinds[j] == "nl" {
        j += 1
      }
      if p.toks.kinds[j] == "op" and p.toks.vals[j] == "." {
        p.i = j
      } else {
        return e
      }
    } else {
      return e
    }
  }
}

# "folder/file.os" is file.
fn stem_of(path) {
  i = len(path)
  start = 1
  while i >= 1 {
    if path[i] == "/" or path[i] == "\\" {
      start = i + 1
      break
    }
    i -= 1
  }
  stem = path[start..len(path)]
  if ends_with(stem, ".os") {
    stem = stem[1..len(stem) - len(".os")]
  }
  return stem
}

# The values up to the closing bracket. `names` gets the name and the line of
# each of the last ones that are given by name (f(1, b: 2)).
fn arguments(p, close, names) {
  items = []
  skip_nl(p)
  while not at_op(p, close) {
    if close == ")" and kind(p) == "name" and kind_at(p, 1) == "op" and val_at(p, 1) == ":" {
      n = val(p)
      for other in names {
        if other.name == n {
          fail(p, "'" + n + "' is given twice")
        }
      }
      push(names, {name: n, line: line(p)})
      advance(p)
      advance(p)
      skip_nl(p)
    } else if len(names) > 0 {
      fail(p, "arguments given by name (name: value) must come last")
    }
    push(items, expr(p))
    skip_nl(p)
    if not at_op(p, ",") {
      break
    }
    advance(p)
    skip_nl(p)
  }
  skip_nl(p)
  expect_op(p, close)
  return items
}

# At "\{": whether it starts a map, not a block.
fn map_ahead(p) {
  k = 1
  while kind_at(p, k) == "nl" {
    k += 1
  }
  if kind_at(p, k) == "op" {
    return val_at(p, k) == "\}"
  }
  return kind_at(p, k + 1) == "op" and val_at(p, k + 1) == ":"
}


# At "(": whether the matching ")" is followed by "=>".
fn lambda_ahead(p) {
  depth = 0
  j = p.i
  while true {
    k = p.toks.kinds[j]
    if k == "eof" {
      return false
    }
    if k == "op" {
      v = p.toks.vals[j]
      if v == "(" or v == "[" {
        depth += 1
      } else if v == ")" or v == "]" {
        depth -= 1
        if depth == 0 {
          return p.toks.kinds[j + 1] == "op" and p.toks.vals[j + 1] == "=>"
        }
      }
    }
    j += 1
  }
}

fn primary(p) {
  ln = line(p)
  k = kind(p)
  if k == "int" {
    e = node("int", ln)
    e.v = val(p)
    advance(p)
    return e
  }
  if k == "num" {
    e = node("num", ln)
    e.n = val(p)[1]
    e.d = val(p)[2]
    advance(p)
    return e
  }
  if k == "text" {
    parts = val(p)
    advance(p)
    if len(parts) == 1 and parts[1][1] == "lit" {
      e = node("text", ln)
      e.v = parts[1][2]
      return e
    }
    e = node("interp", ln)
    e.parts = []
    for part in parts {
      if part[1] == "lit" {
        push(e.parts, {lit: part[2]})
      } else {
        sub = reader(lexer.tokenize(part[2], p.file, part[3], part[4]), part[2], p.file)
        # "{" + "}" reads as one string, with " + " in its { }. When what is
        # there starts with a quote and is no real expression, the { was
        # surely meant as a character.
        if trim(part[2])[1] in "\"'" {
          sub.quoted = part[3]
        }
        skip_nl(sub)
        code = expr(sub)
        skip_nl(sub)
        if kind(sub) != "eof" or (sub.quoted != nil and code.k == "text") {
          unexpected(sub, "\}")
        }
        push(e.parts, {code: code})
      }
    }
    return e
  }
  if k == "name" {
    if kind_at(p, 1) == "op" and val_at(p, 1) == "=>" {
      e = node("lambda", ln)
      no_params(e)
      add_param(e, val(p), nil, val(p))
      advance(p)
      e.body = fn_body(p)
      return e
    }
    e = node("name", ln)
    e.name = val(p)
    advance(p)
    return e
  }
  if k == "kw" {
    w = val(p)
    if w == "true" or w == "false" {
      e = node("bool", ln)
      e.v = w == "true"
      advance(p)
      return e
    }
    if w == "nil" or w == "null" {
      advance(p)
      return node("nil", ln)
    }
    if w == "self" or w == "this" {
      fail(p, "'self' can only be used inside a method of a class")
    }

    if w == "fn" or w == "function" {
      # A function without a name: fn(x) \{ … \}
      e = node("lambda", ln)
      advance(p)
      params(p, e)
      e.body = fn_body(p)
      return e
    }
  }
  if k == "op" {
    if at_op(p, "(") {
      if lambda_ahead(p) {
        e = node("lambda", ln)
        params(p, e)
        if not at_op(p, "=>") {
          unexpected(p, "=>")
        }
        e.body = fn_body(p)
        return e
      }
      advance(p)
      skip_nl(p)
      e = expr(p)
      skip_nl(p)
      expect_op(p, ")")
      return e
    }
    if at_op(p, "[") {
      advance(p)
      e = node("list", ln)
      e.items = arguments(p, "]", [])
      return e
    }
    if at_op(p, "\{") {
      advance(p)
      e = node("map", ln)
      e.keys = []
      e.values = []
      skip_nl(p)
      while not at_op(p, "\}") {
        if kind(p) == "name" or kind(p) == "kw" {
          push(e.keys, val(p))
        } else if kind(p) == "int" {
          push(e.keys, str(val(p)))
        } else if kind(p) == "num" {
          push(e.keys, str(val(p)[1] / val(p)[2]))
        } else if kind(p) == "text" and
 len(val(p)) == 1 and val(p)[1][1] == "lit" {
          push(e.keys, val(p)[1][2])
        } else {
          unexpected(p, "a key")
        }
        advance(p)
        expect_op(p, ":")
        skip_nl(p)
        push(e.values, expr(p))
        skip_nl(p)
        if not at_op(p, ",") {
          break
        }
        advance(p)
        skip_nl(p)
      }
      skip_nl(p)
      expect_op(p, "\}")
      return e
    }
  }
  unexpected(p, "a value (number, string, name, …)")
}

