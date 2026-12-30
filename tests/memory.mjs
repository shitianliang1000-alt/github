#!/usr/bin/env node
// Runs programs that make far more than fits into the memory they may have,
// and looks how much they had in the end:
//
//   node tests/memory.mjs build/osumium          as executables (Linux)
//   node tests/memory.mjs build/osumium.wasm     as WebAssembly
//
// After that, names of files in tests/memory to run only those. With --write
// it fills in what the programs show and how much memory they had, to be read
// through before it is kept.
//
// A test is a program, and what it shows:
//
//   === 25 MB: what the program makes
//   print(1 + 1)
//   ---
//   2
//
// With "at most" before the number, there is no more memory than that for it.
// The programs in python.txt are written in Python.

import { spawn, spawnSync } from "node:child_process";
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { openWithNode } from "../host/node.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const words = process.argv.slice(2);
const write = words.includes("--write");
const [command, ...topics] = words.filter((w) => w !== "--write");
if (!command) {
  console.error("usage: node tests/memory.mjs [--write] COMMAND [file …]");
  process.exit(2);
}
const asModule = command.endsWith(".wasm");
const start = asModule
  ? [process.execPath, join(here, "../host/run.mjs"), "--allow", resolve(command)]
  : [resolve(command)];
const MB = 1024 * 1024;

function testsOf(file) {
  const [, ...parts] = readFileSync(file, "utf8").split(/^=== /m);
  return parts.map((part) => {
    const [title, ...rest] = part.split("\n");
    const [, most, limit, name] = title.match(/^(at most )?(\d+) MB: (.*)$/);
    const [program, wanted = ""] = rest.join("\n").split(/^---\n/m);
    return { name, limit: Number(limit), most: Boolean(most), program, wanted: wanted.trimEnd() };
  });
}

// A module whose memory cannot grow beyond so many MB. How much memory it has
// is in section 5: how many there are (1), whether there is a limit (0), and
// how many pages of 64 KB it starts with.
function withLimit(module, limit) {
  const number = (n) => (n < 128 ? [n] : [(n % 128) + 128, ...number(Math.floor(n / 128))]);
  for (let at = 8; at < module.length;) {
    const id = module[at];
    let size = 0;
    let start = at + 1;
    for (let k = 1; ; k *= 128) {
      const byte = module[start];
      start += 1;
      size += (byte % 128) * k;
      if (byte < 128) break;
    }
    if (id === 5) {
      const pages = module.subarray(start + 2, start + size);
      const what = [1, 1, ...pages, ...number(limit * 16)];
      return Buffer.concat([module.subarray(0, at), Buffer.from([5, ...number(what.length), ...what]), module.subarray(start + size)]);
    }
    at = start + size;
  }
  throw new Error("the module has no memory");
}

// Compiles a program and gives what it has shown and how much memory it had.
async function execute(program, folder, most, name) {
  const out = join(folder, asModule ? "main.wasm" : "main");
  // At the end it waits, so that somebody can look at its memory.
  writeFileSync(join(folder, name), asModule || most ? program : `${program}\ninput()\n`);
  const [first, ...rest] = start;
  const { status, stderr } = spawnSync(first, [...rest, "build", name, "-o", out], {
    cwd: folder, encoding: "utf8",
  });
  if (status !== 0) return { text: stderr, used: 0 };
  let text = "";
  if (asModule) {
    const decoder = new TextDecoder();
    const module = most ? withLimit(readFileSync(out), most) : readFileSync(out);
    const { size } = openWithNode(new WebAssembly.Module(module), {
      write: (_, bytes) => { text += decoder.decode(bytes, { stream: true }); },
    });
    return { text, used: size / MB };
  }
  if (most) {
    const { stdout, stderr: errors } = spawnSync("sh", ["-c", `ulimit -v ${most * 1024}; exec "$0"`, out], {
      cwd: folder, encoding: "utf8",
    });
    return { text: stdout + errors, used: 0 };
  }
  const child = spawn(out, { cwd: folder, stdio: ["pipe", "pipe", "pipe"] });
  child.stdout.setEncoding("utf8").on("data", (part) => { text += part; });
  child.stderr.setEncoding("utf8").on("data", (part) => { text += part; });
  const ended = new Promise((done) => { child.on("close", done); });
  let used = 0;
  const peak = () => {
    try {
      const found = readFileSync(`/proc/${child.pid}/status`, "utf8").match(/^VmHWM:\s+(\d+) kB/m);
      if (found) used = Number(found[1]) / 1024;
      // S: it waits for something.
      return /^State:\s+S/m.test(readFileSync(`/proc/${child.pid}/status`, "utf8"));
    } catch {
      return true;
    }
  };
  for (let calm = 0; calm < 3;) {
    calm = peak() ? calm + 1 : 0;
    await Promise.race([ended, new Promise((go) => { setTimeout(go, 20); })]);
  }
  child.stdin.end("\n");
  await ended;
  return { text, used };
}

let failed = 0;
let passed = 0;
const folder = mkdtempSync(join(tmpdir(), "osumium-memory-"));
const files = readdirSync(join(here, "memory")).filter((f) => f.endsWith(".txt"));
for (const file of files.filter((f) => topics.length === 0 || topics.includes(basename(f, ".txt")))) {
  const path = join(here, "memory", file);
  for (const { name, limit, most, program, wanted } of testsOf(path)) {
    const { text, used } = await execute(program, folder, most ? limit : 0, file === "python.txt" ? "main.py" : "main.os");
    const got = text.trimEnd();
    const right = got === wanted && used <= limit;
    console.log(`${right ? "ok  " : "FAIL"} ${name}: ${used.toFixed(0)} of ${limit} MB`);
    if (got !== wanted && !write) console.log(`  should be: ${wanted}\n  but is:    ${got.slice(0, 1000)}`);
    if (got !== wanted && write) {
      const all = readFileSync(path, "utf8");
      writeFileSync(path, all.replace(`${program}---\n${wanted}`, () => `${program}---\n${got}`));
    }
    if (right) passed += 1; else failed += 1;
  }
}
rmSync(folder, { recursive: true });
console.log(`memory: ${passed} passed, ${failed} failed`);
process.exitCode = failed > 0 ? 1 : 0;
