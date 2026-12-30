# Writes the grammar that colors Osumium programs: a TextMate grammar, which
# VS Code, GitHub and many other editors read. From the top of the
# repository:
#
#   osumium editors/vscode/grammar.os
#
# The words come from the tables in docs/reference.md, so the grammar knows
# the keywords and the built-in functions of all seven languages. A grammar
# only sees one line at a time. What it cannot know (which names are the
# program's own functions, 見せて for 見せる) the extension colors itself.
needs files.read "./docs"
needs files.write "./editors/vscode/syntaxes"

let SOURCE = "docs/reference.md"
let TARGET = "editors/vscode/syntaxes/osumium.tmLanguage.json"
let LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"]

# The scopes (what editors call the kinds of words) of the keywords, by
# their English names; the two that only Japanese has are written as they are.
let SCOPES = {
  "storage.type.osumium": ["let", "var"],
  "storage.type.function.osumium": ["fn"],
  "storage.type.class.osumium": ["class"],
  "keyword.control.osumium": [
    "return", "if", "then", "else", "while", "の間", "repeat", "for", "in", "を",
    "break", "continue", "test", "expect", "try", "catch", "throw", "match",
    "finally"
  ],
  "keyword.control.import.osumium": ["import", "as"],
  "keyword.operator.wordlike.osumium": ["and", "or", "not", "mod", "to"],
  "constant.language.osumium": ["true", "false", "nil"],
  "variable.language.self.osumium": ["self"]
}

# Endings that make a verb of a function's name (表示する, 출력하세요).
let ENDINGS = {
  ja: [
    "してください", "してくれ", "しなさい", "しましょう", "すること", "します",
    "しよう", "しろ", "せよ", "して", "する"
  ],
  ko: [
    "해주십시오", "해주세요", "하십시오", "해줘요", "하세요", "합니다", "하시오",
    "해줘", "해요", "해라", "하기", "하다", "하라", "하자", "한다", "하고", "해"
  ]
}
# Particles that mark the parts of a sentence (「やあ」を表示する).
let PARTICLES = {
  ja: ["から", "まで", "を", "に", "へ", "と", "で"],
  ko: ["에게", "에서", "으로", "을", "를", "에", "로", "와", "과"]
}
# A name in the u row of the kana is a verb by itself: 数える, 選ぶ.
let VERB_ENDS = "くぐすつぬふぶむるう"

# ------------------------------------------------------------- expressions

let LETTER = "\p\{L}_°℃℉"
let IN_WORD = "\p\{L}\p\{M}\p\{N}_°℃℉"
let NAME = "[{LETTER}][{IN_WORD}]*"
# A name that is a keyword in another language: `si`.
let QUOTED = "[`｀]{NAME}[`｀]"
let ANY_NAME = "(?:{NAME}|{QUOTED})"
let OPEN = "[(（]"
let DIGIT = "[0-9０-９]"
let CLOSING = "[」』”’\"')）\\]］]"

# Only as a whole word.
fn word(inside) {
  return "(?<![{IN_WORD}]){inside}(?![{IN_WORD}])"
}

fn one_of(words) {
  return "(?:" + join(sorted(words, w => len(w), "desc"), "|") + ")"
}

fn one(pattern, scope) {
  return {match: pattern, name: scope}
}

# A pattern whose groups have scopes of their own: {"1": scope, …}.
fn parts(pattern, scopes) {
  captures = {}
  for group, scope in scopes {
    captures[group] = {name: scope}
  }
  return {match: pattern, captures: captures}
}

fn see(names) {
  return map(names, n => {include: "#" + n})
}

# ------------------------------------------------------------ the reference

# The rows of the table under a heading: each a list of cells, and each cell
# the list of the words in it that are written `so`.
fn table(text, heading) {
  rows = []
  inside = false
  for line in split_lines(text) {
    if starts_with(line, "## ") {
      inside = line == "## " + heading
    } else if inside and starts_with(line, "| ") {
      push(rows, map(split(line[3..-3], " | "), cell => quoted(cell)))
    }
  }
  # The first row has the names of the columns.
  remove(rows, 1)
  return rows
}

fn quoted(cell) {
  out = []
  for i, piece in split(cell, "`") {
    if i mod 2 == 0 {
      push(out, piece)
    }
  }
  return out
}

