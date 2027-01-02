# The Osumium guide

This guide explains how to write Osumium, step by step from the start. Every code example in it is run by a test (`tests/docs.mjs`), which checks that it prints exactly what is shown.

[日本語](guide.ja.md) · [README](../README.en.md) · [Let an AI write it](ai.en.md) · [Functions and keywords](reference.md) · [Why Osumium is the way it is](design.en.md)

1. [A first program](#a-first-program)
2. [Numbers](#numbers)
3. [Units](#units)
4. [Dates](#dates)
5. [Text](#text)
6. [Lists and maps](#lists-and-maps)
7. [Conditions and loops](#conditions-and-loops)
8. [Functions](#functions)
9. [Classes](#classes)
10. [Errors](#errors)
11. [Tests](#tests)
12. [Files](#files)
13. [Importing other files](#importing-other-files)
14. [Translating a program](#translating-a-program)
15. [Writing in everyday words](#writing-in-everyday-words)
16. [Checking before you run](#checking-before-you-run)
17. [Messages in your language](#messages-in-your-language)
18. [If you know other programming languages](#if-you-know-other-programming-languages)

The examples here are in English. Every keyword and built-in function also has a name in Japanese, Chinese, Korean, Spanish, French and Portuguese, and `osumium translate` turns a program from one language into another.

## A first program

An Osumium program is a text file whose name ends in `.os`. Save this line as `hello.os`:

```osumium file=hello.os
print("Hello, world")
```

Then run it from a terminal:

```text
$ osumium hello.os
Hello, world
```

The README explains [how to install Osumium](../README.en.md#getting-started).

### Trying things line by line

Typing just `osumium` starts the interactive mode. What you type runs at once and shows its value:

```text
> price = $20
> price + 15%
$23
> fn share(people) {
…   (price + 15%) / people
… }
> share(4)
$5.75
```

Names, functions and imported files stay until you leave, and you can define them again at any time. A mistake is explained, and then you go on. While a bracket or a text is still open, `…` waits for the next line.

Commands start with a colon. `:help` lists them, `:help sorted` tells about a function, `:units` shows the units, `:reset` forgets everything, and `:quit` leaves. Ctrl+C stops what is running. For messages in Japanese, type `:lang ja`; keywords work in every language anyway.

### Comments

Everything from `#` to the end of the line is a note for people (a comment). It does not change what the program does.

```osumium
# A year of pocket money
allowance = $50   # each month
print(allowance * 12)
```

```text
$600
```

### Names

`name = value` gives a value a name. You can put a different value in the same name later.

```osumium
apple = $1.20
apple = apple + $0.10
print(apple)
```

```text
$1.30
```

A name given with `let` cannot change. If you try to change it by mistake, Osumium tells you:

```osumium
let tax = 10%
tax = 8%
```

```text
error[name]: 'tax' is a constant (let) and cannot be changed
  --> example.os:2:1
  |
2 | tax = 8%
  | ^^^
  = hint: declare it with var tax = … to allow changes
not run: 1 problem found.
```

The `-->` line of an error gives the file, line and column, and `^` marks the place. Most errors come with a **hint** on how to fix them.

### Printing

`print` shows its values on one line, separated by spaces.

```osumium
print("total:", 3 kg, "and", 200 g)
```

```text
total: 3 kg and 200 g
```

## Numbers

### Arithmetic is exact

Osumium keeps numbers exact. In most programming languages `0.1 + 0.2` is `0.30000000000000004`; in Osumium it is `0.3`.

```osumium
print(0.1 + 0.2)
print(0.1 + 0.2 == 0.3)
print(1 / 3)
print(1 / 3 * 3)
```

```text
0.3
true
0.333333333333…
1
```

A number that does not come out even is kept as an exact fraction. It is shown with 12 decimal places, and "…" says that more digits follow. Multiply `1 / 3` by 3 and you get exactly 1 again.

### Operators

| Write | Meaning | Example | Result |
|---|---|---|---|
| `+` `-` `*` `/` | add, subtract, multiply, divide | `7 / 2` | `3.5` |
| `×` `÷` | the same as `*` and `/` | `12 × 3` | `36` |
| `^` | power | `2 ^ 10` | `1024` |
| `mod` | remainder of a division | `7 mod 3` | `1` |

```osumium
print(7 / 2, 2 ^ 10, 7 mod 3)
print(12 × 3)
print(2 ^ 100)
```

```text
3.5 1024 1
36
1267650600228229401496703205376
```

Whole numbers never overflow, however large they get. Full-width digits, as typed on a Japanese or Chinese keyboard (`１２×３`), work too.

A number has no comma in it: write `1500` or `1_500`. Commas separate values, so `$1,500` is an error, and the message says what to write.

### Percentages

```osumium
print($19.80 * 20%)
print($19.80 - 20%)
print($10 + 10%)
print(45 / 60 -> %)
```

```text
$3.96
$15.84
$11
75%
```

`+ 10%` means "10% more" and `- 20%` means "20% off". Each one is a part of everything before it: `$100 + 10% - 10%` is 10% off $110, so it is $99 and not $100 again.

The percentage comes after the amount. `10% + $100` is an error.

### Rounding

```osumium
print(round(2.675, 2))
print(round(-2.5))
print(floor(1234.5), ceil(1234.5))
print(round(1234, -2))
print(format(1234567), format(1234.5, 2), format(7, "000"))
```

```text
2.68
-3
1234 1235
1200
1,234,567 1,234.50 007
```

`format(1234.5, 2, ",")` is `1.234,50`, for countries that write a comma before the decimals.

Osumium never rounds on its own. The program says where to round, because that can change what people pay. Rounding the tax down for each item is not the same as rounding it down once for the sum:

```osumium
price = $0.98
print(floor(price + 8%, 2) * 3)
print(floor(price * 3 + 8%, 2))
```

```text
$3.15
$3.17
```

The second number of `round` is the number of decimal places; a negative one rounds to tens, hundreds and so on. A number exactly halfway is rounded away from zero. In Osumium `2.675` really is 2.675, so it rounds to `2.68` (languages that use binary floating point often give `2.67`).

When speed matters more than exactness, such as a calculation repeated millions of times, `approx(x)` switches to ordinary floating point numbers, which are faster but have small errors.

### More mathematics

```osumium
print(sin(30°), cos(60°), tan(45°))
print(gcd(12, 18), lcm(4, 6), factorial(10))
print(log(1024, 2))
print(hex(255), bin(10), 0b1010 + 0o17)
print(union([1, 2], [2, 3]), intersection([1, 2], [2, 3]))
```

```text
0.5 0.5 1
6 12 3628800
10
0xff 0b1010 25
[1, 2, 3] [2]
```

Angles are written with `°`, and the trigonometric functions are exact for angles such as 30° and 45°. Numbers starting with `0b`, `0o` and `0x` are binary, octal and hexadecimal. There are also square roots, bitwise operations, set operations and more: every function is in [Functions and keywords](reference.md).

## Units

### Numbers with units

Write a unit right after a number. Calculations with units work as written.

```osumium
distance = 42.195 km
time = 2 h + 30 min
print(distance / time)
```

```text
16.878 km/h
```

One amount can have several parts, from the largest unit to the smallest:

```osumium
print(1 h 30 min + 45 min)
print(60 km/h * 1 h 30 min)
print(5 ft 3 inch -> cm)
```

```text
2.25 h
90 km
160.02 cm
```

Times of day and dates are not amounts. Write them as text.

### Converting

`->` or `to` converts to another unit.

```osumium
print(5 km -> m)
print(100 km/h -> m/s)
print(1500 W * 3 h)
print(1500 W * 3 h to kWh)
```

```text
5000 m
27.777777777777… m/s
4500 Wh
4.5 kWh
```

### Units that do not match

A calculation whose units do not match stops with an error, so mistakes show up at once.

```osumium
print(3 m + 20)
```

```text
error[unit]: a quantity (3 m) and a plain number cannot be added
  --> example.os:1:7
  |
1 | print(3 m + 20)
  |       ^^^^^^^^
  = hint: give the number a unit too (e.g. 20 m)
```

### Money

Currencies such as `$`, `€`, `£` and `円` (yen) work like units. Amounts can be written with `thousand`, `million` and `billion`.

```osumium
print($12.50 * 3)
print(€10 / 3)
print($2.5 million * 12)
```

```text
$37.50
€3.333333333333…
$30000000
```

Different currencies cannot be added as they are: multiply by an exchange rate first.

```osumium
rate = €0.92/$
print($12 * rate)
```

```text
€11.04
```

### Many kinds of units

Osumium knows units of length, weight, time, speed, area, volume, temperature, energy, power, data and more, both metric and US. The [list of units](units.md) has them all, with their names in seven languages. Temperatures convert correctly.

```osumium
print(1 mi -> km)
print(98.6 °F -> °C)
print(500 MB * 3 -> GB)
```

```text
1.609344 km
37°C
1.5 GB
```

Type `:units` in the interactive mode to see their signs.

### Counting things

A word Osumium does not know becomes a unit of its own when it follows a number. Apples and oranges do not add up.

```osumium
print(5 apples + 3 apples)
print(5 apples + 3 oranges)
```

```text
8 apples
error[unit]: units do not match: 5 apples (apples) and 3 oranges (oranges) cannot be added
  --> example.os:2:7
  |
2 | print(5 apples + 3 oranges)
  |       ^^^^^^^^^^^^^^^^^^^^
  = hint: 'apples' is not a unit that Osumium knows, so it goes only with itself
```

### Taking the unit off

```osumium
distance = 42.195 km
print(value(distance))
print(value(distance, "m"))
print(unit(distance))
```

```text
42.195
42195
km
```

`value(x)` gives the number without its unit; `value(x, "m")` converts to metres first.

## Dates

A date is written with the year first, `2026-12-29`, and Osumium calculates with it by the calendar.

```osumium
due = 2026-12-29
print(due - 2026-12-01)
print(due + 3 days, due + 1 month, due - 2 weeks)
print(due.year, due.month, due.weekday)
print(years_between(1985-04-12, due))
```

```text
28 days
2027-01-01 2027-01-29 2026-12-15
2026 12 Tuesday
41
```

- `today()` is today's date, so `2026-12-31 - today()` says how many days are left.
- `date("12/29/2026", "m/d/y")` makes a date of a text. For a text that starts with the year, such as `"2026/12/29"`, the second part is not needed.
- `format(due, "m/d/yyyy")` writes `12/29/2026`.
- With spaces, `2026 - 12 - 29` is a calculation. A day that does not exist, such as `2026-02-30`, is an error.

Two dates with `..` between them are all the days from one to the other:

```osumium
for day in 2026-12-31..2027-01-02 {
    print(day, day.weekday)
}
```

```text
2026-12-31 Thursday
2027-01-01 Friday
2027-01-02 Saturday
```

### Times

`time` turns a time of day into hours, and with hours you can calculate:

```osumium
worked = time("17:45") - time("9:00") - 45 min
print(worked, "are", format(worked, "h:mm"))
print("pay:", worked * $21.50/h)
```

```text
8 h are 8:00
pay: $172
```

## Text

### Writing text

Text (a string) goes in `"…"` or `'…'`; the Japanese quotes `「…」` and `『…』` work as well. An expression in `{` and `}` is replaced by its value.

```osumium
name = "Sakura"
print("Hello, {name}!")
print('{name} has {len(name)} letters')
print("1 + 2 = {1 + 2}")
```

```text
Hello, Sakura!
Sakura has 6 letters
1 + 2 = 3
```

To write a `{` itself, write `\{` or `{{`.

```osumium
print("a set \{1, 2} and {{3}}")
```

```text
a set {1, 2} and {3}
```

### Functions for text

```osumium
print("ice" + " cream")
print(split("apple,orange,grape", ","))
print(join(["a", "b", "c"], "-"))
print(replace("rainy today", "rainy", "sunny"))
print(contains("ice cream", "cream"))
print("hello"[1], "hello"[-1], "hello"[1..3])
print(num("$1,200.50") + $10)
print(align("Tea", 8) + align("$3.00", 8, "right"))
```

```text
ice cream
["apple", "orange", "grape"]
a-b-c
sunny today
true
h o hel
$1210.50
Tea        $3.00
```

`num` reads numbers and amounts as people write them, such as `"$1,200.50"` or `"25%"`. `align` adds spaces up to a width; for whole tables there is [`table`](#tables). `normalize` makes `"ＡＢＣ　１２３"` the usual `"ABC 123"`, so that texts typed in different ways can be compared.

## Lists and maps

### Lists

A list is values between `[` and `]`. Positions are counted **from 1**.

```osumium
fruits = ["apple", "orange", "grape"]
print(fruits[1])
print(fruits[-1])
print(fruits[2..3])
print(len(fruits))
push(fruits, "peach")
print(fruits)
```

```text
apple
grape
["orange", "grape"]
3
["apple", "orange", "grape", "peach"]
```

`[-1]` is the last item and `[2..3]` the second to the third. There is no `[0]`:

```osumium
fruits = ["apple", "orange"]
print(fruits[0])
```

```text
error[index]: positions start at 1 (there is no [0])
  --> example.os:2:14
  |
2 | print(fruits[0])
  |              ^
  = hint: the first item is [1] and the last is [-1]
not run: 1 problem found.
```

### Ranges

`1..5` is the numbers 1 to 5, both ends included.

```osumium
print(sum(1..100))
print(steps(2, 10, 2))
```

```text
5050
[2, 4, 6, 8, 10]
```

### Working on a whole list

```osumium
scores = [72, 45, 90, 60]
print(sum(scores), avg(scores), max(scores), min(scores))
print(map(scores, s => s + 5))
print(filter(scores, s => s >= 60))
print(sorted(scores))
print(sorted(scores, "desc"))
```

```text
267 66.75 90 45
[77, 50, 95, 65]
[72, 90, 60]
[45, 60, 72, 90]
[90, 72, 60, 45]
```

`s => s + 5` is a small function that takes `s` and gives back `s + 5` (see [Functions](#functions)).

### Maps

`{name: value, …}` keeps named values together. Read them with `.name` or `["name"]`.

```osumium
prices = {apple: $1.20, orange: $0.80}
print(prices.apple)
print(prices["orange"])
prices.grape = $3
print(prices)
print(keys(prices))
print(sum(values(prices)))
print(get(prices, "peach", $0))
```

```text
$1.20
$0.80
{apple: $1.20, orange: $0.80, grape: $3}
["apple", "orange", "grape"]
$5
$0
```

`get(map, "name", default)` gives the default when the name is missing.

### Tables

A list of maps works like a table.

```osumium
shopping = [
    {item: "milk", price: $1.98, count: 2},
    {item: "eggs", price: $2.48, count: 1},
    {item: "bread", price: $1.60, count: 3},
]
print(sum(shopping.count), "things for", sum(shopping, row => row.price * row.count))
print(max(shopping, row => row.price).item)
table(shopping)
```

```text
6 things for $11.24
eggs
item   price  count
-----  -----  -----
milk   $1.98      2
eggs   $2.48      1
bread  $1.60      3
```

`shopping.count` is a column of the table: the list `[2, 1, 3]`. For something that needs more than one column, a function says what to do with each row. `table` shows it all in straight columns. Reading a CSV file gives you a table like this (see [Files](#files)).

### Groups

`group` puts the rows together for which a function gives the same. The result is a map: here from each shop to the rows of that shop.

```osumium
bought = [
    {shop: "Corner store", price: $4.20},
    {shop: "Bakery", price: $3.10},
    {shop: "Corner store", price: $9.75},
]
for shop, rows in group(bought, row => row.shop) {
    print("{shop}: {len(rows)} times, {sum(rows.price)}")
}
print(group(bought, row => row.shop, len))
```

```text
Corner store: 2 times, $13.95
Bakery: 1 times, $3.10
{"Corner store": 2, Bakery: 1}
```

With one more function, as in the last line, the map has what this function makes of each list. So the total of each group, with the largest first, is short:

```osumium
bought = [
    {shop: "Corner store", price: $4.20},
    {shop: "Bakery", price: $3.10},
    {shop: "Corner store", price: $9.75},
]
totals = group(bought, row => row.shop, rows => sum(rows.price))
table(sorted(totals, price => price, "desc"))
print("together:", sum(totals))
```

```text
Corner store  $13.95
Bakery         $3.10
together: $17.05
```

`sorted`, `filter`, `sum`, `max` and the other functions for lists take maps too: a function that you give them gets the value, and as the second one the key. `sorted(totals)` alone puts the map in the order of its keys.

## Conditions and loops

### if

```osumium
temperature = 28 °C
if temperature >= 30 °C {
    print("hot")
} else if temperature >= 20 °C {
    print("warm")
} else {
    print("cool")
}
```

```text
warm
```

Compare with `==` (equal), `!=` (not equal), `<`, `<=`, `>` and `>=`, and combine conditions with `and`, `or` and `not`.

```osumium
age = 15
if age >= 13 and age < 20 { print("a teenager") }
if not (age >= 18) { print("too young to vote") }
```

```text
a teenager
too young to vote
```

A condition must be true or false. `if 3 { … }` is an error, which tells you to write a comparison instead.

An `if` can also choose a value. With `then` and `else`, it fits on one line:

```osumium
age = 10
price = if age < 12 then $5 else $10
print(price)
print("You are {if age < 18 then "a child" else "an adult"}.")
```

```text
$5
You are a child.
```

### match

`match value { … }` picks the first case that fits the value. Write each case on its own line, as `pattern => what to do`.

```osumium
fn clothes(temperature) {
    match temperature {
        ..<15 °C => "a coat"
        15 °C..<25 °C => "a jacket"
        else => "a T-shirt"
    }
}
print(clothes(10 °C), clothes(20 °C), clothes(30 °C))

day = "Sun"
match day {
    "Sat", "Sun" => print("day off")
    else => print("work day")
}
```

```text
a coat a jacket a T-shirt
day off
```

- Patterns separated by `,` fit when any of them does.
- `15 °C..<25 °C` holds from 15 °C up to, but not including, 25 °C; `1..5` holds 1 to 5. Either end may be left out: `..<15 °C` (below 15 °C), `25 °C..` (25 °C and up).
- The name of a function that answers true or false fits when it answers true. The name of a class fits its objects (see [Classes](#classes)).
- `else` fits when nothing else does, and comes last.
- After `=>` comes a value or something to do, such as `print(…)` or `return "day off"`. Put several lines in `{ … }`.

`match` is also a value: at the end of a function, it gives back the value of the case it picked (as in `clothes` above).

### while

`while condition { … }` repeats while the condition is true.

```osumium
left = 3
while left > 0 {
    print("left:", left)
    left -= 1
}
```

```text
left: 3
left: 2
left: 1
```

`left -= 1` is the same as `left = left - 1` (there is `+=` too).

### repeat

```osumium
repeat 3 {
    print("good morning")
}
```

```text
good morning
good morning
good morning
```

### for

`for name in list { … }` takes the items of a list one at a time.

```osumium
for fruit in ["apple", "orange"] {
    print("I like", fruit)
}
```

```text
I like apple
I like orange
```

`continue` skips to the next round and `break` ends the loop.

```osumium
for i in 1..10 {
    if i mod 2 == 0 { continue }
    if i > 7 { break }
    print(i)
}
```

```text
1
3
5
7
```

## Functions

`fn name(inputs) { … }` gives a calculation a name, so you can use it again.

```osumium
fn with_tax(price) {
    return price * 1.1
}
print(with_tax($10))
```

```text
$11
```

Without `return`, a function gives back the value of its last expression.

```osumium
fn greet(name, title) {
    "Hello, {title} {name}"
}
print(greet("Tanaka", "Ms."))
```

```text
Hello, Ms. Tanaka
```

Short functions can be written with `=>`. Functions are values: you can name them and pass them to other functions.

```osumium
double = x => x * 2
print(double(21))
print(map([1, 2, 3], double))
```

```text
42
[2, 4, 6]
```

Inputs can have a value to use when they are left out, written `name = value`. A call can give an input by its name, as `name: value`; inputs given by name can come in any order.

```osumium
fn greet(name, greeting = "Hello") {
    print("{greeting}, {name}")
}
greet("Ann")
greet("Bob", greeting: "Good morning")
greet(greeting: "Good evening", name: "Cy")
```

```text
Hello, Ann
Good morning, Bob
Good evening, Cy
```

A function can be defined after the place where it is used.

## Classes

`class Name { … }` puts some values together with the functions that work on them. The names written in a class (its fields) are the values its objects hold; `=` gives a field a value to use when it is left out. Inside the functions of a class (its methods), `self` is the object.

```osumium file=account.os
class Account {
    owner
    balance = $0

    fn deposit(amount) {
        self.balance += amount
    }

    fn withdraw(amount) {
        if amount > self.balance { error("not enough money") }
        self.balance -= amount
    }
}

ann = Account("Ann")
ann.deposit($100)
ann.withdraw($30)
print(ann.balance)
print(ann)
print(Account(owner: "Bob", balance: $50))
```

```text
$70
Account(owner: "Ann", balance: $70)
Account(owner: "Bob", balance: $50)
```

- Calling a class like a function makes an object. Give the fields in the order they are written, or by name as `name: value`.
- Two objects are `==` when all their fields are equal. `type(ann)` is the name of its class, `"Account"`.
- A method called `init` runs when an object has just been made.
- A method called `str` gives the text shown when the object is printed.

With a class in `( )`, as in `class Savings(Account) { … }`, a class takes on the fields and methods of that class.

```osumium
class Account {
    owner
    balance = $0
}

class Savings(Account) {
    rate = 1%

    fn interest() {
        self.balance * self.rate
    }

    fn str() {
        "{self.owner}'s savings ({self.balance})"
    }
}

bob = Savings("Bob", $500)
print(bob)
print(bob.interest())
```

```text
Bob's savings ($500)
$5
```

## Errors

`error(description)` or `throw description` raises an error. With `try { … } catch e { … }` the program carries on after an error; `e` holds the description.

```osumium
fn divide(a, b) {
    if b == 0 { error("cannot divide by 0") }
    a / b
}

try {
    print(divide(10, 0))
} catch e {
    print("failed:", e)
}
print("the program goes on")
```

```text
failed: cannot divide by 0
the program goes on
```

A `finally { … }` part runs last, whether or not there was an error: use it to tidy up. The `catch` part may be left out; the error then carries on after `finally` has run.

```osumium
try {
    print("calculating")
    error("it did not work")
} catch e {
    print("failed:", e)
} finally {
    print("tidied up")
}
```

```text
calculating
failed: it did not work
tidied up
```

An error outside `try` stops the program and shows where it happened and why. If that was in a function, the last lines tell how the program got there: the function, where it was called, and the functions around that call.

```osumium
fn share(total, people) {
    total / people
}

fn show_share(names, total) {
    print("each pays", share(total, len(names)))
}

show_share(["Ann", "Bob"], $30)
show_share([], $30)
```

```text
each pays $15
error[math]: division by zero
  --> example.os:2:5
  |
2 |     total / people
  |     ^^^^^^^^^^^^^^
  = in function: share (called at example.os:6)
  = in function: show_share (called at example.os:10)
```

Nothing is wrong with line 2 here. The last line points to the mistake: line 10 asks for the share of nobody.

## Tests

Write `expect condition` inside `test "name" { … }` to check that a program does what it should.

```osumium file=split.os
fn split_bill(total, people) {
    ceil(total / people, 2)
}

test "three people round up to the cent" {
    expect split_bill($100, 3) == $33.34
}

test "one person pays it all" {
    expect split_bill($100, 1) == $100
}
```

```text
$ osumium test split.os
split.os
  ✓ three people round up to the cent
  ✓ one person pays it all

2 passed, 0 failed (0.00s)
```

When an expectation fails, both sides of the comparison are shown.

```osumium file=split2.os
fn split_bill(total, people) {
    ceil(total / people, 2)
}

test "four people" {
    expect split_bill($100, 4) == $24
}
```

```text
$ osumium test split2.os
split2.os
  ✗ four people
    error[test]: expectation failed: split_bill($100, 4) == $24
        left:  $25
        right: $24
      --> split2.os:6:5
      |
    6 |     expect split_bill($100, 4) == $24
      |     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^

0 passed, 1 failed (0.00s)
```

`osumium test` without a file name runs the tests of every `.os` file in the folder. Running a program the usual way (`osumium split.os`) does not run its tests.

## Files

A file is read or written by its name. Nothing has to be opened or closed.

```osumium file=memo.os
write_text("out/memo.txt", "buy milk\n")
append_text("out/memo.txt", "buy eggs\n")
for line in read_lines("out/memo.txt") {
    print("-", line)
}
```

```text
$ osumium memo.os
- buy milk
- buy eggs
```

A folder to write in is made if it is not there yet.

### Settling the folders

A program can read and change your files without asking. When somebody else or an AI has written it, look at it with [`osumium explain`](#checking-before-you-run) before you run it: that says which files it uses. Osumium has no network access at all.

To settle which folders a program can use, write `needs` lines at the top. With one such line, the program can use only the folders in these lines, and only in the way they say. `../` does not lead out of them either.

| Write | Allows |
|---|---|
| `needs files.read "folder"` | reading files in that folder |
| `needs files.write "folder"` | writing files in that folder |

```osumium file=peek.os
needs files.read "out"
print(read_text("../secret.txt"))
```

```text
$ osumium peek.os
error[permission]: '../secret.txt' is outside the folders where this program may read files
  --> peek.os:2:7
  |
2 | print(read_text("../secret.txt"))
  |       ^^^^^^^^^^^^^^^^^^^^^^^^^^
  = hint: only out is allowed; to use another folder, add needs files.read "folder"
```

### Environment variables

Environment variables can hold passwords and the like. A program that reads them needs the line `needs env`, and in a terminal Osumium asks before it runs. To run it without the question, or when nobody is there to answer, add `--allow`.

```osumium file=settings.os
needs env
print(env("HOME"))
```

```text
$ osumium settings.os
This program asks for permission to:
  • read environment variables
To allow this, run again with --allow.
```

### CSV files

`read_csv` reads a CSV file into a list of maps, using the first line as the names. `write_csv` writes a list of maps to a CSV file.

This is how the cells are read:

- `1234` becomes a number, and `$1,500`, `12.50 €` or `25%` a number with its unit.
- `2026-12-01` or `2026/12/1` becomes a [date](#dates). In a file with dates such as `12/1/2026` they stay text, because that could also be the 12th of January; `date(row.date, "m/d/y")` reads them.
- A column in which a code such as `007` starts with 0 stays text as a whole, so no 0 gets lost.
- An empty cell in a column of numbers is `nil`. Giving such a column to `sum` or `avg` is an error, so it does not go unnoticed. `filter(sales, row => row.sales != nil)` leaves out the rows with an empty cell.
- A row with more cells than there are names is an error. Usually it has a number with a comma in it that is not in quotes.
- `3,20 €` and `1.250,00 €` from countries with decimal commas become numbers too. If a file only has numbers such as `1.250`, nobody can tell whether that is 1250 or 1.25, and it is an error. Then `read_csv("sales.csv", ",")` says that a comma stands before the decimals, and `"."` that a point does.

Files can be in UTF-8, UTF-16 or Shift_JIS (which Excel in Japan and many Japanese banks use); Osumium reads them as they are.

```csv file=data/sales.csv
date,store,sales
2026-12-01,Main St,"$1,500"
2026-12-01,Station,$980
2026-12-02,Main St,"$2,200"
```

```osumium file=sales.os
sales = read_csv("data/sales.csv")
print("total:", sum(sales.sales))

by_store = group(sales, row => row.store, rows => sum(rows.sales))
table(by_store)
write_csv("out/by_store.csv", map(keys(by_store), store => {store: store, sales: by_store[store]}))
```

```text
$ osumium sales.os
total: $4680
Main St  $3,700
Station    $980
```

The file it writes, `out/by_store.csv`, looks like this:

```csv from=out/by_store.csv
store,sales
Main St,$3700
Station,$980
```

## Importing other files

Functions you use often can live in a file of their own and be loaded with `import`. Names in the imported file are written `file.name`.

```osumium file=tools.os
let tax_rate = 10%

fn with_tax(price) {
    price * (1 + tax_rate)
}
```

```osumium file=shop.os
import "tools.os"

print(tools.with_tax($19.80))
print(tools.tax_rate)
```

```text
$ osumium shop.os
$21.78
10%
```

`import "tools.os" as calc` lets you write `calc.with_tax(…)` instead.

## Translating a program

`osumium translate` translates a program into another language. Only the keywords and the names of built-in functions are translated; your own names and text stay as they are, so the translated program does exactly the same thing.

```osumium file=grades.os
scores = [72, 45, 90]
for score in scores {
    if score >= 60 {
        print(score, "passed")
    } else {
        print(score, "failed")
    }
}
```

```text
$ osumium translate grades.os --to ja
scores = [72, 45, 90]
それぞれ score を scores から {
    もし score >= 60 なら {
        表示(score, "passed")
    } そうでなければ {
        表示(score, "failed")
    }
}
$ osumium translate grades.os --to es
scores = [72, 45, 90]
para score en scores {
    si score >= 60 {
        imprimir(score, "passed")
    } sino {
        imprimir(score, "failed")
    }
}
```

The languages are Japanese (`ja`), English (`en`), Chinese (`zh`), Korean (`ko`), Spanish (`es`), French (`fr`) and Portuguese (`pt`). Osumium finds out from the words of the code which of them a program is in. A first line such as `# lang: es` settles it.

One program may mix languages: `print` and `表示` are the same function. `osumium help print` explains a function and gives its name in all seven languages.

Sometimes a name of yours is a keyword in the other language. `si` means "if" in Spanish, for example. The translation then writes it in backticks, which say that a name is meant:

```osumium file=notes.os
si = "the seventh note"
print(si)
```

```text
$ osumium translate notes.os --to es
`si` = "the seventh note"
imprimir(`si`)
```

You can write backticks yourself, too: `` `test` = 3 `` makes a variable that is called `test`, although that is a keyword.

## Writing in everyday words

The usual way to call a function is `print(…)`, but you can also write closer to the way you would say it.

```osumium file=natural.os
show "hello"
fruit = ["apple"]
fruit.append("orange")
say size(fruit)
display fruit
```

```text
hello
2
["apple", "orange"]
```

- **Other words.** `show`, `display`, `say` and `echo` all mean `print`; `size` and `length` mean `len`; `append` and `add` mean `push`. `osumium help print` lists the words that work.
- **No parentheses.** At the start of a line, `show "hello"` is `show("hello")`, and `print "a", "b"` is `print("a", "b")`.
- **Your own functions** work the same way: with a function `greet`, you can write `greet "Ann"`.

Your own names always come first: if you write a function called `show`, that is the one called.

Japanese and Korean programs can call a function in a sentence, with the function last and particles saying what each value is for: `「こんにちは」を表示する` (show "hello"), `果物に「みかん」を追加する` (add "orange" to fruit) and `"안녕"을 출력하세요` all work. The [Japanese guide](guide.ja.md#文の書き方) has more, and a [table](sentences.ja.md) lists the sentences.

`osumium fix --standard` shows the program written the usual way, and with `--write` it rewrites the file that way:

```text
$ osumium fix natural.os --standard
  wrote natural wording the usual way
--- natural.os
+++ natural.os
@@ -1,5 +1,5 @@
-show "hello"
+print("hello")
 fruit = ["apple"]
-fruit.append("orange")
-say size(fruit)
-display fruit
+fruit.push("orange")
+print(len(fruit))
+print(fruit)
to save the changes: osumium fix natural.os --write
```

`osumium translate` turns everyday words into the usual way of the other language, too.

## Checking before you run

`osumium check` looks for mistakes without running the program: misspelled names, units that do not fit and more.

```osumium file=oops.os
total = 0
for x in [1, 2, 3] {
    total += x
}
print(totl)
```

```text
$ osumium check oops.os
error[name]: 'totl' is never defined
  --> oops.os:5:7
  |
5 | print(totl)
  |       ^^^^
  = hint: did you mean 'total'?
1 error, no warnings
```

`osumium fix` mends what it can: misspelled names, a missing space after a keyword, a bracket, comma, quotation mark or `{ }` that somebody forgot, and an answer of an AI that was pasted with its ` ``` ` lines and the sentences around the program. It shows each change and rewrites the file only with `--write`; `-o other.os` saves the result to another file instead.

```text
$ osumium fix oops.os
  line 5: 'totl' → 'total'
--- oops.os
+++ oops.os
@@ -3,3 +3,3 @@
     total += x
 }
-print(totl)
+print(total)
to save the changes: osumium fix oops.os --write
```

With `--ai`, an AI tries to mend the mistakes that are left. Without more, that is [an AI on your own computer](ai.en.md#an-ai-on-your-own-computer), which is downloaded the first time (about 3 GB). You can choose another one with the environment variable `OSUMIUM_AI`: any command that reads a question and prints an answer will do, such as `claude -p` or a model that runs on your own computer.

```text
$ export OSUMIUM_AI="claude -p"
$ osumium fix oops.os --ai
```

Osumium does not take the AI's word for it. It checks the answer and throws it away if mistakes remain, and it tells you if the answer uses files that the program did not use, or wants to read environment variables. The program is handed to the `OSUMIUM_AI` command, so for a program that should stay private, use a model that runs on your own computer. In Windows PowerShell, write `$env:OSUMIUM_AI = "claude -p"`. Osumium never uses an AI unless you pass `--ai` or use [`osumium write`](ai.en.md#an-ai-on-your-own-computer).

`osumium explain` says what a program does: the files it reads and writes, what it does with the screen, the units it uses and how many tests it has. Read it before you run a program an AI wrote for you ([how to ask, and what to look at](ai.en.md)).

```text
$ osumium explain sales.os
sales.os (6 lines, written in English)

■ Files and environment variables
  • read files: data/sales.csv
  • write files: out/by_store.csv

■ When run
  • reads files
  • writes files
  • prints to the screen
  network: never (Osumium has no network access)

■ Tests
  0 (run with: osumium test sales.os)
```

## The second time starts at once

`osumium FILE` turns the program into a form that the computer can run directly, and then runs it. It keeps what it has made, so the same program starts at once the next time. When you change the program, or a file that it imports, Osumium makes it anew by itself. It follows the `needs` lines every time, just as before.

These files are in `~/.cache/osumium`, on Windows in `%LOCALAPPDATA%\osumium\cache`. You can delete them whenever you like: Osumium makes them again when it needs them. To keep them in another folder, name it in the environment variable `OSUMIUM_CACHE`. With `OSUMIUM_CACHE=off` nothing is kept.

## Messages in your language

Error messages, hints and the reports of `osumium check`, `test` and `explain` come in all seven languages. Osumium picks the language from the program: a program that calls `表示` gets Japanese messages, and one that calls `imprimir` gets Spanish ones. When the words of a program do not decide, its `# lang:` line does, and after that the language of the computer. `--lang` chooses outright, and the environment variable `OSUMIUM_MESSAGES` does the same for every program:

```text
$ osumium check --lang es oops.os
error[nombre]: «totl» no está definido en ninguna parte
  --> oops.os:5:7
  |
5 | print(totl)
  |       ^^^^
  = sugerencia: ¿quisiste decir «total»?
1 error, ninguna advertencia
```

Hints show code the way the program writes it, in any message language: for a program in Japanese, a hint in Spanish still says `表示`, not `print`.

In a terminal, messages have colors. The environment variable `NO_COLOR=1` turns them off, and `FORCE_COLOR=1` keeps them when they go somewhere else, a file for example.

Every message is in [language/messages.txt](../language/messages.txt): its English, then one line for each other language. Anyone who knows a language can fix a message there without touching the code, and a test checks that every message is in every language.

## If you know other programming languages

Write the way you are used to: Osumium knows many habits from Python, JavaScript and C, says what to write instead, and `osumium fix` changes it for you.

```osumium file=habits.os
for i in range(1, 4):
    if i % 2 == 0:
        print(f"{i} is even")
```

```text
$ osumium fix habits.os
  line 1: 'range(1, 4)' → '1..3'
  line 1: ':' → '{'
  line 2: '%' → 'mod'
  line 2: ':' → '{'
  line 3: removed 'f'
  line 4: added '} }'
--- habits.os
+++ habits.os
@@ -1,3 +1,5 @@
-for i in range(1, 4):
-    if i % 2 == 0:
-        print(f"{i} is even")
+for i in 1..3 {
+    if i mod 2 == 0 {
+        print("{i} is even")
+    }
+}
to save the changes: osumium fix habits.os --write
```

Osumium differs from many languages in a few ways. Where these are easy to trip over, the error hints point them out.

- **Positions start at 1.** The first item is `xs[1]` and the last `xs[-1]`; `xs[0]` is an error. When `osumium fix` changes a program written like Python, JavaScript or C, it counts its positions anew: `row[0], row[1]` becomes `row[1], row[2]`, and `for i in range(len(xs))` a loop from 1.
- **`%` means percent.** The remainder of a division is `mod`; writing `7 % 3` tells you so.
- **Comments start with `#`.** `//` is not a comment. Division rounded down is `floor(7 / 2)`.
- **`7 / 2` is `3.5`.** Dividing whole numbers does not round.
- **Numbers are exact.** `0.1 + 0.2 == 0.3` is true. There is no need to count money in cents to avoid rounding errors.
- **Conditions are true or false.** `if 0 { … }` and `if name { … }` are errors, and both sides of `and` and `or` must be true or false.
- **`{` in text starts an expression.** Write a `{` itself as `\{` or `{{`.
- **Numbers can have units.** Adding a number with a unit to a plain number, as in `3 m + 20`, is an error.
- **Fields are written in the class.** Inside a method, always write `self.balance`, not a bare `balance`. Objects are made without `new`, and `==` compares what two objects hold, not whether they are the same object.
- **Files are not opened and closed.** Write the path where you use the file: `read_csv("./data/sales.csv")`, `write_text("./out/result.txt", text)`. Where a program in Python reads or writes a CSV file or a text in `with open(…) as f:`, `osumium fix` mends all of it.
- **A program cannot touch everything.** Programs that use files or environment variables declare it at the top, and there is no network access.
