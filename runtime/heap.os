# raw
# Taking back memory that a program does not need any more.
#
# core.alloc takes one block after the other from a free piece of memory. When
# that is full, `more` finds the next one: a gap that the last `collect` has
# left, or new memory after all others. All that has been used is between START
# and TOP.
#
# There is a map of it: at core.MAP + p / 16 is a byte for the 16 bytes at p.
# It is 0 when nothing starts there, and else core.BLOCK, PLAIN, LISTED,
# NUMBERS or GAP.
#
# `collect` finds the blocks that the program can still reach: from its
# variables, from what is on its stack and in the processor's registers, and
# from the blocks that it has found. Nothing says which of the numbers there
# are addresses. So each one that can be the address of something in a block
# keeps that block. A wrong one costs a little memory, but is no mistake.
# Blocks stay where they are; what lies between those that were found is a gap
# from then on.
#
# So a program can hold on to a block only with its address, or that of a place
# inside of it, in a number of 8 bytes at a multiple of 8, on the stack, in a
# variable, in the program's data, or in a block that is not PLAIN. An address
# as the system knows it (`real`) does not count.
#
# An executable takes memory back when it needs some and enough was taken since
# the last time. In a WebAssembly module nobody can see what functions have in
# their variables. So it only notes then that it is time (DUE), and does it
# where nothing is lost: at the end of a round of a loop (rt_rest), and before
# the next thing that somebody does in a window (page.rt_room). What functions
# still need there, they have stored in memory before (FRAMES;
# ../compiler/frames.os sees to that).

import "core"

# Added to these while `collect` works: the block was found, and what is in it
# has to be looked at later.
let FOUND = 8
let LATER = 16

# Memory from START to TOP is taken. In the interactive mode, what was there
# before this program is in front of it, up to KEPT.
var KEPT = 0
var START = 0
var TOP = 0
# The free piece ends here. core.HEAP_END is at most WINDOW bytes after
# core.HEAP: so all blocks of LARGE bytes and more come from `more`.
var PIECE_END = 0
let WINDOW = 8176
let LARGE = 8192
# How much memory is taken at a time when there is no gap.
let PIECE = 262144
# The gaps to use next: at each is the address of the next one, or 0, and at
# +8 where it ends. Those for large blocks have a list of their own.
var GAPS = 0
var LARGE_GAPS = 0
var LAST = 0
var LAST_LARGE = 0
let LEAST = 128
# For every 65536 bytes, 8 bytes with the address of the large block that they
# start in the middle of. That finds the beginning of a block quickly. What
# they say about other places means nothing.
var OWNERS = 0
# The address of a matrix, and that of its first number, is less than so much
# after the beginning of its block.
let NEAR = 2048
# How many bytes were taken since the last `collect`, and how many it takes
# until the next one: at least FEW. See the end of `collect`.
var TAKEN = 0
var ENOUGH = 0
let FEW = 1048576
let MANY = 67108864
let NEVER = 4611686018427387903
# How often core.HEAP went somewhere else (see core.here).
var MOVES = 0

# What `collect` has still to look at: from TO_DO up to NEXT there are places
# where to go on, each with where it ends. If there are more than fit, blocks
# are marked with LATER; the first of them is at PUT_OFF.
var TO_DO = 0
var NEXT = 0
var LIMIT = 0
var PUT_OFF = 0
# How many bytes it has looked at, and how many are in gaps.
var LOOKED = 0
var UNUSED = 0
# How often something was taken, for the tests.
var COUNT = 0

# A module takes nothing back while it takes memory, but at the next place
# where nothing is lost (compiler/frames.os): DUE is 1 when it is time for
# that. While BUSY is not 0, it does not happen.
var DUE = 0
var BUSY = 0
# In a module the map is in a block of its own memory. It is for what is
# before COVERED.
var MAP_BLOCK = 0
var COVERED = 0
let FIRST_COVERED = 2097152
let ALL_MEMORY = 4294967296
# Nothing has used the memory from here on.
var REACHED = 0
# How much room TO_DO has there, and what is in the module's variables, for
# which the compiler sets this.
let TO_DO_SIZE = 65536
var VARIABLES = 0

