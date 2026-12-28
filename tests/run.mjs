#!/usr/bin/env node
// Runs the tests that say what Lang means, with any version of Lang.
//
//   node tests/run.mjs build/lang.wasm                programs that this
//                                                     lang command makes
//                                                     modules of
//   node tests/run.mjs --native build/lang            the same as executables,
//                                                     with the lang command
//                                                     (Linux on x86-64)
//   node tests/run.mjs --with "target/release/lang --allow"
//                                                     any command that runs a
//                                                     program
//
// After that, names of tests to run only those: core, names, arguments …
// "--collect 7" takes back what a program no longer needs at every seventh
// thing that it makes (runtime/heap.lang), or in a module at the next end of
// a loop's round. With --native, "--width 0" or "--width 1" runs the programs
// as on a processor that works on only 2 or 4 numbers at once, and --threads
// gives work with matrices to several threads whenever it can be divided.
//
// tests/core has whole programs, each with what it prints in a .out file.
// tests/cases has many small programs in one file per topic:
//
//   === what this program shows
//   print(1 + 1)
//   ---
//   2
//
// What stands after --- is what the program prints. An error is written as
// its message, without hints, and the line of the program it is at. A line
// "+++ name.lang" starts one more file, for the program to import. ⟨200b⟩ is
// the character with this number (tests/characters.mjs).
//
// tests/calls has expressions and their results, one per line:
//
//   len("abc") → 3
//
// Each is run twice, by itself and inside a function: the compiler makes
// faster code for what may run many times.
//
// A file that starts with "# compiled only" is about something that only
// compiled programs have so far: --with leaves it out. One that starts with
// "# not compiled yet" is about something that only a version run with --with
// can do so far: of it only the first test is compiled, to see that the mark
// is still right.
//
// The examples in docs/spec.*.md and docs/matrices.*.md are tests too: a
// program in a block marked lang, and what it prints in the next block, marked
// text. "lang not-compiled-yet" marks one that the compiler cannot do so far.
// As soon as it can, the test asks for the mark to go. "lang compiled-only"
// marks one that only compiled programs can do so far.
//
// With --write, results that are missing are filled in from this version of
// Lang, to be read through before they are kept.

import { execFile, execFileSync, spawn } from "node:child_process";
import {
  cpSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync,
} from "node:fs";

