# raw
# What a program for Linux on x86-64 needs from the system: memory and a
# stack, its arguments, writing, and files. Only programs that are machine
# code have this part (compiler/native.os); a WebAssembly module gets the
# same functions from its host.
#
# system(n, …) is the system's call number n. What it returns is below 0
# when it fails: minus the number of the error. The system uses other
# addresses than the program does: real(p) is the one of the program's
# address p.

import "core"

# Where native.os puts the program's variables. After them comes the
# program's address 0.
let VARIABLES = 268435456
let PAGE = 4096
# Memory is counted in pages of 64 KB, as in WebAssembly.
let BIG_PAGE = 65536
# Room for calls inside calls, or as much of it as there is. Below it is a
# place that nobody may use: that is how the program notices that the stack
# is full. The stack for that moment is below that.
let STACK = 268435456
let GUARD = 1048576
let SPARE = 65536
# From so many new pages on, memory comes in pieces of 2 MB, which is faster.
let MANY_PAGES = 64
let HUGE = 2097152

# The numbers of the system's calls.
let READ = 0
let WRITE = 1
let OPEN = 2
let CLOSE = 3
let STAT = 4
let POLL = 7
let MAP = 9
let PROTECT = 10
let ON_SIGNAL = 13
let MASK = 14
let CONTROL = 16
let YIELD = 24
let ADVISE = 28
let WORKING_FOLDER = 79
let MAKE_FOLDER = 83
let UNLINK = 87
let READ_LINK = 89
let SYSINFO = 99
let SIGNAL_STACK = 131
let FUTEX = 202
let PROCESSORS_OF = 204
let LIST_NAMES = 217
let EXIT = 231
# Errors: there is no such file, it was interrupted, the other side is not
# ready, there is something already, it is a folder, …
let NOT_THERE = -2
let INTERRUPTED = -4
let NOT_READY = -11
let IS_THERE = -17
let IS_FOLDER = -21
let INVALID = -22
let TOO_LONG = -36
let TOO_MANY_LINKS = -40

# Where the system put the program's arguments.
var ARGUMENTS = 0
# How many pages of memory the program has, and how many it can have.
var PAGES = 0
var MOST_PAGES = 0
# Room for what the system tells, and the place that nobody may use.
var ROOM = 0
var GUARD_AT = 0
var STACK_END = 0
# The map of the heap (see heap.os), and after it room for what is still to
# be looked at there.
var MAP_AT = 0
var OWNERS_AT = 0
var TO_DO_AT = 0
let TO_DO_SIZE = 1048576
# How many numbers with a point the processor's registers have: 2 (0), 4 (1)
# or 8 (2). See vectors.os. The tests also run with a lower MOST_WIDTH.
var WIDTH = 0
let MOST_WIDTH = 2

# ---------------------------------------------------------------- the start

# `sp` is the stack that the system made: how many arguments there are, and
# then where each is. Returns the place for the program's own stack.
fn start(sp) {
  ARGUMENTS = sp - real(0)
  size = SPARE + GUARD + STACK
  # To read and write (3); for this program only, empty, and counted only
  # when it is used (2 + 32 + 16384).
  region = system(MAP, 0, size, 3, 16418, -1, 0)
  while region < 0 {
    size = shift_right(size, 1)
    if size < 2 * GUARD {
      no_memory()
    }
    region = system(MAP, 0, size, 3, 16418, -1, 0)
  }
  ROOM = region - real(0)
  GUARD_AT = region + SPARE
  STACK_END = region + size - real(0)
  system(PROTECT, GUARD_AT, GUARD, 0)
  catch_faults(region)
  get_memory()
  # Only a terminal answers when it is asked for its settings.
  if system(CONTROL, 1, 21505, real(ROOM)) == 0 {
    core.rt_by_line()
  }
  return region + size
}

