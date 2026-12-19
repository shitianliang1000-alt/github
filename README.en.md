# Kotoba (言葉, "words")

**A programming language anyone can read, and anyone can run safely**

[日本語](README.md) · [Guide](docs/guide.en.md) · [Functions and keywords](docs/reference.md) · [Design](docs/design.en.md)

```kotoba file=power.ktb
# What a month of electricity costs
rate = $0.17/kWh
heater = 1500 W * 6 h
fridge = 150 W * 24 h
daily = heater + fridge

print("energy per day:", daily -> kWh)
print("cost per month:", daily * 30 * rate)
```

```text
energy per day: 12.6 kWh
cost per month: $64.26
```

Kotoba is a new programming language made for **everyone**, not only for programmers.

- **Write in your own language.** Kotoba speaks English, 日本語, 中文, 한국어, Español, Français and Português. `kotoba translate` turns a program into any of the others, and error messages come in all seven. Everyday words work too: `show "hello"` is `print("hello")`.
- **Exact numbers.** `0.1 + 0.2` is `0.3`. Money adds up to the cent.
- **Real units.** Watts times hours is energy; kilometres over hours is speed. Adding `5 km + 3 kg` is an error, not a number.
- **Safe to run.** A program declares at the top which files it reads or writes, and it can do nothing else. `kotoba explain` tells you what a program does before you run it. There is no network access at all.

Kotoba is written in Rust with no dependencies.

## Why a new language, and why now

**1. Code is increasingly written by AI.**
According to GitHub's Octoverse 2026, AI agents opened 110 million pull requests, more than 40% of all pull requests in September 2026. What matters now is less how fast code can be written, and more whether **people can read it, check it and run it safely**. Kotoba puts readable code, and knowing what a program will do before it runs, at the center of the language.

**2. Most people who write code are not native English speakers.**
GitHub now counts more than 225 million developers, yet the keywords and error messages of almost every language are English only. In Kotoba you write in your own language, and `kotoba translate` lets people share the same program across languages.

**3. Everyday calculations are full of money and units.**
Electricity bills, splitting a dinner bill, budgets, recipes, travel plans. Spreadsheets know nothing about units, and most programming languages say `0.1 + 0.2` is `0.30000000000000004`. Kotoba keeps numbers exact and understands units.

