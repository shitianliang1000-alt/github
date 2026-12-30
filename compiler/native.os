# Programs for Linux on x86-64, instead of WebAssembly modules.
#
# gen.os makes the code of every function as WebAssembly instructions, and
# this file turns that into machine code, one function after the other:
#
#   scan            reads the instructions into lists, leaves out those that
#                   never run, and finds out from where to where the program
#                   needs each variable
#   give_registers  gives the variables that are used most a register; each
#                   of the others has a slot, a place on the stack
#   generate        makes the machine code. Of the values that WebAssembly
#                   keeps on a stack, this only notes where each one is: in a
#                   register or a variable, or known already, or a sum not
#                   added up yet, or the outcome of a comparison. It makes
#                   an instruction when it needs one.
#   lay_out         finds out how long the jumps are, and puts the parts that
#                   seldom run after the others
#
# Registers: rax, rcx, rdx, rsi, rdi and r11 are for values in between, the
# others for variables. A function gets its first eight arguments in ARGS and
# the others on the stack, and returns its result in rax. It leaves rbx, rbp
# and r12 to r15 as they were; who calls it saves the others.
#
# Numbers with a point, and vectors of them, have registers of their own.
# Any function may change those. The variables of this kind get the lower
# ones; values in between take the highest one that is free.

import "tables"
import "trace"
import "wasm"
import "x64"

# Instructions that only gen.os and this file know.
# The rest of this block seldom runs.
let RARE = 240
# Stores the registers that every function leaves as they were, so that all
# values of the program are in memory, and gives the address of the stack.
let SAVE_REGISTERS = 239
# Starts a thread with this stack. At its end are what the thread's function
# gets, and the number of the function in the table.
let START_THREAD = 238
# Adds to a number in memory that other threads may add to as well, and
# gives what was there before.
let TAKE_AND_ADD = 237
# Where the stack has the address that the function returns to.
let RETURN_PLACE = 235
# Goes on with another stack, and notes where this one ends now: this returns
# when something goes on with this one again.
let SWITCH_STACK = 234
# The address of the code of a function in the table.
let FUNCTION_CODE = 233
# Arithmetic that goes to the end of a block when the result does not fit.
let ADD_OR_LEAVE = 241
let SUB_OR_LEAVE = 242
let MUL_OR_LEAVE = 243
# A call of the system, with so many numbers.
let SYSTEM = 244
# The address that the system knows a place in the program's memory by.
let REAL = 245
# The address of the code that runs when the program does something invalid.
let ON_FAULT = 246
# Copies bytes, or sets them all to one number; for large amounts.
let MOVE_BYTES = 247
let FILL_BYTES = 248
# a * b + c, rounded once; only in functions for processors that have it.
let FUSED = 249
# What kind of processor this is, and which registers the system keeps.
let PROCESSOR = 250
let KEPT_REGISTERS = 251
# Notes that the instructions after this one belong to a place in the
# program's source: makes no code.
let MARK = 236
# The instructions after the byte wasm.VECTOR have these numbers: 256 is
# added to their own.
let LOAD_VECTOR = 256
let STORE_VECTOR = 267
let SPREAD = 276
let SHIFT_LEFT_WHOLE = 459
let SHIFT_RIGHT_WHOLE = 461
let VECTOR_ROOT = 495
let LAST = 511

# Where a value is (k).
# Known: v
let NUMBER = 1
# In the register r
let REG = 2
# In the variable x
let VAR = 3
# The sum base + index * 2^scale + disp, as in x64.place; vars are the
# variables that the registers belong to
let SUM = 4
# 1 if the condition cc holds for what was compared last, or else 0
let FLAGS = 5
# In the slot n of those for values in between
let SLOT = 6
# A condition: the program went to the label yes or no already
let WAYS = 7
# Numbers with a point: `all` is whether it is a vector.
# In the register r of those for them
let FLOAT = 8
# In the variable x
let FLOAT_VAR = 9
# In the slot n of those for values in between of this kind
let FLOAT_SLOT = 10
# Known: it is at the place m in memory
let FLOAT_AT = 11

# Registers for values in between. The first three are also needed for
# divisions, shifts and results.
let FOR_VALUES = [0, 1, 2, 6, 7, 11]
let SPECIAL = 3
# Registers for variables: those that calls may change, then the others.
let FOR_VARS = [8, 9, 10, 3, 5, 12, 13, 14, 15]
let CHANGED = 3
let ARGS = [8, 9, 10, 11, 7, 6, 2, 1]
# Where the system wants the number of the call and what it is given.
let SYSTEM_ARGS = [0, 7, 6, 2, 10, 8, 9]
# How often something in the outermost part of a function counts.
let ONCE = 64
# What native.os and gen.os call the kinds of variables that are not
# whole numbers, for one number and for a vector.
let ONE = "f"
let ALL = "v"

# Arithmetic with vectors: the instruction, whether its operands may change
# places, and whether they have to.
let FLOAT_OPS = {
  "496": [x64.F_ADD + x64.ALL, true, false],
  "497": [x64.F_SUB + x64.ALL, false, false],
  "498": [x64.F_MUL + x64.ALL, true, false],
  "499": [x64.F_DIV + x64.ALL, false, false],
  # The processor returns its second operand if neither is smaller, and
  # WebAssembly the first one.
  "502": [x64.F_MIN + x64.ALL, false, true],
  "503": [x64.F_MAX + x64.ALL, false, true],
  "334": [x64.F_AND, true, false],
  # x64.F_AND_NOT is "not a, and b"; WebAssembly's is "a, and not b".
  "335": [x64.F_AND_NOT, false, true],
  "336": [x64.F_OR, true, false],
  "337": [x64.F_XOR, true, false],
  "462": [x64.F_ADD_WHOLE, true, false],
  "465": [x64.F_SUB_WHOLE, false, false]
}
let VECTOR_EQUAL = 327
let VECTOR_LESS = 329

# For each instruction, how many values it takes, and whether it leaves one.
let TAKES = effects(false)
let LEAVES = effects(true)
# Those that can use the outcome of a comparison as it is.
let USES_FLAGS = marks([
  wasm.BR_IF, wasm.IF, wasm.I32_EQZ, wasm.EXTEND_U, wasm.SELECT, wasm.BR,
  wasm.END, wasm.ELSE
])
let CONDITIONS = conditions()
let SHIFTS = [x64.SHL, x64.SHR, x64.SHR_U, x64.ROL, x64.ROR]

fn marks(items) {
  found = []
  repeat LAST + 1 {
    push(found, false)
  }
  for b in items {
    found[b + 1] = true
  }
  return found
}

fn effects(leaves) {
  found = []
  for b in 0..LAST {
    takes = 0
    result = false
    if b >= wasm.I32_LOAD and b < wasm.I32_STORE {
      takes = 1
      result = true
    } else if b >= wasm.I32_STORE and b < wasm.MEMORY_SIZE or b == STORE_VECTOR {
      takes = 2
    } else if (b == wasm.EQZ or b == wasm.I32_EQZ or b == wasm.CLZ or b == wasm.EXTEND_U
      or b == wasm.F64_SQRT or b == wasm.TRUNCATE or b == wasm.CONVERT or b == wasm.F64_BITS
      or b == wasm.BITS_F64 or b == LOAD_VECTOR or b == SPREAD or b == VECTOR_ROOT
      or b == wasm.SINGLE or b == wasm.DOUBLE or b >= wasm.EXTEND8 and b <= wasm.EXTEND32) {
      takes = 1
      result = true
    } else if (b >= wasm.EQ and b <= wasm.GE_U or b >= wasm.ADD and b <= wasm.ROTR
      or b == wasm.I32_AND or b >= wasm.F64_EQ and b <= wasm.F64_GE
      or b >= wasm.F64_ADD and b <= wasm.F64_DIV or has(FLOAT_OPS, str(b))
      or b == VECTOR_EQUAL or b == VECTOR_LESS or b == SHIFT_LEFT_WHOLE
      or b == SHIFT_RIGHT_WHOLE) {
      takes = 2
      result = true
    } else if b == wasm.SELECT or b == FUSED {
      takes = 3
      result = true
    } else if b == wasm.DROP or b == wasm.GLOBAL_SET {
      takes = 1
    } else if b == wasm.GLOBAL_GET or b == ON_FAULT or b == KEPT_REGISTERS or b == RETURN_PLACE {
      result = true
    } else if b == SAVE_REGISTERS or b == START_THREAD or b == FUNCTION_CODE {
      takes = 1
      result = true
    } else if (b == ADD_OR_LEAVE or b == SUB_OR_LEAVE or b == MUL_OR_LEAVE or b == TAKE_AND_ADD
        or b == SWITCH_STACK) {
      takes = 2
      result = true
    }
    if leaves {
      push(found, result)
    } else {
      push(found, takes)
    }
  }
  return found
}

# The conditions of the comparisons, from wasm.EQ to wasm.GE_U.
fn conditions() {
  return [
    x64.EQUAL, x64.NOT_EQUAL, x64.LESS, x64.BELOW, x64.GREATER, x64.ABOVE,
    x64.NOT_GREATER, x64.NOT_ABOVE, x64.NOT_LESS, x64.NOT_BELOW
  ]
}

fn fail(s, message) {
  print("error: the compiler cannot make machine code for " + s.fr.name + ": " + message)
  exit(1)
}

# ---------------------------------------------------------------- reading the instructions

# The machine code of one function: {code, calls}, where calls says which
# function to call where: {at, fr}.
fn translate(c, fr, layout) {
  s = {
    c: c, fr: fr, layout: layout,
    # The instructions, and what belongs to each: a number, or for a block
    # {end, els, type}. `notes` is for generate.
    ops: [], args: [], notes: [],
    vars: [],
    # For each instruction, how many calls there are before it, and how much
    # those count.
    calls: [0], cost: [0],
    # The most values in between, and the most arguments on the stack.
    deepest: 0, most_out: 0,
    slots: 0, saved: [], words: 0,
    # Where the function catches what is thrown, and how many blocks that
    # do are inside each other: each has a record on the stack, and
    # `records` is where these start.
    catches: [], most_tries: 0, records: 0,
    # The places in the source, and where their code starts (MARK).
    marks: [],
    # Whether it has numbers with a point, for processors with how many in a
    # register, and how many slots one of them needs. `lower` is where the
    # slots for those in between start.
    floats: false, lanes: fr.module.lanes, wide: 1, lower: 0,
    # Which of their registers are in use for values in between, and which
    # variables have each one, in order.
    float_busy: [], owners: [],
    # generate: the values, the blocks that this is in, which registers are
    # in use for values, the parts of the code, how many labels there are,
    # and whether this place is never reached.
    p: 0, stack: [], frames: [], busy: [], hot: new_part(1), cold: new_part(2),
    out: nil, code: nil, labels: 0, dead: false,
    # What scan knows about the function as a whole.
    whole: {type: wasm.I64, end: 0, els: 0, after: false}
  }
  s.out = s.hot
  s.code = s.hot.code
  scan(s)
  give_registers(s)
  generate(s)
  return lay_out(s)
}

fn new_part(id) {
  return {id: id, code: [], jumps: [], calls: [], marks: [], start: 0, sums: []}
}

# `kind` is ONE, ALL, or nil for a whole number.
fn new_var(n, top, is_param, kind) {
  x = {
    n: n, kind: kind, first: nil, last: 0, weight: 0,
    # Where it first gets a value or is read, and the innermost part of the
    # function that has all its uses.
    place: top, meet: top, clean: true, seen: -1,
    # The last place that gives it a value.
    set_at: 0,
    param: is_param, zero: false, reg: nil, slot: nil, like: nil,
    # Needed after something was caught: then no register has its value.
    stays: false,
    entry: nil, only: nil
  }
  if is_param {
    x.first = 0
  }
  x.entry = {k: VAR, x: x}
  if kind != nil {
    x.entry = {k: FLOAT_VAR, x: x, all: kind == ALL}
  }
  x.only = [x]
  return x
}

# A number of any length, for the few instructions that have one of more
# than one byte.
fn long_number(s, code, at, is_signed) {
  n = 0
  k = 0
  b = 128
  while b > 127 {
    b = code[at]
    at += 1
    n += shift_left(bit_and(b, 127), k)
    k += 7
  }
  if is_signed and bit_and(b, 64) != 0 {
    n -= shift_left(1, k)
  }
  s.next = at
  return n
}

