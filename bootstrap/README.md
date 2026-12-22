# Building Lang without Rust

[日本語](README.ja.md)

Lang is being rewritten in Lang. The compiler in [`compiler/`](../compiler)
is a Lang program: it turns a Lang program into a WebAssembly module, which
[`host/run.mjs`](../host/run.mjs) runs with Node.js, or into an executable
file that Linux runs by itself. The compiler compiles itself, so no Rust is
needed to build it.

One question is left: how to run the compiler for the first time, before a
WebAssembly copy of it exists. [`lang0.py`](lang0.py) answers it. It is a
small translator from Lang core (the part of Lang the compiler is written
in) to Python, and it uses only Python's standard library. Python runs the
compiler once; after that the compiler builds itself.

```sh
sh bootstrap/build.sh          # puts everything in build/
```

| step | command | result |
|---|---|---|
| 1 | `python3 bootstrap/lang0.py compiler/main.lang compiler/main.lang build/stage1.wasm` | lang0 runs the compiler on itself |
| 2 | `node host/run.mjs build/stage1.wasm compiler/main.lang build/stage2.wasm` | the compiler, now WebAssembly, compiles itself |
| 3 | `node host/run.mjs build/stage2.wasm compiler/main.lang build/stage3.wasm` | once more |

`stage1.wasm`, `stage2.wasm` and `stage3.wasm` are the same bytes. The
compiler running as WebAssembly does exactly what it did when Python ran
it. The Rust version of Lang also runs the compiler to the same bytes, so
three implementations agree on what every part of the compiler means. CI
checks all of this on every change.

On Linux with an x86-64 processor, the script then makes `build/lang`, the
compiler as an executable file. It makes itself and `stage3.wasm` again,
byte for byte, and the tests run a third time with the executables it makes.

The script then runs the tests that say what Lang means, in
[`tests/`](../tests), with the programs compiled by `stage3.wasm`:

| folder | what it holds |
|---|---|
| `tests/core` | whole programs in Lang core, which lang0 runs too |
| `tests/cases` | more than 250 small programs by topic: names, functions, arguments, loops, modules, error lines, … |
| `tests/calls` | more than 580 expressions and what each one gives, or the error it stops with; each is run by itself and inside a function |

`tests/run.mjs` runs them with any version of Lang. CI runs the same tests
with the Rust version, so a difference between the two shows up at once:

```sh
node tests/run.mjs build/stage3.wasm
node tests/run.mjs --native build/lang
node tests/run.mjs --with "target/release/lang --allow"
```

## Compiling a program

```sh
node host/run.mjs build/stage3.wasm hello.lang hello.wasm
node host/run.mjs hello.wasm
```

The module needs nothing but a host that gives it a few functions (writing,
stopping, the arguments, reading and writing files). `host/run.mjs` is that
host for Node.js; a browser page can be another one.

When the name of the output does not end in `.wasm`, the compiler makes an
executable file for Linux on x86-64:

```sh
build/lang hello.lang hello
./hello
```

It needs nothing else: no Node.js, no C library, no linker. The one for
`print("Hello")` has 32 KB and starts in about a quarter of a millisecond.

`compiler/main.lang program.lang [output] [--runtime folder]`: the output
is `program.wasm` and the runtime folder is `runtime` unless you name
others.

## The parts

| file | what it does |
|---|---|
| `compiler/lexer.lang` | text into tokens |
| `compiler/parser.lang` | tokens into a syntax tree (maps such as `{k: "if", cond: …}`) |
| `compiler/names.lang` | which variable each name means, and which variables functions share |
| `compiler/tables.lang` | the built-in functions, the operators, and what a host gives a program |
| `compiler/gen.lang` | the syntax tree into WebAssembly instructions, and the module around them |
| `compiler/wasm.lang` | how numbers, names and sections are written in a WebAssembly file |
| `compiler/floats.lang` | the 64 bits closest to a number such as 0.1 |
| `compiler/native.lang` | the same instructions into the processor's own, and the executable file around them |
| `compiler/x64.lang` | how the instructions of an x86-64 processor are written |
| `compiler/main.lang` | the command line |
| `runtime/core.lang` | memory, text, lists, maps, showing values, errors, files, the built-in functions |
| `runtime/big.lang` | whole numbers of any size |
| `runtime/numbers.lang` | fractions and approximate numbers |
| `runtime/math.lang` | powers, logarithms and angles |
| `runtime/linux.lang` | what an executable asks Linux for: memory, a stack, writing, files |
| `runtime/prelude.lang` | the built-in functions written in ordinary Lang (`sort`, `map`, `num`, …) |
| `host/lang.mjs` | what a module needs from outside, for Node.js and browsers alike |
| `host/run.mjs` | runs a module with Node.js |
| `bench/` | programs written twice, in Lang and in Python, to measure the speed |

