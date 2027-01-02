#!/usr/bin/env node
// Tests language/, the part of Osumium that reads programs in seven languages
// and answers the questions of an editor. It is written in Osumium.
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
// them. ⟨200b⟩ is the character with this number (tests/characters.mjs). With --write, answers that are missing are filled in, to be read
// through before they are kept.
//
// What the library of an editor has is put into programs in all seven
// languages, and none may have a problem then.
//
// Then the examples and the tests are translated into all seven languages:
// none may change what it means. After that come checks of the tables:
// the files that programs of language/ write (words.os, lesson.os,
// docs/units.md, docs/ai.*.md) are what these programs write now, the letters
// are those of Unicode, and the examples have no problems.

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inMemory, run } from "../host/osumium.mjs";
import { characters, visible } from "./characters.mjs";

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

const engine = compile("language/main.os");

function ask(question, language, place, program, ...more) {
  return JSON.parse(start(engine, [question, language, String(place), program, ...more], inMemory()));
}

// ---------------------------------------------- answers to be read

const LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"];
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
      return [i.kind, i.label, insert, i.detail, i.doc].filter((s) => s !== "")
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
  parts: ({ parts, looks, words, units, colors }) => [
    ...[...parts, looks].map((g) => `${g.title}: ${g.items.map((i) => i.name).join(", ")}`),
    ...words.map((g) => `${g.title}: ${g.items.map((i) => i.word).join(", ")}`),
    ...units.items.map((k) => `${units.title}, ${k.word}: ${k.items.map((i) => i.word).join(" ")}`),
    `${colors.title}: ${colors.items.map((i) => `${i.word} ${i.color}`).join(", ")}`,
  ],
  // What is selected is in « », and the next part goes to ‸.
  add: (answer, program) => {
    const { text, select: [from, to], after } = put(program, answer);
    return `${text.slice(0, from)}«${text.slice(from, to)}»${text.slice(to, after)}‸${text.slice(after)}`
      .split("\n");
  },
  look: (answer) => [answer ?? "there is no window"],
};

// The program after an answer of `add`.
function put(program, { edits, select, after }) {
  let text = program;
  for (const { from, to, text: more } of edits.toReversed()) {
    text = text.slice(0, from) + more + text.slice(to);
  }
  return { text, select, after };
}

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
    const program = characters(body.replace(/\n$/, ""));
    const place = Math.max(program.indexOf("‸"), 0);
    const answer = ask(question, language, place, program.replace("‸", ""), ...more);
    const got = shown[question](answer, program.replace("‸", ""))
      .map((l) => l + "\n").join("");
    if (write && want.trim() === "") {
      return `${title}\n${first}\n${body}---\n${visible(got)}\n`;
    }
    check(`${file}: ${title}`, got.trimEnd() === characters(want).trimEnd(), `got:\n${got}`);
    return test;
  });
  if (write) {
    writeFileSync(path, [head, ...done].join("=== ").trimEnd() + "\n");
  }
}

// ------------------------------------------------- translating

{
  // A translation into any of the seven languages means what the program does
  // (tests/meaning.os). The programs are the examples and the tests.
  const more = {};
  const paths = [];
  const read = (file) => readFileSync(join(root, file), "utf8");
  for (const folder of ["examples", "examples/windows", "tests/core"]) {
    for (const name of readdirSync(join(root, folder)).sort()) {
      if (name.endsWith(".os")) paths.push(`${folder}/${name}`);
    }
  }
  for (const file of readdirSync(join(root, "tests/cases")).sort()) {
    characters(read(`tests/cases/${file}`)).split(/^=== /m).slice(1).forEach((part, n) => {
      const body = part.slice(part.indexOf("\n") + 1).split(/^---$/m)[0];
      const [main, ...others] = body.split(/^\+\+\+ /m);
      const at = `cases/${file.replace(".txt", "")}/${n}`;
      more[`${at}/main.os`] = main;
      for (const other of others) {
        const end = other.indexOf("\n");
        more[`${at}/${other.slice(0, end).trim()}`] = other.slice(end + 1);
      }
      paths.push(`${at}/main.os`);
    });
  }
  const out = start(compile("tests/meaning.os"), paths, filesWith(more));
  const last = out.trimEnd().split("\n").at(-1);
  console.log(last);
  check("translating keeps the meaning", !out.startsWith("FAIL") && !out.includes("\nFAIL"),
    out.slice(0, 2000));
}