# When the program does something invalid, the system calls on_fault() with
# the spare stack.
fn catch_faults(stack) {
  store(ROOM, stack)
  store(ROOM + 8, 0)
  store(ROOM + 16, SPARE)
  system(SIGNAL_STACK, real(ROOM), 0)
  store(ROOM, on_fault())
  # Tell what happened, use the spare stack, and there is a place to return
  # to (which nothing uses).
  store(ROOM + 8, 201326596)
  store(ROOM + 16, on_fault())
  store(ROOM + 24, 0)
  # An invalid instruction, a bus error, arithmetic, and invalid memory.
  system(ON_SIGNAL, 4, real(ROOM), 0, 8)
  system(ON_SIGNAL, 7, real(ROOM), 0, 8)
  system(ON_SIGNAL, 8, real(ROOM), 0, 8)
  system(ON_SIGNAL, 11, real(ROOM), 0, 8)
}

# Memory for the program, as much as the machine has, after what is in the
# file. The system counts only what is used.
fn get_memory() {
  system(SYSINFO, real(ROOM))
  size = bit_and(load(ROOM + 32) * load32(ROOM + 104), -BIG_PAGE)
  first = bit_and(real(core.HEAP_START) + PAGE - 1, -PAGE)
  if SESSION == 1 {
    # The data ends long before that.
    first -= PAGE
  }
  # As above, and right at this address (1048576).
  while system(MAP, first, size + map_size(size), 3, 1064994, -1, 0) != first {
    size = bit_and(shift_right(size, 1), -BIG_PAGE)
    if size < 16 * BIG_PAGE {
      no_memory()
    }
  }
  if COLLECTS == 1 {
    MAP_AT = first - real(0) + size
    TO_DO_AT = MAP_AT + map_size(size) - TO_DO_SIZE
    # It starts with address 0.
    OWNERS_AT = MAP_AT + shift_right(size, 4) + PAGE
  }
  MOST_PAGES = shift_right(first - real(0) + size, 16)
  PAGES = least(shift_right(core.HEAP_START, 16) + 17, MOST_PAGES)
}

# How much memory it takes to look after so much.
fn map_size(size) {
  if COLLECTS == 1 {
    return shift_right(size, 4) + shift_right(size, 13) + BIG_PAGE + TO_DO_SIZE
  }
  return 0
}

fn finish() {
  exit(0)
}

fn exit(code) {
  system(EXIT, code)
  unreachable()
}

# What usually happens when a signal comes, as the system wants it (32
# bytes). After that come the moment of the last Ctrl+C that nobody has
# looked at yet, in milliseconds, and room for the time.
var USUAL = 0

# Calls on_fault() for signal n too, which somebody else sends.
fn listen(n) {
  if USUAL == 0 {
    USUAL = core.alloc(56)
    mem_fill(USUAL, 0, 56)
  }
  act = core.alloc(32)
  store(act, on_fault())
  store(act + 8, 201326596)
  store(act + 16, on_fault())
  # No other signal comes in between.
  store(act + 24, -1)
  system(ON_SIGNAL, n, real(act), 0, 8)
}

# What happens to signal n: 0 what usually happens, 1 nothing, or the
# address of the code that is called.
fn answer_to(n) {
  act = core.alloc(32)
  if system(ON_SIGNAL, n, 0, real(act), 8) < 0 {
    return -1
  }
  return load(act)
}

fn set_answer(n, how) {
  act = core.alloc(32)
  mem_fill(act, 0, 32)
  store(act, how)
  return system(ON_SIGNAL, n, real(act), 0, 8)
}

# The signals that have come since the last time, one bit for each.
fn take_signals(room) {
  all = core.alloc(16)
  store(all, -1)
  # Until these are taken, no other one comes.
  system(MASK, 0, real(all), real(all + 8), 8)
  n = core.SIGNALS
  core.SIGNALS = 0
  core.ROOM_FOR_CALLS = room
  system(MASK, 2, real(all + 8), 0, 8)
  return n
}

