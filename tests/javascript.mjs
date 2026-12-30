// Runs the JavaScript shown in docs/javascript.en.md and docs/javascript.ja.md,
// with the files it needs next to it, and checks what the pages say it gives.
//
//   node tests/javascript.mjs build/stage3.wasm [web/dist]
//
// Without the folder that `node web/build.mjs` makes, the part about handing
// over the text of a program is left out.
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const [compiler, dist] = process.argv.slice(2);
if (!compiler) {
  console.error("usage: node tests/javascript.mjs compiler.wasm [web/dist]");
  process.exit(2);
}
const dir = mkdtempSync(join(tmpdir(), "osumium-js-"));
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
  return execFileSync(process.execPath, [name], { encoding: "utf8", cwd: dir });
};

try {
  copyFileSync(join(root, "host/osumium.mjs"), join(dir, "osumium.mjs"));
  copyFileSync(join(root, "host/command.mjs"), join(dir, "command.mjs"));
  if (dist) for (const name of ["osumium.wasm", "runtime.json"]) copyFileSync(join(dist, name), join(dir, name));
  for (const page of ["docs/javascript.en.md", "docs/javascript.ja.md"]) {
    const text = readFileSync(join(root, page), "utf8").replaceAll("\r\n", "\n");
    const blocks = (kind) => [...text.matchAll(new RegExp("```" + kind + "\n([^]*?)```", "g"))].map((m) => m[1]);
    const js = (words) => blocks("js").find((b) => words.every((w) => b.includes(w)));

    writeFileSync(join(dir, "hello.os"), blocks("osumium")[0]);
    execFileSync(process.execPath, [
      join(root, "host/run.mjs"), "--allow", compiler, join(dir, "hello.os"), join(dir, "hello.wasm"),
    ]);
    const show = `console.log(code, output, decoder.decode(files.contents["out.txt"]));\n`;
    check(`${page}: a compiled program`,
      node("compiled.mjs", fetchHere + js(["run(module", "Hanako"]) + show),
      "0 Hello, Hanako!\nfrom JavaScript\n written by Osumium\n");
    if (dist) {
      const code = js(["osumiumCommand", "fetch"]);
      check(`${page}: the text of a program`, node("text.mjs", fetchHere + code), "0.3\n\n");
      const [inNode] = blocks("js").filter((b) => b.includes("readFile("));
      check(`${page}: the same in Node.js`, node("node.mjs", `${inNode}
        import { osumiumCommand } from "./command.mjs";
        const osumium = osumiumCommand(module, runtime);
        const program = 'needs files.read "."\\nneeds files.write "."\\nname = input()\\n' +
          'write_text("b.txt", read_text("a.txt") + name)\\ntest "2 + 3" { expect 2 + 3 == 5 }\\n';
        const files = { "a.os": program, "a.txt": "Hello, " };
        const run = osumium(["--allow", "a.os"], { files, input: ["Ada"] });
        console.log(osumium(["a.os"], { files }).code, run.code, new TextDecoder().decode(run.files["b.txt"]));
        console.log(osumium(["test", "--allow", "a.os"], { files }).output.includes("1 passed"),
          osumium(["translate", "b.os", "--to", "ja"], { files: { "b.os": "print(1)" } }).output.trim(),
          osumium(["check", "b.os"], { files: { "b.os": "pritn(1)" }, language: "ja" }).output.includes("もしかして: print"),
          osumium(["explain", "b.os"], { files: { "b.os": "print(1)" } }).code);
      `), "3 0 Hello, Ada\ntrue 表示(1) true 0\n");
    }
  }
} finally {
  rmSync(dir, { recursive: true, force: true });
}
if (failed) process.exit(1);
