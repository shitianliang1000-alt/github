# The AI that runs on the user's own computer, for `osumium write` and
# `osumium fix --ai`. The first time that somebody wants it, it is downloaded:
# llama.cpp, a small program that runs models, and one model. Both stay in a
# folder of the user, and nothing is downloaded a second time.
#
# What is downloaded is written here with its SHA-256, and a file with another
# one is thrown away. Only this command downloads anything, with curl or wget;
# programs in Osumium cannot reach a network.

import "../language/languages"
import "../language/messages"
import "../language/unseen"
import "common"

# What there is for which computer: its name, where it is, its SHA-256, and how
# many bytes it has. OSUMIUM_AI_LIST names a file with other such lines, for a
# mirror or a test.
let LLAMA = "https://github.com/ggml-org/llama.cpp/releases/download/b13584/llama-b13584-bin-"
let LIST = "
engine linux-x64 " + LLAMA + "ubuntu-x64.tar.gz 28f6ec11e4ff76b6e4ab9a75b87e80ae63fb87d6c851aafdea3a3e6a7d483e73 24801876
engine linux-arm64 " + LLAMA + "ubuntu-arm64.tar.gz 27274d43d3251c48c1b2bce12c66d0cb840f1c2a0648d51eec2a0b30c841ae7c 20215140
engine macos-arm64 " + LLAMA + "macos-arm64.tar.gz 2318a254774bdb4b77aa3aca1f2f0382175371b8fed78a5f2dee7ca9e158ada8 17884868
engine windows-x64 " + LLAMA + "win-cpu-x64.zip c426241493830c3368b9398195ebdc10a43d9bc7acd7b94f075de73bb03f7145 27743570
engine windows-arm64 " + LLAMA + "win-cpu-arm64.zip 4742d1de67474f4b8c1e22cd11b88b850c5e1afeed4329f7a263a11812b47f1c 15565546
model Qwen3.5-4B https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF/resolve/8d43d974efc48399cb58957ad49c8b26bf5a109c/Qwen3.5-4B-Q4_K_M.gguf 217002fa8008ef4fc6d548353a3aebef055a96e6ff8e0e2c0953ef8254a89c14 3032091584
"

# How much the model can keep in mind, and how long an answer can be, both in
# its own units (about four letters of English, or one of Japanese).
let ROOM = 16384
let LONGEST = 1500

# What curl says when it stops (https://curl.se/libcurl/c/libcurl-errors.html):
# no such computer or no way to it, nowhere to write, and a server that says no.
let NO_WAY = [5, 6, 7, 35]
let NO_ROOM = 23
let REFUSED = 22
# The connection ended too early.
let CUT_SHORT = [18, 28, 52, 55, 56, 92]
let TRIES = 10
let NO_COMMAND = [127, 9009]

let GUIDE = "https://github.com/shitianliang1000-alt/osumium/blob/main/docs/ai."

fn on_windows() {
  return common.drive() != ""
}

# A path in a line for the shell.
fn quoted(path) {
  if on_windows() {
    return "\"" + replace(path, "/", "\\") + "\""
  }
  return "'" + replace(path, "'", "'\\''") + "'"
}

fn quiet() {
  if on_windows() {
    return " 2>NUL"
  }
  return " 2>/dev/null"
}

# What a command writes, or nil when it does not end well.
fn told_by(command) {
  told = run_shell(command + quiet(), "")
  if told == nil or told[1] != 0 {
    return nil
  }
  return told[2]
}

# The kind of this computer, such as linux-x64.
fn computer() {
  if on_windows() {
    kind = env("PROCESSOR_ARCHITEW6432")
    if kind == nil {
      kind = env("PROCESSOR_ARCHITECTURE")
    }
    if kind == nil {
      kind = "x64"
    }
    return "windows-" + get({amd64: "x64"}, lower(kind), lower(kind))
  }
  told = told_by("uname -s -m")
  if told == nil {
    return "?"
  }
  parts = split(trim(told), " ")
  system = lower(parts[1])
  kind = lower(parts[-1])
  return get({darwin: "macos"}, system, system) + "-" +
    get({x86_64: "x64", amd64: "x64", aarch64: "arm64"}, kind, kind)
}