# The program did something invalid: `address` is the memory that it wanted
# to use, and at `moment` are its registers. Or it listens to this signal:
# then it goes on where it was, and looks at SIGNALS when it can.
fn fault(address, signal, moment) {
  if signal != 4 and signal != 7 and signal != 8 and signal != 11 {
    bit = shift_left(1, signal)
    if signal == 2 {
      system(228, 1, real(USUAL + 40))
      now = load(USUAL + 40) * 1000 + load(USUAL + 48) / 1000000
      if bit_and(core.SIGNALS, bit) == 0 {
        store(USUAL + 32, now)
      } else if now - load(USUAL + 32) > 200 {
        # Somebody presses Ctrl+C again, because nothing happens.
        system(ON_SIGNAL, 2, real(USUAL), 0, 8)
        system(62, system(39), 2)
      }
    }
    core.SIGNALS = bit_or(core.SIGNALS, bit)
    core.ROOM_FOR_CALLS = 0
    return 0
  }
  if address >= GUARD_AT and address < GUARD_AT + GUARD {
    if TRACES == 1 {
      trace.FAULT = moment - real(0)
    }
    core.rt_too_deep()
  }
  core.out_flush()
  complain("error[crash]: the program did something invalid\n")
  exit(1)
}

fn no_memory() {
  complain("error[memory]: the program ran out of memory\n")
  exit(1)
}

# Writes a text with letters from A to Z only, as an error. Each letter has
# 4 bytes, and the first one is all it needs.
fn complain(t) {
  for i in 0..<core.tlen(t) {
    system(WRITE, 2, real(t + 12 + 4 * i), 1)
  }
}

# Finds out how long the vectors of this processor are.
fn choose_width() {
  # A number is the highest question that it knows. Its answers are four
  # numbers with a bit for each thing it can do.
  ask_processor(0, 0, ROOM)
  if load32(ROOM) < 7 {
    return 0
  }
  ask_processor(1, 0, ROOM)
  # Multiplying and adding in one step (bit 12), longer registers (28), and
  # a system that keeps them (27).
  if bit_and(load32(ROOM + 8), 402657280) != 402657280 {
    return 0
  }
  kept = kept_registers()
  ask_processor(7, 0, ROOM)
  has = load32(ROOM + 4)
  if bit_and(kept, 6) == 6 and bit_and(has, 32) != 0 {
    WIDTH = 1
    # Registers for 8 numbers (bits 16 and 17), also of the system.
    if bit_and(kept, 230) == 230 and bit_and(has, 196608) == 196608 {
      WIDTH = 2
    }
    if WIDTH > MOST_WIDTH {
      WIDTH = MOST_WIDTH
    }
  }
}

# ---------------------------------------------------------------- memory

fn pages() {
  return PAGES
}

# n more pages: returns how many there were, or -1.
fn grow(n) {
  if n > MOST_PAGES - PAGES {
    return -1
  }
  old = PAGES
  PAGES += n
  if n >= MANY_PAGES {
    # Up to the end of the last piece, which is still empty then.
    from = bit_and(real(old * BIG_PAGE), -HUGE)
    system(ADVISE, from, bit_and(real(PAGES * BIG_PAGE) + HUGE - 1, -HUGE) - from, 14)
  }
  return old
}

fn least(a, b) {
  if a < b {
    return a
  }
  return b
}

# Copies n bytes, also when the places overlap.
fn copy(into, from, n) {
  if below(into - from, n) {
    # From the end, or it would read what it has written.
    i = n
    while i >= 8 {
      i -= 8
      store(into + i, load(from + i))
    }
    while i > 0 {
      i -= 1
      store8(into + i, load8(from + i))
    }
    return 0
  }
  if n >= 1024 {
    move_bytes(real(into), real(from), n)
    return 0
  }
  i = 0
  while i + 8 <= n {
    store(into + i, load(from + i))
    i += 8
  }
  if i + 4 <= n {
    store32(into + i, load32(from + i))
    i += 4
  }
  while i < n {
    store8(into + i, load8(from + i))
    i += 1
  }
}

