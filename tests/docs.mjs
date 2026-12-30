#!/usr/bin/env node
// Runs what the documents show with the osumium command, and compares it with
// what they say.
//
//   node tests/docs.mjs build/osumium            (or build/osumium.wasm)
//
// In the READMEs and the guides, the blocks marked osumium are programs:
//
// - a block marked text right after one holds what running it prints or, with
//   "$ osumium …" lines, what these commands print;
// - without one, or marked no-run, the program must pass `osumium check`.
//
// "file=NAME" names the file that a block is saved as (example.os if not
// given). Other blocks have it too, a CSV file for example, and then the
// programs can read them. "$ osumium …" lines in a block of their own are run
// where they stand, with the files shown so far, and a block marked
// "from=NAME" is what the programs so far have written into this file. The
// folder is /home/you/project there. "windows" marks programs with windows, which
// tests/windows.mjs has.
//
// docs/reference.md has an example for nearly every function, and what it
// gives. All are run in each of the seven languages. docs/units.md says what
// every unit is worth, and tests/units.os checks that. The programs in
// examples/ print what the files beside them say.
//
// `osumium help ai` prints a text that teaches an AI to write Osumium. Its programs
// are run in each of the seven languages, too.
//
// The examples of the other documents are in tests/run.mjs, tests/windows.mjs,
// tests/scripts.mjs and tests/javascript.mjs.

