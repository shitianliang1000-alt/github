# The calculation inside language models: a Transformer of 6 layers reads
# 20 texts of 256 words. Every word is 256 numbers.
let texts = 20
let words = 256
let size = 256
let layers = 6

# Numbers between -1 and 1 from a formula, so that every run is the same.
fn numbers(rows, columns, seed) {
  row = vector(1..columns)
  return sin(transpose(vector(1..rows)) * (row * 0.37 + seed) + seed * row)
}

# Every row with an average of 0 and a spread of 1.
fn even(x) {
  x = x - transpose(row_sums(x)) / size
  return x / sqrt(transpose(row_sums(x * x)) / size + 0.00001)
}

let model = map(1..layers, i => {
  ask: numbers(size, size, i + 0.1) / 16,
  have: numbers(size, size, i + 0.2) / 16,
  give: numbers(size, size, i + 0.3) / 16,
  wide: numbers(size, 4 * size, i + 0.4) / 16,
  back: numbers(4 * size, size, i + 0.5) / 32
})

fn read(x) {
  for layer in model {
    # Attention: how much each word looks at every other one, and what it
    # takes from there.
    looks = softmax(x @ layer.ask @ transpose(x @ layer.have) / sqrt(size))
    x = even(x + looks @ (x @ layer.give))
    # Then two layers of a usual network.
    x = even(x + relu(x @ layer.wide) @ layer.back)
  }
  return x
}

total = 0
for i in 1..texts {
  x = read(even(numbers(words, size, i / 7)))
  total += x[words][1] + avg(abs(x))
}
print(round(total, 6))