# What functions still need while they wait for others is in frames, in pieces
# of FRAMES_SIZE bytes at multiples of that. At the start of each piece is
# where the frames before it end, and at +8 the next piece, or 0. The compiler
# sets the first piece, and FRAMES, which is where the next frame can be.
let FRAMES_SIZE = 16384
let FRAMES_FULL = 16368
var FRAMES = 0
var FIRST_FRAMES = 0
# How many pieces there are, and the blocks that all but the first one are in:
# at the start of each is the address of the next one.
var PIECES = 1
var FRAME_BLOCKS = 0
# Where the frames ended before rt_room.
var BEFORE = 0

# The threads of a program in Python (python/modules/threads.os), or 0: at
# the start of each is the address of the next one. Then comes, for all but the
# one that runs, where its stack ends now, as the system knows it (+8), and
# where it began (+16). In a module these are FRAMES and FIRST_FRAMES, and then
# there are FRAME_BLOCKS (+24) and PIECES (+32).
var STACKS = 0
# How many threads wait in functions that are BUSY.
var HELD = 0

# ---------------------------------------------------------------- taking memory

# `start` is the first place that is free.
fn begin(start) {
  START = bit_and(start + 15, -16)
  KEPT = START
  ENOUGH = FEW
  if NATIVE == 1 {
    core.MAP = linux.MAP_AT - shift_right(START, 4)
    OWNERS = linux.OWNERS_AT
    TO_DO = linux.TO_DO_AT
    LIMIT = TO_DO + linux.TO_DO_SIZE
  } else {
    # Memory that was never used is 0.
    TO_DO = START
    LIMIT = TO_DO + TO_DO_SIZE
    MAP_BLOCK = LIMIT + bit_and(VARIABLES + 15, -16)
    START = MAP_BLOCK + map_size(FIRST_COVERED)
    core.want(START)
    cover(START + FIRST_COVERED)
  }
  TOP = START
  go_on(TOP, TOP)
}

# How many bytes a map has for so many bytes of memory, and what OWNERS needs
# after it.
fn map_size(size) {
  return bit_and(shift_right(size, 4) + shift_left(shift_right(size, 16), 3) + 64 + 15, -16)
}

# The map at MAP_BLOCK is for the memory from START to `end`.
fn cover(end) {
  core.MAP = MAP_BLOCK - shift_right(START, 4)
  OWNERS = MAP_BLOCK + shift_right(end - START, 4) + 32 - shift_left(shift_right(START, 16), 3)
  COVERED = end
}

# In a module: makes a larger map, for the memory up to `end` and as much
# again. It is a block like all others.
fn widen(end) {
  at_top = PIECE_END == TOP
  if at_top {
    leave()
  }
  end = core.least(START + 2 * bit_and(end - START + 65535, -65536), ALL_MEMORY)
  size = map_size(end - START)
  p = TOP
  core.want(p + size)
  if REACHED > p {
    # Memory that was never used is 0.
    mem_fill(p, 0, core.least(size, REACHED - p))
  }
  mem_copy(p, MAP_BLOCK, shift_right(p - START, 4))
  owners = OWNERS + shift_left(shift_right(START, 16), 3)
  MAP_BLOCK = p
  cover(end)
  mem_copy(OWNERS + shift_left(shift_right(START, 16), 3), owners,
    shift_left(shift_right(p, 16) - shift_right(START, 16) + 1, 3))
  TOP = p + size
  TAKEN += size
  put_large(p, size, core.PLAIN)
  if at_top {
    go_on(TOP, TOP)
    MOVES += 1
  }
}

fn mark(p, what) {
  store8(core.MAP + shift_right(p, 4), what)
}

# From p to `end` is the free piece now.
fn go_on(p, end) {
  core.HEAP = p
  PIECE_END = end
  core.HEAP_END = core.least(p + WINDOW, end)
}

