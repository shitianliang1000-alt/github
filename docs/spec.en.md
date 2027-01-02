# The Osumium language

[日本語](spec.ja.md) · [Guide](guide.en.md) · [Functions and keywords](reference.md) · [Compatibility](compatibility.en.md)

This page says exactly what an Osumium program means. To learn Osumium, start with the [guide](guide.en.md), which goes step by step. This page is for looking up details, and for people who work on Osumium itself.

The examples are tests. For every change, each of them is run as an executable file and as WebAssembly, and has to print what is shown below it both times.

An **error** in this page stops the program with a message, unless the program [catches](#errors) it.

- [The text of a program](#the-text-of-a-program)
- [Grammar](#grammar)
- [Values](#values)
- [Names](#names)
- [Expressions](#expressions)
- [Units](#units)
- [Numbers in texts and files](#numbers-in-texts-and-files)
- [Statements](#statements)
- [Functions](#functions)
- [Classes](#classes)
- [Errors](#errors)
- [Everyday wording](#everyday-wording)
- [Programs of several files](#programs-of-several-files)
- [Files and environment variables](#files-and-environment-variables)
- [Tests](#tests)
- [Limits](#limits)
- [What depends on the computer](#what-depends-on-the-computer)

## The text of a program

A program is a text file whose name ends in `.os`. It is written in UTF-8; UTF-16 with a byte order mark and Shift_JIS are recognized too.

### Lines and comments

A statement ends at the end of its line. `;` and `。` end one too, so that one line can hold several. A statement goes on in the next line

- inside `( )` and `[ ]`,
- after a comma, `=` or `=>`,
- after `+ - * / mod == != < <= > >= in and or`,
- when the next line starts with `.`, `else`, `catch` or `finally`.

A line that starts with `+` or `-` is a statement of its own; put the sign at the end of the line before. When nobody uses the value of such a line, the [extension for VS Code](../editors/vscode/README.md#english) points it out.

`#` starts a comment, which ends with the line.

```osumium
total = 1 +
  2
smallest = [3, 1, 2]
  .sorted
  .first     # the same as first(sorted([3, 1, 2]))
print(total, smallest); print("done")
```

```text
3 1
done
```

### Signs

The full-width characters of Japanese, Chinese and Korean keyboards mean the same as the usual ones, outside texts: `ｘ＝（１＋２）＊３` is `x=(1+2)*3`. These signs have more than one form:

| usual | also |
|---|---|
| `,` | `、` |
| `*` | `×` `・` `·` |
| `/` | `÷` |
| `-` | `−` |
| `^` | `**` |
| `!=` `<=` `>=` | `≠`, `≤` `≦`, `≥` `≧` |
| `->` `=>` `..` | `→`, `⇒`, `〜` |
| `and` `or` `not` | `&&` `\|\|` `!` |

Katakana of half the width are the usual ones: `ﾃﾞｰﾀ` is `データ`.

### Names and keywords

A name starts with a letter of any script or with `_`, and goes on with letters, numbers and `_`. Large and small letters are different. A keyword cannot be a name, except after a `.` and as the key of a map. In backticks every word can be one: `` `test` = 3 ``. The backticks are not part of the name. They only say that no keyword is meant, so `x` and `` `x` `` are the same.

Keywords and built-in functions have a name in each of seven languages, listed in the [reference](reference.md). The names of functions and the English keywords work in every program. The other keywords work in programs of their language, so that `si` can be a name in all others:

- A line such as `# lang: es` or `# lang: fr, ja`, among the first 30, names the languages (`en` `ja` `zh` `ko` `es` `fr` `pt`).
- Without one, the words of the code tell the language. Hiragana or katakana mean Japanese, and hangul Korean. Where there are only Chinese characters, the keywords and functions among the words show whether they are Chinese (`打印`), Japanese (`表示`) or may be both.
- Spanish, French and Portuguese have the letters of English, so a word counts as one of their keywords only where nothing else explains it. It never does when the program has a name like it: `si = 3` makes `si` a variable, whatever follows. Otherwise one such word is enough if it stands right beside a value or another word (`si x > 2`), or if nobody would take it for a name (`mientras`). A word that could also be a name somebody forgot to define, as `no` in `print(no)`, needs company: more words of that language than English ones. When what is there fits two of the three equally well, the keywords of both work.

Only code counts for this, not texts, comments, the keys of maps or what follows a `.`. What a program says never decides what it means.

This page uses the English words. Everything it says is true for the others as well ([more](#translating)).

### The same letter, a similar one, and one that nobody sees

Characters can look the same on the screen and still be different ones for a computer. For names, these are the rules:

- **The same letter makes the same name, however it is written.** `é` can be one character, or an `e` and an accent; `が` and the syllables of hangul can be written in parts as well. All of these are one name.
- **Another letter makes another name, even if it looks the same.** The Latin `a` and the Cyrillic `а` are two letters, and so are `カ` and `力`. When a name that is not defined looks just like another one, the error says which letter is different. `osumium check` and the editors warn about two names that look the same, and a program does not run when it gives a function or a variable a name that only looks like that of a built-in function with more than two letters.
- **Characters that nobody sees are errors.** That goes for a space without a width in the code, which `osumium fix` takes away. Characters that turn the direction of the letters could make a program look like another one, so they are errors in comments and texts too. A text that needs one has its number: `\u{202e}`.

Texts are compared and counted as they are written. An `é` of two characters is not equal to one of a single character, and an emoji may be made of several:

```osumium
print("é" == "e\u{301}", len("e\u{301}"), len("👨‍👩‍👧"))
```

```text
false 2 5
```

### Numbers

`42`, `1_000_000`, `0.5`, `1.5e9`, `2e-3`, and in base 16, 8 and 2 `0xff`, `0o17`, `0b101`. There is a digit on both sides of a point, and no `0` in front, as in `007`: a code or a phone number is a text, `"007"`. Every number that is written in a program is exact.

A number has no comma in it, and its decimal sign is always the point. `1,500円`, `1,50 €`, `x = 1,500` and `[1,500, 2,300]` are errors, because a comma separates values and this looks like one. `max(10,200)` and `[100,200,300]` hold several values.

A [unit](#units) can follow a number, with or without a space, and the sign of a currency can also stand before it: `5 km`, `300円`, `2.50 €`, `$2.50`, `R$ 2.50`. A minus comes before the sign: `-$5`.

An amount can have several parts, each with a smaller unit of the same kind: `1時間30分`, `1 h 30 min`, `5 ft 3 inch`, `3万5000円`. That is one number, 1.5 hours or 35,000 yen. A time of day (`12時30分`) and other words with numbers in them are none, and an error. They can be written as texts.

`2026-12-29`, without spaces, is a [date](#dates).

### Texts

A text stands between `"…"`, `'…'`, `“…”`, `‘…’`, `「…」` or `『…』`, and can go over several lines. In every one of them:

| written | stands for |
|---|---|
| `{expression}` | the value, as `print` shows it |
| `{{` `}}`, or `\{` `\}` | `{` and `}` |
| `\n` `\t` `\r` `\0` | a new line, a tab, a carriage return, the character 0 |
| `\\` `\"` `\'` `\」` `\』` `\”` `\’` | that character |
| `\u{3042}` | the character with this number in base 16 |

A `\` before anything else is just a `\`. Where the two quotation marks differ, texts can hold pairs of them: `「「a」と「b」」`.

```osumium
name = "Hana"
print("{name} is {2 * 6} and has {["a cat", 1]}, in braces: {{ }}")
print('\u{3042}\\n', "one\ntwo")
```

```text
Hana is 12 and has ["a cat", 1], in braces: { }
あ\n one
two
```

## Grammar

`"x"` is written as it is, `[ ]` may be left out, `{ }` can come any number of times, `|` means or. Where a statement may go on in the next line is described [above](#lines-and-comments).

```text
program     = { statement } .
block       = "{" { statement } "}" .

statement   = ( "let" | "var" ) NAME "=" expression
            | expression ( "=" | "+=" | "-=" | "*=" | "/=" ) expression
            | "fn" NAME parameters body
            | "return" [ expression ]
            | choice
            | "while" expression block
            | "repeat" [ expression ] block
            | "for" NAME [ "," NAME ] "in" expression block
            | "break" | "continue"
            | "try" block "catch" [ NAME ] block [ "finally" block ]
            | "try" block "finally" block
            | "throw" expression
            | "class" NAME [ "(" expression ")" ] "{" { member } "}"
            | "import" TEXT [ "as" NAME ]
            | "needs" NAME { "." NAME } [ TEXT ]
            | "test" TEXT block
            | "expect" expression
            | NAME argument { "," argument } [ block ]
            | block
            | expression [ block ] .
choice      = "if" expression branch { "else" "if" expression branch } [ "else" ( block | statement ) ] .
branch      = [ "then" ] block | "then" statement .
member      = [ "let" | "var" ] NAME [ "=" expression ]
            | "fn" NAME parameters body .

parameters  = "(" [ parameter { "," parameter } ] ")" .
parameter   = NAME [ "=" expression ] .
body        = block | "=>" ( block | expression ) .

expression  = conjunction { "or" conjunction } .
conjunction = negation { "and" negation } .
negation    = "not" negation | comparison .
comparison  = conversion "not" "in" conversion
            | conversion { ( "==" | "!=" | "<" | "<=" | ">" | ">=" | "in" ) conversion } .
conversion  = range { ( "->" | "to" ) unit } .
range       = sum [ ( ".." | "..<" ) sum ] .
sum         = product { ( "+" | "-" ) product } .
product     = signed { ( "*" | "/" | "mod" ) signed } .
signed      = ( "-" | "+" ) signed | postfix [ "^" signed ] .
postfix     = value { "(" [ argument { "," argument } ] ")" | "[" expression "]" | "." NAME | "%" } .
argument    = [ NAME ":" ] expression .
value       = NUMBER [ unit ] | CURRENCY NUMBER | DATE | TEXT | "true" | "false" | "nil" | "self" | NAME
            | "(" expression ")"
            | "[" [ expression { "," expression } ] "]"
            | "{" [ key ":" expression { "," key ":" expression } ] "}"
            | NAME "=>" ( block | expression )
            | [ "fn" ] parameters body
            | "match" expression "{" { case } "}"
            | choice .
key         = NAME | NUMBER | DATE | TEXT .
case        = ( pattern { "," pattern } | "else" | "_" ) "=>" ( block | statement ) .
pattern     = expression | [ sum ] ( ".." | "..<" ) [ sum ] .
unit        = UNITNAME [ "^" [ "-" ] NUMBER ] { ( "/" | "*" ) UNITNAME [ "^" [ "-" ] NUMBER ] } .
```

- `NAME` is a word that is no [keyword](#names-and-keywords), or any word in backticks. `DATE` is a [date](#dates) such as `2026-12-29`. `CURRENCY` is one of `$` `¥` `€` `£` `₩` `₹` `R$` `US$`.
- A list of things separated by commas may end with one more comma.
- At the start of a statement and after `=>`, `{` starts a map when `}` or a key with `:` follows, and a block otherwise.
- A block after an expression belongs to a [call](#blocks-after-calls), or to a name or a field that is then called with only the block.
- Without `fn`, the body of a function that has no name follows `=>`.
- `test`, `needs` and `class` stand at the top level of a file, `return` in a function, `break` and `continue` in a loop, `self` in a method.
- After a number, `/` and `*` belong to its unit when no space is around them: `60 km/h` is a speed.
- After `then` and `else`, one statement may stand without `{ }`. After `then` it cannot be another `if`, because nobody could see whose `else` follows; in `{ }` or `( )` it can.
- A `choice` that is a value needs an `else`. Its `else` goes as far as it can: `if a then 1 else 2 + 10` is `if a then 1 else (2 + 10)`.

## Values

| kind | `type(x)` | examples |
|---|---|---|
| nothing | `"nil"` | `nil` |
| truth | `"bool"` | `true`, `false` |
| number | `"number"` | `42`, `1 / 3`, `sqrt(2)` |
| quantity | `"quantity"` | `5 km`, `300円` |
| percentage | `"percent"` | `10%` |
| date | `"date"` | `2026-12-29` |
| text | `"string"` | `"Hello"` |
| list | `"list"` | `[1, "two"]`, `1..10` |
| map | `"map"` | `{name: "Hana", age: 12}` |
| function | `"function"` | `print`, `x => x + 1` |
| class | `"class"` | a [class](#classes) |
| object | the name of its class | what a class makes |

A text is a row of Unicode characters, and its length and positions count those. A map keeps its keys in the order in which they were added. Its keys are texts; a number or a date as a key stands for its text.

Lists, maps and objects can change. Giving one to another name, or to a function, does not copy it: both then mean the same one. All other values never change.

```osumium
xs = [1, 2]
ys = xs
push(ys, 3)
print(xs)
m = {b: 1, a: 2}
m[1] = "one"
print(m, m["1"])
```

```text
[1, 2, 3]
{b: 1, a: 2, "1": "one"} one
```

### Exact and approximate numbers

A number is either exact, a whole number or a fraction of any size, or approximate: a floating-point number of 64 bits (IEEE 754).

- `+ - * / mod` with exact numbers give exact results.
- A result is approximate when a part of the calculation is, and when there is no exact one: roots that do not come out even, `sin`, `log`, `random`, and a power whose exponent is not whole.
- A fraction becomes approximate when its lower part is longer than about 1000 digits, unless it would become 0 in this way. Otherwise a long calculation would take longer with every step.
- An approximate number does not know differences beyond its 16 digits or so. With fractions as long as that, `==` can therefore give another answer: a number that is a little more than 1 is equal to 1, as in the second line below. Calculations with money and units never have such fractions. A loop that divides hundreds of times stays exact with a `round` on the way.
- An approximate result that is too large is `∞` for `+ - *`, and an error for `/` and `^`.
- `approx(x)` makes a number approximate. `exact(x)` gives the exact number with the shortest decimal that stands for the approximate one.

```osumium
print(0.1 + 0.2 == 0.3, 1 / 3 * 3 == 1, 2 ^ 100)
print((3 ^ 2000 + 1) / 3 ^ 2000 == 1, (3 ^ 2200 + 1) / 3 ^ 2200 == 1)
print(sqrt(16) / 3 * 3 == 4, sqrt(2) ^ 2 == 2, round(sqrt(2) ^ 2, 9) == 2)
print(1 / 3 == 0.333333333333, 1 / 3)
```

```text
true true 1267650600228229401496703205376
false true
true false true
false 0.333333333333…
```

### Rounding

Nothing is rounded on its own. `round(x)` gives the nearest whole number, and `round(x, digits)` the nearest one with so many decimal places. A number that is right in the middle goes away from zero: `2.5` to `3`, and `-2.5` to `-3`. `floor` goes down and `ceil` up, also below zero. With `digits` below 0 they round to tens, hundreds and so on.

A quantity is rounded in its own unit, and a percentage in percent.

```osumium
print(round(2.5), round(-2.5), round(2.4), round(1.005, 2), round(1250, -2))
print(floor(-2.5), ceil(-2.5), floor(2.999, 2), round(1 / 3, 2) * 3)
```

```text
3 -3 2 1.01 1300
-3 -2 2.99 0.99
```

### How values are shown

`print`, `str` and `{…}` in a text show values in the same way.

- **An exact number**: all its digits if it ends after at most 30 decimal places. Otherwise 12 decimal places, or for small numbers 12 digits, and `…`. The places are cut off, not rounded.
  `format(x, 2)` makes a text with two decimal places and commas between the thousands, `1,234.50`, and `format(x, 2, ",")` makes `1.234,50`. Tables and windows have the same commas, but a space for people who read them in Spanish, French or Portuguese, `1 234.50 €`: many of them would read `1,250 €` as 1.25 €.
- **An approximate number**: rounded to 12 digits, without zeros at the end. From 10^15 on and below 10^-7 it has an exponent: `1.5e20`. The others are `∞`, `-∞` and `NaN`.
- **A text**: as it is. Inside a list, map or object it has quotes, with `\"` `\\` `\n` `\t` `\{` `\}` for those characters.
- **A list, a map, a range**: `[1, "a"]`, `{name: 1, "two words": 2}`, `1..3`. A key has quotes unless it could be a name.
- **An object**: what its method `str` gives, if it has one. Without one, and inside a list, `Name(field: value, …)`.
- **A function or a class**: its name between `<` and `>`. The words around the name depend on the language of the messages.

```osumium
print(1 / 8, 2 / 3, 1 / 3000000, -7 / 3)
print(sqrt(2), sqrt(2) * 10 ^ 15, approx(1 / 4))
print(["a\nb", nil, 1..3, {x: 1, "x y": 2}])
```

```text
0.125 0.666666666666… 0.000000333333333333… -2.333333333333…
1.41421356237 1.41421356237e15 0.25
["a\nb", nil, 1..3, {x: 1, "x y": 2}]
```

### Equal values

`==` compares what values contain. Values of different kinds are not equal, with these exceptions: a range is equal to the list of its numbers, a percentage to its number (`50% == 0.5`), and 0 to 0 of any unit.

Three things are errors, because whoever writes them has forgotten something. Inside lists and maps, and for `in`, `index_of` and `unique`, they are simply not equal.

- Quantities that cannot be compared: `100円 == 100`, `5 km == 1 kg`, `$5 == 500円`.
- A number and a text that would be equal if it were read as a number: `"5" == 5`, `"1,500円" == 1500円`. What comes from `input` or a file as a text becomes a number with `num`.
- A date and a text that shows the same date: `2026-12-29 == "2026/12/29"`. The function `date` makes a date of it.

The other rules:

- Two exact numbers are compared exactly, all others as approximate numbers.
- Quantities are equal when they are the same amount: `1 km == 1000 m`.
- Maps are equal when they have the same keys with equal values, in any order.
- Objects are equal when they are of the same class and their fields are equal.
- A function or a class is equal only to itself.

### Smaller and larger values

`<`, `<=`, `>`, `>=`, `sort`, `min` and `max` compare numbers, quantities of the same kind, and percentages with numbers; anything with a unit can be compared with 0. Of two dates the earlier one is smaller. Texts are compared character by character, by the numbers of the characters. `false` is smaller than `true`. Lists are compared item by item, and when one is the start of the other, the shorter one is smaller. Everything else is an error.

```osumium
print({a: 1, b: 2} == {b: 2, a: 1}, 1..3 == [1, 2, 3], "a" == 1, nil == false)
print("Z" < "a", [1, 2] < [1, 3], [1] < [1, 0], sorted(["b", "a", "C"]))
print(1 < "2")
```

```text
true true false false
true true true ["C", "a", "b"]
error[type]: cannot order a number and a string
  --> example.os:3
```

## Names

A name gets a value by `=`, `let`, `var`, `for`, `fn`, `class`, `import`, `catch`, or as a parameter.

- The file and every function have variables of their own. Blocks do not: what gets a value in an `if` or a loop is there after it too.
- Inside a function, the variables around it can be read and changed. `x = 1` changes the nearest variable `x` that has a value: first one of the function, then of the functions around it, then of the file. If there is none, the function gets a new one.
- `let` and `var` always make a variable of the function (or file) they are in. A variable made with `let` is constant: giving it another value is an error. What is in a list or map can still change. Another `let`, `var` or `for` with the same name makes it anew.
- When a name gets its value in one place, a `let`, and a later line changes it, the program does not start.
- The names of built-in functions, and `pi`, are used when there is no variable of that name. So a program can use them for itself. A call always means a function: after `total = sum(xs)` or even `sum = sum(xs)`, `sum(ys)` still adds up, because the variable is only a number.
- A name that gets no value anywhere in the file is an error before the program starts. Reading one that has no value yet is an error when it happens.

```osumium
count = 0
fn add(n) {
  count += n
  step = n
}
add(2)
add(3)
print(count)
```

```text
5
```

```osumium
let limit = 10
print(limit)
limit = 20
```

```text
error[name]: 'limit' is a constant (let) and cannot be changed
  --> example.os:3
```

```osumium
print("start")
print(cuont)
```

```text
error[name]: 'cuont' is never defined
  --> example.os:2
```

A function keeps the variables around it, not their values at that time:

```osumium
fn counter() {
  n = 0
  () => { n += 1; n }
}
next = counter()
next()
print(next(), counter()())
```

```text
2 1
```

## Expressions

The parts of an expression are worked out from left to right, each once. These are the operators, from the one that binds most tightly:

| operators | |
|---|---|
| `f(x)` `xs[1]` `a.b` `10%` | |
| `^` | from the right: `2 ^ 3 ^ 2` is `2 ^ 9` |
| `-x` | `-2 ^ 2` is `-4` |
| `*` `/` `mod` | from the left |
| `+` `-` | from the left |
| `..` `..<` | |
| `->` `to` | |
| `==` `!=` `<` `<=` `>` `>=` `in` `not in` | can be chained, but for `not in` |
| `not` | |
| `and` | |
| `or` | |

### Calculating

| | |
|---|---|
| `a + b` | the sum of numbers. A text and any value: one text, in which the value is as `print` shows it. Two lists: a new list. Two maps: a new map, in which the values of `b` win |
| `a - b` | the difference of numbers |
| `a * b` | the product of numbers. A text and a whole number, or a list and then a whole number: repeated that many times |
| `a / b` | the quotient, never cut to a whole number |
| `a mod b` | `a - b * floor(a / b)`: the remainder, with the sign of `b` |
| `a ^ b` | `a` to the power of `b`. Exact for a whole `b`, and for a fraction when the root comes out even |

Anything else is an error: dividing by 0, a result that is not defined (`sqrt(-1)`), other kinds of values. For quantities and percentages see [Units](#units).

```osumium
print(7 / 2, -7 mod 3, 7 mod -3, 2 ^ -1, 8 ^ (1 / 3), (-8) ^ (1 / 3))
print("n = " + 5, "ab" * 2, [1] + [2, 3], [0] * 3, {a: 1, b: 1} + {b: 2})
print(1 / 0)
```

```text
3.5 2 -2 0.5 2 -2
n = 5 abab [1, 2, 3] [0, 0, 0] {a: 1, b: 2}
error[math]: division by zero
  --> example.os:3
```

### Conditions

A condition is `true` or `false`; `nil` counts as `false`. Any other value is an error. `and` and `or` look at the right side only when the left one does not decide, and give `true` or `false`.

`a < b < c` means `a < b and b < c`, with `b` worked out once. This goes for all comparisons.

`x not in xs` is `not (x in xs)`. `x in xs` is true when a list has an item equal to `x`, a map has the key `x`, a text contains the text `x`, or `x` is a whole number of the range. A quantity and a range cannot be compared, which is an error.

```osumium
age = 15
print(13 <= age < 20, age in 1..12, "ab" in "cabin", "a" in {a: nil})
print(nil or age > 10, not nil)
if age { print("?") }
```

```text
true false true true
true true
error[type]: a condition must be true or false, but got 15 (number)
  --> example.os:4
```

### Ranges

`a..b` holds the whole numbers from `a` to `b`, both included; `a..<b` leaves out `b`. It is empty when there are none. Both ends have to be whole numbers, or both [dates](#dates): then it holds the days. A range behaves like the list of its numbers, but cannot be changed.

### Positions

Positions start at 1, and -1 is the last. `xs[a..b]` gives the part from `a` to `b` as a new list or text, as far as there is one. In a map, `m[key]` is the value of a key.

A list of maps has a column of every key: `rows["price"]` is the list of all prices, and the same as `rows.price` ([more](#after-a-point)).

A position that does not exist is an error, and so is a key that is not there; `get(m, key, default)` gives a default instead. Characters of a text can be read, not changed.

```osumium
xs = [10, 20, 30, 40]
print(xs[1], xs[-1], xs[2..3], xs[-2..-1], xs[3..9], xs[4..2])
print("hello"[2..3], (5..9)[2])
xs[2] = "new"
print(xs)
i = 0
print(xs[i])
```

```text
10 40 [20, 30] [30, 40] [30, 40] []
el 6
[10, "new", 30, 40]
error[index]: positions start at 1 (there is no [0])
  --> example.os:7
```

Where a program says `xs[0]`, this is found before it starts.

### After a point

`x.name` is the first of these that exists:

1. the value of the key `name`, if `x` is a map, or the field or method `name`, if it is an object. A method is called without arguments.
2. a column, if `x` is a list whose first item is a map or an object with `name`: the list of what all its items have there. So `sum(rows.price)` adds up the prices in a table. When one of the others has no `name`, that is an error.
3. `name(x)`, for a function `name` of the program or a built-in one.

In an empty list every column is empty, so that `sum(rows.price)` is 0. Columns are read, not changed: `rows.price = 5` is an error.

In the same way `x.name(a, b)` calls what is in the map or object, or is `name(x, a, b)`.

```osumium
p = {name: "Hana", greet: other => "Hi, {other}!"}
print(p.name, p.greet("Ken"), p.len)
rows = [{item: "Tea", price: $3}, {item: "Cake", price: $4.50}]
print(rows.item, sum(rows.price), rows.len)
print([3, 1, 2].sorted.map(x => x * 10))
fn twice(x) => x * 2
print(5.twice)
```

```text
Hana Hi, Ken! 2
["Tea", "Cake"] $7.50 2
[10, 20, 30]
10
```

### `match`

`match x { … }` gives the result of the first case that fits, or `nil` when none does. The result of a block is its last value. A pattern fits when

- it is a range and `x` lies in it. An end can be left out, and the ends can be any values that can be compared, not only whole numbers.
- it is a class and `x` is an object of it or of one of its children.
- it is a function and gives `true` for `x`. It has to have a name: `n => …` in a `match` is the pattern `n` and its result.
- it is anything else and equal to `x`.

Values are compared as with `<` and `==`: a quantity and a pattern without a unit are an error, unless the pattern is 0.

`else` or `_` fits everything, and comes last.

```osumium
fn even(n) => n mod 2 == 0
fn kind(x) => match x {
  0 => "nothing"
  1, 2, 3 => "a few"
  ..<0 => "below zero"
  even => "even"
  else => "odd"
}
print(kind(0), kind(2), kind(-1.5), kind(10), kind(11))
```

```text
nothing a few below zero even odd
```

### What can be read in two ways

What would run with another meaning than its writer had in mind is an error before the program starts:

| written | why, and what to write |
|---|---|
| `2026/12/28`, `12/28/2026`, `2026-1-5` | a calculation, not a date. A date is written `2026-12-28`; a calculation has spaces: `2026 / 12 / 28` |
| `"2026-12-28" + 3 days` | a text, not a date: this would write the two next to each other. A date has no quotes |
| `print(today)`, `"Total: {sum}"` | the name of a function without a call. Write `today()` |
| `print (1 + 2) * 3`, `print -5` | does `print` get all of it, or only what is in parentheses? Write `print((1 + 2) * 3)` and `print(-5)` |
| `2(1 + 2)` | a product needs its sign: `2 * (1 + 2)` |
| `10 % 3` | `%` always means percent. A remainder is `10 mod 3`, a part of something `200 * 5%` |
| `n + 1`, `n == 5` or `100 / n` after `n = input("How many? ")` | `input` gives a text. Write `n = num(input("How many? "))` |

For `1,500` and `007` see [numbers](#numbers), for `100円 == 100` and `"5" == 5` [equal values](#equal-values), for `1/2 h` [writing units](#writing-them).

What may be meant as it is written does not stop the program. `osumium check` and the editors warn about it:

- `[3 -1]` holds one value, a difference, and not two.
- `1.250 €` is 1.25 €, as a point always stands before the decimals. Many countries write 1250 € like that. Where such an amount is compared or rounded, there is no warning.
- `a + b` for two texts that somebody typed, and `a * 3`: `5` and `3` make `53`, not `8`.
- A variable with the name of a function of the program or of an imported file. From then on the name stands for the value.
- `for name, price in [("tea", 3), …]`. In Python this takes the pairs apart; in Osumium the first name counts.
- A value that nobody uses, such as a line with nothing but `x == 2`, or one that starts with `+`.

```osumium
print(2026 / 2 / 1)
people = input("How many people? ")
print($120 / people)
```

```text
error[type]: 'people' is a text: 'input' gives what somebody types as a text
  --> example.os:3
```

## Units

A quantity is a number with a unit. The [reference](reference.md) and `osumium help` say which functions work with them; [a page of its own](units.md) lists the units that Osumium knows, with their names in seven languages: length, area, volume, mass, time, speed, temperature, energy, power, pressure, frequency, electricity, angles, data and money.

The name of a unit means the same in every program, whatever its language. That is why words that differ between languages are no units: `libra` and `livre` (a weight or money), `once` (an ounce or eleven), `mil` (a thousand or a million).

### Writing them

- Units are combined with `/` and `*` and raised to a power: `60 km/h`, `9.8 m/s^2`, `5 m²`. There is no space around `/` and `*`; with spaces they calculate, so that `60 km / h` divides by a variable `h`.
- `^` after a unit belongs to the unit, with or without spaces: `3 m ^ 2` are 3 square metres, and `(3 m) ^ 2` are 9.
- Number words are part of the number: `3万`, `2 dozen`, `5 million`, `3万円`. Words that only count, such as `3 pieces` or `3個`, leave a plain number.
- Any other word after a number is a unit of its own: `3 apples`. It goes only with itself.
- A variable is never taken for a unit. `1000円/people` is an error in a program that has a variable `people` there, and the hint says how to write it. Only directly after a number a unit may be called like the variable for it: `apples = 5 apples`.
- Fuel is counted for 100 km, and what is in food for 100 g. After one unit of volume, energy or weight, `/100km` and `/100 g` are part of the unit: `7.2 L/100km`. After `->` it goes with any unit: `-> 円/100g`. Elsewhere a number after `/` divides: `1000円/5kg` is `200円/kg`.
- `1/2 h` could be half an hour or one in two hours, and `3 m² ^ 2` could be read in two ways as well. Both are errors. `1 h / 2` and `1 / (2 h)` say what is meant.

### Calculating with them

| | |
|---|---|
| `a + b`, `a - b`, `a mod b` | need units of the same kind. The result has the unit of `a` |
| `a * b`, `a / b` | combine the units; when they cancel out, a plain number is left |
| `a ^ n` | for a whole `n` |
| `a -> unit` | the same amount in another unit of the same kind |

Some units are two others in one word, and Osumium knows it when they are multiplied or divided: `60 mph * 2 h` is `120 mi`, `100 W * 3 h` is `300 Wh`, `1 kWh / 100 W` is `10 h`, `1500 W / 100 V` is `15 A` and `5 GB / 100 Mbps` is `400 s`.

A plain number does not go with a quantity, and neither do quantities of different kinds: adding, comparing or converting them is an error. Only 0 is the same in every unit. It can be added to any quantity, compared with it and converted, so that a sum can begin with `0`.

Converting is exact. A quantity is shown with a space before a unit that starts with a Latin or Greek letter, and without one otherwise. The names of units that Osumium knows change with the number, by the rules of their language: `1 day`, `2 days`, `1.5 days`, but `1.5 jour`. Below the line of a fraction there is always one of them: `10 kWh/day`.

```osumium
print(5 km + 300 m, 90 km / 2 h, 3 m * 4 m, 10 m / 2 m, 1.5 h -> min)
print(1時間30分 + 45分, 60 km/h * 20 min, 3万円 + 5000円, 3 m ^ 2, (3 m) ^ 2)
print(3 apples + 2 apples, 12 dozen, 0 + 300円, 0 -> km)
print(5 km + 1 kg)
```

```text
5.3 km 45 km/h 12 m² 5 90 min
2.25時間 20 km 3.5万円 3 m² 9 m²
5 apples 144 300円 0 km
error[unit]: units do not match: 5 km (length) and 1 kg (mass) cannot be added
  --> example.os:4
```

```osumium
people = 4
print(1000円 / people)
print(1000円/people)
```

```text
error[unit]: 'people' is a variable of this program, so it cannot be a unit
  --> example.os:3
```

### Percentages

`10%` is the number 0.1, shown as a percentage. It means a part of what it is used with:

| | |
|---|---|
| `x + 10%`, `x - 10%` | 10 percent more or less than `x`, a number or a quantity |
| `x * 10%`, `10% * x` | 10 percent of `x`: a value of the same kind as `x` |
| `10% + 5%`, `10% / 2` | `15%`, `5%` |
| `10% / 5%`, `1000 / 10%`, `10% ^ 2` | calculate with the numbers: `2`, `10000`, `0.01` |
| `x -> %` | a number as a percentage: `45 / 60 -> %` is `75%` |

- The percentage comes after the amount: `10% + 1000円` is an error.
- Each percentage is of what stands before it. `1000円 + 10% - 10%` takes 10 percent off 1100円, and `1000円 + 8% + 2%` is not `1000円 + (8% + 2%)`.

```osumium
print(1000円 + 10%, 1000円 - 10%, 1000円 * 10%, 1000 + 1000 * 10%)
print(1000円 + 10% - 10%, 1000円 + 8% + 2%, 1000円 + (8% + 2%))
print(10% + 5%, 50% * 10%, 10% * 3, 10% == 0.1, 45 / 60 -> %)
print(10% + 1000円)
```

```text
1100円 900円 100円 1100
990円 1101.6円 1100円
15% 5% 0.3 true 75%
error[unit]: units do not match: 10% (plain number) and 1000円 (money (JPY)) cannot be added
  --> example.os:4
```

### Temperatures

A temperature is a point on its scale: °C, °F or K. `->` gives the same point on another scale, and comparing minds the scales too.

- Two temperatures are added, subtracted and used with `mod` on one scale only, where the second one is a difference. On two scales that is an error, because `20 °C + 9 °F` could be meant in two ways.
- `30 °C - 20 °C` is `10°C`, which is a point again when it is converted. To get a difference on another scale, convert before subtracting.
- `avg` takes all values on the scale of the first one.
- In a unit with `/` or `*`, degrees are differences: `10 °C/h -> °F/h` is `18°F/h`.

```osumium
print(20 °C -> °F, 20 °C + 5 °C, 30 °C - 20 °C, 20 °C < 70 °F)
print((30 °C -> °F) - (20 °C -> °F), avg([20 °C, 68 °F]), 10 °C/h -> °F/h)
print(20 °C + 9 °F)
```

```text
68°F 25°C 10°C true
18°F 20°C 18°F/h
error[unit]: 20°C and 9°F are on different temperature scales
  --> example.os:3
```

### Money

Each currency is a unit of its own kind. Osumium knows no exchange rates; a program that has one can write `$5 * 150円/$`. The sign of a currency can stand before the number or after it, and an amount is shown the way it was written: `$5`, `¥1000`, `5 €`, `0.30 €/kWh`. Both mean the same, and a sum is shown like its first amount: `5 € + €2` is `7 €`. `¥` is always the yen, and `元` the yuan.

**Nothing is rounded on its own.** 8 percent of 98円 are 7.84円, and a third of 1000円 is exactly a third. A program says itself where it [rounds](#rounding), since that decides who pays: tax for each article or for the sum, and who gets the yen that is left over.

```osumium
price = 98円
print(price * 8%, price + 8%, floor(price + 8%))
print("three times:", floor(price + 8%) * 3, "or for all together:", floor(price * 3 + 8%))

bill = 10000円
each = floor(bill / 3)
print("each {each}, and {bill - each * 3} is left")
print(1000円 / 3, 1000円 / 3 * 3 == 1000円, $5 * 150円/$)
print($5 + 1000円)
```

```text
7.84円 105.84円 105円
three times: 315円 or for all together: 317円
each 3333円, and 1円 is left
333.333333333333…円 true 750円
error[unit]: units do not match: $5 (money (USD)) and 1000円 (money (JPY)) cannot be added
  --> example.os:9
```

Amounts with one decimal place are shown with a second one: `$5.50`. Yen, won, dong and Chilean pesos have no cents, so theirs stay as they are.

### What units are worth

- A year is 365 days, and a month a twelfth of it: 30.41666… days. Calculations with [dates](#dates) follow the calendar instead.
- `KB` `MB` `GB` go in steps of 1000, `KiB` `MiB` `GiB` in steps of 1024. `Mbps` counts bits, `MB` bytes.
- `cup` `tbsp` `tsp` `gal` `floz` are the American ones. カップ is 200 ml, 大さじ 15 ml and 小さじ 5 ml; 坪 畳 尺 寸 升 合 are those used in Japan.
- `billion` is 10^9 and `trillion` 10^12; `万` is 10^4, `億` 10^8 and `兆` 10^12.

## Dates

A date is a day of the calendar, without a time of day. Osumium uses the present (Gregorian) calendar for all years from 1 to 9999.

### Writing and reading them

- `2026-12-29`: four digits, two and two, with `-` between them and no spaces. The way of writing dates in Japanese, Chinese and Korean means the same: `2026年1月5日`, `2026년 1월 5일`. A day that does not exist, such as `2026-02-30`, is an error before the program starts.
- `date(text)` makes a date of a text that starts with the year: `2026-12-29`, `2026/1/5`, `2026.1.5`, `2026年1月5日`, `20261229`. A time of day after it is left out.
- For any other order it needs a second text, which says what comes first: `date("29/12/2026", "d/m/y")`. Nobody can know whether `5/6/2026` is in May or in June, so without it this is an error. The year always needs four digits.
- `date(2026, 12, 29)` makes a date of three numbers, and `today()` gives today's.

A date is shown as `2026-12-29`, also in texts, JSON and CSV files. `format(day, "d/m/yyyy")` writes it in another way: `yyyy` or `yy`, `mm` or `m` and `dd` or `d` stand for its parts. `%d/%m/%Y` works as well.

### Its parts

`day.year`, `day.month` and `day.day` are numbers. `day.weekday` is a text such as `"Tuesday"`, and `day.year_month` one such as `"2026-12"`, which is handy for `group`. Each part has a name in every language (`day.年`, `day.mes`), and that of the weekday also chooses the language of the answer: `day.曜日` is `"火"`.

### Calculating with them

| | |
|---|---|
| `date - date` | the time between the two in days: `28 days` |
| `date + time`, `date - time` | a date, so many days later or earlier. The time has to be whole days: `2 weeks` and `48 h` are, `36 h` are not |
| `date + 1 month`, `date - 2 years` | the same day of another month. Where a month is too short for it, its last day: `2026-01-31 + 1 month` is `2026-02-28`. Only whole months and years |
| `years_between(a, b)`, `months_between(a, b)` | how many whole years or months lie between them. This is how to calculate an age |

A plain number cannot be added to a date, because it could mean days or months. Everything else that is not in the table is an error too.

`a..b` holds every day from `a` to `b`. With it a loop goes through the days, `in` asks whether a day is among them, and `match` finds the time in which a day lies.

```osumium
due = 2026-01-31
print(due + 1 month, due - 2 weeks, due.weekday, format(due, "d/m/yyyy"))
print(2026-12-29 - due, years_between(1985-04-12, 2026-12-29))
for day in 2026-12-30..2027-01-02 { print(day, day in 2026-12-01..2026-12-31) }
print(date("29/12/2026", "d/m/y") == 2026-12-29, date("5/6/2026"))
```

```text
2026-02-28 2026-01-17 Saturday 31/1/2026
332 days 41
2026-12-30 true
2026-12-31 true
2027-01-01 false
2027-01-02 false
error[type]: cannot read '5/6/2026' as a date
  --> example.os:5
```

### Times of day

A time of day is the time since midnight, a quantity in hours. `time(text)` reads it: `17:45`, `5:45 pm`, `午後5時45分`, `17h45`. The difference of two is how long something takes, and goes with everything that has hours: `(time("17:45") - time("9:00")) * $20/h` is `$175`. `format` writes hours as on a clock: `h`, `m` and `s` stand for hours, minutes and seconds.

`now()` gives a map with the date and the time of day: `now().hour`.

```osumium
worked = time("17:45") - time("9:00") - 45 min
print(worked, format(worked, "h:mm"), worked * $20/h)
```

```text
8 h 8:00 $160
```

## Numbers in texts and files

`num(text)` reads a number the way people write it: with full-width digits, spaces around it, commas between groups of three digits (`1,234,567.89`), units and signs of currencies that Osumium knows (`5 km`, `-$5.50`, `$0.17/kWh`), and in several parts (`1時間30分`). For everything else it is an error, also for `1,23`, which is 1.23 in some countries and a slip in others. `num(text, ",")` reads the numbers of those countries. They have a comma before the decimals, and points or spaces between groups of three digits: `1.234,56 €`, `1 234,5 km`.

`read_csv(path)` reads a table whose cells are separated by commas, semicolons or tabs, whichever its first line has. That line has the names of the columns, and every other one becomes a map.

- A cell is a number when `num` can read it. It stays text when a word that only counts would be lost: `5人`, `3階`.
- A cell is a date when it is written with the year first, as `2026-12-29`, `2026/1/5` or `2026年1月5日`. For any other order it stays text, and `date` makes a date of it.
- When a cell of a column is a code, the whole column stays text. Codes are digits that begin with 0 (`007`), a `+` with at least 7 digits (a telephone number), and digits with an E between them (`1E5`).
- An empty cell is an empty text, and in a column with numbers `nil`. So is one that a short row leaves out.
- A second column of the same name is called `name2`; a column without a name has its number for a name, `"3"`.
- A row with more cells than the first line is an error. Most often a number with a comma in it needs quotes.

Numbers may have a point before their decimals, or a comma. A number that can be read in one way only is read in that way. The others are read as the rest of the file shows it:

| A cell | is read as |
|---|---|
| `3.20`, `1,250.00` | 3.2 and 1250 |
| `3,20 €`, `1.250,00`, `1 250,00` | 3.20 €, 1250 and 1250 |
| `3,20` | 3.2, when semicolons separate the cells or when the numbers of the file have commas before their decimals. Otherwise it stays text, as it may be a list. |
| `1.250`, `1,250` | 1.25 and 1250, when the other numbers of the file have points before their decimals; 1250 and 1.25, when they have commas |

When no other number of the file shows how `1.250` or `1,250` is meant, or when some have points and some commas, it is an error, because the difference is a thousandfold. Only in a file with commas or tabs between its cells is such a number read with a point before its decimals, unless it is money with a point: `1.250 €`. `read_csv(path, ",")` and `read_csv(path, ".")` say which sign stands before the decimals, and read all numbers of the file in that way.

`write_csv(path, rows, ",")` writes a comma before the decimals and semicolons between the cells, for spreadsheets of those countries. Where a number would have three decimals then, it gets a fourth, and so does money in every file: `1.1250 €`.

`write_csv(path, rows)` and `json_text(value)` write all digits of a number, or as many as an approximate number needs when it has no end. What they write can be read again; `1 / 3` is then the approximate number 0.3333333333333333. `nil` is an empty cell. In JSON an amount is a text and an object a map of its fields; a function cannot be written.

`json_parse(text)` reads only what the standard of JSON allows: texts and keys stand in double quotes, there is no comma after the last item, and a number is not written `01`, `.5` or `5.`. `null` becomes `nil`. The last value counts when a key is there twice.

`sum` and `avg` take numbers and quantities only. A text or `nil` among the values is an error, so that nobody misses it.

```osumium
write_text("shopping.csv", "code,item,price\n007,apple,120円\n012,grapes,\"1,280円\"\n013,pear,\n")
rows = read_csv("shopping.csv")
for row in rows { print(row) }
print(sum(rows.filter(r => r.price != nil), r => r.price))
print(sum(rows, r => r.price))
```

```text
{code: "007", item: "apple", price: 120円}
{code: "012", item: "grapes", price: 1280円}
{code: "013", item: "pear", price: nil}
1400円
error[type]: sum needs numbers, but one of the values is nil
  --> example.os:5
```

```osumium
write_text("costs.csv", "what;price\nrent;1.250 €\nbread;3,20 €\n")
print(read_csv("costs.csv"))
write_text("costs.csv", "what;price\nrent;1.250 €\nbread;3 €\n")
print(read_csv("costs.csv", ","))
print(read_csv("costs.csv"))
```

```text
[{what: "rent", price: 1250 €}, {what: "bread", price: 3.20 €}]
[{what: "rent", price: 1250 €}, {what: "bread", price: 3 €}]
error[file]: '1.250 €' in line 2 can be 1250 € or 1.25 €
  --> example.os:5
```

## Statements

### Giving values

`x = value` gives a value to a variable, `xs[i] = value` to a position or key, `x.name = value` to a key of a map or a field of an object. A key that is not there is added; a position has to exist.

`x += value` means `x = x + value`, and `-=`, `*=`, `/=` in the same way. The right side is worked out first, then `x` is read. For `xs[i] += value`, `xs` and `i` are worked out once, before the right side.

### Choosing

`if condition { … } else { … }` runs one of its blocks. It is a value as well: that of the last statement in the block that ran.

```osumium
age = 10
price = if age < 12 { 500 } else { 1000 }
name = if age < 6 then "small child" else if age < 18 then "child" else "adult"
print(price, name)
if age < 6 then print("free") else print("{price} yen")
```

```text
500 child
500 yen
```

### Loops

- `while condition { … }` looks at the condition before each round.
- `repeat n { … }` runs `n` times, for a whole `n` from 0 on; `repeat { … }` runs until something ends it.
- `for x in xs { … }` runs for every item of a list or range, every key of a map or every character of a text. `for i, x in xs` gives the position as well, and `for key, value in m` the key and the value. The loop goes through what was there when it began, even if the list changes.

`break` ends the innermost loop, and `continue` goes on with its next round. The variables of a `for` are ordinary variables, and have their last value after the loop.

```osumium
for i, letter in "ab" { print(i, letter) }
for name, price in {tea: 300, cake: 450} { print(name, price) }
xs = [1, 2]
for x in xs { push(xs, x * 10) }
print(xs)
n = 0
repeat {
  n += 1
  if n mod 2 == 0 { continue }
  if n > 5 { break }
  print(n)
}
```

```text
1 a
2 b
tea 300
cake 450
[1, 2, 10, 20]
1
3
5
```

A function that is made in a round of a loop keeps the variables of that round as they are when it ends: those of the `for`, those that the round gives a value before it does anything else with them, and those that are only in the loop. While the round runs, both have the same variable. What was there before the loop and is only added to stays one variable for all.

```osumium
total = 0
show = []
for name, price in {tea: 300, cake: 450} {
  line = "{name}: {price}"
  push(show, () => {
    total += price
    print(line, total)
  })
}
for f in show { f() }
```

```text
tea: 300 300
cake: 450 750
```

## Functions

`fn name(a, b = 1) { … }` makes a function. All functions of a file, or of a function's body, are there before its first line runs, so one can be called above the place where it is written. When a name is given to two functions, the last one counts at the start, and later the one whose line has run last.

- The value of a call is that of `return`, or else the last value of the body. When the last statement is an `if` or a block, it is the last value in there. After any other statement it is `nil`.
- Arguments are given in order, or by name after those: `f(1, b: 2)`. Each parameter needs exactly one value. A parameter with a default can be left out; the default is worked out at each call that needs it, and can use the parameters before it. Parameters with defaults come last.
- Built-in functions take their arguments in order only. After these, the functions for windows take [how something should look](windows.en.md#design) by name: `button("Add", corners: 0) { … }`.
- `x => x + 1`, `(a, b) => a + b` and `fn(a, b) { … }` are functions without a name. Functions are values like any others.

```osumium
fn price(amount, count = 1, off = amount * count >= 1000) {
  total = amount * count
  if off { total - 100 } else { total }
}
print(price(300), price(300, 4), price(300, off: true), price(count: 5, amount: 10))
print(price(1, 2, 3, 4))
```

```text
300 1100 200 50
error[type]: price(amount, count = 1, off = amount * count >= 1000) takes 1 to 3 arguments (4 given)
  --> example.os:6
```

A function that is given to a built-in function gets only as many arguments as it takes. `map` and `filter` give the item and its position; `reduce` gives the result so far and the item; `sort`, `sorted`, `min`, `max`, `sum`, `avg`, `count`, `any` and `all` give the item. When the first argument is a map, each of them gives the value and its key. A class or a built-in function gets the item only. `sort` and `sorted` keep the order of items that are equal.

```osumium
print(map(["a", "b"], (x, i) => "{i}{x}"), filter({a: 1, b: 2}, (v, k) => k == "b"))
print(sorted(["pear", "fig", "kiwi"], len), max([3, -5], abs), reduce(1..5, (a, b) => a * b))
```

```text
["1a", "2b"] {b: 2}
["fig", "pear", "kiwi"] -5 120
```

`map`, `filter`, `sorted`, `first(…, n)` and `last(…, n)` make a new map of a map, and `sum`, `avg`, `median`, `min`, `max`, `count`, `any` and `all` use its values. Without a function, `sorted` puts a map in the order of its keys.

```osumium
prices = {tea: $3, rice: $9, milk: $2}
print(sorted(prices), sorted(prices, price => price, "desc"))
print(first(sorted(prices, price => price), 1), sum(prices), median(prices))
```

```text
{milk: $2, rice: $9, tea: $3} {rice: $9, tea: $3, milk: $2}
{milk: $2} $14 $3
```

`push`, `insert`, `sort` and `shuffle` change the list that they get, and give no value. Using what they give, as in `ys = sort(xs)`, is an error before the program starts. `sorted(xs)` gives a new list.

What each built-in function does is in the [reference](reference.md).

### Blocks after calls

A call that is a statement can have a block after it, in the same line. The block is a function without parameters, and the call gets it as its next argument in order. A name with only a block after it is called with it.

```osumium
fn boxed(title, body) {
  print("+-- {title}")
  body()
  print("+--")
}
fn twice(body) {
  body()
  body()
}
count = 0
boxed "Tea" {
  price = 300
  print(price)
}
twice { count += 1 }
print(price, count)
```

```text
+-- Tea
300
+--
300 2
```

- When the block runs, and how often, is up to the function.
- The names in the block are those of the place where it is written, as in the block of an `if`. What gets a value there is there after it too, once the block has run. Only the variables of a `for` in it are its own.
- `return` ends the block, not the function around it. `break` and `continue` cannot leave it.
- `f {a: 1}` is no call with a map: that needs parentheses, `f({a: 1})`.

## Classes

`class Name { … }` makes a class: a list of fields, and methods. Calling the class makes an object. Its arguments are the values of the fields, in order or by name; a field with a default can be left out. If there is a method `init`, it is then called without arguments. A field after `let` cannot be changed later. Classes are there before the first line runs, so a program can use them above the place where they are written.

In a method, `self` is the object. The class `Child(Parent)` has the fields and methods of the parent first. `Parent` is the name of a class, of this file or of another one (`shapes.Square`). What the child defines again replaces the parent's: a field keeps its place and gets the new default. `Parent.method(self, …)`, with the name of the class, calls the parent's method.

```osumium
class Account {
  owner
  balance = 0
  fn deposit(amount) {
    self.balance += amount
    self
  }
}
class Savings(Account) {
  rate = 2
  fn deposit(amount) { Account.deposit(self, amount + self.rate) }
  fn str() => "{self.owner}: {self.balance}"
}
a = Account("Ann")
a.deposit(50).deposit(5)
b = Savings("Bob", rate: 10)
b.deposit(100)
print(a, b, type(b))
```

```text
Account(owner: "Ann", balance: 55) Bob: 110 Savings
```

## Errors

`throw value` stops what is going on; the value can be anything. `error(value)` does the same as a function. Mistakes that Osumium finds while a program runs are thrown in the same way.

`try { … } catch e { … }` runs the second block when the first one is stopped, with the value in `e`; for a mistake that Osumium found, that is its message as a text. `finally { … }` runs in the end in any case. If it is left by `return`, `break`, `continue` or an error, that counts, and not what was before.

`exit(code)` ends the program and cannot be caught, but `finally` blocks still run.

```osumium
fn read(text) {
  try {
    return num(text)
  } catch e {
    print("not a number:", e)
  } finally {
    print("read", text)
  }
}
print(read("5"), read("x"))
throw {code: 7}
```

```text
read 5
not a number: 'x' is not a number
read x
5 nil
error[thrown]: {code: 7}
  --> example.os:11
```

An error that nobody catches ends the program. It is shown with its kind, the place, a hint if there is one, and the functions that were running, with where each was called. The kinds are `syntax`, `name`, `type`, `unit`, `math`, `index`, `permission`, `file`, `test`, `thrown` and `limit`. Messages are in the language of the program or of its reader, and are not part of this specification.

These are found before the program starts: anything that does not follow the grammar, names that never get a value, and environment variables read without the line `needs env`. Then nothing of it runs.

The `osumium` command ends with 0 when all went well, 1 after an error or a failed test, 2 when it was called in a wrong way, and 3 when the answer was not yes for a program that reads environment variables. `exit(code)` chooses the number.

## Everyday wording

These forms are other ways to write what is described above. They mean exactly that, and `osumium fix --standard` rewrites them.

**A call without parentheses**, as a statement of its own: `print "total:", x`. The first value starts with a number, a text or a word: `print -5` is a subtraction, and `print [1]` looks for a position.

**Other words for a function.** When a program calls a function that it does not define and that has none of the built-in names, Osumium looks for it among the [other words](reference.md#ほかの言い方--other-words) (`show` for `print`), then among the forms of verbs (`表示する`, `출력하세요`, `imprime`, or `挨拶する` for a function `挨拶` of the program).

**The order of Japanese.**

| written | means |
|---|---|
| `条件 なら { … }` | `もし 条件 { … }` (if) |
| `条件 の間 { … }` | while |
| `3回 繰り返す { … }` | repeat |
| `それぞれ x を xs から { … }` | for x in xs |
| `値 を 返す`, `値 を 投げる` | return, throw |
| `人 の 名前`, `人の名前` | `人.名前` |

**Sentences** in Japanese and Korean name the values first, each with a particle, and the function last: `「こんにちは」を表示する`, `果物 に 「みかん」 を 追加する`, `"안녕"을 출력하세요`. The values are given in the order in which they stand. For the functions that put something into something, or take it out, the particles decide instead, so that `果物 に 「みかん」 を 追加する` and `「みかん」 を 果物 に 追加する` both mean `追加(果物, 「みかん」)`.

**Comparing in a Japanese sentence.** Two values can be compared as `点が60以上なら { … }` says it, with `は` in the place of `が` too, and with or without spaces.

| written | means |
|---|---|
| `点が60以上`, `点が60以下` | `点 >= 60`, `点 <= 60` |
| `点が60未満`, `点が60より小さい` (`少ない`, `低い`) | `点 < 60` |
| `点が60より大きい` (`多い`, `高い`), `点が60を超える` | `点 > 60` |
| `締切が2027-01-01より前`, `より後` | `締切 < 2027-01-01`, `締切 > 2027-01-01` |
| `締切が2027-01-01以前`, `以降` | `締切 <= 2027-01-01`, `締切 >= 2027-01-01` |
| `点が60なら`, `点が60でなければ` | `点 == 60 なら`, `点 != 60 なら` |
| `点が60以上80未満` | `60 <= 点 < 80` |
| `点が60以上かつ欠席が3以下` | `点 >= 60 かつ 欠席 <= 3` |

After it stand `なら`, `の場合`, `ければ` or `たら` (if), or `間` (while). When the program has no name such as `点`, that is an error.

**Joined, ordered and divided.** In Japanese a verb that ends in `〜して` gives its result to the next one: `点数を並べ替えて表示する` is `表示(並べ替えた(点数))`. `多い順に`, `大きい順に` and `新しい順に` sort with `"降順"`, `少ない順に`, `小さい順に` and `古い順に` without it, and `点の多い順に` sorts by the column `点`. A statement such as `数を多い順に並べる` sorts `数` itself. `明細の金額を費目ごとに合計する` is `グループ分け(明細, 行 => 行.費目, 仲間 => 合計(仲間.金額))`. `"./家計簿.csv" を読み込む` reads a file in the way that the end of its name says. `"./data" を読む許可が必要` is `必要 ファイル.読む "./data"`, and `"./out" に書く許可が必要` is `必要 ファイル.書く "./out"`. `時刻を表示する` shows the time of day.

**What a [block](#blocks-after-calls) is for** can come first in Japanese, when it is a text: `「お茶」枠 { … }` and `「お茶」の枠 { … }` mean `枠 「お茶」 { … }`, for a function `枠` of the program.

A name that the program defines always comes first, before all of this.

```osumium
fruit = ["apple"]
add fruit, "orange"
show "I have", fruit.length, "kinds of fruit"
```

```text
I have 2 kinds of fruit
```

## Translating

A program can use the words of any of the seven languages, and mix them. That changes nothing about what it means: `もし`, `si` and `if` are the same keyword, and `表示`, `imprimir` and `print` the same function. `osumium translate` writes a program in the words of another language. The translation has the same syntax tree. So it calculates and prints the same, and stops at the same mistakes.

Keywords, names of built-in functions and the words in `needs` lines are translated, and [everyday wording](#everyday-wording) becomes the usual wording of the other language. Names that the program defines, texts, comments, units and the layout stay as they are. Wherever a new word could mean something else, the translation avoids that:

- A name that is a keyword in the other language gets [backticks](#names-and-keywords).
- A built-in function keeps its name if the program has a name of its own like the translated one.
- A word after a `.` stays if it may be a key or a field of the value: `row.length`.
- A word that only counts goes where the other language has none: `3回` becomes `3`.

Below is the Spanish translation of `si = 3` and `if si > 2 { print(si) }`.

```osumium
`si` = 3
si `si` > 2 { imprimir(`si`) }
```

```text
3
```

Values look the same in every language: `nil`, `true`, and the names that `type(x)` gives. Only where Osumium itself chooses a unit, it is one of the program's language: the days between two [dates](#dates) are `28 days` in an English program and `28日` in its Japanese translation, which is the same amount. And in tables and windows, the [sign between the thousands](#how-values-are-shown) goes by the reader. Messages are for people, so their language is that of the program or its reader. This includes the text that `catch e` gives for a mistake which Osumium found. A program can show that text but should not compare it.

## Programs of several files

`import "tools.os"` runs another file and gives the name `tools` to a map with everything that has a value at its end: variables, functions, classes. `import "tools.os" as t` chooses the name. The ending `.os` can be left out. The file is looked for from the folder of the file that imports it.

- A file runs once, when a program first comes to an `import` of it. Every `import` of it gives the same map.
- The map holds the values that the names had at the end of the file. If a function of the file changes a variable later, the map does not follow.
- Files that import each other in a circle are an error.
- Only `.os` files can be imported. An imported file can use the folders and environment variables of the program that is run; its own `needs` lines do not count.

## Files and environment variables

A program can calculate, print, read the keyboard, know the time and its arguments, and read and write files. Names of files are looked for from the folder in which the `osumium` command is called. **Osumium does not ask before a program uses files.** What you can read and write, the program can too. `osumium explain` says which files these are, without running the program. Where a name is not written in the program, it says "files that it chooses while it runs".

Lines at the top level of the file that is run settle what it can use:

| | means |
|---|---|
| `needs files.read "folder"` | of all files, it can read only those in this folder and the folders in it |
| `needs files.write "folder"` | it can write only there. Folders are made when they are needed |
| `needs env` | it can read environment variables. That always needs this line |

- With one `needs files.…` line, a program can do only what these lines say. One that has only `needs files.read "data"` can neither read outside of `data` nor write anywhere. Without a folder, the current one is meant.
- When such a program uses a file, Osumium first finds out which place is meant: it takes `.` and `..` out of the path as it is written, and then follows symbolic links, also those that lead to something that is not there yet. If that place is not in one of the folders, it is an error of the kind `permission`, in whatever way the function was called. This goes for `file_exists` too: a program cannot find out what there is elsewhere.
- The folders in the lines are followed in the same way. If one is a link, the place that it leads to counts.
- The lines are those of the program that is run, and not of a function or a file. A function such as `read_text` can be put in a variable or a list, or handed to another function or an imported file: that changes nothing about the folders it can use.
- `osumium` asks before it runs a program with the line `needs env`. `--allow` says yes. When Osumium cannot ask, or the answer is no, the program does not run. A program that reads environment variables without the line is an error before it starts.
- There are no functions for the network, for starting other programs, or for reaching anything outside in another way.

These lines do not limit how long a program runs or how much memory it takes. A program that can write to a folder can also replace the files in it. Osumium looks where a path leads when it opens the file: it does not protect against another program that exchanges folders at that very moment, and a hard link is a file like any other.

### Who sees to it

| how it runs | who keeps it to its lines | does Osumium ask before it reads environment variables? |
|---|---|---|
| the `osumium` command | the command | yes |
| the `osumium` command made with the [compiler written in Osumium](../bootstrap/README.md) | the running program, which has the lines in it | yes |
| an executable from `osumium build` | the same | no: whoever builds it has said yes |
| a WebAssembly module, with `node host/run.mjs` | `host/osumium.mjs`, by the lines that the module has in it | yes |
| a module in [your own JavaScript](javascript.en.md) | the same; besides, it gets only the files that you hand to it | no |
| the [playground](../web/README.md) | `host/osumium.mjs`; its files are only those in the page | no, but a program that writes files waits until you press Run |
| Run in VS Code | the extension, with `host/osumium.mjs` | yes |
| programs written in [Python and C](scripts.en.md) | **nobody**: as with python3 and gcc, they can do all that you can | no |

The lines in an executable or a module were written by whoever made it. One that you get from somebody else is therefore like any other program from somebody else. Ask for the `.os` file, look at it with `osumium explain`, and run that.

## Tests

`test "name" { … }` runs only with `osumium test`, after the rest of the file. It sees the variables of the file; its own do not leave it.

- What the file and its tests write is shown only for a test that fails.
- A mistake in one test does not stop the others: not even `exit(…)`, which is a mistake there, or calls that are nested too deeply.
- When the file itself ends with a mistake, its tests do not run. That counts as one test that fails.
- Each file runs as a program of its own, with its own `needs` lines. The tests in the files that it imports do not run.

`expect condition` is an error of the kind `test` when the condition is not true. For a comparison it shows both sides. It can stand anywhere in a program.

```osumium
fn half(n) => n / 2
test "halves" {
  expect half(10) == 5
}
expect half(3) == 1
```

```text
error[test]: expectation failed: half(3) == 1
    left:  1.5
    right: 1
  --> example.os:5
```

## Limits

| | at most |
|---|---|
| calls inside each other | 10,000 (in a browser, as many as it allows) |
| a power with a whole exponent | about 8,000,000 bits |
| the digits of a number written with an exponent | 20,000 |
| a repeated text or list | 100,000,000 bytes or items |
| `steps(…)` | 50,000,000 numbers |
| the memory of an executable, also with `osumium FILE` | as much as the computer has, or as the system allows it |
| the memory of a WebAssembly module | 4 GB, or as much as the browser allows |

Beyond them, the error is of the kind `limit`, `math` or [`memory`](#memory). The playground also stops a program that it runs while you write, when it has not ended after 5 seconds. The limits are not part of [what stays the same](compatibility.en.md): another version can have others.

### Memory

A program does not have to give memory back. Osumium takes back what belongs to values that the program can no longer reach. A value can be reached when it is in a variable, or in a list, a map, an object or a function that can be reached. Everything else is taken back, also values that only know each other in a circle. When that happens is not said, and a program cannot notice it.

So how long a program runs does not matter, nor how long its window is open. The memory that it needs depends on what it keeps: a list that gets one more item every second does grow.

When there is no memory left, the program ends at once with an error of the kind `memory` and the exit code 1. `catch` does not get this error, and `finally` does not run after it. If the whole computer has no memory left, the system may end the program before Osumium can say anything.

Programs written in [Python and C](scripts.en.md) have rules of their own.

## What depends on the computer

How deep calls can go, and how much memory a program can have.
