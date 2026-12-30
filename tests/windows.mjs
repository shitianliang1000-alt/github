#!/usr/bin/env node
// Tests programs with windows, without a browser: what is in a window, and
// what becomes of it when somebody types or presses something.
//
//   node tests/windows.mjs build/osumium.wasm [--write] [--collect [7]] [topic…]
//
// tests/windows has the programs, one topic per file. After --- comes the
// window at the start, and after each line with > what it is then:
//
//   === the name of the test
//   window "Split" { … }
//   ---
//   [Split]
//   > People = 5
//   [Split]
//
//   > Label = 5         somebody types 5 in a field, or chooses 5
//   > Label = yes       ticks a box (or takes the tick away: no)
//   > (Label)           presses a button; (Label 2) is the second one of the name
//   > every 1 second    the time of a timer has come
//   > 2: Label = 5      the same in the second window
//   > 500 times (Label) presses it so often; the window is shown once
//   > memory below 9 MB says how much memory the program has, if it has more
//
// What has a color of its own says so: `(Delete) in #de2c25`. What has a design
// says that after it: `# Menu <size 34, align center>`.
//
// Files for the program come before the ---, each after its name, those with
// photos in base64. `> file NAME = TEXT` changes one: the window shows it the
// next time. What the page gets of pictures is below the windows.
//
//   +++ photos/dot.png
//   iVBORw0KGgo…
//
// With --write, windows that are missing are filled in, to be read through
// before they are kept. With --collect, memory is taken back at every seventh
// thing that a program makes, as in tests/run.mjs. The programs in
// docs/windows.*.md and in the READMEs are tried as well.

import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";
import { inMemory, open, run } from "../host/osumium.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = dirname(here);
const words = process.argv.slice(2);
const write = words.includes("--write");
const strict = words.indexOf("--collect");
const often = strict < 0 ? null : /^\d+$/.test(words[strict + 1] ?? "") ? words.splice(strict + 1, 1)[0] : "7";
const [compilerFile, ...topics] = words.filter((w) => !w.startsWith("--"));
if (!compilerFile) {
  console.error("usage: node tests/windows.mjs build/osumium.wasm [--write] [--collect [7]] [topic…]");
  process.exit(2);
}
const compiler = new WebAssembly.Module(readFileSync(compilerFile));

const runtime = {};
for (const entry of readdirSync(join(root, "runtime"), { recursive: true, withFileTypes: true })) {
  if (entry.isFile()) {
    const file = join(entry.parentPath, entry.name);
    runtime[relative(root, file).replaceAll("\\", "/")] = readFileSync(file);
  }
}
if (often) {
  const set = (name, constant, value) => {
    const before = String(runtime[name]);
    runtime[name] = Buffer.from(before.replace(new RegExp(`^let ${constant} = .*$`, "m"), `let ${constant} = ${value}`));
    if (String(runtime[name]) === before) throw new Error(`${name} has no ${constant}`);
  };
  set("runtime/core.os", "ALWAYS", often);
  set("runtime/heap.os", "TO_DO_SIZE", 256);
  set("runtime/heap.os", "FIRST_COVERED", 65536);
}

// ------------------------------------------------------------ a window as text

const marked = (node, text) => `${node.before}${text}${node.after === "" ? "" : ` ${node.after}`}`;

// The colors that a part has, as they are by day.
const dyed = ({ c }) => (c ? ` in ${c.map(([surface]) => surface).join(" ")}` : "");

// How it looks, as the page gets it. What Osumium adds to the ground of the
// program is there for the browser: tests/page.mjs measures it.
const ADDED = ["night", "on", "quiet", "sheet", "solid", "under"];
const styled = ({ d = {} }) => {
  const said = Object.entries(d).filter(([name]) => !ADDED.includes(name)).map(([name, v]) => {
    const text = name === "css" ? JSON.stringify(v) : [v].flat().filter((one) => one !== null).join(" ");
    return `${name} ${text}${name === "ground" && v.length > 0 ? ` by ${d.night ? "night" : "day"}` : ""}`.trim();
  });
  return said.length > 0 ? ` <${said.join(", ")}>` : "";
};

