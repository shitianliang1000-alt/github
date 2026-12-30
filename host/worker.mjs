// Runs programs for a web page or an editor, away from them, so that they never
// wait: in a web worker, or in a thread of Node.js. Every message asks for one
// thing. The answers to it are {text} for what is printed meanwhile, and then
// one that says what it came to:
//
//   {build: name, program, files, folder, command, runtime, reader}
//     compiles a program. Answers {needs}, what it declares that it uses, as
//     [use, folder]; or {done} with a number when it has a mistake.
//       program   its text
//       files     what else is there: the texts or bytes of files, by name; or
//       folder    where the program is on this computer (only with Node.js)
//       command   the osumium command as a module, and `runtime` the files that it
//                 needs, by name
//       reader    the language of messages, where the program has none itself
//   {start: true, colors}
//     runs that program. Answers {opened} with its windows, {asks} when it
//     wants a line that somebody types, or {done} with the number that it ends
//     with. Errors have colors if `colors` says so, as in a terminal.
//   {line}
//     the line. Answers like {start}.
//   {events}
//     says what somebody did in the windows. Answers {windows}. Both this and
//     {opened} have what runtime/windows.os tells.
//   {run: arguments, files, folder, command, runtime, reader, colors}
//     runs the osumium command itself, and the programs that it starts. Answers
//     {done}.
//
// {wrote} in an answer has the files that were written since the last one, for
// a program that does not use a folder, and {missing} the names of those that it
// wanted to read and that are not there. {failed} says that something went wrong
// in here.

import { noting, runCommand as command } from "./command.mjs";
import { CLOCK, inMemory, notes, open, pageSystem } from "./osumium.mjs";

const MADE = "program.wasm";

// A line that nobody has typed yet.
class NotYet extends Error {}

// Gives the answers that were given before, and then new ones.
function remembering() {
  const given = [];
  let next = 0;
  return {
    again() {
      next = 0;
    },
    about: (ask) => (...question) => {
      if (next === given.length) given.push(ask(...question));
      next += 1;
      return given[next - 1];
    },
  };
}

// Waits, where nothing else has to go on. A web page without special headers
// has no SharedArrayBuffer to wait for, but the memory of a module is one.
function pause(ms) {
  try {
    const { buffer } = new WebAssembly.Memory({ initial: 1, maximum: 1, shared: true });
    Atomics.wait(new Int32Array(buffer), 0, 0, ms);
  } catch {
    const end = performance.now() + ms;
    while (performance.now() < end) {
      // This browser cannot do it otherwise.
    }
  }
}

// Answers the messages of `port`. A thread of Node.js can do more than a web
// worker, with these functions in `node`:
//   disk(folder)            the files of a folder, for `open`
//   system({write, folder})  what programs ask the system for
//   sources(files)          files in memory, and those of the disk
//   told(needs, folder)     what a program declares, with whole paths
//   next()                  waits for the next message, and returns it
export function serve(port, node = null) {
  const decoder = new TextDecoder();
  const print = (bytes) => port.postMessage({ text: decoder.decode(bytes, { stream: true }) });
  let wrote = {};
  let missing = [];
  // The program at hand, and what `open` returned for it.
  let made = null;
  let program = null;

  // The system for a program. In a folder of this computer it is the real one,
  // but for what somebody types here and sees here.
  function systemFor(folder, options) {
    const page = pageSystem(options);
    if (!folder) return page;
    const all = node.system({ write: options.write, folder });
    return (n, call) => ([0, 35, 1016].includes(n) ? page : all)(n, call);
  }

  // The files of a program. What it writes in memory goes into the answer, and
  // so does what it cannot find there.
  function filesOf(folder, files) {
    if (folder) return node.disk(folder);
    const all = noting({ ...files }, wrote);
    return {
      ...all,
      read(name) {
        const data = all.read(name);
        if (data === null) missing.push(name);
        return data;
      },
    };
  }

  // Runs the osumium command. What it starts runs here too, in its place.
  function runCommand(args, contents, { folder, files = {}, command: module, reader, colors = false }) {
    const write = (_, bytes) => print(bytes);
    return command(module, args, {
      files: node ? node.sources(contents) : inMemory(contents), language: reader, colors, write,
      start: (bytes, name, given) => open(new WebAssembly.Module(bytes), {
        name, args: given, write, byLine: true, files: filesOf(folder, files),
        system: systemFor(folder, { write, wait: pause, colors, more: typed }),
      }).code,
    });
  }

  // The next line that somebody types. A thread waits for it. A web worker gets
  // no message before it has answered this one, so there the program stops, and
  // starts over when the line is there; `null` says that it cannot any more.
  function typed() {
    if (node) {
      port.postMessage({ asks: true });
      return node.next().line;
    }
    if (program || !made) return null;
    throw new NotYet();
  }

  function build(data) {
    const { build: name, program: text, files = {}, folder = null, runtime } = data;
    const contents = { ...runtime, ...files, [name]: text };
    const code = runCommand(["build", name, MADE], contents, data);
    if (code !== 0) return { done: code };
    const module = new WebAssembly.Module(contents[MADE]);
    made = {
      module, name, folder, files: { ...files, [name]: text }, lines: [], printed: 0,
      memory: remembering(),
    };
    const { needs } = notes(module);
    return { needs: folder ? node.told(needs, folder) : needs };
  }

  // Runs the program from its beginning, with the lines that were typed. One
  // that starts over finds the same time and the same chance numbers as before,
  // and what it had printed already is not shown again.
  function start({ colors = made.colors }) {
    const { module, name, folder, files, lines, memory } = made;
    made.colors = colors;
    let past = made.printed;
    made.printed = 0;
    memory.again();
    wrote = {};
    missing = [];
    const write = (_, bytes) => {
      made.printed += bytes.length;
      const known = Math.min(past, bytes.length);
      past -= known;
      if (known < bytes.length) print(bytes.subarray(known));
    };
    const clock = Object.fromEntries(Object.entries(CLOCK).map(([key, ask]) => [key, memory.about(ask)]));
    const wait = (ms) => {
      if (past === 0) pause(ms);
    };
    program = null;
    try {
      program = open(module, {
        name, write, byLine: true,
        files: filesOf(folder, files),
        system: systemFor(folder, { input: lines, more: typed, write, clock, wait, colors }),
      });
    } catch (e) {
      if (e instanceof NotYet) return { asks: true };
      throw e;
    }
    return program.windows ? { opened: program.answer([]) } : { done: program.code };
  }

  const todo = {
    build,
    start,
    line({ line }) {
      made.lines.push(line);
      return start({});
    },
    events: ({ events }) => ({ windows: program.answer(events) }),
    run(data) {
      const { run: args, files, runtime } = data;
      made = null;
      const contents = { ...runtime, ...files };
      const done = runCommand(args, contents, data);
      for (const [name, data_] of Object.entries(contents)) {
        if (files?.[name] !== data_ && runtime[name] !== data_) wrote[name] = data_;
      }
      return { done };
    },
  };

  port.onmessage = ({ data }) => {
    let answer;
    try {
      answer = todo[Object.keys(todo).find((name) => data[name] !== undefined)](data);
    } catch (e) {
      answer = { failed: String(e.stack ?? e) };
    }
    if (Object.keys(wrote).length > 0) answer.wrote = wrote;
    if (missing.length > 0) answer.missing = missing;
    wrote = {};
    missing = [];
    port.postMessage(answer);
  };
}