# The words of each language: {en: {keywords: {let: ["let"], …}, functions:
# ["print", …], verbs: […]}, …}.
fn read_words(text) {
  words = {}
  for language in LANGUAGES {
    words[language] = {keywords: {}, functions: [], verbs: []}
  }
  for row in table(text, "キーワード / Keywords") {
    names = filter(row, cell => len(cell) > 0)
    for i, language in LANGUAGES {
      words[language].keywords[names[1][1]] = row[i]
    }
  }
  for row in table(text, "各言語での関数名 / Function names in each language") {
    for i, language in LANGUAGES {
      words[language].functions += row[i]
    }
  }
  for row in table(text, "ほかの言い方 / Other words") {
    for name in row[2] {
      if match_script(name, "ja") {
        push(words.ja.verbs, name)
      } else if match_script(name, "ko") {
        push(words.ko.verbs, name)
      }
    }
  }
  for language in ["ja", "ko"] {
    words[language].verbs += words[language].functions
  }
  return words
}

# Is a word written with kana, or with hangul?
fn match_script(name, language) {
  for c in name {
    code = code_point(c)
    if language == "ja" and 12353 <= code <= 12543 {
      return true
    }
    if language == "ko" and 44032 <= code <= 55203 {
      return true
    }
  }
  return false
}

# ---------------------------------------------------------------- patterns

# The keywords and the functions of one language.
fn language_patterns(w, language) {
  k = w.keywords
  out = []
  # Before the keywords themselves: what a keyword says about the next name.
  if len(k.fn) > 0 {
    push(out, parts(word(group(k.fn)) + "\s*({ANY_NAME})", {
      "1": "storage.type.function.osumium", "2": "entity.name.function.osumium"
    }))
    push(out, parts(word(group(k.class)) + "\s*({ANY_NAME})", {
      "1": "storage.type.class.osumium", "2": "entity.name.type.class.osumium"
    }))
    push(out, parts(word(group(k.needs)) + "\s*([^\"「『“'‘#＃\s]+)?", {
      "1": "keyword.other.needs.osumium", "2": "support.constant.permission.osumium"
    }))
  }
  if len(k.to) > 0 {
    push(out, parts(word(group(k.to)) + "\s+({unit_text()})", {
      "1": "keyword.operator.wordlike.osumium", "2": "keyword.other.unit.osumium"
    }))
  }
  for scope, names in SCOPES {
    found = []
    for name in names {
      found += k[name]
    }
    if len(found) > 0 {
      push(out, one(word(one_of(found)), scope))
    }
  }
  if len(w.functions) > 0 {
    push(out, one("(?<![{IN_WORD}]){one_of(w.functions)}(?=\s*{OPEN})", "support.function.builtin.osumium"))
  }
  if has(ENDINGS, language) {
    out += sentence_patterns(w.verbs, language)
  }
  return out
}

fn group(words) {
  return "({one_of(words)[4..-2]})"
}

# 「やあ」を表示する, リスト に 5 を 追加する, "안녕"을 출력하세요.
fn sentence_patterns(names, language) {
  particles = PARTICLES[language]
  verbs = []
  nouns = []
  for name in names {
    if language == "ja" and name[-1] in VERB_ENDS {
      push(verbs, name)
    } else {
      push(nouns, name)
    }
  }
  after_particle = map(particles, p => "(?<={CLOSING}{p})")
  start = "(?:(?<![{IN_WORD}])|{join(after_particle, "|")})"
  said = one_of(nouns) + one_of(ENDINGS[language])
  if len(verbs) > 0 {
    said = "(?:{said}|{one_of(verbs)})"
  }
  return [
    one("{start}{said}(?![{IN_WORD}])", "support.function.builtin.osumium"),
    one("(?:(?<![{IN_WORD}])|(?<={CLOSING})){one_of(particles)}(?![{IN_WORD}])", "keyword.control.osumium"),
    one("(?<={CLOSING}){one_of(particles)}(?=[{LETTER}])", "keyword.control.osumium")
  ]
}

# km, km/h, m^2, 円/kWh
fn unit_text() {
  power = "(?:\^-?[0-9]+)?"
  return "(?:%|{NAME}{power}(?:[/*・·]{NAME}{power})*)"
}

