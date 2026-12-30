#!/usr/bin/env node
// Runs programs written in Python and C with the osumium command, and compares
// what they print, their errors and the number they end with.
//
//   node tests/scripts.mjs build/osumium                 the command as an
//                                                        executable
//   node tests/scripts.mjs build/osumium.wasm            the same as a module
//   node tests/scripts.mjs --with python3                Python itself: whether the
//   node tests/scripts.mjs --with gcc                    tests are right, or gcc
//
// After that, names of tests to run only those: python, c, values, imports …
// With "--collect 7", programs in Python take back what they no longer need
// at every seventh thing that they make (runtime/heap.os). With "--turns 3",
// another thread goes on at every third place where that can happen, instead
// of every 5 milliseconds.
//
// tests/scripts/python and tests/scripts/c have whole programs, each with
// what it prints in a .out file. After a line "--- errors" come the errors,
// and after "--- exit" the number, when it is not 0. The names of files are
// shown without the folder.
//
// cases/ has many small programs in one file per topic:
//
//   === what this program shows
//   import helper
//   print(1 / helper.zero)
//   +++ helper.py
//   zero = 0
//   ---
//   Traceback (most recent call last): …
//
// values/ has expressions of Python and their values, one per line. What
// stands before the last ; are statements. The lines before the first empty
// one are for all of them:
//
//   import math
//
//   math.gcd(12, 18) → 6
//   x = [3, 1]; x.sort(); x → [1, 3]
//   int("a") → ValueError: invalid literal for int() with base 10: 'a'
//
// The examples of docs/scripts.*.md are tests too: a program, and after it a
// block that starts with "$ osumium name.py" and has what comes out. And
// command.txt is about how the command itself is used.
//
// A file that starts with "not as a module" in a comment needs what only an
// executable has: signals of the system. One that starts with "needs threads"
// can run as a module only where Node.js lets a module wait for something
// (version 25 and newer).
//
// A file that starts with "only osumium" in a comment is about something that
// Python and gcc do in another way. With --write, results that are missing
// are filled in with what the command says, to be read through before they
// are kept; it should be Python or gcc then.