const LINES = {
  text: (n) => n.text.split("\n"),
  head: (n) => [`# ${n.text}`],
  row: (n) => ["row", ...inside(n.nodes)],
  card: (n) => [`card ${n.title}`.trim(), ...inside(n.nodes)],
  button: (n) => [`(${n.label})`, ...inside(n.nodes)],
  timer: (n) => [`every ${n.ms} ms`, ...inside(n.nodes)],
  field: (n) => [`${n.label} [${marked(n, n.text)}]${n.kind === "text" ? "" : ` ${n.kind}`}`
    + `${n.tidy === n.text ? "" : ` tidy: ${n.tidy}`}${n.problem ? ` ! ${n.problem}` : ""}`],
  check: (n) => [`[${n.on ? "x" : " "}] ${n.label}`],
  slider: (n) => [`${n.label}: ${n.first} <${n.shown}> ${n.last}`],
  select: (n) => [`${n.label}: ${n.items.map((t, i) => (i === n.at ? `<${t}>` : t)).join(" ")}`],
  big: (n) => [`${n.label} = ${marked(n, n.text)}`],
  table: (n) => [
    ...(n.titles && n.titles.length === 0 ? ["an empty table"] : n.titles ? [n.titles.map((t, i) => (n.counts[i] ? `${t} >` : t)).join(" | ")] : []),
    ...n.rows.map((r) => r.join(" | ")), ...(n.more ? [`${n.more} more`] : [])],
  image: (n) => [`picture ${n.n}${n.title && !n.about ? ` (${n.title})` : ""}${n.about ? ` ${n.about}` : ""}`],
  chart: (n) => [`${n.kind}${n.before || n.after ? ` (${n.before}${n.after})` : ""}${n.more ? ` ${n.more} more` : ""}`,
    ...n.series.flatMap((s) => [...(s.title ? [`  ${s.title}`] : []),
      ...n.labels.map((label, i) => `  ${label}: ${s.values[i]} ${s.texts[i]}`)])],
  error: (n) => [`error[${n.kind}]: ${n.text}`, `  line ${n.line}`, ...(n.hint ? [`  = ${n.hint}`] : [])],
};

function inside(nodes) {
  return nodes.flatMap((n) => {
    const [first, ...more] = LINES[n.k](n);
    return [first + dyed(n) + styled(n), ...more];
  }).map((line) => `  ${line}`.trimEnd());
}

function asText(answer) {
  const lines = [];
  for (const w of answer.windows) {
    lines.push(`[${w.title}]${w.held ? " held" : ""}${dyed(w)}${styled(w)}`, ...inside(w.nodes));
  }
  for (const [n, url] of Object.entries(answer.photos ?? {})) {
    const [, type, data] = /^data:(.*);base64,(.*)$/.exec(url);
    lines.push(`gets ${n}: ${type}, ${Buffer.from(data, "base64").length} bytes`);
  }
  for (const [n, text] of Object.entries(answer.drawings ?? {})) lines.push(`gets ${n}: ${text}`);
  if (answer.ended !== null) lines.push(`ended with ${answer.ended}`);
  return lines.map((l) => `${l}\n`).join("");
}

function* all(nodes) {
  for (const n of nodes) {
    yield n;
    if (n.nodes) yield* all(n.nodes);
  }
}

// The event that a line with > describes.
function eventOf(line, answer) {
  let w = 1;
  line = line.replace(/^(\d+): /, (_, n) => {
    w = Number(n);
    return "";
  });
  const nodes = [...all(answer.windows[w - 1].nodes)];
  const find = (fits) => {
    const node = nodes.find(fits);
    if (!node) throw new Error(`the window has nothing for "> ${line}"`);
    return node;
  };
  const idOf = (kind, label) => (n) => n.k === kind && n.id === `${kind} ${label}`;
  let m = line.match(/^\((.*)\)$/);
  if (m) return { w, id: find(idOf("button", m[1])).id };
  m = line.match(/^every (.*)$/);
  if (m) return { w, id: find(idOf("timer", m[1])).id };
  const at = line.indexOf(" =");
  const label = line.slice(0, at);
  const value = line.slice(at + 3);
  const node = find((n) => n.id && !["button", "timer"].includes(n.k) && n.id.slice(n.id.indexOf(" ") + 1) === label);
  if (node.k === "check") return { w, id: node.id, v: value === "yes" };
  if (node.k === "select") return { w, id: node.id, v: node.items.indexOf(value) };
  if (node.k === "slider") return { w, id: node.id, v: Number(value) - 1 };
  return { w, id: node.id, v: value };
}

