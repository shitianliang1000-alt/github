# raw
# What only the osumium command needs (compiler/main.os), and other programs
# that say `needs programs.run` or `needs env`: to start a program that is a
# list of bytes, to know where it is itself, to write errors, and to see the
# environment. A program that uses none of this does not have this file.

import "core"
import "encodings"
import "slots"

# is_file(path): whether it can be read (a folder cannot).
fn b_is_file(path) {
  core.want_text(path, 1, named("is_file"))
  # Without looking into it: what comes through a pipe can be read only once.
  kind = bit_and(load32(about(core.c_text(path)) + 24), 61440)
  is = core.truth(kind != 0 and kind != 16384)
  if NATIVE == 0 {
    if kind == 0 {
      # In a browser there is no such call.
      p = core.utf8_encode(path)
      is = core.truth(host_file_size(p, core.BYTES) >= 0)
    }
  }
  core.watch(path, is)
  return is
}

# text_or_nil(path): the text in a file, or nil when it is none.
fn b_text_or_nil(path) {
  p = core.read_file(path, named("text_or_nil"))
  return encodings.text_of(p, core.BYTES)
}

# env(name): a text, or nil.
fn b_env(name) {
  core.want_text(name, 1, named("env"))
  if core.may(3) == 0 {
    core.fail_need(3, 0)
  }
  if NATIVE == 1 {
    p = linux.environment(core.text_join2(name, "="))
    if p == 0 {
      return 0
    }
    return core.utf8_decode(p, core.c_size(p), 0)
  }
  key = core.c_text(name)
  size = 1024
  while true {
    p = core.alloc(size)
    n = system(1000, real(key), real(p), size)
    if n < 0 {
      return 0
    }
    if n <= size {
      return core.utf8_decode(p, n, 0)
    }
    size = n
  }
}

# complain(text): the text as a line of its own among the errors.
fn b_complain(t) {
  core.want_text(t, 1, named("complain"))
  # It has to be said again next time (watched_files).
  core.WATCHED = 0
  core.out_flush()
  p = core.utf8_encode(t)
  n = core.BYTES
  q = core.alloc(n + 1)
  mem_copy(q, p, n)
  store8(q + n, 10)
  host_write(2, q, n + 1)
  return 0
}

# own_path(): where the program that runs is.
fn b_own_path() {
  if NATIVE == 1 {
    p = core.alloc(4096)
    n = system(89, real(core.c_text("/proc/self/exe")), real(p), 4096)
    if n < 0 {
      return ""
    }
    return core.utf8_decode(p, n, 0)
  }
  n = host_arg_size(-1)
  p = core.alloc(n + 1)
  host_arg_copy(-1, p)
  return core.utf8_decode(p, n, 0)
}

# base64_of(path): what is in a file, written in base64.
fn b_base64_of(path) {
  p = core.read_file(path, named("base64_of"))
  n = core.BYTES
  into = core.alloc((n + 2) / 3 * 4)
  end = core.base64(p, n, into)
  return core.utf8_decode(into, end - into, 0)
}

# working_folder(): where names without a folder are looked for.
fn b_working_folder() {
  p = core.alloc(8192)
  n = system(79, real(p), 8192)
  if n <= 0 {
    return ""
  }
  return core.utf8_decode(p, core.c_size(p), 0)
}

# real_folder(path): where a folder really leads, also when it is not there
# yet.
fn b_real_folder(path) {
  core.want_text(path, 1, named("real_folder"))
  if NATIVE == 1 {
    p = core.utf8_encode(path)
    n = linux.real_path(p, core.BYTES)
    if n < 0 {
      return path
    }
    return core.utf8_decode(linux.PATH, n, 0)
  }
  name = core.c_text(path)
  size = 1024
  while true {
    p = core.alloc(size)
    n = system(1006, real(name), real(p), size)
    if n < 0 {
      return path
    }
    if n <= size {
      return core.utf8_decode(p, n, 0)
    }
    size = n
  }
}

# ask(text): what somebody answers to the text, or nil when there is nobody
# to ask: the input or the errors go somewhere else than to a screen.
fn b_ask(t) {
  core.want_text(t, 1, named("ask"))
  core.out_flush()
  if not is_screen(0) or not is_screen(2) {
    return 0
  }
  room = core.alloc(1024)
  p = core.utf8_encode(t)
  host_write(2, p, core.BYTES)
  n = 0
  while n < 1000 {
    if system(0, 0, real(room + n), 1) <= 0 {
      break
    }
    if load8(room + n) == 10 {
      break
    }
    n += 1
  }
  return core.utf8_decode(room, n, 0)
}

