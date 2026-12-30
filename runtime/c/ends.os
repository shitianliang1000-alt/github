# raw
# How programs end, and what surrounds them: the functions of stdlib.h that
# are neither about memory nor about numbers.

import "../core"
import "memory"
import "start"
import "text"

# The variables of the environment: COUNT addresses of texts like
# "name=value" at VARIABLES, which has room for SPACE.
var VARIABLES = 0
var COUNT = 0
var SPACE = 0

fn c_exit(code) {
  start.leave(code)
}

fn c__Exit(code) {
  start.leave_quickly(code)
}

fn c_quick_exit(code) {
  start.leave_quickly(code)
}

fn c_abort() {
  core.out_flush()
  start.wrong_somewhere("the program called abort()", start.ABORT, 134)
}

fn c_atexit(f) {
  return start.at_end(f)
}

fn c_at_quick_exit(f) {
  return 0
}

fn add(p) {
  if COUNT == SPACE {
    SPACE = 2 * SPACE + 64
    new = core.alloc(8 * SPACE)
    mem_copy(new, VARIABLES, 8 * COUNT)
    VARIABLES = new
  }
  store(VARIABLES + 8 * COUNT, p)
  COUNT += 1
}

fn read_variables() {
  if VARIABLES != 0 {
    return 0
  }
  SPACE = 64
  VARIABLES = core.alloc(8 * SPACE)
  if NATIVE == 1 {
    p = start.arguments()
    p += 8 * load(p) + 16
    while load(p) != 0 {
      add(load(p) - real(0))
      p += 8
    }
  }
  if NATIVE == 0 {
    n = system(1001)
    for i in 0..<n {
      size = system(1002, i, 0, 0)
      p = core.alloc(size + 1)
      system(1002, i, p, size)
      store8(p + size, 0)
      add(p)
    }
  }
}

# The number of the variable with this name of n letters, or -1.
fn find(name, n) {
  read_variables()
  i = 0
  while i < COUNT {
    p = load(VARIABLES + 8 * i)
    if text.c_strncmp(p, name, n) == 0 and load8(p + n) == 61 {
      return i
    }
    i += 1
  }
  return -1
}

fn c_getenv(name) {
  n = text.c_strlen(name)
  i = find(name, n)
  if i < 0 {
    return 0
  }
  return load(VARIABLES + 8 * i) + n + 1
}

fn c_setenv(name, value, replace) {
  n = text.c_strlen(name)
  if n == 0 or text.c_memchr(name, 61, n) != 0 {
    store32(start.ERRNO, 22)
    return -1
  }
  i = find(name, n)
  if i >= 0 and replace == 0 {
    return 0
  }
  size = text.c_strlen(value)
  p = memory.c_malloc(n + size + 2)
  mem_copy(p, name, n)
  store8(p + n, 61)
  mem_copy(p + n + 1, value, size + 1)
  if i >= 0 {
    store(VARIABLES + 8 * i, p)
  } else {
    add(p)
  }
  return 0
}

fn c_unsetenv(name) {
  i = find(name, text.c_strlen(name))
  if i >= 0 {
    COUNT -= 1
    store(VARIABLES + 8 * i, load(VARIABLES + 8 * COUNT))
  }
  return 0
}

fn c_putenv(p) {
  end = text.c_strchr(p, 61)
  if end == 0 {
    return c_unsetenv(p)
  }
  i = find(p, end - p)
  if i >= 0 {
    store(VARIABLES + 8 * i, p)
  } else {
    add(p)
  }
  return 0
}

# Runs a command of the shell and waits for its end. Without a command it says
# whether there is a shell.
fn c_system(command) {
  core.out_flush()
  read_variables()
  words = core.alloc(8 * COUNT + 64)
  names = words + 32
  for i in 0..<COUNT {
    store(names + 8 * i, real(load(VARIABLES + 8 * i)))
  }
  store(names + 8 * COUNT, 0)
  if NATIVE == 0 {
    status = system(1004, command, names)
    if status < 0 {
      # In a browser there is none.
      if command == 0 {
        return 0
      }
      return -1
    }
    return status
  }
  if NATIVE == 1 {
    if command == 0 {
      return 1
    }
    store(words, real(start.c_text("sh")))
    store(words + 8, real(start.c_text("-c")))
    store(words + 16, real(command))
    store(words + 24, 0)
    child = system(57)
    if child == 0 {
      system(59, real(start.c_text("/bin/sh")), real(words), real(names))
      system(231, 127)
    }
    if child < 0 {
      return -1
    }
    status = core.alloc(8)
    store(status, 0)
    while system(61, child, real(status), 0, 0) == -4 {
    }
    return load32(status)
  }
}
