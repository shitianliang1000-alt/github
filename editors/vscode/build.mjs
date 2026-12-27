// Builds the VS Code extension into the folder dist/ beside this file.
//
//   node editors/vscode/build.mjs [folder of the compiler]
//
// `sh bootstrap/build.sh` makes the compiler; the default folder is build.
// Besides Node.js this needs Rust, for the playground's module (web/).
//
// VS Code can open the folder at once:
//   code --extensionDevelopmentPath=editors/vscode/dist
// and this packs it into one file, lang-0.1.0.vsix:
//   cd editors/vscode/dist && npx @vscode/vsce@4.1.1 package --no-dependencies

import { execFileSync } from "node:child_process";
import {
  cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync,
} from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { buildModule } from "../../web/module.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "../..");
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
cpSync(buildModule(), join(dist, "lang_web.wasm"));

// ----------------------------------------------------- the glue, JavaScript

// Puts a module and all that it imports into one file, as VS Code wants it.
// Every module becomes a function that gives what the module exports. This
// knows the few forms of import and export that the sources use.
function bundle(main) {
  const done = new Map();
  const parts = [];
  function add(file) {
    if (done.has(file)) return done.get(file);
    const name = `module${done.size + 1}`;
    done.set(file, name);
    const text = readFileSync(file, "utf8");
    if (file.endsWith(".json")) {
      parts.push(`const ${name} = { default: ${JSON.stringify(JSON.parse(text))} };`);
      return name;
    }
    const given = [];
    const code = text
      .replace(/^import \* as (\w+) from "vscode";$/gm, 'const $1 = require("vscode");')
      .replace(/^import (?:\* as )?(\w+|\{[^}]*\}) from "(node:\w+)";$/gm,
        (_, names, from) => `const ${names} = fromNode("${from}");`)
      .replace(/^import (\w+) from "(\..*)" with \{ type: "json" \};$/gm,
        (_, local, from) => `const { default: ${local} } = ${add(resolve(dirname(file), from))};`)
      .replace(/^import (\{[^}]*\}) from "(\..*)";$/gm,
        (_, names, from) => `const ${names} = ${add(resolve(dirname(file), from))};`)
      .replace(/^export ((?:async )?function|const|let|class) (\w+)/gm, (_, kind, exported) => {
        given.push(exported);
        return `${kind} ${exported}`;
      });
    const left = code.match(/^(import|export)\b.*$/m);
    if (left) throw new Error(`${file}: the bundle does not know this form: ${left[0]}`);
    parts.push(`// ${relative(root, file).replaceAll("\\", "/")}\n`
      + `const ${name} = (() => {\n${code}\nreturn { ${given.join(", ")} };\n})();`);
    return name;
  }
  const last = add(join(here, main));
  // What VS Code runs in a web page has no parts of Node.js, and asks for none.
  const fromNode = parts.some((part) => part.includes("fromNode("))
    ? 'const fromNode = (name) => (typeof require === "function" ? require(name) : {});\n\n' : "";
  return `"use strict";\n${fromNode}${parts.join("\n\n")}\n\nif (typeof module === "object") `
    + `module.exports = ${last};\n`;
}
writeFileSync(join(dist, "extension.js"), bundle("src/extension.js"));
writeFileSync(join(dist, "worker.js"), bundle("src/worker.js"));

// ------------------------------------------------- the page of the windows

// The page that browsers get (compiler/page.lang), dark when VS Code is.
const page = (name) => readFileSync(join(root, "runtime/page", name), "utf8");
const DARK = /@media \(prefers-color-scheme: dark\) \{\n  (:root|\.tinted) \{/g;
const BY_NIGHT = "html:has(> .vscode-dark, > .vscode-high-contrast:not(.vscode-high-contrast-light))";
const style = page("window.css");
if (style.match(/color-scheme: dark/g).length !== style.match(DARK).length) {
  throw new Error("window.css has its dark colors elsewhere");
}
const parts = {
  policy: "default-src 'none'; script-src 'nonce-{{nonce}}'; style-src 'unsafe-inline'; img-src data:",
  title: "Lang",
  style: style.replace(DARK, (_, what) => `@media all {\n  ${BY_NIGHT}${what === ":root" ? "" : ` ${what}`} {`)
    + readFileSync(join(here, "src/page.css"), "utf8"),
  program: "",
  script: `${page("window.js").replace(/^export /gm, "")}\n${readFileSync(join(here, "src/page.js"), "utf8")}`,
};
const html = Object.entries(parts)
  .reduce((made, [name, text]) => made.replace(`{{${name}}}`, () => text), page("window.html"))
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
