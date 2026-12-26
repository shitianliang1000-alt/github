// Runs programs, away from the editor, which never waits for them: in a
// thread of Node.js, or in a web worker where the editor is a web page. The
// editor sends one message for each run:
//
//   {play: "run" | "test" | "explain" | "translate", texts, page, wasm}
//     calls the module of the playground (web/engine.js). Answers {answer}.
//     The same again, with more input, starts the program over; it finds the
//     same time and the same chance numbers as before.
//   {compile: name, program, folder, compiler, runtime, reader}
//     compiles a program with the lang command written in Lang, whose messages
//     are in the language `reader` where the program has none of its own. Answers {text}
//     for its messages, and then {needs}: what the program declares that it
//     uses, as [use, folder] with the whole folder; or {done} if the program
//     has a mistake. Files are looked for in `folder`; without one there are
//     none.
//   {start: true}
//     runs that program. Answers {text} for what it prints, and then {opened}
//     with its windows, or {done} at the end.
//   {events}
//     tells it what somebody did in its windows. Answers {text} for what it
//     prints then, and {windows}, as runtime/windows.lang gives them.
//
// {failed} says that something went wrong in here.

import { inMemory, notes, open, pageSystem, run } from "../../../host/lang.mjs";
import { disk, visible, whereIs } from "../../../host/node.mjs";
import { nodeSystem } from "../../../host/system.mjs";
import { langEngine } from "../../../web/engine.js";

const threads = typeof require === "function" ? require("worker_threads") : null;
const port = threads ? threads.parentPort : globalThis;
if (threads) globalThis.crypto ??= require("crypto").webcrypto;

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
    read: (name) => memory.read(known(name)),
    exists: (name) => memory.exists(known(name)),
    write: memory.write,
  };
}

// The program at hand: {module, name, folder}, and what `open` gives for it.
let made = null;
let program = null;

function compile({ compile: name, program: text, folder, compiler, runtime, reader }) {
  const contents = { ...runtime, [name]: text };
  const args = ["--runtime", "runtime", "build", name, "program.wasm"];
  const system = withVariables({ LC_ALL: reader });
  if (run(compiler, { args, write: print, files: filesOf(contents), system }) !== 0) {
    port.postMessage({ done: true });
    return;
  }
  const module = new WebAssembly.Module(contents["program.wasm"]);
  made = { module, name, folder };
  port.postMessage({
    needs: notes(module).needs.map(([use, path]) =>
      (path === undefined ? [use] : [use, folder ? visible(whereIs(path, folder)) : path])),
  });
}

// The system of a web page, with variables of the environment.
function withVariables(variables) {
  const page = pageSystem();
  return (n, call) => {
    if (n !== 1000) return page(n, call);
    const value = variables[call.text(call.number(0))];
    if (value === undefined) return -1;
    const bytes = new TextEncoder().encode(value);
    if (bytes.length <= call.number(2)) call.put(call.number(1), bytes);
    return bytes.length;
  };
}

// What the program asks the system for. Nobody types into the extension.
function systemFor(folder) {
  const none = pageSystem();
  if (!folder) return none;
  const all = nodeSystem({ write: print, folder });
  return (n, call) => (n === 0 ? none : all)(n, call);
}

function startProgram() {
  const { module, name, folder } = made;
  program = open(module, {
    name, write: print, byLine: true, system: systemFor(folder),
    ...(folder && { files: disk(folder) }),
  });
  port.postMessage(program.windows ? { opened: program.answer([]) } : { done: true });
}

port.onmessage = async ({ data }) => {
  try {
    if (data.play) await play(data);
    else if (data.compile) compile(data);
    else if (data.start) startProgram();
    else port.postMessage({ windows: program.answer(data.events) });
  } catch (e) {
    port.postMessage({ failed: String(e.stack ?? e) });
  }
};
