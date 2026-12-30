# Windows: what a program puts in them, what people have typed there, and
# what the page that shows them gets.
#
# window "…" { … } only notes its block. When the statements of the program
# are done, the page asks for the windows (page.os), and each block runs
# and makes a list of nodes, such as {k: "head", text: "…"}. Whenever
# somebody changes something, the blocks run again: there is nothing to
# update by hand. What people typed or chose stays, because every field has
# a state that is found by its label.

import "core"
import "designs"
import "fields"
import "grid"
import "json"
import "looks"
import "page"
import "world"

# The windows of the program:
#   title, body  from the program
#   nodes        what it shows: made by the last run of the block
#   wrong        whether that ended with a mistake
#   states       of its fields, by their ids
#   order        the fields that it shows now
#   blocks       those of its buttons and timers, by their ids
#   told         what these showed when they ran last, by their ids
#   look         its design, as window("…", …) says it
#   design       the same, and what its block says (see looks.os)
#   rules        the designs for all things of a kind in it
let WINDOWS = []

# What is being made now: the window, what holds the nodes (the window, a card
# or a row) and the list for them, how often each id has been used, and whether
# it is the block of a button that runs, and not that of the window. Then the
# design that things get from the blocks around them, that of the next thing
# alone, and those that blocks give to all things of a kind.
let NOW = {
  window: nil, holder: nil, nodes: [], used: {}, pressed: false,
  design: {}, next: {}, rules: {}
}

# The function that makes a node, where that has another name.
let MADE_BY = {head: "heading", text: "print", field: "input", check: "checkbox", big: "show_big"}

# The pictures that the program has shown. Each has its place here as its
# number: {type, at, size} for a photo (page.os), or {text} for a drawing.
# FILES has those of the files, by their names, as {version, n}, and DRAWINGS
# the numbers of the drawings, by their texts.
let PICTURES = []
let FILES = {}
let DRAWINGS = {}

# Which pictures the page has, by their numbers, and those that it gets with
# the next answer.
let SENT = {known: {}, photos: [], drawings: {}}

# Whether something has happened since the windows were made, and the number
# that the program has ended with, or nil.
let STATE = {changed: true, ended: nil}

# How many rows of a table, and bars of a chart, are shown at most.
let MOST_ROWS = 500
let MOST_BARS = 60
let MOST_POINTS = 2000

fn is_drawing() {
  return NOW.window != nil
}

fn put(node) {
  design = NOW.design
  if len(NOW.rules) > 0 {
    design = get(NOW.rules, thing_of(node), {}) + design
  }
  if len(NOW.next) > 0 {
    design = design + NOW.next
    NOW.next = {}
  }
  if len(design) > 0 {
    node.design = looks.fitting(design, thing_of(node))
  }
  push(NOW.nodes, node)
}

# The function that has made this node.
fn thing_of(node) {
  if node.k == "chart" and node.kind == "line" {
    return "line_chart"
  }
  return get(MADE_BY, node.k, node.k)
}

# ---------------------------------------------------------------- what can be where

fn want_window(name) {
  if NOW.window == nil {
    core.fail(said("window"), core.say1(said("\{}() works only in a window"), name),
      core.say2(said("put it in the block of a window: \{} \"…\" \{\{ \{}(…) \}\}"), named("window"), name))
  }
}

# For what is there in every drawing of the window.
fn want_drawing(name) {
  want_window(name)
  if NOW.pressed {
    core.fail(said("window"),
      core.say1(said("\{}() cannot be in the block of a button"), name),
      said("give a variable a value here, and make it appear with an if in the block of the window"))
  }
}

fn want_label(label, name) {
  if type(label) != "string" {
    core.rt_bad_arg(1, name, said("a string"), label)
  }
}

fn want_block(block, i, name) {
  if page.rt_is_function(block) == false {
    core.rt_bad_arg(i, name, said("a block or a function"), block)
  }
}

