# Programs that start at once, because the command has compiled them before.
#
# What it makes of a program is kept in a folder that belongs to the user, with
# the names of all files that it has looked for on the way and a number for
# what was in them (file_hash). When all of that is still the same, the kept
# program runs; otherwise the command compiles it again. A program for which
# something was said, such as a warning, is not kept: it is said every time.

import "../language/languages"
import "common"
import "usage"

# When so many programs are kept, all go, and it starts anew.
let MOST = 200
# How the names of the two files for each program end, and that of a file that
# is not complete yet.
let PROGRAM = ".program"
let FILES = ".files"
let NEW = ".new"

# Where programs are kept, or nil. OSUMIUM_CACHE names another folder, or says
# "off". Nobody else may be able to write there.
fn place_for_programs() {
  place = env("OSUMIUM_CACHE")
  if place == nil {
    for way in [["XDG_CACHE_HOME", "/osumium"], ["LOCALAPPDATA", "/osumium/cache"], ["HOME", "/.cache/osumium"]] {
      home = env(way[1])
      if place == nil and home != nil and common.is_whole(home) {
        place = home + way[2]
      }
    }
  } else if place == "off" {
    return nil
  }
  # Windows has no such rights on files, but gives every user a folder.
  if place != nil and place != "" and (private_folder(place) or common.drive() != "") {
    return place
  }
}

# What has to be the same besides the files, or nil when it cannot be written
# in lines.
fn key_of(o, runtime) {
  parts = [usage.VERSION, own_path(), str(file_stamp(own_path())), runtime, working_folder(),
    o.file, str(o.language), common.system_language()]
  if any(parts, part => part == "" or "\n" in part) {
    return nil
  }
  return join(parts, "\n") + "\n"
}

fn name_for(key, place) {
  number = 7
  for letter in chars(key) {
    number = (number * 31 + code_point(letter)) mod 1000000007
  }
  return place + "/" + number
}

# The program that was made of the file before, or nil: {path, hash, speaks,
# needs}. `speaks` is the language of the messages about it.
fn find(o, runtime) {
  key = key_of(o, runtime)
  place = place_for_programs()
  if key == nil or place == nil {
    return nil
  }
  name = name_for(key, place)
  text = common.text_if_there(name + FILES)
  if text == nil or not starts_with(text, key) {
    return nil
  }
  found = {path: name + PROGRAM, hash: nil, speaks: nil, needs: []}
  for line in split(text[len(key) + 1..len(text)], "\n") {
    parts = split(line, "\t")
    if len(parts) != 3 {
      # The end is missing, or something else is there.
      return nil
    }
    if parts[1] == "program" {
      found.hash = num(parts[2])
      found.speaks = parts[3]
    } else if parts[1] == "needs" {
      push(found.needs, {use: num(parts[2]), folder: parts[3]})
    } else if parts[1] == "end" {
      if found.hash != nil {
        return found
      }
    } else if not is_same(parts[2], parts[3]) {
      return nil
    }
  }
}

# Whether a file is as it was: there, not there, or with the same in it.
fn is_same(state, path) {
  if state == "true" or state == "false" {
    return str(file_exists(path)) == state
  }
  return str(file_hash(path)) == state
}

# Keeps what the command has made of the file, for the next time.
fn keep(program, o, runtime) {
  files = watched_files()
  key = key_of(o, runtime)
  if files == nil or key == nil {
    return nil
  }
  states = {}
  for i in 1..len(files) / 2 {
    path = files[2 * i - 1]
    state = str(files[2 * i])
    if "\n" in path or "\t" in path {
      return nil
    }
    # What was in it says more than that it was there.
    if get(states, path) in [nil, "true", "false"] {
      states[path] = state
    }
  }
  place = place_for_programs()
  # What comes through a pipe can be read only once.
  if place == nil or not has(states, o.file) or str(file_hash(o.file)) != states[o.file] {
    return nil
  }
  make_room(place)
  name = name_for(key, place)
  # Others see a file only when all of it is there.
  new = name + "-" + random_int(1, 1000000000) + NEW
  try {
    write_bytes(new, program.bytes)
    lines = [["program", str(file_hash(new)), languages.NOW.reader]]
    for need in program.needs {
      folder = ""
      if need.folder != nil {
        folder = need.folder
      }
      push(lines, ["needs", need.use, folder])
    }
    for path, state in states {
      push(lines, ["file", state, path])
    }
    push(lines, ["end", "", ""])
    # While the new program and the old list are there, nothing runs: the number
    # for the program is another one.
    rename_file(new, name + PROGRAM)
    write_text(new, key + join(map(lines, line => join(line, "\t")), "\n"))
    rename_file(new, name + FILES)
  } catch problem {
    # The disk may be full. It works without it, too.
    remove_file(new)
  }
}

# Only files that are named as here go: OSUMIUM_CACHE may be any folder.
fn make_room(place) {
  names = filter(common.names_in(place), name => is_ours(name))
  if len(names) > 2 * MOST {
    for name in names {
      remove_file(place + "/" + name)
    }
  }
}

fn is_ours(name) {
  for end in [PROGRAM, FILES, NEW] {
    if ends_with(name, end) and len(name) > len(end) {
      return all(chars(name[1..len(name) - len(end)]), c => c in "0123456789-")
    }
  }
  return false
}