fn fill(place, byte, n) {
  if n >= 512 {
    fill_bytes(real(place), byte, n)
    return 0
  }
  all = byte * 72340172838076673
  i = 0
  while i + 8 <= n {
    store(place + i, all)
    i += 8
  }
  while i < n {
    store8(place + i, byte)
    i += 1
  }
}

# ---------------------------------------------------------------- threads

# Threads do parts of a piece of work at the same time: see `together`.
# They start when there is such work for the first time, and then wait for
# more until the program ends.
#
# Each thread has some of the parts, so that the same thread does the same
# part of the next work, too: then its processor may still have the numbers
# in its cache. Who is done with those helps the others. So nobody waits for
# a thread that is still asleep, or that has a slower processor.
#
# BOARD says what there is to do. Everything that changes meanwhile has a
# line of the processor's cache for itself:
#   +0    the number of this piece of work, and in the last 7 bits how many
#         threads may take part; +8 is the function, +16 how many parts
#         there are
#   +64   how many parts are done
#   +128  the parts of the first thread: which one is next (16 bits), and
#         where they end; 64 bytes on those of the second, and so on
var BOARD = 0
# How many threads there are, with the program itself, and how many there may
# be (0: not yet known).
var THREADS = 0
var MOST_THREADS = 0
let ROOM_FOR_THREADS = 64
let THREAD_STACK = 262144
# How often a thread looks for a change before it sleeps, and lets others
# have the processor in between: about 1 ms.
let LOOKS = 3000
let SLEEP = 128
let WAKE = 129

# Makes sure that n threads can work at the same time, or as many as this
# program may have. Returns how many can.
fn threads(n) {
  if MOST_THREADS == 0 {
    size = 128 + 64 * ROOM_FOR_THREADS
    BOARD = bit_and(core.alloc(size + 64) + 63, -64)
    fill(BOARD, 0, size)
    THREADS = 1
    MOST_THREADS = least(count_processors(), ROOM_FOR_THREADS)
  }
  n = least(n, MOST_THREADS)
  while THREADS < n {
    region = system(MAP, 0, THREAD_STACK, 3, 16418, -1, 0)
    if region < 0 {
      MOST_THREADS = THREADS
      return THREADS
    }
    top = region + THREAD_STACK - 64
    store(top - real(0), 64 * load32(BOARD) + THREADS)
    store(top - real(0) + 8, place_in_table(wait_for_work))
    if start_thread(top) < 0 {
      MOST_THREADS = THREADS
      return THREADS
    }
    THREADS += 1
  }
  return n
}

# Does a piece of work in parts, and returns when all are done: f(i, k) is
# part i, from 0 on, done by thread k. `f` is the function's number in the
# table, and n is what threads(n) said. k can be any thread that there is.
# These functions must not take memory or write what others use.
fn together(f, parts, n) {
  store(BOARD + 8, f)
  store(BOARD + 16, parts)
  store(BOARD + 64, 0)
  for k in 0..<n {
    store(BOARD + 128 + 64 * k, parts * k / n + shift_left(parts * (k + 1) / n, 16))
  }
  number = bit_and(shift_right(load32(BOARD), 7) + 1, 16777215)
  store32(BOARD, 128 * number + n)
  system(FUTEX, real(BOARD), WAKE, 2147483647, 0)
  do_parts(0, n)
  done = load32(BOARD + 64)
  while done != parts {
    wait_for_change(BOARD + 64, done)
    done = load32(BOARD + 64)
  }
}

