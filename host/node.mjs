// What programs get when Node.js runs them: files on the disk, the screen,
// and what else they ask the system for (system.mjs).

import {
  chmodSync, existsSync, readFileSync, rmSync, statSync, writeFileSync, writeSync,
} from "node:fs";
import { resolve } from "node:path";
import { run } from "./lang.mjs";
import { nodeSystem } from "./system.mjs";

// Shows bytes on the screen (1) or among the errors (2).
export function show(fd, data) {
  let done = 0;
  while (done < data.length) {
    try {
      done += writeSync(fd, data, done, data.length - done);
    } catch (e) {
      if (e.code !== "EAGAIN") throw e;
    }
  }
}

// The files of the disk: a name without a folder is one of `folder`.
export function disk(folder = ".") {
  const place = (name) => resolve(folder, name);
  return {
    size(name) {
      const s = statSync(place(name), { throwIfNoEntry: false });
      return s?.isFile() ? s.size : -1;
    },
    read: (name) => readFileSync(place(name)),
    write(name, data) {
      // A program that Linux runs by itself (it starts with 0x7F "ELF"). One
      // that is running cannot be written over, so it gets a new file.
      const program = data[0] === 0x7f && String.fromCharCode(...data.subarray(1, 4)) === "ELF";
      if (program) rmSync(place(name), { force: true });
      writeFileSync(place(name), data);
      if (program) chmodSync(place(name), 0o777 & ~process.umask());
    },
    exists: (name) => existsSync(place(name)),
  };
}

// Runs a module and returns the number that it ends with. A program that it
// makes and starts (the lang command does) runs here too, in its place.
//   name     where the module's file is
//   folder   where names of files without a folder are looked for (the folder
//            of this process when missing)
export function runWithNode(module, { args = [], name = "", write = show, byLine = false, folder } = {}) {
  const world = { write, byLine, files: disk(folder) };
  const start = (bytes, itsName, itsArgs) =>
    run(new WebAssembly.Module(bytes), { ...world, name: itsName, args: itsArgs });
  world.system = nodeSystem({ write, start, folder });
  return run(module, { ...world, name, args });
}
