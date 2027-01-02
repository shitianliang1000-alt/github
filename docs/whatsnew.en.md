# What's new

[日本語](whatsnew.ja.md)

Every version of Osumium gets a section here: what is new, which mistakes were mended, and [which meanings changed](compatibility.en.md#when-a-meaning-has-to-change), with what to write instead.

## The next version (not out yet)

- **Japanese in sentences.** 116 things can be said in Japanese sentences, most of them in more than one way: `今月の明細を費目ごとに分け、金額を合計する` (put this month's rows together by category and add up the amounts), `果物の一覧から、重複を取り除く` (take repeats out of the list of fruit). A table [lists them all](sentences.ja.md), in Japanese. The messages in Japanese are written anew.
- **Files can be used as they are (a change of meaning).** Reading and writing files no longer needs a line such as `needs files.read "./data"`, and Osumium no longer asks before such a program runs. A program that has these lines can use only the folders in them, as before; only the question is gone. `osumium explain` shows beforehand which files a program uses. Environment variables still need their line, and Osumium still asks ([more](spec.en.md#files-and-environment-variables)).
- **A word that is taken.** `そうでなければ` is now a keyword (`else`). A program that has it as a name needs another one, or `` `そうでなければ` ``.
- **Mistakes that were mended.** `1秒待つ` (wait for a second) did not wait. `点数を合計する` was an error once a variable was called `合計`.

## 0.1.1

- **Japanese closer to how people write it.** Conditions such as `点が60以上なら`, steps such as `点数を並べ替えて表示する`, orders such as `多い順に`, sums for each of something such as `費目ごとに合計する`, and permissions such as `「./data」を読む許可が必要` run as they are. They mean the same as the usual form, which `osumium fix --standard` shows ([more](guide.ja.md#文の書き方), in Japanese).
- **A program from ordinary words (experimental).** `osumium write "show me the times table for 7"` lets an AI on your own computer write the program, checks it, shows it with what it could do, and asks before it runs. The AI is downloaded by itself the first time (about 3 GB; [more](ai.en.md#an-ai-on-your-own-computer)). `osumium fix --ai` can use the same AI.

## 0.1.0

This is the first version.

### In short

- A language for everyday calculations that anyone can read. Keywords, functions and messages come in seven languages.
- Numbers are exact. Units and money are part of a number.
- A program declares which files it touches, and can touch nothing else.
- One `osumium` command for Linux, macOS and Windows that needs nothing else, a playground in the browser, and an extension for VS Code.
- For the curious: Osumium is written in Osumium, and its compiler compiles itself.

### The language

- **Exact numbers.** `0.1 + 0.2` is `0.3`, `1 / 3 * 3` is `1`, and `2 ^ 100` has all its digits. Only results that cannot be exact, such as `sqrt(2)`, are approximate ([more](spec.en.md#exact-and-approximate-numbers)).
- **Units, money and percentages.** `1500 W * 3 h` is energy, `5 km + 1 kg` is an error, and `$50 + 10%` is `$55`. `60 mph * 2 h` is `120 mi`, and `7.2 L/100km` is a unit as well ([more](spec.en.md#units)).
- **Dates.** `2026-12-29 - 2026-12-01` is `28 days`, and `2026-01-31 + 1 month` is `2026-02-28`. A date knows its year, month and weekday, a column of dates in a CSV file is read as dates, and `for day in 2026-12-01..2026-12-31` goes through the days. `time("17:45") - time("9:00")` is `8.75 h` ([more](spec.en.md#dates)).
- **Mistakes that show.** `$100 == 100`, `$1,500`, a comparison without the unit, a text among the numbers of a sum: none of them quietly means something else. They are errors with a hint. [What can be read in two ways](spec.en.md#what-can-be-read-in-two-ways) is one before the program starts: `2026/12/28`, which is a calculation, `print -5`, a calculation with what `input` gives. Nothing is rounded unless the program says so ([more](spec.en.md#rounding)).
- **Names in the letters of any script.** An `é` is the same letter whether it is written as one character or as two. Characters that nobody sees, and those that turn the direction of the letters to make a program look like another one, are errors. For letters that only look the same, such as the Latin `a` and the Cyrillic `а`, the message says which one is different ([more](spec.en.md#the-same-letter-a-similar-one-and-one-that-nobody-sees)).
- **CSV.** Files from Excel or a bank are read as they are. `"$1,500"` and `1.500,00 €` become amounts of money, `007` stays text, an empty cell among numbers is `nil`, and a number that can be read in two ways is an error ([more](spec.en.md#numbers-in-texts-and-files)).
- **Tables.** `sum(rows.price)` adds up a column of a list of maps, `group` puts rows together, `sorted(totals, price => price, "desc")` ranks the groups, and `table(rows)` shows them in straight columns, in a window or as text ([more](guide.en.md#tables)). Readers of Spanish, French and Portuguese see `1 250 €` there, as `1,250 €` would be 1.25 € to many of them.
- **Seven languages, one meaning.** Write in English, Japanese, Chinese, Korean, Spanish, French or Portuguese; Osumium finds out which it is. `osumium translate` turns a program into any of the others, and the translation does the same ([more](spec.en.md#translating)). [Units](units.md) have names in all seven.
- **Everyday wording.** `show "hello"` works as well as `print("hello")`, and in Japanese and Korean so does the order of a normal sentence ([more](spec.en.md#everyday-wording)).
- **What programs are made of.** Text with `{…}` inside, lists, maps, ranges, functions that are values, default and named arguments, `if` and `match` that choose a value, classes, `try … catch … finally`, programs of several files, and more than 100 [functions](reference.md) for numbers, lists, text, dates, CSV and JSON.
- **For people who know another language.** `def`, `elif`, `for i in range(3):`, `console.log`, `x++`, `[x * 2 for x in xs]`: Osumium says what to write instead, and `osumium fix` turns a small program written like Python or JavaScript into Osumium. It also counts the positions from 1 instead of 0, so that the program does the same as before ([more](guide.en.md#if-you-know-other-programming-languages)).
- **What was forgotten.** A bracket that nobody closed, a comma between two values, the quotation mark at the end of a text, the `{ }` of a block: the message says where it is missing, also when the program goes wrong only some lines later, and `osumium fix` puts it in. An answer of an AI can be pasted with its ` ``` ` lines and the sentences around the program.
- **Permissions.** `needs files.read "./data"` at the top says what a program will touch. Osumium asks you before it runs, and checks every file while it runs. Nothing can reach the network ([more](spec.en.md#files-and-environment-variables)).
- **Tests.** `test "…" { expect … }` is part of the language ([more](spec.en.md#tests)).

The [specification](spec.en.md) says exactly what a program means, and the page on [compatibility](compatibility.en.md) says what will stay that way.

### The tools

- **`osumium`** runs and tests programs, finds mistakes without running them, explains what a program does, translates it, and mends it. Messages show the place and say what to write instead. Without a file it runs one line at a time. A program that has not changed [starts at once](guide.en.md#the-second-time-starts-at-once).
- **Installing**: open [an `.exe` for Windows, a `.dmg` for macOS or a `.deb` for Debian and Ubuntu](../README.en.md#open-a-file), or [paste one line into a terminal](../README.en.md#paste-one-line-into-a-terminal). Nothing else is needed.
- **[Programs from an AI](ai.en.md)**: `osumium help ai` prints a text that teaches Osumium to an AI that does not know it yet, for programs in any of the seven languages. You ask it for a program and not for the answer, so your own data, such as bank statements, need not be given to it. The playground and VS Code copy the text, too.
- **[The playground](../web/README.md)** is one HTML file that works inside the browser alone. The result changes while you write, and programs with windows run too. You can put a window together from drawings of its parts. It suggests words, mends mistakes, and finds out by itself which language a program is in. Nothing you write is sent anywhere.
- **[The extension for VS Code](../editors/vscode/README.md)** colors programs, lists the parts and words to choose from, suggests words and says what they do, underlines mistakes and mends them, and runs, tests and translates programs. A program with windows opens them beside it, and they change as you change the program. It works without the `osumium` command, too.
- **[From JavaScript](javascript.en.md)**, web pages and Node.js can run Osumium in two ways.

### The compiler, written in Osumium

The `osumium` command, the compiler inside it and everything that programs need while they run are written in Osumium ([how it works](../bootstrap/README.md)).

- It turns a program into a WebAssembly module, or into an executable file for Linux on x86-64 that needs nothing else.
- It compiles itself. The very first time, a small translator in Python runs it; after that, Python is no longer needed. Each generation comes out the same, byte for byte.
- Its programs are fast. They took between 2.5 and 21 times less time than the same programs in Python ([the numbers](speed.en.md)).
- They [give back the memory](spec.en.md#memory) that they no longer need while they run, so a window can stay open for days. When there is none left, the program says so in its language, with the line.
- Its programs can have [windows](windows.en.md), made in a few lines: fields, buttons, tables, charts, [photos and drawings](windows.en.md#pictures). They have the [standard design of the device](windows.en.md#the-look-of-each-device) that they are opened on: iPhone, Mac, Windows, Android or Linux, by day and on a dark screen. A program can choose its [colors](windows.en.md#colors), or [a design of its own](windows.en.md#design): colors by their code, fonts, sizes, corners, shadows and spaces. `osumium build split.os split.html` makes one page of it, to give to others.
- For these, [a block can follow a call](spec.en.md#blocks-after-calls): `button "Add" { … }`. It works with functions of your own, too.
- [Matrices and vectors](matrices.en.md) are there for statistics and AI. The same page compares them with NumPy.
- It runs [programs written in Python and C](scripts.en.md) too, just like that: `osumium prices.py`, `osumium mean.c`. Errors come in the words of that language, and neither Python nor a C compiler is needed. More than 80 of Python's standard modules are there, such as `csv`, `json`, `datetime`, `re`, `pathlib`, `asyncio`, `threading` and `unittest` ([what works, and what does not yet](scripts.en.md#what-works-and-what-does-not-yet)).

It cannot do everything yet: it makes executables for Linux only, for one ([what is still missing](../bootstrap/README.md#what-the-compiler-does-not-do-yet)).

### Good to know

- This is a version for trying things out. Before 1.0.0, a meaning can still change; this page will say so.

### If you know Osumium as Kotoba or Lang

While it was being made, Osumium was called Kotoba, and then Lang. Programs from that time still work.

| then | now |
|---|---|
| `kotoba`, `lang` | `osumium` |
| files ending in `.ktb` or `.lang` | `.os` (the old ones still run) |
| `KOTOBA_AI`, `KOTOBA_LANG` | `OSUMIUM_AI`, `OSUMIUM_MESSAGES` (the old names are still read) |
