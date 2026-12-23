# raw
# The functions of sys/stat.h.

import "system"

fn c_mkdir(path, mode) {
  return system.answer(system(83, real(path), mode))
}

fn c_stat(path, into) {
  return system.answer(system(4, real(path), real(into)))
}

fn c_fstat(fd, into) {
  return system.answer(system(5, fd, real(into)))
}

fn c_chmod(path, mode) {
  return system.answer(system(90, real(path), mode))
}
