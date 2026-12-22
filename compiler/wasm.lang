# Writing WebAssembly: numbers in LEB128, names and sections.
# Every function here adds bytes (numbers from 0 to 255) to the end of a list.

# Instructions. They work on 64-bit numbers unless the name says I32.
# What the code does next.
let UNREACHABLE = 0
let BLOCK = 2
let LOOP = 3
let IF = 4
let ELSE = 5
# A value that is thrown goes to the innermost block around it that catches,
# also from the functions that this one calls.
let TRY = 6
let CATCH = 7
let THROW = 8
let END = 11
let BR = 12
let BR_IF = 13
let RETURN = 15
let CALL = 16
let CALL_TABLE = 17
let DROP = 26
let SELECT = 27
# Variables.
let LOCAL_GET = 32
let LOCAL_SET = 33
let LOCAL_TEE = 34
let GLOBAL_GET = 35
let GLOBAL_SET = 36
# Memory.
# _SINGLE is for numbers with a point of 32 bits, and _S keeps the sign.
let I32_LOAD = 40
let LOAD = 41
let LOAD_SINGLE = 42
let LOAD_FLOAT = 43
let LOAD8_S = 48
let LOAD8 = 49
let LOAD16_S = 50
let LOAD16 = 51
let LOAD32_S = 52
let LOAD32 = 53
let I32_STORE = 54
let STORE = 55
let STORE_SINGLE = 56
let STORE_FLOAT = 57
let STORE8 = 60
let STORE16 = 61
let STORE32 = 62
let MEMORY_SIZE = 63
let MEMORY_GROW = 64
# Constants, comparisons and arithmetic; _U takes the numbers as 0 or more.
let I32_CONST = 65
let CONST = 66
let F64_CONST = 68
let I32_EQZ = 69
let I32_AND = 113
let CLZ = 121
let EQZ = 80

let EQ = 81
let NE = 82
let LT = 83
let LT_U = 84
let GT = 85
let GT_U = 86
let LE = 87
let LE_U = 88
let GE = 89
let GE_U = 90
# The same comparisons of numbers with a point.
let F64_EQ = 97
let F64_NE = 98
let F64_LT = 99
let F64_GT = 100
let F64_LE = 101
let F64_GE = 102
let ADD = 124
let SUB = 125
let MUL = 126
let DIV = 127
let DIV_U = 128
let REM = 129
let REM_U = 130
let AND = 131
let OR = 132
let XOR = 133
let SHL = 134
let SHR = 135
let SHR_U = 136
let ROTL = 137
let ROTR = 138
# From 64 bits to 32 and back.
let WRAP = 167
let EXTEND = 172
let EXTEND_U = 173
# The lowest 8, 16 or 32 bits as a number with a sign.
let EXTEND8 = 194
let EXTEND16 = 195
let EXTEND32 = 196
# Numbers with a point: arithmetic, and from and to whole numbers.
let F64_SQRT = 159
let F64_ADD = 160
let F64_SUB = 161
let F64_MUL = 162
let F64_DIV = 163
let TRUNCATE = 176
let CONVERT = 185
# Rounded to 32 bits, and back to 64.
let SINGLE = 182
let DOUBLE = 187
let F64_BITS = 189
let BITS_F64 = 191
# The first byte of the instructions that have two, and their second bytes.
let MORE = 252
let COPY = 10
let FILL = 11
# The first byte of those for 128 bits (tables.RAW_TYPED).
let VECTOR = 253

# The types of values, and of blocks that leave no value.
let I64 = 126
let I32 = 127
let F64 = 124
let V128 = 123
let NOTHING = 64

fn append(out, xs) {
  for x in xs {
    push(out, x)
  }
}

# An unsigned number.
fn u(out, n) {
  while true {
    b = bit_and(n, 127)
    n = shift_right(n, 7)
    if n == 0 {
      push(out, b)
      return nil
    }
    push(out, b + 128)
  }
}

# A signed number.
fn s(out, n) {
  while true {
    b = bit_and(n, 127)
    n = shift_right(n, 7)
    if (n == 0 and bit_and(b, 64) == 0) or (n == -1 and bit_and(b, 64) != 0) {
      push(out, b)
      return nil
    }
    push(out, b + 128)
  }
}

# The signed number 2n + 1, worked out a piece at a time, so that it is
# never larger than n itself: that is how a whole number is kept.
fn s_tagged(out, n) {
  b = bit_and(n, 63) * 2 + 1
  n = shift_right(n, 6)
  if (n == 0 and bit_and(b, 64) == 0) or (n == -1 and bit_and(b, 64) != 0) {
    push(out, b)
    return nil
  }
  push(out, b + 128)
  s(out, n)
}

# The bytes of text in UTF-8.
fn utf8(text) {
  out = []
  for ch in text {
    c = code_point(ch)
    if c < 128 {
      push(out, c)
    } else if c < 2048 {
      push(out, 192 + shift_right(c, 6))
      push(out, 128 + bit_and(c, 63))
    } else if c < 65536 {
      push(out, 224 + shift_right(c, 12))
      push(out, 128 + bit_and(shift_right(c, 6), 63))
      push(out, 128 + bit_and(c, 63))
    } else {
      push(out, 240 + shift_right(c, 18))
      push(out, 128 + bit_and(shift_right(c, 12), 63))
      push(out, 128 + bit_and(shift_right(c, 6), 63))
      push(out, 128 + bit_and(c, 63))
    }
  }
  return out
}

fn name(out, text) {
  bytes = utf8(text)
  u(out, len(bytes))
  append(out, bytes)
}

fn section(out, id, content) {
  push(out, id)
  u(out, len(content))
  append(out, content)
}

# A number as 8 bytes, lowest first.
fn le64(out, n) {
  repeat 8 {
    push(out, bit_and(n, 255))
    n = shift_right(n, 8)
  }
}