fn scan(s) {
  fr = s.fr
  code = []
  wasm.append(code, fr.before)
  wasm.append(code, fr.code)
  push(code, wasm.END)
  # A part of the function that runs as a whole or not at all: `loop` is the
  # outermost loop it is in, and `weight` how much its instructions count.
  top = {id: 0, up: nil, depth: 0, loop: nil, weight: ONCE, start: 0}
  parts = 1
  now = top
  for i in 1..fr.nlocals {
    push(s.vars, new_var(i - 1, top, i <= fr.nparams, get(fr.types, str(i - 1))))
  }
  ops = s.ops
  args = s.args
  # What each value may be read from later: 0 for a known number, nil for a
  # value of its own, or a list of variables.
  stack = []
  # The innermost loop, and the blocks that this is in.
  loop = nil
  frames = [{
    op: wasm.BLOCK, part: top, height: 0, reached: false, typed: true, loop: nil, info: s.whole
  }]
  dead = false
  skipping = 0
  tries = 0
  at = 1
  size = len(code)
  s.next = 0
  while at <= size {
    b = code[at]
    at += 1
    a = 0
    if b == wasm.VECTOR {
      b = 256 + long_number(s, code, at, false)
      at = s.next
      if b > LAST {
        fail(s, "it uses the instruction " + b)
      }
      s.floats = true
      s.wide = s.lanes
    } else if b >= wasm.F64_EQ and b <= wasm.F64_GE or b >= wasm.F64_SQRT and b <= wasm.BITS_F64 {
      s.floats = s.floats or b != wasm.WRAP and b != wasm.EXTEND and b != wasm.EXTEND_U
    }
    if (b >= wasm.LOCAL_GET and b <= wasm.GLOBAL_SET or b == wasm.CALL or b == wasm.BR
      or b == wasm.BR_IF or b >= ADD_OR_LEAVE and b <= SYSTEM or b == MARK
      or b == wasm.CATCH or b == wasm.THROW) {
      a = code[at]
      at += 1
      if a > 127 {
        a = long_number(s, code, at - 1, false)
        at = s.next
      }
    } else if b == wasm.CONST or b == wasm.I32_CONST {
      a = code[at]
      at += 1
      if a > 127 {
        a = long_number(s, code, at - 1, true)
        at = s.next
      } else if a > 63 {
        a -= 128
      }
    } else if b >= wasm.I32_LOAD and b <= wasm.STORE32 or b == LOAD_VECTOR or b == STORE_VECTOR {
      s.floats = (s.floats or b == wasm.LOAD_FLOAT or b == wasm.STORE_FLOAT
        or b == wasm.LOAD_SINGLE or b == wasm.STORE_SINGLE)
      a = code[at + 1]
      at += 2
      if a > 127 {
        a = long_number(s, code, at - 1, false)
        at = s.next
      }
    } else if b == wasm.BLOCK or b == wasm.LOOP or b == wasm.IF or b == wasm.TRY {
      a = code[at]
      at += 1
    } else if b == wasm.CALL_TABLE {
      a = code[at]
      at += 1
      if a > 127 {
        a = long_number(s, code, at - 1, false)
        at = s.next
      }
      at += 1
    }
    # Leave out what comes after a jump, up to the end of the block.
    if dead {
      if b == wasm.BLOCK or b == wasm.LOOP or b == wasm.IF or b == wasm.TRY {
        skipping += 1
        continue
      }
      if b == wasm.END and skipping > 0 {
        skipping -= 1
        continue
      }
      if skipping > 0 or not (b == wasm.END or b == wasm.ELSE or b == wasm.CATCH) {
        continue
      }
    }
    push(ops, b)
    p = len(ops)
    calls = 0
    if b == wasm.LOCAL_GET {
      x = s.vars[a + 1]
      note(x, p, now, loop, false)
      push(stack, x.only)
    } else if b == wasm.LOCAL_SET or b == wasm.LOCAL_TEE {
      x = s.vars[a + 1]
      from = pop(stack)
      if from != nil and from != 0 {
        used(from, p)
        if len(from) == 1 and x.like == nil {
          x.like = from[1]
        }
      }
      note(x, p, now, loop, true)
      if b == wasm.LOCAL_TEE {
        push(stack, x.only)
      }
    } else if b == wasm.CONST or b == wasm.I32_CONST {
      push(stack, 0)
    } else if b == wasm.WRAP or b == REAL or b == MARK {
      # The value stays what it is.
      p = p
    } else if b == wasm.ADD or b == wasm.OR or b == wasm.SHL or b == wasm.MUL or b == wasm.SUB {
      # These may be left for later.
      y = pop(stack)
      x = pop(stack)
      if y == 0 or (x == 0 and b == wasm.MUL) or b == wasm.ADD {
        if x == nil or x == 0 {
          push(stack, y)
        } else if y == nil or y == 0 {
          push(stack, x)
        } else {
          push(stack, x + y)
        }
        if x == 0 and y == 0 {
          pop(stack)
          push(stack, 0)
        }
      } else {
        used(x, p)
        used(y, p)
        push(stack, nil)
      }
    } else if b == wasm.CALL or b == wasm.CALL_TABLE or b == SYSTEM {
      n = a
      if b == wasm.CALL {
        n = s.c.funcs[a - s.c.n_imports + 1].nparams
      } else if b == wasm.CALL_TABLE {
        n = s.c.type_list[a + 1].n
        a = n
        n += 1
      }
      repeat n {
        used(pop(stack), p)
      }
      if n > len(ARGS) and n - len(ARGS) > s.most_out {
        s.most_out = n - len(ARGS)
      }
      push(stack, nil)
      calls = 1
    } else if (b == KEPT_REGISTERS or b == SAVE_REGISTERS or b == START_THREAD or b == TAKE_AND_ADD
        or b == SWITCH_STACK or b == FUNCTION_CODE) {
      if b != KEPT_REGISTERS {
        used(pop(stack), p)
      }
      if b == TAKE_AND_ADD or b == SWITCH_STACK {
        used(pop(stack), p)
      }
      push(stack, nil)
      calls = 1
    } else if b == MOVE_BYTES or b == FILL_BYTES or b == PROCESSOR {
      repeat 3 {
        used(pop(stack), p)
      }
      calls = 1
    } else if b == wasm.BLOCK or b == wasm.LOOP or b == wasm.IF or b == wasm.TRY {
      if b == wasm.IF {
        used(pop(stack), p)
      }
      if b == wasm.TRY {
        tries += 1
        if tries > s.most_tries {
          s.most_tries = tries
        }
        if a != wasm.NOTHING {
          fail(s, "a block that catches something leaves a value")
        }
      }
      a = {type: a, end: 0, els: 0, after: false}
      push(frames, {
        op: b, part: now, height: len(stack), reached: false,
        typed: a.type != wasm.NOTHING, loop: loop, info: a
      })
      now = {id: parts, up: now, depth: now.depth + 1, loop: now.loop, weight: now.weight, start: p}
      parts += 1
      if b == wasm.LOOP {
        loop = {id: now.id, start: p, stop: 0, used: []}
        if now.loop == nil {
          now.loop = loop
        }
        if now.weight < 1000000000 {
          now.weight = 8 * now.weight
        }
      } else if b == wasm.IF {
        now.weight = shift_right(now.weight, 1)
      }
    } else if b == wasm.ELSE or b == wasm.CATCH {
      f = frames[len(frames)]
      f.info.els = p
      if not dead {
        f.reached = true
        if f.typed {
          used(pop(stack), p)
        }
      }
      cut(stack, f.height)
      now = {
        id: parts, up: f.part, depth: f.part.depth + 1, loop: f.part.loop,
        weight: shift_right(f.part.weight, 1), start: p
      }
      parts += 1
      dead = false
      if b == wasm.CATCH {
        # What was thrown.
        push(stack, nil)
        push(s.catches, p)
        now.weight = 1
        calls = 1
      }
    } else if b == wasm.END {
      f = pop(frames)
      f.info.end = p
      if not dead and f.typed {
        used(pop(stack), p)
      }
      cut(stack, f.height)
      if f.op == wasm.LOOP {
        leave_loop(loop, f.loop, p)
      } else if f.reached or (f.op == wasm.IF and f.info.els == 0) {
        dead = false
      }
      if f.op == wasm.TRY {
        tries -= 1
      }
      loop = f.loop
      now = f.part
      f.info.after = not dead
      if f.typed {
        push(stack, nil)
      }
    } else if b == wasm.BR or b == wasm.BR_IF {
      if b == wasm.BR_IF {
        used(pop(stack), p)
      }
      f = frames[len(frames) - a]
      f.reached = true
      if f.typed and f.op != wasm.LOOP {
        used(stack[len(stack)], p)
      }
      if b == wasm.BR {
        dead = true
        skipping = 0
      }
    } else if b == wasm.RETURN or b == wasm.THROW {
      used(pop(stack), p)
      dead = true
      skipping = 0
    } else if b == wasm.UNREACHABLE {
      dead = true
      skipping = 0
    } else if b == RARE {
      now = {id: parts, up: now, depth: now.depth + 1, loop: now.loop, weight: 0, start: p}
      parts += 1
    } else {
      if b == wasm.CLZ or TAKES[b + 1] > 0 or LEAVES[b + 1] {
        repeat TAKES[b + 1] {
          used(pop(stack), p)
        }
        if LEAVES[b + 1] {
          push(stack, nil)
        }
        if b >= ADD_OR_LEAVE and b <= MUL_OR_LEAVE {
          frames[len(frames) - a].reached = true
        }
      } else {
        fail(s, "it uses the instruction " + b)
      }
    }
    push(args, a)
    push(s.notes, nil)
    push(s.calls, s.calls[p] + calls)
    push(s.cost, s.cost[p] + calls * now.weight)
    if len(stack) > s.deepest {
      s.deepest = len(stack)
    }
  }
  # generate looks at the next two instructions.
  s.size = len(ops)
  repeat 2 {
    push(ops, wasm.UNREACHABLE)
    push(args, 0)
  }
  # A variable that may be read where no value was given to it on the way
  # needs its place in a larger part: in a loop its value may be from the
  # round before.
  for x in s.vars {
    if x.first != nil and not (x.clean and x.meet.id == x.place.id) {
      loop = x.meet.loop
      if loop != nil {
        if loop.start < x.first {
          x.first = loop.start
        }
        if loop.stop > x.last {
          x.last = loop.stop
        }
      } else {
        part = x.place
        while part.id != x.meet.id and part.up.id != x.meet.id {
          part = part.up
        }
        if part.start < x.first {
          x.first = part.start
        }
      }
      if fr.module.raw {
        # There it is 0 before it gets a value.
        x.first = 0
        x.zero = true
      }
    }
  }
  # Who throws something does not leave the registers as they were.
  for p in s.catches {
    for x in s.vars {
      if x.first != nil and x.first < p and x.last > p {
        x.stays = true
      }
    }
  }
}

fn cut(items, n) {
  while len(items) > n {
    pop(items)
  }
}

# The program needs these variables up to p.
fn used(vars, p) {
  if vars != nil and vars != 0 {
    for x in vars {
      x.last = p
    }
  }
}

# The program reads the variable x here, or gives it a value.
fn note(x, p, part, loop, writing) {
  if x.first == nil {
    x.first = p
    x.place = part
    x.meet = part
    x.clean = writing
  } else if x.meet.id != part.id {
    x.meet = common(x.meet, part)
  }
  x.last = p
  x.weight += part.weight
  if writing {
    x.set_at = p
  }
  if loop != nil and x.seen != loop.id {
    x.seen = loop.id
    push(loop.used, x)
  }
}

# The innermost part that both parts are in.
fn common(a, b) {
  while a.depth > b.depth {
    a = a.up
  }
  while b.depth > a.depth {
    b = b.up
  }
  while a.id != b.id {
    a = a.up
    b = b.up
  }
  return a
}

# A variable that had a value before the loop and is used in it is needed
# until the loop ends: the next round may use it again.
fn leave_loop(loop, outer, p) {
  loop.stop = p
  for x in loop.used {
    if x.first < loop.start {
      x.last = p
    }
    if outer != nil and x.seen != outer.id {
      x.seen = outer.id
      push(outer.used, x)
    }
  }
}

# ---------------------------------------------------------------- registers for the variables

fn give_registers(s) {
  live = []
  with_point = []
  for x in s.vars {
    if x.first != nil and x.last > 0 {
      if x.kind == nil {
        push(live, x)
      } else {
        push(with_point, x)
      }
    }
  }
  # The variable that has each register now, and the registers to save.
  owners = []
  taken = []
  repeat 16 {
    push(owners, nil)
    push(taken, false)
  }
  for x in sorted(live, x => x.first) {
    if x.stays {
      continue
    }
    calls = s.cost[x.last] - s.cost[x.first + 1]
    like = nil
    if x.param and x.n < len(ARGS) {
      like = ARGS[x.n + 1]
    } else if x.like != nil {
      like = x.like.reg
    }
    # What it costs to keep it in its slot, and in each free register.
    best = nil
    least = x.weight
    full = true
    for i, r in FOR_VARS {
      if owners[r + 1] == nil or owners[r + 1].last <= x.first {
        full = false
        price = 0
        if i <= CHANGED {
          price = 2 * calls
        } else if not taken[r + 1] {
          price = 2 * ONCE
        }
        if r == like {
          price -= 1
        }
        if price < least {
          least = price
          best = r
        }
      }
    }
    if full {
      # Take the register of the variable that is used least, if that is
      # less than this one.
      for i, r in FOR_VARS {
        price = owners[r + 1].weight
        if i <= CHANGED {
          price += 2 * calls
        }
        if price < least {
          least = price
          best = r
        }
      }
      if best != nil {
        owners[best + 1].reg = nil
      }
    }
    if best != nil {
      x.reg = best
      owners[best + 1] = x
      taken[best + 1] = true
    }
  }
  # Who has the registers that calls change, in order.
  s.changed = []
  repeat CHANGED {
    push(s.changed, {vars: [], i: 1})
  }
  for x in sorted(live, x => x.first) {
    if x.reg == nil {
      x.slot = s.slots
      s.slots += 1
    } else if x.reg >= 8 and x.reg < 8 + CHANGED {
      if s.calls[x.last] > s.calls[x.first + 1] {
        x.slot = s.slots
        s.slots += 1
        push(s.changed[x.reg - 7].vars, x)
      }
    }
  }
  for i, r in FOR_VARS {
    if i > CHANGED and (taken[r + 1] or len(s.catches) > 0) {
      push(s.saved, r)
    }
  }
  give_float_registers(s, with_point)
  s.lower = s.most_out + s.slots + s.deepest
  s.words = s.lower
  if s.floats {
    s.words += s.wide * s.deepest
  }
  s.records = s.words
  s.words += RECORD * s.most_tries
}

# The same for numbers with a point. A variable that is needed after a call
# stays in its slot, because calls change all of these registers.
fn give_float_registers(s, live) {
  if not s.floats {
    return nil
  }
  # Two are for values in between, or one where an instruction can put its
  # result in a third register.
  n = 14
  if s.lanes == 4 {
    n = 15
  } else if s.lanes == 8 {
    n = 30
  }
  last = []
  repeat n {
    push(last, nil)
  }
  repeat 32 {
    push(s.owners, {vars: [], i: 1})
    push(s.float_busy, false)
  }
  for x in sorted(live, x => x.first) {
    if s.calls[x.last] == s.calls[x.first + 1] and not x.stays {
      best = nil
      for i, y in last {
        if y == nil or y.last <= x.first {
          best = i
          break
        }
      }
      if best == nil {
        # The one that is used least goes to its slot.
        least = x.weight
        for i, y in last {
          if y.weight < least {
            least = y.weight
            best = i
          }
        }
        if best != nil {
          give_slot(s, last[best])
        }
      }
      if best != nil {
        x.reg = best - 1
        last[best] = x
      }
    }
    if x.reg == nil {
      give_slot(s, x)
    }
  }
  for x in sorted(live, x => x.first) {
    if x.reg != nil {
      push(s.owners[x.reg + 1].vars, x)
    }
  }
}

fn give_slot(s, x) {
  x.reg = nil
  x.slot = s.slots
  s.slots += 1
  if x.kind == ALL {
    s.slots += s.lanes - 1
  }
}

# The slot of a variable, and slot n of those for values in between.
fn slot_of(s, x) {
  return x64.place(x64.RSP, -1, 0, 8 * (s.most_out + x.slot))
}

fn slot_at(s, n) {
  return x64.place(x64.RSP, -1, 0, 8 * (s.most_out + s.slots + n))
}