# Runs a block that makes the nodes in this one. On the page, they have the
# letters and the colors of what they are in.
fn fill(node, block) {
  before = [NOW.holder, NOW.nodes, NOW.design]
  NOW.holder = node
  NOW.nodes = node.nodes
  NOW.design = {}
  wrong = page.rt_run(block)
  NOW.holder = before[1]
  NOW.nodes = before[2]
  NOW.design = before[3]
  if wrong != nil {
    page.rt_again(wrong)
  }
}

# ---------------------------------------------------------------- windows and blocks

fn b_window(title, block) {
  name = named("window")
  if NOW.window != nil {
    core.fail(said("window"), core.say1(said("\{}() cannot be in a window"), name),
      said("write the windows one after the other"))
  }
  want_label(title, name)
  want_block(block, 2, name)
  push(WINDOWS, {
    title: title, body: block, nodes: [], wrong: false, states: {}, order: [],
    blocks: {}, told: {}, look: NOW.next, design: {}, rules: {}
  })
  NOW.next = {}
}

fn b_window_only(block) {
  b_window("", block)
}

fn b_row(block) {
  want_window(named("row"))
  want_block(block, 1, named("row"))
  node = {k: "row", nodes: []}
  put(node)
  fill(node, block)
}

fn b_card(title, block) {
  want_window(named("card"))
  want_block(block, 2, named("card"))
  node = {k: "card", title: str(title), nodes: []}
  put(node)
  fill(node, block)
}

fn b_card_only(block) {
  want_window(named("card"))
  want_block(block, 1, named("card"))
  b_card("", block)
}

# ---------------------------------------------------------------- how it looks

# The color of the window, the card or the row that this is in.
fn b_color(c) {
  want_drawing(named("color"))
  add_to_holder({color: looks.colors(c, nil)})
}

# The color of what the block shows. A list has a color for each line or bar of
# a chart.
fn b_color_in(c, block) {
  want_window(named("color"))
  want_block(block, 2, named("color"))
  run_with({color: looks.colors(c, nil)}, {}, block)
}

fn add_to_holder(design) {
  NOW.holder.design = get(NOW.holder, "design", {}) + design
}

# Runs a block whose things have this design, or in which all things of some
# kinds have the designs in `rules`.
fn run_with(design, rules, block) {
  before = [NOW.design, NOW.rules]
  NOW.design = NOW.design + design
  NOW.rules = with_rules(NOW.rules, rules)
  wrong = page.rt_run(block)
  NOW.design = before[1]
  NOW.rules = before[2]
  if wrong != nil {
    page.rt_again(wrong)
  }
}

fn with_rules(rules, more) {
  if len(more) == 0 {
    return rules
  }
  made = rules + {}
  for thing in keys(more) {
    made[thing] = get(rules, thing, {}) + more[thing]
  }
  return made
}

# design(size: 20): how the window, the card or the row that this is in looks.
# design(size: 20) \{ … }: the things in the block.
# design(button, size: 20): all buttons there, or in the block.
# `given` has what is written with names, and `items` the rest: for a function
# that makes a thing its name in English.
fn things_named() {
  return [
    named("button"), named("row"), named("card"), named("heading"), named("image"), named("checkbox"),
    named("slider"), named("select"), named("table"), named("chart"), named("line_chart"), named("show_big"),
    named("input"), named("print")
  ]
}

fn rt_design(given, items) {
  name = named("design")
  want_window(name)
  block = nil
  if len(items) > 0 {
    if page.rt_is_block(items[-1]) {
      block = items[-1]
      items = items[1..len(items) - 1]
    }
  }
  for thing in items {
    if type(thing) != "string" or not (thing in designs.THINGS) {
      shown = core.show(thing)
      hint = core.say2(said("write how something looks with a name: \{}(\{}: 20)"), name, looks.in_words("size"))
      if page.rt_is_function(thing) {
        shown = page.rt_name_of(thing)
        hint = core.say1(said("these can be used: \{}"), looks.listed(things_named()))
      }
      core.fail(said("type"), core.say2(said("\{} does not know \{}"), name, shown), hint)
    }
  }
  if block == nil {
    want_drawing(name)
  }
  if len(items) == 0 {
    if block != nil {
      run_with(looks.read(given, nil, name), {}, block)
    } else {
      add_to_holder(looks.read(given, get(NOW.holder, "k", "window"), name))
    }
    return nil
  }
  rules = {}
  for thing in items {
    rules[thing] = looks.read(given, thing, name)
  }
  if block != nil {
    run_with({}, rules, block)
  } else {
    NOW.holder.rules = with_rules(get(NOW.holder, "rules", {}), rules)
  }
}

