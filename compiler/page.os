# The page that shows the windows of a program, put together from the files in
# ../runtime/page/. It never loads anything from elsewhere: the policy at its
# top forbids that.

import "permissions"

let POLICY = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:"
let LETTERS = split("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", "")

# A page with the program in it, as a module of these bytes, and with what
# runs it: one file for any browser. `file` is the program's, and `files` are
# those that it takes with it: their names, and what is in them in base64.
fn with_program(bytes, file, files, runtime) {
  script = plain(part(runtime, "../host/osumium.mjs")) + "\n" +
    plain(part(runtime, "page/window.js")) + "\n" + part(runtime, "page/alone.js")
  program = "<script type=\"application/wasm\" id=\"program\" data-name=\"" + safe(title_of(file)) + "\">" +
    base64(bytes) + "</script>"
  if len(files) > 0 {
    inside = []
    for name in keys(files) {
      push(inside, "\"" + replace(permissions.escaped(name), "<", "\\u003c") + "\":\"" + files[name] + "\"")
    }
    program += "\n<script type=\"application/json\" id=\"files\">\{" + join(inside, ",") + "\}</script>"
  }
  policy = replace(POLICY, "script-src", "script-src 'wasm-unsafe-eval'")
  return page(file, policy, program, script, runtime)
}

# The page that a running program gives to a browser (../runtime/server.os).
fn for_server(file, runtime) {
  script = plain(part(runtime, "page/window.js")) + "\n" + part(runtime, "page/served.js")
  return page(file, POLICY + "; connect-src 'self'", "", script, runtime)
}

fn page(file, policy, program, script, runtime) {
  text = part(runtime, "page/window.html")
  for place in [
    ["policy", policy], ["title", safe(title_of(file))], ["style", styles(runtime)],
    ["program", program], ["script", script]
  ] {
    pieces = split(text, "\{\{" + place[1] + "\}\}")
    text = pieces[1] + place[2] + pieces[2]
  }
  return text
}

# The design of each device, and then what all of them share.
fn styles(runtime) {
  return part(runtime, "page/devices.css") + part(runtime, "page/window.css")
}

# What a program is called whose windows have no titles: its file, without
# folders and without what is after the point.
fn title_of(file) {
  parts = split(replace(file, "\\", "/"), "/")
  return split(parts[len(parts)], ".")[1]
}

fn part(runtime, file) {
  path = runtime + "/" + file
  if not file_exists(path) {
    print("error: cannot find " + path)
    exit(1)
  }
  return read_text(path)
}

# The parts of the script are modules on their own; here they are one.
fn plain(script) {
  return replace("\n" + script, "\nexport ", "\n")
}

fn safe(text) {
  for change in [["&", "&amp;"], ["<", "&lt;"], ["\"", "&quot;"]] {
    text = replace(text, change[1], change[2])
  }
  return text
}

fn base64(bytes) {
  out = []
  n = len(bytes)
  i = 1
  while i + 2 <= n {
    all = bytes[i] * 65536 + bytes[i + 1] * 256 + bytes[i + 2]
    push(out, LETTERS[shift_right(all, 18) + 1])
    push(out, LETTERS[bit_and(shift_right(all, 12), 63) + 1])
    push(out, LETTERS[bit_and(shift_right(all, 6), 63) + 1])
    push(out, LETTERS[bit_and(all, 63) + 1])
    i += 3
  }
  if i == n {
    push(out, LETTERS[shift_right(bytes[i], 2) + 1])
    push(out, LETTERS[bit_and(bytes[i], 3) * 16 + 1])
    push(out, "==")
  } else if i == n - 1 {
    all = bytes[i] * 256 + bytes[i + 1]
    push(out, LETTERS[shift_right(all, 10) + 1])
    push(out, LETTERS[bit_and(shift_right(all, 4), 63) + 1])
    push(out, LETTERS[bit_and(all, 15) * 4 + 1])
    push(out, "=")
  }
  return join(out, "")
}
