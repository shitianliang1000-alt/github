# Instructions for x86-64 processors, as bytes.
#
# Every function here adds the bytes of one instruction to the end of a
# list. A register is a number from 0 to 15. A place in memory is
# {base, index, scale, disp}, the address base + index * 2^scale + disp;
# base and index are registers, or -1 for none. `wide` is whether an
# instruction works on 64 bits; if not, it works on 32 and sets the upper 32
# of its result to 0.

let RAX = 0
let RCX = 1
let RDX = 2
let RBX = 3
let RSP = 4
let RBP = 5
let RSI = 6
let RDI = 7
# A function gets its first argument in this register (native.os).
let ARG_1 = 8

# Arithmetic with two operands.
let ADD = 0
let OR = 1
let AND = 4
let SUB = 5
let XOR = 6
let CMP = 7

# Shifts, and what has one operand.
let ROL = 0
let ROR = 1
let SHL = 4
let SHR_U = 5
let SHR = 7
let NOT = 2
let NEG = 3
let DIV_U = 6
let DIV = 7

# Conditions. An odd one is the opposite of the one before it.
let OVERFLOW = 0
let BELOW = 2
let NOT_BELOW = 3
let EQUAL = 4
let NOT_EQUAL = 5
let NOT_ABOVE = 6
let ABOVE = 7
let NEGATIVE = 8
# Of numbers with a point: one of them is no number, or not.
let NOT_COMPARED = 10
let COMPARED = 11
let LESS = 12
let NOT_LESS = 13
let NOT_GREATER = 14
let GREATER = 15

fn opposite(condition) {
  return bit_xor(condition, 1)
}

# The same condition for the operands the other way round.
fn swapped(condition) {
  if condition == BELOW {
    return ABOVE
  }
  if condition == ABOVE {
    return BELOW
  }
  if condition == NOT_BELOW {
    return NOT_ABOVE
  }
  if condition == NOT_ABOVE {
    return NOT_BELOW
  }
  if condition == LESS {
    return GREATER
  }
  if condition == GREATER {
    return LESS
  }
  if condition == NOT_LESS {
    return NOT_GREATER
  }
  if condition == NOT_GREATER {
    return NOT_LESS
  }
  return condition
}

fn place(base, index, scale, disp) {
  return {base: base, index: index, scale: scale, disp: disp}
}

# Whether a number fits in 8 bits, or in 32, with its sign.
fn fits8(n) {
  return n >= -128 and n < 128
}

fn fits32(n) {
  return n >= -2147483648 and n < 2147483648
}

# ---------------------------------------------------------------- the parts of an instruction

fn le32(out, n) {
  push(out, bit_and(n, 255))
  push(out, bit_and(shift_right(n, 8), 255))
  push(out, bit_and(shift_right(n, 16), 255))
  push(out, bit_and(shift_right(n, 24), 255))
}

fn le64(out, n) {
  repeat 8 {
    push(out, bit_and(n, 255))
    n = shift_right(n, 8)
  }
}

# The byte before the instruction, for 64 bits and for the registers from 8.
fn rex(out, wide, reg, index, base) {
  b = 64
  if wide {
    b += 8
  }
  if reg > 7 {
    b += 4
  }
  if index > 7 {
    b += 2
  }
  if base > 7 {
    b += 1
  }
  if b != 64 {
    push(out, b)
  }
}

# The number of the instruction: one byte, or 0x0F and another one.
fn opcode(out, code) {
  if code > 255 {
    push(out, 0x0F)
    code -= 0x0F00
  }
  push(out, code)
}

# The operands: a register (or a part of the instruction's number) and
# another register,
fn operands(out, reg, other) {
  push(out, 0xC0 + bit_and(reg, 7) * 8 + bit_and(other, 7))
}

# or a place in memory.
fn operands_at(out, reg, m) {
  operands_near(out, reg, m, 1)
}

