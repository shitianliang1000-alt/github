# Big whole numbers: the sum of the digits of 3000!, and 2 ^ 20000.
fn factorial_of(n) {
  result = 1
  for i in 2..n {
    result = result * i
  }
  return result
}

fn digit_sum(n) {
  total = 0
  for c in str(n) {
    total += num(c)
  }
  return total
}

print(digit_sum(factorial_of(3000)))
print(digit_sum(2 ^ 20000))
