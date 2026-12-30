# Tables: what they are made of, for a window (see windows.os), and how they
# look as text.

import "core"
import "fields"
import "widths"

fn is_map(v) {
  return type(v) == "map"
}

# An object as the map of its fields, and other values as they are.
fn as_map(v) {
  fields_there = core.rt_fields(v)
  if fields_there == nil {
    return v
  }
  return fields_there
}

fn is_list(v) {
  return type(v) == "list"
}

fn is_count(v) {
  return type(v) == "number" or core.rt_is_amount(v)
}

# The rows of a table as lists, and the titles of its columns, or nil.
fn rows_of(v, name) {
  if is_map(v) or core.rt_fields(v) != nil {
    alone = as_map(v)
    return {titles: nil, rows: map(keys(alone), key => [key, alone[key]])}
  }
  if not is_list(v) {
    core.rt_bad_arg(1, name, said("a list of maps"), v)
  }
  v = map(v, as_map)
  if any(v, row => not is_map(row) and not is_list(row)) {
    if any(v, row => is_map(row) or is_list(row)) {
      core.rt_bad_arg(1, name, said("a list of maps"), v)
    }
    # A list of numbers or texts is one column.
    return {titles: nil, rows: map(v, one => [one])}
  }
  titles = []
  if any(v, row => not is_map(row)) {
    if any(v, row => not is_list(row)) {
      core.rt_bad_arg(1, name, said("a list of maps"), v)
    }
    if any(v[1], title => title != nil and type(title) != "string") {
      return {titles: nil, rows: map(v, row => row + [])}
    }
    # The first list has only texts: these are the titles.
    return {titles: map(v[1], title => fields.shown(title)), rows: map(v[2..len(v)], row => row + [])}
  }
  known = {}
  for row in v {
    for key in keys(row) {
      if not has(known, key) {
        known[key] = true
        push(titles, key)
      }
    }
  }
  return {titles: titles, rows: map(v, row => map(titles, title => get(row, title)))}
}

fn widest(rows) {
  most = 0
  for row in rows {
    most = max(most, len(row))
  }
  return most
}

fn column(rows, i) {
  return map(rows, row => item_of(row, i))
}

fn item_of(row, i) {
  if i > len(row) {
    return nil
  }
  return row[i]
}

# Which columns have only numbers, which stand at the right.
fn counts_of(rows, most) {
  found = []
  for i in 1..most {
    items = filter(column(rows, i), item => item != nil)
    push(found, len(items) > 0 and all(items, is_count))
  }
  return found
}

# The rows as texts. In a column of money all have cents when one has them:
# $3.00 above $12.50.
fn texts_of(rows, most) {
  cents = map(1..most, i => any(column(rows, i), item => core.rt_is_amount(item) and
    core.rt_unit_of(item).cents and contains(fields.number_text(item), ".")))
  return map(rows, row => map(1..len(row), i => fields.shown(row[i], cents[i])))
}

# ---------------------------------------------------------------- as text

# table(rows) in a program that has no window.
fn b_table(v) {
  found = rows_of(v, named("table"))
  most = widest(found.rows)
  if found.titles != nil {
    most = max(most, len(found.titles))
  }
  if most > 0 {
    print(as_text(found, most))
  }
}

fn as_text(found, most) {
  rows = texts_of(found.rows, most)
  if found.titles != nil {
    rows = [found.titles] + rows
  }
  rows = map(rows, row => map(1..most, i => in_one_line(item_of(row, i))))
  sizes = map(1..most, i => max(map(column(rows, i), widths.of_text)))
  counts = counts_of(found.rows, most)
  lines = map(rows, row => line_of(row, sizes, counts))
  if found.titles != nil {
    lines = [lines[1], join(map(sizes, size => "-" * size), "  ")] + lines[2..len(lines)]
  }
  return join(lines, "\n")
}

# What stands in one cell may have several lines, or be missing.
fn in_one_line(text) {
  if text == nil {
    return ""
  }
  return replace(replace(replace(text, "\r", ""), "\n", " "), "\t", " ")
}

fn line_of(row, sizes, counts) {
  line = ""
  room = 0
  for i, text in row {
    # What stands before the text: nothing at the end of a line.
    size = widths.of_text(text)
    free = sizes[i] - size
    if text == "" {
      room += free + 2
      continue
    }
    if counts[i] {
      line += " " * (room + free) + text
      room = 2
    } else {
      line += " " * room + text
      room = free + 2
    }
  }
  return line
}

# align(x, 10), with numbers at the right, and align(x, 10, "center").
fn b_align(x, width) {
  if is_count(x) {
    return aligned(x, width, "right")
  }
  return aligned(x, width, "left")
}

# The words for each side, in the seven languages.
let SIDES = {
  left: split("left start 左 左寄せ 左揃え 左对齐 左對齊 왼쪽 izquierda gauche esquerda", " "),
  center: split("center centre middle 中央 真ん中 中央揃え 居中 가운데 centro centré", " "),
  right: split("right end 右 右寄せ 右揃え 右对齐 右對齊 오른쪽 derecha droite direita", " ")
}

fn b_align_to(x, width, side) {
  if type(side) == "string" {
    for name, words in SIDES {
      if lower(trim(side)) in words {
        return aligned(x, width, name)
      }
    }
  }
  core.rt_bad_arg(3, named("align"), said("\"left\", \"center\" or \"right\""), side)
}

fn aligned(x, width, side) {
  if type(width) != "number" or floor(width) != width or width < 0 {
    core.rt_bad_arg(2, named("align"), said("a whole number"), width)
  }
  text = str(x)
  free = max(0, width - widths.of_text(text))
  before = 0
  if side == "right" {
    before = free
  } else if side == "center" {
    before = floor(free / 2)
  }
  return " " * before + text + " " * (free - before)
}
