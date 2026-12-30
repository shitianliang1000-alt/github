// What programs get when Node.js runs them: files on the disk, the screen,
// and what else they ask the system for (system.mjs).

import {
  appendFileSync, chmodSync, closeSync, existsSync, mkdirSync, mkdtempSync, openSync, readdirSync,
  readFileSync, readlinkSync, realpathSync, rmSync, statSync, writeFileSync, writeSync,
} from "node:fs";
import { constants, tmpdir } from "node:os";
import { basename, dirname, join, parse, resolve, sep } from "node:path";
import { setFlagsFromString } from "node:v8";
import { hasThreads, isInside, notes, open } from "./osumium.mjs";
import { SIGNALS, nodeSystem, withPath } from "./system.mjs";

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

const numberOf = (signal) => Number(Object.keys(SIGNALS).find((n) => SIGNALS[n] === signal) ?? 64);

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

// Thrown where a program goes on as another one: {module, name, args}. So the
// first one has ended, and its memory is free, before the other begins.
class Next {
  constructor(program) {
    this.program = program;
  }
}

// Thrown when a program needs a large stack and this thread has none: it has
// to be started anew, in one that has.
export class NeedsRoom extends Next {}

// When nobody reads what a program writes any more (`osumium a.os | head`), it
// ends as if the system had ended it: with the number that the shell has for
// the signal SIGPIPE.
const isClosed = (e) => e.code === "EPIPE" || e.code === "ECONNRESET";
const CLOSED = 128 + 13;

const stacks = (megabytes) => {
  setFlagsFromString(`--wasm-stack-switching-stack-size=${1024 * megabytes}`);
};

// Runs a module, and returns what `open` in osumium.mjs does. A program that it
// makes and starts (the osumium command does) runs here too, in its place, and is
// the one that this returns.
//   name     where the module's file is
//   folder   where names of files without a folder are looked for (the folder
//            of this process when missing)
//   flat     whether there is no large stack here, and NeedsRoom is wanted
export function openWithNode(module, {
  args = [], name = "", write = show, byLine = false, folder, flat = false,
} = {}) {
  // Programs in Osumium get paths with /, on Windows too.
  name = name.replaceAll(sep, "/");
  const world = { write, byLine, files: disk(folder), stacks };
  const opened = (program) => {
    for (;;) {
      const threads = hasThreads(program.module);
      if (flat && !threads && notes(program.module).deep === true) throw new NeedsRoom(program);
      try {
        const found = open(program.module, { ...world, name: program.name, args: program.args });
        if (!threads) return found;
        const code = found.code.catch((e) => {
          if (isClosed(e)) return CLOSED;
          throw e;
        });
        return { ...found, code };
      } catch (e) {
        if (e instanceof Next && !(e instanceof NeedsRoom)) {
          program = e.program;
        } else if (isClosed(e)) {
          return { code: CLOSED };
        } else {
          throw e;
        }
      }
    }
  };
  const start = (bytes, itsName, itsArgs) => {
    throw new Next({ module: new WebAssembly.Module(bytes), name: itsName, args: itsArgs });
  };
  const again = (itsArgs) => opened({ module, name, args: itsArgs }).code;
  const deeper = () => {
    if (flat) throw new NeedsRoom({ module, name, args });
  };
  // Runs a command of the shell. With `input` it reads that, and what it
  // writes is in the result; without, it shares the screen and the keyboard.
  const shell = (command, { cwd, env, input }) => {
    // Loading it takes time, and only few programs need it.
    const { spawnSync } = process.getBuiltinModule("node:child_process");
    const stdio = input ? ["pipe", "pipe", "inherit"] : "inherit";
    const { status, signal, stdout } = spawnSync(command, {
      shell: true, cwd, env, input, stdio, maxBuffer: 2 ** 30,
    });
    if (status === null && !signal) return null;
    return { status, signal: constants.signals[signal] ?? 0, output: stdout };
  };
  // Runs another program, and keeps what it writes where `ways` says so (see
  // call 1020 in system.mjs).
  const run = ([file, ...words], { cwd, env, input, ways, shell: line, timeout }) => {
    const { spawnSync } = process.getBuiltinModule("node:child_process");
    const [reads, writes, complains] = ways;
    const place = (way, i) => (way === 0 ? i : way === 1 ? "pipe" : way === 2 ? "ignore" : way - 3);
    // One pipe for both would need two ends; a file has them.
    let both = null;
    const stdio = [place(reads, 0), place(writes, 1), place(complains === -1 ? writes : complains, 2)];
    if (complains === -1) {
      if (writes === 0) stdio[2] = 1;
      if (writes === 1) {
        both = join(mkdtempSync(join(tmpdir(), "osumium-")), "written");
        stdio[1] = openSync(both, "w+");
        stdio[2] = stdio[1];
      }
    }
    try {
      const told = spawnSync(file, words, {
        cwd, env, stdio, maxBuffer: 2 ** 31 - 1, shell: line, windowsHide: true,
        ...(reads === 1 ? { input } : {}), ...(timeout > 0 ? { timeout, killSignal: "SIGKILL" } : {}),
      });
      const late = told.error?.code === "ETIMEDOUT";
      // A program that ends before it has read everything is no error.
      if (told.error && (!told.pid || told.error.code === "ENOBUFS")) return { error: told.error.code };
      const nothing = new Uint8Array(0);
      return {
        // Node.js does not name every signal.
        status: told.status ?? 0, late,
        signal: told.status === null ? numberOf(told.signal) : 0,
        kept: [both ? readFileSync(both) : told.stdout ?? nothing, told.stderr ?? nothing],
      };
    } finally {
      if (both) {
        closeSync(stdio[1]);
        rmSync(dirname(both), { recursive: true });
      }
    }
  };
  world.system = nodeSystem({
    write, start, again, deeper, shell, run, folder, lead: (path) => whereIs(path, folder),
  });
  return opened({ module, name, args });
}

// The same for a program without windows: returns the number that it ends
// with, or a promise of it.
export function runWithNode(module, options) {
  return openWithNode(module, options).code;
}
