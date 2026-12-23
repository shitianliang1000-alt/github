#!/usr/bin/env node
// Runs a WebAssembly module made by the Lang compiler (compiler/main.lang).
//
//   node host/run.mjs program.wasm [what the program gets from args()]
//
// The lang command is such a module itself (build/lang.wasm), and runs
// programs written in Lang, Python and C:
//
//   node host/run.mjs build/lang.wasm program.py [arguments]

import { readFileSync } from "node:fs";
import { isatty } from "node:tty";
import { isMainThread, Worker, workerData } from "node:worker_threads";
import { notes } from "./lang.mjs";
import { runWithNode } from "./node.mjs";

// Room for calls inside calls, for programs that may need much of it.
const DEEP_STACK_MB = 256;

const [file, ...args] = process.argv.slice(2);
if (!file) {
  console.error("usage: node host/run.mjs program.wasm [arguments]");
  process.exit(2);
}

const how = { args, name: file, byLine: isatty(1) };

if (isMainThread) {
  const module = new WebAssembly.Module(readFileSync(file));
  if (notes(module).deep) {
    // Only a thread of its own can have a larger stack.
    const worker = new Worker(new URL(import.meta.url), {
      argv: process.argv.slice(2),
      workerData: module,
      resourceLimits: { stackSizeMb: DEEP_STACK_MB },
    });
    worker.on("exit", (code) => {
      process.exitCode = code;
    });
  } else {
    process.exitCode = runWithNode(module, how);
  }
} else {
  process.exitCode = runWithNode(workerData, how);
}
