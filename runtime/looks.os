# How a program wants its windows to look, and what is in them (designs.os
# has the words).
#
# A design is a map with what the program has changed: {size: 34, background:
# ["#f6efe3"]}. `read` makes it from the words of the program, and stops the
# program where they make no sense. `seen` makes what the page gets of it: only
# there is it known what is behind each thing, and which colors are read there.

import "core"
import "designs"
import "page"
import "tones"

# The color that windows have on most devices: see page/devices.css.
let USUAL = "blue"

# Colors that were worked out once: tones.tones by the color and the ground, and
# tones.ground_of by its colors.
let TONES = {}
let GROUNDS = {}

# ---------------------------------------------------------------- what the program says

# The design that a program gives as {name: value}, with its own words for the
# names. `thing` is what it is for, or nil when that is a whole block, and
# `called` the function as the program writes it.
fn read(given, thing, called) {
  design = {}
  for written in keys(given) {
    name = designs.property(written)
    if name == nil {
      core.fail(said("name"), core.say2(said("\{} has nothing that is called '\{}'"), called, written),
        meant(written, designs.names_in(said("en"))))
    }
    if thing != nil and has(designs.ONLY, name) and not (thing in designs.ONLY[name]) {
      core.fail(said("name"), core.say2(said("\{} has nothing that is called '\{}'"), called, written),
        core.say1(said("only these have it: \{}"), listed(places_of(name))))
    }
    if given[written] != nil {
      design[name] = kept(designs.takes(name), given[written], written)
    }
  }
  return design
}

# The design without what such a thing does not have. It can come from a block,
# or from a rule, that is for others too.
fn fitting(design, thing) {
  for name in keys(designs.ONLY) {
    if has(design, name) {
      if not (thing in designs.ONLY[name]) {
        design = filter(design, (v, one) => one != name)
      }
    }
  }
  return design
}

fn places_of(name) {
  places = {window: named("window"), card: named("card"), row: named("row")}
  return map(designs.ONLY[name], thing => places[thing])
}

fn listed(items) {
  if said("en") in ["ja", "zh"] {
    return join(items, "、")
  }
  return join(items, ", ")
}

# A hint for a word that is not one of `offered`.
fn meant(word, offered) {
  near = nil
  for other in offered {
    near = core.nearer(lower(word), other, near)
  }
  if near != nil {
    return core.say1(said("did you mean '\{}'?"), near)
  }
  return core.say1(said("these can be used: \{}"), listed(offered))
}

fn wrong(written, what, v) {
  core.fail(said("type"), core.say3(said("'\{}' must be \{} (got \{})"), written, what, core.kind_name(v)), nil)
}

# A value as designs keep it.
fn kept(takes, v, written) {
  if takes == "colors" {
    return colors(v, written)
  }
  if takes == "color" {
    return color(v, written)
  }
  if takes == "ground" {
    if type(v) == "string" and designs.meant("ground", v) != nil {
      return []
    }
    return colors(v, written)
  }
  if takes == "number" {
    return number(v, written, 0)
  }
  if takes == "any number" {
    return number(v, written, -1000)
  }
  if takes == "count" {
    if type(v) != "number" or v < 1 or v != floor(v) {
      wrong(written, said("a whole number"), v)
    }
    return v
  }
  if takes == "sides" {
    if type(v) == "list" and len(v) in [2, 3, 4] {
      return map(v, x => number(x, written, 0))
    }
    return [number(v, written, 0)]
  }
  if takes == "room" {
    if type(v) == "percent" {
      return str(round(core.rt_number_of(v), 4)) + "%"
    }
    return number(v, written, 0)
  }
  if takes == "switch" or takes == "weight" and type(v) == "bool" {
    if type(v) != "bool" {
      wrong(written, said("true or false"), v)
    }
    if takes == "weight" {
      if v { return 700 }
      return 400
    }
    return v
  }
  if takes == "weight" {
    if type(v) == "string" {
      wrong(written, said("true or false"), v)
    }
    return max(1, min(1000, number(v, written, 0)))
  }
  if takes == "border" or takes == "shadow" {
    return line(takes, v, written)
  }
  if type(v) != "string" {
    wrong(written, said("a string"), v)
  }
  if takes == "text" {
    return v
  }
  word = designs.meant(takes, v)
  if word == nil and takes == "font" {
    # The name of one that is on the computer.
    return "=" + v
  }
  if word == nil {
    core.fail(said("name"), core.say2(said("'\{}' cannot be '\{}'"), written, v),
      meant(v, designs.words_in(takes, said("en"))))
  }
  return word
}

# A number, where 16 is the usual size of letters. 5 cm are as long as that, on
# most screens.
fn number(v, written, least) {
  x = page.rt_points(v)
  if x == nil {
    wrong(written, said("a number"), v)
  }
  return max(least, min(10000, x))
}

