# raw
# What windows.os needs from raw mode: to run a block and see what went
# wrong in it, and to talk with the page that shows the windows (the files in
# page/). The page sends what somebody did as JSON, and gets the windows as
# they are then.

import "core"

# ---------------------------------------------------------------- blocks

# Runs a block, and returns nil, or what was thrown in it: something for the
# next functions.
fn rt_run(body) {
  try {
    core.call0(body)
  } catch e {
    return e
  }
  return core.NIL
}

fn rt_again(e) {
  throw e
}

# Whether it was exit(…) that ended the block.
fn rt_is_exit(e) {
  return core.truth(core.rt_is_end(e) == 1)
}

fn rt_exit_code(e) {
  return load(e + 40)
}

# What went wrong, as a list: the kind of the mistake, the message, the hint or
# nil, the name of the file, the number of the line, and that line in three
# parts, of which the second is the place.
fn rt_about(e) {
  message = load(e + 16)
  if message == 0 {
    message = core.show(load(e + 40))
  }
  found = core.list_new(8)
  core.lpush(found, load(e + 8))
  core.lpush(found, message)
  core.lpush(found, load(e + 24))
  core.put_place(found, load(e + 32))
  return found
}

# Shows it where errors are shown, as when nothing catches it.
fn rt_tell(e) {
  core.show_thrown(e)
  core.out_to(1)
  return core.NIL
}

# v in the unit of `sample`, or nil when it measures something else.
fn rt_in_unit(v, sample) {
  if AMOUNTS == 1 {
    try {
      return amounts.convert(v, sample)
    } catch e {
      return core.NIL
    }
  }
  return core.NIL
}

# How many seconds a time is, or nil when it is none.
fn rt_seconds(v) {
  if AMOUNTS == 1 {
    if core.is_amount(v) {
      return amounts.in_seconds(v)
    }
  }
  if core.is_number(v) {
    return v
  }
  return core.NIL
}

# How many points a length is on the page, or a number itself; nil for anything
# else.
fn rt_points(v) {
  if AMOUNTS == 1 {
    if core.is_amount(v) {
      return amounts.in_points(v)
    }
  }
  if core.is_number(v) {
    return v
  }
  return core.NIL
}

fn rt_is_list(v) {
  return core.truth(core.is_list(v) or core.is_obj(v, core.T_RANGE))
}

fn rt_is_function(v) {
  return core.truth(core.is_obj(v, core.T_FUNC))
}

fn rt_name_of(f) {
  return load(load(f + 8) + 32)
}

# Whether it is a function of the program that can be called without anything,
# as a block is.
fn rt_is_block(v) {
  if not core.is_obj(v, core.T_FUNC) {
    return core.FALSE
  }
  info = load(v + 8)
  return core.truth(load32(info + 8) == 0 and load32(info + 12) == 0)
}

# ---------------------------------------------------------------- pictures

# A number for the file as it is now: another one when it has been changed,
# and 0 when it is not there.
fn rt_version(path) {
  p = core.utf8_encode(path)
  found = host_file_exists(p, core.BYTES)
  if found < 0 {
    core.fail_file(path, found, 1)
  }
  return core.small(found)
}

# The picture in a file, as a list: its type, or nil when it is none that
# browsers know, its place in memory and its size.
fn rt_read_picture(path, name) {
  p = core.read_file(path, name)
  n = core.BYTES
  found = core.list_new(3)
  core.lpush(found, type_of(p, n))
  # In a cell the address is found by heap.os, and not in a number.
  core.lpush(found, core.cell_new(p))
  core.lpush(found, core.small(n))
  return found
}

# The first bytes of a file say what it is.
fn type_of(p, n) {
  if n > 16 {
    if load8(p) == 255 and load8(p + 1) == 216 and load8(p + 2) == 255 {
      return "image/jpeg"
    }
    if load8(p) == 137 and is_at(p + 1, "PNG") {
      return "image/png"
    }
    if is_at(p, "GIF8") {
      return "image/gif"
    }
    if is_at(p, "RIFF") and is_at(p + 8, "WEBP") {
      return "image/webp"
    }
    if is_at(p, "BM") and load32(p + 6) == 0 {
      return "image/bmp"
    }
    if is_at(p + 4, "ftyp") {
      return type_of_box(p, 256 * load8(p + 2) + load8(p + 3), n)
    }
  }
  # A drawing is a text.
  i = 0
  if n > 3 and load8(p) == 239 {
    i = 3
  }
  while i < n and load8(p + i) <= 32 {
    i += 1
  }
  if i < n and load8(p + i) == 60 {
    return "image/svg+xml"
  }
  return core.NIL
}

# AVIF and HEIC begin alike, with the names of all formats that fit.
fn type_of_box(p, size, n) {
  is_heic = false
  for i in 2..<size / 4 {
    at = p + 4 * i
    if 4 * i + 4 <= n {
      if is_at(at, "avif") or is_at(at, "avis") {
        return "image/avif"
      }
      if is_at(at, "hei") or is_at(at, "hev") or is_at(at, "mif1") {
        is_heic = true
      }
    }
  }
  if is_heic {
    return "image/heic"
  }
  return core.NIL
}

fn is_at(p, text) {
  for i in 0..<core.tlen(text) {
    if load8(p + i) != core.tchar(text, i) {
      return false
    }
  }
  return true
}

# The text that a picture is, when it is a drawing.
fn rt_drawing(at, size) {
  return core.utf8_decode(load(at + 8), core.untag(size), 1)
}

# ---------------------------------------------------------------- for the page

# Whether the program has opened a window: 1 or 0.
fn rt_windows() {
  if windows.has_windows() == core.TRUE {
    return 1
  }
  return 0
}

# The page puts n bytes here, and then calls rt_answer.
fn rt_room(n) {
  if COLLECTS == 1 {
    if NATIVE == 0 {
      # Nothing of the program runs now.
      heap.alone()
      heap.rt_rest()
    }
  }
  return core.alloc_plain(n)
}

# The n bytes of JSON at p say what somebody did. Returns the place of the
# answer: its size in 8 bytes, then the text in UTF-8.
fn rt_answer(p, n) {
  text = windows.answer(core.utf8_decode(p, n, 0))
  core.out_flush()
  from = core.utf8_encode(text)
  size = core.BYTES
  photos = windows.photos()
  room = size + 32
  for i in 0..<core.llen(photos) {
    room += core.untag(core.lget(core.lget(photos, i), 3)) / 3 * 4 + 64
  }
  r = core.alloc_plain(room)
  at = r + 8
  if core.llen(photos) > 0 {
    # {"photos":{"3":"data:image/png;base64,…"}, before the rest. They are not
    # made as texts first: they can be large.
    at = put(at, "\{\"photos\":\{")
    for i in 0..<core.llen(photos) {
      one = core.lget(photos, i)
      if i > 0 {
        at = put(at, ",")
      }
      at = put(put(put(at, "\""), core.lget(one, 0)), "\":\"data:")
      at = put(put(at, core.lget(one, 1)), ";base64,")
      at = core.base64(load(core.lget(one, 2) + 8), core.untag(core.lget(one, 3)), at)
      at = put(at, "\"")
    }
    at = put(at, "\},")
    from += 1
    size -= 1
  }
  mem_copy(at, from, size)
  store(r, at + size - r - 8)
  return r
}

# Only for texts with characters of one byte. Returns the place after it.
fn put(at, text) {
  n = core.tlen(text)
  for i in 0..<n {
    store8(at + i, core.tchar(text, i))
  }
  return at + n
}
