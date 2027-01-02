# Building Osumium

[日本語](README.ja.md)

Osumium is written in Osumium. The compiler in [`compiler/`](../compiler)
is an Osumium program: it turns an Osumium program into a WebAssembly module, which
[`host/run.mjs`](../host/run.mjs) runs with Node.js, or into an executable
file that Linux runs by itself. The compiler compiles itself.

One question is left: how to run the compiler for the first time, before a
WebAssembly copy of it exists. [`osumium0.py`](osumium0.py) answers it. It is a
small translator from Osumium core (the part of Osumium the compiler is written
in) to Python, and it uses only Python's standard library. Python runs the
compiler once; after that the compiler builds itself.

```sh
sh bootstrap/build.sh          # puts everything in build/
```

| step | command | result |
|---|---|---|
| 1 | `python3 bootstrap/osumium0.py compiler/core.os compiler/core.os build/stage1.wasm` | osumium0 runs the compiler on itself |
| 2 | `node host/run.mjs --allow build/stage1.wasm compiler/core.os build/stage2.wasm` | the compiler, now WebAssembly, compiles itself |
| 3 | `node host/run.mjs --allow build/stage2.wasm compiler/core.os build/stage3.wasm` | once more |
| 4 | `node host/run.mjs --allow build/stage3.wasm compiler/main.os build/osumium.wasm` | the `osumium` command, which also runs programs written in [Python and C](../docs/scripts.en.md) |

`stage1.wasm`, `stage2.wasm` and `stage3.wasm` are the same bytes. The
compiler running as WebAssembly does exactly what it did when Python ran
it, so both agree on what every part of the compiler means. CI checks this on
every change.

On Linux with an x86-64 processor, the script then makes the compiler as an
executable file. That one makes itself and `stage3.wasm` again, byte for
byte. It also makes `build/osumium`, the `osumium` command as an executable file,
and the tests run a third time with the executables that this one makes.

The script then runs the tests that say what Osumium means, in
[`tests/`](../tests), with the programs compiled by `osumium.wasm`:

| folder | what it holds |
|---|---|
| `tests/core` | whole programs in Osumium core, which osumium0 runs too |
| `tests/cases` | more than 450 small programs by topic: names, functions, arguments, loops, modules, error lines, CSV, matrices, … |
| `tests/calls` | more than 1600 expressions and what each one gives, or the error it stops with; each is run by itself and inside a function |
| `tests/scripts` | programs written in Python and C, with what python3 and gcc make of them (`tests/scripts.mjs` runs these) |

`tests/run.mjs` runs them as modules and as executable files, and `--with`
runs them with any other command that runs programs in Osumium:

```sh
node tests/run.mjs build/osumium.wasm
node tests/run.mjs --native build/osumium
node tests/run.mjs --with "python3 bootstrap/osumium0.py" core
node tests/page.mjs build/osumium.wasm build/osumium   # programs with windows, in Chrome or Chromium
node web/build.mjs && node tests/playground.mjs   # the playground, in the browser as well
```

## Compiling a program

```sh
node host/run.mjs --allow build/osumium.wasm build hello.os hello.wasm
node host/run.mjs hello.wasm
```

The module needs nothing but a host that gives it a few functions (writing,
stopping, the arguments, reading and writing files). `host/run.mjs` is that
host for Node.js; a browser page can be another one.

On Linux with an x86-64 processor, `build/osumium` runs a program at once, or
makes an executable file of it:

```sh
build/osumium hello.os
build/osumium build hello.os hello
./hello
```

The file needs nothing else: no Node.js, no C library, no linker. The one
for `print("Hello")` has 43 KB and starts in about a quarter of a
millisecond. If the name of the output ends in `.wasm`, it is a module.

On other systems, the same command is a module that Node.js runs:

```sh
node host/run.mjs --allow build/osumium.wasm hello.os
```

The command looks for the folder `runtime` next to itself and one folder
further out; `--runtime folder` names another one.

`node bootstrap/pack.mjs dist` puts together what people download: an archive
for each kind of computer. [install.sh](../install.sh) and
[install.ps1](../install.ps1) fetch the right one. For Linux on x86-64 it has
`build/osumium` and what that needs, for the others `build/osumium.wasm` and the
Node.js that runs it. It also makes the files that people open: the `.exe`
for Windows (this needs NSIS, `apt install nsis`), the `.deb` for Debian and
Ubuntu, and the playground, which `node web/build.mjs` has to build before.
`node bootstrap/pack.mjs dist deb` makes only what is named. The `.dmg` for
macOS is made on a Mac, from what is in `dist`:

```sh
sh bootstrap/packages/macos/pack.sh dist
```

What is for Windows and macOS is signed if there are keys for it, which
[SIGNING.ja.md](SIGNING.ja.md) says how to get (in Japanese). Without them it
is made unsigned.

## The parts

