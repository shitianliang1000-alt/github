// Builds the VS Code extension into the folder dist/ beside this file.
//
//   node editors/vscode/build.mjs [folder of the compiler]
//
// `sh bootstrap/build.sh` makes the compiler; the default folder is build.
//
// VS Code can open the folder at once:
//   code --extensionDevelopmentPath=editors/vscode/dist
// and this packs it into one file, lang-0.1.0.vsix:
//   cd editors/vscode/dist && npx @vscode/vsce@4.1.1 package --no-dependencies

import { execFileSync } from "node:child_process";
import {
  cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync,
} from "node:fs";
import { join, resolve } from "node:path";
import { bundle, pageFile, root } from "../../web/tools.mjs";

const here = join(root, "editors/vscode");
const dist = join(here, "dist");
const [compiler, command] = ["stage3.wasm", "lang.wasm"]
  .map((name) => resolve(process.argv[2] ?? join(root, "build"), name));
for (const file of [compiler, command]) {
  if (!existsSync(file)) {
    console.error(`${file} is missing; sh bootstrap/build.sh makes it.`);
    process.exit(1);
  }
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });

// ------------------------------------------------- what is written in Lang

const lang = (...args) => execFileSync(process.execPath, [join(root, "host/run.mjs"), "--allow", ...args], {
  cwd: root, stdio: "inherit",
});
lang(compiler, "language/main.lang", join(dist, "language.wasm"));
// The lang command, which compiles programs in all seven languages.
cpSync(command, join(dist, "compiler.wasm"));
const runtime = {};
for (const name of readdirSync(join(root, "runtime")).filter((f) => f.endsWith(".lang"))) {
  runtime[`runtime/${name}`] = readFileSync(join(root, "runtime", name), "utf8");
}
writeFileSync(join(dist, "runtime.json"), JSON.stringify(runtime));

// ----------------------------------------------------- the glue, JavaScript

// As VS Code wants a script: in one file.
const script = (main) => bundle(join(here, main), (first) =>
  `\nif (typeof module === "object") module.exports = ${first};\n`);
writeFileSync(join(dist, "extension.js"), script("src/extension.js"));
writeFileSync(join(dist, "worker.js"), script("src/worker.js"));

// ------------------------------------------------- the page of the windows

// The page that browsers get (compiler/page.lang), dark when VS Code is.
const DARK = /@media \(prefers-color-scheme: dark\) \{\n  (:root|\.tinted) \{/g;
const BY_NIGHT = "html:has(> .vscode-dark, > .vscode-high-contrast:not(.vscode-high-contrast-light))";
const style = pageFile("window.css");
if (style.match(/color-scheme: dark/g).length !== style.match(DARK).length) {
  throw new Error("window.css has its dark colors elsewhere");
}
const parts = {
  policy: "default-src 'none'; script-src 'nonce-{{nonce}}'; style-src 'unsafe-inline'; img-src data:",
  title: "Lang",
  style: style.replace(DARK, (_, what) => `@media all {\n  ${BY_NIGHT}${what === ":root" ? "" : ` ${what}`} {`)
    + readFileSync(join(here, "src/page.css"), "utf8"),
  program: "",
  script: `${pageFile("window.js").replace(/^export /gm, "")}\n${readFileSync(join(here, "src/page.js"), "utf8")}`,
};
const html = Object.entries(parts)
  .reduce((made, [name, text]) => made.replace(`{{${name}}}`, () => text), pageFile("window.html"))
  .replace('<script type="module">', '<script type="module" nonce="{{nonce}}">');
writeFileSync(join(dist, "window.html"), html);

// ------------------------------------------------------- everything around

const text = JSON.parse(readFileSync(join(here, "text.json"), "utf8"));
const LOCALES = {
  en: [""], ja: [".ja"], zh: [".zh-cn", ".zh-tw"], ko: [".ko"], es: [".es"], fr: [".fr"],
  pt: [".pt-br"],
};
const asked = [...readFileSync(join(here, "package.json"), "utf8").matchAll(/"%([\w.]+)%"/g)];
for (const [language, locales] of Object.entries(LOCALES)) {
  const words = Object.fromEntries(asked.map(([, key]) => [key, text[key][language]]));
  for (const locale of locales) {
    writeFileSync(join(dist, `package.nls${locale}.json`), JSON.stringify(words, null, 2) + "\n");
  }
}
for (const name of [
  "package.json", "language-configuration.json", "syntaxes", "README.md", "CHANGELOG.md",
]) {
  cpSync(join(here, name), join(dist, name), { recursive: true });
}
cpSync(join(here, "assets/icon.png"), join(dist, "icon.png"));
cpSync(join(here, "assets/icon.svg"), join(dist, "file.svg"));
const licenses = ["LICENSE-MIT", "LICENSE-APACHE"].map((f) => readFileSync(join(root, f), "utf8"));
writeFileSync(join(dist, "LICENSE.txt"),
  "Lang may be used under either of these two licenses, whichever you prefer.\n\n"
  + licenses.join(`\n${"-".repeat(78)}\n\n`));

writeFileSync(join(dist, ".vscodeignore"), "# Everything here belongs to the extension.\n");

const size = readdirSync(dist, { recursive: true }).map((f) => statSync(join(dist, f)))
  .reduce((sum, s) => sum + (s.isFile() ? s.size : 0), 0);
console.log(`editors/vscode/dist: ${(size / 1024).toFixed(0)} KB`);