import { spawn } from "node:child_process";
import {
  closeSync, cpSync, mkdirSync, mkdtempSync, openSync, readdirSync, readFileSync, realpathSync,
  rmSync, writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const [command] = process.argv.slice(2);
if (!command) {
  console.error("usage: node tests/docs.mjs COMMAND");
  process.exit(2);
}

// How to start the command: a module needs a program that runs it.
const program = resolve(command);
const start = program.endsWith(".wasm")
  ? [process.execPath, join(root, "host/run.mjs"), "--allow", program]
  : [program];
const env = { ...process.env, LANG: "C", LC_ALL: "C", NO_COLOR: "1", OSUMIUM_CACHE: "off" };
delete env.OSUMIUM_MESSAGES;

let passed = 0;
let failed = 0;

function compare(place, want, got) {
  const [a, b] = [want, got].map((text) => text.trimEnd());
  if (a === b) {
    passed += 1;
    return;
  }
  failed += 1;
  const part = (text) => text.split("\n").map((l) => `      ${l}`).join("\n");
  console.log(`FAIL ${place}\n    wanted:\n${part(a)}\n    but got:\n${part(b)}`);
}

// Runs the command. What it prints and what it says about mistakes go to one
// file, so that they come in the order in which a terminal shows them.
function osumium(folder, args) {
  const shown = join(dirname(folder), "shown.txt");
  const file = openSync(shown, "w");
  const [first, ...rest] = [...start, ...args];
  return new Promise((done) => {
    const child = spawn(first, rest, { cwd: folder, env, timeout: 60000, stdio: ["ignore", file, file] });
    child.on("close", (code, signal) => {
      closeSync(file);
      done({ code: code ?? signal, text: readFileSync(shown, "utf8") });
    });
  });
}

async function inFolder(work) {
  const temporary = mkdtempSync(join(tmpdir(), "osumium-docs-"));
  const folder = join(realpathSync(temporary), "project");
  mkdirSync(folder);
  try {
    await work(folder);
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
}

// ---------------------------------------------------- programs and commands

function blocksOf(markdown) {
  const blocks = [];
  let block = null;
  let between = "";
  // A text that has blocks of its own stands between four backticks:
  // lessonWorks tries those.
  let quoted = false;
  markdown.split("\n").forEach((line, i) => {
    if (line.startsWith("````")) {
      quoted = !quoted;
    } else if (quoted) {
      return;
    } else if (block) {
      if (line.startsWith("```")) block = null;
      else block.lines.push(line);
    } else if (line.startsWith("```")) {
      const words = line.slice(3).split(/\s+/).filter(Boolean);
      const named = (name) => words.find((w) => w.startsWith(`${name}=`))?.slice(name.length + 1);
      block = {
        line: i + 1, words, lines: [], file: named("file"), from: named("from"),
        // Nothing stands between it and the block before.
        follows: blocks.length > 0 && between === "",
      };
      blocks.push(block);
      between = "";
    } else {
      between += line.trim();
    }
  });
  return blocks;
}

// How long the tests took: (0.05s), （0.05 秒）.
const withoutTimes = (text) => text.replace(/\d+\.\d\d(?= ?(s|秒)[)）]$)/gm, "0.00");

// The commands of a block, each with what it prints. Without a "$ osumium" line
// the block is what running the file prints.
function commandsOf(lines, file) {
  if (!lines[0].startsWith("$ osumium")) return [{ args: [file], text: lines }];
  const commands = [];
  for (const line of lines) {
    const shown = /^\$ osumium\s*(.*)$/.exec(line);
    if (shown) commands.push({ args: shown[1].split(/\s+/).filter(Boolean), text: [] });
    else commands.at(-1).text.push(line);
  }
  return commands;
}

async function documentWorks(name) {
  const blocks = blocksOf(readFileSync(join(root, name), "utf8"));
  await inFolder(async (folder) => {
    const run = async (block, file) => {
      for (const { args, text } of commandsOf(block.lines, file)) {
        const got = (await osumium(folder, args)).text.replaceAll(folder, "/home/you/project");
        compare(`${name}:${block.line}: osumium ${args.join(" ")}`, withoutTimes(text.join("\n")), withoutTimes(got));
      }
    };
    for (const [i, block] of blocks.entries()) {
      const { words, lines, file, from } = block;
      const place = `${name}:${block.line}`;
      const save = (as) => {
        mkdirSync(dirname(join(folder, as)), { recursive: true });
        writeFileSync(join(folder, as), `${lines.join("\n")}\n`);
      };
      if (block.done) continue;
      if (words[0] === "osumium") {
        if (words.includes("windows")) continue;
        const saved = file ?? "example.os";
        save(saved);
        const next = blocks[i + 1];
        if (next?.follows && next.words.join() === "text" && !words.includes("no-run")) {
          next.done = true;
          await run(next, saved);
        } else {
          const { code, text } = await osumium(folder, ["check", saved]);
          compare(`${place}: osumium check ${saved}`, "0", code === 0 ? "0" : text);
        }
      } else if (file) {
        save(file);
      } else if (from) {
        const have = readFileSync(join(folder, from), "utf8").replace(/^\ufeff/, "").replaceAll("\r\n", "\n");
        compare(`${place}: what is in ${from}`, lines.join("\n"), have);
      } else if (words[0] === "text" && lines[0]?.startsWith("$ osumium")) {
        await run(block);
      }
    }
  });
}

// ------------------------------------------------------------ the reference

const LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"];

// The rows of the tables of functions: | `len(x)` | … | … | `len("a")` | `1` |
function examplesOf(markdown) {
  const from = markdown.indexOf("\n## 組み込み関数");
  const until = markdown.indexOf("\n## ", from + 1);
  return markdown.slice(from, until).split("\n").filter((l) => l.startsWith("| `")).map((row) => {
    const cells = row.slice(2, -2).split(/ \| (?=(?:[^`]*`[^`]*`)*[^`]*$)/);
    const [example, result] = cells.slice(3).map((c) => c.replace(/^`+ ?|\s?`+$/g, "").replaceAll("\\|", "|"));
    return { name: cells[0], example, result, permission: /🔒`([^`]+)`/.exec(cells[0])?.[1] };
  }).filter((row) => row.example);
}

async function referenceWorks(name) {
  const examples = examplesOf(readFileSync(join(root, name), "utf8"));
  // Each example is a function of one program. Time, chance and files vary:
  // where the reference shows no result, the example is only looked through.
  const permissions = [...new Set(examples.map((e) => e.permission).filter(Boolean))];
  const lines = permissions.map((p) => `needs ${p}`);
  const wanted = examples.filter((e) => e.result);
  examples.forEach(({ example, result }, i) => {
    const parts = example.split("; ");
    const last = parts.pop();
    const shows = !result || last.startsWith("print");
    lines.push(`fn example_${i}() { ${[...parts, shows ? last : `print([${last}])`].join("; ")} }`);
  });
  for (const e of wanted) lines.push(`example_${examples.indexOf(e)}()`);
  await inFolder(async (folder) => {
    writeFileSync(join(folder, "all.os"), `${lines.join("\n")}\n`);
    const { code, text } = await osumium(folder, ["check", "all.os"]);
    compare(`${name}: osumium check`, "0", code === 0 ? "0" : text);
    for (const to of LANGUAGES) {
      let file = "all.os";
      if (to !== "en") {
        const translated = await osumium(folder, ["translate", file, "--to", to]);
        file = `${to}.os`;
        writeFileSync(join(folder, file), translated.text);
      }
      const got = (await osumium(folder, ["--allow", file])).text.split("\n");
      wanted.forEach(({ example, result }, i) => {
        const shows = example.split("; ").at(-1).startsWith("print");
        const line = got[i] ?? "";
        compare(`${name}: ${example} in ${to}`, result, shows ? line : line.replace(/^\[(.*)\]$/, "$1"));
      });
    }
  });
}

// A program in examples/ prints what the file beside it says, its tests pass,
// and `osumium check` finds nothing in it.
async function exampleWorks(file) {
  await inFolder(async (folder) => {
    cpSync(join(root, "examples"), folder, { recursive: true });
    const want = readFileSync(join(folder, file.replace(/os$/, "out")), "utf8");
    compare(`examples/${file}`, want, (await osumium(folder, ["--allow", file])).text);
    for (const words of [["--allow", "test"], ["check"]]) {
      const { code, text } = await osumium(folder, [...words, file]);
      compare(`examples/${file}: osumium ${words.at(-1)}`, "0", code === 0 ? "0" : text);
    }
  });
}

// The text for an AI, in a language: each program prints what the comments
// "# → …" in it say, or what the block after it shows. Those with a window
// pass `osumium check`.
async function lessonWorks(language) {
  await inFolder(async (folder) => {
    const { text } = await osumium(folder, ["--lang", language, "help", "ai"]);
    const lines = text.split("\n");
    const blocks = blocksOf(text);
    let section = "";
    for (const [i, block] of blocks.entries()) {
      section = lines.slice(0, block.line).findLast((line) => line.startsWith("## ")) ?? section;
      const place = `osumium help ai in ${language}, line ${block.line}`;
      if (block.words[0] === "csv") {
        const [, file] = /`([^`]+\.csv)`/.exec(lines[block.line - 3]);
        mkdirSync(dirname(join(folder, file)), { recursive: true });
        writeFileSync(join(folder, file), `${block.lines.join("\n")}\n`);
      } else if (block.words[0] === "osumium") {
        writeFileSync(join(folder, "example.os"), `${block.lines.join("\n")}\n`);
        const { code, text: problems } = await osumium(folder, ["check", "example.os"]);
        compare(`${place}: osumium check`, "0", code === 0 ? "0" : problems);
        if (section === "## Windows") continue;
        const said = block.lines.flatMap((line) => /# → (.*)$/.exec(line)?.[1] ?? []);
        const want = said.length > 0 ? said : blocks[i + 1].lines;
        compare(place, want.join("\n"), (await osumium(folder, ["--allow", "example.os"])).text);
        if (/^(test|テスト|测试|테스트|prueba|teste) /m.test(block.lines.join("\n"))) {
          const tests = await osumium(folder, ["test", "example.os"]);
          compare(`${place}: osumium test`, "0", tests.code === 0 ? "0" : tests.text);
        }
      }
    }
    if (language !== "en") return;
    // No function is left out.
    const reference = readFileSync(join(root, "docs/reference.md"), "utf8");
    for (const { name } of examplesOf(reference)) {
      const [, english] = /^(\w+)/.exec(name.replace(/^`+/, ""));
      compare(`osumium help ai has ${english}`, "yes", new RegExp(`\`${english}[(\`]`).test(text) ? "yes" : "no");
    }
  });
}

// Every unit is worth what docs/units.md says.
async function unitsWork() {
  await inFolder(async (folder) => {
    cpSync(join(root, "docs"), join(folder, "docs"), { recursive: true });
    cpSync(join(root, "tests/units.os"), join(folder, "units.os"));
    const { code, text } = await osumium(folder, ["--allow", "units.os"]);
    compare("docs/units.md", "0", code === 0 ? "0" : text);
  });
}

await Promise.all([
  ...["README.md", "README.en.md", "docs/guide.ja.md", "docs/guide.en.md", "docs/ai.ja.md", "docs/ai.en.md"]
    .map(documentWorks),
  referenceWorks("docs/reference.md"),
  ...readdirSync(join(root, "examples")).filter((file) => file.endsWith(".os")).map(exampleWorks),
  unitsWork(),
  ...LANGUAGES.map(lessonWorks),
]);
console.log(`documents: ${passed} passed, ${failed} failed`);
process.exitCode = failed > 0 ? 1 : 0;