# There is no room for this block, which would be at p, up to core.HEAP_END.
# Returns the place for it.
fn more(p, size, what) {
  if NATIVE == 0 {
    if START == 0 {
      # Before `begin` there is only what a module gives its host, when the
      # interactive mode asks for what was there before (keeping.os).
      core.want(core.HEAP)
      return p
    }
  }
  core.HEAP = p
  size = bit_and(size + 15, -16)
  if p + size <= PIECE_END {
    return put(size, what)
  }
  if size >= LARGE {
    p = large_gap(size)
    if p != 0 {
      return put_large(p, size, what)
    }
  } else {
    while next_gap() {
      if core.HEAP + size <= PIECE_END {
        return put(size, what)
      }
    }
  }
  if NATIVE == 1 {
    if TAKEN > 0 {
      if TAKEN + size > ENOUGH or core.up_to(TOP + size) == 0 {
        collect()
        return more(core.HEAP, size, what)
      }
    }
  } else {
    if TAKEN + size > ENOUGH {
      DUE = 1
    }
    if TOP + size + PIECE > COVERED {
      widen(TOP + size + PIECE)
    }
  }
  # After all others. The free piece may end there already.
  at_top = PIECE_END == TOP
  if at_top or size < LARGE {
    leave()
  }
  p = TOP
  if size >= LARGE {
    core.want(p + size)
    TOP = p + size
    TAKEN += size
    if at_top {
      go_on(TOP, TOP)
    }
    return put_large(p, size, what)
  }
  core.want(p + PIECE)
  TOP = p + PIECE
  TAKEN += PIECE
  go_on(p, TOP)
  if not at_top {
    MOVES += 1
  }
  return put(size, what)
}

# The next block of the free piece, which has room for it.
fn put(size, what) {
  p = core.HEAP
  go_on(p + size, PIECE_END)
  if size >= LARGE {
    return put_large(p, size, what)
  }
  mark(p, what)
  return p
}

fn put_large(p, size, what) {
  k = shift_right(p, 16) + 1
  while shift_left(k, 16) < p + size {
    store(OWNERS + 8 * k, p)
    k += 1
  }
  mark(p, what)
  return p
}

# What was made in the free piece from p on is not needed any more.
fn go_back(p) {
  mem_fill(core.MAP + shift_right(p, 4), 0, shift_right(core.HEAP - p, 4))
  go_on(p, PIECE_END)
}

# Nothing more is taken from the free piece.
fn leave() {
  if PIECE_END == TOP {
    TAKEN -= TOP - core.HEAP
    TOP = core.HEAP
  } else if core.HEAP < PIECE_END {
    mark(core.HEAP, core.GAP)
  }
}

# Makes the next gap the free piece. Whether there was one.
fn next_gap() {
  p = GAPS
  if p != 0 {
    GAPS = load(p)
  } else {
    p = LARGE_GAPS
    if p == 0 {
      return 1 == 0
    }
    LARGE_GAPS = load(p)
  }
  leave()
  go_on(p, load(p + 8))
  TAKEN += PIECE_END - p
  MOVES += 1
  return 1 == 1
}

# A place for a large block in a gap, or 0. What is left of the gap is one too.
fn large_gap(size) {
  before = 0
  p = LARGE_GAPS
  tries = 100
  while p != 0 and tries > 0 {
    next = load(p)
    end = load(p + 8)
    if p + size <= end {
      rest = p + size
      if rest < end {
        mark(rest, core.GAP)
      }
      if end - rest >= LARGE {
        store(rest, next)
        store(rest + 8, end)
        next = rest
      }
      if before == 0 {
        LARGE_GAPS = next
      } else {
        store(before, next)
      }
      TAKEN += size
      return p
    }
    before = p
    p = next
    tries -= 1
  }
  return 0
}

