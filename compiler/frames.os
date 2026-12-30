# What functions leave in memory while they wait for others.
#
# A program takes back memory that it does not need any more
# (../runtime/heap.os). First it has to find everything that it still needs.
# An executable looks through the registers and the stack of the computer. A
# WebAssembly module cannot do that: nobody can see what the variables of
# another function have in them, nor what it has worked out so far.
#
# So a module takes memory back in some places only: at the end of a round of
# a loop, when enough has been taken since the last time. gen.os writes a
# call of heap.rt_rest there, with which the program would lose what it needs.
# This file changes the functions when the code of all of them is ready:
#
# - It finds those that may come to such a place: functions with loops, those
#   that call them, and so on.
# - Before each of these calls, and before heap.rt_rest, it writes
#   instructions that store what the function still needs after it: in a frame,
#   a piece of memory that the function has until it ends.
#
# Everything else runs as before, and in a loop that calls no such function
# there is only the question whether it is time.

import "wasm"

# Frames are in pieces of so many bytes, at addresses that are multiples of
# that. Its first 16 bytes say where the frames before them are, and they go up
# to FULL.
let PIECE = 16384
let FULL = 16368
# A function that needs more than so many values has no frame: while it runs,
# nothing is taken back.
let MOST = 2000
# While a function of these files of the runtime runs, nothing is taken back
# either. They soon end, and never call functions of the program. So nothing is
# stored for every `+` only because it may be one of amounts of money.
let QUIET = ["amounts", "clock", "dates", "designs", "fields", "looks", "matrices", "tones", "units"]

# What comes after the first byte of an instruction.
let NOTHING_MORE = 0
let INDEX = 1
let NUMBER = 2
let ADDRESS = 3
let ONE_BYTE = 4
let TABLE_INDEX = 5
let EIGHT_BYTES = 6
let COPY_OR_FILL = 7
let UNKNOWN = 8
# What it leaves on the stack: a number of 64 bits or one of 32 bits that may
# be an address, or something else.
let NONE = 0
let LONG = 1
let SHORT = 2
let OTHER = 3

# From each of these instructions on, up to the next one here: what comes after
# it, how many values it takes from the stack, and what it leaves there. The
# others do something of their own in `read_code`.
let INSTRUCTIONS = [
  [0, NOTHING_MORE, 0, NONE], [2, ONE_BYTE, 0, NONE], [5, NOTHING_MORE, 0, NONE],
  [6, ONE_BYTE, 0, NONE], [9, UNKNOWN, 0, NONE], [11, NOTHING_MORE, 0, NONE],
  [12, INDEX, 0, NONE], [14, UNKNOWN, 0, NONE], [15, NOTHING_MORE, 0, NONE],
  [16, INDEX, 0, NONE], [17, TABLE_INDEX, 0, NONE], [18, UNKNOWN, 0, NONE],
  [26, NOTHING_MORE, 1, NONE], [27, NOTHING_MORE, 0, NONE], [28, UNKNOWN, 0, NONE],
  [32, INDEX, 0, NONE], [37, UNKNOWN, 0, NONE],
  # Memory.
  [40, ADDRESS, 1, SHORT], [41, ADDRESS, 1, LONG], [42, ADDRESS, 1, OTHER],
  [48, ADDRESS, 1, LONG], [54, ADDRESS, 2, NONE], [63, ONE_BYTE, 0, OTHER],
  [64, ONE_BYTE, 1, OTHER],
  # Constants, and what cannot be an address.
  [65, NUMBER, 0, OTHER], [67, UNKNOWN, 0, NONE], [68, EIGHT_BYTES, 0, OTHER],
  [69, NOTHING_MORE, 1, OTHER], [70, NOTHING_MORE, 2, OTHER],
  [80, NOTHING_MORE, 1, OTHER], [81, NOTHING_MORE, 2, OTHER],
  [103, NOTHING_MORE, 1, OTHER],
  # Arithmetic with 32 bits, 64 bits, and numbers with a point.
  [106, NOTHING_MORE, 2, SHORT], [121, NOTHING_MORE, 1, OTHER],
  [124, NOTHING_MORE, 2, LONG], [139, NOTHING_MORE, 1, OTHER],
  [146, NOTHING_MORE, 2, OTHER], [153, NOTHING_MORE, 1, OTHER],
  [160, NOTHING_MORE, 2, OTHER], [167, NOTHING_MORE, 1, SHORT],
  [168, NOTHING_MORE, 1, OTHER], [172, NOTHING_MORE, 1, LONG],
  [174, NOTHING_MORE, 1, OTHER], [189, NOTHING_MORE, 1, LONG],
  [190, NOTHING_MORE, 1, OTHER], [194, NOTHING_MORE, 1, LONG],
  [197, UNKNOWN, 0, NONE], [252, COPY_OR_FILL, 3, NONE], [253, UNKNOWN, 0, NONE],
  [256, UNKNOWN, 0, NONE]
]
# The same for every first byte b, at b + 1.
let AFTER = []
let TAKES = []
let LEAVES = []
for i in 1..<len(INSTRUCTIONS) {
  repeat INSTRUCTIONS[i + 1][1] - INSTRUCTIONS[i][1] {
    push(AFTER, INSTRUCTIONS[i][2])
    push(TAKES, INSTRUCTIONS[i][3])
    push(LEAVES, INSTRUCTIONS[i][4])
  }
}

