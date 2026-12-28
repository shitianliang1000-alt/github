# Lang

**A programming language anyone can read, and anyone can run safely**

[日本語](README.md) · [Guide](docs/guide.en.md) · [Functions and keywords](docs/reference.md) · [Design](docs/design.en.md)

```lang file=power.lang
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

Lang is a new programming language made for **everyone**, not only for programmers.

- **Write in your own language.** Lang speaks English, 日本語, 中文, 한국어, Español, Français and Português. `lang translate` turns a program into any of the others, and error messages come in all seven. Everyday words work too: `show "hello"` is `print("hello")`.
- **Exact numbers.** `0.1 + 0.2` is `0.3`. Money adds up to the cent.
- **Real units.** Watts times hours is energy; kilometres over hours is speed. Adding `5 km + 3 kg` is an error, not a number.
- **Safe to run.** A program declares at the top which files it reads or writes, and it can do nothing else. `lang explain` tells you what a program does before you run it. There is no network access at all.

The `lang` command is written in Lang itself. Its compiler compiles itself, and turns programs into WebAssembly or into executable files for Linux ([more](bootstrap/README.md)). At first Lang was written in Rust. That version is still here, to check that both give the same results.

## First steps

1. [Try it in the browser](#try-it-in-the-browser): pick an example and press Run
2. [Guide](docs/guide.en.md): numbers, units, lists, functions, classes, tests, permissions
3. [examples/](examples): electricity bills, splitting a bill, household accounts, recipes, travel budgets
4. [Reference](docs/reference.md): every function and keyword in seven languages

## Speed

These are programs in Lang that the new compiler made into executable files, and the same programs in Python (start to finish; Linux, four processors of an Intel Xeon at 2.3 GHz, Python 3.13).

| program | what it does | Lang | Python | |
|---|---|---:|---:|---:|
| `calls` | a function called about 11 million times | 15 ms | 307 ms | 21 × |
| `loops` | a loop over whole numbers, about 36 million rounds | 108 ms | 1,916 ms | 18 × |
| `records` | 2 million payments between maps | 52 ms | 895 ms | 17 × |
| `start` | prints one word | 1.2 ms | 12 ms | 9.9 × |
| `lists` | primes with a sieve of 5 million items | 57 ms | 562 ms | 9.8 × |
| `digits` | numbers with thousands of digits | 4.8 ms | 21 ms | 4.4 × |
| `functions` | map, filter and sorted with a million numbers | 132 ms | 399 ms | 3.0 × |
| `words` | counting 200,000 words | 44 ms | 110 ms | 2.5 × |

Calculations with matrices, the kind that AI needs, are compared with NumPy (2.5.3) as well.

| program | what it does | Lang | NumPy | Python alone |
|---|---|---:|---:|---:|
| `attention` | the calculation inside a language model (6 layers of a Transformer) | 309 ms | 648 ms | |
| `neural` | training a small neural network | 37 ms | 130 ms | 2,021 ms |
| `vectors` | functions of a million numbers, 20 times | 63 ms | 410 ms | 4,925 ms |
| `product` | products of 1000 × 1000 matrices, 20 times | 152 ms | 285 ms | |

Single operations are closer, and NumPy is faster at some of them ([in detail](docs/matrices.en.md#how-fast-it-is)). Compiling takes 0.05 to 0.1 s per program on top of that. Reproduce: `node bench/run.mjs build/stage3.wasm` (it also checks that the output matches the Python versions).

The `lang` command carries out a program step by step. That is slower than this, and for programs with many loops slower than Python too. Once the new compiler does everything the `lang` command does, it will replace it.

## Why a new language, and why now

**1. Code is increasingly written by AI.**
According to GitHub's Octoverse 2026, AI agents opened 110 million pull requests, more than 40% of all pull requests in September 2026. What matters now is less how fast code can be written, and more whether **people can read it, check it and run it safely**. Lang puts readable code, and knowing what a program will do before it runs, at the center of the language.

**2. Most people who write code are not native English speakers.**
GitHub now counts more than 225 million developers, yet the keywords and error messages of almost every language are English only. In Lang you write in your own language, and `lang translate` lets people share the same program across languages.

**3. Everyday calculations are full of money and units.**
Electricity bills, splitting a dinner bill, budgets, recipes, travel plans. Spreadsheets know nothing about units, and most programming languages say `0.1 + 0.2` is `0.30000000000000004`. Lang keeps numbers exact and understands units.

Sources: [GitHub Blog — Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/) · [Visual Studio Magazine](https://visualstudiomagazine.com/articles/2026/10/29/github-octoverse-agents-started-more-than-40-percent-of-september-pull-requests.aspx) · [@IT (Japanese)](https://atmarkit.itmedia.co.jp/ait/articles/2610/31/news006.html)

## Lang in 30 seconds

### Write in your language, share in theirs

```lang file=passed.lang
scores = [72, 95, 58, 81]
passed = filter(scores, s => s >= 60)
print("{len(passed)} students passed")
```

```text
$ lang passed.lang
3 students passed
$ lang translate passed.lang --to ja
scores = [72, 95, 58, 81]
passed = 絞り込み(scores, s => s >= 60)
表示("{長さ(passed)} students passed")
```

Keywords and function names are translated; the names you chose stay as they are. The translation behaves exactly like the original (the tests check this in all seven languages).

### Exact numbers

```lang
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