# How wide a border is, or how far something is above what is behind it; or its
# color; or both in a list.
fn line(takes, v, written) {
  made = {}
  items = v
  if type(v) != "list" {
    items = [v]
  }
  for x in items {
    if type(x) == "string" {
      made.color = color(x, written)
    } else if type(x) == "bool" {
      made.much = x
    } else {
      made.much = number(x, written, 0)
    }
  }
  return made
}

fn colors(v, written) {
  if type(v) == "list" and len(v) > 0 {
    return map(v, one => color(one, written))
  }
  return [color(v, written)]
}

# The name or the code of a color, if there is such a color. What color(…) gets
# has no name: nil.
fn color(v, written) {
  if type(v) != "string" {
    if written == nil {
      core.rt_bad_arg(1, named("color"), said("the name of a color"), v)
    }
    wrong(written, said("the name of a color"), v)
  }
  if tones.find(v) == nil {
    # Those that are offered in the language of the reader come first.
    offered = tones.names_in(said("en"))
    near = nearest(lower(v), offered)
    if near == nil {
      near = nearest(lower(v), tones.names_of(nil))
    }
    hint = core.say1(said("the colors are \{}; any other is written like #1a7f5c"), listed(offered))
    if near != nil {
      hint = core.say1(said("did you mean '\{}'?"), near)
    }
    core.fail(said("name"), core.say1(said("there is no color '\{}'"), v), hint)
  }
  return v
}

fn nearest(name, names) {
  near = nil
  for other in names {
    near = core.nearer(name, other, near)
  }
  return near
}

# ---------------------------------------------------------------- what the page gets

# Where things are: the ground that is behind them, when the program has said
# one, as {lab, key}; the colors that the program gives to what is there; and
# the designs for all things of a kind, by the names of their functions.
fn outside() {
  return {ground: nil, colors: nil, rules: {}}
}

# What the page gets for a thing at `place` that has this design: {c, d}. `c`
# has its colors as tones.os makes them, and `d` all the rest: names as in
# designs.os, and
#
#   ground   the colors behind it, as codes, or none
#   night    whether these are dark; then what is read there: `on` for words,
#            `quiet` for those that matter less, `sheet` for the sheets on it,
#            and `solid` for these when nothing is to be seen through them
#   ink      the color of the words that the program wants, by day and by night
#   border, shadow   how much, and the color or nil
#
# `place` is where the things in it are.
fn seen(design, place) {
  ground = place.ground
  own = get(design, "color")
  tints = own
  d = {}
  if has(design, "background") {
    codes = map(design.background, code_for)
    d.ground = codes
    if len(codes) > 0 {
      key = join(codes, " ")
      if not has(GROUNDS, key) {
        GROUNDS[key] = tones.ground_of(codes)
      }
      under = GROUNDS[key]
      ground = {lab: under.lab, key: key}
      for name in ["night", "on", "quiet", "sheet", "solid", "under"] {
        if has(under, name) {
          d[name] = under[name]
        }
      }
      if own == nil {
        tints = colors_on(ground, place.colors)
      }
    }
  }
  if has(design, "text_color") {
    found = tones_on(design.text_color, ground)
    d.ink = [found[4], found[8]]
  }
  for name in ["border", "shadow"] {
    if has(design, name) {
      d[name] = line_for_page(design[name])
    }
  }
  for name in keys(design) {
    if not (name in ["color", "text_color", "background", "border", "shadow"]) {
      d[name] = design[name]
    }
  }
  found = {d: d, place: {ground: ground, colors: tints, rules: place.rules}}
  if tints == nil {
    found.place.colors = place.colors
    return found
  }
  found.c = map(tints, text => tones_on(text, ground))
  if own == nil {
    # The program has not asked for words in this color.
    one = found.c[1]
    found.c = [one[1..3] + [d.on] + one[5..7] + [d.on] + one[9..10]]
  }
  return found
}

# The code of a color, given its name.
fn code_for(text) {
  code = tones.code_of(text)
  if code == nil {
    return tones.digits_of(tones.find(text))
  }
  return code
}

fn tones_on(text, ground) {
  key = text
  lab = nil
  if ground != nil {
    key = text + " " + ground.key
    lab = ground.lab
  }
  if not has(TONES, key) {
    TONES[key] = tones.tones(text, lab)
  }
  return TONES[key]
}

# The color of buttons on a ground that the program has said, when it has not
# said that too: the one that is around it, if it can be seen there.
fn colors_on(ground, around) {
  if around != nil and tones.contrast(tones.find(around[1]), ground.lab) >= 2 {
    return [around[1]]
  }
  found = tones.accent_on(ground.lab)
  if found == nil {
    found = USUAL
  }
  return [found]
}

# [how much, its color or nil]
fn line_for_page(v) {
  much = get(v, "much", true)
  code = nil
  if has(v, "color") {
    code = code_for(v.color)
  }
  return [much, code]
}

# A name as programs of the reader would write it, for a hint: "size" is 大きさ
# in Japanese.
fn in_words(name) {
  return designs.name_for(name, said("en"))
}