# Where all of this is: with what else belongs to osumium, so that it goes when
# that is deleted. OSUMIUM_AI_FOLDER names another folder.
fn folder() {
  place = env("OSUMIUM_AI_FOLDER")
  if place != nil and place != "" {
    return common.full_path(place)
  }
  for way in [["LOCALAPPDATA", "/osumium/ai"], ["HOME", "/.osumium/ai"], ["USERPROFILE", "/.osumium/ai"]] {
    home = env(way[1])
    if home != nil and (way[1] != "LOCALAPPDATA" or on_windows()) {
      home = replace(home, "\\", "/")
      if common.is_whole(home) {
        return home + way[2]
      }
    }
  }
  return nil
}

# The line for `what` in the list: {name, url, sum, bytes}, or nil.
fn listed(what, name) {
  text = LIST
  other = env("OSUMIUM_AI_LIST")
  if other != nil {
    text = common.text_if_there(other)
    if text == nil {
      text = ""
    }
  }
  for line in split_lines(text) {
    parts = split(trim(line), " ")
    if len(parts) == 5 and parts[1] == what and (name == nil or parts[2] == name) {
      return {name: parts[2], url: parts[3], sum: lower(parts[4]), bytes: num(parts[5])}
    }
  }
  return nil
}

# 3032091584 → 3.0 GB
fn size_of(bytes) {
  if bytes >= 1000000000 {
    return format(bytes / 1000000000, 1) + " GB"
  }
  return str(max(round(bytes / 1000000), 1)) + " MB"
}

fn say(text, values = []) {
  complain("osumium: " + messages.say(text, values))
}

# The AI, ready to be asked: {name, program, model, folder}. What is missing is
# downloaded. nil when that does not work; why has been said then.
fn ready() {
  kind = computer()
  engine = listed("engine", kind)
  model = listed("model", nil)
  place = folder()
  if engine == nil or model == nil or place == nil {
    say("there is no ready-made AI for this computer (\{\})", [kind])
    complain(messages.say("another AI can be used, too: \{\}", [guide()]))
    return nil
  }
  # Another version is in another place.
  home = place + "/engine-" + engine.sum[1..8]
  program = home + "/llama-completion"
  if on_windows() {
    program += ".exe"
  }
  it = {name: model.name, program: program, model: place + "/" + model.name + "-" + model.sum[1..8] + ".gguf", folder: place}
  missing = []
  if not is_file(home + "/ready") {
    push(missing, engine.bytes)
  }
  if not is_file(it.model) {
    push(missing, model.bytes)
  }
  if len(missing) == 0 {
    return it
  }
  complain(messages.say("Osumium uses an AI that runs on this computer. The first time, it is downloaded (\{\}).", [size_of(sum(missing))]))
  complain(messages.say("It is kept in \{\}. If you stop the download, it goes on from there the next time.", [place]))
  if not made_folder(home) {
    say("cannot write in \{\}", [place])
    return nil
  }
  if not has_room(place, sum(missing)) {
    return nil
  }
  if not is_file(home + "/ready") and not set_up(engine, home, program) {
    return nil
  }
  if not is_file(it.model) and not fetched(model, it.model) {
    return nil
  }
  complain(messages.say("✓ the AI is ready"))
  return it
}

fn guide() {
  if languages.NOW.reader == "ja" {
    return GUIDE + "ja.md#自分のコンピューターの-ai"
  }
  return GUIDE + "en.md#an-ai-on-your-own-computer"
}

fn made_folder(path) {
  if on_windows() {
    run_shell("mkdir " + quoted(path) + quiet(), "")
  } else {
    run_shell("mkdir -p " + quoted(path) + quiet(), "")
  }
  return file_exists(path)
}