import { execFile } from "node:child_process";
import {
  existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync,
} from "node:fs";
import { availableParallelism, tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { isMainThread, parentPort, Worker, workerData } from "node:worker_threads";
import { runWithNode } from "../host/node.mjs";
import { collecting, runtimeWith } from "./changed.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = dirname(here);
const decoder = new TextDecoder();

// ------------------------------------------------------------ the tests

// A test is {name, language, file, want, got, …}: `file` is the program to
// run, or `text` is one that has to be written into a file first.

function wholePrograms(language, end) {
  const folder = join(here, "scripts", language);
  return readdirSync(folder).filter((f) => f.endsWith(end)).sort().map((f) => {
    const file = join(folder, f);
    const out = file.slice(0, -end.length) + ".out";
    return {
      name: `${language}/${f}`, topic: basename(f, end), language, file, out,
      input: existsSync(out.replace(/out$/, "in")) ? out.replace(/out$/, "in") : null,
      want: existsSync(out) ? readFileSync(out, "utf8") : null,
      noModule: /^# not as a module\b/.test(readFileSync(file, "utf8")),
      threads: /^# needs threads\b/.test(readFileSync(file, "utf8")),
    };
  });
}

function textFiles(language, kind) {
  const folder = join(here, "scripts", language, kind);
  if (!existsSync(folder)) return [];
  return readdirSync(folder).filter((f) => f.endsWith(".txt")).sort().map((f) => ({
    language, kind, topic: basename(f, ".txt"), path: join(folder, f),
    lines: readFileSync(join(folder, f), "utf8").replace(/\n+$/, "").split("\n"),
  }));
}

function onlyOsumium(lines) {
  return /^(#|\/\/) (needs threads, )?only osumium\b/.test(lines[0]);
}

function casesOf(source, end) {
  const tests = [];
  let t = null;
  let part = "text";
  source.lines.forEach((line, i) => {
    if (line.startsWith("=== ")) {
      t = {
        name: `${source.language}/cases/${source.topic}: ${line.slice(4)}`, topic: source.topic,
        language: source.language, program: `case${end}`, text: "", files: {}, want: null, source,
        line: i + 1, onlyOsumium: onlyOsumium(source.lines),
      };
      tests.push(t);
      part = "text";
    } else if (t && line === "---" && part !== "want") {
      part = "want";
      t.want = "";
    } else if (t && line.startsWith("+++ ") && part !== "want") {
      part = line.slice(4);
      t.files[part] = "";
    } else if (t) {
      (part === "text" || part === "want" ? t : t.files)[part] += `${line}\n`;
    }
  });
  return tests;
}

// The parts of a line between the ; that are not in a text.
function statements(code) {
  const parts = [""];
  let quote = null;
  for (let i = 0; i < code.length; i++) {
    const c = code[i];
    if (quote) {
      if (c === "\\") {
        parts[parts.length - 1] += c + (code[++i] ?? "");
        continue;
      }
      if (c === quote) quote = null;
    } else if (c === "'" || c === '"') {
      quote = c;
    } else if (c === ";") {
      parts.push("");
      continue;
    }
    parts[parts.length - 1] += c;
  }
  return parts.map((p) => p.trim());
}

// All expressions of a file are one program.
function valuesOf(source) {
  const start = source.lines.indexOf("");
  const program = source.lines.slice(0, start);
  const items = [];
  source.lines.forEach((line, i) => {
    if (i <= start || line === "" || line.startsWith("#")) return;
    const [code, want] = line.split(" → ");
    items.push({ code, want: want ?? null, line: i + 1 });
    const parts = statements(code);
    const last = parts.pop();
    program.push("try:", ...parts.map((p) => `    ${p}`), `    print(repr((${last})))`);
    program.push("except BaseException as e:");
    program.push("    print(type(e).__name__ + ': ' + str(e).replace(chr(10), ' / '))");
  });
  return [{
    name: `python/values/${source.topic}`, topic: source.topic, language: "python", program: "values.py",
    text: `${program.join("\n")}\n`, source, items, onlyOsumium: onlyOsumium(source.lines),
  }];
}

// The examples in the documents: a block with a program, and one with what
// comes out.
function examples() {
  const tests = [];
  for (const page of ["scripts.ja.md", "scripts.en.md"]) {
    const text = readFileSync(join(root, "docs", page), "utf8");
    const blocks = [...text.matchAll(/^```(\w+)\n([^]*?)^```$/gm)];
    blocks.forEach(([, language, program], i) => {
      if (language !== "python" && language !== "c") return;
      const [, kind, shown] = blocks[i + 1] ?? [];
      const first = shown?.match(/^\$ osumium (.*)\n/);
      if (kind !== "text" || !first) throw new Error(`${page}: an example has no result`);
      const words = first[1].split(" ");
      tests.push({
        name: `docs/${page}: ${first[1]}`, topic: "docs", language, onlyOsumium: true, page: true,
        program: words.pop(), text: program, options: words, want: shown.slice(first[0].length),
      });
    });
  }
  return tests;
}

// Each test of command.txt is a folder with files, and command lines with
// what they show.
function commandLines() {
  const lines = readFileSync(join(here, "scripts", "command.txt"), "utf8").trimEnd().split("\n");
  const tests = [];
  let t = null;
  let file = null;
  for (const line of lines) {
    if (line.startsWith("=== ")) {
      t = { name: `command: ${line.slice(4)}`, topic: "command", language: "osumium", files: {}, calls: [] };
      tests.push(t);
      file = null;
    } else if (!t) {
      continue;
    } else if (line.startsWith("+++ ")) {
      file = line.slice(4);
      t.files[file] = "";
    } else if (line.startsWith("$ osumium ")) {
      file = null;
      t.calls.push({ words: line.slice("$ osumium ".length).split(" ").map((w) => w.replaceAll('"', "")), want: "" });
    } else if (file) {
      t.files[file] += `${line}\n`;
    } else {
      t.calls.at(-1).want += `${line}\n`;
    }
  }
  for (const test of tests) {
    // The empty line before the next test.
    const last = test.calls.at(-1);
    last.want = last.want.replace(/\n\n$/, "\n").replace(/^\n$/, "");
    test.want = test.calls.map((c) => `$ osumium ${c.words.join(" ")}\n${c.want}`).join("");
  }
  return tests;
}

function collect() {
  const all = [
    ...commandLines(),
    ...examples(),
    ...wholePrograms("python", ".py"),
    ...textFiles("python", "cases").flatMap((s) => casesOf(s, ".py")),
    ...textFiles("python", "values").flatMap((s) => valuesOf(s)),
    ...wholePrograms("c", ".c"),
    ...textFiles("c", "cases").flatMap((s) => casesOf(s, ".c")),
  ];
  for (const t of all) t.kind = t.source?.kind ?? "programs";
  return all;
}

// ------------------------------------------------------------ running them

function shown(out, err, code, folder) {
  const clean = (text) => text.replaceAll(folder + "/", "");
  if (code === 1 && out === "" && err !== "") return clean(err);
  let text = clean(out);
  if (text !== "" && !text.endsWith("\n") && (err !== "" || code)) text += "\n";
  if (err !== "") text += `--- errors\n${clean(err)}`;
  return code ? `${text}--- exit ${code}\n` : text;
}

const env = {
  ...process.env, LANG: "C", LC_ALL: "C", TZ: "UTC", OSUMIUM_CACHE: "off",
  PYTHONDONTWRITEBYTECODE: "1", PYTHONUTF8: "1",
};

function execute(command, args, folder, input) {
  return new Promise((done) => {
    const child = execFile(command, args, { cwd: folder, env, timeout: 60000, maxBuffer: 1e8 }, (e, out, err) => {
      if (e && typeof e.code !== "number") {
        // A signal has ended it, as the shell says it.
        done({ out, err, code: { SIGINT: 130, SIGSEGV: 139, SIGFPE: 136, SIGABRT: 134 }[e.signal] ?? String(e) });
      } else {
        done({ out, err, code: e ? e.code : 0 });
      }
    });
    // A program that does not read what it is given is no mistake.
    child.stdin.on("error", () => {});
    child.stdin.end(input ? readFileSync(input) : "");
  });
}

// How to run one program with the command that is being tested.
function runnerFor(options) {
  if (options.with === "gcc") {
    return async (file, folder, input) => {
      // Some messages have the name of the program.
      mkdirSync(join(folder, "made"));
      const program = join(folder, "made", basename(file));
      const made = await execute("gcc", ["-o", program, basename(file), "-lm"], dirname(file));
      if (made.code) return made;
      const ran = await execute(program, [], folder, input);
      return { ...ran, err: made.err + ran.err };
    };
  }
  if (options.with) {
    return (file, folder, input) => execute(options.with, [file], folder, input);
  }
  const command = resolve(options.command);
  // The messages of a compiler for C have the name as it was typed.
  const args = (file, more) => [
    ...(more ?? ["--lang", "none"]), "--runtime", options.runtime,
    file.endsWith(".c") ? basename(file) : file,
  ];
  if (!command.endsWith(".wasm")) {
    const runner = (file, folder, input, more) => execute(command, args(file, more), folder, input);
    runner.command = [command];
    return runner;
  }
  // As a module in this process, in several threads with large stacks. One
  // that reads its input needs a process of its own.
  const free = [];
  const workers = [];
  const waiting = [];
  for (let i = 0; i < options.many; i++) {
    const worker = new Worker(new URL(import.meta.url), {
      workerData: command, env, resourceLimits: { stackSizeMb: 256 },
    });
    workers.push(worker);
    free.push(worker);
  }
  const inside = async (job) => {
    const worker = free.pop() ?? (await new Promise((get) => waiting.push(get)));
    const result = await new Promise((done, fail) => {
      worker.once("message", done);
      worker.once("error", fail);
      worker.postMessage(job);
    });
    worker.removeAllListeners("error");
    const next = waiting.shift();
    if (next) next(worker);
    else free.push(worker);
    return result;
  };
  const runner = (file, folder, input, more) => {
    const all = args(file, more);
    if (input) return execute(process.execPath, [join(root, "host/run.mjs"), "--allow", command, ...all], folder, input);
    return inside({ args: all, folder });
  };
  runner.end = () => Promise.all(workers.map((w) => w.terminate()));
  runner.command = [process.execPath, join(root, "host/run.mjs"), "--allow", command];
  return runner;
}

if (!isMainThread) {
  const module = new WebAssembly.Module(readFileSync(workerData));
  parentPort.on("message", async ({ args, folder }) => {
    const texts = { 1: [], 2: [] };
    const write = (fd, data) => texts[fd].push(data);
    let code;
    try {
      code = await runWithNode(module, { args, name: workerData, write, folder });
    } catch (e) {
      texts[2].push(new TextEncoder().encode(String(e?.stack ?? e)));
      code = 1;
    }
    parentPort.postMessage({
      out: decoder.decode(Buffer.concat(texts[1])), err: decoder.decode(Buffer.concat(texts[2])), code,
    });
  });
}

async function runTest(test, runner) {
  const folder = mkdtempSync(join(tmpdir(), "osumium-script-"));
  try {
    for (const [name, text] of Object.entries(test.files ?? {})) {
      mkdirSync(dirname(join(folder, name)), { recursive: true });
      writeFileSync(join(folder, name), text);
    }
    if (test.calls) {
      test.got = "";
      const [first, ...rest] = runner.command;
      for (const { words } of test.calls) {
        const { out, err, code } = await execute(first, [...rest, "--runtime", runner.runtime, ...words], folder);
        const text = (out + err).replaceAll(`${folder}/`, "");
        test.got += `$ osumium ${words.join(" ")}\n${text}${code ? `exit ${code}\n` : ""}`;
      }
      return;
    }
    const file = join(folder, test.program ?? basename(test.file));
    writeFileSync(file, test.text ?? readFileSync(test.file));
    const { out, err, code } = await runner(file, folder, test.input, test.options);
    // Python's warnings about odd expressions are not looked at.
    if (test.items && code === 0) test.got = out;
    // The documents show both outputs as one sees them.
    else if (test.page) test.got = (out + err).replaceAll(folder, "/home/hanako");
    else test.got = shown(out, err, code, folder);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
}

// ------------------------------------------------------------ the results

function difference(want, got) {
  const a = want.split("\n");
  const b = got.split("\n");
  let i = 0;
  while (i < a.length && a[i] === b[i]) i++;
  const part = (lines) => lines.slice(i, i + 6).map((l) => `      ${l}`).join("\n");
  return `    from line ${i + 1} on, wanted:\n${part(a)}\n    but got:\n${part(b)}`;
}

function check(test, options) {
  if (test.items) {
    const got = test.got.split("\n");
    if (got.length !== test.items.length + 1) return [`    stopped with ${got.slice(-6).join("\n      ")}`];
    const wrong = [];
    test.items.forEach((item, i) => {
      if (item.want === null && options.write) item.want = got[i];
      else if (got[i] !== item.want) wrong.push(`    line ${item.line}: ${item.code} → ${item.want}\n      but got ${got[i]}`);
    });
    return wrong;
  }
  if (test.want === null && options.write) {
    test.want = test.got;
    test.filled = true;
    return [];
  }
  if (test.want === null) return ["    has no result yet: see --write"];
  return test.want === test.got ? [] : [difference(test.want, test.got)];
}

// Puts what --write has found into the files.
function keep(tests) {
  const sources = new Set();
  for (const t of tests) {
    if (t.out && t.filled) writeFileSync(t.out, t.want);
    if (t.items) {
      for (const item of t.items) t.source.lines[item.line - 1] = `${item.code} → ${item.want}`;
      sources.add(t.source);
    } else if (t.source && t.filled) {
      sources.add(t.source);
      t.source.more ??= [];
      t.source.more.push(t);
    }
  }
  for (const s of sources) {
    // From the end, so that the places of the others stay.
    for (const t of (s.more ?? []).reverse()) {
      let end = t.line;
      while (end < s.lines.length && !s.lines[end].startsWith("=== ")) end++;
      const want = t.want.replace(/\n$/, "").split("\n");
      s.lines.splice(end, 0, "---", ...(t.want === "" ? [] : want));
    }
    writeFileSync(s.path, `${s.lines.join("\n")}\n`);
  }
}

async function main() {
  const options = {
    command: null, with: null, write: false, many: Math.min(availableParallelism(), 8), runtime: join(root, "runtime"),
  };
  const names = [];
  const changes = [];
  const words = process.argv.slice(2);
  while (words.length) {
    const w = words.shift();
    if (w === "--with") options.with = words.shift();
    else if (w === "--write") options.write = true;
    else if (w === "--turns") {
      changes.push(["python/signals.os", "OFTEN", /^\d+$/.test(words[0] ?? "") ? words.shift() : "3"]);
    } else if (w === "--collect") {
      changes.push(...collecting(/^\d+$/.test(words[0] ?? "") ? words.shift() : "7"));
    }
    else if (!options.command && !options.with) options.command = w;
    else names.push(w);
  }
  if (!options.command && !options.with) {
    console.error("usage: node tests/scripts.mjs build/osumium [names]\n"
      + "       node tests/scripts.mjs --with python3 [names]");
    process.exit(2);
  }
  if (changes.length) options.runtime = runtimeWith(changes);
  const only = options.with === "gcc" ? "c" : options.with ? "python" : null;
  const tests = collect().filter((t) => (!only || (t.language === only && !t.onlyOsumium))
    && !((t.noModule || (t.threads && !WebAssembly.Suspending)) && options.command?.endsWith(".wasm"))
    && (names.length === 0 || names.some((n) => [t.language, t.topic, t.kind].includes(n))));
  if (tests.length === 0) throw new Error("there is no such test");
  const runner = runnerFor(options);
  runner.runtime = options.runtime;
  let next = 0;
  await Promise.all(Array.from({ length: options.many }, async () => {
    while (next < tests.length) await runTest(tests[next++], runner);
  }));
  await runner.end?.();
  let bad = 0;
  let count = 0;
  let told = 0;
  for (const t of tests) {
    count += t.items?.length ?? 1;
    const wrong = check(t, options);
    if (wrong.length === 0) continue;
    bad += wrong.length;
    if (++told <= 20) console.log(`FAILED ${t.name}\n${wrong.slice(0, 10).join("\n")}`);
  }
  if (told > 20) console.log(`and ${told - 20} more tests`);
  if (options.write) keep(tests);
  console.log(`${count - bad} passed, ${bad} failed`);
  process.exitCode = bad ? 1 : 0;
}

if (isMainThread) await main();