# A number, and the unit after it. A word after a number is its unit, unless
# it is a keyword, a particle, or the start of something else.
fn number_patterns(words) {
  others = []
  for w in values(words) {
    for spellings in values(w.keywords) {
      others += spellings
    }
  }
  for list in values(PARTICLES) + values(ENDINGS) {
    others += list
  }
  # A number is read to its end: 1e-6 is not 1 with the unit e. That is what
  # (?>…) says.
  digits = "{DIGIT}(?:{DIGIT}|_)*"
  number = "0[xX][0-9A-Fa-f_]+|0[oO][0-7_]+|0[bB][01_]+|{digits}(?:[.．]{digits})?(?:[eE][+-]?[0-9]+)?"
  not_unit = "(?!{one_of(unique(others))}(?![{IN_WORD}]))"
  not_name = "(?!\s*(?:{OPEN}|[:：]|[-+*/]?=(?!=)|⇒))"
  start = "(?<![{IN_WORD}])((?:R[$]|US[$]|[$¥￥€£₩₹])?(?>{number}))"
  return [
    parts("{start}[ \t　]*({not_unit}{unit_text()})(?![{IN_WORD}]){not_name}", {
      "1": "constant.numeric.osumium", "2": "keyword.other.unit.osumium"
    }),
    one(start, "constant.numeric.osumium")
  ]
}

fn common_patterns(words) {
  return {
    comment: {patterns: [one("[#＃].*$", "comment.line.number-sign.osumium")]},
    escape: {patterns: [
      one("\\\\(?:u\\\{[0-9A-Fa-f]*\\}|.)|\\\{\\\{|\\}\\}", "constant.character.escape.osumium")
    ]},
    number: {patterns: number_patterns(words)},
    # x -> km/h
    conversion: {patterns: [parts("(->|→)\s*({unit_text()})", {
      "1": "keyword.operator.conversion.osumium", "2": "keyword.other.unit.osumium"
    })]},
    quoted: {patterns: [
      one("{QUOTED}(?=\s*{OPEN})", "entity.name.function.osumium"),
      one(QUOTED, "variable.other.osumium")
    ]},
    # The key of a map or the name of an argument, then fields and methods.
    # Keywords can be names here.
    field: {patterns: [
      one("(?<![{IN_WORD}]){NAME}(?=\s*[:：])", "variable.other.property.osumium"),
      parts("(?<![.．])([.．])\s*({NAME})(?=\s*{OPEN})", {
        "1": "punctuation.accessor.osumium", "2": "entity.name.function.osumium"
      }),
      parts("(?<![.．])([.．])\s*({NAME})", {
        "1": "punctuation.accessor.osumium", "2": "variable.other.property.osumium"
      })
    ]},
    call: {patterns: [
      one(word("(?:pi|π|円周率|圆周率|원주율)"), "support.constant.osumium"),
      one("(?<![{IN_WORD}]){NAME}(?=\s*{OPEN})", "entity.name.function.osumium")
    ]},
    operator: {patterns: [
      one("=>|⇒", "storage.type.function.arrow.osumium"),
      one("[-+*/]=", "keyword.operator.assignment.compound.osumium"),
      one("==|!=|<=|>=|[<>≠≤≥≦≧]", "keyword.operator.comparison.osumium"),
      one("&&|\|\||!", "keyword.operator.logical.osumium"),
      one("->|→", "keyword.operator.conversion.osumium"),
      one("\.\.<|\.\.|[〜~～]", "keyword.operator.range.osumium"),
      one("[=＝]", "keyword.operator.assignment.osumium"),
      one("[-+*/^%@×÷・·＋－−＊／]", "keyword.operator.arithmetic.osumium"),
      one("[,，、]", "punctuation.separator.osumium")
    ]}
  }
}

# The ways to write a text: its marks, and the name of its scope. Marks that
# are not the same can be inside each other: 「高い「とても」」.
let TEXTS = [
  ["\"", "\"", "double"],
  ["'", "'", "single"],
  ["「", "」", "other"],
  ["『", "』", "other"],
  ["“", "”", "other"],
  ["‘", "’", "other"]
]

