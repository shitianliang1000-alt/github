# Built-in functions that take matrices and other values too, for programs
# that use matrices. For the other values prelude.os does the work.

import "core"
import "matrix"
import "prelude"

fn abs(n) {
  if core.rt_is_matrix(n) {
    return matrix.sizes(n)
  }
  return prelude.abs(n)
}

fn sum(items) {
  if is_one_matrix(items) {
    return matrix.sum(items[1])
  }
  return prelude.sum(with_list(items))
}

fn avg(items) {
  if is_one_matrix(items) {
    return matrix.average(items[1])
  }
  return prelude.avg(with_list(items))
}

# max(m) is the largest number of a matrix, and max(m, n) has the larger one
# of the two at every place.
fn max(items) {
  if is_one_matrix(items) {
    return matrix.largest(items[1])
  }
  if is_pair(items) {
    return matrix.larger(items[1], items[2])
  }
  return prelude.max(with_list(items))
}

fn min(items) {
  if is_one_matrix(items) {
    return matrix.smallest(items[1])
  }
  if is_pair(items) {
    return matrix.smaller(items[1], items[2])
  }
  return prelude.min(with_list(items))
}

fn is_one_matrix(items) {
  return len(items) == 1 and core.rt_is_matrix(items[1])
}

fn is_pair(items) {
  if len(items) != 2 or prelude.is_function(items[2]) {
    return false
  }
  return core.rt_is_matrix(items[1]) or core.rt_is_matrix(items[2])
}

# sum(m, f) gives f the rows of m, or the numbers of a vector.
fn with_list(items) {
  if len(items) > 0 and core.rt_is_matrix(items[1]) {
    items[1] = matrix.items(items[1])
  }
  return items
}
