# Multiplies two matrices of 250 by 250 the way it is written on paper: with
# three loops, and lists for the rows.
let size = 250

let a = map(1..size, i => map(1..size, j => (i * j) mod 17 - 8))
let b = map(1..size, i => map(1..size, j => (i + 2 * j) mod 19 - 9))

let c = []
for i in 1..size {
  let row = []
  for j in 1..size {
    total = 0
    for k in 1..size {
      total += a[i][k] * b[k][j]
    }
    push(row, total)
  }
  push(c, row)
}
print(c[1][1], c[size][size], sum(map(c, row => sum(row, n => n * n))))