# Whether this file is what somebody sees and types on.
fn is_screen(file) {
  return system(16, file, 21505, real(core.alloc(64))) >= 0
}

# run_program(bytes, name, arguments): goes on as this program, which gets
# the arguments and is called `name`.
fn b_run_program(bytes, name, arguments) {
  core.want_list(bytes, 1, named("run_program"))
  core.want_text(name, 2, named("run_program"))
  n = core.llen(bytes)
  data = core.alloc_plain(n + 1)
  for i in 0..<n {
    store8(data + i, core.untag(core.lget(bytes, i)))
  }
  go_on_as(data, n, name, arguments)
}

# The same for a program of n bytes that are in memory.
fn go_on_as(data, n, name, arguments) {
  core.want_list(arguments, 3, named("run_program"))
  core.out_flush()
  many = core.llen(arguments)
  if NATIVE == 1 {
    words = core.alloc(8 * many + 24)
    mem_fill(words, 0, 8 * many + 24)
    store(words, core.c_text(name))
    for i in 0..<many {
      core.want_text(core.lget(arguments, i), 3, named("run_program"))
      store(words + 8 * i + 8, core.c_text(core.lget(arguments, i)))
    }
    store(words + 8 * many + 8, 0)
    place = file_for(data, n)
    if place >= 0 {
      # The arguments of this program are followed by the environment.
      around = linux.ARGUMENTS + 8 * load(linux.ARGUMENTS) + 16
      file = core.c_text("")
      system(322, place, real(file), linux.addresses(words), real(around), 4096)
    }
    linux.complain("error: the program cannot be started\n")
    host_exit(126)
  } else {
    # The host runs it.
    words = for_host(arguments)
    size = core.BYTES
    host_exit(system(1005, data, n, words, size, real(core.c_text(name))))
  }
  unreachable()
}

# ---------------------------------------------------------------- programs that are kept
#
# For compiler/cache.os.

# watch_files(): from now on the names of the files that the command looks for
# or reads are noted, each with what it has found: true or false when it only
# asked whether the file is there, or the file_hash of what it has read.
fn b_watch_files() {
  core.WATCHED = core.list_new(64)
  return 0
}

# watched_files(): these names, each followed by what was found, or nil when
# something was said since then.
fn b_watched_files() {
  l = core.WATCHED
  core.WATCHED = 0
  return l
}

# file_hash(path): a number for what is in a file, or nil when it is none that
# can be read twice.
fn b_file_hash(path) {
  core.want_text(path, 1, named("file_hash"))
  p = plain_file(path)
  if p == 0 {
    return 0
  }
  return core.small(core.hash_bytes(p, core.BYTES))
}

# What is in a file, or 0. BYTES says how much it is.
fn plain_file(path) {
  if bit_and(load32(about(core.c_text(path)) + 24), 61440) != 32768 {
    return 0
  }
  name = core.utf8_encode(path)
  n = core.BYTES
  size = host_file_size(name, n)
  if size < 0 {
    return 0
  }
  p = core.alloc_plain(size + 1)
  got = host_file_read(name, n, p, size)
  if got < 0 {
    return 0
  }
  core.BYTES = got
  return p
}

# What the system knows about the file with this name (stat): all 0 when there
# is none.
fn about(name) {
  into = core.alloc_plain(144)
  mem_fill(into, 0, 144)
  system(4, real(name), real(into))
  return into
}

# file_stamp(path): a number that is another one when the file was changed, 0
# without a file.
fn b_file_stamp(path) {
  core.want_text(path, 1, named("file_stamp"))
  p = core.utf8_encode(path)
  return core.small(host_file_exists(p, core.BYTES))
}

# private_folder(path): whether this folder is there and nobody but the user
# can write to it. Makes it when it is missing, and those that it is in; but not
# in a folder of somebody else, such as that of the user who has called sudo.
fn b_private_folder(path) {
  core.want_text(path, 1, named("private_folder"))
  name = core.c_text(path)
  is = about(name)
  if load32(is + 24) == 0 {
    make_folders(name)
    is = about(name)
  }
  kind = bit_and(load32(is + 24), 61458)
  return core.truth(kind == 16384 and load32(is + 28) == system(102))
}

