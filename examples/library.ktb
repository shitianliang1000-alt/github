# A lending library: a class for books, match for late fees,
# a default value, a name given with its argument, and finally.

class Book {
  title
  copies = 1
  lent = 0

  fn on_shelf() {
    return self.copies - self.lent
  }

  fn lend() {
    if self.on_shelf() == 0 {
      error("every copy of {self.title} is out")
    }
    self.lent += 1
  }

  fn give_back() {
    self.lent -= 1
  }

  fn str() {
    return "{self.title}: {self.on_shelf()} of {self.copies} on the shelf"
  }
}

fn late_fee(days_late, per_day = $0.25) {
  return match days_late {
    ..0 => $0
    1..7 => days_late * per_day
    else => $2 + days_late * per_day
  }
}

shelf = [Book("Momo", copies: 2), Book("Matilda")]
for book in shelf {
  print(book)
}

matilda = shelf[2]
matilda.lend()
try {
  matilda.lend()
} catch e {
  print("Sorry:", e)
} finally {
  print(matilda)
}

print("Late fees:", late_fee(0), late_fee(3), late_fee(10))
print("At 50 cents a day:", late_fee(4, per_day: $0.50))

test "lending and giving back" {
  book = Book("Momo", copies: 2)
  book.lend()
  expect book.on_shelf() == 1
  book.give_back()
  expect book.on_shelf() == 2
}

test "late fees" {
  expect late_fee(0) == $0
  expect late_fee(7) == $1.75
  expect late_fee(8) == $4
}
