# Permissions: what a program asks for in its `needs` lines.
#
#   needs files.read "folder"
#   needs files.write "folder"
#   needs env
#
# A program that says nothing about files can use all of them, and nobody is
# asked. One that says something can use only the folders that it names, and
# only for what it names them for.
#
# The compiler looks whether the program declares what else it uses. The osumium
# command asks the person before a program runs that wants more than files
# (main.os). While it runs, every path is followed to where it really leads, and
# has to be in a folder that was declared: an executable looks itself (../runtime/linux.os), and
# for a WebAssembly module its host does (../host/osumium.mjs).

import "../language/unseen"

# What can be asked for: its name, how messages call it, and whether it takes
# a folder. The runtime knows them by their place in this list (core.os).
# The last two are for the osumium command, which starts other programs, and for
# programs written in Python and C, which cannot declare anything.
let USES = [
  {name: "files.read", about: "read files", folder: true},
  {name: "files.write", about: "write files", folder: true},
  {name: "env", about: "read environment variables", folder: false},
  {name: "programs.run", about: "start programs", folder: false},
  {name: "everything", about: "do everything", folder: false}
]
let READ = 1
let WRITE = 2
let ENVIRONMENT = 3
let PROGRAMS = 4
let EVERYTHING = 5

# The built-in functions that need one of them.
let FUNCTIONS = {
  read_text: READ, read_lines: READ, read_bytes: READ, read_csv: READ,
  file_exists: READ, list_files: READ, text_or_nil: READ,
  write_text: WRITE, append_text: WRITE, write_bytes: WRITE, write_csv: WRITE,
  env: ENVIRONMENT,
  complain: PROGRAMS, own_path: PROGRAMS, working_folder: PROGRAMS, base64_of: PROGRAMS,
  is_file: PROGRAMS, real_folder: PROGRAMS, ask: PROGRAMS, run_program: PROGRAMS,
  start_again: PROGRAMS, run_shell: PROGRAMS, milliseconds: PROGRAMS,
  make_slots: PROGRAMS, slot_put: PROGRAMS, slot_text: PROGRAMS,
  swap_slots: PROGRAMS, is_terminal: PROGRAMS, has_colors: PROGRAMS, read_typed: PROGRAMS,
  start_input: PROGRAMS
}

# A mistake in what a program declares, and what to do about it (or nil).
fn refuse(message, hint, file, line) {
  print("error[permission]: " + message)
  print("  --> " + file + ":" + line)
  if hint != nil {
    print("  = hint: " + hint)
  }
  exit(1)
}

# What the statements of the file that is run declare: a list of
# {use, folder}. `trusted` is whether the program may be the osumium command.
fn declared(stmts, file, trusted) {
  found = []
  for s in stmts {
    if s.k == "needs" {
      use = use_called(s.what)
      if use == 0 or use == EVERYTHING or use == PROGRAMS and not trusted {
        refuse("unknown permission '" + s.what + "'",
          "available: files.read \"folder\", files.write \"folder\", env", file, s.line)
      }
      if s.folder != nil and not USES[use].folder {
        refuse("needs " + s.what + " does not take a folder", nil, file, s.line)
      }
      push(found, {use: use, folder: s.folder})
    }
  }
  return found
}

# Whether a program says itself which files it uses.
fn about_files(declared) {
  return any(declared, need => need.use in [READ, WRITE, EVERYTHING])
}

# The functions of the runtime that open files, by what they do with them.
let OPENING = {
  "core.b_read_bytes": READ, "core.b_file_exists": READ, "encodings.b_read_text": READ,
  "encodings.b_read_lines": READ, "csv.b_read_csv": READ, "csv.b_read_csv_with": READ,
  "world.b_list_files": READ, "world.b_list_files_in": READ, "windows.b_image": READ,
  "windows.b_image_about": READ,
  "core.b_write_text": WRITE, "core.b_write_bytes": WRITE, "csv.b_write_csv": WRITE,
  "csv.b_write_csv_with": WRITE, "world.b_append_text": WRITE
}

# What a program written in Python or C may use: it cannot declare anything.
fn everything() {
  return [{use: EVERYTHING, folder: nil}]
}

fn use_called(name) {
  for i, u in USES {
    if u.name == name {
      return i
    }
  }
  return 0
}

# Looks whether the built-in functions that a file uses are declared: `names`
# are the places where it names one, {name, line}.
fn check(names, declared, file) {
  for e in names {
    use = get(FUNCTIONS, e.name)
    if use in [READ, WRITE] and not about_files(declared) {
      use = nil
    }
    if use != nil and not any(declared, d => d.use == use) {
      line = "needs " + USES[use].name
      if USES[use].folder {
        line += " \"./data\""
      }
      refuse("using " + e.name + " requires declaring a permission (" + USES[use].about + ")",
        "add at the top of the file: " + line, file, e.line)
    }
  }
}

# The folder that a need is about, as the program writes it.
fn folder_of(need) {
  if need.folder == nil or need.folder == "" {
    return "."
  }
  return need.folder
}

# What a module declares, for its host: a JSON list like
# [["files.read","./data"],["env"]].
fn as_json(declared) {
  parts = []
  for need in declared {
    item = "[\"" + USES[need.use].name + "\""
    if USES[need.use].folder {
      item += ",\"" + escaped(folder_of(need)) + "\""
    }
    push(parts, item + "]")
  }
  return "[" + join(parts, ",") + "]"
}

fn escaped(text) {
  out = ""
  for ch in text {
    c = code_point(ch)
    if ch == "\"" or ch == "\\" {
      out += "\\" + ch
    } else if c < 32 {
      two = "0" + unseen.hex_of(c)
      out += "\\u00" + two[len(two) - 1..len(two)]
    } else {
      out += ch
    }
  }
  return out
}
