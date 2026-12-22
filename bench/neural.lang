# Trains a small neural network to tell which points of a square lie in a
# circle: two layers, and 1000 steps downhill.
let points = 400
let hidden = 16
let rate = 0.5

# 400 points on a grid, and for each 1 if it lies in the circle.
let x = matrix(map(0..399, i => [(i mod 20) / 10 - 0.95, floor(i / 20) / 10 - 0.95]))
let y = matrix(map(x, p => [num(p[1] ^ 2 + p[2] ^ 2 < 0.5)]))

# The first weights come from a formula, so that every run is the same.
w1 = matrix(map(1..2, i => map(1..hidden, j => sin(7 * i + 3 * j))))
b1 = vector(map(1..hidden, j => cos(j)))
w2 = matrix(map(1..hidden, j => [sin(5 * j)]))
b2 = 0

repeat 1000 {
  # Forward: what the network says.
  h = tanh(x @ w1 + b1)
  p = sigmoid(h @ w2 + b2)

  # Backward: how much each weight has to do with what is wrong.
  wrong = (p - y) / points
  back = wrong @ transpose(w2) * (1 - h * h)
  w2 -= rate * (transpose(h) @ wrong)
  b2 -= rate * sum(wrong)
  w1 -= rate * (transpose(x) @ back)
  b1 -= rate * column_sums(back)
}

loss = -avg(y * log(p) + (1 - y) * log(1 - p))
right = sum(map(1..points, i => num((p[i][1] > 0.5) == (y[i][1] == 1))))
print("loss {round(loss, 6)}, {right} of {points} points right")