# What `look_back` has to know of the code, each as 16 * n + one of these: a
# variable is read or set; the program goes on at the end of a block (or the
# start of a loop), or may do so; it ends here, or throws something; it calls
# something that may throw; a place where it may rest; and where blocks end
# and start.
let READ = 1
let SET = 2
let GO = 3
let MAY_GO = 4
let STOP = 5
let THROW = 6
let CALL = 7
let REST = 8
let END = 9
let ELSE = 10
let IF = 11
let BLOCK = 12
let LOOP = 13
let CATCH = 14
let TRY = 15

# Sets of variables are numbers: these are the ones with only one in them.
let BITS = [1]

# Changes the functions of a module, all of which have their code.
fn add_frames(c) {
  rest = c.named["heap.rt_rest"]
  if rest.index == nil {
    return nil
  }
  found = may_rest(c, rest)
  g = {
    c: c, first: c.n_imports - 1, rests: found.rests, rest: rest.index,
    line: c.global_index["core.LINE"], due: c.global_index["heap.DUE"],
    frames: c.global_index["heap.FRAMES"], busy: c.global_index["heap.BUSY"],
    more: c.named["heap.more_frames"].index, room: c.named["heap.rt_room"].index,
    there: c.named["heap.rt_rest_there"].index
  }
  for i, fr in c.funcs {
    if g.rests[i] {
      add_frame(g, fr)
    }
  }
  for i in found.quiet {
    never_rests(g, c.funcs[i], read_code(g, c.funcs[i]))
  }
}

# For each function whether it may come to a place where the program rests. At
# the end is the same for functions that are called as values.
fn may_rest(c, rest) {
  first = c.n_imports - 1
  callers = []
  found = []
  repeat len(c.funcs) + 1 {
    push(callers, [])
    push(found, false)
  }
  for i, fr in c.funcs {
    for target in fr.calls {
      push(callers[target.index - first], i)
    }
    if fr.calls_values {
      push(callers[len(callers)], i)
    }
  }
  for fr in c.table {
    push(callers[fr.index - first], len(callers))
  }
  # While this one waits, the program does not rest: it sees to that itself.
  quietly = c.named["core.call_quietly"].index
  quiet = []
  to_do = [rest.index - first]
  while len(to_do) > 0 {
    for i in callers[pop(to_do)] {
      if not found[i] {
        found[i] = true
        if i <= len(c.funcs) and is_quiet(c.funcs[i], quietly) {
          push(quiet, i)
        } else {
          push(to_do, i)
        }
      }
    }
  }
  for i in quiet {
    found[i] = false
  }
  return {rests: found, quiet: filter(quiet, i => c.funcs[i].index != quietly)}
}

