#!/usr/bin/env node
// Runs a WebAssembly module made by the Osumium compiler (compiler/main.os).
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
// The osumium command is such a module itself (build/osumium.wasm), and runs
// programs written in Osumium, Python and C. It has to read the program, wherever
// that is, and then asks for what the program needs:
//
//   node host/run.mjs --allow build/osumium.wasm program.py [arguments]

import { readFileSync } from "node:fs";
import { isatty } from "node:tty";
import { isMainThread, Worker, workerData } from "node:worker_threads";
import { notes } from "./osumium.mjs";
import { NeedsRoom, openWithNode, visible, whereIs } from "./node.mjs";

// Room for calls inside calls, for programs that may need much of it.
const DEEP_STACK_MB = 256;

// What a program needs, for the person who runs it.
const about = {
  "files.read": (folder) => `read files: ${visible(folder)}  (${visible(whereIs(folder))})`,
  "files.write": (folder) => `write files: ${visible(folder)}  (${visible(whereIs(folder))})`,
  env: () => "read environment variables",
  "programs.run": () => "start programs",
  everything: () => "do everything that you can do: it is written in Python or C",
};

// Runs a program {module, name, args}. To start another thread takes longer than
// most programs do, so only those get one that need its larger stack.
const run = async ({ module, name, args }) => {
  try {
    const program = openWithNode(module, { args, name, byLine: isatty(1), flat: isMainThread });
    if (program.windows) {
      const { showWindows } = await import("./serve.mjs");
      process.exitCode = await showWindows(program);
    } else {
      process.exitCode = await program.code;
    }
  } catch (e) {
    if (!(e instanceof NeedsRoom)) throw e;
    const worker = new Worker(new URL(import.meta.url), {
      workerData: e.program,
      resourceLimits: { stackSizeMb: DEEP_STACK_MB },
    });
    worker.on("exit", (code) => {
      process.exitCode = code;
    });
  }
};

if (isMainThread) {
  const words = process.argv.slice(2);
  const allowed = words[0] === "--allow";
  const [name, ...args] = allowed ? words.slice(1) : words;
  if (!name) {
    console.error("usage: node host/run.mjs [--allow] program.wasm [arguments]");
    process.exit(2);
  }
  const module = new WebAssembly.Module(readFileSync(name));
  const { needs } = notes(module);
  if (needs.length > 0 && !allowed) {
    const lines = needs.map(([use, folder]) => `  • ${about[use](folder)}`);
    console.error(
      ["This program asks for permission to:", ...lines, "To allow this, run again with --allow."].join("\n"),
    );
    process.exitCode = 3;
  } else {
    await run({ module, name, args });
  }
} else {
  await run(workerData);
}