import { availableParallelism, tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { characters, visible } from "./characters.mjs";
import {
  isMainThread, parentPort, Worker, workerData,
} from "node:worker_threads";
import { inMemory, run } from "../host/lang.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = dirname(here);
const ERROR = /^(error|エラー)(\[|:)/;

// ------------------------------------------------------------ the tests

// A test is {name, line, files: {name: text}, want}; main.lang is the
// program. want is null when the file does not say yet.
function readCases(file) {
  const tests = [];
  let test = null;
  let part = null;
  readFileSync(file, "utf8").split("\n").map(characters).forEach((line, i) => {
    if (line.startsWith("=== ")) {
      test = { name: line.slice(4), line: i + 1, files: {}, want: null };
      tests.push(test);
      part = "main.lang";
      test.files[part] = "";
    } else if (test && line.startsWith("+++ ")) {
      part = line.slice(4);
      test.files[part] = "";
    } else if (test && line === "---") {
      part = null;
      test.want = "";
    } else if (test && part) {
      test.files[part] += `${line}\n`;
    } else if (test) {
      test.want += `${line}\n`;
    }
  });
  for (const t of tests) {
    // The end of the file is no empty line of the last test.
    if (t.want !== null) t.want = t.want.replace(/\n+$/, "\n");
    for (const f in t.files) t.files[f] = t.files[f].replace(/\n+$/, "\n");
  }
  return tests;
}

function readCalls(file) {
  const tests = [];
  readFileSync(file, "utf8").split("\n").forEach((line, i) => {
    if (line === "" || line.startsWith("#")) return;
    const at = line.lastIndexOf(" → ");
    const code = at < 0 ? line : line.slice(0, at);
    tests.push({
      name: code,
      line: i + 1,
      files: { "main.lang": `print(${code})\n` },
      inside: { files: { "main.lang": `print((fn() { return ${code} })())\n` } },
      want: at < 0 ? null : `${line.slice(at + 3)}\n`,
    });
  });
  return tests;
}

function readDocument(file) {
  const text = readFileSync(file, "utf8");
  const examples = text.matchAll(/^```lang(| not-compiled-yet| compiled-only)\n(.*?)^```\n\n```text\n(.*?)^```$/gms);
  return [...examples].map(({ index, 1: mark, 2: program, 3: output }) => ({
    name: program.split("\n")[0],
    line: text.slice(0, index).split("\n").length,
    files: { "main.lang": program },
    want: output.replace(/^ {2}--> .*:(\d+)$/gm, "  line $1"),
    notYet: mark === " not-compiled-yet",
    compiledOnly: mark === " compiled-only",
  }));
}

function readCore() {
  const dir = join(here, "core");
  return readdirSync(dir).filter((f) => f.endsWith(".lang")).sort().map((f) => ({
    name: f,
    line: 1,
    files: { "main.lang": readFileSync(join(dir, f), "utf8") },
    want: readFileSync(join(dir, f.replace(/lang$/, "out")), "utf8"),
  }));
}

// All tests, as [{topic, file, tests}].
function readAll(only) {
  const topics = [{ topic: "core", file: null, tests: readCore() }];
  for (const [folder, read] of [["cases", readCases], ["calls", readCalls]]) {
    for (const f of readdirSync(join(here, folder)).sort()) {
      const file = join(here, folder, f);
      const [mark] = readFileSync(file, "utf8").split("\n", 1);
      topics.push({
        topic: basename(f, ".txt"),
        folder,
        file,
        tests: read(file),
        compiledOnly: mark === "# compiled only",
        notYet: mark === "# not compiled yet",
      });
    }
  }
  for (const topic of ["spec.en", "spec.ja", "matrices.en", "matrices.ja"]) {
    const file = join(root, "docs", `${topic}.md`);
    const compiledOnly = topic.startsWith("matrices");
    topics.push({ topic, folder: "docs", file, tests: readDocument(file), compiledOnly });
  }
  if (only.length === 0) return topics;
  for (const name of only) {
    if (!topics.some((t) => t.topic === name)) {
      throw new Error(`there is no test called ${name}`);
    }
  }
  return topics.filter((t) => only.includes(t.topic));
}

// ------------------------------------------------------------ running them

// What a program printed, in the form that the tests use: of an error only
// the first line and the line of the program. The files of the program are
// in a folder of their own, so their names are enough.
function shown(out, err, code) {
  let text = out.replaceAll("\r\n", "\n");
  const lines = err.split("\n");
  lines.forEach((line, i) => {
    if (!ERROR.test(line)) return;
    // How deep calls may go depends on the machine.
    text += `${line.trim().replace(/ \(\d+ levels\)$/, "")}\n`;
    let next = i + 1;
    // The two sides of an expect that failed belong to the message.
    while (/^ {4}(left|right|左|右): /.test(lines[next])) {
      text += `${lines[next]}\n`;
      next += 1;
    }
    const at = /^\s*--> (?:.*[/\\])?([^/\\]*?):(\d+)(?::\d+)?$/.exec(lines[next]);
    if (at) {
      const file = at[1] === "main.lang" ? "" : ` of ${at[1]}`;
      text += `  line ${at[2]}${file}\n`;
    }
  });
  if (code > 1) text += `stops with ${code}\n`;
  return text;
}

const decoder = new TextDecoder();
// What to tell the command so that it makes a module.
const BUILD = ["build", "main.lang", "main.wasm", "--runtime", "runtime"];
const compilers = new Map();
const runtimes = new Map();

// The files of the runtime, for a compiler that has its files in memory.
function runtimeFiles(folder) {
  if (!runtimes.has(folder)) {
    const names = readdirSync(folder).filter((name) => name.endsWith(".lang"));
    runtimes.set(folder, Object.fromEntries(names.map((name) =>
      [`runtime/${name}`, readFileSync(join(folder, name))])));
  }
  return runtimes.get(folder);
}

// Compiles and runs a program, all in memory.
function compileAndRun({ compiler: compilerFile, runtime }, sources) {
  if (!compilers.has(compilerFile)) {
    compilers.set(compilerFile, new WebAssembly.Module(readFileSync(compilerFile)));
  }
  const collect = () => {
    const texts = { 1: "", 2: "" };
    const write = (fd, data) => {
      texts[fd] += decoder.decode(data);
    };
    return { texts, write };
  };
  const files = inMemory({ ...runtimeFiles(runtime), ...sources });
  const compiling = collect();
  const failed = run(compilers.get(compilerFile), { args: BUILD, write: compiling.write, files });
  if (failed) return shown("", compiling.texts[1] + compiling.texts[2], failed);
  const program = new WebAssembly.Module(files.contents["main.wasm"]);
  const running = collect();
  const code = run(program, { write: running.write, files: inMemory({ ...sources }) });
  return shown(running.texts[1], running.texts[2], code);
}

// Runs commands in a folder with the files of a test, one after the other,
// up to the first that fails. The last one is the program; the compiler
// before it prints nothing but messages.
async function runCommands(commands, { files }) {
  const work = mkdtempSync(join(tmpdir(), "lang-test-"));
  for (const [name, text] of Object.entries(files)) {
    writeFileSync(join(work, name), text);
  }
  const env = { ...process.env, LANG: "C", LC_ALL: "C", NO_COLOR: "1" };
  delete env.LANG_MESSAGES;
  let text = "";
  for (const [i, [command, ...args]] of commands.entries()) {
    const { e, out, err } = await new Promise((done) => {
      const program = command.startsWith("./") ? join(work, command) : command;
      const child = execFile(program, args, { cwd: work, env }, (e, out, err) => done({ e, out, err }));
      // Nobody types anything.
      child.stdin.on("error", () => {});
      child.stdin.end();
    });
    if (e && typeof e.code !== "number") throw e;
    const last = i === commands.length - 1;
    text += shown(last ? out : "", last ? err : out + err, e ? e.code : 0);
    if (e) break;

  }
  rmSync(work, { recursive: true });
  return text;
}

// Expressions that should not fail can run in one program, which is quicker.
// If one fails, they are run one by one, like the others.
function together(tests) {
  const good = tests.filter((t) => t.want !== null && !ERROR.test(t.want));
  if (good.length < 2) return [];
  const all = good.flatMap((t) => [t, t.inside]);
  return [{
    files: { "main.lang": all.map((t) => t.files["main.lang"]).join("") },
    set got(text) {
      const lines = text.split("\n");
      if (lines.length !== all.length + 1) return;
      all.forEach((t, i) => {
        t.got = `${lines[i]}\n`;
      });
    },
  }];
}

// A copy of the runtime with other numbers in it: [[file, name, value], …].
function runtimeWith(changes) {
  const copy = mkdtempSync(join(tmpdir(), "lang-runtime-"));
  cpSync(join(root, "runtime"), copy, { recursive: true });
  for (const [name, constant, value] of changes) {
    const file = join(copy, name);
    const text = readFileSync(file, "utf8");
    const line = new RegExp(`^let ${constant} = \\d+$`, "m");
    if (!line.test(text)) throw new Error(`${name} has no ${constant}`);
    writeFileSync(file, text.replace(line, `let ${constant} = ${value}`));
  }
  return copy;
}

// Runs every test and puts what it printed in its got.
async function runAll(tests, options) {
  let next = 0;
  const many = Math.min(availableParallelism(), 8);
  if (options.command || options.native) {
    // The command runs from another folder, so its files need full names.
    const full = (part) => (/[/\\]/.test(part) ? resolve(part) : part);
    const commands = options.native
      ? [[full(options.native), "build", "main.lang", "main", "--runtime", options.runtime], ["./main"]]
      : [[...options.command.split(" ").map(full), "main.lang"]];
    await Promise.all(Array.from({ length: many }, async () => {
      while (next < tests.length) {
        const test = tests[next++];
        test.got = await runCommands(commands, test);
      }
    }));
    return;
  }
  await Promise.all(Array.from({ length: many }, () => new Promise((done, fail) => {
    const worker = new Worker(new URL(import.meta.url), {
      workerData: { compiler: resolve(options.compiler), runtime: options.runtime },
      resourceLimits: { stackSizeMb: 256 },
    });
    const give = () => {
      if (next < tests.length) {
        const i = next++;
        worker.postMessage([i, tests[i].files]);
      } else {
        worker.postMessage(null);
      }
    };
    worker.on("message", ([i, got]) => {
      tests[i].got = got;
      give();
    });
    worker.on("error", fail);
    worker.on("exit", done);
    give();
  })));
}

// ------------------------------------------------------------ line by line

const LINES = "print(1)\nprint(2)\nn = 0\nwhile WATCHED { n += 1 }\n";

// Somebody who is watching sees every line at once, also when the program
// goes on for long after it. For others the lines are collected. Returns
// what is wrong, or nothing.
async function checkLines(options) {
  if (options.compiler) {
    const written = (byLine) => {
      const files = inMemory({ ...runtimeFiles(options.runtime), "main.lang": LINES.replace("WATCHED", "false") });
      const command = new WebAssembly.Module(readFileSync(options.compiler));
      run(command, { args: BUILD, write() {}, files });
      const pieces = [];
      const write = (_, data) => pieces.push(decoder.decode(data));
      run(new WebAssembly.Module(files.contents["main.wasm"]), { byLine, write });
      return JSON.stringify(pieces);
    };
    const got = `${written(true)} ${written(false)}`;
    return got === '["1\\n","2\\n"] ["1\\n2\\n"]' ? "" : got;
  }
  // `script` gives the program a terminal.
  const work = mkdtempSync(join(tmpdir(), "lang-test-"));
  const program = join(work, "main");
  writeFileSync(`${program}.lang`, LINES.replace("WATCHED", "true"));
  execFileSync(resolve(options.native), ["build", `${program}.lang`, program, "--runtime", options.runtime]);
  const terminal = spawn("script", ["-qec", program, "/dev/null"], { stdio: ["ignore", "pipe", "ignore"] });
  const got = await new Promise((done, fail) => {
    let text = "";
    terminal.on("error", fail);
    terminal.stdout.on("data", (data) => {
      text += data;
      if (text.includes("2")) done(text);
    });
    setTimeout(() => done(text), 10000).unref();
  });
  terminal.kill();
  rmSync(work, { recursive: true });
  return got.replaceAll("\r", "") === "1\n2\n" ? "" : JSON.stringify(got);
}

// ------------------------------------------------------------ the results

function fillIn({ folder, file, tests }) {
  const lines = readFileSync(file, "utf8").replace(/\n+$/, "").split("\n");
  // From the end, so that the places of the others stay.
  tests.forEach((test, i) => {
    test.end = i + 1 < tests.length ? tests[i + 1].line - 1 : lines.length;
  });
  for (const test of [...tests].reverse()) {
    if (test.want !== null) continue;
    if (folder === "calls") {
      lines[test.line - 1] += ` → ${test.got.trimEnd().replaceAll("\n", " / ")}`;
    } else {
      lines.splice(test.end, 0, "---", ...visible(test.got.replace(/\n$/, "")).split("\n"));
    }
  }
  writeFileSync(file, `${lines.join("\n")}\n`);
}

async function main() {
  const args = process.argv.slice(2);
  const options = {};
  const changes = [];
  const only = [];
  while (args.length > 0) {
    const arg = args.shift();
    if (arg === "--with") options.command = args.shift();
    else if (arg === "--native") options.native = args.shift();
    else if (arg === "--width") changes.push(["linux.lang", "MOST_WIDTH", args.shift()]);
    else if (arg === "--collect") {
      const often = /^\d+$/.test(args[0] ?? "") ? args.shift() : "7";
      changes.push(["core.lang", "ALWAYS", often], ["linux.lang", "TO_DO_SIZE", "256"]);
      // The same for modules, whose map is small at first.
      changes.push(["heap.lang", "TO_DO_SIZE", "256"], ["heap.lang", "FIRST_COVERED", "65536"]);
    }
    else if (arg === "--threads") changes.push(["matrix.lang", "WORTH", 1], ["matrix.lang", "LONG", 1]);
    else if (arg === "--write") options.write = true;
    else if (arg.endsWith(".wasm")) options.compiler = arg;
    else only.push(arg);
  }
  if (!options.command && !options.native && !options.compiler) {
    console.error('usage: node tests/run.mjs lang.wasm [topic …]\n'
      + '       node tests/run.mjs --native lang [topic …]\n'
      + '       node tests/run.mjs --with "command" [topic …]');
    process.exit(2);
  }
  options.runtime = changes.length > 0 ? runtimeWith(changes) : join(root, "runtime");
  const topics = readAll(only).filter((t) => !(options.command && t.compiledOnly));
  if (options.command) {
    for (const t of topics) t.tests = t.tests.filter((test) => !test.compiledOnly);
  }
  for (const topic of topics) {
    if (topic.notYet && !options.command && !options.write) {
      topic.tests = topic.tests.slice(0, 1);
      topic.tests[0].notYet = true;
    }
  }
  await runAll(topics.flatMap((t) => (t.folder === "calls" ? together(t.tests) : [])), options);
  const all = topics.flatMap((t) => t.tests.flatMap((test) => (test.inside ? [test, test.inside] : [test])));
  await runAll(all.filter((test) => test.got === undefined), options);
  let failed = 0;
  for (const topic of topics) {
    let bad = 0;
    for (const test of topic.tests) {
      if (topic.folder === "calls") {
        // An error takes one line here, and the line of the program is always 1.
        const inLine = (got) => got.trimEnd().replace(/\n {2}line 1$/, "").replaceAll("\n", " / ");
        const inside = inLine(test.inside.got);
        test.got = `${inLine(test.got)}\n`;
        if (test.got !== `${inside}\n`) test.got += `in a function: ${inside}\n`;
      }

      if (test.want === null && options.write) continue;
      const waits = test.notYet === true && !options.command;
      if ((test.got === test.want) !== waits) continue;
      bad += 1;
      const at = topic.file ? `${topic.file.slice(root.length + 1)}:${test.line}` : `tests/core/${test.name}`;
      if (waits) {
        console.log(`FAIL  ${at}  works when compiled now: take the mark "not compiled yet" away`);
        continue;
      }
      console.log(`FAIL  ${at}  ${test.name}`);
      console.log(`  should be: ${JSON.stringify(test.want)}`);
      console.log(`  but is:    ${JSON.stringify(test.got)}`);
    }
    if (options.write && topic.file && topic.folder !== "docs") fillIn(topic);
    const right = `${topic.tests.length - bad} of ${topic.tests.length}`;
    const waiting = topic.notYet && !options.command && !bad;
    console.log(`${bad ? "FAIL" : "ok  "}  ${topic.topic}: ${waiting ? "not compiled yet" : right}`);
    failed += bad;
  }
  if (only.length === 0 && !options.command) {
    const wrong = await checkLines(options);
    console.log(wrong ? `FAIL  line by line: ${wrong}` : "ok    line by line");
    if (wrong) failed += 1;
  }
  if (changes.length > 0) rmSync(options.runtime, { recursive: true });
  process.exitCode = failed ? 1 : 0;
}

if (isMainThread) {
  await main();
} else {
  parentPort.on("message", (task) => {
    if (task === null) {
      parentPort.close();
      return;
    }
    const [i, files] = task;
    parentPort.postMessage([i, compileAndRun(workerData, files)]);
  });
}
