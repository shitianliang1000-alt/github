# The files that a page takes with it, as it finds none where it is opened:
# the pictures that the program names, and what somebody adds with --with.
# In a page, the names of files count from the folder of the program.

import "../language/messages"
import "common"
import "gen"
import "permissions"

# How the names of files with pictures end.
let PICTURES = ["jpg", "jpeg", "png", "gif", "webp", "avif", "svg", "bmp"]

# A page of more bytes than this is of no use to browsers.
let MOST = 50000000

# What is in the files, in base64, by the names that they have in the page.
# `program` is what gen.compile gives, `file` its name, and `added` are the
# files and folders of --with.
fn files_of(program, file, added) {
  home = join(split(whole(file), "/")[1..-2], "/")
  found = {}
  for text in sorted(program.texts) {
    place = whole(home + "/" + text)
    if common.is_whole(text) {
      place = whole(text)
    }
    if is_picture(text) and may_read(program.needs, home, place) {
      if is_file(place) {
        found[text] = place
      } else {
        complain("osumium: " + messages.say("there is no file \{\}", [text]))
      }
    }
  }
  for name in added {
    if not file_exists(name) {
      common.wrong("there is no file \{\}", [name])
    }
    for place in files_in(whole(name), {}) {
      if not may_read(program.needs, home, place) {
        common.wrong("the program does not ask to read \{\}", [name])
      }
      found[from_home(home, place)] = place
    }
  }
  size = 0
  for name in keys(found) {
    found[name] = base64_of(found[name])
    size += len(found[name]) * 3 / 4
    if size > MOST {
      common.wrong("a page takes at most \{\} of files", ["50 MB"])
    }
  }
  return found
}

# Whether a text is the name of a picture: "sea.jpg", and not "PNG".
fn is_picture(text) {
  parts = split(lower(text), ".")
  return len(parts) > 1 and parts[-1] in PICTURES
}

# A path from the top, and without ".", ".." and "//".
fn whole(path) {
  steps = split(common.full_path(path), "/")
  parts = []
  for part in steps[2..-1] {
    if part == ".." and len(parts) > 0 {
      pop(parts)
    } else if not (part in ["", ".", ".."]) {
      push(parts, part)
    }
  }
  return steps[1] + "/" + join(parts, "/")
}

fn may_read(declared, home, place) {
  for need in declared {
    folder = permissions.folder_of(need)
    if not common.is_whole(folder) {
      folder = home + "/" + folder
    }
    folder = whole(folder)
    if not ends_with(folder, "/") {
      folder += "/"
    }
    if need.use == permissions.READ and starts_with(place + "/", folder) {
      return true
    }
  }
  return false
}

# This file, or all files in this folder and in those inside it.
fn files_in(path, seen) {
  if is_file(path) {
    return [path]
  }
  found = []
  place = real_folder(path)
  if not has(seen, place) {
    seen[place] = true
    for name in sorted(common.names_in(path)) {
      if not starts_with(name, ".") {
        found = found + files_in(gen.join_path(path, name), seen)
      }
    }
  }
  return found
}

# The way from one folder to a file: "photos/cat.jpg" or "../photos/cat.jpg".
fn from_home(home, place) {
  from = filter(split(home, "/"), part => part != "")
  to_file = filter(split(place, "/"), part => part != "")
  i = 1
  while i <= len(from) and i < len(to_file) and from[i] == to_file[i] {
    i += 1
  }
  up = map(from[i..len(from)], part => "..")
  return join(up + to_file[i..len(to_file)], "/")
}

# The names for a message, and not all of many.
fn listed(names) {
  if len(names) <= 8 {
    return join(names, ", ")
  }
  return join(names[1..6], ", ") + ", … (" + str(len(names)) + ")"
}