# The same for numbers with a point.
fn float_slot(s, n) {
  return x64.place(x64.RSP, -1, 0, 8 * (s.lower + s.wide * n))
}

# ---------------------------------------------------------------- where values are

fn is_free_kind(r) {
  return r < 3 or r == 6 or r == 7 or r == 11
}

# A register for a value in between. `plain`: not one of rax, rcx and rdx.
fn take_reg(s) {
  for r in FOR_VALUES {
    if not s.busy[r + 1] {
      s.busy[r + 1] = true
      return r
    }
  }
  # All are in use: the value furthest down goes to its slot.
  i = s.frames[len(s.frames)].base + 1
  while i <= len(s.stack) {
    if own_of(s.stack[i]) >= 0 {
      put_away(s, i)
      return take_reg(s)
    }
    i += 1
  }
  fail(s, "it needs too many registers")
}

# The same, but not one of rax, rcx and rdx; -1 if none is free.
fn take_plain(s) {
  for i, r in FOR_VALUES {
    if i > SPECIAL and not s.busy[r + 1] {
      s.busy[r + 1] = true
      return r
    }
  }
  return -1
}

# A register that only this value uses, or -1.
fn own_of(e) {
  if e.k == REG and is_free_kind(e.r) {
    return e.r
  }
  if e.k == SUM {
    if e.base >= 0 and is_free_kind(e.base) {
      return e.base
    }
    if e.index >= 0 and is_free_kind(e.index) {
      return e.index
    }
  }
  return -1
}

# The value number i goes to its slot.
fn put_away(s, i) {
  e = s.stack[i]
  r = in_reg(s, e)
  x64.store(s.code, slot_at(s, i - 1), r)
  release(s, r)
  s.stack[i] = {k: SLOT, n: i - 1}
}

fn release(s, r) {
  if is_free_kind(r) {
    s.busy[r + 1] = false
  }
}

# The value is not needed any more.
fn let_go(s, e) {
  if e.k == REG {
    release(s, e.r)
  } else if e.k == SUM {
    if e.base >= 0 {
      release(s, e.base)
    }
    if e.index >= 0 {
      release(s, e.index)
    }
  } else if e.k == FLOAT {
    s.float_busy[e.r + 1] = false
  }
}

# Notes again which registers the values use.
fn count_busy(s) {
  for r in FOR_VALUES {
    s.busy[r + 1] = false
  }
  if s.floats {
    for i in 1..32 {
      s.float_busy[i] = false
    }
  }
  for e in s.stack {
    if e.k == REG {
      s.busy[e.r + 1] = true
    } else if e.k == FLOAT {
      s.float_busy[e.r + 1] = true
    } else if e.k == SUM {
      if e.base >= 0 {
        s.busy[e.base + 1] = true
      }
      if e.index >= 0 {
        s.busy[e.index + 1] = true
      }
    }
  }
}

# Puts a value into a register. This leaves the outcome of a comparison as
# it is.
fn put(s, e, r) {
  out = s.code
  k = e.k
  if k == NUMBER {
    x64.move_number(out, r, e.v)
  } else if k == REG {
    x64.move(out, r, e.r)
  } else if k == VAR {
    if e.x.reg == nil {
      x64.load(out, r, slot_of(s, e.x))
    } else {
      x64.move(out, r, e.x.reg)
    }
  } else if k == SUM {
    if e.index < 0 and e.disp == 0 {
      x64.move(out, r, e.base)
    } else if e.base < 0 and e.scale == 1 {
      # x + x is shorter than 2 * x.
      x64.address(out, r, x64.place(e.index, e.index, 0, e.disp))
    } else {
      x64.address(out, r, e)
    }
  } else if k == SLOT {
    x64.load(out, r, slot_at(s, e.n))
  } else if k == FLAGS {
    x64.truth(out, e.cc, r)
  } else {
    # The two ways of a condition meet again.
    meet = new_label(s)
    bind(s, e.yes)
    x64.move_number(out, r, 1)
    jump(s, meet)
    bind(s, e.no)
    x64.move_number(out, r, 0)
    bind(s, meet)
  }
}

# A register that has the value. It may be a variable's: only to be read.
fn in_reg(s, e) {
  if e.k == REG {
    return e.r
  }
  if e.k == VAR and e.x.reg != nil {
    return e.x.reg
  }
  return own_reg(s, e)
}

# A register that has the value and that nothing else needs.
fn own_reg(s, e) {
  r = own_of(e)
  if r < 0 {
    r = take_reg(s)
    put(s, e, r)
  } else if e.k == SUM {
    put(s, e, r)
    if e.base != r and e.base >= 0 {
      release(s, e.base)
    }
    if e.index != r and e.index >= 0 {
      release(s, e.index)
    }
  }
  return r
}

# Whether a value is in memory, and where.
fn in_memory(e) {
  return e.k == SLOT or (e.k == VAR and e.x.reg == nil)
}

fn memory_of(s, e) {
  if e.k == SLOT {
    return slot_at(s, e.n)
  }
  return slot_of(s, e.x)
}

fn is_known(e) {
  return e.k == NUMBER and x64.fits32(e.v)
}

# Whether a value is in the register r, or is worked out from it.
fn uses(e, r) {
  if e.k == REG {
    return e.r == r
  }
  if e.k == VAR {
    return e.x.reg == r
  }
  return e.k == SUM and (e.base == r or e.index == r)
}

# Makes sure that nothing on the stack uses the register r, one of rax, rcx
# and rdx.
fn make_free(s, r) {
  if s.busy[r + 1] {
    i = s.frames[len(s.frames)].base + 1
    while i <= len(s.stack) {
      e = s.stack[i]
      if uses(e, r) {
        q = take_plain(s)
        if q < 0 {
          put_away(s, i)
        } else {
          put(s, e, q)
          let_go(s, e)
          s.stack[i] = {k: REG, r: q}
        }
      }
      i += 1
    }
  }
}

# The register of the variable that gets the next value, if it can be worked
# out right there; otherwise nil.
fn wanted(s) {
  b = s.ops[s.p + 1]
  if b != wasm.LOCAL_SET and b != wasm.LOCAL_TEE {
    return nil
  }
  x = s.vars[s.args[s.p + 1] + 1]
  if x.reg == nil or waiting_for(s, x) {
    return nil
  }
  return x.reg
}

# Whether a value on the stack is still to be read from x.
fn waiting_for(s, x) {
  for e in s.stack {
    if reads(e, x) {
      return true
    }
  }
  return false
}

fn reads(e, x) {
  if e.k == VAR or e.k == FLOAT_VAR {
    return e.x.n == x.n
  }
  if e.k == SUM {
    for v in e.vars {
      if v.n == x.n {
        return true
      }
    }
  }
  return false
}

# Reads the values that are still to be read from x, before it changes.
fn read_now(s, x) {
  i = 1
  while i <= len(s.stack) {
    e = s.stack[i]
    if reads(e, x) {
      if e.k == FLOAT_VAR {
        s.stack[i] = own_float(s, e)
      } else {
        s.stack[i] = {k: REG, r: own_reg(s, e)}
      }
    }
    i += 1
  }
}

# The place in the program's memory at the address e + offset. e must be in
# registers (see reachable).
fn place_at(s, e, offset) {
  offset += s.layout.memory
  if e.k == NUMBER {
    return x64.place(-1, -1, 0, e.v + offset)
  }
  if e.k == VAR {
    return x64.place(e.x.reg, -1, 0, offset)
  }
  if e.k == REG {
    return x64.place(e.r, -1, 0, offset)
  }
  return x64.place(e.base, e.index, e.scale, e.disp + offset)
}

fn reachable(s, e) {
  if e.k == NUMBER and x64.fits32(e.v + 2 * s.layout.memory) {
    return e
  }
  if e.k == REG or (e.k == VAR and e.x.reg != nil) {
    return e
  }
  if e.k == SUM and x64.fits32(e.disp + 2 * s.layout.memory) {
    return e
  }
  return {k: REG, r: own_reg(s, e)}
}

# ---------------------------------------------------------------- labels and jumps

# A place in the code that jumps go to: the number of the part, how many
# bytes of it come before, and how many jumps (which are not in those bytes).
fn new_label(s) {
  s.labels += 1
  return {id: s.labels, part: 0, at: 0, after: 0}
}

fn bind(s, label) {
  part = s.out
  label.part = part.id
  label.at = len(part.code)
  label.after = len(part.jumps)
  if label.after > 0 {
    j = part.jumps[label.after]
    if j.at == label.at {
      j.met = true
    }
  }
}

# cc is the condition, or -1 for always. `met` is whether a label is right
# after the jump, `size` how many bytes it has in the end. ADDRESS is no
# jump: it puts the label's address into rax.
let ADDRESS = -2

fn add_jump(s, cc, label) {
  size = 2
  if cc == ADDRESS {
    size = 7
  }
  push(s.out.jumps, {at: len(s.code), cc: cc, label: label, met: false, size: size, start: 0})
}

fn jump(s, label) {
  add_jump(s, -1, label)
  s.dead = true
}

# Goes to `yes` if the condition holds and to `no` otherwise. `next` is the
# one of them that comes right after this, or nil.
fn branch(s, e, yes, no, next) {
  if e.k == WAYS {
    # That is where it went already.
    return nil
  }
  if e.k == NUMBER {
    if e.v != 0 {
      go(s, yes, next)
    } else {
      go(s, no, next)
    }
    return nil
  }
  cc = condition_of(s, e)
  if next != nil and next.id == yes.id {
    add_jump(s, x64.opposite(cc), no)
  } else {
    add_jump(s, cc, yes)
    go(s, no, next)
  }
}

fn go(s, label, next) {
  if next == nil or next.id != label.id {
    jump(s, label)
  }
}

# The condition under which a 32-bit value is not 0.
fn condition_of(s, e) {
  if e.k == FLAGS {
    return e.cc
  }
  if in_memory(e) {
    x64.arith_place_number(s.code, false, x64.CMP, memory_of(s, e), 0)
  } else {
    r = in_reg(s, e)
    x64.check(s.code, false, r, r)
    release(s, r)
  }
  return x64.NOT_EQUAL
}

# Where a condition goes that a block works out, when what comes after the
# block only wants to know where to go: {yes, no, next}; otherwise nil.
fn ways_after(s, stop) {
  p = stop + 1
  turned = false
  while s.ops[p] == wasm.I32_EQZ {
    turned = not turned
    p += 1
  }
  b = s.ops[p]
  f = s.frames[len(s.frames)]
  w = nil
  if b == wasm.IF {
    w = ways_of_if(s, p)
  } else if b == wasm.BR_IF {
    f = s.frames[len(s.frames) - s.args[p]]
    no = new_label(s)
    w = {yes: f.label, no: no, next: no, direct: true}
    if left_try(s, len(s.frames) - s.args[p]) != nil {
      w.yes = new_label(s)
      w.direct = false
    } else if f.op != wasm.LOOP and f.typed {
      # It takes a value with it.
      e = s.stack[len(s.stack)]
      if f.ways != nil and e.k == NUMBER {
        w.yes = way(f.ways, e.v)
      } else {
        w.yes = new_label(s)
        w.direct = false
      }
    }
    s.notes[p] = w
  } else if (b == wasm.END or b == wasm.ELSE) and f.ways != nil {
    w = {yes: f.ways.yes, no: f.ways.no, next: nil}
    if b == wasm.END and f.back == nil {
      w.next = f.ways.next
    }
  } else if b == wasm.BR {
    f = s.frames[len(s.frames) - s.args[p]]
    if f.ways != nil {
      w = {yes: f.ways.yes, no: f.ways.no, next: nil}
    }
  }
  if w != nil and turned {
    return {yes: w.no, no: w.yes, next: w.next}
  }
  return w
}

# Where a block goes when its result is n.
fn way(ways, n) {
  if n != 0 {
    return ways.yes
  }
  return ways.no
}

# The same for the if at p. A branch that does nothing but leave a known
# condition is left out: the program goes where that leads.
fn ways_of_if(s, p) {
  w = s.notes[p]
  if w != nil {
    return w
  }
  info = s.args[p]
  f = new_frame(s, wasm.IF, info)
  if info.type == wasm.I32 {
    f.ways = ways_after(s, info.end)
  }
  yes = new_label(s)
  w = {yes: yes, no: f.label, next: yes, frame: f, skip_then: false, skip_els: false}
  if info.els != 0 {
    w.no = new_label(s)
  }
  if f.ways != nil {
    if s.ops[p + 1] == wasm.I32_CONST and info.els == p + 2 {
      w.skip_then = true
      w.yes = way(f.ways, s.args[p + 1])
      w.next = w.no
    }
    if s.ops[info.els + 1] == wasm.I32_CONST and info.end == info.els + 2 {
      w.skip_els = true
      w.no = way(f.ways, s.args[info.els + 1])
    }
  }
  f.choice = w
  s.notes[p] = w
  return w
}

# ---------------------------------------------------------------- the machine code

fn new_frame(s, opcode, info) {
  return {
    op: opcode, info: info, typed: info.type != wasm.NOTHING, base: 0,
    # Where jumps to this block go: to its end, or to the start of a loop.
    label: new_label(s),
    # For a condition: where the program goes with each result.
    ways: nil,
    # When the rest of the block is in the part for what seldom runs, the
    # part where the code after the block goes on.
    back: nil,
    # For an if: what ways_of_if says.
    choice: nil,
    # For a block that catches: where its record is, where the program goes
    # when it catches something, and whether this is before that.
    record: nil, handler: nil, active: false
  }
}

fn generate(s) {
  repeat 16 {
    push(s.busy, false)
  }
  enter(s)
  push(s.frames, new_frame(s, wasm.BLOCK, s.whole))
  s.p = 1
  while s.p <= s.size {
    step(s, s.ops[s.p], s.args[s.p])
    s.p += 1
  }
  if s.whole.after {
    go_back(s)
  }
}

fn go_to(s, part) {
  s.out = part
  s.code = part.code
}

