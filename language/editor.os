# What an editor asks about a program while someone types. Every answer is
# JSON; places in the text count UTF-16 units, the way JavaScript counts the
# characters of a string.
#
#   colors    [[from, to, color], …], in order (see colors.os)
#   swatches  [[from, to, "#rrggbb"], …]: the names of colors in the program,
#             and the colors
#   problems  [{from, to, line, col, level, kind, message, hint, fixes: [{from,
#             to, text}, …]}, …], with level "error" or "warning", hint null
#             when there is none, and line and col counted from 1
#   mend      {text, changes}: the program with everything mended that Osumium
#             knows how to mend, and how many changes that took
#   complete  {from, to, items}: what can be written at the cursor in place of
#             from..to, best first (see complete.os)
#   help      {from, to, text}: what the word at the cursor is, or null
#   signature  {shapes: [{label, params: [[from, to], …]}, …], shape, active,
#             doc}: the ways to call the function whose arguments are at the
#             cursor, or null; `shape` and `active` say which way fits and
#             which parameter is next, counted from 0
#   definition  {from, to}: where the word at the cursor is defined, or null
#   symbols   [{name, kind, from, to, name_from, name_to, inside: […]}, …]:
#             what the program defines (see symbols.os)
#   needs     {input, permissions, imports, windows}: true for what
#             the program needs to run (see running.os)
#   language  the code of the language that the program is written in, or null
#   explain   {text, missing}: what the program does (see explain.os), and
#             the files whose texts would tell more; or {problem} as below
#   parts     {parts, looks, words, units, colors}: what there is to choose from
#             and to put into a program in a language (see parts.os)
#   add       {edits: [{from, to, text}, …], select: [from, to], after}: how
#             one of these gets into the program, where the cursor is; what to
#             select in the new program, and where the next one can go (see
#             placing.os)
#   look      what a design would be for at the cursor, in the words of the
#             reader; null when there is no window
#   translate  {text}: the program in another language, or {problem} with the
#             line, col, message and hint of the mistake that is in the way

import "check"
import "colors"
import "complete"
import "detect"
import "draft"
import "explain"
import "help"
import "json"
import "languages"
import "mend"
import "messages"
import "missing"
import "parts"
import "placing"
import "positions"
import "rewrite"
import "running"
import "signature"
import "swatches"
import "symbols"
import "teaching"
import "unseen"

# How many characters JavaScript counts before each place of a text; nil
# when that is the place itself.
fn places_of(src) {
  k = 0
  wide = false
  places = [0]
  for c in src {
    k += 1
    if code_point(c) > 65535 {
      k += 1
      wide = true
    }
    push(places, k)
  }
  if wide {
    return places
  }
  return nil
}

fn place(places, i) {
  if places == nil {
    return i
  }
  return places[i + 1]
}

# How many characters are before a place that JavaScript counted.
fn character_at(places, at, size) {
  if places == nil {
    return min(at, size)
  }
  for i, k in places {
    if k >= at {
      return i - 1
    }
  }
  return size
}

fn color_list(src) {
  return parts_json(src, colors.paint(draft.new_draft(src)))
}

fn swatch_list(src) {
  return parts_json(src, swatches.swatches_in(draft.new_draft(src)))
}

fn parts_json(src, parts) {
  places = places_of(src)
  return json.listed(map(parts, p =>
    "[" + place(places, p[1]) + "," + place(places, p[2]) + ",\"" + p[3] + "\"]"
  ))
}

fn problem_list(src, language) {
  places = places_of(src)
  return json.listed(map(check.problems_of(src, language), p =>
    problem_json(src, places, p)
  ))
}

fn problem_json(src, places, p) {
  start = p.start
  end = p.end
  if start == end {
    # Show at least one character: the next one, or the last of the line.
    if end < len(src) and src[end + 1] != "\n" {
      end += 1
    } else if start > 0 {
      start -= 1
    }
  }
  lines = split(src[1..start], "\n")
  fixes = map(sorted(p.fixes, f => f.start), f => json.object({
    from: place(places, f.start), "to": place(places, f.end), text: json.quoted(f.text)
  }))
  return json.object({
    from: place(places, start), "to": place(places, end), line: len(lines),
    col: len(lines[-1]) + 1, level: json.quoted(p.level), kind: json.quoted(p.kind),
    message: json.quoted(p.message), hint: json.quoted(p.hint), fixes: json.listed(fixes)
  })
}

# `elsewhere` says that the program is written in another language: only when
# all of it is mended at once are its positions right.
fn mended(src, language) {
  made = mend.mend(src, language)
  return json.object({
    text: json.quoted(made.text), changes: len(made.made), elsewhere: positions.is_from_elsewhere(src)
  })
}

# The program in what somebody pastes, such as the answer of an AI.
fn program_json(src) {
  return json.quoted(missing.program_in(src))
}