// ------------------------------------------------------------ the tests

const decoder = new TextDecoder();

function build(program) {
  const files = inMemory({ ...runtime, "main.os": program });
  let said = "";
  const code = run(compiler, {
    args: ["--runtime", "runtime", "build", "main.os", "main.wasm"], name: "osumium", files,
    write: (fd, bytes) => { said += decoder.decode(bytes); },
  });
  if (code !== 0) return { said };
  return { module: new WebAssembly.Module(files.contents["main.wasm"]) };
}

// Photos are written in base64.
const contentOf = (name, text) => (/\.(svg|txt)$/.test(name) ? text : Buffer.from(text, "base64"));

// What a program shows, step by step: the lines with > stay where they are.
function play(program, steps, contents = {}) {
  const { module, said } = build(program);
  if (!module) return [said];
  let printed = "";
  const shown = () => {
    const text = printed;
    printed = "";
    return text;
  };
  const files = inMemory(contents);
  const app = open(module, {
    name: "main", files, write: (fd, bytes) => { printed += fd === 1 ? decoder.decode(bytes) : ""; },
  });
  let answer = app.windows ? app.answer([]) : { ended: app.code, windows: [] };
  const parts = [shown() + asText(answer)];
  let commas = false;
  for (const step of steps) {
    if (step === "a device with 3,20 on its keys") {
      commas = true;
      parts.push("");
      continue;
    }
    const file = step.match(/^file (\S+) = (.*)$/);
    if (file) {
      files.write(file[1], contentOf(file[1], file[2]));
      parts.push("");
      continue;
    }
    const limit = step.match(/^memory below (\d+) MB$/);
    if (limit) {
      const used = Math.ceil(app.size / 1048576);
      parts.push(used < Number(limit[1]) ? "" : `the program has ${used} MB of memory\n`);
      continue;
    }
    const [, times, event] = step.match(/^(?:(\d+) times )?(.*)$/);
    for (let n = Number(times ?? 1); n > 0; n -= 1) {
      answer = app.answer([{ ...eventOf(event, answer), ...(commas && { commas }) }]);
    }
    parts.push(shown() + asText(answer));
  }
  return parts;
}

let passed = 0;
let failed = 0;
const folder = join(here, "windows");
for (const name of readdirSync(folder).sort()) {
  const topic = name.replace(/\.txt$/, "");
  if (topics.length > 0 && !topics.includes(topic)) continue;
  const text = readFileSync(join(folder, name), "utf8");
  const first = text.search(/^=== /m);
  const head = text.slice(0, first);
  const tests = text.slice(first).split(/^(?==== )/m);
  const made = tests.map((test) => {
    const at = test.indexOf("\n---\n");
    const title = test.slice(4, test.indexOf("\n"));
    const [program, ...files] = test.slice(test.indexOf("\n") + 1, at + 1).split(/^\+\+\+ /m);
    const contents = Object.fromEntries(files.map((file) => {
      const [name] = file.split("\n", 1);
      return [name, contentOf(name, file.slice(name.length + 1))];
    }));
    const want = test.slice(at + 5).replace(/\n+$/, "\n");
    const steps = [...want.matchAll(/^> (.*)$/gm)].map((m) => m[1]);
    let got;
    try {
      const parts = play(program, steps, contents);
      got = parts.map((part, i) => (i > 0 ? `> ${steps[i - 1]}\n${part}` : part)).join("");
    } catch (e) {
      got = `${e.message}\n`;
    }
    const empty = want.replace(/^> .*$/gm, "").trim() === "";
    if (got === want || (write && empty)) {
      passed += 1;
    } else {
      failed += 1;
      const a = want.split("\n");
      const b = got.split("\n");
      const k = b.findIndex((l, i) => l !== a[i]);
      console.log(`FAILED ${topic}: ${title}\n  line ${k + 1} should be: ${a[k]}\n  and is:            ${b[k]}`);
    }
    return write && empty ? `${test.slice(0, at + 5)}${got}\n` : test;
  });
  if (write) writeFileSync(join(folder, name), head + made.join("").replace(/\n+$/, "\n"));
}
// The programs in the documents show their windows without a mistake, whatever
// button is pressed, and the table there has every name. Their pictures are
// those of the examples.
const photos = Object.fromEntries(readdirSync(join(root, "examples/windows/photos"))
  .map((name) => [`photos/${name}`, readFileSync(join(root, "examples/windows/photos", name))]));