# The start of a function: room on the stack, and the arguments where their
# variables are.
fn enter(s) {
  out = s.code
  for r in s.saved {
    x64.save(out, r)
  }
  if s.words > 0 {
    x64.arith_number(out, true, x64.SUB, x64.RSP, 8 * s.words)
  }
  moves = []
  for i in 1..s.fr.nparams {
    x = s.vars[i]
    if x.last > 0 and i <= len(ARGS) {
      if x.reg == nil {
        x64.store(out, slot_of(s, x), ARGS[i])
      } else {
        push(moves, {into: x.reg, e: {k: REG, r: ARGS[i]}})
      }
    }
  }
  arrange(s, moves)
  above = s.words + len(s.saved) + 1
  for i in len(ARGS) + 1..s.fr.nparams {
    x = s.vars[i]
    if x.last > 0 {
      from = x64.place(x64.RSP, -1, 0, 8 * (above + i - len(ARGS) - 1))
      if x.reg == nil {
        x64.load(out, x64.RAX, from)
        x64.store(out, slot_of(s, x), x64.RAX)
      } else {
        x64.load(out, x.reg, from)
      }
    }
  }
  for x in s.vars {
    if x.zero and not x.param {
      if x.reg == nil {
        x64.store_number(out, slot_of(s, x), 0)
        if x.kind == ALL {
          fail(s, "it reads a vector that has no value yet")
        }
      } else if x.kind != nil {
        x64.float_zero(out, s.lanes, x.reg)
      } else {
        x64.arith(out, false, x64.XOR, x.reg, x.reg)
      }
    }
  }
}

# The end: the result is in rax.
fn go_back(s) {
  out = s.code
  if s.floats and s.lanes > 2 {
    x64.float_leave(out)
  }
  if s.words > 0 {
    x64.arith_number(out, true, x64.ADD, x64.RSP, 8 * s.words)
  }
  i = len(s.saved)
  while i >= 1 {
    x64.restore(out, s.saved[i])
    i -= 1
  }
  x64.back(out)
}

# Puts values into registers, all at the same time: `moves` is a list of
# {into, e}.
fn arrange(s, moves) {
  while len(moves) > 0 {
    rest = []
    for m in moves {
      wait = false
      for o in moves {
        if o.into != m.into and uses(o.e, m.into) {
          wait = true
        }
      }
      if wait {
        push(rest, m)
      } else {
        put(s, m.e, m.into)
      }
    }
    if len(rest) == len(moves) {
      exchange(s, moves)
    }
    moves = rest
  }
}

# Every register is needed by another move: two of them change places.
fn exchange(s, moves) {
  for m in moves {
    for o in moves {
      if o.into != m.into and uses(m.e, o.into) {
        x64.swap(s.code, m.into, o.into)
        for k in moves {
          k.e = exchanged(k.e, m.into, o.into)
        }
        return nil
      }
    }
  }
}

fn exchanged(e, a, b) {
  if e.k == REG {
    return {k: REG, r: other_of(e.r, a, b)}
  }
  if e.k == VAR and e.x.reg != nil {
    return {k: REG, r: other_of(e.x.reg, a, b)}
  }

  if e.k == SUM {
    return new_sum(other_of(e.base, a, b), other_of(e.index, a, b), e.scale, e.disp, e.vars)
  }
  return e
}

fn other_of(r, a, b) {
  if r == a {
    return b
  }
  if r == b {
    return a
  }
  return r
}

# One instruction.
fn step(s, b, a) {
  stack = s.stack
  if b == wasm.LOCAL_GET {
    push(stack, s.vars[a + 1].entry)
  } else if b == wasm.CONST or b == wasm.I32_CONST {
    push(stack, number(a))
  } else if b == wasm.LOCAL_SET {
    set_var(s, s.vars[a + 1], pop(stack), false)
  } else if b == wasm.LOCAL_TEE {
    set_var(s, s.vars[a + 1], pop(stack), true)
  } else if b == wasm.WRAP {
    # An address or a condition stays what it is.
    return nil
  } else if b == wasm.CALL {
    call(s, a)
  } else if b == wasm.ADD {
    y = pop(stack)
    x = pop(stack)
    push(stack, sum(s, x, y))
  } else if b == wasm.SUB {
    y = pop(stack)
    x = pop(stack)
    if y.k == NUMBER {
      push(stack, sum(s, x, number(wrapped(-y.v))))
    } else {
      push(stack, calculate(s, x64.SUB, x, y))
    }
  } else if b >= wasm.AND and b <= wasm.XOR {
    y = pop(stack)
    x = pop(stack)
    push(stack, bits(s, b, x, y))
  } else if b >= wasm.SHL and b <= wasm.ROTR {
    y = pop(stack)
    x = pop(stack)
    if y.k == NUMBER {
      push(stack, shifted(s, b, x, bit_and(y.v, 63)))
    } else {
      push(stack, shifted_by(s, b, x, y))
    }
  } else if b == wasm.MUL {
    y = pop(stack)
    x = pop(stack)
    push(stack, product(s, x, y))
  } else if b >= wasm.DIV and b <= wasm.REM_U {
    division(s, b)
  } else if b >= wasm.EQ and b <= wasm.GE_U {
    y = pop(stack)
    x = pop(stack)
    compare(s, CONDITIONS[b - wasm.EQ + 1], x, y)
  } else if b == wasm.EQZ {
    compare(s, x64.EQUAL, pop(stack), number(0))
  } else if b == wasm.I32_EQZ {
    turn_round(s)
  } else if b == wasm.I32_AND {
    lowest_bits(s)
  } else if b == wasm.EXTEND_U {
    e = pop(stack)
    if e.k == FLAGS {
      e = {k: REG, r: own_reg(s, e)}
    }
    push(stack, e)
  } else if b >= wasm.EXTEND8 and b <= wasm.EXTEND32 {
    with_sign(s, b)
  } else if (b > 255 or b == wasm.LOAD_FLOAT or b == wasm.STORE_FLOAT or b == FUSED
    or b == wasm.LOAD_SINGLE or b == wasm.STORE_SINGLE
    or b >= wasm.F64_EQ and b <= wasm.F64_GE or b >= wasm.F64_SQRT and b <= wasm.BITS_F64
    and b != wasm.EXTEND) {
    float_step(s, b, a)
  } else if b >= wasm.I32_LOAD and b < wasm.I32_STORE {
    load(s, b, a)
  } else if b >= wasm.I32_STORE and b <= wasm.STORE32 {
    store(s, b, a)
  } else if b == wasm.GLOBAL_GET {
    r = result_reg(s)
    x64.load(s.code, r, x64.place(-1, -1, 0, s.layout.globals + 8 * a))
    push(stack, {k: REG, r: r})
  } else if b == wasm.GLOBAL_SET {
    e = pop(stack)
    place = x64.place(-1, -1, 0, s.layout.globals + 8 * a)
    if is_known(e) {
      x64.store_number(s.code, place, e.v)
    } else {
      r = in_reg(s, e)
      x64.store(s.code, place, r)
      release(s, r)
    }
  } else if b == wasm.BLOCK or b == wasm.LOOP {
    ways = nil
    if a.type == wasm.I32 {
      ways = ways_after(s, a.end)
    }
    settle(s, a.end)
    f = new_frame(s, b, a)
    f.ways = ways
    f.base = len(stack)
    push(s.frames, f)
    if b == wasm.LOOP {
      bind(s, f.label)
    }
  } else if b == wasm.IF {
    start_if(s, a)
  } else if b == wasm.TRY {
    start_try(s, a)
  } else if b == wasm.CATCH {
    start_catch(s)
  } else if b == wasm.THROW {
    throw_value(s)
  } else if b == MARK {
    push(s.out.marks, {at: len(s.code), after: len(s.out.jumps), n: a})
  } else if b == wasm.ELSE {
    start_else(s)
  } else if b == wasm.END {
    end_block(s)
  } else if b == wasm.BR {
    f = s.frames[len(s.frames) - a]
    leave_try(s, left_try(s, len(s.frames) - a))
    if f.op == wasm.LOOP or not f.typed {
      jump(s, f.label)
    } else {
      give_result(s, f, pop(stack), nil)
      if f.ways == nil {
        jump(s, f.label)
      }
    }
    s.dead = true
  } else if b == wasm.BR_IF {
    leave_if(s, a)
  } else if b == RARE {
    if s.frames[len(s.frames)].back == nil {
      seldom(s, new_label(s))
    }
  } else if b == wasm.DROP {
    let_go(s, pop(stack))
  } else if b == wasm.RETURN {
    e = pop(stack)
    put(s, e, x64.RAX)
    leave_try(s, left_try(s, 1))
    go_back(s)
    s.dead = true
  } else if b == wasm.UNREACHABLE {
    x64.never(s.code)
    s.dead = true
  } else if b == wasm.SELECT {
    choose(s)
  } else if b == wasm.CLZ {
    leading_zeros(s)
  } else if b >= ADD_OR_LEAVE and b <= MUL_OR_LEAVE {
    or_leave(s, b, a)
  } else if b == wasm.CALL_TABLE {
    call_value(s, a)
  } else if b == SYSTEM {
    system_call(s, a)
  } else if b == REAL {
    push(stack, sum(s, pop(stack), number(s.layout.memory)))
  } else if b == ON_FAULT {
    push(stack, number(s.layout.on_fault))
  } else if b == MOVE_BYTES or b == FILL_BYTES {
    many_bytes(s, b)
  } else if b == PROCESSOR {
    ask_processor(s)
  } else if b == SAVE_REGISTERS {
    save_registers(s)
  } else if b == RETURN_PLACE {
    r = result_reg(s)
    x64.address(s.code, r, x64.place(x64.RSP, -1, 0, 8 * (s.words + len(s.saved))))
    push(stack, {k: REG, r: r})
  } else if b == START_THREAD {
    start_thread(s)
  } else if b == TAKE_AND_ADD {
    take_and_add(s)
  } else if b == SWITCH_STACK {
    switch_stack(s)
  } else if b == FUNCTION_CODE {
    function_code(s)
  } else if b == KEPT_REGISTERS {
    back = before_call(s, 0)
    x64.move_number(s.code, x64.RCX, 0)
    x64.kept_registers(s.code)
    after_call(s, 0, back, true)
  } else {
    fail(s, "it uses the instruction " + b)
  }
}

fn number(n) {
  return {k: NUMBER, v: n}
}

# A number as 64 bits hold it.
fn wrapped(n) {
  if n >= -4611686018427387904 and n < 4611686018427387904 {
    return n
  }
  n = n mod 18446744073709551616
  if n >= 9223372036854775808 {
    n -= 18446744073709551616
  }
  return n
}

# A register for a result that nothing has to be put into first.
fn result_reg(s) {
  r = wanted(s)
  if r == nil {
    r = take_reg(s)
  }
  return r
}

# A register for a result that starts as the value x; y is what is needed
# after that, or nil.
fn start_reg(s, x, y) {
  r = wanted(s)
  if r == nil or (y != nil and uses(y, r)) {
    return own_reg(s, x)
  }
  put(s, x, r)
  let_go(s, x)
  return r
}

fn set_var(s, x, e, keep) {
  read_now(s, x)
  if x.last <= s.p {
    # Nothing reads it.
    let_go(s, e)
  } else if x.kind != nil {
    set_float(s, x, e)
  } else if x.reg != nil {
    put(s, e, x.reg)
    let_go(s, e)
  } else if is_known(e) {
    x64.store_number(s.code, slot_of(s, x), e.v)
  } else {
    r = in_reg(s, e)
    x64.store(s.code, slot_of(s, x), r)
    if keep {
      push(s.stack, {k: REG, r: r})
      return nil
    }
    release(s, r)
  }
  if keep {
    push(s.stack, x.entry)
  }
}

# ---------------------------------------------------------------- arithmetic

fn new_sum(base, index, scale, disp, vars) {
  return {k: SUM, base: base, index: index, scale: scale, disp: disp, vars: vars}
}

# The value as a sum: a register that has it, or what it is worked out from.
fn as_sum(s, e) {
  if e.k == SUM {
    return e
  }
  if e.k == VAR and e.x.reg != nil {
    return new_sum(e.x.reg, -1, 0, 0, e.x.only)
  }
  return new_sum(own_reg(s, e), -1, 0, 0, [])
}

# x + y, not added up yet if the processor can do it later.
fn sum(s, x, y) {
  if x.k == NUMBER {
    other = x
    x = y
    y = other
  }
  if y.k == NUMBER {
    if x.k == NUMBER {
      return number(wrapped(x.v + y.v))
    }
    if y.v == 0 {
      return x
    }
    if x64.fits32(y.v) {
      x = as_sum(s, x)
      if not x64.fits32(x.disp + y.v) {
        x = new_sum(own_reg(s, x), -1, 0, 0, [])
      }
      return new_sum(x.base, x.index, x.scale, x.disp + y.v, x.vars)
    }
  }
  x = with_one(s, as_sum(s, x))
  y = with_one(s, as_sum(s, y))
  if x.index >= 0 and y.index >= 0 or not x64.fits32(x.disp + y.disp) {
    y = new_sum(own_reg(s, y), -1, 0, 0, [])
    if not x64.fits32(x.disp + y.disp) {
      x = new_sum(own_reg(s, x), -1, 0, 0, [])
    }
  }
  if x.index >= 0 {
    other = x
    x = y
    y = other
  }
  vars = x.vars
  if len(y.vars) > 0 {
    vars = vars + y.vars
  }
  if y.index >= 0 {
    return new_sum(x.base, y.index, y.scale, x.disp + y.disp, vars)
  }
  return new_sum(x.base, y.base, 0, x.disp + y.disp, vars)
}

# The same sum with one register.
fn with_one(s, e) {
  if e.base >= 0 and e.index >= 0 {
    return new_sum(own_reg(s, e), -1, 0, 0, [])
  }
  return e
}

# x and y with an instruction like "sub" or "and".
fn calculate(s, operation, x, y) {
  if operation != x64.SUB and (x.k == NUMBER or (own_of(y) >= 0 and own_of(x) < 0)) {
    other = x
    x = y
    y = other
  }
  r = start_reg(s, x, y)
  if is_known(y) {
    x64.arith_number(s.code, true, operation, r, y.v)
  } else if in_memory(y) {
    x64.arith_at(s.code, true, operation, r, memory_of(s, y))
  } else {
    q = in_reg(s, y)
    x64.arith(s.code, true, operation, r, q)
    release(s, q)
  }
  return {k: REG, r: r}
}

