# The part of Lang that reads programs

[日本語](README.md)

This folder reads programs in all seven languages and answers what an editor
asks about them while someone types. It is written in Lang and compiled with
the compiler in [`compiler/`](../compiler), to WebAssembly for editors or to
an executable. The [VS Code extension](../editors/vscode) uses it.

```sh
node host/run.mjs --allow build/stage3.wasm language/main.lang build/language.wasm
node host/run.mjs build/language.wasm problems en 0 'prnt("hello")'
```

(`sh bootstrap/build.sh` makes `build/stage3.wasm`; it needs Python and
Node.js.)

## Questions and answers

The arguments are the question, the language of the person reading (`en` `ja`
`zh` `ko` `es` `fr` `pt`), the place of the cursor and the text of the
program. The answer is one line of JSON. Places count the way JavaScript
counts the characters of a string.

| Question | Answer |
|---|---|
| `colors` | what each part of the program is, for its color |
| `problems` | what is wrong, with the change that mends it when Lang knows one |
| `mend` | the program with all those changes made |
| `complete` | the words that can be written at the cursor, best first |
| `help` | what the word at the cursor is |
| `signature` | how the function is called whose arguments are at the cursor |
| `definition` | where the word at the cursor is defined |
| `symbols` | what the program defines |
| `needs` | what the program needs to run: input, permissions, other files, the compiler |
| `explain` | what the program does, in words |

[`editor.lang`](editor.lang) describes the answers in detail. Programs do not
have to be finished or right for any of these.

## The files

| File | What it does |
|---|---|
| [`words.lang`](words.lang) | keywords, names of functions and messages in seven languages (written by [`make_words.lang`](make_words.lang)) |
| [`matrices.lang`](matrices.lang) | the functions for matrices, which only compiled programs have |
| [`languages.lang`](languages.lang) [`detect.lang`](detect.lang) | which languages a program is written in |
| [`letters.lang`](letters.lang) [`lexer.lang`](lexer.lang) | from characters to words and signs |
| [`natural.lang`](natural.lang) | other words for functions, endings of verbs, particles |
| [`../runtime/units.lang`](../runtime/units.lang) | units and number words ([`make_units.lang`](make_units.lang) writes [the page that lists them](../docs/units.md)) |
| [`parser.lang`](parser.lang) [`tree.lang`](tree.lang) | from words to the tree of a program |
| [`rewrite.lang`](rewrite.lang) | `lang translate`: a program in another language |
| [`meaning.lang`](meaning.lang) | what a program means, to check that translating keeps it |
| [`check.lang`](check.lang) [`permissions.lang`](permissions.lang) [`spelling.lang`](spelling.lang) [`mend.lang`](mend.lang) | problems, and mending them |
| [`explain.lang`](explain.lang) [`effects.lang`](effects.lang) [`unseen.lang`](unseen.lang) | `lang explain`: what a program and its functions do, before it runs |
| [`draft.lang`](draft.lang) [`colors.lang`](colors.lang) [`complete.lang`](complete.lang) [`outlines.lang`](outlines.lang) [`help.lang`](help.lang) [`signature.lang`](signature.lang) [`symbols.lang`](symbols.lang) [`running.lang`](running.lang) | programs that are still being written |
| [`editor.lang`](editor.lang) [`main.lang`](main.lang) | the questions of an editor |

The compiler still has a reader of its own, for English keywords only. This
one is meant to take its place.

## Tests

[`tests/editor`](../tests/editor) has questions and their answers in a form
people can read. `node tests/language.mjs build/stage3.wasm` checks them, and
that the tables are up to date.
