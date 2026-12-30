// What programs ask the system for, with Node.js: the calls of Linux that the
// runtime uses, with the same numbers. An executable asks Linux itself. Most
// are only for programs written in C and Python (see `ask` in osumium.mjs).
//
// Each function gets `call`: number(i) is what the program gave as its i-th
// argument, bytes(ptr, n) and put(ptr, bytes) read and write its memory, and
// text(ptr) is a text that ends with a 0. They return a number, or throw: an
// error of Node.js becomes the number that Linux has for it.

import * as fs from "node:fs";
import * as path from "node:path";
import * as crypto from "node:crypto";
import * as os from "node:os";
import { isatty } from "node:tty";
import { ERRORS, localSeconds, startingCalls } from "./osumium.mjs";

const encoder = new TextEncoder();
const decoder = new TextDecoder();

function sleep(ms) {
  if (ms > 0) Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

// Whether a file is where one of the folders of a path should be.
function inTheWay(folder) {
  const found = fs.statSync(folder, { throwIfNoEntry: false });
  if (found) return !found.isDirectory();
  const above = path.dirname(folder);
  return above !== folder && inTheWay(above);
}

// Gives the name of a file to `todo`. When a file is in the way of a folder,
// Windows only says that nothing is there: this tells the two apart, as Linux
// does.
export function withPath(name, todo) {
  try {
    return todo(name);
  } catch (e) {
    if (e.code !== "ENOENT" || !inTheWay(path.dirname(name))) throw e;
    throw Object.assign(new Error("a file"), { code: "ENOTDIR" });
  }
}

// The names of the signals by the numbers that they have on Linux, which
// programs in Osumium use everywhere.
export const SIGNALS = Object.fromEntries(("HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 "
  + "PIPE ALRM TERM STKFLT CHLD CONT STOP TSTP TTIN TTOU URG XCPU XFSZ VTALRM PROF WINCH IO PWR SYS")
  .split(" ").map((name, i) => [i + 1, `SIG${name}`]));

// The variables of an environment, from texts like NAME=value.
function variables(texts) {
  const env = {};
  for (const text of texts) {
    env[text.slice(0, text.indexOf("="))] = text.slice(text.indexOf("=") + 1);
  }
  return env;
}

//   write    gets what the program writes (nothing: it goes to the screen)
//   start    runs a module, for call 1005
//   again    runs this program again, for call 1009
//   deeper   called when the osumium command needs a large stack from now on, for
//            call 1017
//   shell    runs a command of the shell, for calls 1004 and 1010
//   run      runs another program, for call 1020
//   lead     follows the links in a path, for call 1006
//   folder   where names of files without a folder are looked for
export function nodeSystem({
  write = null, start = null, again = null, deeper = null, shell = null, run = null,
  lead = null, folder = null,
} = {}) {
  // Where names of files without a folder are looked for. The program can
  // change it; a thread of Node.js cannot change that of the process.
  let here = path.resolve(folder ?? process.cwd());
  const place = (call, i) => {
    const name = call.text(call.number(i));
    if (name === "") throw Object.assign(new Error("no name"), { code: "ENOENT" });
    if (path.sep === "/") {
      // As it is: a/.. is not here when a is a link, or is not there.
      return name.startsWith("/") ? name : `${here === "/" ? "" : here}/${name}`;
    }
    // A / at the end asks for a folder.
    return path.resolve(here, name) + (/[/\\]$/.test(name) ? path.sep : "");
  };
  const opened = (name, how, mode) => withPath(name, (at) => fs.openSync(at, how, mode));
  // Programs in Osumium get paths with /, on Windows too.
  const slashes = (name) => name.replaceAll(path.sep, "/");
  // What the last command of the shell wrote.
  let written = new Uint8Array(0);
  // What the last program of call 1020 wrote: its output and its errors.
  let kept = [];
  const words = (call, at) => {
    const found = [];
    for (; ; at += 8) {
      const [name] = new BigInt64Array(call.bytes(at, 8).slice().buffer);
      if (name === 0n) return found;
      found.push(call.text(Number(name)));
    }
  };
  // What the inputs of the interactive mode hand on (runtime/slots.os).
  const slots = new Map();
  // The files that the program has open. The first three are always there.
  const open = new Map([0, 1, 2].map((fd) => [fd, { fd, at: null }]));
  const file = (n) => {
    const f = open.get(n);
    if (!f) throw Object.assign(new Error("not open"), { code: "EBADF" });
    return f;
  };
  // Writes to a file where the program is in it.
  const append = (f, data) => {
    const n = fs.writeSync(f.fd, data, 0, data.length, f.end ? null : f.at);
    if (f.at !== null) f.at = f.end ? fs.fstatSync(f.fd).size : f.at + n;
    return n;
  };
  // What is left of a file from there.
  const restOf = (f) => {
    const data = new Uint8Array(Math.max(fs.fstatSync(f.fd).size - f.at, 0));
    const n = data.length ? fs.readSync(f.fd, data, 0, data.length, f.at) : 0;
    f.at += n;
    return data.subarray(0, n);
  };
  // What stat() says, as Linux puts it in memory.
  const exactly = { bigint: true };
  const about = (s) => {
    const out = new DataView(new ArrayBuffer(144));
    const big = (at, n) => out.setBigInt64(at, BigInt.asIntN(64, n), true);
    big(0, s.dev);
    big(8, s.ino);
    big(16, s.nlink);
    out.setUint32(24, Number(s.mode), true);
    out.setUint32(28, Number(s.uid), true);
    out.setUint32(32, Number(s.gid), true);
    big(40, s.rdev);
    big(48, s.size);
    big(56, s.blksize ?? 4096n);
    big(64, s.blocks ?? (s.size + 511n) / 512n);
    for (const [at, ns] of [[72, s.atimeNs], [88, s.mtimeNs], [104, s.ctimeNs]]) {
      const rest = ((ns % 1000000000n) + 1000000000n) % 1000000000n;
      big(at, (ns - rest) / 1000000000n);
      big(at + 8, rest);
    }
    return new Uint8Array(out.buffer);
  };
  const time = (which) => {
    if (which === 0) return BigInt(Math.round((performance.timeOrigin + performance.now()) * 1000)) * 1000n;
    if (which === 2 || which === 3) return BigInt(process.cpuUsage().user + process.cpuUsage().system) * 1000n;
    return process.hrtime.bigint();
  };
  const pair = (ns) => {
    const out = new DataView(new ArrayBuffer(16));
    out.setBigInt64(0, ns / 1000000000n, true);
    out.setBigInt64(8, ns % 1000000000n, true);
    return new Uint8Array(out.buffer);
  };

  const calls = {
    // read
    0(call) {
      const f = file(call.number(0));
      const buffer = new Uint8Array(call.number(2));
      while (true) {
        try {
          const n = fs.readSync(f.fd, buffer, 0, buffer.length, f.at);
          if (f.at !== null) f.at += n;
          call.put(call.number(1), buffer.subarray(0, n));
          return n;
        } catch (e) {
          // Nobody has typed anything yet, or never will.
          if (e.code === "EOF") return 0;
          if (e.code !== "EAGAIN") throw e;
          sleep(10);
        }
      }
    },
    // write
    1(call) {
      const f = file(call.number(0));
      const data = call.bytes(call.number(1), call.number(2));
      if (f.fd <= 2 && write) {
        write(f.fd, data);
        return data.length;
      }
      return append(f, data);
    },
    // open
    2(call) {
      const flags = call.number(1);
      const c = fs.constants;
      let how = [c.O_RDONLY, c.O_WRONLY, c.O_RDWR][flags & 3];
      if (flags & 64) how |= c.O_CREAT;
      if (flags & 128) how |= c.O_EXCL;
      if (flags & 512) how |= c.O_TRUNC;
      if (flags & 1024) how |= c.O_APPEND;
      const name = place(call, 0);
      if (flags & 65536) {
        // Only a folder. Windows opens none; its names are read by its name.
        if (!withPath(name, (at) => fs.statSync(at)).isDirectory()) {
          throw Object.assign(new Error("no folder"), { code: "ENOTDIR" });
        }
        let n = 3;
        while (open.has(n)) n++;
        open.set(n, { fd: null, at: null, name });
        return n;
      }
      const fd = opened(name, how, call.number(2) || 0o666);
      const s = fs.fstatSync(fd);
      if (s.isDirectory() && (flags & 3) !== 0) {
        fs.closeSync(fd);
        throw Object.assign(new Error("a folder"), { code: "EISDIR" });
      }
      let n = 3;
      while (open.has(n)) n++;
      open.set(n, { fd, at: s.isFile() ? 0 : null, end: (flags & 1024) !== 0, name });
      return n;
    },
    // close
    3(call) {
      const n = call.number(0);
      const f = file(n);
      open.delete(n);
      if (f.fd !== null && f.fd > 2) fs.closeSync(f.fd);
      return 0;
    },
    // stat, fstat
    4(call) {
      call.put(call.number(1), about(fs.statSync(place(call, 0), exactly)));
      return 0;
    },
    5(call) {
      call.put(call.number(1), about(fs.fstatSync(file(call.number(0)).fd, exactly)));
      return 0;
    },
    // lstat: a link itself, not what it leads to
    6(call) {
      call.put(call.number(1), about(fs.lstatSync(place(call, 0), exactly)));
      return 0;
    },
    // lseek
    8(call) {
      const f = file(call.number(0));
      if (f.at === null) throw Object.assign(new Error("no place"), { code: "ESPIPE" });
      const from = [0, f.at, null][call.number(2)] ?? fs.fstatSync(f.fd).size;
      if (from + call.number(1) < 0) throw Object.assign(new Error("before the start"), { code: "EINVAL" });
      f.at = from + call.number(1);
      return f.at;
    },
    // ioctl: only whether it is a terminal, and how large that is
    16(call) {
      const { fd } = file(call.number(0));
      const { columns, rows } = fd === 2 ? process.stderr : process.stdout;
      const size = call.number(1) === 21523;
      if (!isatty(fd) || (size && !(columns && rows))) {
        throw Object.assign(new Error("no terminal"), { code: "ENOTTY" });
      }
      if (size) call.put(call.number(2), new Uint8Array(new Uint16Array([rows, columns, 0, 0]).buffer));
      return 0;
    },
    // access
    21(call) {
      fs.accessSync(place(call, 0), call.number(1));
      return 0;
    },
    // nanosleep
    35(call) {
      const t = new DataView(call.bytes(call.number(0), 16).buffer);
      sleep(Number(t.getBigInt64(0, true)) * 1000 + Number(t.getBigInt64(8, true)) / 1e6);
      return 0;
    },
    39: () => process.pid,
    // kill
    62(call) {
      const n = call.number(1);
      process.kill(call.number(0), n in SIGNALS && SIGNALS[n] in os.constants.signals ? SIGNALS[n] : n);
      return 0;
    },
    // uname: five names of 65 bytes each
    63(call) {
      const names = [os.type(), os.hostname(), os.release(), os.version(), os.machine()];
      const out = new Uint8Array(390);
      names.forEach((name, i) => out.set(encoder.encode(name).subarray(0, 64), 65 * i));
      call.put(call.number(0), out);
      return 0;
    },
    // fsync
    74(call) {
      fs.fsyncSync(file(call.number(0)).fd);
      return 0;
    },
    // ftruncate
    77(call) {
      fs.ftruncateSync(file(call.number(0)).fd, call.number(1));
      return 0;
    },
    // getcwd: how many bytes, with the 0
    79(call) {
      const name = encoder.encode(slashes(here) + "\0");
      if (name.length > call.number(1)) return -34;
      call.put(call.number(0), name);
      return name.length;
    },
    // chdir, rename, mkdir, rmdir, link, unlink, symlink, readlink, chmod
    80(call) {
      const name = place(call, 0);
      if (!fs.statSync(name).isDirectory()) throw Object.assign(new Error("no folder"), { code: "ENOTDIR" });
      here = path.sep === "/" ? fs.realpathSync(name) : path.resolve(name);
      return 0;
    },
    82(call) {
      fs.renameSync(place(call, 0), place(call, 1));
      return 0;
    },
    83(call) {
      fs.mkdirSync(place(call, 0), call.number(1));
      return 0;
    },
    84(call) {
      fs.rmdirSync(place(call, 0));
      return 0;
    },
    86(call) {
      fs.linkSync(place(call, 0), place(call, 1));
      return 0;
    },
    87(call) {
      fs.unlinkSync(place(call, 0));
      return 0;
    },
    88(call) {
      fs.symlinkSync(call.text(call.number(0)), place(call, 1));
      return 0;
    },
    89(call) {
      const name = encoder.encode(slashes(fs.readlinkSync(place(call, 0)))).subarray(0, call.number(2));
      call.put(call.number(1), name);
      return name.length;
    },
    90(call) {
      fs.chmodSync(place(call, 0), call.number(1));
      return 0;
    },
    // The numbers of the user and the group, and those with their rights.
    102: () => process.getuid?.() ?? 0,
    104: () => process.getgid?.() ?? 0,
    107: () => process.geteuid?.() ?? 0,
    108: () => process.getegid?.() ?? 0,
    110: () => process.ppid,
    // statfs
    137(call) {
      const s = fs.statfsSync(place(call, 0));
      const out = new BigInt64Array(15);
      out[0] = BigInt(s.type);
      out[1] = BigInt(s.bsize);
      out[2] = BigInt(s.blocks);
      out[3] = BigInt(s.bfree);
      out[4] = BigInt(s.bavail);
      out[5] = BigInt(s.files);
      out[6] = BigInt(s.ffree);
      out[8] = 255n;
      out[9] = BigInt(s.bsize);
      call.put(call.number(1), new Uint8Array(out.buffer));
      return 0;
    },
    // getdents64: the names in a folder that is open
    217(call) {
      const f = file(call.number(0));
      f.names ??= [".", ".."].concat(fs.readdirSync(f.name));
      const out = new Uint8Array(call.number(2));
      const view = new DataView(out.buffer);
      let n = 0;
      while (f.names.length > 0) {
        const name = encoder.encode(f.names[0] + "\0");
        const size = (19 + name.length + 7) & -8;
        if (n + size > out.length) break;
        let kind = 8;
        try {
          const s = fs.lstatSync(path.join(f.name, f.names[0]));
          kind = s.isDirectory() ? 4 : s.isSymbolicLink() ? 10 : s.isFile() ? 8 : 0;
        } catch {
          kind = 0;
        }
        view.setUint16(n + 16, size, true);
        out[n + 18] = kind;
        out.set(name, n + 19);
        n += size;
        f.names.shift();
      }
      call.put(call.number(1), out.subarray(0, n));
      return n;
    },
    // clock_gettime
    228(call) {
      call.put(call.number(1), pair(time(call.number(0))));
      return 0;
    },
    // utimensat: the times of a file, in seconds and nanoseconds
    280(call) {
      const t = new DataView(call.bytes(call.number(2), 32).slice().buffer);
      const at = (i) => Number(t.getBigInt64(i, true)) + Number(t.getBigInt64(i + 8, true)) / 1e9;
      const change = call.number(3) === 256 ? fs.lutimesSync : fs.utimesSync;
      change(place(call, 1), at(0), at(16));
      return 0;
    },
    // getrandom
    318(call) {
      call.put(call.number(0), crypto.randomBytes(call.number(1)));
      return call.number(1);
    },
    // These are not Linux's: the value of a variable of the environment, or
    // how many of them there are and what the i-th one is ("name=value");
    // and how many seconds the local time is ahead at a moment.
    1000(call) {
      const value = process.env[call.text(call.number(0))];
      if (value === undefined) return -1;
      const bytes = encoder.encode(value);
      if (bytes.length <= call.number(2)) call.put(call.number(1), bytes);
      return bytes.length;
    },
    1001: () => Object.keys(process.env).length,
    1002(call) {
      const name = Object.keys(process.env)[call.number(0)];
      const bytes = encoder.encode(`${name}=${process.env[name]}`);
      if (bytes.length <= call.number(2)) call.put(call.number(1), bytes);
      return bytes.length;
    },
    1003: localSeconds,
    // Runs a command of the shell that shares the screen and the keyboard with
    // the program, and gets these variables (their places in memory, and a 0).
    // Returns what wait() says about it. Without a command: whether there is a
    // shell.
    1004(call) {
      if (!shell) return -38;
      if (call.number(0) === 0) return 1;
      const env = variables(words(call, call.number(1)));
      const told = shell(call.text(call.number(0)), { cwd: here, env });
      return told ? told.signal || told.status << 8 : -1;
    },
    ...startingCalls({ start, again }),
    // Runs a command of the shell with what it gets to read. Puts the number
    // that it ends with, as the shell counts, and returns how many bytes it
    // wrote; call 1011 has them.
    1010(call) {
      if (!shell) return -38;
      const input = call.bytes(call.number(1), call.number(2));
      const told = shell(call.text(call.number(0)), { cwd: here, input });
      if (!told) return -2;
      const code = new DataView(new ArrayBuffer(8));
      code.setBigInt64(0, BigInt(told.signal ? 128 + told.signal : told.status), true);
      call.put(call.number(3), new Uint8Array(code.buffer));
      written = told.output;
      return written.length;
    },
    1011(call) {
      call.put(call.number(0), written);
      return 0;
    },
    // Runs another program from its start to its end, as
    // runtime/python/modules/processes.os asks: at the address are its
    // words, its variables, its folder, what it gets to read and how much that
    // is, the ways of its input, its output and its errors, whether it is a
    // line for the shell of Windows, and how long it may take. After them come
    // the results: what wait() says about it, how much it wrote, and whether
    // the time was over. Call 1021 has what it wrote.
    1020(call) {
      if (!run) return -38;
      const at = call.number(0);
      const asked = [...new BigInt64Array(call.bytes(at, 80).slice().buffer)].map(Number);
      const ways = asked.slice(5, 8);
      let input = call.bytes(asked[3], asked[4]).slice();
      // This program knows where it is in its files, the system does not. So
      // the other one gets what comes from there, and what it writes is put
      // there afterwards.
      const files = ways.map((way, i) => {
        if (way < 3) return null;
        const f = file(way - 3);
        ways[i] = f.at === null ? 3 + f.fd : 1;
        return f.at === null ? null : f;
      });
      if (files[0]) input = restOf(files[0]);
      if (files[2] && files[2] === files[1]) {
        ways[2] = -1;
        files[2] = null;
      }
      const told = run(words(call, asked[0]), {
        cwd: asked[2] ? path.resolve(here, call.text(asked[2])) : here,
        env: variables(words(call, asked[1])), input, ways,
        shell: asked[8] === 1, timeout: asked[9],
      });
      if (told.error) return -(ERRORS[told.error] ?? 5);
      kept = told.kept.map((data, i) => {
        const f = files[i + 1];
        if (!f) return data;
        for (let done = 0; done < data.length;) done += append(f, data.subarray(done));
        return new Uint8Array(0);
      });
      const status = told.signal || told.status * 256;
      const results = [status, kept[0].length, kept[1].length, told.late ? 1 : 0];
      call.put(at + 80, new Uint8Array(new BigInt64Array(results.map(BigInt)).buffer));
      return 0;
    },
    1021(call) {
      call.put(call.number(1), kept[call.number(0)]);
      return 0;
    },
    // The slots of runtime/slots.os: puts bytes in one, tells how many there
    // are in one, copies them, and swaps two.
    1012(call) {
      slots.set(call.number(0), call.bytes(call.number(1), call.number(2)).slice());
      return 0;
    },
    1013: (call) => slots.get(call.number(0))?.length ?? 0,
    1014(call) {
      const bytes = slots.get(call.number(0));
      if (bytes) call.put(call.number(1), bytes);
      return 0;
    },
    1015(call) {
      const [a, b] = [call.number(0), call.number(1)];
      const had = slots.get(a);
      slots.set(a, slots.get(b) ?? new Uint8Array(0));
      slots.set(b, had ?? new Uint8Array(0));
      return 0;
    },
    // Whether what goes to a file (1 or 2) may have colors: it goes to a
    // terminal, and the environment does not say no. FORCE_COLOR=1 always says
    // yes.
    1016(call) {
      const { FORCE_COLOR: forced, NO_COLOR: none, TERM: kind } = process.env;
      if (forced) return forced === "0" ? 0 : 1;
      const n = call.number(0);
      if (none || kind === "dumb" || !isatty(n)) return 0;
      // Asked for this, Node.js also gets the terminals of Windows ready. In a
      // thread of its own it does not know.
      return (n === 1 ? process.stdout : process.stderr).hasColors?.() ?? true ? 1 : 0;
    },
    1017() {
      deeper?.();
      return 0;
    },
    // Which system this is: 1 Windows, 2 macOS.
    1019: () => ({ win32: 1, darwin: 2 })[process.platform] ?? 0,
    // How many threads can work side by side.
    1018: () => os.availableParallelism(),
    // Where a folder leads, for the question whether a program may run.
    1006(call) {
      if (!lead) return -38;
      const bytes = encoder.encode(slashes(lead(call.text(call.number(0)))));
      if (bytes.length <= call.number(2)) call.put(call.number(1), bytes);
      return bytes.length;
    },
  };
  return (n, call) => {
    const f = calls[n];
    if (!f) return -38;
    try {
      return f(call);
    } catch (e) {
      if (e?.code in ERRORS) return -ERRORS[e.code];
      throw e;
    }
  };
}
