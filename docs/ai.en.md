# Let an AI write programs in Osumium

[日本語](ai.ja.md) · [Guide](guide.en.md)

Today's AIs do not know Osumium yet. So give them the [text below](#the-text-for-the-ai) with what you ask for: it teaches an AI how programs in Osumium are written.

Ask the AI for a program, not for the answer. Your own computer does the calculation with that program, so the AI does not need to see your accounts or bank statements.

## How to ask

1. Copy all of the [text below](#the-text-for-the-ai) and paste it into the AI's box. `osumium help ai` prints the same text.
2. Below it, write what you want in plain words, and send it. For a CSV file, show the line with the names of the columns and two or three rows that you made up.
3. Paste the program that comes back into a file, such as `expenses.os`. It may have sentences around it: `osumium fix expenses.os --write` keeps only the program.
4. Read it, [check it](#what-to-look-at-before-you-run-it), and run it.

In the playground, “Let an AI write it…” among the examples copies the text, and you paste the answer there. Only the program stays, and a button lets you choose the CSV file that it reads. In VS Code, the command “Osumium: Copy the Text That Teaches an AI Osumium” copies the same text.

If there is an error, paste the message into the AI's box as it is, and let it correct the program. `osumium fix` mends small mistakes, such as a misspelled name or a missing bracket.

### An AI that works in your folder

An AI that writes files and runs commands by itself (a coding agent) needs no pasting. Write this into the file that it reads first, such as `AGENTS.md` or `CLAUDE.md`:

```text
Programs here are written in Osumium (files named *.os).
Run `osumium help ai` before you write one, and `osumium check FILE` after that.
```

## An AI on your own computer

This is experimental: how it is used, and which AI it is, may still change.

There is a way without copying and pasting. Say after `osumium write` what you want, in ordinary words:

```sh
osumium write "show me the times table for 7"
```

The AI writes the program, Osumium checks it, and then you see this (the program is an example, written for this page):

```text
asking the AI on this computer (Qwen3.5-4B). This can take a few minutes…
An AI wrote this program. Read it before you run it:

# The times table for 7
for n in 1..9 {
    print("7 × {n} = {7 * n}")
}

<AI> (4 lines, written in English)

■ Files and environment variables
  none — it does not touch files or environment variables.

■ When run
  • prints to the screen
  network: never (Osumium has no network access)

■ Tests
  0

Run it? [y/N]
```

What an AI answers may be wrong, above all when the model is small. So this is what Osumium does:

- Words that it can read by itself do not go to an AI.
- When there are mistakes in the answer, it tells the AI where they are, and lets it write the program up to three times. If mistakes remain, the answer is not used.
- Before anything runs, it always shows the program and what it could do, and asks. `--allow` does not skip this.
- With `-o table.os` it saves the program. From then on, `osumium table.os` does the same every time, without an AI.

Write a longer wish into a file, and use `osumium write wish.txt`. For a CSV file, write where it is, and copy the line with the names of its columns. The AI gets only the words that you wrote and the [text below](#the-text-for-the-ai), not what is in your CSV files.

### The first time

There is nothing to set up. The first time that you use `osumium write`, the AI is downloaded by itself. It has about 3 GB, so begin on a network where that does not matter, such as Wi-Fi.

```text
Osumium uses an AI that runs on this computer. The first time, it is downloaded (3.1 GB).
It is kept in /home/you/.osumium/ai. If you stop the download, it goes on from there the next time.
```

- **What is downloaded:** [llama.cpp](https://github.com/ggml-org/llama.cpp), the program that runs models (MIT, about 20 MB), and the model [Qwen3.5-4B](https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF) (Apache-2.0, about 3 GB). Osumium takes one fixed version of each, and throws away what does not have the right SHA-256.
- **From the second time on** nothing is downloaded, and it works without a network. What you write does not leave your computer.
- **Where it is:** `~/.osumium/ai`, or `%LOCALAPPDATA%\osumium\ai` on Windows. Delete this folder when you no longer want it. To keep it elsewhere, set the environment variable `OSUMIUM_AI_FOLDER` to a folder.
- **How fast it is:** the first program takes some minutes, because the AI reads how Osumium is written. It keeps what it has read (about 260 MB in the same folder), so the next ones mostly take less than a minute. About 5 GB of free memory is good to have.

Only the `osumium` command uses the network, and only for this download. Programs written in Osumium still cannot reach any network.

There is an AI for Windows, for Linux (x64 and ARM64) and for Macs with Apple silicon.

- **Macs with Intel** have none yet. Use another AI there, as below.
- **Linux** has to be Ubuntu 22.04, Debian 12 or something newer. If it “does not start”, install what is missing, as in `sudo apt install libgomp1 libssl3`.
- **Windows:** if it “does not start”, install Microsoft's [Visual C++ Redistributable](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist).

For another AI, set the environment variable `OSUMIUM_AI` to a command that reads a question and prints an answer. It is used first, and nothing is downloaded. For a model of [Ollama](https://ollama.com), that is `ollama run --think=false NAME`. With an AI on the internet, such as `claude -p`, your words are sent there.

## An example

You could ask like this:

```text
Add up my expenses for each month and each category, and show the total of each month.
The file is data/expenses.csv and begins like this:

date,shop,category,amount
2026-11-28,Supermarket,food,$32.80
2026-12-02,Bus,travel,$8.40
2026-12-05,Supermarket,food,$41.15
```

The answer could look like this. (It was written for this page.)

```csv file=data/expenses.csv
date,shop,category,amount
2026-11-28,Supermarket,food,$32.80
2026-12-02,Bus,travel,$8.40
2026-12-05,Supermarket,food,$41.15
```

```osumium file=expenses.os
# Adds up the expenses of each month and each category
rows = read_csv("data/expenses.csv")

for month, its_rows in group(rows, row => row.date.year_month) {
    print("{month}: {sum(its_rows.amount)}")
    table(group(its_rows, row => row.category, part => sum(part.amount)))
}
```

```text
$ osumium expenses.os
2026-11: $32.80
food  $32.80
2026-12: $49.55
travel   $8.40
food    $41.15
```

## What to look at before you run it

- **The files.** `osumium explain expenses.os` says which files the program reads and which it writes, without running it. Do not run a program that writes to a file you do not know. Where there is a line `needs env`, find out why.
- **The numbers at the top.** Where the AI wrote a price or a tax rate that it believes to know, put in the one that you looked up.
- **The totals.** The parts have to add up to the whole. If in doubt, add `print(sum(rows.amount))` and compare.
- **The limits.** Mistakes like to hide where a number does not divide evenly, where there is nothing to add up, and at the end of a month. Ask for `test "…" { check … }` blocks, and `osumium test expenses.os` runs them ([tests](guide.en.md#tests)).
- **`osumium check expenses.os`** finds mistakes that show without running the program. `osumium expenses.os` looks for them too before it starts.

Osumium stops and says so when units do not fit, or when there is text where a number should be. It cannot know that the AI misunderstood you. Try the program with a small example that you can work out by hand.

## The text for the AI

This one is for programs written in English. `osumium --lang es help ai` prints the one for Spanish (or `ja`, `zh`, `ko`, `fr`, `pt`). The text is in English in all of them; its programs and words are in that language.

The sign at the top right copies all of it.

````text
# Writing programs in Osumium

Osumium is a small programming language for calculations with money, units and dates, for CSV files, and for small windows. It is neither Python nor JavaScript, and you have probably never seen it: use only what this page shows. The person who asks you will read the program, check it and run it on their own computer, often without being a programmer.

In the examples, `# →` tells what a line prints. Do not write that in your programs.

## Your answer

- Give the whole program in one ```osumium block, with a few sentences around it at most.
- Write names, texts, comments and your sentences in the language of the person. The words of Osumium are the ones in the examples on this page.
- Begin with a comment that says what the program does. Then come the numbers that somebody may want to change, then the calculation, then what the program shows.
- Do one step in each line, and give its result a name that says what it is.
- Do not invent prices, rates or taxes. Put such a number at the top with the comment `# please check`, and say so below the program.
- A program may read and write files without asking. Write only to files that the person named, or to new ones in `./out`, and never over a file that the program reads.
- There are no packages, and no program can reach the network. Use no function that is not on this page.
- When the person sends you an error message of Osumium, correct the program and give the whole of it again.

## Adding up a CSV file

`data/expenses.csv` begins like this:

```csv
date,item,category,amount
2026-12-01,Bread,food,$12
2026-12-02,Bus,travel,$30
2026-12-05,Rice,food,$24
```

```osumium
# What was spent in each category, the largest amount first
rows = read_csv("./data/expenses.csv")
totals = group(rows, row => row.category, part => sum(part.amount))

table(sorted(totals, amount => amount, "desc"))
print("Together:", sum(totals))
```

It shows:

```text
food    $36
travel  $30
Together: $66
```

- A row is a map whose keys are the names in the first line: `row.amount`, or `row["price ($)"]` where a name has more than letters and digits. `rows.amount` is the whole column.
- A cell such as `$12` becomes a number with its unit, `2026-12-01` a date, `1,500` a number, and an empty cell `nil`. Files that write `3,20 €` and `1.250,00 €` are read as well; where the file does not show whether `1.250` is 1250 or 1.25, it is an error, and `read_csv(path, ",")` says that the comma stands before the decimals. `filter(rows, row => row.amount != nil)` leaves out the rows with an empty cell.
- `group` puts the rows together for which the first function gives the same, and makes a map: from this value to what the second function makes of these rows. By month: `row => row.date.year_month`.
- `write_csv("./out/totals.csv", rows)` writes a list of maps.

## Numbers, units and money

```osumium
heater = 1500 W
duration = 4 h
price = $0.30/kWh
energy = heater * duration -> kWh
print(energy, energy * price)  # → 6 kWh $1.80
print($50 + 8%, $50 - 20%, $50 * 8%)  # → $54 $40 $4
print(7 / 2, 7 mod 2, 2 ^ 10, 2 / 3 * 3)  # → 3.5 1 1024 2
print(round(2 / 3, 2), floor(3.7), ceil(3.2))  # → 0.67 3 4
print(100 km / (1 h + 15 min), 5 km / 500 m)  # → 80 km/h 10
```

- A unit follows its number: `5 km`, `3 h`, `20 °C`, `250 g`, `$12`, `$0.30/kWh`. Units are calculated with, and `->` converts. What does not fit together, such as `5 km + 3 kg` or `$5 + 3`, is an error. A plain count has no unit: `3 * $12`.
- Numbers are exact: `0.1 + 0.2 == 0.3` is true. `format(1234.5, 2)` is the text `1,234.50`, and `format(1234.5, 2, ",")` is `1.234,50`. In a program a point always stands before the decimals.
- `%` is percent. The remainder of a division is `mod`.
- `ceil(price / $5) * $5` rounds up to steps of `$5`. `value(5 km)` is the number without its unit.

## Dates and times of day

```osumium
start = 2026-12-29
print(start + 90 days, start + 1 month, start.weekday)  # → 2027-03-29 2027-01-29 Tuesday
print(2027-04-01 - start, start < 2027-04-01)  # → 93 days true
print(format(start, "m/d/yyyy"))  # → 12/29/2026
worked = time("17:30") - time("9:00") - 45 min
print(worked, worked * $20/h)  # → 7.75 h $155
```

- `today()` is the date of today, and `now()` has the time too. The parts of a date are `start.year`, `start.month`, `start.day`, `start.weekday` and `start.year_month`.
- `date("3/4/2026", "m/d/y")` reads a date that is written in another way.

## Texts

```osumium
name = "Ann"
print("Hello, {name}! 2 * 3 = {2 * 3}")  # → Hello, Ann! 2 * 3 = 6
print(upper("abc"), len("abc"), split("a,b", ","))  # → ABC 3 ["a", "b"]
print(join(["a", "b"], " + "), replace("a-b", "-", "+"))  # → a + b a+b
print(num("12") + 1, "12" + "1")  # → 13 121
```

- An expression in a text stands in `{…}`. A brace itself is written `\{`.

## Lists and maps

```osumium
numbers = [30, 10, 20]
print(numbers[1], numbers[-1], numbers[2..3], len(numbers))  # → 30 20 [10, 20] 3
push(numbers, 40)
print(sorted(numbers), sorted(numbers, x => x, "desc"))  # → [10, 20, 30, 40] [40, 30, 20, 10]
print(map(numbers, x => x * 2), filter(numbers, x => x > 15))  # → [60, 20, 40, 80] [30, 20, 40]
print(sum(numbers), avg(numbers), max(numbers), 10 in numbers)  # → 100 25 40 true

prices = {tea: $3, rice: $9}
prices.milk = $2
print(prices.tea, get(prices, "fish", $0))  # → $3 $0
print(keys(prices), sum(prices))  # → ["tea", "rice", "milk"] $14
```

- **Positions start at 1.** The first item is `numbers[1]` and the last `numbers[-1]`. `numbers[0]` is an error.
- `push`, `insert` and `sort` change the list that they get, and give nothing back. `sorted` gives a new list.
- The functions for lists take maps too. A function that you give them gets the value, and the key as the second one.

## Conditions and loops

```osumium
prices = {tea: $3, rice: $9}
for name, price in prices {
    if price > $5 {
        print(name, "expensive")
    } else {
        print(name, "cheap")
    }
}
for place, name in ["Ann", "Ben"] {
    print("{place}. {name}")
}
total = 0
for number in 1..4 {
    total += number
}
word = if total > 5 { "many" } else { "few" }
answer = match total { 0 => "none", 1..5 => "few", else => "many" }
print(total, word, answer)
```

```text
tea cheap
rice expensive
1. Ann
2. Ben
10 many many
```

- `=` makes a variable and also changes it. `let` makes a constant. A name never begins with a digit.
- A condition is true or false: write `x != 0`, `name != ""` or `len(numbers) > 0`, and combine conditions with `and`, `or` and `not`. `1 < x <= 5` and `x in numbers` work too.
- One line for each number, as in a times table: `for number in 1..9 { print("3 × {number} = {3 * number}") }`.
- There are also `while total > 0 { … }`, `repeat 3 { … }`, `break` and `continue`.

## Functions, errors and tests

```osumium
# Postage by weight
fn postage(weight) {
    if weight <= 100 g { return $2 }
    if weight <= 1 kg { return $5 }
    error("too heavy: {weight}")
}

print(postage(250 g))  # → $5
try {
    print(postage(3 kg))
} catch problem {
    print(problem)  # → too heavy: 3 kg
}

test "at the limits" {
    expect postage(100 g) == $2
    expect postage(101 g) == $5
}
```

- For a rule with limits (tiers, discounts, rounding), always add a `test` with the values at the limits.
- The parameters of a function can have values: `fn postage(weight, fast = false) { … }`, called `postage(250 g, fast: true)`.

## Windows

Make a window when the person wants to type or choose something, and only then.

```osumium
window "Split the bill" {
    bill = input("Bill", $96)
    people = slider("People", 1..12, 4)
    if checkbox("With a tip of 10%") {
        bill = bill + 10%
    }
    show_big("Each", ceil(bill / people))
}
```

The block runs again whenever something changes, so the calculation is written once. What has to be remembered stands before the window, and what happens at a press stands in the block of a button:

```osumium
tasks = []
window "To do" {
    task = input("Next task")
    button "Add" {
        push(tasks, task)
        reset("Next task")
    }
    for one in tasks {
        print(one)
    }
}
```

- The first value of `input` says what the field takes: a number, money, a date or a text. Other fields are `slider("People", 1..12, 4)`, `select("Size", ["S", "M", "L"])` and `checkbox("With a tip of 10%")`.
- Things are shown with `print(…)`, `show_big("Each", $24)`, `heading("Bill")`, `table(rows)`, `chart({tea: 12, rice: 30})`, `line_chart(…)` and `image("photo.jpg")`. `row { … }` puts things side by side, `card "Bill" { … }` into a frame, and `color "green"` sets the main colour.

## What is written differently in Osumium

| Other languages | Osumium |
|---|---|
| `def f(x):`, `function f(x) {` | `fn f(x) {` |
| `for i in range(1, 4):`, `for (let i = 1; i <= 3; i++) {` | `for i in 1..3 {` |
| `for i, x in enumerate(xs):` | `for i, x in xs {`, and i counts from 1 |
| `xs[0]`, `xs[len(xs) - 1]` | `xs[1]`, `xs[-1]` |
| `xs.append(x)` | `push(xs, x)` |
| `[x * 2 for x in xs if x > 1]` | `map(filter(xs, x => x > 1), x => x * 2)` |
| `sorted(xs, key=lambda x: x.price, reverse=True)` | `sorted(xs, x => x.price, "desc")` |
| `x % 2`, `x ** 2`, `x // 2` | `x mod 2`, `x ^ 2`, `floor(x / 2)` |
| `elif` | `else if` |
| `a if c else b`, `c ? a : b` | `if c { a } else { b }` |
| `&&`, `\|\|`, `!c` | `and`, `or`, `not c` |
| `None`, `null`, `undefined` | `nil` |
| `f"{x}"`, `"Total: " + str(x)` | `"{x}"`, `"Total: {x}"` |
| `f"{x:,.2f}"`, `x.toFixed(2)` | `format(x, 2)` |
| `if name:`, `if (xs.length) {` | `if name != "" {`, `if len(xs) > 0 {` |
| `let x = 1; x += 1` | `x = 1`, `x += 1`: `let` would make a constant |
| `int(input("Age? "))` | `num(input("Age? "))` |
| `console.log(x)` | `print(x)` |
| `csv`, `pandas`, `open(path)` | `read_csv(path)` |
| `datetime.now()`, `new Date()` | `today()`, `now()` |
| `import …`, `requests.get(…)`, `fetch(…)` | does not exist |

## The functions

- `print(a, b, …)`: shows values separated by spaces, then starts a new line
- `table(rows)`: shows a list of maps, such as a CSV file that was read, as a table: a part of the window in a window, and text with straight columns elsewhere
- `input(prompt?)`: reads one line from the keyboard (nil when the input has ended)
- `error(value)`: raises an error, which try … catch can handle
- `exit(code?)`: stops the program (exit code 0 unless given)
- `len(x)`: the number of characters or items
- `type(x)`: the kind of value: number, quantity, percent, date, string, list, map, bool, nil, function
- `str(x)`: turns a value into text
- `num(text, decimal?)`: reads a number from text ("1,500", "$12.50", "25%" and "1 h 30 min" work; anything that is no number is an error). For "1.500,50 €", with a comma before the decimals, give it ","
- `unit(x)`: the unit, as text
- `value(x, unit?)`: the number without its unit (converted to unit first, if given)
- `format(x, digits?, decimal?)`: text with thousands separators (digits: places after the point). With "," as the last argument it is "1.234,50", with a comma before the decimals. For a date it takes how to write it, "yyyy/mm/dd", and for hours "h:mm". With "000", 7 is 007
- `abs(x)`: the absolute value
- `round(x, digits?)`: rounds to the nearest (halves away from zero); digits counts places after the point
- `floor(x, digits?)`: rounds down (negative digits round to tens, hundreds, …)
- `ceil(x, digits?)`: rounds up
- `sqrt(x)`: the square root (m² gives m)
- `random_int(a, b)`: a random whole number from a to b
- `choice(list)`: picks one item at random
- `shuffle(list)`: shuffles a list in place
- `push(list, x, …)`: adds items to the end
- `pop(list, i?)`: removes and returns the last item (or the i-th)
- `insert(list, i, x)`: puts x at position i
- `remove(list, i) / remove(map, key)`: removes and returns the i-th item (or a map's key)
- `sort(list, f?, order?)`: sorts in place; f gives the value to compare, and "desc" puts the largest first (in any language: "降順", "descendente", "décroissant", …)
- `sorted(list, f?, order?)`: a sorted copy; for a map a new map, in the order of its keys or of f(value, key)
- `reverse(x)`: a reversed copy (works on text too)
- `map(list, f)`: applies f to every item
- `filter(list, f)`: keeps the items for which f is true
- `reduce(list, f, start?)`: combines the items with f(result so far, item)
- `sum(list, f?)`: the total (quantities with units work; a text or nil among the values is an error)
- `avg(list, f?)`: the average (of numbers only, like sum)
- `median(list, f?)`: the median: what is in the middle when they are in order, or halfway between the two there
- `min(list, f?) / min(a, b, …)`: the smallest (compared by f, if given)
- `max(list, f?) / max(a, b, …)`: the largest
- `count(list, x?) / count(text, part)`: counts the items (equal to x, or for which f is true)
- `any(list, f?)`: whether any item (or f(item)) is true
- `all(list, f?)`: whether every item (or f(item)) is true
- `first(list, n?)`: the first item (or the first n; of a map, a map with its first n)
- `last(list, n?)`: the last item (or the last n; of a map, a map with its last n)
- `contains(x, value)`: whether x contains value (lists, text, map keys)
- `index_of(x, value)`: the position of value, counting from 1 (nil if absent)
- `unique(list)`: drops repeated items, keeping the order
- `group(list, f, g?)`: puts the items with the same f(item) together: a map from what f gives to the list of these items. With g, it has g(list) in place of each list
- `copy(x)`: a copy of a list, a map or an object: changing it leaves the first one as it is (what is in them is the same)
- `zip(a, b, …)`: pairs up the items at the same position
- `steps(a, b, step)`: the numbers from a to b in steps (for steps of 1, write a..b)
- `keys(map)`: the list of keys
- `values(map)`: the list of values
- `has(map, key)`: whether the key is there
- `get(map, key, default?)`: the value for key (default, or nil, if it is missing)
- `upper(text)`: to capital letters
- `lower(text)`: to small letters
- `trim(text)`: removes spaces at both ends
- `split(text, sep?)`: splits at sep (at spaces if omitted)
- `split_lines(text)`: splits into lines
- `join(list, sep?)`: joins the items into one text
- `replace(text, old, new)`: replaces every old with new
- `starts_with(text, start)`: whether text starts with start
- `ends_with(text, end)`: whether text ends with end
- `align(x, width, side?)`: adds spaces until x is that wide on the screen, where 日本 takes 4. The side is "left", "center" or "right"; without it, numbers stand at the right and everything else at the left
- `today()`: today's date
- `now()`: the current date and time: a map with year, month, day, hour, minute, second, weekday and text, which also answers to their names in the other languages (año, 年)
- `date(text, order?)`: makes a date of a text: 2026-12-29, 2026/12/29 or 2026年12月29日. For one that does not start with the year, the second argument says the order ("d/m/y"). Numbers do as well: `date(2026, 12, 29)`
- `time(text)`: makes hours of a time of day or a length of time: 17:45 or 5:45 pm
- `years_between(a, b)`: how many whole years lie between two dates, such as an age
- `months_between(a, b)`: how many whole months lie between two dates
- `read_csv(path, decimal?)`: reads CSV as a list of maps keyed by the header row. Numbers and amounts become numbers, 2026-12-29 and 2026/12/29 become dates, codes such as 007 stay text, and an empty cell among numbers is nil; Shift_JIS files from Excel or a bank work as they are, and so do files with a comma before the decimals. Where nobody can tell how a number is meant, give it the sign before the decimals, "," or "."
- `write_csv(path, rows, decimal?)`: writes a list of maps (or lists) as CSV (nil becomes an empty cell). With "," the decimals have a comma and the cells are separated by semicolons, as Excel wants it in much of Europe and in Brazil
- `read_text(path)`: reads a whole file as text (UTF-8, Shift_JIS or UTF-16)
- `read_lines(path)`: reads a file as a list of lines
- `write_text(path, text)`: writes text to a file (replacing what was there)
- `append_text(path, text)`: adds text to the end of a file
- `file_exists(path)`: whether the file exists
- `list_files(folder?)`: the names in a folder, in order

These exist too, and do what their names say: `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `degrees`, `radians`, `log`, `exp`, `gcd`, `lcm`, `factorial`, `hex`, `bin`, `oct`, `random`, `union`, `intersection`, `difference`, `chars`, `code_point`, `from_code_point`, `normalize`, `json_parse`, `json_text`, `read_bytes`, `write_bytes`, `env`, `args`, `sleep`, `approx`, `exact`, `bit_and`, `bit_or`, `bit_xor`, `bit_not`, `shift_left`, `shift_right`.

`env` also needs the line `needs env` at the top of the program.

## What the person wants
````