# When the program calls it as a value, it has no names.
fn b_design(items) {
  rt_design({}, items)
}

# heading("Menu", size: 34): the design of the thing that this call makes next.
# `thing` is the English name of the function, and `called` that in the program.
fn rt_design_next(given, thing, called) {
  if thing != "window" {
    want_window(called)
  }
  NOW.next = looks.read(given, thing, called)
}

# ---------------------------------------------------------------- pictures

# `source` is the name of a file, or a drawing: the text of an SVG file.
fn b_image(source) {
  b_image_about(source, nil)
}

# `about` says what the picture shows, for those who cannot see it. Without it
# the page takes the name of the file.
fn b_image_about(source, about) {
  name = named("image")
  want_window(name)
  if type(source) != "string" {
    core.rt_bad_arg(1, name, said("the name of a picture file"), source)
  }
  title = ""
  if starts_with(source, "http://") or starts_with(source, "https://") {
    core.fail(said("window"), said("a window shows no pictures from the internet"),
      said("save the picture beside the program, and write the name of that file"))
  }
  if starts_with(trim(source), "<") {
    if not contains(source, "<svg") {
      core.fail(said("window"), said("this text is no drawing: there is no <svg> in it"),
        core.say1(said("a drawing looks like this: \{}"),
          "<svg viewBox='0 0 100 100'><circle cx='50' cy='50' r='40'/></svg>"))
    }
    n = drawing(source)
  } else {
    n = picture_in(source, name)
    title = title_of(source)
  }
  if about == nil {
    about = ""
  }
  put({k: "image", n: n, about: str(about), title: title})
}

fn drawing(text) {
  if not has(DRAWINGS, text) {
    push(PICTURES, {text: text})
    DRAWINGS[text] = len(PICTURES)
  }
  return DRAWINGS[text]
}

# A file is read again only after it has been changed.
fn picture_in(path, name) {
  version = page.rt_version(path)
  known = get(FILES, path)
  if known == nil or known.version != version {
    known = {version: version, n: picture_from(path, page.rt_read_picture(path, name))}
    FILES[path] = known
  }
  return known.n
}

fn picture_from(path, found) {
  kind = found[1]
  if kind == "image/svg+xml" {
    text = page.rt_drawing(found[2], found[3])
    if contains(text, "<svg") {
      return drawing(text)
    }
    kind = nil
  }
  if kind == nil or kind == "image/heic" {
    hint = said("use a JPEG, PNG, GIF, WebP, AVIF or SVG file")
    if kind != nil {
      hint = said("it is a photo in the format HEIC, as phones make them: save it as JPEG first")
    }
    core.fail(said("file"), core.say1(said("'\{}' is no picture that browsers can show"), path), hint)
  }
  push(PICTURES, {type: kind, at: found[2], size: found[3]})
  return len(PICTURES)
}

# What a picture is called when the program does not say it: "my cat" for
# "photos/my_cat.jpg".
fn title_of(path) {
  file = split(replace(path, "\\", "/"), "/")[-1]
  parts = split(file, ".")
  if len(parts) > 1 {
    file = join(parts[1..len(parts) - 1], ".")
  }
  return trim(replace(replace(file, "_", " "), "-", " "))
}

# The page has to get this picture, if it does not have it yet.
fn send_picture(n) {
  key = str(n)
  if not has(SENT.known, key) {
    SENT.known[key] = true
    one = PICTURES[n]
    if has(one, "text") {
      SENT.drawings[key] = one.text
    } else {
      push(SENT.photos, [key, one.type, one.at, one.size])
    }
  }
}

fn photos() {
  return SENT.photos
}

# ---------------------------------------------------------------- texts and buttons

fn b_heading(text) {
  want_window(named("heading"))
  put({k: "head", text: str(text)})
}