for (const topic of ["windows.en", "windows.ja", "README.en", "README"]) {
  if (topics.length > 0 && !topics.includes(topic)) continue;
  const isMain = topic.startsWith("README");
  const file = join(root, isMain ? "." : "docs", `${topic}.md`);
  const text = readFileSync(file, "utf8").replaceAll("\r\n", "\n");
  const programs = text.matchAll(isMain ? /^```osumium windows\n(.*?)^```$/gms : /^```osumium\n(.*?)^```$/gms);
  for (const [, program] of programs) {
    const names = [...program.matchAll(/button "(.*?)"|「([^」]*)」ボタン/g)].map((m) => m[1] ?? m[2]);
    const wrong = [[], ...names.map((name) => [`(${name})`])].flatMap((steps) => {
      try {
        return play(program, steps, photos).filter((part) => !part.startsWith("[") || /^\s*error\[| ! /m.test(part));
      } catch (e) {
        // This button is not there at first.
        return e.message.startsWith("the window has nothing") ? [] : [String(e)];
      }
    });
    if (wrong.length === 0) passed += 1;
    else {
      failed += 1;
      console.log(`FAILED ${topic}: ${program.split("\n").find((line) => /window|画面/.test(line))}\n${wrong[0]}`);
    }
  }
  if (isMain) continue;
  const table = readFileSync(join(root, "language/windows.os"), "utf8");
  for (const [, names] of table.matchAll(/^    names: \[(.*)\],$/gm)) {
    const row = `| ${names.split(", ").map((name) => name.replaceAll('"', "`")).join(" | ")} |`;
    if (!text.includes(`\n${row}\n`)) {
      failed += 1;
      console.log(`FAILED ${topic}: the table of names should have this row:\n${row}`);
    }
  }
  const tones = readFileSync(join(root, "runtime/tones.os"), "utf8");
  for (const [, names] of tones.matchAll(/^    \["#\w{6}", "(.*)"\],?$/gm)) {
    const first = names.split(" | ").map((some) => some.split(" ")[0].replaceAll("_", " "));
    const row = `| \`${first.join("` | `")}\` |`;
    if (!text.includes(`\n${row}\n`)) {
      failed += 1;
      console.log(`FAILED ${topic}: the table of colors should have this row:\n${row}`);
    }
  }
  const designs = readFileSync(join(root, "runtime/designs.os"), "utf8");
  for (const [, names] of designs.matchAll(/^  \["[a-z ]+", "(.*)"\],?$/gm)) {
    const first = names.split(" | ").map((some) => some.split(" ")[0]);
    const row = `| \`${first.join("` | `")}\` |`;
    // What each of them does is told in the table before.
    const told = `\`${first[topic === "windows.ja" ? 1 : 0]}\``;
    if (!text.includes(`\n${row}\n`) || text.split(told).length < 3) {
      failed += 1;
      console.log(`FAILED ${topic}: the tables of designs should have ${told} and this row:\n${row}`);
    }
  }
}

console.log(`windows: ${passed} passed, ${failed} failed`);
process.exit(failed > 0 ? 1 : 0);
