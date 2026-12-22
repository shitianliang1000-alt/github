#!/usr/bin/env node
// Times the programs in this folder. Each is written twice, in Lang (.lang)
// and in Python (.py), the same way in both; they must print the same.
//
//   node bench/run.mjs build/stage3.wasm [names, for only those]
//
// The times are those of the whole program, from its start to its end: the
// shortest of a few runs. A Lang program is timed as an executable file, on
// Linux with an x86-64 processor, and as a WebAssembly module that Node.js
// runs. Compiling is counted apart. Set PYTHON to use another Python than
// python3.

import { execFileSync } from "node:child_process";
import { mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RUNS = 3;

const here = dirname(fileURLToPath(import.meta.url));
const host = join(here, "../host/run.mjs");
const compilerSource = join(here, "../compiler/main.lang");
const runtime = ["--runtime", join(here, "../runtime")];
const python = process.env.PYTHON ?? "python3";
const native = process.platform === "linux" && process.arch === "x64";

const [compilerFile, ...only] = process.argv.slice(2);
if (!compilerFile) {
  console.error("usage: node bench/run.mjs compiler.wasm [names]");
  process.exit(2);
}

// Runs a command: how many milliseconds it took, and what it printed.
function timed(command, args) {
  const start = performance.now();
  const output = execFileSync(command, args, { encoding: "utf8", maxBuffer: 2 ** 28 });
  return { ms: performance.now() - start, output };
}

const shortest = (runs) => Math.min(...runs.map((r) => r.ms));
// In lists, Python shows a text with ' and Lang with ".
const plain = (output) => output.replaceAll('"', "'");
const ms = (time) => (time < 10 ? time.toFixed(1) : time.toFixed(0));

const names = readdirSync(here)
  .filter((f) => f.endsWith(".lang"))
  .map((f) => f.slice(0, -".lang".length))
  .filter((name) => only.length === 0 || only.includes(name));

const folder = mkdtempSync(join(tmpdir(), "lang-bench-"));
try {
  // The ways to run a Lang program: what it is called, how to compile it,
  // and how to run that.
  const ways = [{
    name: "WebAssembly",
    compile: (source, name) => [
      process.execPath, [host, compilerFile, source, `${name}.wasm`, ...runtime],
    ],
    run: (name) => [process.execPath, [host, `${name}.wasm`]],
  }];
  if (native) {
    // The compiler is an executable then, too.
    const lang = join(folder, "lang");
    timed(process.execPath, [host, compilerFile, compilerSource, lang, ...runtime]);
    ways.unshift({
      name: "executable",
      compile: (source, name) => [lang, [source, name, ...runtime]],
      run: (name) => [name, []],
    });
  }

  const row = (cells) => console.log(cells.map((c, i) => (i ? c.padStart(13) : c.padEnd(10))).join(""));
  row(["ms", "compiling", ...ways.map((w) => w.name), "Python", "faster by"]);
  for (const name of names) {
    const program = join(folder, name);
    const compiling = ways.map((w) => timed(...w.compile(join(here, `${name}.lang`), program)));
    const lang = ways.map(() => []);
    const other = [];
    for (let i = 0; i < RUNS; i++) {
      ways.forEach((w, k) => lang[k].push(timed(...w.run(program))));
      other.push(timed(python, [join(here, `${name}.py`)]));
    }
    row([
      name, ms(compiling[0].ms), ...lang.map((runs) => ms(shortest(runs))), ms(shortest(other)),
      `${(shortest(other) / shortest(lang[0])).toFixed(1)} ×`,
    ]);
    for (const [k, w] of ways.entries()) {
      if (plain(lang[k][0].output) !== plain(other[0].output)) {
        console.log(`  ${w.name} and Python print different things:\n${lang[k][0].output}\n${other[0].output}`);
        process.exitCode = 1;
      }
    }
  }
} finally {
  rmSync(folder, { recursive: true });
}