# Does the parts of thread k, and then what is left of those of the others.
fn do_parts(k, n) {
  i = k
  repeat n {
    place = BOARD + 128 + 64 * i
    left = load(place)
    while bit_and(left, 65535) < shift_right(left, 16) {
      # Someone may have been faster: what counts is what this gives.
      left = take_and_add(place, 1)
      if bit_and(left, 65535) < shift_right(left, 16) {
        # The work cannot end now before this part is done, so all of this
        # belongs to the same work.
        parts = load(BOARD + 16)
        call_table(load(BOARD + 8), bit_and(left, 65535), k)
        if take_and_add(BOARD + 64, 1) == parts - 1 {
          system(FUTEX, real(BOARD + 64), WAKE, 1, 0)
        }
        left = load(place)
      }
    }
    i += 1
    if i == n {
      i = 0
    }
  }
}

# What every other thread does. The last 6 bits say which one it is, and the
# others what was on the board when it was made.
fn wait_for_work(n) {
  k = bit_and(n, 63)
  last = shift_right(n, 6)
  while true {
    wait_for_change(BOARD, last)
    last = load32(BOARD)
    if k < bit_and(last, 127) {
      do_parts(k, bit_and(last, 127))
    }
  }
}

fn wait_for_change(p, last) {
  looks = 0
  while load32(p) == last {
    if looks < LOOKS {
      system(YIELD)
      looks += 1
    } else {
      # Until someone wakes it, if the number is still the same.
      system(FUTEX, real(p), SLEEP, last, 0)
    }
  }
}

# How many threads can work at once: what the environment says, or as many
# as the program may use processors.
fn count_processors() {
  p = environment("OSUMIUM_THREADS=")
  if p != 0 {
    n = 0
    while load8(p) >= 48 and load8(p) <= 57 and n < 1000 {
      n = 10 * n + load8(p) - 48
      p += 1
    }
    if n > 0 {
      return n
    }
  }
  # The system says it with one bit for each processor.
  n = 0
  size = system(PROCESSORS_OF, 0, 1024, real(ROOM))
  for i in 0..<size {
    b = load8(ROOM + i)
    while b != 0 {
      b = bit_and(b, b - 1)
      n += 1
    }
  }
  if n == 0 {
    return 1
  }
  return n
}

# Where the value of a variable of the environment is, or 0. `name` ends
# with "=".
fn environment(name) {
  # They come after the program's arguments and a 0.
  p = ARGUMENTS + 8 * load(ARGUMENTS) + 16
  n = core.tlen(name)
  while load(p) != 0 {
    text = load(p) - real(0)
    i = 0
    while i < n and load8(text + i) == load32(name + 12 + 4 * i) {
      i += 1
    }
    if i == n {
      return text + n
    }
    p += 8
  }
  return 0
}

# What a program asks its host (see ../host/osumium.mjs), as far as an executable
# asks it: with 2, whether what goes to this file (1 or 2) may have colors. It
# may when it goes to a terminal and the environment does not say no;
# FORCE_COLOR=1 always says yes.
fn calls(what, file, room) {
  forced = environment("FORCE_COLOR=")
  if forced != 0 and load8(forced) != 0 {
    return load8(forced) != 48
  }
  none = environment("NO_COLOR=")
  if none != 0 and load8(none) != 0 {
    return 0
  }
  kind = environment("TERM=")
  if kind != 0 and load32(kind) == 1651340644 and load8(kind + 4) == 0 {
    # A terminal that calls itself dumb has none.
    return 0
  }
  return system(CONTROL, file, 21505, real(ROOM)) == 0
}

# ---------------------------------------------------------------- arguments and output

# The arguments after the program's own name.
fn arg_count() {
  return load(ARGUMENTS) - 1
}

fn argument(i) {
  return load(ARGUMENTS + 16 + 8 * i) - real(0)
}

fn arg_size(i) {
  p = argument(i)
  n = 0
  while load8(p + n) != 0 {
    n += 1
  }
  return n
}

fn arg_copy(i, place) {
  copy(place, argument(i), arg_size(i))
}

