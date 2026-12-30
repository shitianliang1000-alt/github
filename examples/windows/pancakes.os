# Pancakes, for as many as there are at breakfast. The picture is a drawing in
# a file of its own; photos work just the same.

needs files.read "photos"

let FOR_ONE = {"Flour": 60 g, "Milk": 75 ml, "Eggs": 1/2, "Sugar": 8 g, "Butter": 5 g}

window "Pancakes" {
  color("orange")
  image("photos/pancakes.svg", "A pile of pancakes with butter, syrup and berries")
  people = slider("People", 1..8, 2)
  table(map(keys(FOR_ONE), name => {Ingredient: name, Amount: FOR_ONE[name] * people}))
  card "How to make them" {
    print "Whisk everything until smooth, and let it rest for ten minutes."
    print "Bake {3 * people} small pancakes: two minutes on one side, one on the other."
  }
}
