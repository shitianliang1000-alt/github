// The osumium command inside a web page or a program for Node.js. It is given the
// text of a program and runs it, tests it, explains it or translates it, all
// in memory.
//
//   import { osumiumCommand } from "./command.mjs";
//   const osumium = osumiumCommand(module, runtime);
//   const { code, output, files } =
//     osumium(["hello.os"], { files: { "hello.os": "print(0.1 + 0.2)" } });
//
// `module` is the command as a WebAssembly.Module, and `runtime` has the files
// that it puts into programs, by name. web/build.mjs makes both: osumium.wasm and
// runtime.json in web/dist/.

import { inMemory, open, pageSystem } from "./osumium.mjs";

// Files in memory, as in osumium.mjs. What is written there is in `wrote` too.
export function noting(contents, wrote) {
  const files = inMemory(contents);
  const noted = (todo) => (name, data) => {
    todo(name, data);
    wrote[name] = files.read(name);
  };
  return { ...files, write: noted(files.write), append: noted(files.append) };
}

// Runs the command and returns the number that it ends with.
//   files     what it reads and writes: its runtime, and programs
//   start     runs a program that it has compiled, given its bytes, its name
//             and its arguments, and returns the number that it ends with
//   language  that of messages, where the program has none itself
export function runCommand(module, args, { files, start, language, colors = false, write }) {
  const again = (given) => open(module, { ...world, args: given }).code;
  const world = {
    // By its name the command knows that it is a module, and makes such.
    name: "osumium.wasm", write, byLine: true, files,
    system: pageSystem({ variables: { LC_ALL: language }, colors, start, again }),
  };
  return again(["--runtime", "runtime", ...args]);
}

// What it returns is called with what stands after `osumium` on a command line,
// and with any of these:
//   files     the files in its folder, by name: texts, or bytes
//   input     the lines that input() gets, one after the other
//   language  that of messages, where the program has none itself
//   colors    whether what it shows has colors, as in a terminal
//   write     called with 1 (output) or 2 (errors) and bytes, for each line at
//             once
// It returns the number that the command ends with as `code`, all that it
// showed as `output`, and in `files` those that were written, as bytes.
export function osumiumCommand(module, runtime) {
  return (args, { files = {}, input = [], language = "en", colors = false, write = () => {} } = {}) => {
    const decoder = new TextDecoder();
    const wrote = {};
    let output = "";
    const show = (fd, bytes) => {
      output += decoder.decode(bytes, { stream: true });
      write(fd, bytes);
    };
    const folder = { ...files };
    const code = runCommand(module, args, {
      files: noting({ ...runtime, ...files }, wrote), language, colors, write: show,
      start: (bytes, name, given) => open(new WebAssembly.Module(bytes), {
        name, args: given, write: show, byLine: true, files: noting(folder, wrote),
        system: pageSystem({ input, write: show, colors }),
      }).code,
    });
    return { code, output, files: wrote };
  };
}