fn write(fd, p, n) {
  while n > 0 {
    k = system(WRITE, fd, real(p), n)
    if k == NOT_READY {
      # Wait until it can take more (4).
      store32(ROOM, fd)
      store32(ROOM + 4, 4)
      system(POLL, real(ROOM), 1, -1)
    } else if k >= 0 {
      p += k
      n -= k
    } else if k != INTERRUPTED {
      return k
    }
  }
  return 0
}

# ---------------------------------------------------------------- where a path leads

# A program may use only files in the folders that it declares (core.NEEDS).
# So its paths are followed to where they really lead, and what is used is
# the path that this finds: it has no more links in it.

# What place_of looked at last: PATH is where a path leads, with a 0 after it.
# REST, twice as long, has at its end what is left of the path to look at, and
# LINK what the system says about a link.
var PATH = 0
var REST = 0
var LINK = 0
let LONGEST = 4096
let MOST_LINKS = 40
# For each three items of core.NEEDS, where its folder leads: how long the path
# is and then the path, or 0 as long as nobody asked.
var FOLDERS = 0

# Follows the path of n bytes at p, from the folder where the program runs,
# also when its last parts are not there yet. Leaves it in PATH and returns
# how long it is, or what the error is.
fn real_path(p, n) {
  if PATH == 0 {
    PATH = core.alloc(4 * LONGEST)
    REST = PATH + LONGEST
    LINK = REST + 2 * LONGEST
  }
  end = REST + 2 * LONGEST
  m = 0
  if n == 0 or load8(p) != 47 {
    m = system(WORKING_FOLDER, real(LINK), LONGEST)
    if m < 0 {
      return m
    }
    # In place of the 0 after it.
    store8(LINK + m - 1, 47)
  }
  if m + n >= LONGEST {
    return TOO_LONG
  }
  from = end - m - n
  mem_copy(from, LINK, m)
  mem_copy(from + m, p, n)
  # First without looking at the disk: folder/.. is nothing, whatever folder
  # is.
  k = walk(from, end, 0)
  mem_copy(end - k, PATH, k)
  return walk(end - k, end, 1)
}

# Goes through the parts of the path that is from `from` to before `end`, and
# puts it together in PATH; with `follow`, links are followed.
fn walk(from, end, follow) {
  k = 0
  links = 0
  while from < end {
    # The next part ends before `stop`.
    stop = from
    while stop < end and load8(stop) != 47 {
      stop += 1
    }
    size = stop - from
    if size == 2 and load8(from) == 46 and load8(from + 1) == 46 {
      # Back to the folder that this one is in.
      while k > 0 and load8(PATH + k - 1) != 47 {
        k -= 1
      }
      if k > 0 {
        k -= 1
      }
    } else if size > 1 or (size == 1 and load8(from) != 46) {
      if k + size + 2 > LONGEST {
        return TOO_LONG
      }
      store8(PATH + k, 47)
      mem_copy(PATH + k + 1, from, size)
      store8(PATH + k + 1 + size, 0)
      got = -1
      if follow == 1 {
        got = system(READ_LINK, real(PATH), real(LINK), LONGEST)
      }
      if got < 0 {
        # No link, or nothing there.
        k += size + 1
      } else {
        links += 1
        if links > MOST_LINKS {
          return TOO_MANY_LINKS
        }
        if got == LONGEST or got > stop - REST {
          return TOO_LONG
        }
        # What the link says is next, and then the rest of the path.
        stop -= got
        mem_copy(stop, LINK, got)
        if load8(stop) == 47 {
          k = 0
        }
        stop -= 1
      }
    }
    from = stop + 1
  }
  if k == 0 {
    store8(PATH, 47)
    k = 1
  }
  store8(PATH + k, 0)
  return k
}

