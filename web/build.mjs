// Builds the playground: one self-contained page, web/dist/index.html.
//   node web/build.mjs           build the WebAssembly module and the page
//   node web/build.mjs --check   then also run web/test.mjs on the module
// It needs Rust with the wasm32-unknown-unknown target:
//   rustup target add wasm32-unknown-unknown
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
execFileSync("cargo", ["build", "--release", "--target", "wasm32-unknown-unknown"], { cwd: here, stdio: "inherit" });
// Cargo says where it built the module (CARGO_TARGET_DIR may move it).
const meta = JSON.parse(
  execFileSync("cargo", ["metadata", "--format-version", "1", "--no-deps"], { cwd: here, encoding: "utf8" }),
);
const wasmPath = join(meta.target_directory, "wasm32-unknown-unknown/release/kotoba_web.wasm");
if (process.argv.includes("--check")) {
  execFileSync(process.execPath, [join(here, "test.mjs"), wasmPath], { stdio: "inherit" });
}

const examples = {};
const exDir = join(here, "../examples");
for (const f of readdirSync(exDir).filter((f) => f.endsWith(".ktb")).sort()) {
  examples[f] = readFileSync(join(exDir, f), "utf8");
}
// "<" is escaped so that no example can end the page's <script>.
const json = JSON.stringify(examples).replace(/</g, "\\u003c");
// The page's own words: text.json, checked to be JSON here.
const text = JSON.stringify(JSON.parse(readFileSync(join(here, "text.json"), "utf8"))).replace(/</g, "\\u003c");
const engine = readFileSync(join(here, "engine.js"), "utf8").replace(/^export /m, "");
const wasm = readFileSync(wasmPath).toString("base64");

let page = readFileSync(join(here, "page.html"), "utf8");
// Functions as replacements, so that "$" in the inserted text stays as it is.
for (const [mark, value] of [["/*ENGINE*/", engine], ['"__TEXT__"', text], ['"__EXAMPLES__"', json], ["__WASM__", wasm]]) {
  if (page.split(mark).length !== 2) throw new Error(`page.html must hold ${mark} once`);
  page = page.replace(mark, () => value);
}
mkdirSync(join(here, "dist"), { recursive: true });
writeFileSync(join(here, "dist/index.html"), page);
console.log(`web/dist/index.html: ${(page.length / 1024).toFixed(0)} KB (WebAssembly ${(wasm.length * 3 / 4 / 1024).toFixed(0)} KB)`);