# print(…) in a window.
fn print_text(text) {
  put({k: "text", text: text})
}

fn b_button(label, block) {
  name = named("button")
  want_drawing(name)
  want_label(label, name)
  want_block(block, 2, name)
  id = new_id("button", label)
  NOW.window.blocks[id] = block
  put({k: "button", id: id, label: label, nodes: get(NOW.window.told, id, [])})
}

fn b_button_only(label) {
  core.fail(said("window"), core.say1(said("\{}() has nothing to do when it is pressed"), named("button")),
    core.say2(said("write what it does in a block: \{} \{} \{\{ … \}\}"), named("button"), json.b_json_text(str(label))))
}

fn b_timer(time, block) {
  name = named("timer")
  want_drawing(name)
  want_block(block, 2, name)
  seconds = page.rt_seconds(time)
  if seconds == nil {
    core.rt_bad_arg(1, name, said("a time"), time)
  }
  if seconds < 0.05 {
    seconds = 0.05
  }
  id = new_id("timer", str(time))
  NOW.window.blocks[id] = block
  told = get(NOW.window.told, id, [])
  put({k: "timer", id: id, ms: ceil(seconds * 1000), nodes: told})
}

# ---------------------------------------------------------------- fields

# The same label again in one window gets a number after it.
fn new_id(kind, label) {
  id = kind + " " + label
  n = get(NOW.used, id, 0) + 1
  NOW.used[id] = n
  if n > 1 {
    return id + " " + n
  }
  return id
}

# The state of the field that is here now. `given` is the value that the
# program gives it. A field has that until somebody types something else, and
# again when the program gives another one.
fn state_of(kind, label, given, name) {
  want_drawing(name)
  want_label(label, name)
  id = new_id(kind, label)
  states = NOW.window.states
  if has(states, id) {
    s = states[id]
    if not is_same(s.given, given) {
      s.given = given
      if not is_same(s.value, given) {
        put_back(s)
      }
    }
  } else {
    s = {id: id, kind: kind, label: label, given: given, value: given,
      text: "", problem: nil, times: 0}
    states[id] = s
    put_back(s)
  }
  push(NOW.window.order, s)
  return s
}

# The value that the program gives it. The page writes over what is typed in
# a field only when `times` is another number than before.
fn put_back(s) {
  s.value = s.given
  if not (s.kind in ["check", "slider", "select"]) {
    s.text = fields.text_of(s.given)
  }
  s.problem = nil
  s.times += 1
}

fn is_same(a, b) {
  return type(a) == type(b) and str(a) == str(b)
}

fn b_input(label) {
  if NOW.window == nil {
    return world.b_input_after(label)
  }
  return b_input_or(label, nil)
}

fn b_input_or(label, value) {
  if NOW.window == nil {
    return fields.b_input_or(label, value)
  }
  name = named("input")
  kind = fields.kind_of(value, name)
  if kind == "check" {
    return b_checkbox_or(label, value)
  }
  if value == nil {
    value = ""
  }
  s = state_of(kind, label, value, name)
  marks = fields.marks_of(value)
  put({k: "field", kind: kind, s: s, before: marks[1], after: marks[2],
    blank: kind == "text" and value == "", steps: kind == "number" and is_step(value)})
  return s.value
}

# Whether one more or one less makes a difference, as for a number of people.
fn is_step(n) {
  return n >= 0 and n <= 50 and floor(n) == n
}

fn b_checkbox(label) {
  return b_checkbox_or(label, false)
}

fn b_checkbox_or(label, on) {
  s = state_of("check", label, on == true, named("checkbox"))
  put({k: "check", s: s})
  return s.value
}

fn b_slider(label, items) {
  want_items(items, named("slider"))
  return b_slider_from(label, items, items[1])
}

fn b_slider_from(label, items, value) {
  name = named("slider")
  want_items(items, name)
  s = state_of("slider", label, value, name)
  at = place_in(items, s, name)
  put({k: "slider", s: s, at: at - 1, most: len(items) - 1, shown: fields.shown(items[at]),
    first: fields.shown(items[1]), last: fields.shown(items[-1])})
  s.items = items
  return items[at]
}