fn is_quiet(fr, quietly) {
  return fr.index == quietly or fr.module.runtime and fr.module.id in QUIET
}

# ---------------------------------------------------------------- one function

fn add_frame(g, fr) {
  x = read_code(g, fr)
  # What is needed in a loop is known after one time more than there are loops
  # in each other.
  repeat x.deepest + 1 {
    look_back(x)
  }
  waits = false
  for r in x.rests {
    r.live = bit_and(r.live, x.values)
    if not r.here and (r.live != 0 or len(r.waiting) > 0) {
      waits = true
    }
  }
  if waits {
    look_on(x)
  }
  # Which variables have a place in the frame, and where.
  own = fr.nlocals
  slots = []
  repeat own {
    push(slots, -1)
  }
  used = 0
  for r in x.rests {
    r.vars = members(r.live, own)
    for v in r.vars {
      if slots[v + 1] < 0 {
        slots[v + 1] = used
        used += 1
      }
    }
  }
  # What is on the stack while the function waits goes to variables as well:
  # one for each height.
  edits = {}
  places = []
  high = []
  for r in x.rests {
    for w in r.waiting {
      while len(high) < w.height {
        push(high, nil)
      }
      if high[w.height] == nil {
        high[w.height] = new_var(fr)
        push(slots, used)
        used += 1
      }
      v = high[w.height]
      push(r.vars, v)
      at = abs(w.at)
      if not has(edits, str(2 * at)) {
        bytes = edit(edits, places, 2 * at)
        if w.at < 0 {
          push(bytes, wasm.EXTEND_U)
        }
        with_index(bytes, wasm.LOCAL_TEE, v)
        if w.at < 0 {
          push(bytes, wasm.WRAP)
        }
      }
    }
  }
  if used > MOST {
    never_rests(g, fr, x)
    return nil
  }
  size = 8 * used
  start = []
  finish = []
  before = new_var(fr)
  frame = new_address(fr)
  if waits {
    take_frame(g, start, frame, before, size)
    with_index(finish, wasm.LOCAL_GET, before)
    with_index(finish, wasm.GLOBAL_SET, g.frames)
  }
  if len(x.catches) > 0 and not all(x.rests, r => r.here) {
    # What was thrown has ended functions that did not give their frames back.
    if not waits {
      with_index(start, wasm.GLOBAL_GET, g.frames)
      with_index(start, wasm.LOCAL_SET, before)
    }
    busy = new_var(fr)
    with_index(start, wasm.GLOBAL_GET, g.busy)
    with_index(start, wasm.LOCAL_SET, busy)
    for at in x.catches {
      bytes = edit(edits, places, 2 * at)
      if waits {
        with_index(bytes, wasm.LOCAL_GET, frame)
        push(bytes, wasm.EXTEND_U)
        with_number(bytes, size)
        push(bytes, wasm.ADD)
      } else {
        with_index(bytes, wasm.LOCAL_GET, before)
      }
      with_index(bytes, wasm.GLOBAL_SET, g.frames)
      with_index(bytes, wasm.LOCAL_GET, busy)
      with_index(bytes, wasm.GLOBAL_SET, g.busy)
    }
  }
  for r in x.rests {
    bytes = edit(edits, places, 2 * r.at + 1)
    if r.here {
      # Is it time?
      with_index(bytes, wasm.GLOBAL_GET, g.due)
      push(bytes, wasm.WRAP)
      push(bytes, wasm.IF)
      push(bytes, wasm.NOTHING)
      call = g.rest
      if not waits and len(r.vars) > 0 {
        with_number(bytes, size)
        with_index(bytes, wasm.CALL, g.room)
        push(bytes, wasm.WRAP)
        with_index(bytes, wasm.LOCAL_SET, frame)
        call = g.there
      }
      store_vars(bytes, frame, r.vars, slots)
      with_index(bytes, wasm.CALL, call)
      push(bytes, wasm.DROP)
      push(bytes, wasm.END)
    } else {
      store_vars(bytes, frame, r.vars, slots)
    }
  }
  if waits {
    for at in x.returns {
      wasm.append(edit(edits, places, 2 * at + 1), finish)
    }
    for old in x.old {
      # Nothing should keep what the program does not need while a loop runs.
      bytes = edit(edits, places, 2 * old.at + 1)
      for v in members(old.vars, own) {
        with_index(bytes, wasm.LOCAL_GET, frame)
        with_number(bytes, 0)
        store_at(bytes, slots[v + 1])
      }
    }
  }
  if len(places) + len(start) > 0 {
    note(fr, x, start, edits, places, finish)
  }
}