# Where the file is that the program calls by the n bytes at p, if it may use
# it like this (1: read it, 2: write it): the address of its path, with a 0
# after it. Otherwise it is below 0: what the error is.
fn place_of(p, n, use) {
  if core.may(use) == 0 {
    return core.NOT_ALLOWED
  }
  for i in 0..<n {
    if load8(p + i) == 0 {
      return INVALID
    }
  }
  store8(p + n, 0)
  count = core.llen(core.NEEDS)
  for i in 0..<count / 3 {
    if everywhere(3 * i, use) {
      return p
    }
  }
  find_folders(count / 3)
  k = real_path(p, n)
  if k < 0 {
    return k
  }
  for i in 0..<count / 3 {
    if core.untag(core.lget(core.NEEDS, 3 * i)) == use {
      if is_inside(load(FOLDERS + 8 * i), k) {
        return PATH
      }
    }
  }
  return core.NOT_ALLOWED
}

# Whether the need at i lets the program use all files like this: the folder
# is "/", or it is a program that need not declare anything.
fn everywhere(i, use) {
  declared = core.untag(core.lget(core.NEEDS, i))
  if declared != use {
    return declared == core.EVERYTHING
  }
  folder = core.lget(core.NEEDS, i + 1)
  return core.tlen(folder) == 1 and core.tchar(folder, 0) == 47
}

# `words` has the addresses of texts, and then 0. This makes of them what the
# system wants. From then on nothing says that the texts are in use: so the
# next thing has to be the call of the system.
fn addresses(words) {
  p = words
  while load(p) != 0 {
    store(p, real(load(p)))
    p += 8
  }
  return real(words)
}

# Finds out where the folders lead that the program declares.
fn find_folders(count) {
  if FOLDERS != 0 {
    return 0
  }
  FOLDERS = core.alloc(8 * count)
  for i in 0..<count {
    store(FOLDERS + 8 * i, 0)
    if core.untag(core.lget(core.NEEDS, 3 * i)) <= 2 {
      p = core.utf8_encode(core.lget(core.NEEDS, 3 * i + 1))
      k = real_path(p, core.BYTES)
      if k > 0 {
        folder = core.alloc(k + 8)
        store(folder, k)
        mem_copy(folder + 8, PATH, k)
        store(FOLDERS + 8 * i, folder)
      }
    }
  }
}

# Whether PATH, of k bytes, is a folder (see FOLDERS) or something in it.
fn is_inside(folder, k) {
  if folder == 0 {
    return false
  }
  n = load(folder)
  if n > k {
    return false
  }
  for i in 0..<n {
    if load8(PATH + i) != load8(folder + 8 + i) {
      return false
    }
  }
  return n == k or n == 1 or load8(PATH + n) == 47
}

# ---------------------------------------------------------------- files

# These get a file's name, n bytes at p with room for a 0 after them. What
# they return is below 0 when something is wrong: the system's error, or
# core.NOT_ALLOWED.

# What is in a file when the system does not know before how long it is.
var LOADED = 0

# The size of a file.
fn file_size(p, n) {
  LOADED = 0
  place = place_of(p, n, 1)
  if place < 0 {
    return place
  }
  failed = system(STAT, real(place), real(ROOM))
  if failed < 0 {
    return failed
  }
  kind = bit_and(load32(ROOM + 24), 61440)
  if kind == 16384 {
    return IS_FOLDER
  }
  if kind == 32768 and load(ROOM + 48) > 0 {
    return load(ROOM + 48)
  }
  # Such a file is made by the system while it is read.
  file = system(OPEN, real(place), 524288, 0)
  if file < 0 {
    return file
  }
  room = BIG_PAGE
  LOADED = core.alloc(room)
  got = 0
  k = 1
  while k > 0 {
    if got == room {
      more = core.alloc(2 * room)
      mem_copy(more, LOADED, got)
      LOADED = more
      room = 2 * room
    }
    k = read_on(file, LOADED + got, room - got)
    if k > 0 {
      got += k
    }
  }
  system(CLOSE, file)
  if k < 0 {
    return k
  }
  return got
}

