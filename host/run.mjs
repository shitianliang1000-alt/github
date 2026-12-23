#!/usr/bin/env node
// Runs a WebAssembly module made by the Lang compiler (compiler/main.lang).
//
//   node host/run.mjs program.wasm [what the program gets from args()]

import {
  chmodSync, existsSync, readFileSync, rmSync, statSync, writeFileSync, writeSync,
} from "node:fs";
import { isatty } from "node:tty";
import { isMainThread, Worker, workerData } from "node:worker_threads";
import { notes, run } from "./lang.mjs";
import { nodeSystem } from "./system.mjs";

// Room for calls inside calls, for programs that may need much of it.
const DEEP_STACK_MB = 256;

const [file, ...args] = process.argv.slice(2);
if (!file) {
  console.error("usage: node host/run.mjs program.wasm [arguments]");
  process.exit(2);
}

function write(fd, data) {
  let done = 0;
  while (done < data.length) {
    try {
      done += writeSync(fd, data, done, data.length - done);
    } catch (e) {
      if (e.code !== "EAGAIN") throw e;
    }
  }
}

const disk = {
  size(name) {
    const s = statSync(name, { throwIfNoEntry: false });
    return s?.isFile() ? s.size : -1;
  },
  read: (name) => readFileSync(name),
  write(name, data) {
    // A program that Linux runs by itself (it starts with 0x7F "ELF"). One
    // that is running cannot be written over, so it gets a new file.
    const program = data[0] === 0x7f && String.fromCharCode(...data.subarray(1, 4)) === "ELF";
    if (program) rmSync(name, { force: true });
    writeFileSync(name, data);
    if (program) chmodSync(name, 0o777 & ~process.umask());
  },

  exists: (name) => existsSync(name),
};

const world = { args, write, byLine: isatty(1), files: disk, system: nodeSystem({ write }) };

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
    process.exitCode = run(module, world);
  }
} else {
  process.exitCode = run(workerData, world);
}
