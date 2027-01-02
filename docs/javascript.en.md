# Using Osumium from JavaScript

[日本語](javascript.ja.md)

There are two ways to run Osumium from a web page or a Node.js program.

| | hand over the text of a program | run a program compiled before |
|---|---|---|
| good for | running programs that your users write | building your own calculation into a page |
| what works | all that the `osumium` command does: run, test, explain, translate, mend | running the program |
| speed | compiles the program first, in about 0.1 seconds | starts at once |
| files needed | `command.mjs`, `osumium.mjs`, `osumium.wasm` (3.2 MB) and `runtime.json` (0.6 MB) | `osumium.mjs` and your program's `.wasm` (from 34 KB) |

Either way, Osumium cannot reach the network or your files. What it may reach
is what JavaScript hands to it.

## Handing over the text of a program

This is what the [playground](../web/README.md) does: it has the whole `osumium`
command, which is written in Osumium. Build it with Python 3 and Node.js:

```sh
sh bootstrap/build.sh
node web/build.mjs
```

Copy `osumium.wasm` and `runtime.json` from `web/dist`, and
[command.mjs](../host/command.mjs) and [osumium.mjs](../host/osumium.mjs) from
`host`, into your project.

In a web page:

```js
import { osumiumCommand } from "./command.mjs";

const module = await WebAssembly.compileStreaming(fetch("osumium.wasm"));
const runtime = await (await fetch("runtime.json")).json();
const osumium = osumiumCommand(module, runtime);

const files = { "hello.os": "print(0.1 + 0.2)" };
const { code, output } = osumium(["hello.os"], { files });
console.log(output); // 0.3
```

In Node.js, read the two files instead of fetching them:

```js
import { readFile } from "node:fs/promises";

const module = await WebAssembly.compile(await readFile("osumium.wasm"));
const runtime = JSON.parse(await readFile("runtime.json", "utf8"));
```

The list has what stands after `osumium` on a command line:

| call | what it does |
|---|---|
| `osumium(["hello.os"], { files })` | runs the program |
| `osumium(["test", "hello.os"], { files })` | runs its `test` blocks |
| `osumium(["check", "hello.os"], { files })` | looks for mistakes without running it |
| `osumium(["explain", "hello.os"], { files })` | says what the program does |
| `osumium(["translate", "hello.os", "--to", "ja"], { files })` | translates it (`en` `ja` `zh` `ko` `es` `fr` `pt`) |

After the list come any of these:

| name | what it is |
|---|---|
| `files` | the files that there are, by name: texts, or bytes |
| `input` | the lines that `input()` gets, one after the other: `["Ada", "36"]` |
| `language` | the language of messages where the program does not tell, such as `"ja"`; it is English otherwise |
| `colors` | `true` shows errors in the colors of a terminal |
| `write(fd, bytes)` | gets each line at once; `fd` is 1 for usual output and 2 for error messages |

You get `{ code, output, files }`. `code` is 0 when all went well, 1 after an
error or a test that failed, and 3 when the program reads environment
variables and nobody has said that it may.
`output` is all that was shown, and `files` has what the program wrote, as
bytes by name.

These rules hold for the programs:

- They can use only the files that you give them, and with `needs files.…` lines
  only those in the folders that these name. A program with the line `needs env`
  does not run until you allow it: `osumium(["--allow", "hello.os"], { files })`.
- `sleep()` does not wait, since the output comes back when the program ends.
- A program runs until it ends. For one that may not, use a worker and stop it
  from outside, [as below](#limiting-what-a-program-can-do).

## Running a program compiled before

The Osumium compiler turns a program written in Osumium into a WebAssembly module.
Python 3 is all it needs:

```sh
python3 bootstrap/osumium0.py compiler/core.os hello.os hello.wasm
```

(The compiler that `sh bootstrap/build.sh` makes does it faster; see
[Building Osumium](../bootstrap/README.md).)

Say this is `hello.os`:

```osumium
for name in args() {
  print("Hello, {name}!")
}
write_text("out.txt", "written by Osumium")
print(read_text("in.txt"))
```

In a web page, [host/osumium.mjs](../host/osumium.mjs) runs `hello.wasm`:

```js
import { inMemory, run } from "./osumium.mjs";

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
`WebAssembly.compile(await readFile("hello.wasm"))`. For real files there is
[host/run.mjs](../host/run.mjs), which runs a module as it is:
`node host/run.mjs hello.wasm Hanako`.

`run` takes the following, and returns the exit code, 0 for success:

| name | what it is |
|---|---|
| `args` | the list of texts that `args()` gives |
| `write(fd, bytes)` | gets the output; `fd` is 1 for usual output and 2 for error messages, `bytes` is UTF-8 |
| `files` | `{ read, write, exists }`, each given a file's name; `inMemory({name: contents})` makes files that are only in memory, and without it there are no files. When `exists` gives numbers, 0 for no file and another one after each change, a window shows a picture anew only when its file has changed |
| `byLine` | `true` calls `write` for every line at once, for somebody who is watching; otherwise it gets many lines together, which is faster |

### Limiting what a program can do

All that a module can use is what you give to `run`: hand a program you do not
trust only the files it may see, with `inMemory`. When the program has
`needs files.…` lines, it gets only those in the folders of these lines; for
anything else it gets the same error as with the `osumium` command.

- `notes(module).needs` (`notes` is in `osumium.mjs` too) is what the program
  uses, such as `[["files.read", "data"]]`, or `[["files.read", "/"]]` when that
  can be any file, for example to show it to
  somebody first. It is what the maker of the module says, so look at it
  before you hand over files that matter.
- `run` compares folders and names as text. If you give it files of your own
  where a name can lead somewhere else, through links for example, give it
  `within(folders, name)` as well: the name to use, or `null` when the file is
  in none of the folders. [host/node.mjs](../host/node.mjs) does that for the
  files of the disk.

Run a program that may go on for long in a worker, and stop it from outside:

```js
// worker.js
import { inMemory, run } from "./osumium.mjs";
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

Its memory grows as it needs, up to WebAssembly's limit of 4 GB. What it no
longer needs [is used again](spec.en.md#memory). WebAssembly has no way to make
the memory of a module smaller: JavaScript gets it back when nothing holds the
module any more, here at the end of the worker.

### The functions a module needs

A module can also run without `osumium.mjs`, in any other place. It takes the
functions below under the name `osumium`, and gives `memory`, `_start`, which
runs the program, and `too_deep`, to be called when the stack is full. Call
`by_line` before `_start` to get every line at once. All numbers have 32
bits; names and output are UTF-8 in the module's memory, given by place and
length.

| function | what it does |
|---|---|
| `write(fd, place, length)` | shows output; returns 0 |
| `exit(code)` | stops the program; must not return |
| `arg_count()`, `arg_size(i)`, `arg_copy(i, place)` | the number of arguments, the length of number i (from 0), and copying it into memory |
| `file_size(name, length)` | the size of a file |
| `file_read(name, length, place, size)` | the number of bytes read; `size` is what `file_size` said just before |
| `file_write(name, length, place, size)` | 0 when it is written |
| `file_exists(name, length)` | 1 if there is one, or 0 |

What the last four return is below 0 when something is wrong: minus the
number that Linux has for the error (-2 when there is no such file, -13 when
the system does not allow it), or -10000 when the program cannot use
that folder. Your functions have to see to that: the custom section `osumium` of
the module says as JSON what the program can use, and the folder `"/"` means any
file, for example
`{"deep": false, "needs": [["files.read", "."], ["env"]]}`. (`deep` is
whether it may call functions many levels deep, so that it needs a large
stack.)
