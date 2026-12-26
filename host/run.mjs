#!/usr/bin/env node
// Runs a WebAssembly module made by the Lang compiler (compiler/main.lang).
//
//   node host/run.mjs [--allow] program.wasm [what the program gets from args()]
//
// When the program has windows, they are shown in a browser, and it ends when
// nobody has that page open any more.
//
// A program says in its `needs` lines which folders it uses, and gets no
// other files. If it needs any, this shows them, and runs the program only
// with --allow.
//
// The lang command is such a module itself (build/lang.wasm), and runs
// programs written in Lang, Python and C. It has to read the program, wherever
// that is, and then asks for what the program needs:
//
//   node host/run.mjs --allow build/lang.wasm program.py [arguments]

import { readFileSync } from "node:fs";
import { isatty } from "node:tty";
import { isMainThread, Worker, workerData } from "node:worker_threads";
import { notes } from "./lang.mjs";
import { openWithNode, whereIs } from "./node.mjs";
import { showWindows } from "./serve.mjs";

// Room for calls inside calls, for programs that may need much of it.
const DEEP_STACK_MB = 256;

const words = process.argv.slice(2);
const allowed = words[0] === "--allow";
const [file, ...args] = allowed ? words.slice(1) : words;
if (!file) {
  console.error("usage: node host/run.mjs [--allow] program.wasm [arguments]");
  process.exit(2);
}

// What a program needs, for the person who runs it. Characters that cannot be
// seen, or that move others, could make this look like something else.
const visible = (path) =>
  path.replace(
    /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u2060-\u206f\u3164\ufe00-\ufe0f\uffa0\ufff0-\ufffb\u{e0000}-\u{e0fff}]/gu,
    (c) => `\\u{${c.codePointAt(0).toString(16)}}`,
  );
const about = {
  "files.read": (folder) => `read files: ${visible(folder)}  (${visible(whereIs(folder))})`,
  "files.write": (folder) => `write files: ${visible(folder)}  (${visible(whereIs(folder))})`,
  env: () => "read environment variables",
  "programs.run": () => "start programs",
  everything: () => "do everything that you can do: it is written in Python or C",
};

const run = async (module) => {
  const program = openWithNode(module, { args, name: file, byLine: isatty(1) });
  process.exitCode = program.windows ? await showWindows(program) : program.code;
};

if (isMainThread) {
  const module = new WebAssembly.Module(readFileSync(file));
  const { deep, needs } = notes(module);
  if (needs.length > 0 && !allowed) {
    const lines = needs.map(([use, folder]) => `  • ${about[use](folder)}`);
    console.error(
      ["This program asks for permission to:", ...lines, "To allow this, run again with --allow."].join("\n"),
    );
    process.exitCode = 3;
  } else if (deep) {
    // Only a thread of its own can have a larger stack.
    const worker = new Worker(new URL(import.meta.url), {
      argv: words,
      workerData: module,
      resourceLimits: { stackSizeMb: DEEP_STACK_MB },
    });
    worker.on("exit", (code) => {
      process.exitCode = code;
    });
  } else {
    await run(module);
  }
} else {
  await run(workerData);
}