# From now on, blocks lie one after the other, the first one at a multiple of
# `step`, and nothing is taken back any more. Returns where they start.
fn in_order(step) {
  leave()
  GAPS = 0
  LARGE_GAPS = 0
  ENOUGH = NEVER
  TOP = bit_and(TOP + step - 1, -step)
  go_on(TOP, TOP)
  MOVES += 1
  return TOP
}

# There is no memory any more. To say so takes a little: it gets the room
# that `collect` has for what is still to be looked at, because nothing is
# taken back from now on. The end of that is its map. Whether there is any.
fn last_room() {
  if TOP == 0 {
    return 0
  }
  ENOUGH = NEVER
  GAPS = 0
  LARGE_GAPS = 0
  end = LIMIT - shift_right(LIMIT - TO_DO, 4)
  core.MAP = end - shift_right(TO_DO, 4)
  go_on(TO_DO, end)
  MOVES += 1
  return 1
}

# The tests call this before every block that is taken.
fn now_and_then() {
  COUNT += 1
  if COUNT mod core.ALWAYS == 0 {
    if NATIVE == 1 {
      collect()
    } else {
      DUE = 1
    }
  }
}

# ---------------------------------------------------------------- where a module rests

# The compiler makes something else of a call of this: "if DUE is 1, store
# what is still needed in the frame, and then call it" (compiler/frames.os).
fn rt_rest() {
  if BUSY + HELD == 0 {
    DUE = 0
    collect()
  }
  return 0
}

# The same for a function that has no frame, with room for `size` bytes only
# for this.
fn rt_room(size) {
  BEFORE = FRAMES
  p = FRAMES
  if bit_and(p, FRAMES_SIZE - 1) > FRAMES_FULL - size {
    p = more_frames(size)
  }
  FRAMES = p + size
  return p
}

fn rt_rest_there() {
  rt_rest()
  FRAMES = BEFORE
  return 0
}

# Room for a frame in the next piece, when this one has none.
fn more_frames(size) {
  now = bit_and(FRAMES, -FRAMES_SIZE)
  if load(now + 8) == 0 {
    # As many pieces as there are already.
    block = core.alloc_plain((PIECES + 1) * FRAMES_SIZE + 16)
    store(block, FRAME_BLOCKS)
    FRAME_BLOCKS = block
    p = bit_and(block + 8 + FRAMES_SIZE - 1, -FRAMES_SIZE)
    store(now + 8, p)
    for i in 1..<PIECES {
      store(p + 8, p + FRAMES_SIZE)
      p += FRAMES_SIZE
    }
    store(p + 8, 0)
    PIECES += PIECES
  }
  next = load(now + 8)
  store(next, FRAMES)
  return next + 16
}

# The host starts something in the program: no function waits.
fn alone() {
  FRAMES = FIRST_FRAMES + 16
  BUSY = 0
}

# The first piece for the frames of a new thread: what FRAMES and so on are
# for it goes to p.
fn new_frames(p) {
  block = core.alloc_plain(2 * FRAMES_SIZE + 16)
  store(block, 0)
  first = bit_and(block + 8 + FRAMES_SIZE - 1, -FRAMES_SIZE)
  store(first, 0)
  store(first + 8, 0)
  store(p, first + 16)
  store(p + 8, first)
  store(p + 16, block)
  store(p + 24, 1)
}

fn look_at_frames(block, end, first) {
  # The blocks with the frames.
  while block != 0 {
    store(TO_DO, block)
    look_at_all(TO_DO, TO_DO + 8)
    block = load(block)
  }
  while 1 == 1 {
    piece = bit_and(end, -FRAMES_SIZE)
    look_at_all(piece + 16, end)
    if piece == first {
      return 0
    }
    end = load(piece)
  }
}

# ---------------------------------------------------------------- taking it back

