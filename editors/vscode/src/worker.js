// Runs programs for the extension (see host/worker.mjs): in a thread of
// Node.js, or in a web worker where the editor is a web page.

import { inMemory } from "../../../host/osumium.mjs";
import { disk, visible, whereIs } from "../../../host/node.mjs";
import { nodeSystem } from "../../../host/system.mjs";
import { serve } from "../../../host/worker.mjs";

const threads = typeof require === "function" ? require("worker_threads") : null;
if (threads) globalThis.crypto ??= require("crypto").webcrypto;

// The files that the compiler reads: those in memory, and what a program
// imports from the disk.
function sources(contents) {
  const memory = inMemory(contents);
  const { existsSync, readFileSync } = require("fs");
  const { isAbsolute } = require("path");
  const known = (name) => {
    if (!memory.exists(name) && isAbsolute(name) && existsSync(name)) {
      memory.write(name, readFileSync(name));
    }
    return name;
  };
  return {
    ...memory,
    read: (name) => memory.read(known(name)),
    exists: (name) => memory.exists(known(name)),
  };
}

// What a program declares, for the question whether it may.
const told = (needs, folder) => needs.map(([use, path]) =>
  (path === undefined ? [use] : [use, visible(whereIs(path, folder))]));

// Waits for the next message.
function next() {
  const idle = new Int32Array(new SharedArrayBuffer(4));
  for (;;) {
    const got = threads.receiveMessageOnPort(threads.parentPort);
    if (got) return got.message;
    Atomics.wait(idle, 0, 0, 20);
  }
}

serve(threads?.parentPort ?? globalThis, threads && {
  disk, system: nodeSystem, sources, told, next,
});
