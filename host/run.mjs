#!/usr/bin/env node
// Runs a WebAssembly module made by the Lang compiler (compiler/main.lang).
//
//   node host/run.mjs program.wasm [what the program gets from args()]
//
// The module imports a few functions from "lang": writing to the screen,
// stopping, the arguments, and reading and writing files. Each takes and
// returns 32-bit numbers; texts are UTF-8 bytes in the module's memory.

import {
  existsSync, readFileSync, statSync, writeFileSync, writeSync,
} from "node:fs";

const [file, ...rest] = process.argv.slice(2);
if (!file) {
  console.error("usage: node host/run.mjs program.wasm [arguments]");
  process.exit(2);
}

class Exit {
  constructor(code) {
    this.code = code;
  }
}

let memory = null;
const encoder = new TextEncoder();
const decoder = new TextDecoder();
const argBytes = rest.map((a) => encoder.encode(a));

const view = () => new Uint8Array(memory.buffer);
const bytes = (ptr, len) => view().slice(ptr >>> 0, (ptr >>> 0) + (len >>> 0));
const text = (ptr, len) => decoder.decode(bytes(ptr, len));

function writeAll(fd, data) {
  let done = 0;
  while (done < data.length) {
    try {
      done += writeSync(fd, data, done, data.length - done);
    } catch (e) {
      if (e.code !== "EAGAIN") throw e;
    }
  }
}

const lang = {
  write(fd, ptr, len) {
    writeAll(fd, bytes(ptr, len));
    return 0;
  },
  exit(code) {
    throw new Exit(code);
  },
  arg_count: () => argBytes.length,
  arg_size: (i) => argBytes[i].length,
  arg_copy(i, ptr) {
    view().set(argBytes[i], ptr >>> 0);
    return 0;
  },
  file_size(p, n) {
    try {
      const s = statSync(text(p, n));
      return s.isFile() ? s.size : -1;
    } catch {
      return -1;
    }
  },
  file_read(p, n, buf, size) {
    try {
      const data = readFileSync(text(p, n));
      const k = Math.min(data.length, size >>> 0);
      view().set(data.subarray(0, k), buf >>> 0);
      return k;
    } catch {
      return -1;
    }
  },
  file_write(p, n, buf, size) {
    try {
      writeFileSync(text(p, n), bytes(buf, size));
      return 0;
    } catch {
      return -1;
    }
  },
  file_exists: (p, n) => (existsSync(text(p, n)) ? 1 : 0),
};

const module = await WebAssembly.compile(readFileSync(file));
const instance = await WebAssembly.instantiate(module, { lang });
memory = instance.exports.memory;
try {
  instance.exports._start();
} catch (e) {
  if (e instanceof Exit) {
    process.exitCode = e.code;
  } else if (e instanceof RangeError && /call stack/.test(e.message)) {
    console.error("error[crash]: the program called functions too deeply");
    process.exitCode = 1;
  } else if (e instanceof WebAssembly.RuntimeError) {
    console.error(`error[crash]: ${e.message}`);
    console.error(e.stack.split("\n").slice(1, 12).join("\n"));
    process.exitCode = 1;
  } else {
    throw e;
  }
}