fn bits(s, b, x, y) {
  if x.k == NUMBER {
    other = x
    x = y
    y = other
  }
  if y.k == NUMBER {
    if x.k == NUMBER {
      if b == wasm.AND {
        return number(bit_and(x.v, y.v))
      }
      if b == wasm.OR {
        return number(bit_or(x.v, y.v))
      }
      return number(bit_xor(x.v, y.v))
    }
    if y.v == 0 and b != wasm.AND {
      return x
    }
    if (b == wasm.OR and x.k == SUM and x.base < 0 and x.disp == 0
      and y.v > 0 and y.v < shift_left(1, x.scale)) {
      # Those bits are 0, so that it is the same as adding.
      return new_sum(-1, x.index, x.scale, y.v, x.vars)
    }
    if b == wasm.AND and y.v > 0 and y.v <= 4294967295 {
      # The upper half becomes 0 by itself.
      if y.v == 4294967295 {
        q = in_reg(s, x)
        release(s, q)
        r = result_reg(s)
        x64.move32(s.code, r, q)
        return {k: REG, r: r}
      }
      if y.v < 2147483648 {
        r = start_reg(s, x, nil)
        x64.arith_number(s.code, false, x64.AND, r, y.v)
        return {k: REG, r: r}
      }
    }
  }
  if b == wasm.AND {
    return calculate(s, x64.AND, x, y)
  }
  if b == wasm.OR {
    return calculate(s, x64.OR, x, y)
  }
  return calculate(s, x64.XOR, x, y)
}

# x with its bits moved n places.
fn shifted(s, b, x, n) {
  if n == 0 {
    return x
  }
  if x.k == NUMBER {
    if b == wasm.SHL {
      return number(wrapped(shift_left(x.v, n)))
    }
    if b == wasm.SHR {
      return number(shift_right(x.v, n))
    }
    if b == wasm.SHR_U {
      return number(shift_right(x.v mod 18446744073709551616, n))
    }
  }
  if b == wasm.SHL and n <= 3 {
    x = as_sum(s, x)
    disp = shift_left(x.disp, n)
    if x64.fits32(disp) {
      if x.index < 0 {
        return new_sum(-1, x.base, n, disp, x.vars)
      }
      if x.base < 0 and x.scale + n <= 3 {
        return new_sum(-1, x.index, x.scale + n, disp, x.vars)
      }
    }
  }
  r = start_reg(s, x, nil)
  x64.shift(s.code, SHIFTS[b - wasm.SHL + 1], r, n)
  return {k: REG, r: r}
}

# The same for a number of places that is not known: it goes to rcx.
fn shifted_by(s, b, x, y) {
  if not (y.k == REG and y.r == x64.RCX) {
    if uses(x, x64.RCX) {
      x = elsewhere(s, x, len(s.stack))
    }
    make_free(s, x64.RCX)
    put(s, y, x64.RCX)
    let_go(s, y)
    s.busy[x64.RCX + 1] = true
  }
  r = own_reg(s, x)
  x64.shift_by_rcx(s.code, SHIFTS[b - wasm.SHL + 1], r)
  release(s, x64.RCX)
  return {k: REG, r: r}
}

# The value in a register other than rax, rcx and rdx, or in slot n.
fn elsewhere(s, e, n) {
  if e.k == REG and e.r > x64.RDX {
    return e
  }
  q = take_plain(s)
  if q >= 0 {
    put(s, e, q)
    let_go(s, e)
    return {k: REG, r: q}
  }
  r = in_reg(s, e)
  x64.store(s.code, slot_at(s, n), r)
  release(s, r)
  return {k: SLOT, n: n}
}

fn product(s, x, y) {
  if x.k == NUMBER {
    other = x
    x = y
    y = other
  }
  if y.k == NUMBER {
    n = y.v
    if x.k == NUMBER {
      return number(wrapped(x.v * n))
    }
    if n == 0 {
      let_go(s, x)
      return y
    }
    if n > 0 and bit_and(n, n - 1) == 0 {
      k = 0
      while n > 1 {
        n = shift_right(n, 1)
        k += 1
      }
      return shifted(s, wasm.SHL, x, k)
    }
    if n == 3 or n == 5 or n == 9 {
      x = as_sum(s, x)
      if x.index < 0 and x.disp == 0 {
        return new_sum(x.base, x.base, shift_right(n, 1) - shift_right(n, 3), 0, x.vars)
      }
    }
    if x64.fits32(n) {
      q = in_reg(s, x)
      release(s, q)
      r = result_reg(s)
      x64.multiply_number(s.code, r, q, n)
      return {k: REG, r: r}
    }
  }
  r = start_reg(s, x, y)
  times(s, r, y)
  return {k: REG, r: r}
}

# The register r times y.
fn times(s, r, y) {
  if in_memory(y) {
    x64.multiply_at(s.code, r, memory_of(s, y))
  } else {
    q = in_reg(s, y)
    x64.multiply(s.code, r, q)
    release(s, q)
  }
}

# Arithmetic whose result may not fit: then the program goes to the end of
# a block around it.
fn or_leave(s, b, a) {
  y = pop(s.stack)
  x = pop(s.stack)
  if x.k == NUMBER and b != SUB_OR_LEAVE {
    other = x
    x = y
    y = other
  }
  out = s.code
  if b == MUL_OR_LEAVE and is_known(y) {
    q = in_reg(s, x)
    release(s, q)
    r = take_reg(s)
    x64.multiply_number(out, r, q, y.v)
  } else {
    r = own_reg(s, x)
    if b == MUL_OR_LEAVE {
      times(s, r, y)
    } else {
      operation = x64.ADD
      if b == SUB_OR_LEAVE {
        operation = x64.SUB
      }
      if is_known(y) {
        x64.arith_number(out, true, operation, r, y.v)
      } else if in_memory(y) {
        x64.arith_at(out, true, operation, r, memory_of(s, y))
      } else {
        q = in_reg(s, y)
        x64.arith(out, true, operation, r, q)
        release(s, q)
      }
    }
  }
  add_jump(s, x64.OVERFLOW, s.frames[len(s.frames) - a].label)
  push(s.stack, {k: REG, r: r})
}

# x / y and what is left. The processor divides rdx:rax and puts the result
# in rax and what is left in rdx.
fn division(s, b) {
  y = pop(s.stack)
  x = pop(s.stack)
  if y.k == NUMBER or y.k == SUM or own_of(y) >= 0 {
    y = elsewhere(s, y, len(s.stack) + 1)
  }

  make_free(s, x64.RAX)
  put(s, x, x64.RAX)
  let_go(s, x)
  s.busy[x64.RAX + 1] = true
  make_free(s, x64.RDX)
  s.busy[x64.RDX + 1] = true
  out = s.code
  operation = x64.DIV
  if b == wasm.DIV or b == wasm.REM {
    x64.sign_of_rax(out)
  } else {
    operation = x64.DIV_U
    x64.arith(out, false, x64.XOR, x64.RDX, x64.RDX)
  }
  if in_memory(y) {
    x64.one_at(out, operation, memory_of(s, y))
  } else {
    q = in_reg(s, y)
    x64.one(out, operation, q)
    release(s, q)
  }
  r = x64.RAX
  if b == wasm.REM or b == wasm.REM_U {
    r = x64.RDX
  }
  release(s, x64.RAX)
  release(s, x64.RDX)
  s.busy[r + 1] = true
  push(s.stack, {k: REG, r: r})
}

# The lowest 8, 16 or 32 bits as a number with a sign.
fn with_sign(s, b) {
  e = pop(s.stack)
  if e.k == NUMBER {
    half = 128
    if b == wasm.EXTEND16 {
      half = 32768
    } else if b == wasm.EXTEND32 {
      half = 2147483648
    }
    push(s.stack, number((e.v + half) mod (2 * half) - half))
    return nil
  }
  q = in_reg(s, e)
  release(s, q)
  r = result_reg(s)
  if b == wasm.EXTEND32 {
    x64.extend32(s.code, r, q)
  } else if b == wasm.EXTEND16 {
    x64.extend16(s.code, r, q)
  } else {
    x64.extend8(s.code, r, q)
  }
  push(s.stack, {k: REG, r: r})
}

# The number of zeros before the first 1 of a 64-bit number.
fn leading_zeros(s) {
  e = pop(s.stack)
  if e.k == NUMBER {
    e = {k: REG, r: own_reg(s, e)}
  }
  q = in_reg(s, e)
  r = take_reg(s)
  t = take_reg(s)
  x64.move_number(s.code, t, 127)
  x64.highest_bit(s.code, r, q)
  x64.move_if(s.code, x64.EQUAL, r, t)
  x64.arith_number(s.code, false, x64.XOR, r, 63)
  release(s, t)
  release(s, q)
  push(s.stack, {k: REG, r: r})
}

# ---------------------------------------------------------------- numbers with a point

# A register for one of them that is not a variable's now.
fn take_float(s) {
  r = 15
  if s.lanes == 8 {
    r = 31
  }
  while r >= 0 {
    if not s.float_busy[r + 1] and not has_owner(s, r) {
      s.float_busy[r + 1] = true
      return r
    }
    r -= 1
  }
  for i, e in s.stack {
    if e.k == FLOAT {
      put_float_away(s, i)
      return take_float(s)
    }
  }
  fail(s, "it needs too many registers for numbers with a point")
}

# Whether the register r belongs to a variable now.
fn has_owner(s, r) {
  g = s.owners[r + 1]
  while g.i <= len(g.vars) and g.vars[g.i].last < s.p {
    g.i += 1
  }
  return g.i <= len(g.vars) and g.vars[g.i].first <= s.p
}

fn put_float_away(s, i) {
  e = s.stack[i]
  r = float_reg(s, e)
  x64.float_store(s.code, s.lanes, e.all, float_slot(s, i - 1), r)
  s.float_busy[r + 1] = false
  s.stack[i] = {k: FLOAT_SLOT, n: i - 1, all: e.all}
}

# Where in memory a value is, or nil.
fn float_place(s, e) {
  if e.k == FLOAT_AT {
    return e.m
  }
  if e.k == FLOAT_SLOT {
    return float_slot(s, e.n)
  }
  if e.k == FLOAT_VAR and e.x.reg == nil {
    return slot_of(s, e.x)
  }
  return nil
}

# Puts a value into the register r.
fn put_float(s, e, r) {
  if e.k == FLOAT {
    x64.float_move(s.code, s.lanes, r, e.r)
  } else if e.k == FLOAT_VAR and e.x.reg != nil {
    x64.float_move(s.code, s.lanes, r, e.x.reg)
  } else {
    x64.float_load(s.code, s.lanes, e.all, r, float_place(s, e))
  }
}

# A register that has the value. It may be a variable's: only to be read.
fn float_reg(s, e) {
  if e.k == FLOAT {
    return e.r
  }
  if e.k == FLOAT_VAR and e.x.reg != nil {
    return e.x.reg
  }
  return own_float(s, e).r
}

# The value in a register that nothing else needs.
fn own_float(s, e) {
  if e.k == FLOAT {
    return e
  }
  r = take_float(s)
  put_float(s, e, r)
  return {k: FLOAT, r: r, all: e.all}
}

fn is_in_float(e, r) {
  return e.k == FLOAT and e.r == r or e.k == FLOAT_VAR and e.x.reg == r
}

# The register of the variable that gets the next value, or -1 (see
# wanted).
fn wanted_float(s) {
  b = s.ops[s.p + 1]
  if b == wasm.LOCAL_SET or b == wasm.LOCAL_TEE {
    x = s.vars[s.args[s.p + 1] + 1]
    if x.reg != nil and x.last > s.p + 1 and not waiting_for(s, x) and not s.float_busy[x.reg + 1] {
      return x.reg
    }
  }
  return -1
}

# A register for a result. What the instruction reads is let go before.
fn float_result(s) {
  r = wanted_float(s)
  if r < 0 {
    return take_float(s)
  }
  s.float_busy[r + 1] = true
  return r
}

fn push_float(s, r, all) {
  push(s.stack, {k: FLOAT, r: r, all: all})
}

fn set_float(s, x, e) {
  if x.reg == nil {
    r = float_reg(s, e)
    x64.float_store(s.code, s.lanes, x.kind == ALL, slot_of(s, x), r)
    s.float_busy[r + 1] = false
    return nil
  }
  if s.float_busy[x.reg + 1] and not is_in_float(e, x.reg) {
    # A value in between has the register: it moves.
    for i, o in s.stack {
      if is_in_float(o, x.reg) {
        r = take_float(s)
        put_float(s, o, r)
        s.stack[i] = {k: FLOAT, r: r, all: o.all}
      }
    }
  }
  put_float(s, e, x.reg)
  let_go(s, e)
  s.float_busy[x.reg + 1] = false
}

# x and y with an instruction like "add". `both`: x + y is y + x.
fn float_arith(s, code, both, x, y) {
  out = s.code
  all = x.all
  m = float_place(s, y)
  if both and (m == nil and float_place(s, x) != nil or y.k == FLOAT and x.k != FLOAT) {
    other = x
    x = y
    y = other
    m = float_place(s, y)
  }
  if s.lanes == 2 {
    # The result replaces x.
    r = -1
    if x.k != FLOAT {
      r = wanted_float(s)
      if r >= 0 and is_in_float(y, r) and not is_in_float(x, r) {
        r = -1
      }
    }
    if r >= 0 {
      put_float(s, x, r)
      s.float_busy[r + 1] = true
    } else {
      r = own_float(s, x).r
    }
    if m != nil and not all {
      x64.float_op_at(out, 2, all, code, r, r, m)
    } else {
      q = float_reg(s, y)
      x64.float_op(out, 2, all, code, r, r, q)
      if q != r {
        s.float_busy[q + 1] = false
      }
    }
    push_float(s, r, all)
    return nil
  }
  p = float_reg(s, x)
  if m != nil {
    s.float_busy[p + 1] = false
    r = float_result(s)
    x64.float_op_at(out, s.lanes, all, code, r, p, m)
  } else {
    q = float_reg(s, y)
    s.float_busy[p + 1] = false
    s.float_busy[q + 1] = false
    r = float_result(s)
    x64.float_op(out, s.lanes, all, code, r, p, q)
  }
  push_float(s, r, all)
}

# a * b + c, rounded once. The result replaces one of the three.
fn fused(s) {
  c = pop(s.stack)
  b = pop(s.stack)
  a = pop(s.stack)
  all = c.all
  more = 1
  if all {
    more = 0
  }
  if a.k == FLOAT_SLOT or a.k == FLOAT_AT {
    other = a
    a = b
    b = other
  }
  w = wanted_float(s)
  if c.k != FLOAT and not (w >= 0 and is_in_float(c, w)) {
    if b.k == FLOAT or w >= 0 and is_in_float(b, w) {
      other = a
      a = b
      b = other
    }
    if a.k == FLOAT or w >= 0 and is_in_float(a, w) {
      # a = b * a + c
      r = float_reg(s, a)
      fused_with(s, x64.FUSED_213 + more, r, b, c)
      return push_float(s, r, all)
    }
  }
  if c.k == FLOAT or w >= 0 and is_in_float(c, w) {
    r = float_reg(s, c)
  } else if w >= 0 and not is_in_float(a, w) and not is_in_float(b, w) {
    r = w
    put_float(s, c, r)
  } else {
    r = own_float(s, c).r
  }
  # c = a * b + c
  fused_with(s, x64.FUSED_231 + more, r, a, b)
  push_float(s, r, all)
}

