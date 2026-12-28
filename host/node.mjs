// What programs get when Node.js runs them: files on the disk, the screen,
// and what else they ask the system for (system.mjs).

import { spawnSync } from "node:child_process";
import {
  appendFileSync, chmodSync, existsSync, mkdirSync, readdirSync, readFileSync, readlinkSync,
  realpathSync, rmSync, statSync, writeFileSync, writeSync,
} from "node:fs";
import { constants } from "node:os";
import { basename, dirname, join, parse, resolve, sep } from "node:path";
import { isInside, open } from "./lang.mjs";
import { nodeSystem, withPath } from "./system.mjs";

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

// Where a whole path really leads: with the links on the way followed, also
// when its last parts are not there yet.
function follow(path, links = 40) {
  try {
    return realpathSync.native(path);
  } catch {
    // Something of it is not there.
  }
  const folder = dirname(path);
  if (folder === path) return path;
  let target;
  try {
    target = readlinkSync(path);
  } catch {
    return join(follow(folder, links), basename(path));
  }
  // A link to something that is not there: writing to it would make that.
  if (links === 0) throw Object.assign(new Error("too many links"), { code: "ELOOP" });
  return follow(resolve(follow(folder, links), target), links - 1);
}

// The computer that a path is on when it is another one, as Windows names it:
// \\server\share. To look at such a path already reaches out to it.
function elsewhere(path) {
  const { root } = parse(path);
  return root.startsWith("\\\\") ? root.toLowerCase() : "";
}

// Where a folder leads that a program declares, for the question whether it
// may run.
export function whereIs(path, folder = ".") {
  const whole = resolve(folder, path);
  return elsewhere(whole) === "" ? follow(whole) : whole;
}

// A path for the question whether a program may use it. Characters that cannot
// be seen, or that move others, could make it look like something else.
export const visible = (path) =>
  path.replace(
    /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u2060-\u206f\u3164\ufe00-\ufe0f\uffa0\ufff0-\ufffb\u{e0000}-\u{e0fff}]/gu,
    (c) => `\\u{${c.codePointAt(0).toString(16)}}`,
  );

// The files of the disk: a name without a folder is one of `folder`.
export function disk(folder = ".") {
  const place = (name) => resolve(folder, name);
  // Where the folders lead that a program declares, from the first time that
  // it uses a file.
  const found = new Map();
  const lead = (path) => found.get(path) ?? found.set(path, follow(path)).get(path);
  // The program declared the folder that it writes to, so it is no mistake
  // when that is not there yet.
  const makeFolder = (path) => {
    if (!existsSync(dirname(path))) mkdirSync(dirname(path), { recursive: true });
  };
  return {
    // What a program uses is the path that this finds: it has no links in it.
    within(folders, name) {
      const path = place(name);
      const places = folders.map(place);
      if (!places.some((p) => ["", elsewhere(p)].includes(elsewhere(path)))) return null;
      const real = follow(path);
      return places.some((p) => isInside(lead(p), real, sep)) ? real : null;
    },
    read: (name) => withPath(place(name), (path) => readFileSync(path)),
    write(name, data) {
      const path = place(name);
      makeFolder(path);
      // A program that Linux runs by itself (it starts with 0x7F "ELF"). One
      // that is running cannot be written over, so it gets a new file.
      const program = data[0] === 0x7f && String.fromCharCode(...data.subarray(1, 4)) === "ELF";
      if (program) rmSync(path, { force: true });
      withPath(path, () => writeFileSync(path, data));
      if (program) chmodSync(path, 0o777 & ~process.umask());
    },
    append(name, data) {
      const path = place(name);
      makeFolder(path);
      withPath(path, () => appendFileSync(path, data));
    },
    exists(name) {
      try {
        const { mtimeMs, size } = statSync(place(name));
        return 1 + ((Math.round(mtimeMs * 1000) + size) % 0x3fffffff);
      } catch {
        return 0;
      }
    },
    names: (name) => withPath(place(name), (path) => readdirSync(path)),
  };
}

// Runs a module, and returns what `open` in lang.mjs does. A program that it
// makes and starts (the lang command does) runs here too, in its place: when
// that has windows, it is the one that this returns.
//   name     where the module's file is
//   folder   where names of files without a folder are looked for (the folder
//            of this process when missing)
export function openWithNode(module, { args = [], name = "", write = show, byLine = false, folder } = {}) {
  // Programs in Lang get paths with /, on Windows too.
  name = name.replaceAll(sep, "/");
  const world = { write, byLine, files: disk(folder) };
  let shown = null;
  // When nobody reads what a program writes any more (`lang a.lang | head`),
  // it ends as if the system had ended it: with the number that the shell has
  // for the signal SIGPIPE.
  const opened = (wasm, itsWorld) => {
    try {
      return open(wasm, itsWorld);
    } catch (e) {
      if (e.code !== "EPIPE") throw e;
      return { code: 128 + 13 };
    }
  };
  const start = (bytes, itsName, itsArgs) => {
    const program = opened(new WebAssembly.Module(bytes), { ...world, name: itsName, args: itsArgs });
    if (program.windows) shown = program;
    return program.code;
  };
  const again = (itsArgs) => opened(module, { ...world, name, args: itsArgs }).code;
  // A program that a signal ended counts as the shell does it.
  const shell = (command, input) => {
    const { status, signal, stdout } = spawnSync(command, {
      shell: true, input, cwd: folder, stdio: ["pipe", "pipe", "inherit"], maxBuffer: 2 ** 30,
    });
    if (!stdout) return null;
    return { code: status ?? 128 + (constants.signals[signal] ?? 0), output: stdout };
  };
  world.system = nodeSystem({
    write, start, again, shell, folder, lead: (path) => whereIs(path, folder),
  });
  const program = opened(module, { ...world, name, args });
  return shown ?? program;
}

// The same for a program without windows: returns the number that it ends
// with.
export function runWithNode(module, options) {
  return openWithNode(module, options).code;
}
