// What a program made by the Osumium compiler (compiler/) needs from
// the outside, for Node.js and for browsers alike.
//
//   import { run } from "./osumium.mjs";
//   const code = run(module, { args, write, files });
//
// The module imports a few functions from "osumium": writing to the screen,
// stopping, the arguments, and reading and writing files. Each takes and
// returns 32-bit numbers; texts are UTF-8 bytes in the module's memory.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

class Exit {
  constructor(code) {
    this.code = code;
  }
}

// How many calls an engine remembers for an error, where that can be set.
const MOST_CALLS = 10000;

// Does something while the engine remembers that many.
function withCalls(todo) {
  const before = Error.stackTraceLimit;
  Error.stackTraceLimit = MOST_CALLS;
  try {
    return todo();
  } finally {
    Error.stackTraceLimit = before;
  }
}

// Where the functions of the module that called the host last have called
// each other, the innermost first: places in the module, as an engine writes
// them in the description of its stack, "…:wasm-function[12]:0x1f4". Safari
// writes no places.
function placesIn(stack) {
  const found = [...stack.matchAll(/([^\s(@]*)wasm-function\[\d+\]:0x([0-9a-f]+)/g)];
  const other = found.findIndex(([, module]) => module !== found[0][1]);
  return found.slice(0, other < 0 ? found.length : other).map(([, , place]) => parseInt(place, 16));
}

// What the compiler says about a program:
//   deep   whether it may call functions many levels deep, so that it needs a
//          large stack. The osumium command has "later" there: it says so itself
//          when it comes to that (call 1017)
//   needs  what it declares: ["files.read", folder], ["files.write", folder]
//          and ["env"]. Programs written in Python and C cannot declare
//          anything: they have ["everything"].
export function notes(module) {
  const [section] = WebAssembly.Module.customSections(module, "osumium");
  return { deep: false, needs: [], ...(section && JSON.parse(decoder.decode(section))) };
}

// The errors that a program can get from its host, by their names in Node.js,
// with the numbers that Linux has for them.
export const ERRORS = {
  EPERM: 1, ENOENT: 2, ESRCH: 3, EINTR: 4, EIO: 5, EBADF: 9, EAGAIN: 11, ENOMEM: 12,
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

const failed = (code) => Object.assign(new Error(code), { code });

// Files that are only in memory: {name: bytes or text}. The names say which
// folders there are.
export function inMemory(contents = {}) {
  // How often something was written to each.
  const times = new Map();
  const keyOf = (name) =>
    (Object.hasOwn(contents, name) ? name : Object.keys(contents).find((key) => tidy(key) === tidy(name)));
  const read = (name) => {
    const key = keyOf(name);
    if (key === undefined) return null;
    const data = contents[key];
    return typeof data === "string" ? encoder.encode(data) : data;
  };
  const write = (name, data) => {
    const key = keyOf(name) ?? name;
    contents[key] = data;
    times.set(key, (times.get(key) ?? 0) + 1);
  };
  return {
    contents,
    read,
    write,
    append(name, data) {
      const before = read(name) ?? new Uint8Array();
      const all = new Uint8Array(before.length + data.length);
      all.set(before);
      all.set(data, before.length);
      write(name, all);
    },
    exists: (name) => (keyOf(name) === undefined ? 0 : 1 + (times.get(keyOf(name)) ?? 0)),
    names(name) {
      const folder = tidy(name);
      if (keyOf(name) !== undefined) throw failed("ENOTDIR");
      const inside = Object.keys(contents).map(tidy).filter((key) => isInside(folder, key));
      if (inside.length === 0 && folder !== "/") throw failed("ENOENT");
      const start = folder === "/" ? 1 : folder.length + 1;
      return [...new Set(inside.map((key) => key.slice(start).split("/")[0]))];
    },
  };
}

// How many seconds the local time is ahead of UTC at a moment, and the name
// of the zone then (with a 0 at its end).
export function localSeconds(call) {
  const date = new Date(call.number(0) * 1000);
  const name = new Intl.DateTimeFormat("en-US", { timeZoneName: "short" })
    .formatToParts(date)
    .find((p) => p.type === "timeZoneName").value;
  call.put(call.number(1), encoder.encode(`${name.slice(0, call.number(2) - 1)}\0`));
  return -date.getTimezoneOffset() * 60;
}

// The time, how long the page has been there (both in milliseconds), and so
// many random bytes.
export const CLOCK = {
  now: () => Date.now(),
  since: () => performance.now(),
  chance: (n) => crypto.getRandomValues(new Uint8Array(n)),
};

// The calls with which a program starts others: `start` gets a module, its name
// and its arguments, and runs it; `again` runs the program itself once more,
// with other arguments. Both return the number that it ends with.
export function startingCalls({ start, again }) {
  // Each argument has a 0 after it.
  const listed = (bytes) => decoder.decode(bytes).split("\0").slice(0, -1);
  return {
    1005(call) {
      if (!start) return -ERRORS.ENOSYS;
      const args = listed(call.bytes(call.number(2), call.number(3)));
      return start(call.bytes(call.number(0), call.number(1)), call.text(call.number(4)), args);
    },
    1009(call) {
      if (!again) return -ERRORS.ENOSYS;
      return again(listed(call.bytes(call.number(0), call.number(1))));
    },
  };
}

// What a program in a web page can ask the system for. All of it can be left
// out.
//   input      the lines for input() that somebody typed before it began
//   more       gives the next one when these are used up, or null
//   write      shows them, as if they were typed then (see `run`)
//   clock      the time and chance: see CLOCK
//   wait       waits so many milliseconds. Without it no program waits, because
//              a page would stand still
//   variables  those of the environment
//   colors     whether what it shows may have colors
//   start, again  see startingCalls
export function pageSystem({
  input = [], more = () => null, write = () => {}, clock = CLOCK, wait = () => {}, variables = {},
  colors = false, start = null, again = null,
} = {}) {
  const lines = [...input];
  let typed = new Uint8Array();
  const calls = {
    0(call) {
      if (typed.length === 0) {
        const line = lines.length > 0 ? lines.shift() : more();
        if (line !== null) {
          typed = encoder.encode(`${line}\n`);
          write(1, typed);
        }
      }
      const part = typed.subarray(0, call.number(2));
      typed = typed.subarray(part.length);
      call.put(call.number(1), part);
      return part.length;
    },
    35(call) {
      const t = new DataView(call.bytes(call.number(0), 16).buffer);
      wait(Number(t.getBigInt64(0, true)) * 1000 + Number(t.getBigInt64(8, true)) / 1e6);
      return 0;
    },
    228(call) {
      const ms = call.number(0) === 0 ? clock.now() : clock.since();
      const at = new DataView(new ArrayBuffer(16));
      at.setBigInt64(0, BigInt(Math.floor(ms / 1000)), true);
      at.setBigInt64(8, BigInt(Math.floor((ms % 1000) * 1e6)), true);
      call.put(call.number(1), new Uint8Array(at.buffer));
      return 0;
    },
    318(call) {
      call.put(call.number(0), clock.chance(call.number(1)));
      return call.number(1);
    },
    1000(call) {
      const value = variables[call.text(call.number(0))];
      if (value === undefined) return -1;
      const bytes = encoder.encode(value);
      if (bytes.length <= call.number(2)) call.put(call.number(1), bytes);
      return bytes.length;
    },
    1003: localSeconds,
    1016: () => Number(colors),
    ...startingCalls({ start, again }),
  };
  return (n, call) => (Object.hasOwn(calls, n) ? calls[n](call) : -ERRORS.ENOSYS);
}

// The calls of the system that every program may make, whatever it declares:
// to wait, the time, random bytes, the time zone, and what an input of the
// interactive mode hands on to the next one.
const FOR_ALL = [35, 228, 318, 1003, 1012, 1013, 1014];

// Whether this engine can leave a function of a module where it waits, and go
// on with it later. Programs with threads need that.
const CAN_WAIT = typeof WebAssembly.Suspending === "function" && typeof WebAssembly.promising === "function";

// Whether the program has threads that can go on in turn here.
export const hasThreads = (module) => CAN_WAIT
  && WebAssembly.Module.imports(module).some(({ name }) => name === "change");

// Runs a compiled module and returns the number it stops with, or for a
// program with threads a promise of it.
//   args   what the program gets from args()
//   name   what the program is called, or where its file is
//   write  called with 1 (output) or 2 (errors) and the bytes to show
//   byLine  whether to write every line at once, for somebody who is
//          watching; it is faster to collect them
//   files  {read, write, append, exists, names}, each given a file's name. All
//          may fail with an exception.
//            read    gives bytes, or null when there is no such file
//            exists  gives 0 then, and otherwise a number that is another one
//                    after each change of the file
//            names   gives the names in a folder
//          A program gets only files in the folders that it declares. When
//          names can mean something else than their text says, because of
//          links or because there is more than one disk, there is also
//          within(folders, name): the name to use for the file, or null when
//          it is not in one of the folders.
//   input  for a web page: the lines that input() gets, one after the other
//   system  called with the number of what the program wants besides, and how
//          to read what it is given: see system.mjs
//   stacks  for a program with threads: called with how many megabytes the
//          stacks should have that are made from now on
export function run(module, options) {
  return open(module, options).code;
}

// The same for a program that may have windows. Returns
//   name     what the program is called, as it was given
//   code     the number that its own statements ended with
//   windows  whether it can be asked for its windows
//   size     how much memory it has, in bytes
//   answer   gives the windows as they are after what somebody did: a list of
//            events and a map, as in runtime/windows.os. The first time the
//            list is empty.
export function open(
  module,
  {
    args = [], name = "", write, byLine = false, files = inMemory(), input = [],
    system = pageSystem({ input, write }), stacks = () => {},
  },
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
        // "/" is all files, also on the other disks of Windows.
        if (!folders.includes("/")) {
          name = folders.length > 0 ? within(folders, name) : null;
          if (name === null) return NOT_ALLOWED;
        }
      }
      return todo(name);
    } catch (e) {
      return -(ERRORS[e?.code] ?? ERRORS.EIO);
    }
  };
  // Asks the system for something: `given` gives the arguments. 1000 is a
  // variable of the environment, and 0 reads: from 0 what somebody types.
  const ask = (n, given) => {
    if (n === 1007) {
      // The names in a folder, each with a 0 after it. Returns how many bytes
      // that is; there may be too little room for them.
      return withFile("files.read", given(0), given(1), (folder) => {
        const found = encoder.encode(files.names(folder).map((one) => `${one}\0`).join(""));
        if (found.length <= given(3)) view().set(found, given(2));
        return found.length;
      });
    }
    if (n === 1008) {
      // To write at the end of a file.
      return withFile("files.write", given(0), given(1), (file) => {
        files.append(file, bytes(given(2), given(3)));
        return 0;
      });
    }
    const may = everything || FOR_ALL.includes(n)
      || (n === 0 && given(0) === 0) || (n === 1000 && declares("env"));
    return may ? system(n, callWith(given)) : NOT_ALLOWED;
  };
  // The bytes of the file that the program asked the size of, and wants next.
  let loaded = null;
  // What the engine threw when its stack was full, until the program has asked
  // about the calls.
  let full = null;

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

  const osumium = {
    write(fd, ptr, len) {
      if (fd > 2) {
        // A file that the program has opened itself.
        for (let done = 0; done < len; ) {
          const n = ask(1, (i) => [fd, ptr + done, len - done][i]);
          if (n <= 0) return -1;
          done += n;
        }
      } else {
        try {
          write(fd, bytes(ptr, len));
        } catch (e) {
          if (e.code === "EPIPE" || !(e.code in ERRORS)) throw e;
          return -ERRORS[e.code];
        }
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
    file_exists: (p, n) => withFile("files.read", p, n, (name) => Number(files.exists(name))),
    // For errors (runtime/trace.os): 0 is where the functions that are
    // running have called each other, 4 bytes for each place, and 1 the table
    // that says which lines those are. Returns how many places or bytes.
    calls(what, ptr, room) {
      if (what === 1) {
        const [table] = WebAssembly.Module.customSections(module, "calls");
        if (table && table.byteLength <= room) view().set(new Uint8Array(table), ptr >>> 0);
        return table?.byteLength ?? 0;
      }
      // Whether errors may have colors, when they go to this file.
      if (what === 2) return Number(system(1016, callWith(() => ptr)) === 1);
      let places = placesIn((full ?? withCalls(() => new Error())).stack ?? "");
      // The last function that was called had no room to start.
      if (full) places.shift();
      full = null;
      places = places.slice(0, room);
      const there = new DataView(memory.buffer);
      places.forEach((place, i) => there.setUint32((ptr >>> 0) + 4 * i, place, true));
      return places.length;
    },
    system(n, at) {
      const given = (i) => Number(new DataView(memory.buffer).getBigInt64((at >>> 0) + 8 * i, true));
      const result = BigInt(ask(n, given));
      new DataView(memory.buffer).setBigInt64(at >>> 0, result, true);
      return 0;
    },
  };

  // Threads (runtime/python/modules/threads.os), by their numbers: what lets
  // each of those that wait go on.
  const waiting = new Map();
  const threads = hasThreads(module);
  let give = null;
  const goOn = (number) => {
    const resume = waiting.get(number);
    waiting.delete(number);
    if (resume) {
      resume(1);
    } else {
      // A new one. When it ends, it says who goes on.
      Promise.resolve().then(WebAssembly.promising(exports.thread)).then((next) => goOn(Number(next)), give);
    }
  };
  // Goes on with one thread, and leaves the other one waiting.
  osumium.change = () => 0;
  if (threads) {
    osumium.change = new WebAssembly.Suspending((number, from) => (number === -1
      ? 1
      : new Promise((resolve) => {
        waiting.set(from, resolve);
        goOn(number);
      })));
  }

  const instance = new WebAssembly.Instance(module, { osumium });
  const { exports } = instance;
  memory = exports.memory;
  if (byLine) exports.by_line();
  // Runs a part of the program, and returns the number it stops with, or null
  // when it does not stop there.
  const guard = (part) => {
    let next = part;
    for (let times = 0; ; times += 1) {
      try {
        withCalls(next);
        return null;
      } catch (e) {
        if (e instanceof Exit) return e.code;
        if ((e instanceof RangeError || e?.name === "InternalError") && times < 1000) {
          // The stack is full: the program says so, with the line it was at.
          // One that runs its tests goes on with the next test.
          full = e;
          next = () => exports.too_deep();
          continue;
        }
        if (!(e instanceof WebAssembly.RuntimeError)) throw e;
        const where = String(e.stack).split("\n").slice(1, 12).join("\n");
        write(2, encoder.encode(`error[crash]: ${e.message}\n${where}\n`));
        return 1;
      }
    }
  };

  if (threads) {
    // What ends one of them ends the program.
    const ended = new Promise((resolve, reject) => {
      give = reject;
      stacks(256);
      WebAssembly.promising(exports._start)().then(resolve, reject);
      stacks(16);
    });
    const code = ended.then(() => 0, (e) => guard(() => {
      throw e;
    }) ?? 0);
    return { name, code, windows: false, size: memory.buffer.byteLength };
  }

  let code = guard(() => exports._start());
  const windows = code === null && exports.windows?.() === 1n;
  return {
    name,
    code: code ?? 0,
    windows,
    get size() {
      return memory.buffer.byteLength;
    },
    answer(events) {
      const said = encoder.encode(JSON.stringify(events));
      let found = { ended: code, windows: [] };
      if (code !== null) return found;
      code = guard(() => {
        const at = exports.room(BigInt(said.length));
        view().set(said, Number(at));
        const answer = Number(exports.answer(at, BigInt(said.length)));
        const size = Number(new DataView(memory.buffer).getBigInt64(answer, true));
        found = JSON.parse(text(answer + 8, size));
      });
      if (code !== null) found = { ended: code, windows: [] };
      return found;
    },
  };
}