# The same for instructions that count a short distance in units of so many
# bytes.
fn operands_near(out, reg, m, unit) {
  r = bit_and(reg, 7) * 8
  if m.base < 0 {
    # Only an index, or nothing at all.
    push(out, r + 4)
    if m.index < 0 {
      push(out, 0x25)
    } else {
      push(out, m.scale * 64 + bit_and(m.index, 7) * 8 + 5)
    }
    le32(out, m.disp)
    return nil
  }
  b = bit_and(m.base, 7)
  if m.disp == 0 and b != 5 {
    size = 0
  } else if m.disp mod unit == 0 and fits8(m.disp / unit) {
    size = 0x40
  } else {
    size = 0x80
  }
  if m.index >= 0 {
    push(out, size + r + 4)
    push(out, m.scale * 64 + bit_and(m.index, 7) * 8 + b)
  } else if b == 4 {
    push(out, size + r + 4)
    push(out, 0x24)
  } else {
    push(out, size + r + b)
  }
  if size == 0x40 {
    push(out, bit_and(m.disp / unit, 255))
  } else if size == 0x80 {
    le32(out, m.disp)
  }
}

fn with_reg(out, wide, code, reg, other) {
  rex(out, wide, reg, -1, other)
  opcode(out, code)
  operands(out, reg, other)
}

fn with_place(out, wide, code, reg, m) {
  rex(out, wide, reg, m.index, m.base)
  opcode(out, code)
  operands_at(out, reg, m)
}

# ---------------------------------------------------------------- moving numbers

# Adds a register to a number in memory, and gives the register what was
# there before. Other threads see this as one step.
fn take_and_add(out, m, reg) {
  push(out, 0xF0)
  with_place(out, true, 0x0FC1, reg, m)
}

fn move(out, into, from) {
  if into != from {
    with_reg(out, true, 0x8B, into, from)
  }
}

# The lower 32 bits; the upper ones become 0.
fn move32(out, into, from) {
  with_reg(out, false, 0x8B, into, from)
}

# A known number. This leaves the result of a comparison as it is.
fn move_number(out, into, n) {
  if n >= 0 and n < 4294967296 {
    rex(out, false, 0, -1, into)
    push(out, 0xB8 + bit_and(into, 7))
    le32(out, n)
  } else if fits32(n) {
    rex(out, true, 0, -1, into)
    push(out, 0xC7)
    operands(out, 0, into)
    le32(out, n)
  } else {
    rex(out, true, 0, -1, into)
    push(out, 0xB8 + bit_and(into, 7))
    le64(out, n)
  }
}

fn load(out, into, m) {
  with_place(out, true, 0x8B, into, m)
}

fn load32(out, into, m) {
  with_place(out, false, 0x8B, into, m)
}

fn load16(out, into, m) {
  with_place(out, false, 0x0FB7, into, m)
}

fn load8(out, into, m) {
  with_place(out, false, 0x0FB6, into, m)
}

# The same with a sign: the upper bits become copies of the highest one.
fn load32_s(out, into, m) {
  with_place(out, true, 0x63, into, m)
}

fn load16_s(out, into, m) {
  with_place(out, true, 0x0FBF, into, m)
}

fn load8_s(out, into, m) {
  with_place(out, true, 0x0FBE, into, m)
}

fn extend32(out, into, from) {
  with_reg(out, true, 0x63, into, from)
}

fn extend16(out, into, from) {
  with_reg(out, true, 0x0FBF, into, from)
}

fn extend8(out, into, from) {
  with_reg(out, true, 0x0FBE, into, from)
}

fn store(out, m, from) {
  with_place(out, true, 0x89, from, m)
}

fn store32(out, m, from) {
  with_place(out, false, 0x89, from, m)
}

fn store16(out, m, from) {
  push(out, 0x66)
  with_place(out, false, 0x89, from, m)
}

# The lower 8 bits of the registers from 4 to 7 need the byte before the
# instruction, or other registers would be meant.
fn store8(out, m, from) {
  if from >= 4 and from < 8 and m.index < 8 and m.base < 8 {
    push(out, 64)
  }
  with_place(out, false, 0x88, from, m)
}