fn fused_with(s, code, r, x, y) {
  p = float_reg(s, x)
  m = float_place(s, y)
  if m != nil {
    x64.float_op_at(s.code, s.lanes, x.all, code, r, p, m)
  } else {
    q = float_reg(s, y)
    x64.float_op(s.code, s.lanes, x.all, code, r, p, q)
    s.float_busy[q + 1] = false
  }
  s.float_busy[p + 1] = false
  s.float_busy[r + 1] = true
}

# The outcome of a comparison of two numbers with a point. Nothing holds if
# one of them is no number.
fn float_compare(s, b) {
  y = pop(s.stack)
  x = pop(s.stack)
  if b == wasm.F64_LT or b == wasm.F64_LE {
    other = x
    x = y
    y = other
  }
  p = float_reg(s, x)
  m = float_place(s, y)
  if m != nil {
    x64.float_compare_at(s.code, s.lanes, p, m)
  } else {
    q = float_reg(s, y)
    x64.float_compare(s.code, s.lanes, p, q)
    s.float_busy[q + 1] = false
  }
  s.float_busy[p + 1] = false
  if b == wasm.F64_LT or b == wasm.F64_GT {
    push_flags(s, x64.ABOVE)
  } else if b == wasm.F64_LE or b == wasm.F64_GE {
    push_flags(s, x64.NOT_BELOW)
  } else {
    # "Equal" also holds when they cannot be compared: a second condition
    # tells that.
    r = take_reg(s)
    q = take_reg(s)
    if b == wasm.F64_EQ {
      x64.truth(s.code, x64.COMPARED, r)
      x64.move_number(s.code, q, 0)
    } else {
      x64.truth(s.code, x64.NOT_COMPARED, r)
      x64.move_number(s.code, q, 1)
    }
    x64.move_if(s.code, x64.NOT_EQUAL, r, q)
    release(s, q)
    push(s.stack, {k: REG, r: r})
  }
}

# All numbers of a vector are the same one.
fn spread(s) {
  e = pop(s.stack)
  m = float_place(s, e)
  if m != nil {
    r = float_result(s)
    x64.float_spread_at(s.code, s.lanes, r, m)
  } else {
    q = float_reg(s, e)
    let_go(s, e)
    r = float_result(s)
    x64.float_spread(s.code, s.lanes, r, q)
  }
  push_float(s, r, true)
}

# An instruction for numbers with a point.
fn float_step(s, b, a) {
  out = s.code
  stack = s.stack
  if b == wasm.LOAD_FLOAT or b == LOAD_VECTOR {
    e = pop(stack)
    if e.k == NUMBER and b == wasm.LOAD_FLOAT {
      # A constant of the program: it stays there.
      push(stack, {k: FLOAT_AT, m: place_at(s, e, a), all: false})
      return nil
    }
    e = reachable(s, e)
    m = place_at(s, e, a)
    let_go(s, e)
    if b == wasm.LOAD_FLOAT and s.ops[s.p + 1] == SPREAD {
      s.p += 1
      r = float_result(s)
      x64.float_spread_at(out, s.lanes, r, m)
      push_float(s, r, true)
    } else {
      r = float_result(s)
      x64.float_load(out, s.lanes, b == LOAD_VECTOR, r, m)
      push_float(s, r, b == LOAD_VECTOR)
    }
  } else if b == wasm.LOAD_SINGLE {
    e = reachable(s, pop(stack))
    m = place_at(s, e, a)
    let_go(s, e)
    r = float_result(s)
    x64.float_load_single(out, r, m)
    push_float(s, r, false)
  } else if b == wasm.STORE_SINGLE {
    y = pop(stack)
    r = float_reg(s, y)
    e = reachable(s, pop(stack))
    x64.float_store_single(out, place_at(s, e, a), r)
    let_go(s, e)
    s.float_busy[r + 1] = false
  } else if b == wasm.SINGLE or b == wasm.DOUBLE {
    if s.lanes != 2 {
      fail(s, "it uses numbers of 32 bits next to vectors")
    }
    q = float_reg(s, pop(stack))
    s.float_busy[q + 1] = false
    r = float_result(s)
    if b == wasm.SINGLE {
      x64.float_to_single(out, r, q)
    } else {
      x64.float_from_single(out, r, q)
    }
    push_float(s, r, false)
  } else if b == wasm.STORE_FLOAT or b == STORE_VECTOR {
    y = pop(stack)
    r = float_reg(s, y)
    e = reachable(s, pop(stack))
    x64.float_store(out, s.lanes, b == STORE_VECTOR, place_at(s, e, a), r)
    let_go(s, e)
    s.float_busy[r + 1] = false
  } else if b >= wasm.F64_ADD and b <= wasm.F64_DIV {
    y = pop(stack)
    x = pop(stack)
    if b == wasm.F64_ADD {
      float_arith(s, x64.F_ADD + x64.ONE, true, x, y)
    } else if b == wasm.F64_SUB {
      float_arith(s, x64.F_SUB + x64.ONE, false, x, y)
    } else if b == wasm.F64_MUL {
      float_arith(s, x64.F_MUL + x64.ONE, true, x, y)
    } else {
      float_arith(s, x64.F_DIV + x64.ONE, false, x, y)
    }
  } else if b == FUSED {
    fused(s)
  } else if b == SPREAD {
    spread(s)
  } else if has(FLOAT_OPS, str(b)) {
    known = FLOAT_OPS[str(b)]
    y = pop(stack)
    x = pop(stack)
    if known[3] {
      float_arith(s, known[1], known[2], y, x)
    } else {
      float_arith(s, known[1], known[2], x, y)
    }
  } else if b == wasm.F64_SQRT or b == VECTOR_ROOT {
    e = pop(stack)
    q = float_reg(s, e)
    let_go(s, {k: FLOAT, r: q})
    r = float_result(s)
    if b == VECTOR_ROOT {
      x64.float_op(out, s.lanes, true, x64.F_SQRT + x64.ALL, r, -1, q)
    } else {
      x64.float_op(out, s.lanes, false, x64.F_SQRT + x64.ONE, r, q, q)
    }
    push_float(s, r, b == VECTOR_ROOT)
  } else if b >= wasm.F64_EQ and b <= wasm.F64_GE {
    float_compare(s, b)
  } else if b == VECTOR_EQUAL or b == VECTOR_LESS {
    y = pop(stack)
    x = pop(stack)
    rule = 0
    if b == VECTOR_LESS {
      rule = 1
    }
    if s.lanes == 2 {
      p = own_float(s, x).r
      r = p
      q = float_reg(s, y)
    } else {
      p = float_reg(s, x)
      q = float_reg(s, y)
      s.float_busy[p + 1] = false
      s.float_busy[q + 1] = false
      r = float_result(s)
    }
    x64.float_test(out, s.lanes, rule, r, p, q)
    s.float_busy[q + 1] = false
    s.float_busy[r + 1] = true
    push_float(s, r, true)
  } else if b == SHIFT_LEFT_WHOLE or b == SHIFT_RIGHT_WHOLE {
    n = pop(stack)
    if n.k != NUMBER {
      fail(s, "it moves the bits of a vector by a number that is not known")
    }
    e = pop(stack)
    if s.lanes == 2 {
      q = own_float(s, e).r
      r = q
    } else {
      q = float_reg(s, e)
      s.float_busy[q + 1] = false
      r = float_result(s)
    }
    x64.float_shift(out, s.lanes, b == SHIFT_LEFT_WHOLE, r, q, n.v)
    push_float(s, r, true)
  } else if b == wasm.BITS_F64 {
    e = pop(stack)
    if in_memory(e) {
      r = float_result(s)
      x64.float_load(out, s.lanes, false, r, memory_of(s, e))
    } else {
      q = in_reg(s, e)
      release(s, q)
      r = float_result(s)
      x64.float_from_bits(out, s.lanes, r, q)
    }
    push_float(s, r, false)
  } else if b == wasm.F64_BITS {
    e = pop(stack)
    m = float_place(s, e)
    r = result_reg(s)
    if m != nil {
      x64.load(out, r, m)
    } else {
      x64.float_to_bits(out, s.lanes, r, float_reg(s, e))
      let_go(s, e)
    }
    push(stack, {k: REG, r: r})
  } else if b == wasm.CONVERT {
    e = pop(stack)
    if e.k == NUMBER and e.v == 0 {
      r = float_result(s)
      x64.float_zero(out, s.lanes, r)
    } else {
      q = in_reg(s, e)
      release(s, q)
      r = float_result(s)
      x64.float_from_whole(out, s.lanes, r, q)
    }
    push_float(s, r, false)
  } else if b == wasm.TRUNCATE {
    e = pop(stack)
    m = float_place(s, e)
    r = result_reg(s)
    if m != nil {
      x64.float_to_whole_at(out, s.lanes, r, m)
    } else {
      x64.float_to_whole(out, s.lanes, r, float_reg(s, e))
      let_go(s, e)
    }
    push(stack, {k: REG, r: r})
  } else {
    fail(s, "it uses the instruction " + b)
  }
}

# ---------------------------------------------------------------- comparisons

# Compares x with y: leaves 1 if the condition cc holds, or 0.
fn compare(s, cc, x, y) {
  if x.k == NUMBER {
    if y.k == NUMBER {
      push(s.stack, number(holds(cc, x.v, y.v)))
      return nil
    }
    other = x
    x = y
    y = other
    cc = x64.swapped(cc)
  }
  out = s.code
  if is_known(y) {
    if in_memory(x) {
      x64.arith_place_number(out, true, x64.CMP, memory_of(s, x), y.v)
    } else {
      r = in_reg(s, x)
      if y.v == 0 {
        x64.check(out, true, r, r)
      } else {
        x64.arith_number(out, true, x64.CMP, r, y.v)
      }
      release(s, r)
    }
  } else if in_memory(x) and not in_memory(y) {
    r = in_reg(s, y)
    x64.arith_to_place(out, true, x64.CMP, memory_of(s, x), r)
    release(s, r)
  } else {
    r = in_reg(s, x)
    if in_memory(y) {
      x64.arith_at(out, true, x64.CMP, r, memory_of(s, y))
    } else {
      q = in_reg(s, y)
      x64.arith(out, true, x64.CMP, r, q)
      release(s, q)
    }
    release(s, r)
  }
  push_flags(s, cc)
}

fn holds(cc, a, b) {
  if cc in [x64.BELOW, x64.NOT_BELOW, x64.ABOVE, x64.NOT_ABOVE] {
    a = a mod 18446744073709551616
    b = b mod 18446744073709551616
  }
  result = false
  if cc == x64.EQUAL {
    result = a == b
  } else if cc == x64.NOT_EQUAL {
    result = a != b
  } else if cc == x64.LESS or cc == x64.BELOW {
    result = a < b
  } else if cc == x64.GREATER or cc == x64.ABOVE {
    result = a > b
  } else if cc == x64.NOT_GREATER or cc == x64.NOT_ABOVE {
    result = a <= b
  } else {
    result = a >= b
  }
  if result {
    return 1
  }
  return 0
}

# The outcome of a comparison, as it is if the next instruction can use it.
fn push_flags(s, cc) {
  e = {k: FLAGS, cc: cc}
  if not USES_FLAGS[s.ops[s.p + 1] + 1] {
    r = result_reg(s)
    put(s, e, r)
    e = {k: REG, r: r}
  }
  push(s.stack, e)
}

# 1 becomes 0 and 0 becomes 1.
fn turn_round(s) {
  e = pop(s.stack)
  if e.k == WAYS {
    push(s.stack, {k: WAYS, yes: e.no, no: e.yes})
  } else if e.k == NUMBER {
    push(s.stack, number(1 - e.v))
  } else {
    push_flags(s, x64.opposite(condition_of(s, e)))
  }
}

# Whether one of a few of the lowest bits is 1 (32-bit "and" is only used
# for this).
fn lowest_bits(s) {
  y = pop(s.stack)
  x = pop(s.stack)
  if y.k != NUMBER or y.v < 1 or y.v > 127 {
    fail(s, "it uses more of a 32-bit number than its lowest bits")
  }
  if x.k == NUMBER {
    push(s.stack, number(bit_and(x.v, y.v)))
    return nil
  }
  if in_memory(x) {
    x64.check8_at(s.code, memory_of(s, x), y.v)
  } else {
    r = in_reg(s, x)
    x64.check8(s.code, r, y.v)
    release(s, r)
  }
  push_flags(s, x64.NOT_EQUAL)
}

# The first of two values if a condition holds, or else the second.
fn choose(s) {
  c = pop(s.stack)
  b = pop(s.stack)
  a = pop(s.stack)
  if c.k == NUMBER {
    if c.v != 0 {
      let_go(s, b)
      push(s.stack, a)
    } else {
      let_go(s, a)
      push(s.stack, b)
    }
    return nil
  }
  if a.k == NUMBER and b.k == NUMBER and x64.fits32(a.v) and x64.fits32(b.v) {
    # true and false are 4 and 2.
    if a.v - b.v == 2 and c.k == REG {
      # Conditions are 1 or 0.
      push(s.stack, new_sum(-1, own_reg(s, c), 1, b.v, []))
      return nil
    }
    cc = condition_of(s, c)
    if b.v - a.v == 2 {
      cc = x64.opposite(cc)
      other = a
      a = b
      b = other
    }
    if a.v - b.v == 2 {
      push(s.stack, new_sum(-1, own_reg(s, {k: FLAGS, cc: cc}), 1, b.v, []))
      return nil
    }
  } else {
    cc = condition_of(s, c)
  }
  r = own_reg(s, b)
  if in_memory(a) {
    x64.move_if_at(s.code, cc, r, memory_of(s, a))
  } else {
    q = in_reg(s, a)
    x64.move_if(s.code, cc, r, q)
    release(s, q)
  }
  push(s.stack, {k: REG, r: r})
}

# ---------------------------------------------------------------- memory

