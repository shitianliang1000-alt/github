# Why Osumium is the way it is

[日本語](design.ja.md) · [README](../README.en.md) · [Guide](guide.en.md) · [Functions and keywords](reference.md)

Osumium is built around one question: **can a person who is not a programmer read a program, trust it and run it?** Each decision below follows from that question. Some of them make Osumium less familiar to programmers. This page says what was decided, why, and what it costs.

## Who it is for

Osumium is for people who calculate with money, units and lists in daily life: household budgets, bills, recipes, travel plans, school work. It is also for anyone who has to check a program that someone else, or an AI, wrote.

Programmers are welcome too. Where their habits differ from what everyone else expects, such as `0.1 + 0.2` not being `0.3`, or lists starting at 0, Osumium follows everyone else. When a programmer writes it the familiar way, the error message explains the difference.

## Code written by AI, read by people

In September 2026, AI agents opened more than 40% of the pull requests on GitHub ([Octoverse 2026](https://github.blog/news-insights/octoverse/octoverse-commits-pushes-reach-new-highs-in-2026-as-developers-build-with-agents/)). Writing code is no longer the slow part. Reading it, checking it and deciding whether to run it is. So Osumium puts these first:

- **A small language.** Few concepts at its heart: numbers with units, text, lists, maps, functions, conditions, loops, errors and tests. Classes are there for keeping values together, but nothing needs them. No threads, no macros.
- **Nothing hidden.** What a program does outside can be seen without running it: which files it reads and writes, and whether it reads environment variables. Nothing can reach the network (see [Look first, then run](#look-first-then-run)).
- **An explanation before running.** `osumium explain` lists the files that a program reads and writes, what it does with the screen, the units it uses and its tests.
- **Mistakes found without running.** `osumium check` finds undefined names, misspellings, units that do not fit and similar mistakes before anything happens.
- **A program from the AI, not the answer.** Your own computer does the calculation with that program: it is exact, gives the same result each time, and your own data, such as your accounts, need not be given to the AI. For AIs that do not know Osumium yet there is [a text that teaches it](ai.en.md).

## Your own language

Keywords and built-in functions have names in seven languages: English, Japanese, Chinese, Korean, Spanish, French and Portuguese. All the names are in one table, the [reference](reference.md).

- English is always understood. Japanese, Chinese and Korean are recognized from their scripts, so their keywords can never be confused with English names.
- Spanish, French and Portuguese keywords are ordinary words (`si`, `para`, `en`, `pour`) that people also use as names. So such a word counts as a keyword only where nothing else explains it, and never when the program has a name like it. A first line such as `# lang: es` settles the language for good.
- One program can mix languages: `print` and `表示` are the same function.
- `osumium translate` translates keywords and built-in names only. Names and text written by people stay as they are, so a translated program does exactly the same thing. The tests run every example of the reference in all seven languages.
- Error messages come in all seven languages. A program gets messages in the language its words are in, so a program written in Spanish gets Spanish messages. When its words do not decide, its `# lang:` line or the system's language does, and `--lang` or `OSUMIUM_MESSAGES` chooses outright. Hints spell keywords the way the program does.
- The messages are in one plain text file, `language/messages.txt`, so that anyone who knows a language can improve its messages without reading the code. The tests check that every message is in every language.
- Besides the set names, everyday words work: `show` means `print`, and the Japanese sentence `「こんにちは」を表示する` means `表示(「こんにちは」)`. One table (`src/natural.rs`) says what each word means; nothing is guessed. The program's own names always come first, and a word is read as an everyday word only when it means nothing else.

**Why not just write programs in plain sentences and let an AI interpret them?** Because a program must mean exactly one thing every time it runs. Osumium keeps a precise grammar. Only the words change from language to language, and everyday words are read by the table above. An AI comes in only when you ask `osumium fix --ai` to mend mistakes, or `osumium write` to make a program of ordinary words. Both use a model on your own computer, or the AI that you chose. Osumium checks the answer and shows it: `fix` saves it only with `--write`, and `write` always asks before it runs. What runs is the program that you were shown. An AI never decides what a program means when it runs.

## Exact numbers

Every number written in a program is an exact fraction of unlimited size (`runtime/numbers.os`). So `0.1 + 0.2 == 0.3` is true, `1 / 3 * 3` is exactly `1`, and a sum of prices is never off by a cent.

- A number that does not end, such as `1 / 3`, is shown with 12 decimal places followed by "…". It is still exact inside.
- `round` rounds halves away from zero, as taught in school, and takes the number of decimal places: `round(2.675, 2)` is `2.68`.
- Only operations that cannot be exact, such as the square root of 2, trigonometry or `random()`, give an approximate number. `approx(x)` switches to fast floating point on purpose.

**The cost:** exact arithmetic is slower than floating point. For the sizes of everyday calculations the difference does not matter, and a wrong answer that arrives quickly is still wrong.

## Units are part of the number

A quantity is an exact number with a unit. A unit knows its dimension (length, time, money in yen, energy, …) and its exact factor to the base unit, so conversions lose nothing.

- Arithmetic combines dimensions: watts times hours is energy, kilometres over hours is speed. `->` or `to` converts to any unit of the same dimension.
- Adding quantities of different dimensions is an error. In 1999 the Mars Climate Orbiter was lost because one program gave pound-force seconds and another expected newton-seconds.
- Temperatures convert with their offsets, so `25 °C -> °F` is `77°F`.
- Each currency is a dimension of its own. Exchange rates change, so Osumium never guesses one: you multiply by a rate you write, such as `150円/$`.
- `+ 10%` means "10% more" and `- 20%` means "20% off", as on a price tag. `x * 20%` is 20% of `x`.
- A word Osumium does not know becomes a unit of counting: `5 apples + 3 apples` is `8 apples`, and adding apples to oranges is an error.
- Scale words are part of numbers: `3万円`, `1億円`, `$2.5 million`.

## Look first, then run

An Osumium program can read and write files as it is. There is no line to write for that, and no question before it runs. For somebody who runs their own budget on their own files every month, such a line and such a question are work, and they do not make anybody read the program.

What Osumium does instead is to show what is in a program before it runs:

- `osumium explain` says which files a program reads and which it writes, without running it. Look at it first when somebody else, or an AI, has written the program.
- `osumium write` always shows the program that the AI wrote, and asks before it runs: nobody has read that one yet.
- There are no network functions at all. A program that reads a file cannot send it anywhere.
- Environment variables can hold passwords and the like. A program that reads them needs the line `needs env`, and Osumium asks before it runs (exit code 3 when the answer is not yes).

To settle which folders a program can use, write it at the top:

```text
needs files.read "data"
needs files.write "out"
```

- With one such line, a program can do only what these lines say. Every file access is checked while the program runs. The path is resolved first, including `..` and symbolic links, and must be inside one of the folders. Passing `read_text` around under another name does not get past it.
- A compiled program has these lines in it, and is held to them as well. The specification says [who sees to it](spec.en.md#who-sees-to-it) for each way of running a program.

**Why lines in the program, rather than a sandbox around it?** Because then they can be read. They are written in the program's own language, they show up in a diff, and they are part of what a reviewer approves.

## Familiar to people, explained to programmers

| Osumium | Many programming languages | Why |
|---|---|---|
| Positions start at 1; `[-1]` is the last | Start at 0 | People and spreadsheets count from 1 |
| `%` means percent | `%` is the remainder | `20%` means percent everywhere else; the remainder is `mod` |
| `7 / 2` is `3.5` | Sometimes `3` | That is what division means |
| Conditions must be true or false | `0`, `""` and `[]` count as false | A rule nobody has to remember |
| `{expr}` works in every string | Only in special strings | Nothing to forget |
| Comments start with `#` | Often `//` | One symbol, used by many languages |

Each row has an error hint: writing `7 % 3`, `xs[0]`, `//`, `if 3 { … }` or `"{" + "}"` explains what to write instead.

## Errors that teach

Every error names its kind, shows the line with the exact place marked, says what went wrong and, where possible, gives a hint with a fix written the way the program spells things. Tests are part of the language: `test "name" { expect … }` blocks run with `osumium test`, and a failed comparison shows both sides.

## How it is built

- **Osumium is written in Osumium.** The compiler in [compiler/](../compiler) is written in Osumium and turns programs into WebAssembly, or into executable files for Linux on x86-64. The runtime they need (memory, text, lists, maps, big numbers) is written in Osumium too. The first run is done by a small translator that needs only Python's standard library, [bootstrap/osumium0.py](../bootstrap/osumium0.py); after that the compiler compiles itself. The three generations it makes are the same bytes, which CI checks on every change ([bootstrap/](../bootstrap/README.md)). The `osumium` command is made with this compiler too. The first version of Osumium was in Rust; nothing of it is needed any more.
- **No dependencies at all.** There is nothing to audit beyond this repository. Big integers, fractions, CSV, JSON, dates and time zones, and the look of windows are all implemented here ([runtime/](../runtime)).
- **Nothing else to install.** Each release has one executable file for Linux on x64. For macOS (Apple silicon and Intel), Windows (x64 and ARM64) and Linux on ARM64 it has `osumium` as WebAssembly, together with the Node.js that runs it ([bootstrap/pack.mjs](../bootstrap/pack.mjs)). `install.sh` and `install.ps1` download the one for your computer and check it against its SHA-256 checksum before putting it in place. Osumium is not rewritten in assembly because assembly is a separate program for every pair of CPU and operating system, and big parts such as exact numbers and the seven languages would have to be written and tested again for each pair. That is also why the compiler written in Osumium emits WebAssembly first: one format runs the same way on every pair and in every browser, and the compiler inside browsers and Node.js turns it into machine code. For programs that should start at once and need nothing installed, it turns the same instructions into an executable file itself; only that last step is written for one kind of processor and system.

- **Programs are compiled before they run.** `osumium FILE` turns the program into the instructions of the machine and then runs it, which takes less than 0.1 seconds for usual programs. It keeps the result, so a program that has not changed starts at once ([more](guide.en.md#the-second-time-starts-at-once)). It remembers where in the source each instruction comes from, so errors while a program runs have a place too. Calculations [take less time than in Python](../bootstrap/README.md#how-fast-it-is).
- **Meaning that is written down.** The [specification](spec.en.md) says what a program means, and the page on [compatibility](compatibility.en.md) says what will not change. The tests run every program both as an executable file and as WebAssembly, and want the same from both.
- **Documents that cannot go stale.** Tests run every example in the READMEs, the guides, the specification and the function reference, and check that each prints exactly what is shown.

## What Osumium does not try to be

- A language for operating systems or games. Rust and C++ do that well. Compiled programs calculate with [matrices](matrices.en.md) quickly, but large models that need graphics processors are the work of others, such as PyTorch.
- A language for servers or web scraping. It has no network access.
- A language that makes you learn many ways to say one thing. Everyday words are understood, but each has one usual way to write it, which `osumium fix --standard` gives. New features have to be explainable to someone who has never programmed.

## What could come next

- Executable files for macOS and Windows from the compiler itself (Node.js runs `osumium` there today), and a shorter start.
- Namespaces and a standard library.
- Packages: using what other people wrote, with permissions of its own for each package.
- The same help in other editors, through the Language Server Protocol.
- Network access as a permission limited to named hosts, such as `needs net "api.example.com"`.
- Keywords, messages and the playground page in more languages.