fn new_var(fr) {
  fr.nlocals += 1
  return fr.nlocals - 1
}

# A place for an address: a number of 32 bits.
fn new_address(fr) {
  v = new_var(fr)
  fr.types[str(v)] = "i"
  return v
}

# The variables in a set.
fn members(set, n) {
  found = []
  if set != 0 {
    for i in 1..n {
      if bit_and(set, BITS[i]) != 0 {
        push(found, i - 1)
      }
    }
  }
  return found
}

# The bytes that are written at a place: 2 * i for those that belong to what is
# before the byte i of the code, and 2 * i + 1 for those that belong to it.
fn edit(edits, places, place) {
  key = str(place)
  if not has(edits, key) {
    edits[key] = []
    push(places, place)
  }
  return edits[key]
}

fn with_index(out, opcode, n) {
  push(out, opcode)
  wasm.u(out, n)
}

fn with_number(out, n) {
  push(out, wasm.CONST)
  wasm.s(out, n)
}

# The function's frame, where the last one ends: or in another piece, if there
# is no room for it here.
fn take_frame(g, out, frame, before, size) {
  with_index(out, wasm.GLOBAL_GET, g.frames)
  with_index(out, wasm.LOCAL_TEE, before)
  with_number(out, PIECE - 1)
  push(out, wasm.AND)
  with_number(out, FULL - size)
  push(out, wasm.GT)
  push(out, wasm.IF)
  push(out, wasm.I64)
  with_number(out, size)
  with_index(out, wasm.CALL, g.more)
  push(out, wasm.ELSE)
  with_index(out, wasm.LOCAL_GET, before)
  push(out, wasm.END)
  push(out, wasm.WRAP)
  with_index(out, wasm.LOCAL_TEE, frame)
  push(out, wasm.EXTEND_U)
  with_number(out, size)
  push(out, wasm.ADD)
  with_index(out, wasm.GLOBAL_SET, g.frames)
}

fn store_vars(out, frame, vars, slots) {
  for v in vars {
    with_index(out, wasm.LOCAL_GET, frame)
    with_index(out, wasm.LOCAL_GET, v)
    store_at(out, slots[v + 1])
  }
}

fn store_at(out, slot) {
  push(out, wasm.STORE)
  push(out, 3)
  wasm.u(out, 8 * slot)
}

# Keeps what comes into the code of a function, for `write`: that is copied
# only once, into the module.
fn note(fr, x, start, edits, places, finish) {
  size = len(start) + len(fr.code) + len(finish)
  for place, bytes in edits {
    size += len(bytes)
  }
  size -= x.less
  fr.changes = {
    places: sorted(places), edits: edits, instead: x.instead, start: start,
    finish: finish, size: size
  }
}

# How long the code of a function is in the module.
fn length(fr) {
  if fr.changes == nil {
    return len(fr.code)
  }
  return fr.changes.size
}