fn b_select(label, items) {
  want_items(items, named("select"))
  return b_select_from(label, items, items[1])
}

fn b_select_from(label, items, value) {
  name = named("select")
  want_items(items, name)
  s = state_of("select", label, value, name)
  at = place_in(items, s, name)
  put({k: "select", s: s, at: at - 1, items: map(items, item => fields.shown(item))})
  s.items = items
  return items[at]
}

fn want_items(items, name) {
  if page.rt_is_list(items) == false {
    core.rt_bad_arg(2, name, said("a list or a range"), items)
  }
  if len(items) == 0 {
    core.fail(said("window"), core.say1(said("\{}() has nothing to choose from"), name),
      said("the list is empty"))
  }
}

# Where the value of s is in the items. When what somebody chose is no longer
# there, it is the value that the program gives.
fn place_in(items, s, name) {
  at = index_of(items, s.value)
  if at == nil {
    put_back(s)
    at = index_of(items, s.value)
  }
  if at == nil {
    core.fail(said("window"),
      core.say2(said("\{}() starts with \{}, which is not one of the choices"), name, fields.shown(s.given)), nil)
  }
  return at
}

fn b_reset() {
  want_window(named("reset"))
  back(NOW.window, nil)
}

fn b_reset_one(label) {
  want_window(named("reset"))
  want_label(label, named("reset"))
  back(NOW.window, label)
}

fn back(w, label) {
  if not NOW.pressed {
    core.fail(said("window"),
      core.say1(said("\{}() works only in the block of a button"), named("reset")), nil)
  }
  found = false
  for id, s in w.states {
    if label == nil or s.label == label {
      put_back(s)
      found = true
    }
  }
  if not found and label != nil {
    core.fail(said("window"), core.say1(said("there is no field '\{}'"), label),
      said("write its label as in the window"))
  }
}

# ---------------------------------------------------------------- numbers, tables and charts

fn b_big(label, value) {
  want_window(named("show_big"))
  marks = fields.marks_of(value, core.rt_number_of(value))
  text = fields.shown(value)
  if marks[1] != "" or marks[2] != "" or type(value) == "number" {
    text = fields.number_text(value)
  }
  before = marks[1]
  if before != "" and starts_with(text, "-") {
    # -$5 and not $-5
    before = "-" + before
    text = text[2..len(text)]
  }
  put({k: "big", label: str(label), before: before, text: text, after: marks[2]})
}

fn b_big_only(value) {
  b_big("", value)
}

fn b_table(v) {
  name = named("table")
  if NOW.window == nil {
    # Outside the window it is text, as in a program that has none.
    grid.b_table(v)
    return nil
  }
  found = grid.rows_of(v, name)
  rows = found.rows
  most = grid.widest(rows)
  if found.titles != nil {
    most = max(most, len(found.titles))
  }
  counts = grid.counts_of(rows, most)
  shown = rows
  if len(rows) > MOST_ROWS {
    shown = rows[1..MOST_ROWS]
  }
  put({
    k: "table", titles: found.titles, counts: counts, more: len(rows) - len(shown),
    rows: grid.texts_of(shown, most)
  })
}

fn b_chart(v) {
  chart(v, named("chart"), "bars", MOST_BARS)
}

fn b_line_chart(v) {
  chart(v, named("line_chart"), "line", MOST_POINTS)
}

