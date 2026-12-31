#!/usr/bin/env node
// Runs programs with the osumium command as somebody would who types it, and
// compares all that it shows: output, questions, errors with their places
// and hints, and the number that it ends with:
//
//   node tests/command.mjs build/osumium                the command
//   node tests/command.mjs build/osumium.wasm           the same as a module
//
// After that, names of files in tests/command to run only those.
//
//   --write  fills in what the command shows, to be read through before it is
//            kept
//
// A test is a folder with files, and command lines with what they show:
//
//   === what this shows
//   +++ program.os
//   print(read_text("data/link.txt"))
//   >>> data/link.txt ../secret.txt       (a link, and where it leads)
//   $ osumium --allow program.os
//   error[permission]: …
//   exit 1
//   $ osumium ask.os < answers.txt         (what somebody types is in a file)
//   $ osumium -i                             (or here, after > and …)
//   > x = 2
//   > x * 3
//   6
//   $ OSUMIUM_AI="sh ai.sh" osumium fix a.os   (with more in the environment)
//   $ show out/new.txt                    (what is in a file now)
//   there is no such file
//
// \e stands for the character with which colors begin. A test with "(not on
// Windows" in its name is about something that Windows does not have.
//
// The files and links come before the command lines: after these, a line such
// as "+++ program.os" is shown by the command. The folder is shown as /here,
// and the one around it as /around. A line that starts with # before the first
// test is a remark. Of the interactive mode (-i) the tests leave out the first
// line, and the > at the end. ⟨200b⟩ is the character with this number
// (tests/characters.mjs).

