<img src="editors/vscode/assets/icon.svg" width="112" height="112" alt="">

# Osumium

**A programming language anyone can read, and look through before running it**

[日本語](README.md) · [Guide](docs/guide.en.md) · [Let an AI write it](docs/ai.en.md) · [Functions and keywords](docs/reference.md) · [Design](docs/design.en.md)

Osumium is made for the small programs of every day: calculations with money, units and dates, and adding up CSV files. Whether you write a program yourself or let an AI write it, you can **read it, check it, and run it on your own computer**.

- **Write in your own language.** Osumium speaks English, 日本語, 中文, 한국어, Español, Français and Português. `osumium translate` turns a program into any of the others, and error messages come in all seven.
- **Exact numbers.** `0.1 + 0.2` is `0.3`. Money adds up to the cent.
- **Units and dates.** Watts times hours is energy; kilometres over hours is speed. Adding `5 km + 3 kg` is an error, not a number.
- **Look first, then run.** `osumium explain` says which files a program reads and writes, before it runs. You can also settle which folders it can use. There is no network access at all.

## From start to end: household accounts

What was spent this month is in `data/expenses.csv`:

```csv file=data/expenses.csv
date,shop,category,amount
2026-12-01,Supermarket,food,$32.80
2026-12-02,Bus,travel,$8.40
2026-12-05,Supermarket,food,$41.15
2026-12-08,Cinema,fun,$19.00
2026-12-12,Bakery,food,$6.40
```

**1. Ask.** An AI does not have to see what you spent. The line with the names of the columns is enough, and the wish: “add up each category, the largest first”. What you ask for is a program, not the answer ([how to ask, and the text that teaches an AI Osumium](docs/ai.en.md)). You can just as well write it yourself.

**2. Read.** This is the program:

```osumium file=expenses.os
# What was spent in each category, the largest amount first
rows = read_csv("data/expenses.csv")
totals = group(rows, row => row.category, part => sum(part.amount))

table(sorted(totals, amount => amount, "desc"))
print("Together:", sum(totals))
```

**3. Check.** You can see what a program does before it runs.

```text
$ osumium explain expenses.os
expenses.os (6 lines, written in English)

■ Files and environment variables
  • read files: data/expenses.csv

■ When run
  • reads files
  • prints to the screen
  network: never (Osumium has no network access)

■ Tests
  0 (run with: osumium test expenses.os)
```

**4. Run.** Your computer does the adding up, not the AI, and your expenses are sent nowhere.

```text
$ osumium expenses.os
food    $80.35
fun     $19.00
travel   $8.40
Together: $107.75
```

