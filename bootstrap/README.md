# Building Lang without Rust

[日本語](README.ja.md)

Lang is being rewritten in Lang. The compiler in [`compiler/`](../compiler)
is a Lang program: it turns a Lang program into a WebAssembly module, and
[`host/run.mjs`](../host/run.mjs) runs that module with Node.js. The
compiler compiles itself, so no Rust is needed to build it.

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

The script then runs the tests that say what Lang means, in
[`tests/`](../tests), with the programs compiled by `stage3.wasm`:

| folder | what it holds |
|---|---|
| `tests/core` | whole programs in Lang core, which lang0 runs too |
| `tests/cases` | more than 230 small programs by topic: names, functions, arguments, loops, modules, error lines, … |
| `tests/calls` | more than 360 expressions and what each one gives, or the error it stops with |

`tests/run.mjs` runs them with any version of Lang. CI runs the same tests
with the Rust version, so a difference between the two shows up at once:

```sh
node tests/run.mjs build/stage3.wasm
node tests/run.mjs --with "target/release/lang --allow"
```

## Compiling a program

```sh
node host/run.mjs build/stage3.wasm hello.lang hello.wasm
node host/run.mjs hello.wasm
```

`compiler/main.lang program.lang [program.wasm] [--runtime folder]`: the
runtime folder is `runtime` unless you name another one. The module needs
nothing but a host that gives it a few functions (writing, stopping, the
arguments, reading and writing files). `host/run.mjs` is that host for
Node.js; a browser page can be another one.

## The parts

| file | what it does |
|---|---|
| `compiler/lexer.lang` | text into tokens |
| `compiler/parser.lang` | tokens into a syntax tree (maps such as `{k: "if", cond: …}`) |
| `compiler/names.lang` | which variable each name means, and which variables functions share |
| `compiler/tables.lang` | the built-in functions, the operators, and what a host gives a program |
| `compiler/gen.lang` | the syntax tree into WebAssembly instructions, and the module around them |
| `compiler/wasm.lang` | how numbers, names and sections are written in a WebAssembly file |
| `compiler/main.lang` | the command line |
| `runtime/core.lang` | memory, text, lists, maps, showing values, errors, files, the built-in functions |
| `runtime/big.lang` | whole numbers of any size |
| `runtime/prelude.lang` | the built-in functions written in ordinary Lang (`sort`, `map`, `num`, …) |
| `host/lang.mjs` | what a module needs from outside, for Node.js and browsers alike |
| `host/run.mjs` | runs a module with Node.js |

`core.lang` and `big.lang` start with `# raw`. In raw mode every value is a
plain 64-bit number, `+ - * / mod` and the comparisons are the machine's
own, and `load` and `store` read and write memory. That is how the runtime
is written in Lang too, with no C, Rust or assembly underneath.

In a compiled program every value is one 64-bit number. A whole number `n`
is `2n + 1`, so it is always odd; `nil`, `false` and `true` are 0, 2 and 4;
anything else is the address of an object in memory. Numbers that do not
fit become big numbers on their own, so `2 ^ 100` and `fact(25)` are exact,
as they are in the rest of Lang.

## Why WebAssembly, not assembly

Assembly is written for one kind of processor. A compiler that emits it
needs a separate back end for x86-64 and for ARM, and an assembler and a
linker for each operating system. Those are the tools people would have to
install, which is what Lang wants to spare them. WebAssembly is one format
that runs the same way on Windows, macOS, Linux, phones and in every
browser, it is checked before it runs (so a bug cannot reach outside its
own memory), and the browsers and Node.js already contain a fast compiler
from it to the machine's own code.

## What the compiler does not do yet

These still need the Rust version of Lang. They will be added in about this
order:

- keywords in languages other than English (`lang translate file.lang --to en`
  turns a program into English first)
- fractions, decimals and units (`7 / 2` stops with an error instead of
  giving 3.5)
- classes, `match` and `try … finally`
- messages in seven languages, with the line of the program under them
  (now they are in English, with the file and the line)
- some built-in functions: `input`, dates, random numbers, JSON, CSV, `sqrt`
  and the other functions that need fractions

- `needs`: a compiled program does not yet check what it is allowed to do
- giving memory back (there is no garbage collector yet; the compiler
  compiling itself uses about 60 MB)