fn store_number(out, m, n) {
  with_place(out, true, 0xC7, 0, m)
  le32(out, n)
}

fn store32_number(out, m, n) {
  with_place(out, false, 0xC7, 0, m)
  le32(out, n)
}

fn store16_number(out, m, n) {
  push(out, 0x66)
  with_place(out, false, 0xC7, 0, m)
  push(out, bit_and(n, 255))
  push(out, bit_and(shift_right(n, 8), 255))
}

fn store8_number(out, m, n) {
  with_place(out, false, 0xC6, 0, m)
  push(out, bit_and(n, 255))
}

# The address of a place. This leaves the result of a comparison as it is.
fn address(out, into, m) {
  with_place(out, true, 0x8D, into, m)
}

fn swap(out, a, b) {
  with_reg(out, true, 0x87, a, b)
}

fn save(out, reg) {
  rex(out, false, 0, -1, reg)
  push(out, 0x50 + bit_and(reg, 7))
}

fn restore(out, reg) {
  rex(out, false, 0, -1, reg)
  push(out, 0x58 + bit_and(reg, 7))
}

# ---------------------------------------------------------------- arithmetic

# into = into + from, and so on for the other operations.
fn arith(out, wide, operation, into, from) {
  with_reg(out, wide, operation * 8 + 3, into, from)
}

fn arith_at(out, wide, operation, into, m) {
  with_place(out, wide, operation * 8 + 3, into, m)
}

fn arith_number(out, wide, operation, into, n) {
  if fits8(n) {
    with_reg(out, wide, 0x83, operation, into)
    push(out, bit_and(n, 255))
  } else {
    if into == RAX {
      rex(out, wide, 0, -1, 0)
      push(out, operation * 8 + 5)
    } else {
      with_reg(out, wide, 0x81, operation, into)
    }
    le32(out, n)
  }
}

# The same with a place in memory as the first operand.
fn arith_to_place(out, wide, operation, m, from) {
  with_place(out, wide, operation * 8 + 1, from, m)
}

fn arith_place_number(out, wide, operation, m, n) {
  if fits8(n) {
    with_place(out, wide, 0x83, operation, m)
    push(out, bit_and(n, 255))
  } else {
    with_place(out, wide, 0x81, operation, m)
    le32(out, n)
  }
}

# Compares a and b with 0 after "and", and keeps neither.
fn check(out, wide, a, b) {
  with_reg(out, wide, 0x85, a, b)
}

# The same for the lowest 8 bits and a known number.
fn check8(out, reg, n) {
  if reg == RAX {
    push(out, 0xA8)
  } else {
    if reg >= 4 and reg < 8 {
      push(out, 64)
    }
    with_reg(out, false, 0xF6, 0, reg)
  }
  push(out, n)
}

fn check8_at(out, m, n) {
  with_place(out, false, 0xF6, 0, m)
  push(out, n)
}

fn multiply(out, into, from) {
  with_reg(out, true, 0x0FAF, into, from)
}

fn multiply_at(out, into, m) {
  with_place(out, true, 0x0FAF, into, m)
}

fn multiply_number(out, into, from, n) {
  if fits8(n) {
    with_reg(out, true, 0x6B, into, from)
    push(out, bit_and(n, 255))
  } else {
    with_reg(out, true, 0x69, into, from)
    le32(out, n)
  }
}

# into = into * 2^n and so on: `direction` is SHL, SHR, SHR_U, ROL or ROR.
fn shift(out, direction, into, n) {
  if n == 1 {
    with_reg(out, true, 0xD1, direction, into)
  } else {
    with_reg(out, true, 0xC1, direction, into)
    push(out, n)
  }
}

# The same by the number in rcx.
fn shift_by_rcx(out, direction, into) {
  with_reg(out, true, 0xD3, direction, into)
}

# NOT, NEG, DIV or DIV_U. The divisions divide rdx:rax by the operand; rax
# gets the quotient and rdx the remainder.
fn one(out, operation, reg) {
  with_reg(out, true, 0xF7, operation, reg)
}