A program that reads and writes files runs as it is: there is no line to write for that, and no question. Look at a program from somebody else with `osumium explain` first. You can also [settle which folders it can use](docs/guide.en.md#settling-the-folders).

## Getting started

There are two ways to install Osumium. Neither needs anything else.

### Open a file

| Computer | Download | How |
|---|---|---|
| Windows 10 or 11 (x64) | [osumium-windows-x64.exe](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-windows-x64.exe) | Open it and follow the pages |
| macOS 13.5 or newer (Apple silicon or Intel) | [osumium-macos.dmg](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-macos.dmg) | Open it, put Osumium into Applications, and open it there |
| Debian or Ubuntu (x64) | [osumium-linux-x64.deb](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-linux-x64.deb) | `sudo apt install ./osumium-linux-x64.deb` |

“Osumium” opens the [playground](#try-it-in-the-browser), a page in your browser where programs run while you write them. In a terminal there is the `osumium` command. On macOS, Osumium asks whether you want the command too when you open it for the first time.

The files do not carry a developer's signature yet, so Windows and macOS stop when they are opened for the first time.

- **Windows:** at “Windows protected your PC”, press “More info”, then “Run anyway”.
- **macOS:** press “Done”, open Privacy & Security in System Settings, and press “Open Anyway” further down ([what Apple says about it](https://support.apple.com/102445)).

### Paste one line into a terminal

macOS and Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/install.ps1 | iex
```

This downloads the ready-made osumium for your computer from the latest GitHub release, checks it against its SHA-256 checksum, puts it in `~/.osumium` (on Windows, `%LOCALAPPDATA%\osumium`) and adds it to PATH. It works on Linux and Windows (x64 and ARM64) and on macOS (Apple silicon and Intel), and speaks the language of your computer. For Linux on x64 it is about 2 MB; for the others about 50 MB, because the Node.js that runs it comes along. [install.sh](install.sh) and [install.ps1](install.ps1) are short enough to read before you run them; their first lines also say how to remove Osumium.

### First steps

```bash
osumium
```

starts the interactive mode: try one line at a time, and read about any function with `:help sort`. You can also build Osumium from source. With Python 3 and Node.js, `sh bootstrap/build.sh` in a clone makes `build/osumium` (for Linux on x64) and `build/osumium.wasm` ([more](bootstrap/README.md)).

| Command | What it does |
|---|---|
| `osumium file.os` | run a program |
| `osumium test` | run the `test` blocks (every file in the folder) |
| `osumium check file.os` | find mistakes without running (undefined names, units that do not fit, …) |
| `osumium explain file.os` | explain what a program does (files, effects, units, tests) |
| `osumium fix file.os` | mend mistakes (misspelled names, forgotten brackets, …; `--ai` asks an AI too) |
| `osumium write "what it should do"` | make a program of ordinary words with an AI on your computer (experimental; the first time, it downloads the AI, about 3 GB; [more](docs/ai.en.md#an-ai-on-your-own-computer)) |
| `osumium translate file.os --to ja` | translate to ja, en, zh, ko, es, fr or pt |
| `osumium eval "1500 W * 3 h -> kWh"` | calculate right away |
| `osumium help sort` | read about a function or keyword |
| `osumium help ai` | print the text that teaches an AI Osumium ([how to use it](docs/ai.en.md)) |

Exit codes: 0 success, 1 an error or a failing test, 2 wrong usage, 3 when the answer was not yes for a program that reads environment variables.

### Try it in the browser

The playground in [web/](web/README.md) is a page that works inside your browser alone. Write a program on the left, and the result on the right changes while you write, windows included. When you don't know what you can write, open Parts and choose from the drawings: what you choose goes in where the cursor is. “Let an AI write it…” among the examples copies the text for an AI, and takes its answer. The page suggests words, shows how to mend a mistake, and finds out by itself which of the seven languages a program is in. Programs are sent nowhere. The page speaks all seven languages too: it opens in the visitor's own, with an example written in it. All of it is one HTML file: download [osumium-playground.html](https://github.com/shitianliang1000-alt/osumium/releases/latest/download/osumium-playground.html) and open it, and it works with nothing installed.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/playground-dark.png">
  <img src="docs/images/playground.png" alt="The playground: a program for a savings plan on the left with the library of parts below it, and its window on the right, saying 12 months at $50 a month">
</picture>

### Write it in VS Code

The [extension for VS Code](editors/vscode/README.md#english) suggests the words you can write, shows how to mend a mistake where it is made, and runs a program when you press ▷, even without the `osumium` command. The book at the top right opens the library of parts and words. A program with windows opens them beside it, and they change as you change the program. Download `osumium.vsix` from the releases and choose it under "…" → "Install from VSIX…" in the Extensions view, or install it with this line.

```bash
code --install-extension osumium.vsix
```

## Osumium in 30 seconds

### Write in your language, share in theirs

```osumium file=passed.os
scores = [72, 95, 58, 81]
passed = filter(scores, s => s >= 60)
print("{len(passed)} students passed")
```

```text
$ osumium passed.os
3 students passed
$ osumium translate passed.os --to ja
scores = [72, 95, 58, 81]
passed = 絞り込み(scores, s => s >= 60)
表示("{長さ(passed)} students passed")
```

Keywords and function names are translated; the names you chose stay as they are. The translation behaves exactly like the original (the tests check this in all seven languages).

Everyday words work too: `show "hello"` is `print("hello")`.

### Exact numbers

```osumium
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

```osumium file=power.os
# What a month of electricity costs
rate = $0.17/kWh
heater = 1500 W * 6 h
fridge = 150 W * 24 h
daily = heater + fridge

print("energy per day:", daily -> kWh)
print("cost per month:", daily * 30 * rate)
print(42.195 km / (2 h + 30 min), 25 °C -> °F, 2 cup -> mL, $80 - 15%)
```

```text
energy per day: 12.6 kWh
cost per month: $64.26
16.878 km/h 77°F 473.176473 mL $68
```

A calculation whose units do not fit stops right there:

```osumium
print(5 km + 3 kg)
```

```text
error[unit]: units do not match: 5 km (length) and 3 kg (mass) cannot be added
  --> example.os:1:7
  |
1 | print(5 km + 3 kg)
  |       ^^^^^^^^^^^
```

### Windows in a few lines

```osumium windows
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
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-split-dark.png">
  <img src="docs/images/window-split.png" width="400" align="top" alt="The window “Split the bill”: the bill is $86.50, the tip 15 percent, and there are 3 people. Below, in large numbers: with the tip $99.48, each person $33.16">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-pancakes-dark.png">
  <img src="docs/images/window-pancakes.png" width="400" align="top" alt="The window “Pancakes”: a drawing of a pile of pancakes with butter and berries, and below it a slider for the number of people, a table of the ingredients, and how to make them">
</picture>

The program above is all of “Split the bill”. The results change while somebody types, and Osumium takes care of the layout. Buttons and sliders have [the design of the device](docs/windows.en.md#the-look-of-each-device) that the window is opened on, be it an iPhone (as in the pictures), Android, a Mac or Windows. A photo or a drawing is one line more. And [the design is up to you](docs/windows.en.md#design), if you like: colors by their code such as `"#24504b"`, fonts, sizes, corners and spaces ([a calculator](examples/windows/calculator.os)). The other window is a [recipe for pancakes](examples/windows/pancakes.os): it says how much of everything is needed for the number of people. A window opens in the browser, or becomes one HTML file to give to others ([programs with windows](docs/windows.en.md)).

### Look first, then run

`osumium explain` says which files a program reads and writes, before it runs. There are no functions for the network, so a program cannot send anywhere what it has read.

To settle which folders a program can use, write a `needs` line at the top. Reaching outside of the folder stops the program:

```osumium file=diary.os
needs files.read "diary"
print(read_text("../secret.txt"))
```

```text
$ osumium diary.os
error[permission]: '../secret.txt' is outside the folders where this program may read files
  --> diary.os:2:7
  |
2 | print(read_text("../secret.txt"))
  |       ^^^^^^^^^^^^^^^^^^^^^^^^^^
  = hint: only diary is allowed; to use another folder, add needs files.read "folder"
```

Tests that find mistakes in a calculation can stand in the program as well ([guide](docs/guide.en.md#tests)).

## Why a new language, and why now

**1. Code is increasingly written by AI.**
According to GitHub's Octoverse 2026, AI agents opened 110 million pull requests, more than 40% of all pull requests in September 2026. What matters now is less how fast code can be written, and more whether **people can read it, check it and run it safely**. Osumium puts readable code, and knowing what a program will do before it runs, at the center of the language.

**2. Most people who write code are not native English speakers.**
GitHub now counts more than 225 million developers, yet the keywords and error messages of almost every language are English only. In Osumium you write in your own language, and `osumium translate` lets people share the same program across languages.

**3. Everyday calculations are full of money and units.**
Electricity bills, splitting a dinner bill, budgets, recipes, travel plans. Spreadsheets know nothing about units, and most programming languages say `0.1 + 0.2` is `0.30000000000000004`. Osumium keeps numbers exact and understands units.

Sources: [GitHub Blog — Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/) · [Visual Studio Magazine](https://visualstudiomagazine.com/articles/2026/10/29/github-octoverse-agents-started-more-than-40-percent-of-september-pull-requests.aspx) · [@IT (Japanese)](https://atmarkit.itmedia.co.jp/ait/articles/2610/31/news006.html)

## Learn more

- [Guide](docs/guide.en.md): numbers, units, text, lists, conditions and `match`, loops, functions, classes, errors, tests, files, translation, everyday words, `osumium fix`
- [Let an AI write it](docs/ai.en.md): the text that teaches an AI Osumium, and what to look at before you run a program
- [Functions and keywords](docs/reference.md): their names in seven languages, with tested examples
- [Units](docs/units.md): their signs, and their names in seven languages
- [What's new](docs/whatsnew.en.md): what each version brings
- [Specification](docs/spec.en.md): exactly what a program means
- [Compatibility](docs/compatibility.en.md): what will stay the same, and how anything else may change
- [Design](docs/design.en.md): why the language is the way it is
- [Programs with windows](docs/windows.en.md): fields, buttons, tables, charts, pictures, colors and design
- [Matrices and vectors](docs/matrices.en.md): statistics and AI calculations
- [Speed](docs/speed.en.md): compared with Python and NumPy
- [Programs in Python and C](docs/scripts.en.md): `osumium prices.py` runs them, with errors in the words of that language
- [From JavaScript](docs/javascript.en.md): two ways to run Osumium from a web page or a Node.js program
- [Osumium in Osumium](bootstrap/README.md): the `osumium` command is written in Osumium itself; how it compiles itself, starting from Python
- [examples/](examples): electricity bill, splitting a bill, train fares and season tickets, household budget, recipe, travel budget, a lending library (classes), everyday Japanese wording, a first program in each of the seven languages, and [with windows](examples/windows): splitting a bill, electricity, things to do, household accounts

Every code example on this page is run by the tests (`node tests/docs.mjs build/osumium`), which check that it prints exactly what is shown.

## Taking part

Reports of mistakes, wishes and better wording are all welcome, and there is something to do for people who do not program. See [how to contribute](.github/CONTRIBUTING.md#english). For mistakes that touch safety, please use [this way](.github/SECURITY.md).

## License

Use it under either [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), as you prefer.