# Patterns that hold others are written once for each set of languages,
# because a pattern cannot tell which languages the program around it uses.
fn set_patterns(name, languages) {
  out = {}
  code = ["comment", "text-{name}", "number", "conversion", "field", "quoted"]
  code += map(languages, l => "words-" + l)
  code += ["call", "operator"]
  out["code-{name}"] = {patterns: see(code)}
  texts = []
  for i, kind in TEXTS {
    inside = ["escape", "code-in-text-{name}"]
    if kind[1] != kind[2] {
      push(inside, "text-{name}-{i}")
    }
    out["text-{name}-{i}"] = {
      begin: kind[1],
      end: kind[2],
      name: "string.quoted.{kind[3]}.os",
      beginCaptures: {"0": {name: "punctuation.definition.string.begin.osumium"}},
      endCaptures: {"0": {name: "punctuation.definition.string.end.osumium"}},
      patterns: see(inside)
    }
    push(texts, "text-{name}-{i}")
  }
  out["text-{name}"] = {patterns: see(texts)}
  out["code-in-text-{name}"] = {
    begin: "\\\{",
    end: "\\}",
    name: "meta.embedded.line.osumium",
    contentName: "source.osumium",
    beginCaptures: {"0": {name: "punctuation.section.embedded.begin.osumium"}},
    endCaptures: {"0": {name: "punctuation.section.embedded.end.osumium"}},
    patterns: see(["braces-{name}", "code-{name}"])
  }
  out["braces-{name}"] = {
    begin: "\\\{",
    end: "\\}",
    patterns: see(["braces-{name}", "code-{name}"])
  }
  return out
}

# The rest of the program, once the start is found.
fn rest_of_program(start, set) {
  return {begin: start, end: "(?!)", patterns: see(["code-" + set])}
}

# After `# lang: es`, the Spanish words are keywords too.
fn chosen(language) {
  ways = "(?:(?i:lang)\s*[:=]|(?i:language)\s*:|言語\s*[:：])"
  rule = rest_of_program("^\s*([#＃]\s*{ways}.*\b{language}\b.*)$", language)
  rule.beginCaptures = {"1": {name: "comment.line.number-sign.osumium"}}
  return rule
}

fn grammar(words) {
  repository = common_patterns(words)
  for language in LANGUAGES {
    repository["words-" + language] = {
      patterns: language_patterns(words[language], language)
    }
  }
  repository += set_patterns("cjk", ["en", "ja", "zh", "ko"])
  repository += set_patterns("ja", ["en", "ja", "ko"])
  for language in ["es", "fr", "pt"] {
    repository += set_patterns(language, ["en", language])
  }
  return {
    "$schema": "https://raw.githubusercontent.com/martinring/tmlanguage/master/tmlanguage.json",
    comment: "Written by editors/vscode/grammar.os from docs/reference.md. Do not edit it here.",
    name: "Osumium",
    scopeName: "source.osumium",
    fileTypes: ["osumium"],
    firstLineMatch: "^#!.*\bosumium\b",
    patterns: map(["es", "fr", "pt"], l => chosen(l)) + [
      # With kana the program is Japanese: 空 is a name, not Chinese for nil.
      # Kana in a text or a comment does not count.
      rest_of_program("^(?=[^#＃\"「『“'‘]*[ぁ-ヿ])", "ja")
    ] + see(["code-cjk"]),
    repository: repository
  }
}

# -------------------------------------------------------------------- JSON

fn json(value, indent) {
  deeper = indent + "  "
  if type(value) == "map" {
    lines = []
    for key, item in value {
      push(lines, deeper + json_text_of(key) + ": " + json(item, deeper))
    }
    return "\{\n" + join(lines, ",\n") + "\n" + indent + "}"
  }
  if type(value) == "list" {
    lines = map(value, item => deeper + json(item, deeper))
    return "[\n" + join(lines, ",\n") + "\n" + indent + "]"
  }
  return json_text_of(value)
}

fn json_text_of(text) {
  text = replace(text, "\\", "\\\\")
  text = replace(text, "\"", "\\\"")
  return "\"" + replace(text, "\t", "\\t") + "\""
}

write_text(TARGET, json(grammar(read_words(read_text(SOURCE))), "") + "\n")
print("wrote", TARGET)