| file | what it does |
|---|---|
| `compiler/lexer.os` | text into tokens |
| `compiler/parser.os` | tokens into a syntax tree (maps such as `{k: "if", cond: …}`) |
| `compiler/names.os` | which variable each name means, and which variables functions share |
| `compiler/classes.os` | what is in each class: its fields, its methods, and those of its parent |
| `compiler/tables.os` | the built-in functions, the operators, and what a host gives a program |
| `compiler/gen.os` | the syntax tree into WebAssembly instructions, and the module around them |
| `compiler/frames.os` | in a module, what functions have to store in memory before others take back what is no longer needed |
| `compiler/wasm.os` | how numbers, names and sections are written in a WebAssembly file |
| `compiler/floats.os` | the 64 bits closest to a number such as 0.1 |
| `compiler/native.os` | the same instructions into the processor's own, and the executable file around them |
| `compiler/trace.os` | the table of functions and calls that errors read (`= in function: …`) |
| `compiler/x64.os` | how the instructions of an x86-64 processor are written |
| `compiler/core.os` | the compiler by itself, for programs in the simple English that it is written in; steps 1 to 3 make it |
| `compiler/main.os` | the `osumium` command |
| `compiler/common.os` | what its commands share: the files that they are about, and the language of what they say |
| `compiler/checking.os` | `osumium check` and `osumium fix`, with the help of `language/` |
| `compiler/diff.os` | what is different between two versions of a file |
| `compiler/testing.os` | `osumium test`, which starts the command again for each file with tests |
| `compiler/asking.os` | `osumium fix --ai` and `osumium write`: which AI is asked, and what, and what becomes of its answer |
| `compiler/engine.os` | the AI that runs on the user's own computer: downloads it the first time, checks it, and asks it |
| `compiler/session.os` | the interactive mode: starts the command again for each input, as a program in which the earlier inputs are known but do not run again |
| `compiler/usage.os` | `osumium --help`, and what the command says when it is used wrongly |
| `compiler/scripts.os` | programs in Python and C for the `osumium` command |
| `compiler/reader.os` | reads programs in any of the seven languages with the help of `language/`, for the `osumium` command |
| `compiler/problems.os` | shows mistakes with the line that they are in |
| `compiler/python/`, `compiler/c/` | read programs written in Python and C, and make the same kind of code from them |
| `runtime/core.os` | memory, text, lists, maps, showing values, errors, files, the built-in functions |
| `runtime/big.os` | whole numbers of any size |
| `runtime/numbers.os` | fractions and approximate numbers |
| `runtime/math.os` | powers, logarithms and angles |
| `runtime/heap.os` | takes back the memory of what a program can no longer reach |
| `runtime/linux.os` | what an executable asks Linux for: memory, a stack, writing, files, threads |
| `runtime/prelude.os` | the built-in functions written in ordinary Osumium (`sort`, `map`, `num`, …) |
| `runtime/units.os`, `runtime/amounts.os` | which units there are, and calculating with money, weights, times and percentages |
| `runtime/grid.os`, `runtime/widths.os` | tables with straight columns, and how much space a letter takes in a terminal |
| `runtime/tidy.os`, `runtime/marks.os` | the same letters written in the same way: full-width and half-width ones, and those written in parts |
| `runtime/encodings.os` | files in UTF-8, UTF-16 and Shift_JIS as text |
| `runtime/csv.os`, `runtime/json.os` | reading and writing tables and JSON |
| `runtime/calendar.os`, `runtime/dates.os` | the local time, and the parts of a date with their names in seven languages |
| `runtime/world.os` | what comes from outside while a program runs: typed lines, chance, waiting, the names in a folder |
| `runtime/keeping.os`, `runtime/slots.os` | hand the values of the variables from one input of the interactive mode to the next |
| `runtime/tests.os` | runs the tests of a program one after the other, and shows what went wrong |
| `runtime/trace.os` | when an error happens, finds out from the stack which functions led to it |
| `runtime/matrix.os` | matrices and vectors: making, combining and showing them, dividing the work among threads |
| `runtime/vectors.os` | the calculations with many numbers at once, for processors that work on 2, 4 or 8 |
| `runtime/matrices.os` | `sum`, `max` and others for programs that also give them matrices |
| `runtime/windows.os`, `runtime/fields.os` | windows: what is in them, what was typed into the fields, what happens when a button is pressed |
| `runtime/page.os`, `runtime/server.os` | how the page of the windows talks to the program, and the small server with which an executable shows it |
| `runtime/page/` | that page: the design of each device (`devices.css`), what is the same on all of them (`window.css`), and the JavaScript that puts its parts there |
| `compiler/page.os`, `compiler/packing.os` | makes one HTML file of a program with windows, and puts the files into it that it needs |
| `runtime/python/`, `runtime/c/` | the objects, functions and modules of Python, and the library and header files of C |
| `runtime/command.os`, `runtime/host.os` | running a program that was just made, and what modules ask their host for |
| `host/osumium.mjs` | what a module needs from outside, for Node.js and browsers alike |
| `host/run.mjs`, `host/node.mjs`, `host/system.mjs`, `host/serve.mjs` | run a module with Node.js, and show its windows in the browser |
| `bench/` | programs written in Osumium, in Python and with NumPy, to measure the speed |
| [`language/`](../language) | reads programs in all seven languages and answers editors: colors, mistakes, suggestions, help |
| [`editors/vscode/`](../editors/vscode) | the VS Code extension, which hands those answers to VS Code |

