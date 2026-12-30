#!/usr/bin/env node
// Times single operations with matrices and vectors, in Osumium and in NumPy:
//
//   node bench/parts.mjs build/stage3.wasm [products] [vectors]
//
// - products: how many billion additions and multiplications of 64-bit
//   numbers a second a product of two n × n matrices gets done, with one
//   thread and with as many as there are processors.
// - vectors: how many nanoseconds an operation takes for each number of a
//   vector, for vectors of three lengths.
//
// This needs Linux and an x86-64 processor for the executables, and Python
// with NumPy. A time for Osumium is the difference between two runs of a whole
// program that only differ in how often they do it, so the start is not
// counted. NumPy is timed inside of Python, without its start.

import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RUNS = 4;
const SIZES = [32, 64, 100, 200, 500, 1000, 2000];
const LENGTHS = [1000, 30000, 1000000];

// Name, the same in Osumium and in NumPy. x and y are vectors.
const OPERATIONS = [
  ["x + y", "x + y", "x + y"],
  ["2.5 * x + y", "2.5 * x + y", "2.5 * x + y"],
  ["x / y", "x / y", "x / y"],
  ["x ^ 2", "x ^ 2", "x ** 2"],
  ["y ^ 0.3", "y ^ 0.3", "y ** 0.3"],
  ["x mod 0.3", "x mod 0.3", "x % 0.3"],
  ["abs", "abs(x)", "np.abs(x)"],
  ["sqrt", "sqrt(y)", "np.sqrt(y)"],
  ["exp", "exp(x)", "np.exp(x)"],
  ["log", "log(y)", "np.log(y)"],
  ["sin", "sin(x)", "np.sin(x)"],
  ["tanh", "tanh(x)", "np.tanh(x)"],
  ["sigmoid", "sigmoid(x)", "1 / (1 + np.exp(-x))"],
  ["relu", "relu(x)", "np.maximum(x, 0)"],
  ["sum", "sum(x)", "x.sum()"],
  ["max", "max(x)", "x.max()"],
  ["dot product", "x @ y", "x @ y"],
];

const here = dirname(fileURLToPath(import.meta.url));
const host = join(here, "../host/run.mjs");
const runtime = ["--runtime", join(here, "../runtime")];
const python = process.env.PYTHON ?? "python3";

const [compilerFile, ...only] = process.argv.slice(2);
if (!compilerFile) {
  console.error("usage: node bench/parts.mjs compiler.wasm [products] [vectors]");
  process.exit(2);
}
if (process.platform !== "linux" || process.arch !== "x64") {
  console.error("This needs Linux and an x86-64 processor.");
  process.exit(2);
}
const wanted = (name) => only.length === 0 || only.includes(name);

const folder = mkdtempSync(join(tmpdir(), "osumium-bench-"));
const oneThread = { ...process.env, OSUMIUM_THREADS: "1", OPENBLAS_NUM_THREADS: "1", OMP_NUM_THREADS: "1" };

const osumium = join(folder, "osumium");
const compile = (code, name) => {
  writeFileSync(join(folder, `${name}.os`), code);
  execFileSync(osumium, [join(folder, `${name}.os`), join(folder, name), ...runtime]);
  return join(folder, name);
};

// Seconds for doing it once, when the program does it `args[last]` times.
function seconds(command, args, times, env) {
  const best = [1, times + 1].map((n) => {
    let least = Infinity;
    for (let i = 0; i < RUNS; i++) {
      const start = performance.now();
      execFileSync(command, [...args, String(n)], { env });
      least = Math.min(least, performance.now() - start);
    }
    return least;
  });
  return (best[1] - best[0]) / 1000 / times;
}

// The same for a line of Python with NumPy.
function numpySeconds(prepare, line, times, env) {
  const code = `
import time
import numpy as np
${prepare}
best = 1e9
for i in range(${RUNS}):
    start = time.perf_counter()
    for j in range(${times}):
        z = ${line}
    best = min(best, time.perf_counter() - start)
print(best / ${times})
`;
  return Number(execFileSync(python, ["-c", code], { encoding: "utf8", env }));
}

const row = (cells, first = 22) => (
  console.log(cells.map((c, i) => (i ? String(c).padStart(10) : c.padEnd(first))).join("")));

try {
  execFileSync(process.execPath, [host, "--allow", compilerFile, join(here, "../compiler/core.os"), osumium, ...runtime]);

  if (wanted("products")) {
    console.log("a @ b, n × n matrices: billions of additions and multiplications a second");
    row(["n", ...SIZES]);
    const program = compile(`
let n = num(args()[1])
let a = random_matrix(n, n)
let b = random_matrix(n, n)
c = a
repeat num(args()[2]) {
  c = a @ b
}
print(sum(c))
`, "product");
    for (const [threads, env] of [["1 thread", oneThread], ["all threads", process.env]]) {
      const speeds = SIZES.map((n) => {
        const work = 2 * n ** 3;
        const times = Math.max(1, Math.round(4e9 / work));
        return [
          seconds(program, [String(n)], times, env),
          numpySeconds(`a = np.random.rand(${n}, ${n})\nb = np.random.rand(${n}, ${n})`, "a @ b", times, env),
        ].map((s) => (work / s / 1e9).toFixed(0));
      });
      row([`Osumium, ${threads}`, ...speeds.map((s) => s[0])]);
      row([`NumPy, ${threads}`, ...speeds.map((s) => s[1])]);
    }
    console.log();
  }

  if (wanted("vectors")) {
    console.log("Vectors: nanoseconds for each number");
    row(["numbers", ...LENGTHS.flatMap((n) => [n, ""])]);
    row(["", ...LENGTHS.flatMap(() => ["Osumium", "NumPy"])]);
    for (const [name, code, line] of OPERATIONS) {
      const program = compile(`
let n = num(args()[1])
let x = vector(1..n) / n - 0.4
let y = vector(1..n) / n + 0.01
z = 0
repeat num(args()[2]) {
  z = ${code}
}
print(type(z))
`, "operation");
      row([name, ...LENGTHS.flatMap((n) => {
        const times = Math.round(3e7 / n);
        const prepare = `x = np.arange(1, ${n + 1}) / ${n} - 0.4\ny = np.arange(1, ${n + 1}) / ${n} + 0.01`;
        return [
          seconds(program, [String(n)], times, process.env), numpySeconds(prepare, line, times, process.env),
        ].map((s) => (s / n * 1e9).toFixed(2));
      })]);
    }
  }
} finally {
  rmSync(folder, { recursive: true });
}
