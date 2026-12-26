# raw
# The functions of unistd.h.

import "../core"
import "memory"
import "start"
import "stream"

# A result of the system: below 0 it is an error.
fn answer(n) {
  if n < 0 {
    store32(start.ERRNO, 0 - n)
    return -1
  }
  return n
}

# Waits; the time is in nanoseconds.
fn wait(n) {
  core.out_flush()
  t = core.alloc(16)
  store(t, n / 1000000000)
  store(t + 8, n mod 1000000000)
  result = answer(system(35, real(t), 0))
  core.give_back(t)
  return result
}

fn c_sleep(seconds) {
  wait(seconds * 1000000000)
  return 0
}

fn c_usleep(n) {
  return wait(n * 1000)
}

fn c_getpid() {
  return system(39)
}

fn c_getppid() {
  return answer(system(110))
}

fn c_getuid() {
  return answer(system(102))
}

fn c_geteuid() {
  return answer(system(107))
}

fn c_getgid() {
  return answer(system(104))
}

fn c_read(fd, into, n) {
  core.out_flush()
  return answer(system(0, fd, real(into), n))
}

fn c_write(fd, from, n) {
  core.out_flush()
  return answer(system(1, fd, real(from), n))
}

fn c_close(fd) {
  core.out_flush()
  return answer(system(3, fd))
}

fn c_lseek(fd, offset, from) {
  return answer(system(8, fd, offset, from))
}

fn c_unlink(path) {
  return answer(system(87, real(path)))
}

fn c_rmdir(path) {
  return answer(system(84, real(path)))
}

fn c_access(path, mode) {
  return answer(system(21, real(path), mode))
}

fn c_isatty(fd) {
  about = core.alloc(64)
  n = system(16, fd, 21505, real(about))
  core.give_back(about)
  if n < 0 {
    store32(start.ERRNO, 0 - n)
    return 0
  }
  return 1
}

fn c_getcwd(into, size) {
  if into == 0 {
    if size == 0 {
      size = 4096
    }
    into = memory.c_malloc(size)
  }
  if answer(system(79, real(into), size)) < 0 {
    return 0
  }
  return into
}

fn c_chdir(path) {
  return answer(system(80, real(path)))
}

fn c__exit(code) {
  start.leave_quickly(code)
}

fn c_sysconf(name) {
  if name == 30 {
    return 4096
  }
  if name == 83 or name == 84 {
    return start.processors()
  }
  return answer(-22)
}

fn c_gethostname(into, size) {
  # The system tells several names of 65 bytes each; this is the second.
  names = core.alloc(400)
  n = answer(system(63, real(names)))
  if n == 0 {
    p = names + 65
    i = 0
    while i < size - 1 and load8(p + i) != 0 {
      store8(into + i, load8(p + i))
      i += 1
    }
    store8(into + i, 0)
  }
  core.give_back(names)
  return n
}
