# Loops and whole numbers: the longest Collatz chain below 300,000.
fn longest(limit) {
  best = 0
  best_n = 0
  for n in 1..limit {
    steps = 1
    x = n
    while x != 1 {
      if x mod 2 == 0 {
        x = x / 2
      } else {
        x = 3 * x + 1
      }
      steps += 1
    }
    if steps > best {
      best = steps
      best_n = n
    }
  }
  return [best_n, best]
}
print(longest(300000))