fn load(s, b, offset) {
  e = reachable(s, pop(s.stack))
  m = place_at(s, e, offset)
  out = s.code
  next = s.ops[s.p + 2]
  if ((b == wasm.LOAD or b == wasm.LOAD32) and s.ops[s.p + 1] == wasm.CONST
    and next >= wasm.EQ and next <= wasm.GE_U) {
    # A comparison with a known number can be made right there.
    n = s.args[s.p + 1]
    if x64.fits32(n) and (b == wasm.LOAD or n >= 0) {
      cc = CONDITIONS[next - wasm.EQ + 1]
      if b == wasm.LOAD32 {
        cc = unsigned(cc)
      }
      x64.arith_place_number(out, b == wasm.LOAD, x64.CMP, m, n)
      let_go(s, e)
      s.p += 2
      push_flags(s, cc)
      return nil
    }
  }
  let_go(s, e)
  r = result_reg(s)
  if b == wasm.LOAD {
    x64.load(out, r, m)
  } else if b == wasm.LOAD32 or b == wasm.I32_LOAD {
    x64.load32(out, r, m)
  } else if b == wasm.LOAD16 {
    x64.load16(out, r, m)
  } else if b == wasm.LOAD8 {
    x64.load8(out, r, m)
  } else if b == wasm.LOAD32_S {
    x64.load32_s(out, r, m)
  } else if b == wasm.LOAD16_S {
    x64.load16_s(out, r, m)
  } else if b == wasm.LOAD8_S {
    x64.load8_s(out, r, m)
  } else {
    fail(s, "it uses the instruction " + b)
  }
  push(s.stack, {k: REG, r: r})
}

# The condition for numbers that are 0 or more.
fn unsigned(cc) {
  if cc == x64.LESS {
    return x64.BELOW
  }
  if cc == x64.GREATER {
    return x64.ABOVE
  }
  if cc == x64.NOT_LESS {
    return x64.NOT_BELOW
  }
  if cc == x64.NOT_GREATER {
    return x64.NOT_ABOVE
  }
  return cc
}

fn store(s, b, offset) {
  y = pop(s.stack)
  e = reachable(s, pop(s.stack))
  m = place_at(s, e, offset)
  out = s.code
  if y.k == NUMBER and (b != wasm.STORE or x64.fits32(y.v)) {
    if b == wasm.STORE {
      x64.store_number(out, m, y.v)
    } else if b == wasm.STORE32 or b == wasm.I32_STORE {
      x64.store32_number(out, m, y.v)
    } else if b == wasm.STORE16 {
      x64.store16_number(out, m, y.v)
    } else {
      x64.store8_number(out, m, y.v)
    }
  } else {
    r = in_reg(s, y)
    if b == wasm.STORE {
      x64.store(out, m, r)
    } else if b == wasm.STORE32 or b == wasm.I32_STORE {
      x64.store32(out, m, r)
    } else if b == wasm.STORE16 {
      x64.store16(out, m, r)
    } else {
      x64.store8(out, m, r)
    }
    release(s, r)
  }
  let_go(s, e)
}

# ---------------------------------------------------------------- calls

# Before a call that takes the n values on top of the stack: whatever else
# the call may change goes to its slot. Returns what to put back after it.
fn before_call(s, n) {
  back = []
  base = s.frames[len(s.frames)].base
  for i in 1..len(s.stack) - n {
    e = s.stack[i]
    if e.k == FLOAT {
      put_float_away(s, i)
    } else if own_of(e) >= 0 {
      if i > base {
        put_away(s, i)
      } else {
        # The code around this expects it in its register.
        x64.store(s.code, slot_at(s, i - 1), e.r)
        push(back, {r: e.r, place: slot_at(s, i - 1)})
      }
    }
  }
  for g in s.changed {
    while g.i <= len(g.vars) and g.vars[g.i].last <= s.p {
      g.i += 1
    }
    if g.i <= len(g.vars) {
      x = g.vars[g.i]
      if x.first < s.p {
        x64.store(s.code, slot_of(s, x), x.reg)
        push(back, {r: x.reg, place: slot_of(s, x)})
      }
    }
  }
  return back
}

fn after_call(s, n, back, has_result) {
  repeat n {
    pop(s.stack)
  }
  for b in back {
    x64.load(s.code, b.r, b.place)
  }
  if has_result {
    push(s.stack, {k: REG, r: x64.RAX})
  }
  count_busy(s)
}

# The arguments, the last n values on the stack but `extra`.
fn arguments(s, n, extra) {
  first = len(s.stack) - n - extra
  i = len(ARGS) + 1
  while i <= n {
    e = s.stack[first + i]
    place = x64.place(x64.RSP, -1, 0, 8 * (i - len(ARGS) - 1))
    if is_known(e) {
      x64.store_number(s.code, place, e.v)
    } else {
      r = in_reg(s, e)
      x64.store(s.code, place, r)
      release(s, r)
    }
    s.stack[first + i] = number(0)
    i += 1
  }
  moves = []
  for i in 1..n {
    if i <= len(ARGS) {
      push(moves, {into: ARGS[i], e: s.stack[first + i]})
    }
  }
  return moves
}

fn call(s, a) {
  fr = s.c.funcs[a - s.c.n_imports + 1]
  n = fr.nparams
  back = before_call(s, n)
  if s.floats and s.lanes > 2 and fr.module.lanes == 2 {
    x64.float_leave(s.code)
  }
  arrange(s, arguments(s, n, 0))
  push(s.code, 0xE8)
  push(s.out.calls, {at: len(s.code), after: len(s.out.jumps), fr: fr})
  x64.le32(s.code, 0)
  after_call(s, n, back, true)
}

# A call of the function with the number that is on top of the stack.
fn call_value(s, n) {
  back = before_call(s, n + 1)
  if s.floats and s.lanes > 2 {
    x64.float_leave(s.code)
  }
  moves = arguments(s, n, 1)
  push(moves, {into: x64.RAX, e: s.stack[len(s.stack)]})
  arrange(s, moves)
  x64.call_at(s.code, x64.place(-1, x64.RAX, 3, s.layout.table))
  after_call(s, n + 1, back, true)
}

fn system_call(s, n) {
  back = before_call(s, n)
  moves = []
  for i in 1..n {
    push(moves, {into: SYSTEM_ARGS[i], e: s.stack[len(s.stack) - n + i]})
  }
  arrange(s, moves)
  x64.system_call(s.code)
  after_call(s, n, back, true)
}

# The system's call for a new process, here one that shares memory, files
# and the way errors are handled with the program: a thread. It goes on
# after the call as the program does, but with its own stack and 0 in RAX.
fn start_thread(s) {
  back = before_call(s, 1)
  arrange(s, [{into: x64.RSI, e: s.stack[len(s.stack)]}])
  x64.move_number(s.code, x64.RAX, 56)
  x64.move_number(s.code, x64.RDI, 331520)
  x64.move_number(s.code, x64.RDX, 0)
  x64.move_number(s.code, 10, 0)
  x64.move_number(s.code, 8, 0)
  x64.system_call(s.code)
  x64.begin_thread(s.code, x64.place(-1, x64.RAX, 3, s.layout.table))
  after_call(s, 1, back, true)
}

fn take_and_add(s) {
  back = before_call(s, 2)
  n = len(s.stack)
  arrange(s, [{into: x64.RDI, e: s.stack[n - 1]}, {into: x64.RAX, e: s.stack[n]}])
  x64.take_and_add(s.code, x64.place(x64.RDI, -1, 0, s.layout.memory), x64.RAX)
  after_call(s, 2, back, true)
}

# Two numbers: where in memory to note the end of this stack, and what was
# noted for the other one.
fn switch_stack(s) {
  back = before_call(s, 2)
  n = len(s.stack)
  arrange(s, [{into: x64.RDI, e: s.stack[n - 1]}, {into: x64.RSI, e: s.stack[n]}])
  x64.switch_stack(s.code, x64.place(x64.RDI, -1, 0, s.layout.memory), x64.RSI)
  after_call(s, 2, back, true)
}

fn function_code(s) {
  back = before_call(s, 1)
  arrange(s, [{into: x64.RAX, e: s.stack[len(s.stack)]}])
  x64.load(s.code, x64.RAX, x64.place(-1, x64.RAX, 3, s.layout.table))
  after_call(s, 1, back, true)
}

fn save_registers(s) {
  back = before_call(s, 1)
  arrange(s, [{into: x64.RDI, e: s.stack[len(s.stack)]}])
  for i, r in [x64.RBX, x64.RBP, 12, 13, 14, 15] {
    x64.store(s.code, x64.place(x64.RDI, -1, 0, s.layout.memory + 8 * i - 8), r)
  }
  x64.move(s.code, x64.RAX, x64.RSP)
  after_call(s, 1, back, true)
}

# What the processor says about itself, to three numbers: what to ask it
# (two numbers), and where in memory to put the answer (four of 32 bits).
fn ask_processor(s) {
  back = before_call(s, 3)
  moves = []
  for i, r in [x64.RAX, x64.RCX, x64.RDI] {
    push(moves, {into: r, e: s.stack[len(s.stack) - 3 + i]})
  }
  arrange(s, moves)
  out = s.code
  # The answer goes to rbx too, which may be a variable's.
  x64.move(out, x64.RSI, x64.RBX)
  x64.processor(out)
  for i, r in [x64.RAX, x64.RBX, x64.RCX, x64.RDX] {
    x64.store32(out, x64.place(x64.RDI, -1, 0, s.layout.memory + 4 * i - 4), r)
  }
  x64.move(out, x64.RBX, x64.RSI)
  after_call(s, 3, back, false)
}

fn many_bytes(s, b) {
  back = before_call(s, 3)
  into = [x64.RDI, x64.RSI, x64.RCX]
  if b == FILL_BYTES {
    into = [x64.RDI, x64.RAX, x64.RCX]
  }
  moves = []
  for i, r in into {
    push(moves, {into: r, e: s.stack[len(s.stack) - 3 + i]})
  }
  arrange(s, moves)
  push(s.code, 0xF3)
  if b == FILL_BYTES {
    push(s.code, 0xAA)
  } else {
    push(s.code, 0xA4)
  }
  after_call(s, 3, back, false)
}

# ---------------------------------------------------------------- blocks

# Before a part of the program with more than one way through it, up to
# `stop`: afterwards the values below it must be in the same places whichever
# way the program went. Up to two may stay in registers.
fn settle(s, stop) {
  if len(s.stack) == 0 {
    return nil
  }
  quiet = s.cost[stop + 1] == s.cost[s.p + 1]
  base = s.frames[len(s.frames)].base
  kept = 0
  i = 1
  while i <= len(s.stack) {
    e = s.stack[i]
    if i <= base {
      if e.k == REG {
        kept += 1
      }
    } else if e.k == FLOAT or e.k == FLOAT_VAR and changes(s, e) {
      put_float_away(s, i)
    } else if changes(s, e) or own_of(e) >= 0 {
      if quiet and kept < 2 {
        s.stack[i] = elsewhere(s, e, i - 1)
        if s.stack[i].k == REG {
          kept += 1
        }
      } else if own_of(e) >= 0 {
        put_away(s, i)
      } else {
        r = in_reg(s, e)
        x64.store(s.code, slot_at(s, i - 1), r)
        release(s, r)
        s.stack[i] = {k: SLOT, n: i - 1}
      }
    }
    i += 1
  }
}

# Whether a variable that the value is worked out from gets another one
# later.
fn changes(s, e) {
  if e.k == VAR or e.k == FLOAT_VAR {
    return e.x.set_at > s.p
  }
  if e.k == SUM {
    for v in e.vars {
      if v.set_at > s.p {
        return true
      }
    }
  }
  return false
}

fn start_if(s, info) {
  c = pop(s.stack)
  w = ways_of_if(s, s.p)
  if c.k != WAYS {
    settle(s, info.end)
    branch(s, c, w.yes, w.no, w.next)
  }
  f = w.frame
  f.base = len(s.stack)
  push(s.frames, f)
  if w.skip_then {
    s.dead = true
    s.p = info.els - 1
  } else {
    bind(s, w.yes)
  }
}

fn start_else(s) {
  f = s.frames[len(s.frames)]
  if not s.dead {
    leave_arm(s, f, nil)
  }
  if f.back != nil {
    go_to(s, f.back)
    f.back = nil
  }
  cut(s.stack, f.base)
  count_busy(s)
  if f.choice.skip_els {
    s.dead = true
    s.p = f.info.end - 1
  } else {
    bind(s, f.choice.no)
    s.dead = false
  }
}

# The end of a branch of an if: goes to the end of the if.
fn leave_arm(s, f, next) {
  if f.typed {
    give_result(s, f, pop(s.stack), next)
  }
  if f.ways == nil {
    jump(s, f.label)
  }
}

# The result of a block: in rax, or the program goes where it leads.
fn give_result(s, f, e, next) {
  if f.ways != nil {
    branch(s, e, f.ways.yes, f.ways.no, next)
  } else {
    put(s, e, x64.RAX)
  }
}

fn end_block(s) {
  f = pop(s.frames)
  if not s.dead {
    if f.back != nil {
      leave_arm(s, f, nil)
    } else if f.typed {
      next = nil
      if f.ways != nil {
        next = f.ways.next
      }
      give_result(s, f, pop(s.stack), next)
    }
  }
  if f.back != nil {
    go_to(s, f.back)
  }
  cut(s.stack, f.base)
  if f.op != wasm.LOOP {
    if s.ops[s.p + 1] == RARE and s.frames[len(s.frames)].back == nil {
      seldom(s, f.label)
    } else {
      bind(s, f.label)
    }
  }
  s.dead = not f.info.after
  if f.typed {
    if f.ways != nil {
      push(s.stack, {k: WAYS, yes: f.ways.yes, no: f.ways.no})
    } else {
      push(s.stack, {k: REG, r: x64.RAX})
    }
  }
  count_busy(s)
}

# The rest of this block seldom runs: it goes to the part for that. It
# starts at the label.
fn seldom(s, label) {
  f = s.frames[len(s.frames)]
  if not s.dead {
    jump(s, label)
    s.dead = false
  }
  f.back = s.out
  go_to(s, s.cold)
  bind(s, label)
}

# ---------------------------------------------------------------- catching what is thrown

# A block that catches has a record on the stack: +0 the record of the block
# around it that does (also in the functions that called this one), +8 the
# address of the code that gets what was thrown, and +16 the address of the
# stack. core.HANDLER has the address of the innermost one.
let RECORD = 3

fn handler(s) {
  return x64.place(-1, -1, 0, s.layout.globals + 8 * s.c.global_index["core.HANDLER"])
}

fn record_place(s, f, offset) {
  return x64.place(x64.RSP, -1, 0, 8 * f.record + offset)
}