fn one_at(out, operation, m) {
  with_place(out, true, 0xF7, operation, m)
}

# rdx = 0 or -1, for the sign of rax.
fn sign_of_rax(out) {
  push(out, 0x48)
  push(out, 0x99)
}

# The number of the highest bit that is 1.
fn highest_bit(out, into, from) {
  with_reg(out, true, 0x0FBD, into, from)
}

# ---------------------------------------------------------------- conditions, jumps and calls

# into = 1 if the condition holds, or 0.
fn truth(out, condition, into) {
  if into >= 4 and into < 8 {
    push(out, 64)
  }
  with_reg(out, false, 0x0F90 + condition, 0, into)
  if into >= 4 and into < 8 {
    push(out, 64)
  }
  with_reg(out, false, 0x0FB6, into, into)
}

# into = from if the condition holds.
fn move_if(out, condition, into, from) {
  with_reg(out, true, 0x0F40 + condition, into, from)
}

fn move_if_at(out, condition, into, m) {
  with_place(out, true, 0x0F40 + condition, into, m)
}

fn call_at(out, m) {
  with_place(out, false, 0xFF, 2, m)
}

# Goes to the address that is at m.
fn jump_at(out, m) {
  with_place(out, false, 0xFF, 4, m)
}

fn back(out) {
  push(out, 0xC3)
}

fn system_call(out) {
  push(out, 0x0F)
  push(out, 0x05)
}

# Stops the program: this place is never reached.
# For a thread that has just started: there RAX is 0, and the thread takes
# two numbers from its stack, the second to RAX. It calls the function whose
# address is at m with the first. All others go on after this.
fn begin_thread(out, m) {
  # test rax, rax; jnz over what follows
  check(out, true, RAX, RAX)
  push(out, 0x75)
  push(out, 0)
  at = len(out)
  # pop r8; pop rax
  push(out, 0x41)
  push(out, 0x58)
  push(out, 0x58)
  call_at(out, m)
  never(out)
  out[at] = len(out) - at
}

# Goes on with the stack whose end is in `other`, and leaves that of this one
# at m. On both are, from their ends on, the registers that every function leaves
# as they were, and the address of the code to go on with.
fn switch_stack(out, m, other) {
  # lea rax, [rip + n]: what comes after all this
  push(out, 0x48)
  push(out, 0x8D)
  push(out, 0x05)
  le32(out, 0)
  at = len(out)
  save(out, RAX)
  for r in [RBX, RBP, 12, 13, 14, 15] {
    save(out, r)
  }
  store(out, m, RSP)
  move(out, RSP, other)
  for r in [15, 14, 13, 12, RBP, RBX] {
    restore(out, r)
  }
  back(out)
  # It is far less than 128 bytes.
  out[at - 3] = len(out) - at
}

fn never(out) {
  push(out, 0x0F)
  push(out, 0x0B)
}

# What kind of processor this is: rax and rcx say what to tell, and rax,
# rbx, rcx and rdx get it.
fn processor(out) {
  push(out, 0x0F)
  push(out, 0xA2)
}

# Which registers the system keeps for a program: rcx is 0, and the answer
# is in rax (and rdx).
fn kept_registers(out) {
  push(out, 0x0F)
  push(out, 0x01)
  push(out, 0xD0)
}

# ---------------------------------------------------------------- numbers with a point

# There are other registers for these numbers. Each has room for `lanes` of
# them: 2 on every x86-64 processor, 4 on those with AVX2, and 8 on those
# with AVX-512, which also have 32 registers of this kind and not 16. The
# same instruction is written in a different way for each of the three. An
# instruction works on one number, or on `all` that a register has.
#
# `code` is the number of an instruction: its last two digits are the byte
# for it; the digit before them says which byte comes in front (1: 0x66, 2:
# 0xF3, 3: 0xF2), and the one before that in which table it is (1: 0x0F, 2:
# 0x0F 0x38). 0x10000 is added to those that need the bit for 64 bits.
let WIDE = 0x10000

