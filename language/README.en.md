# The part of Osumium that reads programs

[日本語](README.md)

This folder reads programs in all seven languages and answers what an editor
asks about them while someone types. It is written in Osumium and compiled with
the compiler in [`compiler/`](../compiler), to WebAssembly for editors or to
an executable. The [VS Code extension](../editors/vscode) uses it.

```sh
node host/run.mjs --allow build/stage3.wasm language/main.os build/language.wasm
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
| `problems` | what is wrong, with the change that mends it when Osumium knows one |
| `mend` | the program with all those changes made |
| `complete` | the words that can be written at the cursor, best first |
| `help` | what the word at the cursor is |
| `signature` | how the function is called whose arguments are at the cursor |
| `definition` | where the word at the cursor is defined |
| `symbols` | what the program defines |
| `needs` | what the program needs to run: input, permissions, other files, the compiler |
| `explain` | what the program does, in words |

[`editor.os`](editor.os) describes the answers in detail. Programs do not
have to be finished or right for any of these.

## The files

| File | What it does |
|---|---|
| [`words.os`](words.os) | keywords, names of functions and messages in seven languages (written by [`make_words.os`](make_words.os)) |
| [`matrices.os`](matrices.os) | the functions for matrices, which only compiled programs have |
| [`languages.os`](languages.os) [`detect.os`](detect.os) | which languages a program is written in |
| [`letters.os`](letters.os) [`lexer.os`](lexer.os) | from characters to words and signs |
| [`natural.os`](natural.os) | other words for functions, endings of verbs, particles |
| [`../runtime/units.os`](../runtime/units.os) | units and number words ([`make_units.os`](make_units.os) writes [the page that lists them](../docs/units.md)) |
| [`parser.os`](parser.os) [`tree.os`](tree.os) | from words to the tree of a program |
| [`rewrite.os`](rewrite.os) | `osumium translate`: a program in another language |
| [`meaning.os`](meaning.os) | what a program means, to check that translating keeps it |
| [`check.os`](check.os) [`permissions.os`](permissions.os) [`spelling.os`](spelling.os) [`mend.os`](mend.os) | problems, and mending them |
| [`explain.os`](explain.os) [`effects.os`](effects.os) [`unseen.os`](unseen.os) | `osumium explain`: what a program and its functions do, before it runs |
| [`draft.os`](draft.os) [`colors.os`](colors.os) [`complete.os`](complete.os) [`outlines.os`](outlines.os) [`help.os`](help.os) [`signature.os`](signature.os) [`symbols.os`](symbols.os) [`running.os`](running.os) | programs that are still being written |
| [`editor.os`](editor.os) [`main.os`](main.os) | the questions of an editor |

The compiler still has a reader of its own, for English keywords only. This
one is meant to take its place.

## Tests

[`tests/editor`](../tests/editor) has questions and their answers in a form
people can read. `node tests/language.mjs build/stage3.wasm` checks them, and
that the tables are up to date.
