# Functions of a million numbers at once, 20 times.
let x = vector(1..1000000) / 1000000

total = 0
for i in 1..20 {
  let y = exp(-x * i) * sin(x * 10) + sqrt(x)
  let z = tanh(y) / (1 + x * x)
  total += y @ z / len(x) + max(z) - sum(y) / len(x)
}
print(round(total, 6))