# Returns 0 when there is no such file, and otherwise a number above 0, which
# is another one when the file has been changed.
fn file_exists(p, n) {
  place = place_of(p, n, 1)
  if place == core.NOT_ALLOWED {
    return place
  }
  if place <= 0 or system(STAT, real(place), real(ROOM)) < 0 {
    return 0
  }
  # When it was changed last, and its size.
  changed = 1000000007 * load(ROOM + 88) + load(ROOM + 96) + load(ROOM + 48)
  return 1 + bit_and(changed, 1073741823)
}

# Reads some more bytes: returns how many, 0 at the end.
fn read_on(file, place, size) {
  while true {
    k = system(READ, file, real(place), size)
    if k != INTERRUPTED {
      return k
    }
  }
}

# Reads a file of which file_size has just said the size.
fn file_read(p, n, into, size) {
  if LOADED != 0 {
    mem_copy(into, LOADED, size)
    LOADED = 0
    return size
  }
  place = place_of(p, n, 1)
  if place < 0 {
    return place
  }
  # To read, and not for programs that this one starts (524288).
  file = system(OPEN, real(place), 524288, 0)
  if file < 0 {
    return file
  }
  got = 0
  k = 1
  while got < size and k > 0 {
    k = read_on(file, into + got, size - got)
    if k > 0 {
      got += k
    }
  }
  system(CLOSE, file)
  if k < 0 {
    return k
  }
  return got
}

fn file_write(p, n, data, size) {
  # Emptied if there is one.
  return write_to(p, n, data, size, 512)
}

# The same at the end of the file, after what it has already.
fn file_append(p, n, data, size) {
  return write_to(p, n, data, size, 1024)
}

fn write_to(p, n, data, size, where) {
  place = place_of(p, n, 2)
  if place < 0 {
    return place
  }
  # Everyone may read and write it, unless the user says otherwise.
  mode = 438
  if where == 512 and size > 4 and load32(data) == 1179403647 {
    # It is a program: it can be run. A program that is running cannot be
    # written over, so this one gets a new file.
    mode = 511
    system(UNLINK, real(place))
  }
  # To write (1), made if there is none (64), and not for programs that this
  # one starts (524288).
  how = 524353 + where
  if place == PATH {
    # The path has no links in it: if there is one now, somebody has just
    # put it there (131072).
    how += 131072
  }
  file = system(OPEN, real(place), how, mode)
  if file == NOT_THERE {
    failed = make_folders(place)
    if failed < 0 {
      return failed
    }
    file = system(OPEN, real(place), how, mode)
  }
  if file < 0 {
    return file
  }
  failed = write(file, data, size)
  k = system(CLOSE, file)
  if failed < 0 {
    return failed
  }
  return k
}

# Adds the names of what is in a folder to a list, as texts.
fn names_in(p, n, list) {
  place = place_of(p, n, 1)
  if place < 0 {
    return place
  }
  # To read, only a folder (65536), and not for programs that this one starts.
  file = system(OPEN, real(place), 589824, 0)
  if file < 0 {
    return file
  }
  room = core.alloc(BIG_PAGE)
  got = 1
  while got > 0 {
    got = system(LIST_NAMES, file, real(room), BIG_PAGE)
    at = 0
    while at < got {
      # The size of this entry is at +16, and the name from +19.
      name = room + at + 19
      size = core.c_size(name)
      is_dots = load8(name) == 46 and (size == 1 or size == 2 and load8(name + 1) == 46)
      if not is_dots {
        core.lpush(list, core.utf8_decode(name, size, 0))
      }
      at += load16(room + at + 16)
    }
  }
  system(CLOSE, file)
  return got
}

# Makes the folders of a path that are not there yet.
fn make_folders(place) {
  i = 1
  while load8(place + i) != 0 {
    if load8(place + i) == 47 {
      store8(place + i, 0)
      failed = system(MAKE_FOLDER, real(place), 511)
      store8(place + i, 47)
      if failed < 0 and failed != IS_THERE {
        return failed
      }
    }
    i += 1
  }
  return 0
}