fn make_folders(name) {
  # Whether something can be made in the folder before: in the user's own, and
  # where everybody can, as in /tmp. A name without a folder is in this one.
  can = load8(name) != 47
  i = 1
  while load8(name + i - 1) != 0 {
    c = load8(name + i)
    if c == 0 or c == 47 {
      store8(name + i, 0)
      is = about(name)
      if load32(is + 24) == 0 and can {
        system(83, real(name), 448)
        is = about(name)
      }
      store8(name + i, c)
      can = load32(is + 28) == system(102) or bit_and(load32(is + 24), 2) != 0
    }
    i += 1
  }
}

# rename_file(path, name): gives a file another name, in place of the file that
# had it. Whether that worked.
fn b_rename_file(path, name) {
  core.want_text(path, 1, named("rename_file"))
  core.want_text(name, 2, named("rename_file"))
  return core.truth(system(82, real(core.c_text(path)), real(core.c_text(name))) >= 0)
}

# remove_file(path): whether that worked.
fn b_remove_file(path) {
  core.want_text(path, 1, named("remove_file"))
  return core.truth(system(87, real(core.c_text(path))) >= 0)
}

# run_kept(path, hash, name, arguments): goes on as the program in this file,
# like run_program. Returns false when what is in it has another file_hash.
fn b_run_kept(path, hash, name, arguments) {
  core.want_text(path, 1, named("run_kept"))
  core.want_text(name, 3, named("run_kept"))
  p = plain_file(path)
  n = core.BYTES
  if p == 0 or core.small(core.hash_bytes(p, n)) != hash {
    return 2
  }
  go_on_as(p, n, name, arguments)
}

# deep_calls(): says that functions call each other many levels deep from here
# on. A module has little room for that at first, and then starts again where
# there is more (host/run.mjs): so nothing may have been written before.
fn b_deep_calls() {
  if NATIVE == 0 {
    system(1017)
  }
  return 0
}

# In an executable: the number of an open file with the program in it. Its
# name is gone already, so nothing of it stays.
fn file_for(data, n) {
  if NATIVE == 1 {
    # In memory: closed when the program starts, and allowed to be one.
    file = system(319, real(core.c_text("osumium")), 17)
    if file < 0 {
      file = system(319, real(core.c_text("osumium")), 1)
    }
    if file >= 0 {
      if write_all(file, data, n) {
        return file
      }
      return -1
    }
    name = core.c_text("/tmp/osumium-0000000000000000")
    system(318, real(name + 13), 16, 0)
    for i in 13..<29 {
      store8(name + i, 97 + bit_and(load8(name + i), 15))
    }
    # Only for writing, new, and for nobody else.
    file = system(2, real(name), 193, 448)
    if file < 0 {
      return -1
    }
    ok = write_all(file, data, n)
    system(3, file)
    file = system(2, real(name), 524288)
    system(87, real(name))
    if ok {
      return file
    }
  }
  return -1
}

fn write_all(file, p, n) {
  while n > 0 {
    k = system(1, file, real(p), n)
    if k <= 0 {
      return 1 == 0
    }
    p += k
    n -= k
  }
  return 1 == 1
}

# The arguments of a program as the host gets them: one after the other, each
# with a 0 after it. BYTES is how many bytes that is.
fn for_host(arguments) {
  sb = core.sb_new()
  for i in 0..<core.llen(arguments) {
    core.sb_text(sb, core.lget(arguments, i))
    core.sb_char(sb, 0)
  }
  return core.utf8_encode(core.sb_done(sb))
}

# Starts this command again, with other arguments, and waits until it ends.
# Returns how many tests passed and how many failed there, as a list of two
# numbers, or nil when it did not get as far as the tests (see tests.os).
fn b_start_again(arguments) {
  core.want_list(arguments, 1, named("start_again"))
  many = core.llen(arguments)
  for i in 0..<many {
    core.want_text(core.lget(arguments, i), 1, named("start_again"))
  }
  core.out_flush()
  passed = -1
  failed = 0
  if NATIVE == 1 {
    words = words_of(arguments)
    # The numbers come through a pipe, and file 3 is its end there.
    ends = core.alloc(8)
    if system(293, real(ends), 0) < 0 {
      return core.NIL
    }
    from = load32(ends)
    into = load32(ends + 4)
    child = system(57)
    if child == 0 {
      if into != 3 {
        system(33, into, 3)
      }
      go_on_as_command(words)
    }
    system(3, into)
    numbers = core.alloc(16)
    if child > 0 {
      if read_all(from, numbers, 16) {
        passed = load(numbers)
        failed = load(numbers + 8)
      }
      wait_for(child, core.alloc(8))
    }
    system(3, from)
  } else {
    words = for_host(arguments)
    told = system(1009, words, core.BYTES)
    if told >= 1073741824 {
      passed = shift_right(told, 15) - 32768
      failed = bit_and(told, 32767)
    }
  }
  if passed < 0 {
    return core.NIL
  }
  found = core.list_new(2)
  core.lpush(found, core.small(passed))
  core.lpush(found, core.small(failed))
  return found
}