Sources: [GitHub Blog — Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/) · [Visual Studio Magazine](https://visualstudiomagazine.com/articles/2026/10/29/github-octoverse-agents-started-more-than-40-percent-of-september-pull-requests.aspx) · [@IT (Japanese)](https://atmarkit.itmedia.co.jp/ait/articles/2610/31/news006.html)

## Kotoba in 30 seconds

### Write in your language, share in theirs

```kotoba file=passed.ktb
scores = [72, 95, 58, 81]
passed = filter(scores, s => s >= 60)
print("{len(passed)} students passed")
```

```text
$ kotoba passed.ktb
3 students passed
$ kotoba translate passed.ktb --to ja
scores = [72, 95, 58, 81]
passed = 絞り込み(scores, s => s >= 60)
表示("{長さ(passed)} students passed")
```

Keywords and function names are translated; the names you chose stay as they are. The translation behaves exactly like the original (the tests check this in all seven languages).

### Exact numbers

```kotoba
print(0.1 + 0.2)
print(0.1 + 0.2 == 0.3)
print(1 / 3 * 3)
print(2 ^ 100)
```

```text
0.3
true
1
1267650600228229401496703205376
```

### Units

```kotoba
print(42.195 km / (2 h + 30 min))
print(25 °C -> °F)
print(2 cup -> mL)
print($80 - 15%)
```

```text
16.878 km/h
77°F
473.176473 mL
$68
```

A calculation whose units do not fit stops right there:

```kotoba
print(5 km + 3 kg)
```

```text
error[unit]: units do not match: 5 km (length) and 3 kg (mass) cannot be added
  --> example.ktb:1:7
  |
1 | print(5 km + 3 kg)
  |       ^^^^^^^^^^^
```

### Safe to run

A program that reads files says which folder it reads. With `data/expenses.csv` holding

```csv file=data/expenses.csv
date,item,amount
2026-12-01,groceries,$32.00
2026-12-02,bus,$8.40
2026-12-03,groceries,$15.00
```

this program asks for nothing more than reading `./data`:

```kotoba file=budget.ktb
needs files.read "./data"

rows = read_csv("./data/expenses.csv")
print("spent this month:", sum(rows, r => r.amount))
```

```text
$ kotoba explain budget.ktb
budget.ktb (4 lines, written in English)

■ Permissions (needs)
  • read files: ./data  (/home/you/project/data)

■ When run
  • reads files
  • prints to the screen
  network: never (Kotoba has no network access)

■ Tests
  0 (run with: kotoba test budget.ktb)
$ kotoba --allow budget.ktb
spent this month: $55.40
```

Run `kotoba budget.ktb` in a terminal and it lists the permissions and asks whether to allow them (use `--allow` in scripts). Reaching outside with `../`, or writing a file that was never declared, stops the program. A program that forgot to declare a permission is caught before it runs:

```kotoba file=diary.ktb
print(read_text("./diary.txt"))
```

```text
$ kotoba diary.ktb
error[permission]: using read_text requires declaring a permission (read files)
  --> diary.ktb:1:7
  |
1 | print(read_text("./diary.txt"))
  |       ^^^^^^^^^
  = hint: add at the top of the file: needs files.read "."
not run: 1 problem found.
```

Even when an AI wrote the program, `kotoba explain` shows which files it touches before anything runs.

## Getting started

You need neither Rust nor Visual Studio: paste one line into a terminal.

macOS and Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.ps1 | iex
```

This downloads the ready-made kotoba for your computer from the latest GitHub release, checks it against its SHA-256 checksum, puts it in `~/.kotoba/bin` (on Windows, `%LOCALAPPDATA%\kotoba\bin`) and adds that folder to PATH. It works on Linux and Windows (x64 and ARM64) and on macOS (Apple silicon and Intel), and speaks the language of your computer. [install.sh](install.sh) and [install.ps1](install.ps1) are short enough to read before you run them; their first lines also say how to remove Kotoba.

With Rust (1.74 or later) you can build it from source instead:

```bash
cargo install --git https://github.com/shitianliang1000-alt/github kotoba
```

From a clone, `cargo build --release` builds `target/release/kotoba`.

```bash
kotoba
```

starts the interactive mode: try one line at a time, and read about any function with `:help sort`.

| Command | What it does |
|---|---|
| `kotoba file.ktb` | run a program |
| `kotoba test` | run the `test` blocks (every file in the folder) |
| `kotoba check file.ktb` | find mistakes without running (undefined names, missing permissions, …) |
| `kotoba explain file.ktb` | explain what a program does (permissions, effects, units, tests) |
| `kotoba fix file.ktb` | mend mistakes (misspelled names, missing permissions, …; `--ai` asks an AI too) |
| `kotoba translate file.ktb --to ja` | translate to ja, en, zh, ko, es, fr or pt |
| `kotoba eval "1500 W * 3 h -> kWh"` | calculate right away |
| `kotoba help sort` | read about a function or keyword |

Exit codes: 0 success, 1 an error or a failing test, 2 wrong usage, 3 permission not given.

### Try it in the browser

The playground in [web/](web/README.md) runs Kotoba in the browser, compiled to WebAssembly. Pick an example and press Run, Test, Explain or Translate; programs are sent nowhere. The page speaks all seven languages too: it opens in the visitor's own, with an example written in it. `node web/build.mjs` builds it as one HTML file you can pass around.

## Learn more

- [Guide](docs/guide.en.md): numbers, units, text, lists, conditions and `match`, loops, functions, classes, errors, tests, files and permissions, translation, everyday words, `kotoba fix`
- [Functions and keywords](docs/reference.md): their names in seven languages, with tested examples
- [Design](docs/design.en.md): why the language is the way it is
- [examples/](examples): electricity bill, splitting a bill, household budget, recipe, travel budget, a lending library (classes), everyday Japanese wording, and a first program in each of the seven languages

Every code example on this page is run by the tests (`cargo test`), which check that it prints exactly what is shown.

## License

Use it under either [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), as you prefer.
