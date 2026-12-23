// Tests the VS Code extension that build.mjs has made, without VS Code:
// stand-in.mjs plays its part.
//
//   node editors/vscode/test.mjs [folder of the compiler]
//
// What the engine answers is tested in tests/language.mjs. This is about
// bringing the answers into the form of VS Code, and about running programs.

import { execFileSync } from "node:child_process";
import {
  chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync,
} from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { standIn } from "./stand-in.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "../..");
const dist = join(here, "dist");
const compiler = resolve(process.argv[2] ?? join(root, "build"), "stage3.wasm");
const read = (name) => JSON.parse(readFileSync(join(here, name), "utf8"));

let failed = 0;
function check(name, got, want) {
  const [a, b] = [got, want].map((v) => (typeof v === "string" ? v : JSON.stringify(v, null, 1)));
  if (a === b) return;
  failed += 1;
  console.log(`FAIL ${name}\n--- got ---\n${a}\n--- should be ---\n${b}`);
}

// ------------------------------------------------------ what is written down

const text = read("text.json");
for (const [key, words] of Object.entries(text)) {
  check(`${key} in all languages`, Object.keys(words).join(" "), "en ja zh ko es fr pt");
  for (const [language, words_] of Object.entries(words)) {
    check(`the place for a word in ${key}, ${language}`,
      words_.split("{0}").length, words.en.split("{0}").length);
  }
}
const about = read("package.json");
const cargo = readFileSync(join(root, "Cargo.toml"), "utf8");
check("the version is that of Lang", about.version, cargo.match(/^version = "(.*)"$/m)[1]);
new RegExp(...Object.values(read("language-configuration.json").wordPattern));

const temporary = mkdtempSync(join(tmpdir(), "lang-vscode-"));
const module = join(temporary, "grammar.wasm");
const lang = (...args) => execFileSync(process.execPath, [join(root, "host/run.mjs"), "--allow", ...args], {
  cwd: root, stdio: "inherit",
});
const GRAMMAR = "syntaxes/lang.tmLanguage.json";
const grammar = readFileSync(join(here, GRAMMAR), "utf8");
lang(compiler, "editors/vscode/grammar.lang", module);
lang(module);
check(`${GRAMMAR} is what grammar.lang makes`, readFileSync(join(here, GRAMMAR), "utf8"), grammar);

// ------------------------------------------------------------- the editor

const editor = standIn();
const require = createRequire(import.meta.url);
const Module = require("node:module");
const load = Module._load;
Module._load = (name, ...rest) => (name === "vscode" ? editor.vscode : load(name, ...rest));
const extension = require(join(dist, "extension.js"));
const context = { subscriptions: [], extensionUri: editor.vscode.Uri.file(dist) };
await extension.activate(context);

check("the commands of package.json", Object.keys(editor.commands).sort(),
  about.contributes.commands.map((c) => c.command).sort());

// A document with the cursor at the sign ‸.
let count = 0;
function write(program) {
  count += 1;
  const at = program.indexOf("‸");
  const document = editor.open(`untitled:Untitled-${count}`, program.replace("‸", ""));
  return [document, document.positionAt(Math.max(at, 0))];
}
const { providers } = editor;

{
  const [document] = write('prnt("Walk {distnce}!")\nlet distance = 3.1 km\n'
    + "fn twice(n) { n * 2 }\ntwice(distance)\n");
  check("colors", providers.colors.provideDocumentSemanticTokens(document), [
    "2:20-2:22 unit", "3:4-3:9 function", "4:1-4:6 function",
  ]);
  const problems = editor.problems[document.uri];
  check("problems", problems.map((p) => `${p.range} ${p.severity} ${p.code}: ${p.message}`), [
    "1:1-1:5 Error name: 'prnt' is never defined\ndid you mean 'print'?",
    "1:13-1:20 Error name: 'distnce' is never defined\ndid you mean 'distance'?",
  ]);
  const fixes = providers.fixes.provideCodeActions(document, problems[0].range, {
    diagnostics: problems.slice(0, 1),
  });
  check("a fix", fixes.map((f) => `${f.title}: ${f.edit.madeIn(document).split("\n")[0]}`),
    ['Change to print: print("Walk {distnce}!")']);
  const { SourceFixAll } = editor.vscode.CodeActionKind;
  const [all] = providers.fixes.provideCodeActions(document, problems[0].range, {
    diagnostics: [], only: SourceFixAll,
  });
  check("all fixes", all.edit.madeIn(document).split("\n")[0], 'print("Walk {distance}!")');
  check("they are one change of what differs", all.edit.changes.length, 1);
}