All files of the runtime but `prelude.lang` start with `# raw`. In raw mode
every value is a plain 64-bit number, `+ - * / mod` and the comparisons are
the machine's own, and `load` and `store` read and write memory. That is
how the runtime is written in Lang too, with no C, Rust or assembly
underneath.

In a compiled program every value is one 64-bit number. A whole number `n`
is `2n + 1`, so it is always odd; `nil`, `false` and `true` are 0, 2 and 4;
anything else is the address of an object in memory. Numbers that do not
fit become big numbers on their own, so `2 ^ 100` and `fact(25)` are exact,
as they are in the rest of Lang. So are fractions: `0.1 + 0.2` is `0.3`, and
`1 / 3 * 3` is `1`. An approximate number, such as `sqrt(2)`, is kept in the
value itself, in the bits that no other kind of value uses.

## How fast it is

`bench/` holds small programs, each written twice in the same way, in Lang
and in Python. `bench/run.mjs` times both and checks that they print the
same. On a 2.1 GHz Xeon, with Node.js 22 and Python 3.13, a whole run from
start to end takes this many milliseconds. The last column compares the
executable with Python:

| program | what it does | executable | WebAssembly | Python | |
|---|---|---:|---:|---:|---:|
| `calls` | a function that calls itself about 11 million times | 18 | 117 | 461 | 25 × |
| `loops` | a loop over whole numbers, about 36 million rounds | 121 | 329 | 2708 | 22 × |
| `records` | 2 million payments between maps | 99 | 149 | 1644 | 17 × |
| `lists` | primes with a sieve of 5 million items, and tables | 101 | 321 | 900 | 8.9 × |
| `start` | prints one word | 2 | 39 | 14 | 6.9 × |
| `digits` | numbers with thousands of digits | 8 | 48 | 36 | 4.5 × |
| `functions` | `map`, `filter` and `sorted` with a million numbers | 207 | 448 | 622 | 3.0 × |
| `words` | counting 200,000 words | 63 | 146 | 181 | 2.9 × |

Compiling comes before that: about 0.05 s for each of these programs with
the compiler as an executable (0.15 s with Node.js), and 0.25 s for the
compiler itself. A WebAssembly module takes longer to start than Python,
because Node.js has to start first; that is why `start` and `digits` are
only faster as executables. Of the 2 ms of `start`, most is the time to
start any program at all.

```sh
node bench/run.mjs build/stage3.wasm
```

Where the speed comes from:

- Small whole numbers are worked out in place with the machine's own
  instructions. A check of one bit and of the overflow comes first, and only
  numbers that do not fit go through the slower functions of the runtime.
- A call whose function is known is a plain call of WebAssembly or of the
  processor, and a variable that no other function uses is a local one: in
  an executable it is usually in a register.
- Reading and changing the items of a list, and `for` loops over lists and
  ranges, are written out where they stand instead of calling the runtime.
  Short functions of the runtime are put where they are called.
- A map with up to eight keys has no index. Its keys are compared one after
  the other, and since a name in a program is one text wherever it is
  written, comparing two addresses is usually enough.
- WebAssembly is turned into the processor's own instructions by the browser
  or by Node.js. For an executable the compiler does that itself: it finds
  out how long each value is needed, keeps the values that are used most in
  registers, and puts the parts that seldom run (such as numbers that do
  not fit) out of the way of the others.

## Why WebAssembly first, and no assembly

Assembly is written for one kind of processor. Writing Lang in it would mean
one program for x86-64 and another for ARM, and an assembler and a linker
for each operating system. Those are the tools people would have to install,
which is what Lang wants to spare them. WebAssembly is one format that runs
the same way on Windows, macOS, Linux, phones and in every browser, it is
checked before it runs (so a bug cannot reach outside its own memory), and
the browsers and Node.js already contain a fast compiler from it to the
machine's own code.

What it cannot do is start without a browser or Node.js. So the compiler
also turns the same WebAssembly instructions into an executable file, for
Linux on x86-64 to begin with. That part is written in Lang as well: it
writes the bytes of the processor's instructions and of the file, with no
assembler and no linker. Every other part of the compiler and of the
runtime is shared, and every test runs both ways, so the two cannot drift
apart. Other processors and systems can follow in the same way; until then
they run the WebAssembly module.

## What the compiler does not do yet

These still need the Rust version of Lang. They will be added in about this
order:

- keywords in languages other than English (`lang translate file.lang --to en`
  turns a program into English first)
- units and money
- classes, `match` and `try … finally`
- messages in seven languages, with the line of the program under them
  (now they are in English, with the file and the line)
- some built-in functions: `input`, dates, random numbers, JSON and CSV
- `needs`: a compiled program does not yet check what it is allowed to do
- giving memory back (there is no garbage collector yet; the compiler
  compiling itself uses 80 MB, and 140 MB for an executable)
- executables for other systems than Linux on x86-64