fn chart(v, name, kind, most) {
  want_window(name)
  labels = []
  series = []
  if grid.is_map(v) {
    labels = keys(v)
    series = [{title: "", values: values(v)}]
    if len(v) > 0 and all(values(v), grid.is_map) {
      # A map for each color: the names are those of all of them.
      titles = labels
      labels = []
      for one in v {
        for label in keys(v[one]) {
          if not (label in labels) {
            push(labels, label)
          }
        }
      }
      series = map(titles, one => {title: one, values: map(labels, label => get(v[one], label, nil))})
    }
  } else if grid.is_list(v) and all(v, grid.is_count) {
    labels = map(1..len(v), i => str(i))
    series = [{title: "", values: v + []}]
  } else {
    found = grid.rows_of(v, name)
    titles = found.titles
    if titles == nil {
      titles = map(1..grid.widest(found.rows), i => "")
    }
    place = nil
    for i, title in titles {
      items = filter(grid.column(found.rows, i), item => item != nil)
      if len(items) > 0 and all(items, grid.is_count) and (place != nil or i > 1) {
        push(series, {title: title, values: grid.column(found.rows, i)})
      } else if place == nil {
        place = i
      }
    }
    if place != nil {
      labels = map(grid.column(found.rows, place), item => fields.shown(item))
    }
  }
  sample = nil
  for one in series {
    for x in one.values {
      if x != nil and not grid.is_count(x) {
        core.rt_bad_arg(1, name, said("numbers for the names"), x)
      }
      if sample == nil and x != nil {
        sample = x
      }
    }
  }
  if sample == nil {
    if len(labels) > 0 or not grid.is_map(v) and len(v) > 0 {
      core.rt_bad_arg(1, name, said("numbers for the names"), v)
    }
    series = []
  }
  shown = []
  for one in series {
    push(shown, {title: one.title, values: map(some(one.values, most), x => plain_number(x, sample, name)),
      texts: map(some(one.values, most), x => fields.shown(x))})
  }
  marks = fields.marks_of(sample)
  put({k: "chart", kind: kind, labels: some(labels, most), series: shown,
    before: marks[1], after: marks[2], more: max(0, len(labels) - most)})
}

fn some(items, most) {
  if len(items) > most {
    return items[1..most]
  }
  return items
}

# A number for the page, all of them in one unit.
fn plain_number(x, sample, name) {
  if x == nil {
    return nil
  }
  same = x
  if core.rt_is_amount(sample) and core.rt_is_amount(x) {
    same = page.rt_in_unit(x, core.rt_amount(1, core.rt_unit_of(sample)))
  } else if core.rt_is_amount(sample) or core.rt_is_amount(x) {
    same = nil
  }
  if same == nil {
    core.fail(said("unit"),
      core.say3(said("\{}() cannot show \{} and \{} on one scale"), name, fields.shown(sample), fields.shown(x)),
      said("give it only the numbers that belong together"))
  }
  return str(core.rt_number_of(same))
}

# ---------------------------------------------------------------- drawing

fn draw(w) {
  order = w.order
  w.order = []
  w.blocks = {}
  w.design = w.look
  w.rules = {}
  nodes = []
  wrong = run(w, nodes, w.body, false)
  w.nodes = nodes
  w.wrong = wrong
  if wrong {
    # What it did not get to is still there next time.
    for s in order {
      if not (s.id in map(w.order, one => one.id)) {
        push(w.order, s)
      }
    }
  }
}

# Runs a block of the window, and puts what it makes, and what went wrong in
# it, in the list. Returns whether something did.
fn run(w, nodes, block, pressed) {
  NOW.window = w
  NOW.holder = w
  NOW.nodes = nodes
  NOW.used = {}
  NOW.pressed = pressed
  NOW.design = {}
  NOW.next = {}
  NOW.rules = {}
  wrong = page.rt_run(block)
  NOW.window = nil
  if wrong == nil {
    return false
  }
  if page.rt_is_exit(wrong) {
    STATE.ended = page.rt_exit_code(wrong)
    return true
  }
  page.rt_tell(wrong)
  about = page.rt_about(wrong)
  push(nodes, {
    k: "error", kind: about[1], text: about[2], hint: about[3], file: about[4],
    line: about[5], before: about[6], place: about[7], after: about[8]
  })
  return true
}

# While a field has something in it that is no value, the window stays as it
# was.
fn is_held(w) {
  return any(w.order, s => s.problem != nil)
}

fn draw_all() {
  STATE.changed = false
  for w in WINDOWS {
    if STATE.ended == nil and not is_held(w) {
      draw(w)
    }
  }
}

# ---------------------------------------------------------------- what people do