{
  const [document, place] = write("人数 = 3\nも‸");
  const { items, isIncomplete } = providers.suggestions.provideCompletionItems(document, place);
  const about = (i) => [i.label.label, i.kind, i.insertText.value, i.filterText];
  check("suggestions", items.map(about), [
    ["もし", "Keyword", "もし$0", "も"],
    ["もし", "Snippet", "もし ${1:条件} なら {\n\t$0\n\\}", "も"],
    ["もし", "Snippet", "もし ${1:条件} なら {\n\t$0\n\\} でなければ {\n\t\n\\}", "も"],
  ]);
  check("more letters can bring other words", isIncomplete, true);
}
{
  editor.settings["lang.language"] = "es";
  const [document, place] = write("#!/usr/bin/env lang\nmient‸");
  const [first] = providers.suggestions.provideCompletionItems(document, place).items;
  check("a word that needs a line at the top", first.additionalTextEdits,
    [{ position: { line: 1, character: 0 }, text: "# lang: es\n" }]);
  delete editor.settings["lang.language"];
}
{
  const [document, place] = write("print(ro‸und(2.5))");
  const { contents, range } = providers.help.provideHover(document, place);
  check("help", `${range} ${contents.value.split("\n").slice(0, 2).join(" / ")}`,
    "1:7-1:12 `round(x, digits?)` / rounds to the nearest \\(halves away from zero\\)\\; "
    + "digits counts places after the point");
}
{
  const [document, place] = write("print(round(2.5, ‸))");
  const help = providers.parameters.provideSignatureHelp(document, place);
  const [shape] = help.signatures;
  check("parameters", [shape.label, shape.parameters.map((p) => p.label), help.activeParameter],
    ["round(x, digits?)", [[6, 7], [9, 16]], 1]);
}
{
  const [document, place] = write("class Dog {\n  name\n  fn bark() { 1 }\n}\nprint(Do‸g)");
  check("a definition", `${providers.definitions.provideDefinition(document, place).range}`,
    "1:7-1:10");
  const list = (symbols) => symbols.map((s) => [s.name, s.kind, `${s.range}`, ...list(s.children)]);
  check("the outline", list(providers.outline.provideDocumentSymbols(document)), [
    ["Dog", "Class", "1:1-4:2", ["name", "Field", "2:3-2:7"], ["bark", "Method", "3:3-3:18"]],
  ]);
}

// ------------------------------------------------------------ running

const command = async (name, document) => {
  editor.shown = [];
  await editor.commands[name](document.uri);
};

{
  const [document] = write('name = input("Name? ")\n'
    + 'print("Hello, {name}!", random() == random())\n');
  editor.answers = ["Ada"];
  await command("lang.run", document);
  check("the question", editor.shown, ["question: Name?"]);
  check("a program that asks", editor.output, "Name? Ada\nHello, Ada! false\n");
  editor.answers = [undefined];
  await command("lang.run", document);
  check("no answer", editor.output, "Name? \nStopped.\n");
}
{
  const [document] = write("print(vector([1, 2]) @ vector([3, 4]))\nprint([1][5])\n");
  await command("lang.run", document);
  check("matrices", editor.output.split("\n").slice(0, 3), [
    "11", "error[index]: position 5 is out of range (there is 1 item)",
    `  --> ${document.uri.path}:2`,
  ]);
}
{
  const [document] = write("n = vector([1, 2])\nprint(1)\nwhile true { n = n + 1 }\n");
  const run = command("lang.run", document);
  while (!editor.stop) await new Promise((later) => setTimeout(later, 50));
  check("output while a program runs", editor.output, "1\n");
  editor.stop();
  await run;
  check("stopping a program", [editor.shown, editor.output],
    [[`running: Running ${document.uri.path}`], "1\n\nStopped.\n"]);
}
{
  const [document] = write('test "sums" {\n  expect 1 + 1 == 2\n}\n');
  await command("lang.test", document);
  check("tests", editor.output.trim().split("\n").at(-1), "1 passed, 0 failed");
}
{
  const [document] = write('needs files.read "data"\nprint(read_text("data/a.txt"))\n');
  await command("lang.run", document);
  check("files need the command", editor.shown, [`notice: ${text.needsCommand.en}`,
    "page: https://github.com/shitianliang1000-alt/github/blob/main/README.en.md#getting-started"]);
  await command("lang.explain", document);
  check("an explanation", editor.shown[0].split(" (2 lines")[0],
    `${document.uri.path} (explanation): This program`);
}
{
  const [document] = write("if 1 < 2 { print(3) }\n");
  editor.answers = ["日本語"];
  await command("lang.translate", document);
  check("a translation", editor.shown,
    ["choice: Translate to", "Untitled-1: もし 1 < 2 なら { 表示(3) }\n"]);
  editor.language = "ja";
  await command("lang.fixAll", document);
  check("words in the language of the editor", editor.shown, [`notice: ${text.nothingToFix.ja}`]);
  editor.language = "en";
}
if (process.platform !== "win32") {
  // An installed command that only knows its version.
  const path = join(temporary, "lang");
  writeFileSync(path, '#!/bin/sh\necho "lang 0.1.0"\n');
  chmodSync(path, 0o755);
  editor.settings["lang.path"] = path;
  const document = editor.open("file:/home/ada/sum.lang", "print(input())\n");
  await command("lang.test", document);
  const [{ execution, presentationOptions: { focus } }] = editor.tasks;
  check("the installed command", [execution, focus], [{
    command: path, args: ["test", "/home/ada/sum.lang"],
    options: { cwd: "/home/ada", env: { LC_ALL: "en" } },
  }, true]);
  editor.settings["lang.path"] = "/no/lang";
  const other = editor.open("file:/home/ada/two.lang", "print(1 + 1)\n");
  await command("lang.run", other);
  check("no command where the settings say", [editor.shown, editor.output],
    [["warning: The setting lang.path does not lead to a lang command: /no/lang"], "2\n"]);
}

context.subscriptions.forEach((s) => s.dispose());
rmSync(temporary, { recursive: true });
console.log(failed ? `the VS Code extension: ${failed} failed` : "the VS Code extension: ok");
process.exitCode = failed ? 1 : 0;
