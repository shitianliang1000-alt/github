// What a program made by the Lang compiler (compiler/) needs from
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

// What the compiler says about a program:
//   deep   whether it may call functions many levels deep, so that it needs a
//          large stack
//   needs  what it declares: ["files.read", folder], ["files.write", folder]
//          and ["env"]. Programs written in Python and C cannot declare
//          anything: they have ["everything"].
export function notes(module) {
  const [section] = WebAssembly.Module.customSections(module, "lang");
  return { deep: false, needs: [], ...(section && JSON.parse(decoder.decode(section))) };
}

// The errors that a program can get from its host, by their names in Node.js,
// with the numbers that Linux has for them.
export const ERRORS = {
  EPERM: 1, ENOENT: 2, EINTR: 4, EIO: 5, EBADF: 9, EAGAIN: 11, ENOMEM: 12,
  EACCES: 13, EBUSY: 16, EEXIST: 17, EXDEV: 18, ENOTDIR: 20, EISDIR: 21,
  EINVAL: 22, ERR_INVALID_ARG_VALUE: 22, EMFILE: 24, ENOTTY: 25, EFBIG: 27,
  ENOSPC: 28, ESPIPE: 29, EROFS: 30, EPIPE: 32, ENAMETOOLONG: 36, ENOSYS: 38,
  ENOTEMPTY: 39, ELOOP: 40,
};

// What it gets when it did not declare that it needs this.
const NOT_ALLOWED = -10000;

// A path as text, without looking at any disk: from "/", and without ".",
// ".." and "//".
function tidy(path) {
  const parts = [];
  for (const part of path.split("/")) {
    if (part === "..") parts.pop();
    else if (part !== "" && part !== ".") parts.push(part);
  }
  return `/${parts.join("/")}`;
}

// Whether a path is a folder or something in it.
export function isInside(folder, path, separator = "/") {
  return path === folder
    || path.startsWith(folder.endsWith(separator) ? folder : folder + separator);
}

// Files that are only in memory: {name: bytes or text}.
export function inMemory(contents = {}) {
  const keyOf = (name) =>
    (Object.hasOwn(contents, name) ? name : Object.keys(contents).find((key) => tidy(key) === tidy(name)));
  return {
    contents,
    read(name) {
      const key = keyOf(name);
      if (key === undefined) return null;
      const data = contents[key];
      return typeof data === "string" ? encoder.encode(data) : data;
    },
    write(name, data) {
      contents[keyOf(name) ?? name] = data;
    },
    exists: (name) => keyOf(name) !== undefined,
  };
}

// Runs a compiled module and returns the number it stops with.
//   args   what the program gets from args()
//   name   what the program is called, or where its file is
//   write  called with 1 (output) or 2 (errors) and the bytes to show
//   byLine  whether to write every line at once, for somebody who is
//          watching; it is faster to collect them
//   files  {read, write, exists}, each given a file's name; read gives bytes,
//          or null when there is no such file, and read and write may fail with
//          an exception. A program gets only files in the folders that it
//          declares. When names can mean something else than their text says,
//          because of links or because there is more than one disk, there is
//          also within(folders, name): the name to use for the file, or null
//          when it is not in one of the folders.
//   system  called with the number of what a program written in C or Python
//          wants, and how to read what it is given: see system.mjs
export function run(
  module,
  { args = [], name = "", write, byLine = false, files = inMemory(), system = () => -38 },
) {
  const argBytes = args.map((a) => encoder.encode(a));
  // Argument -1 is its own name.
  argBytes[-1] = encoder.encode(name);
  let memory;
  const view = () => new Uint8Array(memory.buffer);
  const bytes = (ptr, len) => view().slice(ptr >>> 0, (ptr >>> 0) + (len >>> 0));
  const text = (ptr, len) => decoder.decode(bytes(ptr, len));

  const { needs } = notes(module);
  const declares = (...uses) => needs.some(([use]) => uses.includes(use));
  // Who can start any program can do anything.
  const everything = declares("everything", "programs.run");
  const within = files.within?.bind(files)
    ?? ((folders, name) => (folders.some((f) => isInside(tidy(f), tidy(name))) ? name : null));
  // Does something with the file whose name is at p, if the program declares
  // the folder for this use, and gives the program the number that `todo`
  // returns.
  const withFile = (use, p, n, todo) => {
    try {
      let name = text(p, n);
      if (!everything) {
        const folders = needs.filter(([declared]) => declared === use).map(([, folder]) => folder);
        name = folders.length > 0 ? within(folders, name) : null;
        if (name === null) return NOT_ALLOWED;
      }
      return todo(name);
    } catch (e) {
      return -(ERRORS[e?.code] ?? ERRORS.EIO);
    }
  };
  // Asks the system for something: `given` gives the arguments. 1000 is a
  // variable of the environment.
  const ask = (n, given) =>
    (everything || (n === 1000 && declares("env")) ? system(n, callWith(given)) : NOT_ALLOWED);
  // The bytes of the file that the program asked the size of, and wants next.
  let loaded = null;

  // What a call of the system gets: see system.mjs.
  const callWith = (number) => ({
    number,
    bytes,
    put: (ptr, data) => view().set(data, ptr),
    text(ptr) {
      const all = view();
      return decoder.decode(all.slice(ptr, all.indexOf(0, ptr)));
    },
  });

  const lang = {
    write(fd, ptr, len) {
      if (fd > 2) {
        // A file that the program has opened itself.
        for (let done = 0; done < len; ) {
          const n = ask(1, (i) => [fd, ptr + done, len - done][i]);
          if (n <= 0) return -1;
          done += n;
        }
      } else {
        write(fd, bytes(ptr, len));
      }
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
    file_size: (p, n) => withFile("files.read", p, n, (name) => {
      loaded = files.read(name);
      if (loaded === null || loaded === undefined) return -ERRORS.ENOENT;
      return loaded.length < 2 ** 31 ? loaded.length : -ERRORS.EFBIG;
    }),
    // The program has just asked for the size of this file.
    file_read(p, n, buf, size) {
      view().set(loaded.subarray(0, size), buf >>> 0);
      loaded = null;
      return size;
    },
    file_write: (p, n, buf, size) => withFile("files.write", p, n, (name) => {
      files.write(name, bytes(buf, size));
      return 0;
    }),
    file_exists: (p, n) => withFile("files.read", p, n, (name) => (files.exists(name) ? 1 : 0)),
    system(n, at) {
      const given = (i) => Number(new DataView(memory.buffer).getBigInt64((at >>> 0) + 8 * i, true));
      const result = BigInt(ask(n, given));
      new DataView(memory.buffer).setBigInt64(at >>> 0, result, true);
      return 0;
    },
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
