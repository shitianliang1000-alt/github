// Builds the playground: one page with everything in it, web/dist/index.html.
//
//   node web/build.mjs [folder of the compiler]
//
// `sh bootstrap/build.sh` makes the compiler; the default folder is build.
// tests/playground.mjs tries the page out in a browser. Beside it are the osumium
// command and its files for other pages, as docs/javascript.en.md shows:
// osumium.wasm and runtime.json.

import { execFileSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { gzipSync } from "node:zlib";
import { EXAMPLES, FIRST } from "./examples.mjs";
import { bundle, root } from "./tools.mjs";

const here = join(root, "web");
const dist = join(here, "dist");
const [compiler, command] = ["stage3.wasm", "osumium.wasm"]
  .map((name) => resolve(process.argv[2] ?? join(root, "build"), name));
for (const file of [compiler, command]) {
  if (!existsSync(file)) {
    console.error(`${file} is missing; sh bootstrap/build.sh makes it.`);
    process.exit(1);
  }
}
mkdirSync(dist, { recursive: true });
const read = (name) => readFileSync(join(root, name), "utf8");
const text = JSON.parse(read("web/text.json"));

// ------------------------------------------------- what is written in Osumium

// What answers the editor's questions.
const language = join(dist, "language.wasm");
execFileSync(process.execPath, [
  join(root, "host/run.mjs"), "--allow", compiler, "language/main.os", language,
], { cwd: root, stdio: "inherit" });

// The files that the osumium command needs for programs, and for pages with
// windows.
const files = { "runtime/../host/osumium.mjs": read("host/osumium.mjs") };
for (const folder of ["runtime", "runtime/page"]) {
  for (const { name } of readdirSync(join(root, folder), { withFileTypes: true }).filter((f) => f.isFile())) {
    files[`${folder}/${name}`] = read(`${folder}/${name}`);
  }
}

writeFileSync(join(dist, "runtime.json"), JSON.stringify(files));
copyFileSync(command, join(dist, "osumium.wasm"));

// ------------------------------------------------------------ the examples

const programs = {};
for (const { group, name, title, for: readers, files: names = [] } of EXAMPLES) {
  const folder = join("examples", name, "..");
  const isText = (file) => /\.(csv|svg|txt|os)$/.test(file);
  programs[name] = {
    program: read(join("examples", name)), title: text[title], group, for: readers,
    files: Object.fromEntries(names.filter(isText).map((file) => [file, read(join(folder, file))])),
    photos: Object.fromEntries(names.filter((file) => !isText(file))
      .map((file) => [file, readFileSync(join(root, folder, file)).toString("base64")])),
  };
}
const examples = {
  programs, first: FIRST,
  groups: ["g.windows", "g.text"].map((group) =>
    [group, Object.keys(programs).filter((name) => programs[name].group === group)]),
  languages: {
    en: "English", ja: "日本語", zh: "中文", ko: "한국어", es: "Español", fr: "Français", pt: "Português",
  },
};

// --------------------------------------------------------------- the words

// Each word that the page uses is in text.json, in every language, and no
// others are.
const sources = [
  read("web/page.html"),
  ...readdirSync(join(here, "src")).filter((name) => name.endsWith(".js")).map((name) => read(`web/src/${name}`)),
].join("\n");
const used = new Set([
  "about", ...EXAMPLES.flatMap(({ title, group }) => [title, group]),
  ...Array.from(sources.matchAll(/\bdata-(?:t|label|sample)="([\w.]+)"|\bsay\("([\w.]+)"/g), ([, a, b]) => a ?? b),
]);
const wrong = [
  ...[...used].filter((key) => !text[key]).map((key) => `${key} is missing`),
  ...Object.keys(text).filter((key) => !used.has(key)).map((key) => `${key} is not used`),
  ...Object.entries(text).flatMap(([key, words]) => Object.keys(examples.languages)
    .filter((language) => !words[language]?.trim()).map((language) => `${key} is missing in ${language}`)),
];
if (wrong.length > 0) {
  console.error(`web/text.json: ${wrong.join(", ")}`);
  process.exit(1);
}

// ---------------------------------------------------------------- the page

const packed = (id, data) => `<script type="application/octet-stream" id="${id}">`
  + `${gzipSync(data, { level: 9 }).toString("base64")}</script>`;
const parts = {
  about: text.about.en,
  style: read("web/src/style.css"),
  data: [
    packed("language", readFileSync(language)),
    packed("command", readFileSync(command)),
    packed("files", JSON.stringify({ "frame.js": read("web/src/frame.js"), ...files })),
    // "<" is written otherwise, so that nothing can end the element.
    `<script type="application/json" id="examples">${JSON.stringify(examples).replaceAll("<", "\\u003c")}</script>`,
  ].join("\n"),
  // Its workers have the same script.
  script: bundle(join(here, "src/main.js"), (main) =>
    `if (typeof document === "object") ${main}.startPage();\nelse ${main}.serveHere();`)
    .replaceAll("</script", "<\\/script"),
};
let page = read("web/page.html");
for (const [name, value] of Object.entries(parts)) {
  if (page.split(`{{${name}}}`).length !== 2) throw new Error(`page.html must have {{${name}}} once`);
  page = page.replace(`{{${name}}}`, () => value);
}
writeFileSync(join(dist, "index.html"), page);
console.log(`web/dist/index.html: ${(Buffer.byteLength(page) / 1024).toFixed(0)} KB`);