# Whether so many bytes fit there, as far as anybody can tell.
fn has_room(place, bytes) {
  if on_windows() {
    return true
  }
  told = told_by("df -Pk " + quoted(place))
  if told == nil {
    return true
  }
  # Filesystem 1024-blocks Used Available Capacity Mounted on
  parts = filter(split(split_lines(told)[-1], " "), part => part != "")
  for i in 2..len(parts) {
    if ends_with(parts[i], "%") {
      free = 0
      try {
        free = num(parts[i - 1]) * 1024
      } catch problem {
        return true
      }
      if free < bytes {
        say("there is not enough room for the AI in \{\}: it needs \{\}", [place, size_of(bytes)])
        return false
      }
      return true
    }
  }
  return true
}

# Downloads the program that runs models, and unpacks it.
fn set_up(engine, home, program) {
  archive = home + "/archive"
  if not fetched(engine, archive) {
    return false
  }
  unpack = "tar -xzf " + quoted(archive) + " --strip-components 1 -C " + quoted(home)
  if on_windows() {
    # Another tar may come first in PATH, and cannot read this kind.
    unpack = "%SystemRoot%\\System32\\tar.exe -xf " + quoted(archive) + " -C " + quoted(home)
  }
  told = run_shell(unpack, "")
  remove_file(archive)
  if told == nil or told[1] != 0 {
    say("the program that runs the AI could not be unpacked in \{\}", [home])
    return false
  }
  # The part for the newest Xeon processors ends every answer with a crash
  # (b13584, 0xC0000374). Without it, the next best part is used there.
  remove_file(home + "/ggml-cpu-sapphirerapids.dll")
  told = run_shell(quoted(program) + " --version 2>&1", "")
  if told == nil or told[1] != 0 {
    say("the program that runs the AI does not start on this computer")
    if told != nil and trim(told[2]) != "" {
      complain("  " + unseen.visible(trim(split_lines(trim(told[2]))[1])))
    }
    complain(messages.say("what it needs, and how to use another AI: \{\}", [guide()]))
    return false
  }
  write_text(home + "/ready", "")
  return true
}

# Downloads a file. It gets its name only when it is complete and has the right
# checksum.
fn fetched(it, path) {
  part = path + ".part"
  complain(messages.say("downloading \{\} (\{\})…", [split(it.url, "/")[-1], size_of(it.bytes)]))
  code = download(it.url, part)
  found = checksum(part)
  if found == it.sum {
    if rename_file(part, path) {
      return true
    }
    say("cannot write in \{\}", [path])
    return false
  }
  if code == 0 {
    remove_file(part)
    if found == nil {
      say("the download cannot be checked: sha256sum, shasum and openssl are all missing")
    } else {
      say("the download is not the file that it should be, so it was deleted. Run the same command again")
    }
  } else if code in NO_COMMAND {
    say("downloading needs curl or wget")
  } else if code in NO_WAY {
    say("there is no connection to \{\}. The AI has to be downloaded once; after that it works without a network", [split(it.url, "/")[3]])
  } else if code == NO_ROOM {
    say("the download could not be written in \{\}. Is the disk full?", [part])
  } else if code == REFUSED {
    say("\{\} does not give out the file now. Try again later", [split(it.url, "/")[3]])
  } else {
    say("the download stopped (\{\}). Run the same command again: it goes on from there", [code])
  }
  return false
}

# What curl ends with, or 7 (no connection) when wget did not work.
fn download(url, part) {
  shown = " --progress-bar"
  if not is_terminal(2) {
    shown = " -s"
  }
  command = "curl -fL" + shown + " --connect-timeout 30 --speed-limit 1000 --speed-time 60 --retry 3 -C - -o " +
    quoted(part) + " " + quoted_url(url)
  told = run_shell(command, "")
  # A big file may need more than one try, each from where the last one ended.
  for again in 1..TRIES {
    if told == nil or not (told[1] in CUT_SHORT) {
      break
    }
    told = run_shell(command, "")
  }
  if told != nil and not (told[1] in NO_COMMAND) {
    return told[1]
  }
  if told_by("wget --version") == nil {
    return NO_COMMAND[1]
  }
  told = run_shell("wget -c -O " + quoted(part) + " " + quoted_url(url), "")
  if told == nil {
    return NO_COMMAND[1]
  }
  # wget: 3 is a file that cannot be written, 4 the network.
  return get({"0": 0, "3": NO_ROOM, "4": NO_WAY[3]}, str(told[1]), 1)
}