fn start_try(s, info) {
  settle(s, info.end)
  out = s.code
  f = new_frame(s, wasm.TRY, info)
  f.base = len(s.stack)
  # Who throws something does not leave the registers as they were.
  f.kept = []
  for i, e in s.stack {
    if e.k == REG {
      x64.store(out, slot_at(s, i - 1), e.r)
      push(f.kept, {r: e.r, place: slot_at(s, i - 1)})
    }
  }
  f.record = s.records
  for g in s.frames {
    if g.op == wasm.TRY {
      f.record += RECORD
    }
  }
  f.handler = new_label(s)
  f.active = true
  x64.load(out, x64.RAX, handler(s))
  x64.store(out, record_place(s, f, 0), x64.RAX)
  add_jump(s, ADDRESS, f.handler)
  x64.store(out, record_place(s, f, 8), x64.RAX)
  x64.store(out, record_place(s, f, 16), x64.RSP)
  x64.address(out, x64.RAX, record_place(s, f, 0))
  x64.store(out, handler(s), x64.RAX)
  push(s.frames, f)
}

# The outermost block that catches of those from frame number n on, or nil:
# the program leaves it when it goes there.
fn left_try(s, n) {
  for i in n..len(s.frames) {
    if s.frames[i].active {
      return s.frames[i]
    }
  }
  return nil
}

fn leave_try(s, f) {
  if f != nil {
    x64.load(s.code, x64.RCX, record_place(s, f, 0))
    x64.store(s.code, handler(s), x64.RCX)
  }
}

# What was thrown is in rax. The record is not used any more.
fn start_catch(s) {
  f = s.frames[len(s.frames)]
  if not s.dead {
    leave_try(s, f)
    jump(s, f.label)
  }
  if f.back != nil {
    go_to(s, f.back)
    f.back = nil
  }
  cut(s.stack, f.base)
  f.active = false
  seldom(s, f.handler)
  for b in f.kept {
    x64.load(s.code, b.r, b.place)
  }
  s.dead = false
  push(s.stack, {k: REG, r: x64.RAX})
  count_busy(s)
}

fn throw_value(s) {
  out = s.code
  put(s, pop(s.stack), x64.RAX)
  if s.floats and s.lanes > 2 {
    x64.float_leave(out)
  }
  x64.load(out, x64.RCX, handler(s))
  x64.load(out, x64.RDX, x64.place(x64.RCX, -1, 0, 0))
  x64.store(out, handler(s), x64.RDX)
  x64.load(out, x64.RSP, x64.place(x64.RCX, -1, 0, 16))
  x64.jump_at(out, x64.place(x64.RCX, -1, 0, 8))
  s.dead = true
}

# ---------------------------------------------------------------- leaving a block

# Goes to the end of a block, or the start of a loop, if a condition holds.
fn leave_if(s, a) {
  c = pop(s.stack)
  f = s.frames[len(s.frames) - a]
  carries = f.typed and f.op != wasm.LOOP
  w = s.notes[s.p]
  tried = left_try(s, len(s.frames) - a)
  if tried != nil {
    # On the way there is something to do.
    if carries {
      fail(s, "it leaves a block that catches something with a value")
    }
    if w == nil {
      if c.k == NUMBER and c.v == 0 {
        return nil
      }
      label = new_label(s)
      cc = -1
      if c.k != NUMBER {
        cc = condition_of(s, c)
      }
      add_jump(s, cc, label)
    } else {
      label = w.yes
    }
    part = s.out
    go_to(s, s.cold)
    bind(s, label)
    leave_try(s, tried)
    add_jump(s, -1, f.label)
    go_to(s, part)
    if w != nil {
      bind(s, w.no)
    }
    return nil
  }
  if w != nil {
    # It went one of the two ways already.
    if not w.direct {
      aside(s, f, w.yes)
    }
    bind(s, w.no)
    return nil
  }
  if c.k == NUMBER {
    if c.v == 0 {
      return nil
    }
    if carries {
      give_result(s, f, s.stack[len(s.stack)], nil)
      count_busy(s)
    }
    if f.ways == nil or not carries {
      add_jump(s, -1, f.label)
    }
    return nil
  }
  cc = condition_of(s, c)
  if not carries {
    add_jump(s, cc, f.label)
    return nil
  }
  e = s.stack[len(s.stack)]
  if f.ways != nil and e.k == NUMBER {
    add_jump(s, cc, way(f.ways, e.v))
  } else if f.ways == nil and e.k == REG and e.r == x64.RAX {
    add_jump(s, cc, f.label)
  } else {
    label = new_label(s)
    add_jump(s, cc, label)
    aside(s, f, label)
  }
}

# In the part for what seldom runs, from the label on: takes the value on
# top of the stack to the end of the block f.
fn aside(s, f, label) {
  part = s.out
  go_to(s, s.cold)
  bind(s, label)
  give_result(s, f, s.stack[len(s.stack)], nil)
  if f.ways == nil {
    add_jump(s, -1, f.label)
  }
  go_to(s, part)
  # The value is still on the stack.
  count_busy(s)
}

# ---------------------------------------------------------------- the jumps

# Works out how long the jumps are, and puts the code together: the part
# that usually runs, then the other one.
fn lay_out(s) {
  parts = [s.hot, s.cold]
  for part in parts {
    i = len(part.jumps)
    while i >= 1 {
      straighten(parts, part, i)
      i -= 1
    }
  }
  # A jump takes 2 bytes, or 5 or 6 when its goal is too far away for that.
  again = true
  while again {
    again = false
    place = 0
    for part in parts {
      part.start = place
      part.sums = [0]
      size = 0
      for j in part.jumps {
        j.start = place + j.at + size
        size += j.size
        push(part.sums, size)
      }
      place += len(part.code) + size
    }
    for part in parts {
      for j in part.jumps {
        if j.size == 2 {
          d = goal(parts, j.label) - j.start - 2
          if not x64.fits8(d) {
            j.size = 5
            if j.cc >= 0 {
              j.size = 6
            }
            again = true
          }
        }
      }
    }
  }
  out = []
  calls = []
  for part in parts {
    for k in part.marks {
      push(s.marks, {at: part.start + k.at + part.sums[k.after + 1], n: k.n})
    }
    code = part.code
    at = 1
    for j in part.jumps {
      while at <= j.at {
        push(out, code[at])
        at += 1
      }
      write_jump(out, j, goal(parts, j.label))
    }
    while at <= len(code) {
      push(out, code[at])
      at += 1
    }
    for k in part.calls {
      push(calls, {at: part.start + k.at + part.sums[k.after + 1], fr: k.fr})
    }
  }
  return {code: out, calls: calls, marks: s.marks, words: s.words + len(s.saved)}
}

# Where a label is in the end.
fn goal(parts, label) {
  part = parts[label.part]
  return part.start + label.at + part.sums[label.after + 1]
}

fn write_jump(out, j, place) {
  d = place - j.start - j.size
  if j.size == 2 {
    if j.cc < 0 {
      push(out, 0xEB)
    } else {
      push(out, 0x70 + j.cc)
    }
    push(out, bit_and(d, 255))
  } else if j.size > 2 {
    if j.cc == ADDRESS {
      push(out, 0x48)
      push(out, 0x8D)
      push(out, 0x05)
    } else if j.cc < 0 {
      push(out, 0xE9)
    } else {
      push(out, 0x0F)
      push(out, 0x80 + j.cc)
    }
    x64.le32(out, d)
  }
}

# Leaves out jumps to where the program goes anyway, and jumps over jumps.
# The jumps after this one are done already.
fn straighten(parts, part, i) {
  j = part.jumps[i]
  if j.cc != ADDRESS and comes_next(part, i, j.label) {
    j.size = 0
    return nil
  }
  if j.cc >= 0 and i < len(part.jumps) {
    k = part.jumps[i + 1]
    if k.at == j.at and k.cc == -1 and k.size > 0 and not j.met and comes_next(part, i + 1, j.label) {
      j.cc = x64.opposite(j.cc)
      j.label = k.label
      k.size = 0
    }
  }
  # A jump to a jump goes to that one's goal.
  repeat 8 {
    there = parts[j.label.part]
    n = j.label.after + 1
    if n > len(there.jumps) {
      return nil
    }
    k = there.jumps[n]
    if k.at != j.label.at or k.cc != -1 or k.size == 0 {
      return nil
    }
    j.label = k.label
  }
}

# Whether nothing is between the jump i and the label.
fn comes_next(part, i, label) {
  if label.part != part.id or label.at != part.jumps[i].at or label.after < i {
    return false
  }
  for k in i + 1..label.after {
    if part.jumps[k].size > 0 {
      return false
    }
  }
  return true
}

# ---------------------------------------------------------------- the program

# Where things are in memory. The program and what it needs from the start
# are in the file; linux.os gets the memory after that from the system.
let CODE_AT = 4194304
let DATA_AT = 268435456
let PAGE = 4096
# The file starts with a header and room to describe five parts.
let HEADERS = 64 + 5 * 56
# After that comes the code that the system starts, and the one it runs
# when the program does something invalid.
let ON_FAULT_AT = HEADERS + 32

# The whole program as an executable file.
fn program(c, start) {
  layout = {
    globals: DATA_AT, table: DATA_AT + 8 * len(c.globals), memory: 0,
    on_fault: CODE_AT + ON_FAULT_AT
  }
  # Address 0 of the program's memory comes after its variables and the
  # table of its functions.
  layout.memory = bit_and(layout.table + 8 * len(c.table) + 63, -64)
  if c.fixed != nil {
    layout.memory = bit_and(layout.memory + PAGE - 1, -PAGE)
  }

  out = []
  repeat HEADERS {
    push(out, 0)
  }
  jumps = []
  start_code(out, jumps, c, start)
  known = []
  for fr in c.funcs {
    while len(out) mod 16 != 0 {
      push(out, 0xCC)
    }
    fr.at = len(out)
    made = translate(c, fr, layout)
    for k in made.calls {
      push(jumps, {at: fr.at + k.at, fr: k.fr})
    }
    push(known, {start: CODE_AT + fr.at, words: made.words, calls: made.marks})
    wasm.append(out, made.code)
  }
  for k in jumps {
    d = k.fr.at - k.at - 4
    for i in 1..4 {
      out[k.at + i] = bit_and(d, 255)
      d = shift_right(d, 8)
    }
  }
  if c.traced {
    end = len(out)
    wasm.append(out, trace.table(c, known, CODE_AT + end, c.line_of))
    c.globals[c.global_index["trace.TABLE"] + 1].init = CODE_AT + end - layout.memory
  }
  parts = [{at: 0, address: CODE_AT, size: len(out), room: len(out), use: 5}]
  fill_page(out)
  part = {at: len(out), address: DATA_AT, size: 0, room: 0, use: 6}
  push(parts, part)
  for g in c.globals {
    x64.le64(out, g.init)
  }
  for fr in c.table {
    x64.le64(out, CODE_AT + fr.at)
  }
  if c.fixed == nil {
    while len(out) - part.at < layout.memory - DATA_AT + c.data_base {
      push(out, 0)
    }
  } else {
    # The memory up to the part that nothing may change is empty: the
    # system makes it.
    part.size = len(out) - part.at
    part.room = layout.memory - DATA_AT + c.fixed.at
    push(parts, whole_pages(out, layout.memory + c.fixed.at, c.fixed.bytes, 4))
    fill_page(out)
    part = {at: len(out), address: layout.memory + c.data_base, size: 0, room: 0, use: 6}
    push(parts, part)
  }
  wasm.append(out, c.data)
  size = len(out) - part.at
  part.size = size
  part.room = size
  headers(out, parts)
  return out
}

fn fill_page(out) {
  while len(out) mod PAGE != 0 {
    push(out, 0)
  }
}

# These bytes from the start of a page on, and zeros up to the end of the
# last one.
fn whole_pages(out, address, bytes, use) {
  fill_page(out)
  at = len(out)
  wasm.append(out, bytes)
  fill_page(out)
  return {at: at, address: address, size: len(out) - at, room: len(out) - at, use: use}
}

# The code that the system starts: it calls linux.start, which returns the
# place for the program's own stack, and then the program.
fn start_code(out, calls, c, start) {
  x64.move(out, x64.ARG_1, x64.RSP)
  call_from(out, calls, c.named["linux.start"])
  x64.move(out, x64.RSP, x64.RAX)
  call_from(out, calls, start)
  call_from(out, calls, c.named["linux.finish"])
  x64.never(out)
  while len(out) < ON_FAULT_AT {
    push(out, 0xCC)
  }
  # The system gives a number for what happened and where it is described:
  # the address that the program wanted to use is 16 bytes after that. And it
  # says where the registers are as they were.
  x64.load(out, x64.ARG_1, x64.place(x64.RSI, -1, 0, 16))
  x64.move(out, x64.ARG_1 + 1, x64.RDI)
  x64.move(out, x64.ARG_1 + 2, x64.RDX)
  call_from(out, calls, c.named[c.on_fault])
  # When it returns, the system lets the program go on where it was: call 15,
  # with what it has put on the stack.
  wasm.append(out, [0x48, 0x83, 0xC4, 0x08, 0xB8, 15, 0, 0, 0, 0x0F, 0x05])
  x64.never(out)
}

fn call_from(out, calls, fr) {
  push(out, 0xE8)
  push(calls, {at: len(out), fr: fr})
  x64.le32(out, 0)
}

# The start of the file: what kind it is, and its parts: the code, the
# data, and a note that nothing on the stack is code. Each part is `size`
# bytes from `at` on in the file, and has `room` in memory.
fn headers(out, parts) {
  h = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  # An executable for x86-64.
  wasm.append(h, [2, 0, 62, 0])
  x64.le32(h, 1)
  x64.le64(h, CODE_AT + HEADERS)
  x64.le64(h, 64)
  x64.le64(h, 0)
  x64.le32(h, 0)
  wasm.append(h, [64, 0, 56, 0, 1 + len(parts), 0, 64, 0, 0, 0, 0, 0])
  for part in parts {
    part_header(h, 1, part, PAGE)
  }
  part_header(h, 0x6474E551, {at: 0, address: 0, size: 0, room: 0, use: 6}, 16)
  for i, b in h {
    out[i] = b
  }
}

# `use`: 4 to read, 2 to write and 1 to run, added up.
fn part_header(h, kind, part, step_size) {
  x64.le32(h, kind)
  x64.le32(h, part.use)
  x64.le64(h, part.at)
  x64.le64(h, part.address)
  x64.le64(h, part.address)
  x64.le64(h, part.size)
  x64.le64(h, part.room)
  x64.le64(h, step_size)
}
