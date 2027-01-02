// Tests the VS Code extension that build.mjs has made, without VS Code:
// stand-in.mjs plays its part.
//
//   node editors/vscode/test.mjs [folder of the compiler]
//
// What the engine answers is tested in tests/language.mjs. This is about
// bringing the answers into the form of VS Code, and about running programs.

import { execFileSync } from "node:child_process";
import { webcrypto } from "node:crypto";
import {
  chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync,
} from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createContext, runInContext } from "node:vm";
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
const usage = readFileSync(join(root, "compiler/usage.os"), "utf8");
check("the version is that of Osumium", about.version, usage.match(/^let VERSION = "(.*)"$/m)[1]);
new RegExp(...Object.values(read("language-configuration.json").wordPattern));

const temporary = mkdtempSync(join(tmpdir(), "osumium-vscode-"));
const module = join(temporary, "grammar.wasm");
const osumium = (...args) => execFileSync(process.execPath, [join(root, "host/run.mjs"), "--allow", ...args], {
  cwd: root, stdio: "inherit",
});
const GRAMMAR = "syntaxes/osumium.tmLanguage.json";
const grammar = readFileSync(join(here, GRAMMAR), "utf8");
osumium(compiler, "editors/vscode/grammar.os", module);
osumium(module);
check(`${GRAMMAR} is what grammar.os makes`, readFileSync(join(here, GRAMMAR), "utf8"), grammar);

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
  const [document] = write('prices = [30, 80, 25]\nfor i in range(1, 3):\n    print(f"{i}: {prices[i]}")\n');
  const problems = editor.problems[document.uri];
  const fixes = providers.fixes.provideCodeActions(document, problems[0].range, { diagnostics: problems.slice(0, 1) });
  check("a program from another language is mended as a whole",
    fixes.map((f) => `${f.title}: ${f.edit.madeIn(document)}`),
    [`${text.fixAll.en}: prices = [30, 80, 25]\nfor i in 2..3 {\n    print("{i - 1}: {prices[i]}")\n}\n`]);
}