fn collect() {
  TAKEN = 0
  if ENOUGH == NEVER {
    return 0
  }
  if NATIVE == 1 {
    stack = save_registers(TO_DO)
    if below(stack - real(linux.ROOM), linux.SPARE) {
      # The program's stack is full, and this runs on the spare one.
      return 0
    }
    stack -= real(0)
  }
  leave()
  TAKEN = 0
  MOVES += 1
  # What was only kept to be used again.
  core.IDLE = 0
  if MATRICES == 1 {
    matrix.forget()
  }
  REACHED = greatest(REACHED, TOP)
  # The last block ends here.
  mark(TOP, core.GAP)
  NEXT = TO_DO + 64
  PUT_OFF = TOP
  LOOKED = 0
  if NATIVE == 1 {
    look_at_all(TO_DO, TO_DO + 48)
    look_at_all(stack, linux.STACK_END)
    look_at_all(linux.VARIABLES - real(0), 0)
  } else {
    if MAP_BLOCK > START {
      mark(MAP_BLOCK, core.PLAIN + FOUND)
    }
    look_at_all(LIMIT, save_variables(LIMIT))
    look_at_frames(FRAME_BLOCKS, FRAMES, FIRST_FRAMES)
  }
  thread = STACKS
  while thread != 0 {
    now = load(thread + 8)
    if now != 0 {
      if NATIVE == 1 {
        look_at_all(now - real(0), load(thread + 16))
      } else {
        look_at_frames(load(thread + 24), now, load(thread + 16))
      }
    }
    thread = load(thread)
  }
  # The program's data, and in the interactive mode what was there before.
  follow(0, core.DATA_END)
  follow(core.HEAP_START, KEPT)
  while PUT_OFF < TOP {
    look_later()
  }
  sweep()
  go_on(TOP, TOP)
  # The longer this has taken, the later the next time: so it takes only a
  # small part of the time that the program needs to fill the memory. But of
  # memory that is not in use there is at most MANY, or as much as is in use.
  ENOUGH = core.least(8 * LOOKED, greatest(TOP - START - UNUSED, MANY))
  ENOUGH = greatest(greatest(ENOUGH, FEW), shift_right(TOP - START, 2))
}

fn greatest(x, y) {
  if x > y {
    return x
  }
  return y
}

# Any of these numbers can be an address, also one in the middle of something.
fn look_at_all(p, stop) {
  one = TO_DO + 48
  while p < stop {
    v = load(p)
    if below(v - START, TOP - START) {
      store(one, bit_and(v, -8))
      follow(one, one + 8)
    }
    p += 8
    LOOKED += 8
  }
}

# Looks at the numbers from p to `stop`, and at all that can be reached from
# there. Values are odd, or addresses that are multiples of 8.
#
# This is where most of the time goes, so it calls nothing.
fn follow(p, stop) {
  base = core.MAP
  start = START
  span = TOP - start
  next = NEXT
  first = next
  looked = stop - p
  while 1 == 1 {
    while p < stop {
      v = load(p)
      p += 8
      if bit_and(v, 7) != 0 {
        continue
      }
      if not below(v - start, span) {
        continue
      }
      at = base + shift_right(v, 4)
      b = load8(at)
      if b == 0 {
        # Somewhere in a block. Where does that start? If not a little before
        # these 65536 bytes, it is a large one.
        low = base + shift_left(shift_right(v, 16), 12) - 512
        while at > low and load(at - 8) == 0 {
          at -= 8
        }
        if at <= low {
          at = load(OWNERS + 8 * shift_right(v, 16))
          if at == 0 {
            # There was never a large one, so this is a gap.
            continue
          }
          at = base + shift_right(at, 4)
          b = load8(at)
        }
        while b == 0 {
          at -= 1
          b = load8(at)
        }
      }
      if bit_and(b, 9) != 1 {
        continue
      }
      block = shift_left(at - base, 4)
      # Finding the block takes about as long as looking at so many bytes.
      looked += 32
      if bit_and(b, 2) != 0 {
        if b != core.NUMBERS or v - block < NEAR {
          store8(at, b + FOUND)
        }
        continue
      }
      if next + 32 > LIMIT {
        store8(at, b + FOUND + LATER)
        if block < PUT_OFF {
          PUT_OFF = block
        }
        continue
      }
      store8(at, b + FOUND)
      # First what is in there, then the rest from here.
      if p < stop {
        store(next, p)
        store(next + 8, stop)
        next += 16
      }
      if b != core.LISTED {
        p = block
        at += 1
        while load8(at) == 0 {
          at += 1
        }
        stop = shift_left(at - base, 4)
        looked += stop - p
        continue
      }
      p = load(block + 16)
      stop = p + 8 * load32(block + 4)
      if load32(block) == core.T_MAP {
        stop += stop - p
        if load32(block + 12) > 0 or load(block + 32) != 0 {
          # The index, and the map that it asks for more names.
          store(next, block + 24)
          store(next + 8, block + 40)
          next += 16
        }
      }
      looked += stop - p
      if p != block + 24 and p != block + 40 {
        # The items are in another block.
        if load32(block + 8) > 0 and below(p - start, span) {
          at = base + shift_right(p, 4)
          b = load8(at)
          while b == 0 {
            at -= 1
            b = load8(at)
          }
          if bit_and(b, 9) == 1 {
            store8(at, b + FOUND)
          }
        }
      }
    }
    if next == first {
      LOOKED += looked
      return 0
    }
    next -= 16
    p = load(next)
    stop = load(next + 8)
  }
}