// The Japanese sentences mean what tests/sentences.txt says.
{
  const out = start(compile("tests/sentences.os"), [], filesWith());
  console.log(out.trimEnd().split("\n").at(-1));
  check("Japanese sentences", !out.startsWith("FAIL") && !out.includes("\nFAIL"), out.slice(0, 2000));
}

// ------------------------------------------------------- the tables

// Everything in the library goes into programs: the parts for windows one
// after another into one, twice, and the rest each into a program of its own.
for (const language of LANGUAGES) {
  const mistakes = [];
  const added = (program, place, id) => {
    const answer = ask("add", language, place, program, id);
    const now = answer.edits.toReversed()
      .reduce((text, { from, to, text: put }) => text.slice(0, from) + put + text.slice(to), program);
    const seen = ask("language", language, 0, now);
    for (const one of ask("problems", language, 0, now)) mistakes.push(`${id}: ${one.message}\n${now}`);
    if (seen !== null && seen !== language) mistakes.push(`${id}: seen as ${seen}\n${now}`);
    return [now, answer.after];
  };
  const all = ask("parts", language, 0, "", language);
  const ids = (groups) => groups.flatMap(({ items }) => items.map(({ id }) => id));
  const parts = ids(all.parts);
  let program = "";
  let place = 0;
  for (const id of [...parts, ...parts.filter((one) => one !== "part:window")]) {
    [program, place] = added(program, place, id);
  }
  for (const id of [...ids([all.looks]), ...ids(all.units.items), ...ids([all.colors]),
    ...ids(all.words).filter((one) => /^(block|sign):/.test(one))]) {
    // These have to be inside of a function or a loop.
    if (!/^sign:(return|break|continue|import)$/.test(id)) added("", 0, id);
  }
  check(`what the library has is right in ${language}`, mistakes.length === 0, mistakes.slice(0, 5).join("\n"));
}

{
  // Every message is in some program of ours, and every text that they have
  // translated is among the messages.
  const plain = (text) => text.replace(/\\(.)/g, (_, c) => (c === "n" ? "\n" : c));
  const messages = new Set([...readFileSync(join(root, "language/messages.txt"), "utf8")
    .matchAll(/^en: (.*)$/gm)].map((m) => plain(m[1])));
  const texts = new Set();
  const unknown = [];
  for (const folder of ["compiler", "language", "runtime"]) {
    for (const name of readdirSync(join(root, folder), { recursive: true })) {
      if (!name.endsWith(".os") || (folder === "language" && name === "words.os")) continue;
      // A long text is written as "…" + "…".
      const code = readFileSync(join(root, folder, name), "utf8").replace(/"\s*\+\n\s*"/g, "");
      for (const [, text] of code.matchAll(/"((?:[^"\\\n]|\\.)*)"/g)) texts.add(plain(text));
      for (const [, text] of code.matchAll(/\b(?:said|say|own_word)\("((?:[^"\\\n]|\\.)*)"/g)) {
        // Signs, and the word for a class, are the same in all languages.
        if (/^\W*$|^class$/.test(text) || messages.has(plain(text))) continue;
        unknown.push(`${folder}/${name}: ${text}`);
      }
    }
  }
  const unused = [...messages].filter((text) => !texts.has(text));
  check("every message is shown somewhere", unused.length === 0, unused.join("\n"));
  check("every text that is translated is a message", unknown.length === 0, unknown.join("\n"));
}

for (const [made, maker] of [["language/words.os", "language/make_words.os"],
  ["language/lesson.os", "language/make_words.os"], ["docs/units.md", "language/make_units.os"],
  ["docs/ai.ja.md", "language/make_ai.os"], ["docs/ai.en.md", "language/make_ai.os"]]) {
  const files = filesWith();
  start(compile(maker), [], files);
  check(`${made} is up to date: osumium --allow ${maker}`,
    readFileSync(join(root, made)).equals(Buffer.from(files.contents[made] ?? "")));
}

