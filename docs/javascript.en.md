# Using Lang from JavaScript

[日本語](javascript.ja.md)

There are two ways to run Lang from a web page or a Node.js program.

| | hand over the text of a program | run a program compiled before |
|---|---|---|
| good for | running programs that your users write | building your own calculation into a page |
| what works | all of Lang (units, seven languages, tests, explain, translate) | what [the compiler can do](../bootstrap/README.md#what-the-compiler-does-not-do-yet) |
| speed | reads the program and carries it out step by step | runs as machine instructions, which is far faster |
| files needed | `engine.js` and `lang_web.wasm` (about 940 KB) | `lang.mjs` and your program's `.wasm` (from 24 KB) |

Either way, Lang cannot reach the network or your files. What it may reach
is what JavaScript hands to it.

## Handing over the text of a program

This is what the [playground](../web/README.md) does. First build
`lang_web.wasm`, with Rust (and its WebAssembly target) and Node.js:

```sh
rustup target add wasm32-unknown-unknown
node web/build.mjs
```

Copy `web/target/wasm32-unknown-unknown/release/lang_web.wasm` and
[web/engine.js](../web/engine.js) into your project.

In a web page:

```js
import { langEngine } from "./engine.js";

const response = await fetch("lang_web.wasm");
const call = await langEngine(await response.arrayBuffer());

const result = await call("run", ["print(0.1 + 0.2)", ""], 0);
console.log(result.text); // 0.3
```

In Node.js, read the file instead of fetching it:

```js
import { readFile } from "node:fs/promises";

const call = await langEngine(await readFile("lang_web.wasm"));
```

`call` does four things:

| call | what it does |
|---|---|
| `call("run", [program, input], language)` | runs it; `input` is the text that `input()` reads line by line, or `""` |
| `call("test", [program], language)` | runs its `test` blocks |
| `call("explain", [program], language)` | says what the program does |
| `call("translate", [program, "ja"], language)` | translates it (`en` `ja` `zh` `ko` `es` `fr` `pt`) |

The last number is the language of messages: 0 to 6 for English, Japanese,
Chinese, Korean, Spanish, French and Portuguese.

The result is `{ ok, text, notes }`. `ok` says whether it went well to the
end (for tests, whether all passed), `text` holds the output and any error
message, and `notes` holds remarks about the program, or `""`.

These rules hold for the programs:

- They have no permissions: using a file or an environment variable is an
  error.
- A program stops with a message after 5 million steps, or when functions
  nest more than 300 deep.
- `sleep()` does not wait, since the output comes back when the program ends.

## Running a program compiled before

The Lang compiler turns a program written in Lang into a WebAssembly module.
Python 3 is all it needs:

```sh
python3 bootstrap/lang0.py compiler/main.lang hello.lang hello.wasm
```

(The compiler that `sh bootstrap/build.sh` makes does it faster; see
[Building Lang without Rust](../bootstrap/README.md).)

Say this is `hello.lang`:

```lang
for name in args() {
  print("Hello, {name}!")
}
write_text("out.txt", "written by Lang")
print(read_text("in.txt"))
```

In a web page, [host/lang.mjs](../host/lang.mjs) runs `hello.wasm`:

```js
import { inMemory, run } from "./lang.mjs";

const module = await WebAssembly.compileStreaming(fetch("hello.wasm"));
const decoder = new TextDecoder();
let output = "";
const files = inMemory({ "in.txt": "from JavaScript" });

const code = run(module, {
  args: ["Hanako"],
  write: (fd, bytes) => { output += decoder.decode(bytes, { stream: true }); },
  files,
});
// output is "Hello, Hanako!\nfrom JavaScript\n", and code is 0
// files.contents["out.txt"] holds what the program wrote, as bytes
```

It is the same in Node.js, but for the module:
`WebAssembly.compile(await readFile("hello.wasm"))`. If the program may read
and write real files, [host/run.mjs](../host/run.mjs) runs it as it is
(`node host/run.mjs hello.wasm Hanako`).

`run` takes the following, and returns the exit code, 0 for success:

| name | what it is |
|---|---|
| `args` | the list of texts that `args()` gives |
| `write(fd, bytes)` | gets the output; `fd` is 1 for usual output and 2 for error messages, `bytes` is UTF-8 |
| `files` | `{ size, read, write, exists }`, each given a file's name; `inMemory({name: contents})` makes files that are only in memory, and without it there are no files |
| `byLine` | `true` calls `write` for every line at once, for somebody who is watching; otherwise it gets many lines together, which is faster |

### Limiting what a program can do

A compiled program does **not yet check** its `needs` (the permissions it
declares). But all a module can use is what you give to `run`: hand a
program you do not trust only the files it may see, with `inMemory`.

Run a program that may go on for long in a worker, and stop it from outside:

```js
// worker.js
import { inMemory, run } from "./lang.mjs";
self.onmessage = async ({ data }) => {
  const module = await WebAssembly.compileStreaming(fetch(data.url));
  const decoder = new TextDecoder();
  let output = "";
  const write = (fd, bytes) => { output += decoder.decode(bytes, { stream: true }); };
  const code = run(module, { args: data.args, write, files: inMemory(data.files) });
  self.postMessage({ code, output });
};
```

```js
// In the page: stops the program if it has not ended after ms milliseconds.
function runForAtMost(ms, job) {
  const worker = new Worker("worker.js", { type: "module" });
  return new Promise((done) => {
    const timer = setTimeout(() => { worker.terminate(); done(null); }, ms);
    worker.onmessage = ({ data }) => { clearTimeout(timer); worker.terminate(); done(data); };
    worker.postMessage(job);
  });
}
const result = await runForAtMost(1000, { url: "hello.wasm", args: [], files: { "in.txt": "" } });
```

Its memory grows as it needs, up to WebAssembly's limit of 4 GB.

### The functions a module needs

A module can also run without `lang.mjs`, in any other place. It takes the
functions below under the name `lang`, and gives `memory`, `_start`, which
runs the program, and `too_deep`, to be called when the stack is full. Call
`by_line` before `_start` to get every line at once. All numbers have 32
bits; names and output are UTF-8 in the module's memory, given by place and
length.

| function | what it does |
|---|---|
| `write(fd, place, length)` | shows output; returns 0 |
| `exit(code)` | stops the program; must not return |
| `arg_count()`, `arg_size(i)`, `arg_copy(i, place)` | the number of arguments, the length of number i (from 0), and copying it into memory |
| `file_size(name, length)` | the size of a file, or -1 if there is none |
| `file_read(name, length, place, size)` | the number of bytes read, or -1 |
| `file_write(name, length, place, size)` | 0 if it was written, or -1 |
| `file_exists(name, length)` | 1 if there is one, or 0 |
