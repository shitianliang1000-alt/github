# Lists: the primes below 5 million, with the sieve of Eratosthenes, and the
# product of two 120 × 120 tables.
fn primes(limit) {
  sieve = [true] * limit
  sieve[1] = false
  i = 2
  while i * i <= limit {
    if sieve[i] {
      j = i * i
      while j <= limit {
        sieve[j] = false
        j += i
      }
    }
    i += 1
  }
  count = 0
  for i in 1..limit {
    if sieve[i] {
      count += 1
    }
  }
  return count
}

fn table(n, seed) {
  rows = []
  for i in 1..n {
    row = []
    for j in 1..n {
      push(row, (i * seed + j) mod 100)
    }
    push(rows, row)
  }
  return rows
}

fn product(a, b) {
  n = len(a)
  out = []
  for i in 1..n {
    row = []
    for j in 1..n {
      total = 0
      for k in 1..n {
        total += a[i][k] * b[k][j]
      }
      push(row, total)
    }
    push(out, row)
  }
  return out
}

print(primes(5000000))
c = product(table(120, 3), table(120, 7))
print(c[1][1], c[120][120], sum(c.map(row => sum(row))))