fn completion(src, language, at) {
  places = places_of(src)
  found = complete.suggest(src, character_at(places, at, len(src)), language)
  return json.object({
    from: place(places, found.start), "to": place(places, found.end),
    items: json.listed(map(found.items, item_json))
  })
}

fn item_json(item) {
  places = places_of(item.insert)
  return json.object({
    label: json.quoted(item.label), kind: json.quoted(item.kind),
    insert: json.quoted(item.insert),
    select: json.listed(map(item.select, i => place(places, i))),
    detail: json.quoted(item.detail), doc: json.quoted(item.doc)
  })
}

fn help_at(src, language, at) {
  places = places_of(src)
  found = help.describe(src, character_at(places, at, len(src)), language)
  if found == nil {
    return "null"
  }
  return json.object({
    from: place(places, found.start), "to": place(places, found.end),
    text: json.quoted(found.text)
  })
}

fn signature_json(src, language, at) {
  places = places_of(src)
  found = signature.signature_at(src, character_at(places, at, len(src)), language)
  if found == nil {
    return "null"
  }
  return json.object({
    shapes: json.listed(map(found.shapes, shape_json)), shape: found.shape - 1,
    active: found.active - 1, doc: json.quoted(found.doc)
  })
}

fn shape_json(shape) {
  places = places_of(shape.label)
  params = map(shape.params, p =>
    "[" + place(places, p[1]) + "," + place(places, p[2]) + "]"
  )
  return json.object({label: json.quoted(shape.label), params: json.listed(params)})
}

fn definition_json(src, language, at) {
  places = places_of(src)
  found = help.definition(src, character_at(places, at, len(src)), language)
  if found == nil {
    return "null"
  }
  return json.object({from: place(places, found[1]), "to": place(places, found[2])})
}

fn symbol_list(src) {
  places = places_of(src)
  return symbols_json(places, symbols.symbols_of(draft.new_draft(src)))
}

fn symbols_json(places, found) {
  return json.listed(map(found, s => json.object({
    name: json.quoted(s.name), kind: json.quoted(s.kind),
    from: place(places, s.start), "to": place(places, s.end),
    name_from: place(places, s.name_start), name_to: place(places, s.name_end),
    inside: symbols_json(places, s.inside)
  })))
}

fn needs_json(src) {
  found = running.needs_of(draft.new_draft(src))
  return json.object(map(found, (value, key) => str(value)))
}

fn language_json(src, language) {
  own = detect.seen_language(src, language)
  if own == nil {
    return "null"
  }
  return json.quoted(own)
}

# `given` has names of files and after each name the text of the file.
fn explanation(src, language, given) {
  c = check.look_at(src, language)
  if c.mistake != nil {
    return mistake_json(src, c.problems[1])
  }
  texts = {}
  for i in 1..floor(len(given) / 2) {
    texts[given[2 * i - 1]] = given[2 * i]
  }
  lacking = []
  text = explain.report(c, {
    name: nil, folder: "", where: unseen.visible,
    load: file => {
      if not has(texts, file) {
        push(lacking, json.quoted(file))
      }
      get(texts, file)
    },
    how_test: count => str(count),
    found: counts => messages.say("\{\} and \{\}", counts)
  })
  return json.object({text: json.quoted(text), missing: json.listed(unique(lacking))})
}

fn translation(src, language, into) {
  detect.begin(src, language)
  made = rewrite.translate(src, into, file => nil, "")
  if made.mistake != nil {
    return mistake_json(src, made.mistake)
  }
  return json.object({text: json.quoted(made.text)})
}

fn library_json(language, reader) {
  languages.read_in(reader)
  return json.written(parts.library(language))
}

# The text that teaches an AI Osumium, with programs in a language.
fn lesson_json(language) {
  return json.quoted(teaching.text(language))
}

# `files` is a list with the name of a file, or an empty one.
fn addition_json(src, language, at, id, files) {
  places = places_of(src)
  file = nil
  if len(files) > 0 {
    file = files[1]
  }
  made = placing.added(src, character_at(places, at, len(src)), id, language, file)
  text = src
  for e in reverse(made.edits) {
    text = text[1..e.start] + e.text + text[e.end + 1..len(text)]
  }
  edits = map(made.edits, e => json.object({
    from: place(places, e.start), "to": place(places, e.end), text: json.quoted(e.text)
  }))
  places = places_of(text)
  return json.object({
    edits: json.listed(edits), select: json.listed(map(made.select, i => place(places, i))),
    after: place(places, made.after)
  })
}

fn look_json(src, language, at) {
  return json.quoted(placing.look_name(src, character_at(places_of(src), at, len(src)), language))
}

fn mistake_json(src, m) {
  lines = split(src[1..m.start], "\n")
  return json.object({problem: json.object({
    line: len(lines), col: len(lines[-1]) + 1, message: json.quoted(m.message),
    hint: json.quoted(m.hint)
  })})
}