```lang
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

```lang
print(5 km + 3 kg)
```

```text
error[unit]: units do not match: 5 km (length) and 3 kg (mass) cannot be added
  --> example.lang:1:7
  |
1 | print(5 km + 3 kg)
  |       ^^^^^^^^^^^
```

### Windows in a few lines

```lang compiled-only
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

The program above is all of “Split the bill”. The results change while somebody types, and Lang takes care of the layout. Buttons and sliders have [the design of the device](docs/windows.en.md#the-look-of-each-device) that the window is opened on, be it an iPhone (as in the pictures), Android, a Mac or Windows. A photo or a drawing is one line more. And [the design is up to you](docs/windows.en.md#design), if you like: colors by their code such as `"#24504b"`, fonts, sizes, corners and spaces ([a calculator](examples/windows/calculator.lang)). The other window is a [recipe for pancakes](examples/windows/pancakes.lang): it says how much of everything is needed for the number of people. A window opens in the browser, or becomes one HTML file to give to others ([programs with windows](docs/windows.en.md)). So far only the [new compiler](bootstrap/README.md) can do this; it comes to the `lang` command when that is replaced.

### Safe to run

A program that reads files says which folder it reads. With `data/expenses.csv` holding

```csv file=data/expenses.csv
date,item,amount
2026-12-01,groceries,$32.00
2026-12-02,bus,$8.40
2026-12-03,groceries,$15.00
```

this program asks for nothing more than reading `./data`:

```lang file=budget.lang
needs files.read "./data"

rows = read_csv("./data/expenses.csv")
print("spent this month:", sum(rows, r => r.amount))
```

```text
$ lang explain budget.lang
budget.lang (4 lines, written in English)

■ Permissions (needs)
  • read files: ./data  (/home/you/project/data)

■ When run
  • reads files
  • prints to the screen
  network: never (Lang has no network access)

■ Tests
  0 (run with: lang test budget.lang)
$ lang --allow budget.lang
spent this month: $55.40
```

Run `lang budget.lang` in a terminal and it lists the permissions and asks whether to allow them (use `--allow` in scripts). Reaching outside with `../`, or writing a file that was never declared, stops the program. A program that forgot to declare a permission is caught before it runs:

```lang file=diary.lang
print(read_text("./diary.txt"))
```

```text
$ lang diary.lang
error[permission]: using read_text requires declaring a permission (read files)
  --> diary.lang:1:7
  |
1 | print(read_text("./diary.txt"))
  |       ^^^^^^^^^
  = hint: add at the top of the file: needs files.read "."
not run: 1 problem found.
```

Even when an AI wrote the program, `lang explain` shows which files it touches before anything runs.

## Getting started

Paste one line into a terminal. Nothing else has to be installed.

macOS and Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.ps1 | iex
```

This downloads the ready-made lang for your computer from the latest GitHub release, checks it against its SHA-256 checksum, puts it in `~/.lang` (on Windows, `%LOCALAPPDATA%\lang`) and adds it to PATH. It works on Linux and Windows (x64 and ARM64) and on macOS (Apple silicon and Intel), and speaks the language of your computer. For Linux on x64 it is about 2 MB; for the others about 50 MB, because the Node.js that runs it comes along. [install.sh](install.sh) and [install.ps1](install.ps1) are short enough to read before you run them; their first lines also say how to remove Lang.

You can also build it from source. With Python 3 and Node.js, `sh bootstrap/build.sh` in a clone makes `build/lang` (for Linux on x64) and `build/lang.wasm` ([more](bootstrap/README.md)).

```bash
lang
```

starts the interactive mode: try one line at a time, and read about any function with `:help sort`.

| Command | What it does |
|---|---|
| `lang file.lang` | run a program |
| `lang test` | run the `test` blocks (every file in the folder) |
| `lang check file.lang` | find mistakes without running (undefined names, missing permissions, …) |
| `lang explain file.lang` | explain what a program does (permissions, effects, units, tests) |
| `lang fix file.lang` | mend mistakes (misspelled names, missing permissions, …; `--ai` asks an AI too) |
| `lang translate file.lang --to ja` | translate to ja, en, zh, ko, es, fr or pt |
| `lang eval "1500 W * 3 h -> kWh"` | calculate right away |
| `lang help sort` | read about a function or keyword |

Exit codes: 0 success, 1 an error or a failing test, 2 wrong usage, 3 permission not given.

### Try it in the browser

The playground in [web/](web/README.md) is a page that works inside your browser alone. Write a program on the left, and the result on the right changes while you write, windows included. When you don't know what you can write, open Parts and choose from the drawings: what you choose goes in where the cursor is. The page suggests words, shows how to mend a mistake, and finds out by itself which of the seven languages a program is in. Programs are sent nowhere. The page speaks all seven languages too: it opens in the visitor's own, with an example written in it. Once `sh bootstrap/build.sh` has built the compiler, `node web/build.mjs` makes one HTML file of it that you can pass around.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/playground-dark.png">
  <img src="docs/images/playground.png" alt="The playground: a program for a savings plan on the left with the library of parts below it, and its window on the right, saying 12 months at $50 a month">
</picture>

### Write it in VS Code

The [extension for VS Code](editors/vscode/README.md#english) suggests the words you can write, shows how to mend a mistake where it is made, and runs a program when you press ▷, even without the `lang` command. The book at the top right opens the library of parts and words. A program with windows opens them beside it, and they change as you change the program. Download `lang.vsix` from the releases and choose it under "…" → "Install from VSIX…" in the Extensions view, or install it with this line.

```bash
code --install-extension lang.vsix
```

## Learn more

- [Guide](docs/guide.en.md): numbers, units, text, lists, conditions and `match`, loops, functions, classes, errors, tests, files and permissions, translation, everyday words, `lang fix`
- [Functions and keywords](docs/reference.md): their names in seven languages, with tested examples
- [Units](docs/units.md): their signs, and their names in seven languages
- [What's new](docs/whatsnew.en.md): what each version brings
- [Specification](docs/spec.en.md): exactly what a program means
- [Compatibility](docs/compatibility.en.md): what will stay the same, and how anything else may change
- [Design](docs/design.en.md): why the language is the way it is
- [Programs with windows](docs/windows.en.md): fields, buttons, tables, charts, pictures, colors and design
- [Matrices and vectors](docs/matrices.en.md): statistics and AI calculations
- [Programs in Python and C](docs/scripts.en.md): `lang prices.py` runs them, with errors in the words of that language
- [From JavaScript](docs/javascript.en.md): two ways to run Lang from a web page or a Node.js program
- [Lang in Lang](bootstrap/README.md): how Lang compiles itself, starting from Python and without Rust
- [examples/](examples): electricity bill, splitting a bill, train fares and season tickets, household budget, recipe, travel budget, a lending library (classes), everyday Japanese wording, a first program in each of the seven languages, and [with windows](examples/windows): splitting a bill, electricity, things to do, household accounts

Every code example on this page is run by the tests (`node tests/docs.mjs build/lang`), which check that it prints exactly what is shown.

## Taking part

Reports of mistakes, wishes and better wording are all welcome, and there is something to do for people who do not program. See [how to contribute](.github/CONTRIBUTING.md#english). For mistakes that touch safety, please use [this way](.github/SECURITY.md).

## License

Use it under either [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), as you prefer.