The files of the runtime start with `# raw`, but for `prelude.os`,
`units.os`, `amounts.os`, `dates.os`, `matrices.os`, `fields.os`
and `windows.os`. In raw mode
every value is a plain 64-bit number, `+ - * / mod` and the comparisons are
the machine's own, and `load` and `store` read and write memory. That is how the runtime is written in Osumium
too, with no C, Rust or assembly underneath. In `# raw vectors` there are
also numbers with a point, and vectors of them.

In a compiled program every value is one 64-bit number. A whole number `n`
is `2n + 1`, so it is always odd; `nil`, `false` and `true` are 0, 2 and 4;
anything else is the address of an object in memory. Numbers that do not
fit become big numbers on their own, so `2 ^ 100` and `fact(25)` are exact,
as they are in the rest of Osumium. So are fractions: `0.1 + 0.2` is `0.3`, and
`1 / 3 * 3` is `1`. An approximate number, such as `sqrt(2)`, is kept in the
value itself, in the bits that no other kind of value uses.

## How fast it is

`bench/` holds small programs, each written in the same way in Osumium and in
Python. `bench/run.mjs` times them and checks that they print the same. On a
virtual machine with four processors (Intel Xeon, 2.3 GHz), with Node.js 22
and Python 3.13, a whole run from start to end takes this many milliseconds.
The last column compares the executable with Python:

| program | what it does | executable | WebAssembly | Python | |
|---|---|---:|---:|---:|---:|
| `calls` | a function that calls itself about 11 million times | 15 | 81 | 307 | 21 × |
| `loops` | a loop over whole numbers, about 36 million rounds | 108 | 233 | 1916 | 18 × |
| `records` | 2 million payments between maps | 52 | 106 | 895 | 17 × |
| `matrix` | a product of two tables with three loops, 16 million rounds | 77 | 212 | 1301 | 17 × |
| `start` | prints one word | 1.2 | 24 | 12 | 9.9 × |
| `lists` | primes with a sieve of 5 million items, and tables | 57 | 165 | 562 | 9.8 × |
| `digits` | numbers with thousands of digits | 4.8 | 28 | 21 | 4.4 × |
| `functions` | `map`, `filter` and `sorted` with a million numbers | 132 | 283 | 399 | 3.0 × |
| `words` | counting 200,000 words | 44 | 94 | 110 | 2.5 × |

Compiling comes before that: about 0.05 s for each of these programs with
the compiler as an executable (0.12 s with Node.js), and 0.28 s for the
compiler itself. A WebAssembly module takes longer to start than Python,
because Node.js has to start first; that is why `start` and `digits` are
only faster as executables. Of the 1.2 ms of `start`, most is the time to
start any program at all.

```sh
node bench/run.mjs build/stage3.wasm
```

The same folder has calculations with whole matrices, such as those of
neural networks. [Matrices and vectors](../docs/matrices.en.md#how-fast-it-is)
compares them with NumPy.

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
- Calculations with matrices use the wide instructions of the processor. An
  executable has them three times, for 2, 4 and 8 numbers at once, and finds
  out at its start which ones it can use. A large product is done in blocks
  that fit in the processor's caches, and several threads share long work.

## Why WebAssembly first, and no assembly

Assembly is written for one kind of processor. Writing Osumium in it would mean
one program for x86-64 and another for ARM, and an assembler and a linker
for each operating system. Those are the tools people would have to install,
which is what Osumium wants to spare them. WebAssembly is one format that runs
the same way on Windows, macOS, Linux, phones and in every browser, it is
checked before it runs (so a bug cannot reach outside its own memory), and
the browsers and Node.js already contain a fast compiler from it to the
machine's own code.

What it cannot do is start without a browser or Node.js. So the compiler
also turns the same WebAssembly instructions into an executable file, for
Linux on x86-64 to begin with. That part is written in Osumium as well: it
writes the bytes of the processor's instructions and of the file, with no
assembler and no linker. Every other part of the compiler and of the
runtime is shared, and every test runs both ways, so the two cannot drift
apart. Other processors and systems can follow in the same way; until then
they run the WebAssembly module.

## What the compiler does not do yet

- It makes executables only for Linux on x86-64. On other systems a program
  runs as a WebAssembly module, in Node.js or in a browser.
- Programs written in Python do not give memory back while they run, as those
  written in Osumium do.
