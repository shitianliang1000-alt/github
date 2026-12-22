# Multiplies matrices of 1000 by 1000 numbers, 20 times.
let size = 1000

let row = vector(1..size)
let column = transpose(row)
let a = sin(column * 0.7 + row * row * 0.001)
x = cos(column * row * 0.013)

repeat 20 {
  x = a @ x / 25
}
print(shape(x), round(sum(abs(x)), 3))