# The words that the command starts with, for `go_on_as_command`.
fn words_of(arguments) {
  many = core.llen(arguments)
  words = core.alloc(8 * many + 16)
  mem_fill(words, 0, 8 * many + 16)
  store(words, core.c_text("osumium"))
  for i in 0..<many {
    store(words + 8 * i + 8, core.c_text(core.lget(arguments, i)))
  }
  store(words + 8 * many + 8, 0)
  return words
}

fn go_on_as_command(words) {
  if NATIVE == 1 {
    around = linux.ARGUMENTS + 8 * load(linux.ARGUMENTS) + 16
    file = core.c_text("/proc/self/exe")
    system(59, real(file), linux.addresses(words), real(around))
    linux.complain("error: the program cannot be started\n")
    host_exit(126)
  }
}

# ---------------------------------------------------------------- the interactive mode

# For ../compiler/session.os. Ctrl-C ends what runs, but not the session: so
# that does not end by it, but asks the file CALLS whether it was pressed.
var CALLS = -1
# The signal of Ctrl-C, as a set of signals.
var ENDING = 0

# make_slots(): the places for what the inputs hand on (slots.os). Whether
# there are any.
fn b_make_slots() {
  if NATIVE == 1 {
    if is_screen(0) {
      ENDING = core.alloc(8)
      store(ENDING, 2)
      system(14, 0, real(ENDING), 0, 8)
      CALLS = system(289, -1, real(ENDING), 8, 526336)
    }
  }
  return core.truth(slots.ready())
}

fn b_slot_put(n, t) {
  slots.put_text(core.untag(n), t)
  return core.NIL
}

fn b_slot_text(n) {
  return slots.text_in(core.untag(n))
}

fn b_swap_slots(a, b) {
  slots.swap(core.untag(a), core.untag(b))
  return core.NIL
}

fn b_is_terminal(n) {
  return core.truth(is_screen(core.untag(n)))
}

fn b_has_colors(n) {
  return core.truth(core.has_colors(core.untag(n)))
}

# read_typed(prompt): the next line that comes in, without its end. nil when
# there is none, and false when Ctrl-C was pressed. It takes nothing of what
# comes after the line: that may be for a program that runs next.
fn b_read_typed(prompt) {
  core.want_text(prompt, 1, named("read_typed"))
  core.out_text(prompt)
  core.out_flush()
  room = 1024
  p = core.alloc(room)
  n = 0
  while true {
    if n == room {
      larger = core.alloc(2 * room)
      mem_copy(larger, p, n)
      p = larger
      room = 2 * room
    }
    if ended_by_hand() {
      return core.FALSE
    }
    k = system(0, 0, real(p + n), 1)
    if k == -4 {
      continue
    }
    if k <= 0 {
      if n == 0 {
        return core.NIL
      }
      break
    }
    if load8(p + n) == 10 {
      break
    }
    n += 1
  }
  if n > 0 {
    if load8(p + n - 1) == 13 {
      n -= 1
    }
  }
  return core.utf8_decode(p, n, 1 == 0)
}

# Waits until something is typed. Whether that is Ctrl-C.
fn ended_by_hand() {
  if NATIVE == 1 {
    if CALLS >= 0 {
      # Two files, each with what it is asked for and then what there is.
      start = core.here()
      asked = core.alloc(16)
      store32(asked, 0)
      store32(asked + 4, 1)
      store32(asked + 8, CALLS)
      store32(asked + 12, 1)
      system(7, real(asked), 2, -1)
      pressed = load32(asked + 12) > 65535
      core.give_back(start)
      if pressed {
        forget_calls()
      }
      return pressed
    }
  }
  return 1 == 0
}

fn forget_calls() {
  if NATIVE == 1 {
    start = core.here()
    p = core.alloc(128)
    while system(0, CALLS, real(p), 128) > 0 {
      # There may be more than one.
    }
    core.give_back(start)
  }
}