# With one number (3) or with all of them (1), added to these.
let F_SQRT = 0x1051
let F_ADD = 0x1058
let F_MUL = 0x1059
let F_SUB = 0x105C
let F_MIN = 0x105D
let F_DIV = 0x105E
let F_MAX = 0x105F
let ONE = 0x300
let ALL = 0x100
# Bits, and whole numbers of 64 bits.
let F_AND = 0x11DB
let F_AND_NOT = 0x11DF
let F_OR = 0x11EB
let F_XOR = 0x11EF
let F_ADD_WHOLE = 0x11D4
let F_SUB_WHOLE = 0x11FB
# a * b + c, for `all`; one more for one number. The number says which
# operands are multiplied: 231 is for into = first * other + into, and 213
# for into = first * into + other.
let FUSED_231 = 0x121B8
let FUSED_213 = 0x121A8
# The first number of a register, or the one in memory, for all.
let SPREAD = 0x2119

# What comes before the operands. `first` is the operand that the result
# does not replace, or -1; index and base are as in `rex`.
fn float_start(out, lanes, all, code, reg, first, index, base) {
  wide = code >= WIDE
  if wide {
    code -= WIDE
  }
  table = shift_right(code, 12)
  front = bit_and(shift_right(code, 8), 3)
  if lanes == 2 {
    if front > 0 {
      push(out, [0x66, 0xF3, 0xF2][front])
    }
    rex(out, wide, reg, index, base)
    push(out, 0x0F)
    if table == 2 {
      push(out, 0x38)
    }
  } else if lanes == 4 {
    if first < 0 {
      first = 0
    }
    last = (15 - first) * 8 + front
    if all {
      last += 4
    }
    if table == 1 and not wide and index < 8 and base < 8 {
      push(out, 0xC5)
      if reg < 8 {
        last += 128
      }
    } else {
      push(out, 0xC4)
      b = table
      if reg < 8 {
        b += 128
      }
      if index < 8 {
        b += 64
      }
      if base < 8 {
        b += 32
      }
      push(out, b)
      if wide {
        last += 128
      }
    }
    push(out, last)
  } else {
    if first < 0 {
      first = 0
    }
    push(out, 0x62)
    b = table
    if bit_and(reg, 8) == 0 {
      b += 128
    }
    if bit_and(index, 8) == 0 or index < 0 {
      b += 64
    }
    if bit_and(base, 8) == 0 or base < 0 {
      b += 32
    }
    if reg < 16 {
      b += 16
    }
    push(out, b)
    push(out, 128 + (15 - bit_and(first, 15)) * 8 + 4 + front)
    b = 0
    if all {
      b = 64
    }
    if first < 16 {
      b += 8
    }
    push(out, b)
  }
  push(out, bit_and(code, 255))
}

# An instruction with three registers. For lanes = 2, `into` and `first` are
# the same one. first = -1: it has only one operand.
fn float_op(out, lanes, all, code, into, first, other) {
  index = -1
  if lanes == 8 and other > 15 {
    # Another place for the highest bit of the register's number.
    index = 8
  }
  float_start(out, lanes, all, code, into, first, index, bit_and(other, 15))
  operands(out, into, other)
}

# The same with a place in memory; also to store a register, `into`.
fn float_op_at(out, lanes, all, code, into, first, m) {
  float_start(out, lanes, all, code, into, first, m.index, m.base)
  unit = 1
  if lanes == 8 {
    unit = 8
    if all and code != SPREAD {
      unit = 64
    }
  }
  operands_near(out, into, m, unit)
}

fn float_move(out, lanes, into, from) {
  if into != from {
    float_op(out, lanes, lanes > 2, 0x1128, into, -1, from)
  }
}

fn float_load(out, lanes, all, into, m) {
  if all {
    float_op_at(out, lanes, true, 0x1110, into, -1, m)
  } else {
    float_op_at(out, lanes, false, 0x1310, into, -1, m)
  }
}