# Writes the code of a function, with what was noted, and corrects the places
# of the calls in it.
fn write(out, fr) {
  code = fr.code
  changes = fr.changes
  if changes == nil {
    wasm.append(out, code)
    return nil
  }
  first = len(out)
  wasm.append(out, changes.start)
  sites = fr.sites
  from = 1
  n = 1
  for place in changes.places + [2 * len(code) + 3] {
    at = shift_right(place, 1)
    while n <= len(sites) and sites[n].at + 1 < at {
      sites[n].at += len(out) - first + 1 - from
      n += 1
    }
    end = min(at - 1, len(code))
    for i in from..end {
      push(out, code[i])
    }
    from = max(from, at)
    bytes = get(changes.edits, str(place))
    if bytes != nil {
      wasm.append(out, bytes)
    }
    if bit_and(place, 1) == 1 and has(changes.instead, str(at)) {
      # The call of heap.rt_rest itself.
      from = changes.instead[str(at)]
    }
  }
  wasm.append(out, changes.finish)
}

# While this function runs, the program does not rest.
fn never_rests(g, fr, x) {
  edits = {}
  places = []
  start = []
  busy = new_var(fr)
  with_index(start, wasm.GLOBAL_GET, g.busy)
  with_index(start, wasm.LOCAL_TEE, busy)
  with_number(start, 1)
  push(start, wasm.ADD)
  with_index(start, wasm.GLOBAL_SET, g.busy)
  finish = []
  with_index(finish, wasm.LOCAL_GET, busy)
  with_index(finish, wasm.GLOBAL_SET, g.busy)
  for at in x.returns {
    wasm.append(edit(edits, places, 2 * at + 1), finish)
  }
  for at in x.catches {
    bytes = edit(edits, places, 2 * at)
    with_index(bytes, wasm.LOCAL_GET, busy)
    with_number(bytes, 1)
    push(bytes, wasm.ADD)
    with_index(bytes, wasm.GLOBAL_SET, g.busy)
  }
  for r in x.rests {
    if r.here {
      edit(edits, places, 2 * r.at + 1)
    }
  }
  note(fr, x, start, edits, places, finish)
}

# ---------------------------------------------------------------- what the code does

