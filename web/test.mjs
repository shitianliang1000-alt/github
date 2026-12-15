// Checks the WebAssembly build the way the page uses it.
//   node web/test.mjs [path/to/kotoba_web.wasm]
// Every example in examples/ must print exactly its .out file, as the
// `kotoba` command does, and the page's limits must hold.
import { readFileSync, readdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { kotobaEngine } from "./engine.js";

const here = dirname(fileURLToPath(import.meta.url));
const wasmPath = process.argv[2] || join(here, "target/wasm32-unknown-unknown/release/kotoba_web.wasm");
const call = await kotobaEngine(readFileSync(wasmPath));
const EN = 0, JA = 1;
let failures = 0;
function check(name, cond, detail) {
  if (cond) {
    console.log(`ok   ${name}`);
  } else {
    failures++;
    console.log(`FAIL ${name}\n${detail ?? ""}`);
  }
}

const exDir = join(here, "../examples");
for (const f of readdirSync(exDir).filter((f) => f.endsWith(".ktb")).sort()) {
  const src = readFileSync(join(exDir, f), "utf8");
  if (/^\s*(needs|必要)\s/m.test(src)) {
    const r = await call("run", [src, ""], EN);
    check(`${f}: asks for permission instead of running`, !r.ok && r.text.includes("Install kotoba") || r.text.includes("kotoba を入れて"), r.text);
    const e = await call("explain", [src], EN);
    check(`${f}: explain lists what it needs`, e.ok && /■ (Permissions|権限)/.test(e.text), e.text);
    continue;
  }
  const want = readFileSync(join(exDir, f.replace(/\.ktb$/, ".out")), "utf8");
  const r = await call("run", [src, ""], EN);
  check(`${f}: prints its .out`, r.ok && r.text === want, `got:\n${r.text}\nwant:\n${want}`);
  const t = await call("test", [src], EN);
  check(`${f}: its tests pass`, t.ok && !t.text.includes("✗"), t.text);
  for (const to of ["en", "ja", "zh", "ko", "es", "fr", "pt"]) {
    const tr = await call("translate", [src, to], EN);
    const again = await call("run", [tr.text, ""], EN);
    if (!(tr.ok && again.ok && again.text === want)) {
      check(`${f}: translated to ${to}, prints the same`, false, `${tr.text}\n---\n${again.text}`);
    }
  }
}

let t0 = Date.now();
let r = await call("run", ["n = 0\nwhile true {\n  n = n + 1\n}\n", ""], EN);
const loopMs = Date.now() - t0;
check(`a loop that never ends stops (${loopMs} ms)`, !r.ok && r.text.includes("taking too long") && !r.crashed, r.text);

r = await call("run", ["fn f(n) {\n  return f(n + 1)\n}\nf(0)\n", ""], EN);
check("endless recursion stops with a message", !r.ok && !r.crashed && r.text.includes("nested too deeply"), r.text);

const depth = (n) => `fn g(x) {\n  return x\n}\nfn depth(n) {\n  if n == 0 {\n    return [0]\n  }\n  return [g(g(1 + len(depth(n - 1))))]\n}\nprint(len(depth(${n})))\n`;
r = await call("run", [depth(290), ""], EN);
check("recursion 290 deep works", r.ok && r.text === "1\n", r.text);
r = await call("run", [depth(5000), ""], EN);
check("recursion deeper than the page allows stops with a message", !r.ok && !r.crashed && r.text.includes("(300 levels)"), r.text);

r = await call("run", ["名前 = 入力(\"お名前は？ \")\n表示(\"こんにちは、{名前}さん\")\n", "花子\n"], EN);
check("input reads the page's lines", r.ok && r.text === "お名前は？ 花子\nこんにちは、花子さん\n", r.text);

r = await call("run", ["t = now()\nprint(t.year >= 2024)\nx = random()\nprint(x >= 0 and x < 1)\nsleep(2 s)\nprint(\"done\")\n", ""], EN);
check("clock, random numbers and sleep work in a page", r.ok && r.text === "true\ntrue\ndone\n", r.text);

r = await call("run", ["print(read_text(\"a.txt\"))\n", ""], EN);
check("files stay closed", !r.ok && !r.crashed, r.text);

r = await call("explain", ["表示(0.1 + 0.2)\n"], EN);
check("explain in Japanese for Japanese code", r.ok && r.text.startsWith("このプログラム（1 行、書かれている言語: 日本語）"), r.text);

r = await call("run", ["imprimir(totl)\n", ""], EN);
check("a Spanish program gets Spanish messages", !r.ok && r.text.startsWith("error[nombre]: «totl» no está definido") && r.text.includes("--> programa:1:10"), r.text);

// The page marks errors, warnings and places in every language's words.
const messages = readFileSync(join(here, "../src/messages.txt"), "utf8").replace(/\r\n/g, "\n");
const page = readFileSync(join(here, "page.html"), "utf8");
for (const key of ["error", "warning", "program"]) {
  const block = messages.split("\n\n").find((b) => b.split("\n").includes(`en: ${key}`)) || "";
  const words = block.split("\n").filter((l) => /^[a-z]{2}: /.test(l)).map((l) => l.slice(4));
  const missing = words.filter((w) => !page.includes(`"${w}"`));
  check(`the page knows every language's word for "${key}"`, words.length === 7 && missing.length === 0, `missing: ${missing.join(" ")}`);
}

r = await call("run", ["print(\"after a crash, the next run still works\")\n", ""], EN);
check("still running after everything above", r.ok, r.text);

if (failures) {
  console.log(`\n${failures} failed`);
  process.exit(1);
}
console.log("\nall passed");
