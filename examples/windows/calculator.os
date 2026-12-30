# A calculator. The program itself says how it looks: docs/windows.en.md has
# more about that. Numbers are exact: 0.1 + 0.2 is 0.3, and 1 ÷ 3 × 3 is 1.

total = 0
sign = "+"
typed = ""

fn press(key) {
  if key in "0123456789." {
    if sign == "=" { total = 0; sign = "+" }
    if key != "." or not ("." in typed) { typed = typed + key }
  } else if key == "C" {
    total = 0
    sign = "+"
    typed = ""
  } else {
    if typed != "" { total = calculate(number(typed)) }
    typed = ""
    sign = key
  }
}

fn calculate(x) {
  return match sign {
    "+" => total + x
    "−" => total - x
    "×" => total * x
    "÷" => total / x
  }
}

window("Calculator", columns: 4, gap: 10, width: 336, background: "#24504b") {
  shown = "{round(total, 9)}"
  if typed != "" { shown = typed }
  print(shown, size: 40, font: "mono", align: "right", width: 100%,
    background: "#c8d8b8", text_color: "#1c2b1a", corners: 10, padding: [18, 20])

  design(button, size: 22, height: 62, corners: 16, shadow: 3, background: "#f4f7f2", text_color: "#1d3b37")
  for key in ["7", "8", "9", "÷", "4", "5", "6", "×", "1", "2", "3", "−"] {
    button(key) { press(key) }
  }
  button("C", background: "#8fb5ae") { press("C") }
  button("0") { press("0") }
  button(".") { press(".") }
  button("+") { press("+") }
  button("=", width: 100%, background: "#ff7a59") { press("=") }
}