# The blocks that were put off.
fn look_later() {
  base = core.MAP
  at = base + shift_right(PUT_OFF, 4)
  stop = base + shift_right(TOP, 4)
  PUT_OFF = TOP
  one = TO_DO + 48
  while at < stop {
    if bit_and(load(at), 0x1010101010101010) == 0 {
      at += 8
      continue
    }
    b = load8(at)
    if bit_and(b, LATER) != 0 {
      # As if it had not been found yet.
      store8(at, b - LATER - FOUND)
      store(one, shift_left(at - base, 4))
      follow(one, one + 8)
    }
    at += 1
  }
}

# Makes gaps of all blocks that were not found.
fn sweep() {
  base = core.MAP
  at = base + shift_right(START, 4)
  stop = base + shift_right(TOP, 4)
  GAPS = 0
  LARGE_GAPS = 0
  UNUSED = 0
  # Where the gap starts that is being looked at, or 0.
  gap_at = 0
  while at < stop {
    w = load(at)
    if w == 0 {
      at += 8
      continue
    }
    if gap_at != 0 and bit_and(w, 0x0808080808080808) == 0 {
      store(at, 0)
      at += 8
      continue
    }
    end = core.least(at + 8, stop)
    while at < end {
      b = load8(at)
      if b != 0 {
        if bit_and(b, FOUND) != 0 {
          store8(at, b - FOUND)
          if gap_at != 0 {
            make_gap(gap_at, at)
            gap_at = 0
          }
        } else if gap_at == 0 {
          gap_at = at
        } else {
          store8(at, 0)
        }
      }
      at += 1
    }
  }
  store8(stop, 0)
  if gap_at != 0 {
    # After this there is nothing any more.
    if core.ALWAYS > 0 {
      mem_fill(shift_left(gap_at - base, 4), 255, 16 * (stop - gap_at))
    }
    store8(gap_at, 0)
    TOP = shift_left(gap_at - base, 4)
  }
}

# `at` and `stop` are places in the map; between them it is empty already.
fn make_gap(at, stop) {
  p = shift_left(at - core.MAP, 4)
  size = 16 * (stop - at)
  UNUSED += size
  if core.ALWAYS > 0 {
    # What uses it all the same should notice.
    mem_fill(p, 255, size)
  }
  store8(at, core.GAP)
  if size < LEAST {
    return 0
  }
  store(p, 0)
  store(p + 8, p + size)
  if size >= LARGE {
    if LARGE_GAPS == 0 {
      LARGE_GAPS = p
    } else {
      store(LAST_LARGE, p)
    }
    LAST_LARGE = p
  } else {
    if GAPS == 0 {
      GAPS = p
    } else {
      store(LAST, p)
    }
    LAST = p
  }
}