# Reads the code of a function. What is on the stack is known at every place:
# for each value, the place after the instruction that has left it there, less
# than 0 for a number of 32 bits, and 0 for what cannot be an address.
fn read_code(g, fr) {
  c = g.c
  code = fr.code
  events = []
  rests = []
  returns = []
  catches = []
  instead = {}
  less = 0
  # The blocks around this place: how they start, how high the stack was then,
  # what they leave, and which loop they are.
  opened = []
  heights = []
  types = []
  numbers = []
  # The variables that are set in each of them, and in all loops and parts of
  # `try` by their numbers.
  sets = [0]
  loop_sets = []
  try_sets = []
  height = 0
  stack = []
  loops = 0
  starts = []
  inside = 0
  deepest = 0
  tries = 0
  # The variables that may have an address in them: not those that get only
  # constants and the number of the line.
  values = 0
  while len(BITS) < fr.nlocals {
    push(BITS, 2 * BITS[len(BITS)])
  }
  for i in 1..fr.nparams {
    values += BITS[i]
  }
  last = 0
  last_n = 0
  size = len(code)
  i = 1
  while i <= size {
    at = i
    b = code[i]
    i += 1
    after = AFTER[b + 1]
    n = 0
    if after == INDEX or after == TABLE_INDEX {
      n = code[i]
      i += 1
      if n > 127 {
        n -= 128
        k = 7
        while code[i] > 127 {
          n += shift_left(code[i] - 128, k)
          k += 7
          i += 1
        }
        n += shift_left(code[i], k)
        i += 1
      }
      if after == TABLE_INDEX {
        i += 1
      }
    } else if after == NUMBER or after == ADDRESS {
      if after == ADDRESS {
        i += 1
      }
      while code[i] > 127 {
        i += 1
      }
      i += 1
    } else if after == ONE_BYTE {
      n = code[i]
      i += 1
    } else if after == EIGHT_BYTES {
      i += 8
    } else if after == COPY_OR_FILL {
      if code[i] == wasm.COPY {
        i += 1
      }
      i += 2
    } else if after == UNKNOWN {
      print("error: " + fr.name + " has an instruction that frames.os does not know: " + b)
      exit(1)
    }
    if b == wasm.LOCAL_GET {
      push(events, 16 * n + READ)
      if get(fr.types, str(n)) == nil {
        push(stack, i)
      } else {
        push(stack, 0)
      }
    } else if b == wasm.LOCAL_SET or b == wasm.LOCAL_TEE {
      push(events, 16 * n + SET)
      sets[len(sets)] = bit_or(sets[len(sets)], BITS[n + 1])
      if not (last == wasm.CONST or last == wasm.GLOBAL_GET and last_n == g.line) {
        if get(fr.types, str(n)) == nil {
          values = bit_or(values, BITS[n + 1])
        }
      }
      if b == wasm.LOCAL_SET and len(stack) > height {
        pop(stack)
      }
    } else if b == wasm.CALL or b == wasm.CALL_TABLE {
      may = false
      here = false
      takes = 0
      if b == wasm.CALL_TABLE {
        takes = c.type_list[n + 1].n + 1
        may = g.rests[len(g.rests)]
      } else if n == g.rest {
        # Without the `drop` after it.
        here = true
        i += 1
        instead[str(at)] = i
        less += i - at
      } else if n < c.n_imports {
        takes = c.host[n + 1][2]
      } else {
        takes = c.funcs[n - g.first].nparams
        may = g.rests[n - g.first]
      }
      while takes > 0 and len(stack) > height {
        pop(stack)
        takes -= 1
      }
      if may or here {
        waiting = []
        for h, x in stack {
          if x != 0 {
            push(waiting, {height: h, at: x})
          }
        }
        push(rests, {at: at, here: here, waiting: waiting, live: 0, vars: []})
        push(events, 16 * len(rests) + REST)
      } else if tries > 0 {
        push(events, CALL)
      }
      if b == wasm.CALL and n < c.n_imports {
        push(stack, -i)
      } else if not here {
        push(stack, i)
      }
    } else if b == wasm.GLOBAL_GET {
      if n == g.line {
        push(stack, 0)
      } else {
        push(stack, i)
      }
    } else if b == wasm.GLOBAL_SET {
      if len(stack) > height {
        pop(stack)
      }
    } else if b == wasm.BLOCK or b == wasm.LOOP or b == wasm.IF or b == wasm.TRY {
      number = 0
      if b == wasm.IF {
        if len(stack) > height {
          pop(stack)
        }
        push(events, IF)
      } else if b == wasm.LOOP {
        loops += 1
        number = loops
        inside += 1
        deepest = max(deepest, inside)
        push(events, 16 * number + LOOP)
        push(loop_sets, 0)
        push(starts, at)
      } else if b == wasm.TRY {
        tries += 1
        push(try_sets, 0)
        number = len(try_sets)
        push(events, 16 * number + TRY)
      } else {
        push(events, BLOCK)
      }
      push(opened, b)
      push(heights, len(stack))
      push(types, n)
      push(numbers, number)
      push(sets, 0)
      height = len(stack)
    } else if b == wasm.ELSE or b == wasm.CATCH {
      while len(stack) > height {
        pop(stack)
      }
      if b == wasm.ELSE {
        push(events, ELSE)
      } else {
        push(events, 16 * numbers[len(numbers)] + CATCH)
        try_sets[numbers[len(numbers)]] = sets[len(sets)]
        push(catches, i)
        push(stack, i)
        tries -= 1
      }
    } else if b == wasm.END {
      while len(stack) > height {
        pop(stack)
      }
      kind = pop(opened)
      number = pop(numbers)
      pop(heights)
      set = pop(sets)
      if kind == wasm.LOOP {
        inside -= 1
        loop_sets[number] = set
        push(events, 16 * number + END)
      } else {
        push(events, END)
      }
      sets[len(sets)] = bit_or(sets[len(sets)], set)
      type = pop(types)
      if type == wasm.I64 {
        push(stack, i)
      } else if type == wasm.I32 {
        push(stack, -i)
      } else if type != wasm.NOTHING {
        push(stack, 0)
      }
      height = 0
      if len(heights) > 0 {
        height = heights[len(heights)]
      }
    } else if b == wasm.BR_IF {
      if len(stack) > height {
        pop(stack)
      }
      push(events, 16 * n + MAY_GO)
    } else if b == wasm.BR or b == wasm.RETURN or b == wasm.THROW or b == wasm.UNREACHABLE {
      if b == wasm.BR {
        push(events, 16 * n + GO)
      } else if b == wasm.THROW {
        push(events, THROW)
      } else {
        push(events, STOP)
        if b == wasm.RETURN {
          push(returns, at)
        }
      }
      while len(stack) > height {
        pop(stack)
      }
    } else if b == wasm.SELECT {
      if len(stack) > height + 2 {
        pop(stack)
        y = pop(stack)
        x = pop(stack)
        if x > 0 or y > 0 {
          push(stack, i)
        } else if x < 0 or y < 0 {
          push(stack, -i)
        } else {
          push(stack, 0)
        }
      }
    } else {
      takes = TAKES[b + 1]
      while takes > 0 and len(stack) > height {
        pop(stack)
        takes -= 1
      }
      leaves = LEAVES[b + 1]
      if leaves == LONG {
        push(stack, i)
      } else if leaves == SHORT {
        push(stack, -i)
      } else if leaves == OTHER {
        push(stack, 0)
      }
    }
    last = b
    last_n = n
  }
  around = []
  repeat loops {
    push(around, 0)
  }
  return {
    events: events, rests: rests, returns: returns, catches: catches,
    instead: instead, less: less, deepest: deepest, values: values,
    # What the program needs where each loop starts, and where that is.
    loops: around, starts: starts, loop_sets: loop_sets, try_sets: try_sets,
    old: []
  }
}