fn quoted_url(url) {
  return "\"" + url + "\""
}

# The SHA-256 of a file, or nil.
fn checksum(path) {
  if not is_file(path) {
    return nil
  }
  if on_windows() {
    told = told_by("certutil -hashfile " + quoted(path) + " SHA256")
    if told == nil {
      return nil
    }
    return lower(replace(trim(split_lines(told)[2]), " ", ""))
  }
  for command in ["sha256sum ", "shasum -a 256 ", "openssl dgst -sha256 -r "] {
    told = told_by(command + quoted(path))
    if told != nil {
      # A name with a \ in it has one more in front of the line.
      return lower(replace(split(told, " ")[1], "\\", ""))
    }
  }
  return nil
}

# What the AI answers, or nil and why. `lesson` is what the same questions begin
# with, as [name, text], or nil. Another round is asked with more freedom: the
# same mistake would come again.
fn answer(it, lesson, question, round) {
  choice = " -n " + str(LONGEST) + " --temp " + get(["0.1", "0.4"], round, "0.7") + " --seed " + str(round)
  before = ""
  if lesson != nil {
    before = "<|im_start|>system\n" + clean(lesson[2]) + "<|im_end|>\n"
  }
  text = before + "<|im_start|>user\n" + clean(question) +
    "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
  if lesson != nil {
    known = it.folder + "/lesson-" + lesson[1]
    if has_learnt(it, known, before) {
      told = ask(it, text, choice + " --prompt-cache-ro --prompt-cache " + quoted(known + ".cache"))
      if told[1] != nil {
        return told
      }
      # Without it, perhaps.
      remove_file(known + ".txt")
      remove_file(known + ".cache")
    }
  }
  return ask(it, text, choice)
}

# Nobody else's words end up between the marks of the model.
fn clean(text) {
  return replace(text, "<|", "< |")
}

# Reading the lesson takes the model much longer than writing a program. So what
# it has in mind after that is kept, next to the lesson that this belongs to.
fn has_learnt(it, known, lesson) {
  if is_file(known + ".cache") and common.text_if_there(known + ".txt") == lesson {
    return true
  }
  remove_file(known + ".txt")
  remove_file(known + ".cache")
  part = known + "-" + str(milliseconds()) + ".part"
  told = ask(it, lesson, " -n 1 --prompt-cache " + quoted(part))
  if told[1] != nil and is_file(part) and rename_file(part, known + ".cache") {
    try {
      write_text(known + ".txt", lesson)
      return true
    } catch problem {
      remove_file(known + ".cache")
    }
  }
  remove_file(part)
  return false
}

# What the model goes on with after a text, or nil and why.
fn ask(it, text, more) {
  asked = it.folder + "/question-" + str(milliseconds()) + ".txt"
  log = asked + ".log"
  try {
    # The program takes the last end of a line away.
    write_text(asked, text + "\n")
  } catch problem {
    return [nil, problem]
  }
  told = run_shell(quoted(it.program) + " -m " + quoted(it.model) + " -f " + quoted(asked) +
    " --no-conversation --no-display-prompt --simple-io --offline --no-warmup -c " + str(ROOM) +
    more + " 2>" + quoted(log), "")
  said = common.text_if_there(log)
  remove_file(asked)
  remove_file(log)
  if told == nil {
    return [nil, "sh"]
  }
  if told[1] != 0 {
    why = messages.say("exit code \{\}", [told[1]])
    if said != nil {
      wrong = filter(split_lines(said), line => contains(lower(line), "error") or contains(lower(line), "failed"))
      if len(wrong) > 0 {
        why += "\n  " + unseen.visible(trim(wrong[-1]))
      }
    }
    return [nil, why]
  }
  return [replace(told[2], "[end of text]", ""), nil]
}