fn float_store(out, lanes, all, m, from) {
  if all {
    float_op_at(out, lanes, true, 0x1111, from, -1, m)
  } else {
    float_op_at(out, lanes, false, 0x1311, from, -1, m)
  }
}

# All numbers of `into` become 0.
fn float_zero(out, lanes, into) {
  float_op(out, lanes, false, F_XOR, into, into, into)
}

# All numbers of `into` become the first one of `from`, or the one in memory.
fn float_spread(out, lanes, into, from) {
  if lanes == 2 {
    float_move(out, 2, into, from)
    float_op(out, 2, true, 0x1114, into, into, into)
  } else {
    float_op(out, lanes, true, SPREAD, into, -1, from)
  }
}

fn float_spread_at(out, lanes, into, m) {
  if lanes == 2 {
    float_load(out, 2, false, into, m)
    float_op(out, 2, true, 0x1114, into, into, into)
  } else {
    float_op_at(out, lanes, true, SPREAD, into, -1, m)
  }
}

# The 64 bits in a usual register, and the other way round.
fn float_from_bits(out, lanes, into, reg) {
  float_op(out, lanes, false, WIDE + 0x116E, into, -1, reg)
}

fn float_to_bits(out, lanes, reg, from) {
  float_op(out, lanes, false, WIDE + 0x117E, from, -1, reg)
}

# A whole number as one with a point. The rest of `into` stays, so that the
# processor would have to wait for it if it were not 0.
fn float_from_whole(out, lanes, into, reg) {
  float_zero(out, lanes, into)
  float_op(out, lanes, false, WIDE + 0x132A, into, into, reg)
}

# The whole part of a number.
fn float_to_whole(out, lanes, reg, from) {
  float_op(out, lanes, false, WIDE + 0x132C, reg, -1, from)
}

fn float_to_whole_at(out, lanes, reg, m) {
  float_op_at(out, lanes, false, WIDE + 0x132C, reg, -1, m)
}

# A number of 64 bits rounded to one of 32, and the other way round. These
# and the next two are only there for lanes = 2.
fn float_to_single(out, into, from) {
  float_op(out, 2, false, 0x135A, into, into, from)
}

fn float_from_single(out, into, from) {
  float_op(out, 2, false, 0x125A, into, into, from)
}

fn float_load_single(out, into, m) {
  float_op_at(out, 2, false, 0x1210, into, -1, m)
}

fn float_store_single(out, m, from) {
  float_op_at(out, 2, false, 0x1211, from, -1, m)
}

# Compares two numbers: ABOVE if a is larger, NOT_BELOW if it is not
# smaller, and neither if one is no number.
fn float_compare(out, lanes, a, b) {
  float_op(out, lanes, false, 0x112E, a, -1, b)
}

fn float_compare_at(out, lanes, a, m) {
  float_op_at(out, lanes, false, 0x112E, a, -1, m)
}

# For each pair of numbers, only 1s where a == b (rule 0) or a < b (rule 1),
# or only 0s.
fn float_test(out, lanes, rule, into, a, b) {
  if lanes == 8 {
    # The outcome is a bit each, in a register k1; and then it is made
    # wider.
    float_op(out, 8, true, 0x11C2, 1, a, b)
    push(out, rule)
    float_op(out, 8, true, 0x2238, into, -1, 1)
  } else {
    float_op(out, lanes, true, 0x11C2, into, a, b)
    push(out, rule)
  }
}

# Moves the bits of each number n places up or down.
fn float_shift(out, lanes, up, into, from, n) {
  way = 2
  if up {
    way = 6
  }
  if lanes == 2 {
    float_op(out, 2, true, 0x1173, way, -1, into)
  } else {
    float_op(out, lanes, true, 0x1173, way, into, from)
  }
  push(out, n)
}

# After instructions for lanes > 2: those for 2 would be slow otherwise.
fn float_leave(out) {
  push(out, 0xC5)
  push(out, 0xF8)
  push(out, 0x77)
}