# Goes through the code from its end to its start, with the variables that
# are still read after each place, and notes them where the program may rest.
# It knows what a loop needs at its start only when it gets there, so for the
# end of the loop that is what it found out the last time.
fn look_back(x) {
  loops = x.loops
  rests = x.rests
  events = x.events
  live = 0
  # For the blocks around: what is needed where `br` goes, and after them; at
  # the start of the part after `else`; and where something that is thrown
  # goes.
  targets = []
  ends = []
  others = []
  handlers = []
  i = len(events)
  while i > 0 {
    n = events[i]
    k = bit_and(n, 15)
    n = shift_right(n, 4)
    i -= 1
    if k == READ {
      live = bit_or(live, BITS[n + 1])
    } else if k == SET {
      if bit_and(live, BITS[n + 1]) != 0 {
        live -= BITS[n + 1]
      }
    } else if k == REST or k == CALL {
      if len(handlers) > 0 {
        live = bit_or(live, handlers[len(handlers)])
      }
      if k == REST {
        rests[n].live = live
      }
    } else if k == END {
      push(ends, live)
      if n > 0 {
        push(targets, loops[n])
      } else {
        push(targets, live)
      }
      push(others, -1)
    } else if k == GO {
      live = targets[len(targets) - n]
    } else if k == MAY_GO {
      live = bit_or(live, targets[len(targets) - n])
    } else if k == STOP {
      live = 0
    } else if k == THROW {
      live = 0
      if len(handlers) > 0 {
        live = handlers[len(handlers)]
      }
    } else if k == ELSE {
      others[len(others)] = live
      live = ends[len(ends)]
    } else if k == CATCH {
      push(handlers, live)
      live = ends[len(ends)]
    } else {
      if k == IF {
        other = others[len(others)]
        if other < 0 {
          other = ends[len(ends)]
        }
        live = bit_or(live, other)
      } else if k == LOOP {
        loops[n] = live
      } else if k == TRY {
        pop(handlers)
      }
      pop(targets)
      pop(ends)
      pop(others)
    }
  }
}

