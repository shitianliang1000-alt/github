# Household accounts: reads a CSV file and shows it as charts and a table. What
# you add goes into the file as well. In this folder: osumium budget.os

needs files.read "./data"
needs files.write "./data"

file = "data/spending.csv"
records = read_csv(file)

fn month_of(one) { return one.date.year_month }

fn total(records) { return sum(records, one => one.amount) }

window "Overview" {
  months = group(records, month_of, total)
  month = select("Month", keys(months), keys(months)[-1])
  shown = filter(records, one => month_of(one) == month)

  show_big("Spent", months[month])
  heading("What it was for")
  chart(group(shown, one => one.category, total))
  heading("Month by month")
  line_chart(months)
  heading("Records")
  table(shown)
}

window "Add" {
  date = input("Date", today())
  category = select("Category", ["Home", "Food", "Travel", "Energy", "Fun"])
  what = input("What")
  amount = input("Amount", $0)
  button "Add" {
    push(records, {date: date, category: category, what: what, amount: amount})
    records = sorted(records, one => one.date)
    write_csv(file, records)
    reset("What")
    reset("Amount")
    print "Added {amount} for {category}."
  }
}
