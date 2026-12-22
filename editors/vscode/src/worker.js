// Runs programs, away from the editor, which never waits for them: in a
// thread of Node.js, or in a web worker where the editor is a web page. The
// editor sends one message for each run:
//
//   {play: "run" | "test" | "explain" | "translate", texts, page, wasm}
//     calls the module of the playground (web/engine.js). Answers {answer}.
//     The same again, with more input, starts the program over; it finds the
//     same time and the same chance numbers as before.
//   {compile: name, program, compiler, runtime}
//     compiles a program with the compiler written in Lang and runs it.
//     Answers {text} for what it prints, and {done} at the end.
//
// {failed} says that something went wrong in here.

import { inMemory, run } from "../../../host/lang.mjs";
import { langEngine } from "../../../web/engine.js";

const threads = typeof require === "function" ? require("worker_threads") : null;
const port = threads ? threads.parentPort : globalThis;

// Gives the answers it gave before, and then new ones.
function remembered(ask) {
  const given = [];
  let next = 0;
  const again = () => {
    if (next === given.length) given.push(ask());
    next += 1;
    return given[next - 1];
  };
  again.start = () => {
    next = 0;
  };
  return again;
}

const now = remembered(Date.now);
const random = remembered(Math.random);
let call = null;

async function play({ play: name, texts, page, wasm }) {
  call ??= await langEngine(wasm, { now, random });
  now.start();
  random.start();
  port.postMessage({ answer: await call(name, texts, page) });
}

const decoder = new TextDecoder();
function print(_, bytes) {
  port.postMessage({ text: decoder.decode(bytes, { stream: true }) });
}

// The files that the compiler reads: its runtime, the program, and what the
// program imports, which only a thread of Node.js can find.
function filesOf(contents) {
  const memory = inMemory(contents);
  if (!threads) return memory;
  const { existsSync, readFileSync } = require("fs");
  const { isAbsolute } = require("path");
  const known = (name) => {
    if (!memory.exists(name) && isAbsolute(name) && existsSync(name)) {
      memory.write(name, readFileSync(name));
    }
    return name;
  };
  return {
    contents,
    size: (name) => memory.size(known(name)),
    read: (name) => memory.read(known(name)),
    exists: (name) => memory.exists(known(name)),
    write: memory.write,
  };
}

function compile({ compile: name, program, compiler, runtime }) {
  const contents = { ...runtime, [name]: program };
  const args = [name, "program.wasm", "--runtime", "runtime"];
  const code = run(compiler, { args, write: print, files: filesOf(contents) });
  if (code === 0) {
    run(new WebAssembly.Module(contents["program.wasm"]), { write: print, byLine: true });
  }
  port.postMessage({ done: true });
}

port.onmessage = async ({ data }) => {
  try {
    await (data.play ? play(data) : compile(data));
  } catch (e) {
    port.postMessage({ failed: String(e.stack ?? e) });
  }
};