{
  const [document, place] = write("人数 = 3\nもし‸");
  const { items, isIncomplete } = providers.suggestions.provideCompletionItems(document, place);
  const about = (i) => [i.label.label, i.kind, i.insertText.value, i.filterText];
  check("suggestions", items.map(about), [
    ["もし", "Keyword", "もし$0", "もし"],
    ["もし", "Snippet", "もし ${1:条件} なら {\n\t$0\n\\}", "もし"],
    ["もし", "Snippet", "もし ${1:条件} なら {\n\t$0\n\\} そうでなければ {\n\t\n\\}", "もし"],
  ]);
  check("more letters can bring other words", isIncomplete, true);
}
{
  editor.settings["osumium.language"] = "es";
  const [document, place] = write("#!/usr/bin/env osumium\nmient‸");
  const [first] = providers.suggestions.provideCompletionItems(document, place).items;
  check("a word in the language of messages", [first.label.label, first.insertText.value],
    ["mientras", "mientras$0"]);
  delete editor.settings["osumium.language"];
}
{
  // The names of colors come up with the quote, and nothing does in other texts.
  const [document, place] = write('window { color("‸") }');
  const typed = { triggerCharacter: '"' };
  const { items } = providers.suggestions.provideCompletionItems(document, place, null, typed);
  check("colors", items.slice(0, 2).map((i) => [i.label.label, i.kind, i.detail, `${i.range}`]), [
    ["red", "Color", "#e5352c", "1:17-1:17"], ["orange", "Color", "#f26a0d", "1:17-1:17"],
  ]);
  const [other, inside] = write('window { print("a"‸) }');
  check("no colors in other texts",
    providers.suggestions.provideCompletionItems(other, inside, null, typed), null);
  const [start, here] = write("window { colo‸ }");
  const [first] = providers.suggestions.provideCompletionItems(start, here).items;
  check("the function for colors asks for one", [first.insertText.value, first.command.command],
    ['color("$0")', "editor.action.triggerSuggest"]);
}
{
  const [document] = write('window { color("green"); color("#ffcc00") { print "Sun" } }‸');
  const { swatches } = providers;
  const found = swatches.provideDocumentColors(document);
  check("swatches", found.map(({ range, color }) => [`${range}`, swatches.provideColorPresentations(color)]), [
    ["1:17-1:22", [{ label: "#1c9c4c" }]], ["1:33-1:40", [{ label: "#ffcc00" }]],
  ]);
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
  await command("osumium.run", document);
  check("the question", editor.shown, ["question: Name?"]);
  check("a program that asks", editor.output, "Name? Ada\nHello, Ada! false\n");
  editor.answers = [undefined];
  await command("osumium.run", document);
  check("no answer", editor.output, "Name? \nStopped.\n");
}
{
  const [document] = write("print(vector([1, 2]) @ vector([3, 4]))\nprint([1][5])\n");
  await command("osumium.run", document);
  check("matrices", editor.output.split("\n").slice(0, 3), [
    "11", "error[index]: position 5 is out of range (there is 1 item)",
    `  --> ${document.uri.path}:2`,
  ]);
}
{
  const [document] = write("n = vector([1, 2])\nprint(1)\nwhile true { n = n + 1 }\n");
  const run = command("osumium.run", document);
  while (!editor.stop) await new Promise((later) => setTimeout(later, 50));
  check("output while a program runs", editor.output, "1\n");
  editor.stop();
  await run;
  check("stopping a program", [editor.shown, editor.output],
    [[`running: Running ${document.uri.path}`], "1\n\nStopped.\n"]);
}
{
  const [document] = write('test "sums" {\n  expect 1 + 1 == 2\n}\ntest "more" {\n  expect 1 + 1 == 3\n}\n');
  await command("osumium.test", document);
  const lines = editor.output.trim().split("\n");
  check("tests", [...lines.filter((line) => /[✓✗]/.test(line)), lines.at(-1)].map((line) => line.trim().replace(/ \([\d.]+s\)$/, "")),
    ["✓ sums", "✗ more", "1 passed, 1 failed"]);
}
{
  // A program that starts over would write the first line twice.
  const folder = join(temporary, "list");
  mkdirSync(folder);
  const document = editor.open(`file:${join(folder, "list.os")}`, 'needs files.write "."\n'
    + 'append_text("list.txt", "bread\\n")\nappend_text("list.txt", input("And? ") + "\\n")\n'
    + 'append_text("list.txt", input("And? ") + "\\n")\nprint("Written")\n');
  editor.answers = ["milk", "tea"];
  await command("osumium.run", document);
  check("a program that asks and writes", [editor.output, readFileSync(join(folder, "list.txt"), "utf8")],
    ["And? milk\nAnd? tea\nWritten\n", "bread\nmilk\ntea\n"]);
}
{
  const folder = join(temporary, "environment");
  mkdirSync(folder);
  const document = editor.open(`file:${join(folder, "env.os")}`,
    'needs files.read "."\nneeds env\nprint(env("OSUMIUM_NOT_THERE"))\n');
  const asked = `warning: env.os asks for permission to:\nread environment variables`;
  await command("osumium.run", document);
  check("the question before a program reads the environment", [editor.shown, editor.output], [[asked], "nil\n"]);
  await command("osumium.run", document);
  check("allowed once is enough", [editor.shown, editor.output], [[], "nil\n"]);
}
{
  const [document] = write('name = "data/a.txt"\nprint(read_text(name))\n');
  await command("osumium.run", document);
  check("files need a folder", editor.shown, [`notice: ${text.needsFolder.en}`]);
  await command("osumium.explain", document);
  check("an explanation", editor.shown[0].split(" (2 lines")[0],
    `${document.uri.path} (explanation): This program`);
}
{
  const folder = join(temporary, "shop");
  mkdirSync(join(folder, "lib"), { recursive: true });
  writeFileSync(join(folder, "lib/tools.os"), 'fn save(x) { write_text("a.txt", x) }\n');
  const program = 'import "lib/tools"\nimport "lib/missing"\nfn keep(x) { tools.save(x) }\n'
    + 'window "Keep" { button "Now" { keep("1") } }\n';
  await command("osumium.explain", editor.open(`file:${join(folder, "main.os")}`, program));
  const lines = editor.shown[0].split("\n");
  check("an explanation with the files that a program imports",
    lines.filter((line) => /•/.test(line)).map((line) => line.trim()),
    ["• write files: a.txt", "• writes files", "• shows windows", "• uses missing, and what that does is not known here",
      "• keep(x) — writes files", "• lib/tools", "• lib/missing (cannot be read here)"]);
}
{
  const [document] = write("print(1 +\n");
  await command("osumium.explain", document);
  check("no explanation of a program with a mistake", editor.output, `${document.uri.path}:2:1: `
    + "unexpected end of program (expected a value (number, string, name, …))\n");
}
{
  await editor.commands["osumium.teach"]();
  check("the text for an AI", [editor.copied.split("\n")[0], editor.shown],
    ["# Writing programs in Osumium", [`notice: ${text.taught.en}`]]);
}
{
  const [document] = write("if 1 < 2 { print(3) }\n");
  editor.answers = ["日本語"];
  await command("osumium.translate", document);
  check("a translation", editor.shown,
    ["choice: Translate to", "Untitled-1: もし 1 < 2 なら { 表示(3) }\n"]);
  editor.language = "ja";
  await command("osumium.fixAll", document);
  check("words in the language of the editor", editor.shown, [`notice: ${text.nothingToFix.ja}`]);
  editor.language = "en";
}
{
  const [document] = write("print(1\n");
  editor.answers = ["日本語"];
  await command("osumium.translate", document);
  check("no translation of a program with a mistake", editor.output,
    `${document.uri.path}:2:1: unexpected end of program (expected ))\n`);
}

