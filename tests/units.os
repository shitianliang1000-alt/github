# Checks that every unit in docs/units.md is worth what the page says there.
# From the top of the repository:
#
#   osumium tests/units.os
needs files.read "./docs"

let PAGE = "docs/units.md"

# "1000", "0.01" or "10/33".
fn exact(text) {
  parts = split(text, "/")
  if len(parts) == 1 {
    return num(text)
  }
  return num(parts[1]) / num(parts[2])
}

# What 20 of a unit are, by the first cell of its row: "1000 m", "0.01 JPY",
# "JPY", "12" or, for temperatures, "(273.15 + x) × 1 K".
fn twenty(worth) {
  words = split(worth, " ")
  if len(words) > 2 {
    return (num(replace(words[1], "(", "")) + 20) * exact(words[5]) * 1 K
  } else if len(words) == 2 {
    return num("20 {words[2]}") * exact(words[1])
  } else if contains("0123456789", words[1][1]) {
    return 20 * exact(words[1])
  }
  return num("20 {words[1]}")
}

checked = 0
for line in split_lines(read_text(PAGE)) {
  if starts_with(line, "| ") and contains(line, "`") {
    cells = split(line, " | ")
    want = twenty(replace(cells[1], "| ", ""))
    for i, name in split(line, "`") {
      if i mod 2 == 0 {
        amount = num("20 {name}")
        if amount != want {
          error("{PAGE} says that 20 {name} are {want}, and not {amount}")
        }
        checked += 1
      }
    }
  }
}
print("all {checked} names of units are worth what {PAGE} says")
