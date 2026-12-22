# Scale a recipe for any number of people, and convert it to metric.

serves = 4
recipe = [
  {item: "flour", amount: 2 cup},
  {item: "milk", amount: 1.5 cup},
  {item: "butter", amount: 4 tbsp},
  {item: "sugar", amount: 3 tbsp},
  {item: "salt", amount: 0.5 tsp},
]

fn scaled(r, people) {
  return {item: r.item, amount: r.amount * people / serves}
}

people = 6
print("For {people} people:")
for r in recipe {
  s = scaled(r, people)
  print("  {s.item}: {round(s.amount -> mL)}")
}

oven = 350 °F
print("Oven: {round(oven -> °C)}")

test "doubling a recipe" {
  expect scaled(recipe[1], 8).amount == 4 cup
}

test "cups to millilitres" {
  expect round(1 cup -> mL) == 237 mL
}