// -------------------------------------------------------- the library

{
  // An editor with the program, and what is selected in it.
  const view = (program) => {
    const [document, place] = write(program);
    const { Selection } = editor.vscode;
    const seen = { document, selection: new Selection(place, place), revealRange() {} };
    editor.views = [seen];
    return seen;
  };
  const put = async ({ document }, ...answers) => {
    editor.answers = answers;
    await command("osumium.library", document);
    return document.text;
  };
  const chosen = ({ document, selection }) => document.getText(selection);

  const shop = view('window "Shop" {\n  ‸\n}\n');
  const button = '  button "Press" {\n    print "Thank you!"\n  }\n';
  check("a part", await put(shop, { type: "press", take: "Button" }), `window "Shop" {\n${button}}\n`);
  check("what to write first is selected", chosen(shop), "Press");
  const Kind = editor.vscode.QuickPickItemKind;
  check("the list begins with a title", [editor.list[0].kind, editor.list[1].label],
    [Kind.Separator, "Window"]);
  const names = editor.list.filter(({ kind }) => !kind).map(({ id }) => id);
  check("everything is there once", names.length, new Set(names).size);

  // The next one goes below it. A picture has the name that it has from the
  // program's folder, and the program asks to read the folder that it is in.
  const { file } = editor.vscode.Uri;
  shop.document.uri = file("/home/ana/shop/shop.os");
  check("no photo", await put(shop, { take: "Photo" }, undefined), `window "Shop" {\n${button}}\n`);
  await put(shop, { take: "Photo" }, [file("/home/ana/shop/sea.png")]);
  check("a photo", shop.document.text,
    `needs files.read "."\n\nwindow "Shop" {\n${button}  image("sea.png", "sea")\n}\n`);
  await put(shop, { take: "Photo" }, [file("/home/ana/2026/hills.png")]);
  check("a photo from another folder", shop.document.text,
    `needs files.read "../2026"\nneeds files.read "."\n\nwindow "Shop" {\n${button}`
    + '  image("sea.png", "sea")\n  image("../2026/hills.png", "hills")\n}\n');

  // Unless somebody goes elsewhere first.
  const { Selection } = editor.vscode;
  const start = shop.document.positionAt(shop.document.text.indexOf("Thank"));
  shop.selection = new Selection(start, start);
  await put(shop, { take: "Heading" });
  check("a part goes to the cursor", shop.document.text.split("\n").slice(3, 8).join("\n"),
    `window "Shop" {\n${button}  heading "Heading"`);

  editor.language = "ja";
  const words = view("合計 = ‸\n");
  await put(words, { type: "まるめる", take: undefined });
  check("everyday words find it", editor.found.slice(0, 3), ["四捨五入", "切り捨て", "切り上げ"]);
  check("nothing is chosen, and nothing changes", words.document.text, "合計 = \n");
  editor.language = "en";
  editor.views = [];
}

// ------------------------------------------------------------ windows