import { execFile, spawn, spawnSync } from "node:child_process";
import {
  chmodSync, closeSync, existsSync, mkdirSync, mkdtempSync, openSync, readdirSync, readFileSync,
  realpathSync, rmSync, statSync, symlinkSync, writeFileSync,
} from "node:fs";
import { availableParallelism, tmpdir } from "node:os";
import { basename, dirname, join, parse, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { characters, visible } from "./characters.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const words = process.argv.slice(2);
const options = { write: words.includes("--write") };
const [command, ...topics] = words.filter((w) => w !== "--write");
if (!command) {
  console.error("usage: node tests/command.mjs [--write] COMMAND [file …]");
  process.exit(2);
}

// How to start the command: a module needs a program that runs it.
const program = resolve(command);
const start = program.endsWith(".wasm")
  ? [process.execPath, join(here, "../host/run.mjs"), "--allow", program]
  : [program];

const env = {
  ...process.env, LANG: "C", LC_ALL: "C", TZ: "UTC", OSUMIUM_TEST: "a value of the environment",
  OSUMIUM_CACHE: "off",
  // No test downloads an AI from the network (tests/ai.mjs does).
  OSUMIUM_AI_LIST: "nowhere.txt", OSUMIUM_AI_FOLDER: "ai",
};
for (const name of ["OSUMIUM_MESSAGES", "KOTOBA_LANG", "FORCE_COLOR", "NO_COLOR", "OSUMIUM_AI", "KOTOBA_AI"]) delete env[name];

// A line of a test file as a person reads it: with "" around words with
// spaces.
function wordsOf(line) {
  return [...line.matchAll(/(\w+=)?"([^"]*)"|(\S+)/g)].map((m) => m[3] ?? (m[1] ?? "") + m[2]);
}

function testsOf(file) {
  const tests = [];
  let t = null;
  let part = null;
  readFileSync(file, "utf8").split("\n").map(characters).forEach((line, i) => {
    if (line.startsWith("=== ")) {
      t = { name: `${basename(file, ".txt")}: ${line.slice(4)}`, files: [], links: [], calls: [] };
      tests.push(t);
      part = null;
    } else if (!t) {
      // A remark.
    } else if (line.startsWith("+++ ") && t.calls.length === 0) {
      part = { name: line.slice(4), text: [] };
      t.files.push(part);
    } else if (line.startsWith(">>> ") && t.calls.length === 0) {
      t.links.push(wordsOf(line.slice(4)));
      part = null;
    } else if (/^\$ (\w+=("[^"]*"|\S*) )*(osumium|show)\b/.test(line)) {
      part = { line, words: wordsOf(line.slice(2)), text: [], from: i + 1 };
      t.calls.push(part);
    } else if (part) {
      part.text.push(line);
    } else if (line !== "") {
      throw new Error(`${file}:${i + 1}: what is this line for?`);
    }
  });
  // The empty lines before the next test, or before a link, are nobody's.
  for (const { files, calls } of tests) {
    for (const p of [...files, ...calls]) {
      p.until = p.from + p.text.length;
      while (p.text.at(-1) === "") p.text.pop();
    }
  }
  return tests;
}

function execute(args, folder, typed, more) {
  const [first, ...rest] = [...start, ...args];
  return new Promise((done) => {
    const world = { cwd: folder, env: { ...env, ...more }, timeout: 60000 };
    const child = execFile(first, rest, world, (e, out, err) => {
      done({ out, err, code: e ? e.code ?? e.signal : 0 });
    });
    // The program may end before it has read everything.
    child.stdin.on("error", () => {});
    child.stdin.end(typed);
  });
}

// The same for the interactive mode: its answers and errors in the order in
// which they came.
function executeInOrder(args, folder, typed, more) {
  const [first, ...rest] = [...start, ...args];
  const shown = join(dirname(folder), "shown.txt");
  const file = openSync(shown, "w");
  return new Promise((done) => {
    const child = spawn(first, rest, {
      cwd: folder, env: { ...env, ...more }, timeout: 60000, stdio: ["pipe", file, file],
    });
    child.stdin.on("error", () => {});
    child.stdin.end(typed);
    child.on("close", (code, signal) => {
      closeSync(file);
      const lines = readFileSync(shown, "utf8").split("\n").slice(1).map((l) => l.replace(/^([>…]) $/, "$1"));
      if (lines.at(-2) === ">" && lines.at(-1) === "") lines.splice(-2, 1);
      done({ out: lines.join("\n"), err: "", code: code ?? signal });
    });
  });
}

// What is typed there: the lines after > and ….
const typedIn = (text) => text.filter((l) => /^[>…]( |$)/.test(l)).map((l) => `${l.slice(2)}\n`).join("");

function show(name, folder) {
  const path = join(folder, name);
  if (!existsSync(path)) return "there is no such file\n";
  if (statSync(path).isDirectory()) return `${readdirSync(path).sort().join("\n")}\n`;
  return readFileSync(path, "utf8");
}

// The folders of a test as the tests write them. The top is C:/ on Windows.
function shortened(text, folder) {
  const names = [[folder, "/here"], [dirname(folder), "/around"], [`(${parse(folder).root}`, "(/"]];
  return names.reduce((t, [path, name]) => t.replaceAll(path.replaceAll("\\", "/"), name), text)
    // The kind of this computer.
    .replace(/([(（])(linux|macos|windows)-(x64|arm64)([)）])/g, "$1KIND$4");
}

async function runTest(test) {
  const temporary = mkdtempSync(join(tmpdir(), "osumium-command-"));
  // Links in the folder's own name are not what the tests are about.
  const folder = join(realpathSync.native(temporary), "here");
  mkdirSync(folder);
  try {
    for (const { name, text } of test.files) {
      const path = join(folder, name);
      mkdirSync(dirname(path), { recursive: true });
      if (name.endsWith("/")) mkdirSync(path, { recursive: true });
      else writeFileSync(path, text.map((l) => `${l}\n`).join(""));
    }
    for (const [name, target] of test.links) {
      mkdirSync(dirname(join(folder, name)), { recursive: true });
      symlinkSync(target, join(folder, name));
    }
    for (const call of test.calls) {
      const begin = call.words.findIndex((w) => !/^\w+=/.test(w));
      const more = Object.fromEntries(call.words.slice(0, begin).map((w) => w.split(/=(.*)/s)));
      const [what, ...args] = call.words.slice(begin);
      let got;
      if (what === "show") {
        got = show(args[0], folder);
      } else {
        const from = args.indexOf("<");
        const typed = from < 0 ? typedIn(call.text) : readFileSync(join(folder, args[from + 1]));
        const said = from < 0 ? args : args.slice(0, from);
        const run = args.includes("-i") ? executeInOrder : execute;
        const { out, err, code } = await run(said, folder, typed, more);
        got = shortened(`${out}${err}${code ? `exit ${code}\n` : ""}`, folder).replaceAll("\x1b", "\\e")
          // How long the tests took: (0.05s), （0.05 秒）.
          .replace(/\d+\.\d\d(?= ?(s|秒|초)[)）](\\e\[0m)?$)/gm, "0.00");
      }
      call.got = got.split("\n");
      while (call.got.at(-1) === "") call.got.pop();
    }
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
}

function difference(want, got) {
  const part = (lines) => lines.map((l) => `      ${l}`).join("\n");
  return `    wanted:\n${part(want)}\n    but got:\n${part(got)}`;
}

const names = readdirSync(join(here, "command")).filter((f) => f.endsWith(".txt")).sort()
  .filter((f) => topics.length === 0 || topics.includes(basename(f, ".txt")));
let passed = 0;
let failed = 0;
let others = 0;
for (const name of names) {
  const file = join(here, "command", name);
  const all = testsOf(file);
  const tests = all.filter((t) => process.platform !== "win32" || !t.name.includes("(not on Windows"));
  others += all.length - tests.length;
  const waiting = [...tests];
  await Promise.all(Array.from({ length: Math.min(4, availableParallelism()) }, async () => {
    while (waiting.length > 0) await runTest(waiting.shift());
  }));
  if (options.write) {
    const lines = readFileSync(file, "utf8").split("\n");
    for (const call of tests.flatMap((t) => t.calls).reverse()) {
      // The empty lines after it stay.
      lines.splice(call.from, call.text.length, ...call.got.map(visible));
    }
    writeFileSync(file, lines.join("\n"));
    console.log(`wrote ${name}`);
    continue;
  }
  for (const test of tests) {
    const wrong = test.calls.filter((call) => {
      const { text: want, got } = call;
      return want.join("\n") !== got.join("\n");
    });
    if (wrong.length === 0) {
      passed += 1;
      continue;
    }
    failed += 1;
    console.log(`FAIL ${test.name}`);
    for (const call of wrong) {
      console.log(`  ${call.line}\n${difference(call.text, call.got)}`);
    }
  }
}

// `osumium forever.os | head -1`: when nobody reads any more what a program
// writes, it stops and says nothing. Returns what is wrong, or nothing.
async function closedPipe() {
  const folder = mkdtempSync(join(tmpdir(), "osumium-command-"));
  writeFileSync(join(folder, "forever.os"), "n = 0\nwhile true { n += 1; print(n) }\n");
  const [first, ...rest] = [...start, "forever.os"];
  const child = spawn(first, rest, { cwd: folder, env, stdio: ["ignore", "pipe", "pipe"], timeout: 30000 });
  let said = "";
  child.stderr.on("data", (data) => { said += data; });
  child.stdout.once("data", () => child.stdout.destroy());
  const ended = await new Promise((done) => {
    child.on("close", (code, signal) => done(signal ?? code));
  });
  rmSync(folder, { recursive: true, force: true });
  return ["SIGPIPE", 128 + 13].includes(ended) && said === "" ? "" : `it ended with ${ended}, and said: ${said}`;
}

// `osumium report.os > report.txt` on a full disk: the program says that its
// output is lost. Returns what is wrong, or nothing.
async function fullDisk() {
  const folder = mkdtempSync(join(tmpdir(), "osumium-command-"));
  writeFileSync(join(folder, "report.os"), "print(\"hello\")\n");
  const [first, ...rest] = [...start, "report.os"];
  const child = spawn(first, rest, {
    cwd: folder, env, stdio: ["ignore", openSync("/dev/full", "w"), "pipe"], timeout: 30000,
  });
  let said = "";
  child.stderr.on("data", (data) => { said += data; });
  const ended = await new Promise((done) => { child.on("close", done); });
  rmSync(folder, { recursive: true, force: true });
  const want = "error[file]: could not write the output: No space left on device (os error 28)\n";
  return ended === 1 && said === want ? "" : `it ended with ${ended}, and said: ${said}`;
}

// A program that has not changed since the last time is not compiled again,
// and nobody can tell from what it does (compiler/cache.os). Returns what is
// wrong, or nothing.
function programsAreKept() {
  const folder = mkdtempSync(join(realpathSync.native(tmpdir()), "osumium-command-"));
  const kept = join(folder, "kept");
  const save = (name, text) => writeFileSync(join(folder, name), text);
  const names = () => (existsSync(kept) ? readdirSync(kept).sort() : []);
  // The file that is written last for a program is another one afterwards.
  const made = () => names().filter((name) => name.endsWith(".files"))
    .map((name) => `${name} ${statSync(join(kept, name), { bigint: true }).ino}`).join();
  const wrong = [];
  const run = (what, words, want, compiles, more = {}) => {
    const before = made();
    const [first, ...rest] = [...start, ...words];
    const { stdout, stderr, status } = spawnSync(first, rest, {
      cwd: folder, encoding: "utf8", env: { ...env, OSUMIUM_CACHE: "kept", ...more },
    });
    const got = `${stdout}${stderr}${status || ""}`;
    if (got !== want) wrong.push(`${what}: it said ${JSON.stringify(got)}`);
    if ((made() !== before) !== compiles) wrong.push(`${what}: ${compiles ? "not compiled" : "compiled"} again`);
  };
  save("shop.os", "let PRICE = 100\n");
  save("a.os", 'import "shop"\nprint(shop.PRICE)\nprint(args())\n');
  run("the first time", ["a.os"], "100\n[]\n", true);
  run("the second time", ["a.os"], "100\n[]\n", false);
  run("with words for the program", ["a.os", "b", "c"], '100\n["b", "c"]\n', false);
  save("shop.os", "let PRICE = 120\n");
  run("another price in the file that it imports", ["a.os"], "120\n[]\n", true);
  run("the same again", ["a.os"], "120\n[]\n", false);
  run("messages in another language", ["--lang", "ja", "a.os"], "120\n[]\n", true);
  run("off", ["a.os"], "120\n[]\n", false, { OSUMIUM_CACHE: "off" });
  for (const name of names()) if (name.endsWith(".program")) save(`kept/${name}`, "damaged");
  run("a kept program that is damaged", ["a.os"], "120\n[]\n", true);

  // It asks for its permissions every time, in the language of the program.
  save("b.os", '必要 ファイル.読む "."\n表示(ファイル読込("b.txt"))\n');
  save("b.txt", "7");
  const asks = `このプログラムは次の権限を求めています:\n  • ファイルの読み取り: .  (${folder.replaceAll("\\", "/")})\n`
    + "許可する場合は --allow を付けて実行してください。\n3";
  run("a program with permissions", ["b.os"], asks, true);
  run("its permissions the second time", ["b.os"], asks, false);
  run("when they are given", ["--allow", "b.os"], "7\n", false);

  // Mistakes and warnings come every time.
  save("c.os", "print(1 +\n");
  save("d.c", '#include <stdio.h>\nint main(void) { printf("%d\\n", 1.5 > 1); return 0; }\n#warning here\n');
  const once = (words) => spawnSync(start[0], [...start.slice(1), ...words], { cwd: folder, encoding: "utf8", env });
  for (const name of ["c.os", "d.c"]) {
    const { stdout, stderr, status } = once([name]);
    if (stderr === "") wrong.push(`${name}: nothing was said about it`);
    run(`${name}, the first time`, [name], `${stdout}${stderr}${status || ""}`, false);
    run(`${name}, the second time`, [name], `${stdout}${stderr}${status || ""}`, false);
  }

  // A file that was missing, and is there now.
  save("e.py", "try:\n    import tax\n    print(tax.rate)\nexcept ImportError:\n    print('none')\n");
  run("Python", ["e.py"], "none\n", true);
  run("Python again", ["e.py"], "none\n", false);
  save("tax.py", "rate = 10\n");
  run("Python with a new module", ["e.py"], "10\n", true);

  // When there are too many, all go, but nothing that belongs to somebody else.
  for (let i = 1; i <= 1001; i++) save(`kept/${i}.program`, "");
  save("kept/notes.txt", "mine");
  save("f.os", "print(1)\n");
  run("many programs", ["f.os"], "1\n", true);
  if (names().length !== 3 || !names().includes("notes.txt")) wrong.push(`then there are ${names().length} files`);

  if (process.platform !== "win32") {
    // What comes through a pipe can be read only once.
    for (const n of [1, 2]) {
      const line = `echo 'print(${n})' | ${start.map((w) => `'${w}'`).join(" ")} /dev/stdin`;
      const got = spawnSync("sh", ["-c", line], { cwd: folder, encoding: "utf8", env: { ...env, OSUMIUM_CACHE: "kept" } });
      if (got.stdout !== `${n}\n`) wrong.push(`a program from a pipe: ${got.stdout}${got.stderr}`);
    }
    // Others could put programs there.
    chmodSync(kept, 0o777);
    run("a folder for everybody", ["a.os"], "120\n[]\n", false);
  }
  rmSync(folder, { recursive: true, force: true });
  return wrong.join("\n  ");
}

if (topics.length === 0 && !options.write) {
  const cases = { "output that nobody reads": closedPipe, "programs that are kept": programsAreKept };
  if (existsSync("/dev/full")) cases["output to a full disk"] = fullDisk;
  for (const [name, works] of Object.entries(cases)) {
    const wrong = await works();
    if (wrong) console.log(`FAIL ${name}: ${wrong}`);
    if (wrong) failed += 1;
    else passed += 1;
  }
}

console.log(`${passed} passed, ${failed} failed${others ? `, ${others} not for Windows` : ""}`);
process.exitCode = failed > 0 ? 1 : 0;
