// Runs the JavaScript shown in docs/javascript.en.md and docs/javascript.ja.md,
// with the files it needs next to it, and checks what the pages say it gives.
//
//   node tests/javascript.mjs build/stage3.wasm [lang_web.wasm]
//
// Without lang_web.wasm (node web/build.mjs makes it), the part about handing
// over the text of a program is left out.
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const [compiler, engine] = process.argv.slice(2);
if (!compiler) {
  console.error("usage: node tests/javascript.mjs compiler.wasm [lang_web.wasm]");
  process.exit(2);
}
const dir = mkdtempSync(join(tmpdir(), "lang-js-"));
let failed = 0;
const check = (name, got, want) => {
  const ok = got === want;
  if (!ok) failed += 1;
  console.log(ok ? `ok   ${name}` : `FAIL ${name}\n--- got ---\n${got}\n--- want ---\n${want}`);
};
// A page's fetch reads files that lie next to the page.
const fetchHere = `import { readFileSync } from "node:fs";
globalThis.fetch = async (name) => new Response(readFileSync(new URL(name, import.meta.url)),
  { headers: { "content-type": "application/wasm" } });
`;
const node = (name, code) => {
  writeFileSync(join(dir, name), code);
  return execFileSync(process.execPath, [join(dir, name)], { encoding: "utf8" });
};

try {
  copyFileSync(join(root, "host/lang.mjs"), join(dir, "lang.mjs"));
  copyFileSync(join(root, "web/engine.js"), join(dir, "engine.js"));
  if (engine) copyFileSync(engine, join(dir, "lang_web.wasm"));
  for (const page of ["docs/javascript.en.md", "docs/javascript.ja.md"]) {
    const text = readFileSync(join(root, page), "utf8").replaceAll("\r\n", "\n");
    const blocks = (kind) => [...text.matchAll(new RegExp("```" + kind + "\n([^]*?)```", "g"))].map((m) => m[1]);
    const js = (words) => blocks("js").find((b) => words.every((w) => b.includes(w)));

    writeFileSync(join(dir, "hello.lang"), blocks("lang")[0]);
    execFileSync(process.execPath, [
      join(root, "host/run.mjs"), "--allow", compiler, join(dir, "hello.lang"), join(dir, "hello.wasm"),
    ]);
    const show = `console.log(code, output, decoder.decode(files.contents["out.txt"]));\n`;
    check(`${page}: a compiled program`,
      node("compiled.mjs", fetchHere + js(["run(module", "Hanako"]) + show),
      "0 Hello, Hanako!\nfrom JavaScript\n written by Lang\n");
    if (engine) {
      check(`${page}: the text of a program`, node("engine.mjs", fetchHere + js(["langEngine", "fetch"])), "0.3\n\n");
    }
  }
} finally {
  rmSync(dir, { recursive: true, force: true });
}
if (failed) process.exit(1);