// What the windows show, a line for each part.
const seen = ({ windows }) => windows.flatMap(({ title, nodes }) => [
  title, ...nodes.map((n) => [n.label ?? n.k, n.text ?? n.shown].join(": ")),
]);
const until = async (done) => {
  const end = Date.now() + 20_000;
  while (!done()) {
    if (Date.now() > end) throw new Error("nothing came");
    await new Promise((later) => setTimeout(later, 20));
  }
};
function change(document, program) {
  document.text = program;
  editor.changed.fire({ document, contentChanges: [{}] });
}
{
  const first = 'print("begins")\nwindow "Bill" {\n  total = input("Total", 1200)\n'
    + "  people = input(\"People\", 4)\n  show_big(\"Each\", total / people)\n}\n";
  const [document] = write(first);
  await command("osumium.run", document);
  const { panel } = editor;
  await until(() => editor.output !== "");
  check("a program with a window", [panel.title, editor.output, panel.pages],
    ["Bill", "begins\n", 1]);
  check("its page lets nothing in but its own script", [
    panel.html.match(/content="(default-src.*?)"/)[1].replace(/'nonce-[0-9a-f-]+'/, "NONCE"),
    panel.html.includes("{{"),
  ], ["default-src 'none'; script-src NONCE; style-src 'unsafe-inline'; img-src data:", false]);
  check("the windows", seen(await panel.ask([])),
    ["Bill", "Total: 1200", "People: 4", "Each: 300"]);
  check("after typing", seen(await panel.ask([{ w: 1, id: "number People", v: "3" }])).slice(-2),
    ["People: 3", "Each: 400"]);
  change(document, first.replace("1200", "900").replace('"Each"', '"One pays"'));
  await until(() => panel.pushed.length > 0);
  check("the window follows the program, and keeps what was typed", seen(panel.pushed.pop()),
    ["Bill", "Total: 900", "People: 3", "One pays: 300"]);
  change(document, first.replace("total / people", "total /"));
  await new Promise((later) => setTimeout(later, 1500));
  check("a program with a mistake does not take its place",
    [panel.pushed.length, seen(await panel.ask([{ w: 1, id: "number People", v: "5" }])).at(-1)],
    [0, "One pays: 180"]);
  change(document, `${first}window "Two" { }\n`);
  await until(() => panel.pages === 2);
  check("another number of windows is a new page", seen(await panel.ask([])).slice(-2),
    ["Each: 240", "Two"]);
  panel.dispose();
}
{
  const folder = join(temporary, "bills");
  mkdirSync(join(folder, "data"), { recursive: true });
  const program = 'count = 0\nwindow "Notes" {\n'
    + '  button "Add" {\n    count += 1\n    append_text("data/a.txt", "one\\n")\n  }\n  print count\n}\n';
  const document = editor.open(`file:${join(folder, "notes.os")}`, program);
  await command("osumium.run", document);
  check("no question before a program uses files", editor.shown, []);
  check("a button that writes", seen(await editor.panel.ask([{ w: 1, id: "button Add" }])).at(-1), "text: 1");
  check("the file is there", readFileSync(join(folder, "data/a.txt"), "utf8"), "one\n");
  change(document, program.replace("Notes", "More"));
  await new Promise((later) => setTimeout(later, 800));
  check("half a program does not write into files", editor.panel.pushed, []);
  await command("osumium.run", document);
  check("the windows begin anew", seen(await editor.panel.ask([])), ["More", "Add: ", "text: 0"]);
  editor.panel.dispose();
  const [untitled] = write(program);
  await command("osumium.run", untitled);
  check("a program without a folder has no files", editor.shown, [`notice: ${text.needsFolder.en}`]);
}
{
  // Pictures come once, and all of them again when the program has changed.
  const folder = join(temporary, "pets");
  mkdirSync(join(folder, "photos"), { recursive: true });
  const photo = readFileSync(join(root, "examples/windows/photos/cat.jpg"));
  writeFileSync(join(folder, "photos/cat.jpg"), photo);
  const program = 'needs files.read "photos"\nwindow "Pets" {\n  image("photos/cat.jpg")\n'
    + '  n = input("Number", 1)\n  image("<svg><!-- {n} --></svg>")\n}\n';
  const document = editor.open(`file:${join(folder, "pets.os")}`, program);
  await command("osumium.run", document);
  const pictures = ({ photos, drawings }) => [Object.entries(photos ?? {})
    .map(([n, url]) => [n, url === `data:image/jpeg;base64,${photo.toString("base64")}`]), drawings];
  check("the pictures of a window", pictures(await editor.panel.ask([])),
    [[["1", true]], { 2: "<svg><!-- 1 --></svg>" }]);
  check("only the new one", pictures(await editor.panel.ask([{ w: 1, id: "number Number", v: "5" }])),
    [[], { 3: "<svg><!-- 5 --></svg>" }]);
  change(document, program.replace("Pets", "Animals"));
  await until(() => editor.panel.pushed.length > 0);
  check("the pictures of the changed program", pictures(editor.panel.pushed.pop()),
    [[["1", true]], { 2: "<svg><!-- 1 --></svg>", 3: "<svg><!-- 5 --></svg>" }]);
  editor.panel.dispose();
}
{
  // Where VS Code is a web page there is no Node.js, and worker.js is a web
  // worker.
  const said = [];
  const page = createContext({
    Atomics, TextDecoder, TextEncoder, WebAssembly, crypto: webcrypto, performance,
    postMessage: (m) => said.push(m),
  });
  runInContext(readFileSync(join(dist, "worker.js"), "utf8"), page);
  const program = 'print("begins")\nwindow "One" {\n  show_big("Sum", input("A", 1) + 1)\n}\n';
  const about = {
    reader: "en", command: new WebAssembly.Module(readFileSync(join(dist, "compiler.wasm"))),
    runtime: JSON.parse(readFileSync(join(dist, "runtime.json"), "utf8")),
  };
  await page.onmessage({ data: { build: "Untitled-1", program, ...about } });
  await page.onmessage({ data: { start: true } });
  await page.onmessage({ data: { events: [{ w: 1, id: "number A", v: "41" }] } });
  check("a window in the web version", said.map((m) => m.text ?? (m.windows ?? m.opened
    ? seen(m.windows ?? m.opened) : m)), [
    { needs: [] }, "begins\n", ["One", "A: 1", "Sum: 2"], ["One", "A: 41", "Sum: 42"],
  ]);
  // There a program that wants a line starts over when it is typed.
  said.length = 0;
  const asks = 'x = random()\nprint("Hello")\nname = input("Name? ")\nage = input("Age? ")\n'
    + 'append_text("a.txt", name)\nprint(name, age, x == random())\n';
  page.onmessage({ data: { build: "Untitled-2", program: `needs files.write "."\n${asks}`, ...about } });
  page.onmessage({ data: { start: true } });
  page.onmessage({ data: { line: "Ada" } });
  page.onmessage({ data: { line: "36" } });
  const wrote = said.at(-1).wrote["a.txt"];
  check("typing in the web version", [said.map((m) => m.text ?? "|").join(""), said.at(-1).done,
    new TextDecoder().decode(wrote)], ["|Hello\nName? |Ada\nAge? |36\nAda 36 false\n|", 0, "Ada"]);
}
if (process.platform !== "win32") {
  // An installed command that only knows its version.
  const path = join(temporary, "osumium");
  writeFileSync(path, '#!/bin/sh\necho "osumium 0.1.0"\n');
  chmodSync(path, 0o755);
  editor.settings["osumium.path"] = path;
  const document = editor.open("file:/home/ada/sum.os", "print(input())\n");
  await command("osumium.test", document);
  const [{ execution, presentationOptions: { focus } }] = editor.tasks;
  check("the installed command", [execution, focus], [{
    command: path, args: ["test", "/home/ada/sum.os"],
    options: { cwd: "/home/ada", env: { LC_ALL: "en" } },
  }, true]);
  editor.settings["osumium.path"] = "/no/osumium";
  const other = editor.open("file:/home/ada/two.os", "print(1 + 1)\n");
  await command("osumium.run", other);
  check("no command where the settings say", [editor.shown, editor.output],
    [["warning: The setting osumium.path does not lead to an osumium command: /no/osumium"], "2\n"]);
}

context.subscriptions.forEach((s) => s.dispose());
rmSync(temporary, { recursive: true });
console.log(failed ? `the VS Code extension: ${failed} failed` : "the VS Code extension: ok");
process.exitCode = failed ? 1 : 0;
