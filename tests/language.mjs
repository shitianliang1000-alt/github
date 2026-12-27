#!/usr/bin/env node
// Tests language/, the part of Lang that reads programs in seven languages
// and answers the questions of an editor. It is written in Lang.
//
//   node tests/language.mjs build/stage3.wasm
//
// tests/editor has questions and answers, one topic per file:
//
//   === what this shows
//   ? help en
//   print(to‸tal)
//   ---
//   1:7-1:12
//   'total' is defined on line 1
//
// A question names the language of the person reading; the sign ‸ is the
// cursor, and ⎵ a space in what a question is given besides the program. The
// answers of the program are JSON, and written here so that people can read
// them. With --write, answers that are missing are filled in, to be read
// through before they are kept.
//
// Then the examples and the tests are translated into all seven languages:
// none may change what it means. After that come checks of the tables:
// language/words.lang is what language/make_words.lang writes, and
// docs/units.md what language/make_units.lang writes, the letters are those
// of Unicode, and the examples have no problems.

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inMemory, run } from "../host/lang.mjs";

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const write = process.argv.includes("--write");
const compiler = new WebAssembly.Module(
  readFileSync(process.argv.slice(2).find((a) => !a.startsWith("--"))),
);
let failed = 0;
let passed = 0;

function check(name, good, more = "") {
  if (good) {
    passed += 1;
  } else {
    failed += 1;
    console.log(`FAIL ${name}${more && "\n" + more}`);
  }
}

// ------------------------------------------------- running programs

// The files of the repository, by their names from its root, and `more`.
// What programs write stays in memory.
function filesWith(more = {}) {
  const memory = inMemory(more);
  const known = (name) => {
    if (!memory.exists(name) && existsSync(resolve(root, name))) {
      memory.contents[name] = readFileSync(resolve(root, name));
    }
    return name;
  };
  return {
    contents: memory.contents,
    read: (name) => memory.read(known(name)),
    exists: (name) => memory.exists(known(name)),
    write: memory.write,
  };
}

function start(module, args, files) {
  const out = [];
  const code = run(module, { args, write: (fd, bytes) => out.push(Buffer.from(bytes)), files });
  const text = Buffer.concat(out).toString();
  if (code !== 0) {
    throw new Error(`exit ${code}: ${text}`);
  }
  return text;
}

function compile(main, more) {
  const files = filesWith(more);
  start(compiler, [main, "out.wasm", "--runtime", "runtime"], files);
  return new WebAssembly.Module(files.contents["out.wasm"]);
}

const engine = compile("language/main.lang");

function ask(question, language, place, program, ...more) {
  return JSON.parse(start(engine, [question, language, String(place), program, ...more], inMemory()));
}

// ---------------------------------------------- answers to be read

const COLORS = {
  k: "keyword", l: "constant", n: "number", u: "unit", s: "text", i: "brace",
  c: "comment", b: "built-in", f: "function", t: "class", m: "module",
  p: "particle", e: "wrong",
};
const MOST = 6;

function position(program, at) {
  const lines = program.slice(0, at).split("\n");
  return `${lines.length}:${lines.at(-1).length + 1}`;
}

function range(program, part) {
  return `${position(program, part.from)}-${position(program, part.to)}`;
}

