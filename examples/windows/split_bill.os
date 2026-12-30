# Splits a bill: type what it costs, and see what each person pays.
# osumium split_bill.os opens the window in your browser.

window "Split the bill" {
  bill = input("Bill", $86.50)
  tip = slider("Tip (%)", 0..30, 15)
  people = slider("People", 1..12, 3)

  total = round(bill * (100 + tip) / 100, 2)
  row {
    show_big("With the tip", total)
    show_big("Each person", ceil(total / people * 100 / $1) / 100 * $1)
  }
}