# Goes through the code from its start, with the variables that have the same
# value as their places in the frame: they need not be stored again. What is
# left to store takes the place of what is needed. It also finds the places in
# the frame with something in them that nobody needs when a loop starts.
fn look_on(x) {
  events = x.events
  rests = x.rests
  stored = 0
  # What may be in the frame at all.
  there = 0
  # The same for what is on the stack, by its height: whether it is stored, and
  # which value that was.
  high = 0
  which = []
  # Whether the program never gets here.
  dead = false
  # The blocks around: what was stored where they start, and on all ways that
  # lead to their end (-1: none so far).
  kinds = []
  firsts = []
  highs = []
  ways = []
  high_ways = []
  for event in events {
    k = bit_and(event, 15)
    n = shift_right(event, 4)
    if k == READ or k == CALL {
      continue
    }
    if k == SET {
      if bit_and(stored, BITS[n + 1]) != 0 {
        stored -= BITS[n + 1]
      }
    } else if k == REST {
      r = rests[n]
      need = r.live
      r.live = without(need, stored)
      there = bit_or(there, need)
      left = []
      for w in r.waiting {
        while len(which) < w.height {
          push(which, 0)
        }
        bit = shift_left(1, w.height)
        if bit_and(high, bit) == 0 or which[w.height] != w.at {
          push(left, w)
          if not r.here {
            high = bit_or(high, bit)
            which[w.height] = w.at
          }
        }
      }
      r.waiting = left
      if not r.here {
        stored = bit_or(stored, need)
      }
    } else if k == GO or k == MAY_GO {
      j = len(kinds) - n
      if not dead and kinds[j] != LOOP {
        ways[j] = in_both(ways[j], stored)
        high_ways[j] = in_both(high_ways[j], high)
      }
      if k == GO {
        dead = true
      }
    } else if k == STOP or k == THROW {
      dead = true
    } else if k == BLOCK or k == IF or k == LOOP or k == TRY {
      if k == LOOP {
        stored = without(stored, x.loop_sets[n])
        old = without(there, x.loops[n])
        if old != 0 and not dead {
          push(x.old, {at: x.starts[n], vars: old})
          there -= old
          stored = without(stored, old)
        }
      }
      push(kinds, k)
      push(firsts, stored)
      push(highs, high)
      push(ways, -1)
      push(high_ways, -1)
    } else {
      # ELSE, CATCH and END.
      j = len(kinds)
      if not dead {
        ways[j] = in_both(ways[j], stored)
        high_ways[j] = in_both(high_ways[j], high)
      }
      if k == END {
        if kinds[j] == IF {
          # It has no `else`.
          ways[j] = in_both(ways[j], firsts[j])
          high_ways[j] = in_both(high_ways[j], highs[j])
        }
        stored = max(ways[j], 0)
        high = max(high_ways[j], 0)
        dead = ways[j] < 0
        pop(kinds)
        pop(firsts)
        pop(highs)
        pop(ways)
        pop(high_ways)
      } else {
        stored = firsts[j]
        high = highs[j]
        if k == CATCH {
          stored = without(stored, x.try_sets[n])
        }
        kinds[j] = k
        dead = false
      }
    }
  }
}

fn without(set, others) {
  return set - bit_and(set, others)
}

# What is in both sets; -1 is the one with everything in it.
fn in_both(a, b) {
  if a < 0 {
    return b
  }
  return bit_and(a, b)
}