const shown = {
  colors: (answer, program) =>
    answer.map(([from, to, color]) => `${COLORS[color]} ${program.slice(from, to)}`),
  swatches: (answer, program) =>
    answer.map(([from, to, color]) => `${range(program, { from, to })} ${color}`),
  problems: (answer, program) =>
    answer.flatMap((p) => [
      `${range(program, p)} ${p.level} ${p.kind}: ${p.message}`,
      ...(p.hint === null ? [] : [`  ${p.hint}`]),
      ...p.fixes.map((f) => `  ${range(program, f)} becomes ${JSON.stringify(f.text)}`),
    ]),
  mend: (answer) => [`${answer.changes} changes`, answer.text],
  complete: (answer, program) => [
    range(program, answer),
    ...answer.items.slice(0, MOST).map((i) => {
      const [from, to] = i.select;
      const insert = `${i.insert.slice(0, from)}«${i.insert.slice(from, to)}»${i.insert.slice(to)}`;
      return [i.kind, i.label, insert, i.detail, i.doc, i.head].filter((s) => s !== "")
        .map((s) => s.replaceAll("\n", "⏎")).join(" | ");
    }),
    ...(answer.items.length > MOST ? [`and ${answer.items.length - MOST} more`] : []),
  ],
  help: (answer, program) => (answer === null ? [] : [range(program, answer), answer.text]),
  signature: (answer) => (answer === null ? [] : [
    ...answer.shapes.map(({ label, params }, i) => {
      if (i !== answer.shape || answer.active >= params.length) return label;
      const [from, to] = params[answer.active];
      return `${label.slice(0, from)}«${label.slice(from, to)}»${label.slice(to)}`;
    }),
    ...(answer.doc === "" ? [] : [answer.doc]),
  ]),
  definition: (answer, program) =>
    (answer === null ? [] : [`${range(program, answer)} ${program.slice(answer.from, answer.to)}`]),
  symbols: function list(answer, program, indent = "") {
    return answer.flatMap((s) => [
      `${indent}${s.kind} ${s.name}, ${range(program, s)}`,
      ...list(s.inside, program, indent + "  "),
    ]);
  },
  language: (answer) => [answer ?? "nobody can tell"],
  needs: (answer) => [Object.keys(answer).filter((k) => answer[k]).join(", ") || "nothing"],
  explain: ({ text, missing, problem }) => (problem ? mistake(problem)
    : [...text.split("\n"), ...missing.map((file) => `missing: ${file}`)]),
  translate: ({ text, problem }) => (problem ? mistake(problem) : text.split("\n")),
};

function mistake({ line, col, message, hint }) {
  return [`${line}:${col} ${message}`, ...(hint ? [`  ${hint}`] : [])];
}

for (const file of readdirSync(join(root, "tests/editor")).sort()) {
  const path = join(root, "tests/editor", file);
  const [head, ...tests] = readFileSync(path, "utf8").split(/^=== /m);
  const done = tests.map((test) => {
    const [title, first] = test.split("\n");
    const [body, want] = test.slice(title.length + first.length + 2).split(/^---\n/m);
    const [, question, language, ...more] = first.split(" ").map((s) => s.replaceAll("⎵", " "));
    const program = body.replace(/\n$/, "");
    const place = Math.max(program.indexOf("‸"), 0);
    const answer = ask(question, language, place, program.replace("‸", ""), ...more);
    const got = shown[question](answer, program.replace("‸", ""))
      .map((l) => l + "\n").join("");
    if (write && want.trim() === "") {
      return `${title}\n${first}\n${body}---\n${got}\n`;
    }
    check(`${file}: ${title}`, got.trimEnd() === want.trimEnd(), `got:\n${got}`);
    return test;
  });
  if (write) {
    writeFileSync(path, [head, ...done].join("=== ").trimEnd() + "\n");
  }
}

// ------------------------------------------------- translating

{
  // A translation into any of the seven languages means what the program does
  // (tests/meaning.lang). The programs are the examples and the tests.
  const more = {};
  const paths = [];
  const read = (file) => readFileSync(join(root, file), "utf8");
  for (const folder of ["examples", "examples/windows", "tests/core"]) {
    for (const name of readdirSync(join(root, folder)).sort()) {
      if (name.endsWith(".lang")) paths.push(`${folder}/${name}`);
    }
  }
  for (const file of readdirSync(join(root, "tests/cases")).sort()) {
    read(`tests/cases/${file}`).split(/^=== /m).slice(1).forEach((part, n) => {
      const body = part.slice(part.indexOf("\n") + 1).split(/^---$/m)[0];
      const [main, ...others] = body.split(/^\+\+\+ /m);
      const at = `cases/${file.replace(".txt", "")}/${n}`;
      more[`${at}/main.lang`] = main;
      for (const other of others) {
        const end = other.indexOf("\n");
        more[`${at}/${other.slice(0, end).trim()}`] = other.slice(end + 1);
      }
      paths.push(`${at}/main.lang`);
    });
  }
  const out = start(compile("tests/meaning.lang"), paths, filesWith(more));
  const last = out.trimEnd().split("\n").at(-1);
  console.log(last);
  check("translating keeps the meaning", !out.startsWith("FAIL") && !out.includes("\nFAIL"),
    out.slice(0, 2000));
}

