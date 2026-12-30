# Osumium in one minute.  Run me:  osumium hello.os

name = "world"
print("Hello, {name}!")

# Decimals are exact: no 0.30000000000000004 surprises.
print(0.1 + 0.2)
print(0.1 + 0.2 == 0.3)

# Numbers carry units, and units convert themselves.
print(60 km/h * 90 min)
print(2 cup -> mL)
print(round((2 h + 35 min) / 42.195 km -> min/km, 2))

# Percentages work the way people use them.
price = $80
print(price + 8%)
print(price - 25%)

# Lists start at 1, like counting.
fruits = ["apple", "banana", "cherry"]
print(fruits[1], fruits[-1], len(fruits))

fn shout(word) {
  upper(word) + "!"
}

for f in fruits {
  print(shout(f))
}

test "tax on a price" {
  expect $80 + 8% == $86.40
}

test "lists start at 1" {
  expect fruits[1] == "apple"
}