# start_input(arguments): starts this command again for one input, and waits
# until that has ended.
fn b_start_input(arguments) {
  core.want_list(arguments, 1, named("start_input"))
  for i in 0..<core.llen(arguments) {
    core.want_text(core.lget(arguments, i), 1, named("start_input"))
  }
  core.out_flush()
  if NATIVE == 1 {
    words = words_of(arguments)
    child = system(57)
    if child == 0 {
      if CALLS >= 0 {
        system(14, 1, real(ENDING), 0, 8)
      }
      go_on_as_command(words)
    }
    told = core.alloc(8)
    store(told, 0)
    if child > 0 {
      wait_for(child, told)
    }
    if CALLS >= 0 {
      forget_calls()
    }
    if bit_and(load32(told), 127) == 2 {
      # The next line starts after the ^C.
      core.out_byte(10)
    }
  } else {
    words = for_host(arguments)
    system(1009, words, core.BYTES)
  }
  return core.NIL
}

# ---------------------------------------------------------------- other commands

# run_shell(command, input): runs a command of the shell, which gets the input
# to read, and waits until it ends. Returns the number that it ends with and
# what it wrote, or nil when it could not be started.
fn b_run_shell(command, input) {
  core.want_text(command, 1, named("run_shell"))
  core.want_text(input, 2, named("run_shell"))
  core.out_flush()
  line = core.c_text(command)
  given = core.utf8_encode(input)
  size = core.BYTES
  ending = core.alloc(8)
  store(ending, 0)
  p = 0
  n = 0
  if NATIVE == 1 {
    # One pipe to the command and one from it. They are closed in the command
    # itself, where they are files 0 and 1.
    ends = core.alloc(16)
    if system(293, real(ends), 524288) < 0 or system(293, real(ends + 8), 524288) < 0 {
      return core.NIL
    }
    child = system(57)
    if child == 0 {
      system(33, load32(ends), 0)
      system(33, load32(ends + 12), 1)
      start_shell(line)
    }
    system(3, load32(ends))
    system(3, load32(ends + 12))
    if child < 0 {
      return core.NIL
    }
    # The input comes from a program of its own: a command may write a lot
    # before it reads everything.
    writer = system(57)
    if writer == 0 {
      write_all(load32(ends + 4), given, size)
      host_exit(0)
    }
    system(3, load32(ends + 4))
    room = 65536
    p = core.alloc(room)
    while true {
      if n == room {
        larger = core.alloc(2 * room)
        mem_copy(larger, p, n)
        p = larger
        room = 2 * room
      }
      k = system(0, load32(ends + 8), real(p + n), room - n)
      if k == -4 {
        continue
      }
      if k <= 0 {
        break
      }
      n += k
    }
    system(3, load32(ends + 8))
    wait_for(child, ending)
    wait_for(writer, core.alloc(8))
    # As the shell counts: a program that a signal ended has 128 more.
    told = load32(ending)
    if bit_and(told, 127) == 0 {
      store(ending, bit_and(shift_right(told, 8), 255))
    } else {
      store(ending, 128 + bit_and(told, 127))
    }
  } else {
    n = system(1010, real(line), real(given), size, real(ending))
    if n < 0 {
      return core.NIL
    }
    p = core.alloc(n)
    system(1011, real(p))
  }
  found = core.list_new(2)
  core.lpush(found, core.small(load(ending)))
  core.lpush(found, core.utf8_decode(p, n, 1 == 0))
  return found
}

# Goes on as the shell that runs the command, with the same environment.
fn start_shell(line) {
  if NATIVE == 1 {
    words = core.alloc(32)
    mem_fill(words, 0, 32)
    store(words, core.c_text("sh"))
    store(words + 8, core.c_text("-c"))
    store(words + 16, line)
    around = linux.ARGUMENTS + 8 * load(linux.ARGUMENTS) + 16
    file = core.c_text("/bin/sh")
    system(59, real(file), linux.addresses(words), real(around))
    linux.complain("error: /bin/sh cannot be started\n")
    host_exit(126)
  }
}

# Waits until a program that this one started has ended.
fn wait_for(child, told) {
  if NATIVE == 1 {
    while system(61, child, real(told), 0, 0) == -4 {
      # Something else woke this up.
    }
  }
}

# Reads n bytes of a file to p. Whether there were as many.
fn read_all(file, p, n) {
  while n > 0 {
    k = system(0, file, real(p), n)
    if k == -4 {
      continue
    }
    if k <= 0 {
      return 1 == 0
    }
    p += k
    n -= k
  }
  return 1 == 1
}

# A clock that only goes forward, in thousandths of a second.
fn b_milliseconds() {
  now = core.alloc(16)
  system(228, 1, real(now))
  return core.small(1000 * load(now) + load(now + 8) / 1000000)
}
