#!/usr/bin/env node
// Lets the AI that `osumium write` downloads write programs, and looks at what
// these do (compiler/engine.os). It needs a network, about 3 GB of room, and
// some minutes for each program:
//
//   node tests/ai.mjs build/osumium              (or build/osumium.wasm)
//
// What a small model answers is not always right, and not the same on every
// computer. So this fails when there is no AI, or when half of the wishes or
// more do not come true; the rest is there to be read.
// tests/command/ai.txt has the tests that need no AI.

import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const [command] = process.argv.slice(2);
if (!command) {
  console.error("usage: node tests/ai.mjs COMMAND");
  process.exit(2);
}
const program = resolve(command);
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const start = program.endsWith(".wasm")
  ? [process.execPath, join(root, "host/run.mjs"), "--allow", program]
  : [program];

const book = `日付,店,費目,金額
2026-12-01,スーパー,食費,"3,280円"
2026-12-02,バス,交通費,840円
2026-12-05,スーパー,食費,"4,755円"
2026-12-09,映画館,娯楽,"1,900円"
`;

// What is wished for, and what the output of the program has to have.
const wishes = [
  ["7の段の九九を表示して", /63/],
  ["show me the times table for 7", /63/],
  ["1500円の品物を3割引きにして、そこに消費税10%を足した値段を表示して", /1,?155円/],
  ["点数 72, 45, 88, 60 のうち、60点以上は何人かと、全員の平均を表示して", /3[\s\S]*66\.25/],
  ["data/家計簿.csv の金額を費目ごとに合計して、多い順に表示して。見出しは「日付,店,費目,金額」です",
    /食費[\s\S]*8,?035[\s\S]*娯楽[\s\S]*1,?900[\s\S]*交通費[\s\S]*840/],
  ["2026年12月31日から100日後の日付と曜日を表示して", /(2027-04-10|2027年4月10日)[\s\S]*土/],
];

const folder = mkdtempSync(join(tmpdir(), "osumium-ai-"));
mkdirSync(join(folder, "data"));
writeFileSync(join(folder, "data/家計簿.csv"), book);

function osumium(...words) {
  const [first, ...rest] = [...start, ...words];
  const began = Date.now();
  const { stdout, stderr, status } = spawnSync(first, rest, {
    cwd: folder, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 2 ** 28,
  });
  return { stdout, stderr, status, seconds: Math.round((Date.now() - began) / 1000) };
}

const right = [];
for (const [i, [wish, wants]] of wishes.entries()) {
  const file = `wish-${i + 1}.os`;
  const wrote = osumium("write", wish, "-o", file);
  console.log(`\n=== ${wish}\n--- ${wrote.seconds} s, exit ${wrote.status}\n${wrote.stderr}`);
  if (!existsSync(join(folder, file))) {
    // Without an AI, the others need not be tried.
    if (/osumium: /.test(wrote.stderr)) break;
    right.push(false);
    continue;
  }
  console.log(`--- the program\n${readFileSync(join(folder, file), "utf8")}`);
  const ran = osumium("--allow", file);
  const is = ran.status === 0 && wants.test(ran.stdout);
  console.log(`--- what it does (exit ${ran.status}): ${is ? "right" : "WRONG"}\n${ran.stdout}${ran.stderr}`);
  right.push(is);
}
rmSync(folder, { recursive: true, force: true });

const kept = process.platform === "win32"
  ? join(process.env.LOCALAPPDATA, "osumium/ai") : join(homedir(), ".osumium/ai");
if (existsSync(kept)) {
  console.log(`\n=== what is kept in ${kept}`);
  for (const name of readdirSync(kept)) console.log(`${statSync(join(kept, name)).size}  ${name}`);
}

const count = right.filter((is) => is).length;
console.log(`\nthe AI: ${count} of ${wishes.length} wishes came true`);
process.exitCode = count * 2 > wishes.length ? 0 : 1;
