#!/usr/bin/env node
// Times the programs in this folder. Each is written twice, in Lang (.lang)
// and in Python (.py), the same way in both; they must print the same.
//
//   node bench/run.mjs build/stage3.wasm [names, for only those]
//
// The times are those of the whole program, from its start to its end: the
// shortest of three runs. Compiling the Lang program is counted apart. Set
// PYTHON to use another Python than python3.

import { execFileSync } from "node:child_process";
import { mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RUNS = 3;

const here = dirname(fileURLToPath(import.meta.url));
const host = join(here, "../host/run.mjs");
const runtime = join(here, "../runtime");
const python = process.env.PYTHON ?? "python3";

const [compiler, ...only] = process.argv.slice(2);
if (!compiler) {
  console.error("usage: node bench/run.mjs compiler.wasm [names]");
  process.exit(2);
}

// Runs a command: how many milliseconds it took, and what it printed.
function timed(command, args) {
  const start = performance.now();
  const output = execFileSync(command, args, { encoding: "utf8" });
  return { ms: performance.now() - start, output };
}

const shortest = (runs) => Math.min(...runs.map((r) => r.ms));
// In lists, Python shows a text with ' and Lang with ".
const plain = (output) => output.replaceAll('"', "'");

const names = readdirSync(here)
  .filter((f) => f.endsWith(".lang"))
  .map((f) => f.slice(0, -".lang".length))
  .filter((name) => only.length === 0 || only.includes(name));

const folder = mkdtempSync(join(tmpdir(), "lang-bench-"));
try {
  console.log("program     compiling      Lang    Python   Python / Lang");
  for (const name of names) {
    const wasm = join(folder, `${name}.wasm`);
    const compiling = timed(process.execPath, [
      host, compiler, join(here, `${name}.lang`), wasm, "--runtime", runtime,
    ]);
    const lang = [];
    const other = [];
    for (let i = 0; i < RUNS; i++) {
      lang.push(timed(process.execPath, [host, wasm]));
      other.push(timed(python, [join(here, `${name}.py`)]));
    }
    const column = (ms) => `${ms.toFixed(0)} ms`.padStart(10);
    const times = (shortest(other) / shortest(lang)).toFixed(1);
    console.log(
      name.padEnd(11) + column(compiling.ms) + column(shortest(lang)) +
        column(shortest(other)) + `${times} ×`.padStart(16),
    );
    if (plain(lang[0].output) !== plain(other[0].output)) {
      console.log(`  They print different things:\n${lang[0].output}\n${other[0].output}`);
      process.exitCode = 1;
    }
  }
} finally {
  rmSync(folder, { recursive: true });
}