// ------------------------------------------------------- the tables

for (const [made, maker] of [["language/words.lang", "language/make_words.lang"],
  ["docs/units.md", "language/make_units.lang"]]) {
  const files = filesWith();
  start(compile(maker), [], files);
  check(`${made} is up to date: lang --allow ${maker}`,
    readFileSync(join(root, made)).equals(Buffer.from(files.contents[made] ?? "")));
}

{
  // The functions for matrices that the compiler has are those of the table,
  // and their examples give what the table says.
  const table = readFileSync(join(root, "language/matrices.lang"), "utf8");
  const shows = [...table.matchAll(/example: "(.*)", result: "(.*)"/g)];
  const files = filesWith({ "all.lang": shows.map((s) => `print(${s[1]})\n`).join("") });
  start(compiler, ["all.lang", "all.wasm", "--runtime", "runtime"], files);
  const out = start(new WebAssembly.Module(files.contents["all.wasm"]), [], inMemory());
  const want = shows.map((s) => s[2] + "\n").join("");
  check("the examples of language/matrices.lang", out === want, `got:\n${out}`);
  const [compiled] = readFileSync(join(root, "compiler/tables.lang"), "utf8")
    .split("let WITH_MATRICES");
  const have = [...compiled.matchAll(/^ {2}(\w+): \{"\d": "matrix\./gm)]
    .map((m) => m[1]).sort();
  const know = [...table.matchAll(/name: "(\w+)"/g)].map((m) => m[1]).sort();
  check("language/matrices.lang has the functions of the compiler", `${have}` === `${know}`,
    `the compiler: ${have}\nthe table: ${know}`);
}

{
  // Node.js may know another version of Unicode: characters that are new
  // there or here do not count. (The file is also imported by a name that
  // starts at the root of the disk here.)
  const module = compile("letters.lang", {
    "letters.lang": `import "/lib/letters.lang"
for n in 0..1114111 {
  if letters.is_letter(n) { print("L", n) }
  if letters.is_number(n) { print("N", n) }
}
`,
    "/lib/letters.lang": readFileSync(join(root, "language/letters.lang")),
  });
  const ours = { L: new Set(), N: new Set() };
  for (const line of start(module, [], inMemory()).trimEnd().split("\n")) {
    ours[line[0]].add(Number(line.slice(2)));
  }
  const same = process.versions.unicode === "17.0";
  const wrong = [];
  for (let n = 0; n < 0x110000; n += 1) {
    if (n >= 0xd800 && n < 0xe000) continue;
    const c = String.fromCodePoint(n);
    if (!same && /\p{Cn}/u.test(c)) continue;
    const letter = /\p{Alphabetic}/u.test(c);
    const number = !letter && /\p{N}/u.test(c);
    if (letter !== ours.L.has(n) || number !== ours.N.has(n)) {
      wrong.push(n.toString(16));
    }
  }
  check(`letters of Unicode ${process.versions.unicode}`,
    same ? wrong.length === 0 : wrong.length < 10000, wrong.slice(0, 20).join(" "));
}

for (const folder of ["examples", "examples/windows"]) {
  for (const file of readdirSync(join(root, folder)).filter((f) => f.endsWith(".lang"))) {
    const program = readFileSync(join(root, folder, file), "utf8");
    const found = ask("problems", "en", 0, program);
    check(`${folder}/${file} has no problems`, found.length === 0, JSON.stringify(found));
  }
}

console.log(`language: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