{
  // The functions for matrices that the compiler has are those of the table,
  // and their examples give what the table says.
  const table = readFileSync(join(root, "language/matrices.os"), "utf8");
  const shows = [...table.matchAll(/example: "(.*)", result: "(.*)"/g)];
  const files = filesWith({ "all.os": shows.map((s) => `print(${s[1]})\n`).join("") });
  start(compiler, ["all.os", "all.wasm", "--runtime", "runtime"], files);
  const out = start(new WebAssembly.Module(files.contents["all.wasm"]), [], inMemory());
  const want = shows.map((s) => s[2] + "\n").join("");
  check("the examples of language/matrices.os", out === want, `got:\n${out}`);
  const [compiled] = readFileSync(join(root, "compiler/tables.os"), "utf8")
    .split("let WITH_MATRICES");
  const have = [...compiled.matchAll(/^ {2}(\w+): \{"\d": "matrix\./gm)]
    .map((m) => m[1]).sort();
  const know = [...table.matchAll(/name: "(\w+)"/g)].map((m) => m[1]).sort();
  check("language/matrices.os has the functions of the compiler", `${have}` === `${know}`,
    `the compiler: ${have}\nthe table: ${know}`);
}

{
  // Node.js may know another version of Unicode: characters that are new
  // there or here do not count. (The file is also imported by a name that
  // starts at the root of the disk here.)
  const module = compile("letters.os", {
    "letters.os": `import "/lib/letters.os"
for n in 0..1114111 {
  if letters.is_letter(n) { print("L", n) }
  if letters.is_number(n) { print("N", n) }
  if letters.is_mark(n) { print("M", n) }
}
`,
    "/lib/letters.os": readFileSync(join(root, "language/letters.os")),
  });
  const ours = { L: new Set(), N: new Set(), M: new Set() };
  for (const line of start(module, [], inMemory()).trimEnd().split("\n")) {
    ours[line[0]].add(Number(line.slice(2)));
  }
  const same = process.versions.unicode === "17.0";
  const wrong = [];
  for (let n = 0; n < 0x110000; n += 1) {
    if (n >= 0xd800 && n < 0xe000) continue;
    const c = String.fromCodePoint(n);
    if (!same && /\p{Cn}/u.test(c)) continue;
    // The marks and fillers that nobody sees are no part of a name.
    const alphabetic = /\p{Alphabetic}/u.test(c);
    const hidden = /\p{Default_Ignorable_Code_Point}/u.test(c);
    const letter = alphabetic && !hidden;
    const number = !alphabetic && /\p{N}/u.test(c);
    const mark = !alphabetic && !hidden && /[\p{Mn}\p{Mc}]/u.test(c);
    if (letter !== ours.L.has(n) || number !== ours.N.has(n) || mark !== ours.M.has(n)) {
      wrong.push(n.toString(16));
    }
  }
  check(`letters of Unicode ${process.versions.unicode}`,
    same ? wrong.length === 0 : wrong.length < 10000, wrong.slice(0, 20).join(" "));
}

{
  // Letters that are written in parts, as Node.js puts them together: every
  // letter that has parts, and letters with two marks in both orders.
  const isPart = (c) => /[\p{Alphabetic}\p{Mn}\p{Mc}]/u.test(c)
    && !/\p{Default_Ignorable_Code_Point}/u.test(c);
  const written = [];
  const marks = new Set();
  for (let n = 0; n < 0x110000; n += 1) {
    if (n >= 0xd800 && n < 0xe000) continue;
    const c = String.fromCodePoint(n);
    const parts = c.normalize("NFD");
    if (parts === c || parts.normalize("NFC") !== c || ![...parts].every(isPart)) continue;
    written.push(parts);
    if (n < 0x3100) marks.add([...parts].at(-1));
  }
  for (const letter of ["a", "e", "O", "u", "s", "ê", "ấ", "ǖ", "ω", "か", "각", "가", "ক"]) {
    for (const one of marks) {
      for (const other of marks) written.push(letter + one + other);
    }
  }
  const module = compile("joined.os", {
    "joined.os": `import "/lib/marks.os"
for name in split("${written.join(" ")}", " ") { print(marks.joined(name)) }
`,
    "/lib/marks.os": readFileSync(join(root, "runtime/marks.os")),
  });
  const ours = start(module, [], inMemory()).trimEnd().split("\n");
  const wrong = written.filter((name, i) => ours[i] !== name.normalize("NFC"));
  check(`${written.length} letters that are written in parts`, wrong.length === 0,
    `${wrong.length} are not as Node.js writes them: ${wrong.slice(0, 20).map((name) =>
      [...name].map((c) => c.codePointAt(0).toString(16)).join("+")).join(" ")}`);
}

for (const folder of ["examples", "examples/windows"]) {
  for (const file of readdirSync(join(root, folder)).filter((f) => f.endsWith(".os"))) {
    const program = readFileSync(join(root, folder, file), "utf8");
    const found = ask("problems", "en", 0, program);
    check(`${folder}/${file} has no problems`, found.length === 0, JSON.stringify(found));
  }
}

console.log(`language: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
