#!/usr/bin/env node
// Times the programs in this folder. Each is written in Osumium (.os), and
// the same way in Python: with nothing else (.py), with NumPy (.numpy.py),
// or both. They must all print the same.
//
//   node bench/run.mjs build/stage3.wasm [names, for only those]
//
// The times are those of the whole program, from its start to its end: the
// shortest of a few runs. An Osumium program is timed as an executable file, on
// Linux with an x86-64 processor, and as a WebAssembly module that Node.js
// runs. Compiling is counted apart. Set PYTHON to use another Python than
// python3. Without NumPy its programs are left out.

import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RUNS = 3;

const here = dirname(fileURLToPath(import.meta.url));
const host = join(here, "../host/run.mjs");
const compilerSource = join(here, "../compiler/core.os");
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

function hasNumPy() {
  try {
    execFileSync(python, ["-c", "import numpy"], { stdio: "ignore" });
    return true;
  } catch {
    return false;
  }
}

const shortest = (runs) => Math.min(...runs.map((r) => r.ms));
// In lists, Python shows a text with ' and Osumium with ".
const plain = (output) => output.replaceAll('"', "'");
const ms = (time) => (time < 10 ? time.toFixed(1) : time.toFixed(0));

const names = readdirSync(here)
  .filter((f) => f.endsWith(".os"))
  .map((f) => f.slice(0, -".os".length))
  .filter((name) => only.length === 0 || only.includes(name));

const folder = mkdtempSync(join(tmpdir(), "osumium-bench-"));
try {
  // The ways to run an Osumium program: what it is called, how to compile it,
  // and how to run that.
  const ways = [{
    name: "WebAssembly",
    compile: (source, name) => [
      process.execPath, [host, "--allow", compilerFile, source, `${name}.wasm`, ...runtime],
    ],
    run: (name) => [process.execPath, [host, `${name}.wasm`]],
  }];
  if (native) {
    // The compiler is an executable then, too.
    const osumium = join(folder, "osumium");
    timed(process.execPath, [host, "--allow", compilerFile, compilerSource, osumium, ...runtime]);
    ways.unshift({
      name: "executable",
      compile: (source, name) => [osumium, [source, name, ...runtime]],
      run: (name) => [name, []],
    });
  }

  // What they are compared with.
  const others = [{ name: "Python", end: ".py" }];
  if (hasNumPy()) {
    others.push({ name: "NumPy", end: ".numpy.py" });
  } else {
    console.log("(There is no NumPy here. The programs that use it are left out.)");
  }

  const row = (cells) => console.log(cells.map((c, i) => (i ? c.padStart(13) : c.padEnd(10))).join(""));
  row(["ms", "compiling", ...ways.map((w) => w.name), ...others.flatMap((o) => [o.name, "faster by"])]);
  for (const name of names) {
    const program = join(folder, name);
    const compiling = ways.map((w) => timed(...w.compile(join(here, `${name}.os`), program)));
    const all = [
      ...ways.map((w) => ({ name: w.name, command: w.run(program), runs: [] })),
      ...others.map((o) => ({
        name: o.name, command: [python, [join(here, name + o.end)]], runs: [],
        missing: !existsSync(join(here, name + o.end)),
      })),
    ];
    // One after the other, so that all of them have the same luck.
    for (let i = 0; i < RUNS; i++) {
      for (const p of all) {
        if (!p.missing) p.runs.push(timed(...p.command));
      }
    }
    const best = shortest(all[0].runs);
    row([
      name, ms(compiling[0].ms),
      ...all.slice(0, ways.length).map((p) => ms(shortest(p.runs))),
      ...all.slice(ways.length).flatMap((p) => (
        p.missing ? ["–", "–"] : [ms(shortest(p.runs)), `${(shortest(p.runs) / best).toFixed(1)} ×`]
      )),
    ]);
    for (const p of all.slice(1)) {
      if (!p.missing && plain(p.runs[0].output) !== plain(all[0].runs[0].output)) {
        console.log(`  ${all[0].name} and ${p.name} print different things:`);
        console.log(`${all[0].runs[0].output}\n${p.runs[0].output}`);
        process.exitCode = 1;
      }
    }
  }
} finally {
  rmSync(folder, { recursive: true });
}