# `commas` is whether the keys of the device have a comma for the decimals.
fn change(w, s, v, commas) {
  if s.kind == "check" {
    s.value = v == true
  } else if s.kind in ["slider", "select"] {
    if v >= 0 and v < len(s.items) {
      s.value = s.items[v + 1]
    }
  } else {
    s.text = v
    found = fields.read(v, s.kind, s.given, commas)
    s.problem = get(found, "problem")
    if s.problem == nil {
      s.value = found.value
    }
  }
  # What a button showed was about the values before.
  w.told = {}
  STATE.changed = true
}

# Somebody pressed a button, or the time of a timer has come.
fn press(w, id) {
  if STATE.changed {
    draw_all()
  }
  if is_held(w) or STATE.ended != nil or not has(w.blocks, id) {
    return nil
  }
  nodes = []
  w.told[id] = nodes
  run(w, nodes, w.blocks[id], true)
  STATE.changed = true
}

# The answer for the page, as JSON. No events ask for the page's own words too.
# Each event is \{w, id, v\} for a new value, with `commas` for a number where
# people write 3,20, or \{w, id\} for a button and a timer; \{picture\} asks for
# the picture with this number again.
fn answer(text) {
  events = json.b_json_parse(text)
  SENT.photos = []
  SENT.drawings = {}
  if len(events) == 0 {
    SENT.known = {}
  }
  for e in filter(events, e => has(e, "picture")) {
    remove(SENT.known, str(e.picture))
  }
  for e in filter(events, e => has(e, "w")) {
    w = get_window(e.w)
    if w != nil and STATE.ended == nil {
      if has(e, "v") {
        if has(w.states, e.id) {
          change(w, w.states[e.id], e.v, has(e, "commas"))
        }
      } else {
        press(w, e.id)
      }
    }
  }
  if STATE.changed {
    draw_all()
  }
  found = {ended: STATE.ended, windows: map(WINDOWS, w => shown_window(w))}
  if len(events) == 0 {
    found.words = {
      language: said("en"), here: said("The window is here: \{}"),
      more: said("and \{} more"),
      drawing: said("a drawing"), broken: said("This picture cannot be shown."), close: said("Close"),
      ended: said("The program has ended. You can close this page."),
      stopped: said("The program is not running any more. Start it again to go on.")
    }
  }
  if len(SENT.drawings) > 0 {
    found.drawings = SENT.drawings
  }
  return json.b_json_text(found)
}

fn shown_window(w) {
  found = looks.seen(w.design, looks.outside())
  place = found.place
  place.rules = w.rules
  return {
    title: w.title, held: is_held(w), c: get(found, "c"), d: found.d,
    nodes: map(w.nodes, node => for_page(node, place))
  }
}

fn get_window(i) {
  if i < 1 or i > len(WINDOWS) {
    return nil
  }
  return WINDOWS[i]
}

# A node as the page gets it: with what its field has now, and with the colors
# that suit the place where it is.
fn for_page(node, place) {
  design = get(node, "design", {})
  if len(place.rules) > 0 {
    design = get(place.rules, thing_of(node), {}) + design
  }
  if node.k == "image" {
    send_picture(node.n)
  }
  if len(design) == 0 and not has(node, "s") and not has(node, "nodes") {
    return node
  }
  made = {}
  for key, v in node {
    if not (key in ["s", "nodes", "design", "rules"]) {
      made[key] = v
    }
  }
  if len(design) > 0 {
    found = looks.seen(design, place)
    place = found.place
    made.d = found.d
    if has(found, "c") {
      made.c = found.c
    }
  }
  if has(node, "s") {
    s = node.s
    made.id = s.id
    made.label = s.label
    made.times = s.times
    if s.kind == "check" {
      made.on = s.value
    } else if node.k == "field" {
      made.text = s.text
      made.problem = s.problem
      made.tidy = s.text
      if s.problem == nil and s.kind in ["number", "amount"] {
        made.tidy = fields.text_of(s.value)
      }
    }
  }
  if has(node, "nodes") {
    if has(node, "rules") {
      place = place + {rules: with_rules(place.rules, node.rules)}
    }
    made.nodes = map(node.nodes, one => for_page(one, place))
  }
  return made
}

fn has_windows() {
  return len(WINDOWS) > 0
}

# The number that the program ends with, once it has asked to.
fn ended() {
  return STATE.ended
}
