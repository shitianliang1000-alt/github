// What a program made by the Lang compiler (compiler/main.lang) needs from
// the outside, for Node.js and for browsers alike.
//
//   import { run } from "./lang.mjs";
//   const code = run(module, { args, write, files });
//
// The module imports a few functions from "lang": writing to the screen,
// stopping, the arguments, and reading and writing files. Each takes and
// returns 32-bit numbers; texts are UTF-8 bytes in the module's memory.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

class Exit {
  constructor(code) {
    this.code = code;
  }
}

// What the compiler says about a program: {deep: whether it may call
// functions many levels deep, so that it needs a large stack}.
export function notes(module) {
  const [section] = WebAssembly.Module.customSections(module, "lang");
  return section ? JSON.parse(decoder.decode(section)) : {};
}

// Files that are only in memory: {name: bytes or text}.
export function inMemory(contents = {}) {
  const find = (name) => {
    if (!Object.hasOwn(contents, name)) return null;
    const data = contents[name];
    return typeof data === "string" ? encoder.encode(data) : data;
  };
  return {
    contents,
    size: (name) => find(name)?.length ?? -1,
    read: (name) => find(name),
    write(name, data) {
      contents[name] = data;
    },
    exists: (name) => find(name) !== null,
  };
}

// Runs a compiled module and returns the number it stops with.
//   args   what the program gets from args()
//   write  called with 1 (output) or 2 (errors) and the bytes to show
//   byLine  whether to write every line at once, for somebody who is
//          watching; it is faster to collect them
//   files  {size, read, write, exists}, each given a file's name; read and
//          write may fail with an exception
export function run(module, { args = [], write, byLine = false, files = inMemory() }) {
  const argBytes = args.map((a) => encoder.encode(a));
  let memory;
  const view = () => new Uint8Array(memory.buffer);
  const bytes = (ptr, len) => view().slice(ptr >>> 0, (ptr >>> 0) + (len >>> 0));
  const text = (ptr, len) => decoder.decode(bytes(ptr, len));

  const lang = {
    write(fd, ptr, len) {
      write(fd, bytes(ptr, len));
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
    file_size: (p, n) => files.size(text(p, n)),
    file_read(p, n, buf, size) {
      try {
        const data = files.read(text(p, n));
        const k = Math.min(data.length, size >>> 0);
        view().set(data.subarray(0, k), buf >>> 0);
        return k;
      } catch {
        return -1;
      }
    },
    file_write(p, n, buf, size) {
      try {
        files.write(text(p, n), bytes(buf, size));
        return 0;
      } catch {
        return -1;
      }
    },
    file_exists: (p, n) => (files.exists(text(p, n)) ? 1 : 0),
  };

  const instance = new WebAssembly.Instance(module, { lang });
  memory = instance.exports.memory;
  if (byLine) instance.exports.by_line();
  try {
    try {
      instance.exports._start();
    } catch (e) {
      // The stack is full: the program says so, with the line it was at.
      if (!(e instanceof RangeError)) throw e;
      instance.exports.too_deep();
    }
  } catch (e) {
    if (e instanceof Exit) return e.code;
    if (!(e instanceof WebAssembly.RuntimeError)) throw e;
    const where = String(e.stack).split("\n").slice(1, 12).join("\n");
    write(2, encoder.encode(`error[crash]: ${e.message}\n${where}\n`));
    return 1;
  }
  return 0;
}
