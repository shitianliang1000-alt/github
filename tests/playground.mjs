#!/usr/bin/env node
// Tests the playground in a real browser: what somebody sees there, writes and
// presses.
//
//   node web/build.mjs && node tests/playground.mjs
//
// The browser is Chrome or Chromium: the one in the variable CHROME, or one
// that is installed.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../web/tools.mjs";
import { end, fits, Page, pause, readable, same, test, work } from "./browser.mjs";

const url = pathToFileURL(join(root, "web/dist/index.html")).href;
const TEXT = JSON.parse(readFileSync(join(root, "web/text.json"), "utf8"));
const LANGUAGES = Object.keys(TEXT.title);

const open = (options = {}) => Page.open(options.url ?? url, {
  width: 1180, height: 760, ready: "document.body.classList.contains('moving')", ...options,
});
const program = (page) => page.get("document.querySelector('.code textarea').value");
const write = (page, text) => page.paste("textbox", "Program", text);
const results = (page) => page.get("document.querySelector('#result').innerText");
async function resultShows(page, text) {
  await page.until(`document.querySelector("#result").innerText.includes(${JSON.stringify(text)})`,
    `“${text}” in the result, which is: ${await results(page)}`);
}
// What is selected in the program.
const selected = (page) => page.get(`(({ value, selectionStart, selectionEnd }) =>
  value.slice(selectionStart, selectionEnd))(document.querySelector(".code textarea"))`);
// Which things the library shows, by their ids.
const offered = (page) => page.get("[...document.querySelectorAll('#shelf [data-id]')].map((one) => one.dataset.id)");
const choose = (page, id) => page.get(`document.querySelector('#shelf [data-id="${id}"]').click()`);
// The language that the page has found for the program.
const found = (page) => page.get("document.querySelector('#found').lang");
const quiet = (page) => same(page.troubles, [], "messages of the browser");

const tests = {
  async "a program runs at once, and nothing is fetched"() {
    const page = await open();
    await page.inside("Each person");
    same(page.asked.filter((one) => !/^(file|blob|data|about):/.test(one)), [], "what the page asked for");
    quiet(page);
    await page.close();
  },

  async "windows follow what is written, and keep what was typed into them"() {
    const page = await open();
    const frame = await page.inside("Each person");
    await frame.type("textbox", "Bill", "40");
    await page.inside("$46");
    await write(page, (await program(page)).replace("Each person", "Each of us"));
    await page.inside("Each of us");
    same(await page.get("document.querySelector('#ex').value"), "", "it is no example any more");
    same(await page.frame.get("document.querySelector('input').value"), "40", "the field");
    quiet(page);
    await page.close();
  },

  async "windows can be seen as on another device"() {
    const page = await open();
    const frame = await page.inside("Each person");
    await frame.type("textbox", "Bill", "40");
    await page.inside("$46");
    const design = () => page.frame?.get("[document.documentElement.classList[0], innerWidth]").catch(() => []);
    const [here] = await design();
    for (const [name, wide] of [["ios", 430], ["windows", 560], ["android", 430], [here, 560]]) {
      await page.choose(TEXT.as.en, name === here ? "" : name);
      const end = Date.now() + 10000;
      while ((await design())?.[0] !== name && Date.now() < end) await pause(20);
      const [found, width] = await design();
      same([found, width <= wide], [name, true], `the design, ${width} wide`);
      // What was typed is still there.
      await page.inside("$46");
    }
    quiet(page);
    await page.close();
  },

  async "the windows are still there after a look at the tests"() {
    const page = await open();
    const frame = await page.inside("Each person");
    await frame.type("textbox", "Bill", "40");
    await page.inside("$46");
    await page.press("button", "Test");
    await resultShows(page, TEXT.notests.en);
    await page.press("button", "Result");
    await page.inside("$46");
    same(await page.frame.get("document.querySelector('input').value"), "40", "the field");
    quiet(page);
    await page.close();
  },

  async "a mistake is explained and put right"() {
    const page = await open();
    await write(page, "total = 40 + 2\nprnt(total)\n");
    await page.shows("'prnt' is never defined");
    await page.shows("did you mean 'print'?");
    await page.press("button", "Fix");
    await resultShows(page, "42");
    same(await program(page), "total = 40 + 2\nprint(total)\n", "the program");
    quiet(page);
    await page.close();
  },

  async "words are suggested while somebody types"() {
    const page = await open();
    await write(page, "");
    for (const key of "pri") await page.key(key);
    await page.until("document.querySelector('[role=option][aria-selected=true]')?.textContent.startsWith('print')");
    await page.key("Enter");
    for (const key of ["4", "2", "Escape", "End", "Enter"]) await page.key(key);
    for (const key of ["f", "o", "r", " ", "i", " ", "i", "n", " ", "1", ".", ".", "3", " ", "{", "Escape", "Enter"]) {
      await page.key(key);
    }
    for (const key of ["p", "r", "i", "n", "t", "(", "i", ")", "Escape"]) await page.key(key);
    same(await program(page), "print(42)\nfor i in 1..3 {\n  print(i)\n}", "the program");
    await resultShows(page, "42\n1\n2\n3");
    quiet(page);
    await page.close();
  },

  async "a program can be read in another language"() {
    const page = await open();
    await page.inside("Each person");
    const first = await program(page);
    await page.choose(TEXT.strip.en, "ja");
    await page.until("document.querySelector('.code textarea').value.includes('画面 \"Split the bill\"')");
    same(await found(page), "ja", "the language");
    await page.inside("Each person");
    await page.choose(TEXT.strip.en, "en");
    await page.until("document.querySelector('.code textarea').value.includes('window \"')");
    same(await program(page), first, "the program, back in English");
    quiet(page);
    await page.close();
  },

  async "a program can ask for a line, and an error leads to its place"() {
    const page = await open();
    await write(page, 'name = input("Your name? ")\nprint("Hello, {name}!")\nprint(1 / 0)\n');
    await page.type("textbox", TEXT.answer.en, "Ada");
    await page.key("Enter");
    await resultShows(page, "Your name? Ada\nHello, Ada!\n");
    await resultShows(page, "division by zero");
    await page.press("button", "split_bill.lang:3");
    same(await page.get("(({ value, selectionStart }) => value.slice(0, selectionStart).split('\\n').length)(document.activeElement)"),
      3, "the line of the cursor");
    // What was typed is typed again for the program as it is now.
    await write(page, 'name = input("Your name? ")\nprint("Welcome, {name}!")\n');
    await resultShows(page, "Your name? Ada\nWelcome, Ada!\n");
    quiet(page);
    await page.close();
  },

  async "the language of a program is found while somebody writes"() {
    const page = await open();
    for (const [text, language] of [
      ["もし 3 > 2 なら { 表示(「はい」) }", "ja"],
      ["x = 3\nsi x > 2 { imprimir(x) }", "es"],
      ["pour x dans 1..3 { afficher(x) }", "fr"],
      ["se 3 > 2 { mostrar(\"Olá\") }", "pt"],
      ["만약 3 > 2 { 출력(3) }", "ko"],
      ["如果 3 > 2 { 打印(3) }", "zh"],
      ["si = 3\nprint(si)", "en"],
    ]) {
      await write(page, text);
      await page.until(`document.querySelector("#found").lang === ${JSON.stringify(language)}`, language);
      same(await page.get("document.querySelector('#into').value"), language, "the menu");
      same(await page.get("document.querySelector('#problem').hidden"), true, `no mistake in ${text}`);
    }
    quiet(page);
    await page.close();
  },

  async "tests of a program"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "hello.lang");
    await resultShows(page, "Hello");
    await page.press("button", "Test");
    await resultShows(page, "passed, 0 failed");
    await write(page, "print(1)\n");
    await resultShows(page, TEXT.notests.en);
    quiet(page);
    await page.close();
  },

  async "a program has its files beside it"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "budget.lang");
    await resultShows(page, "合計");
    await page.press("button", "data/家計簿.csv");
    const rows = await page.get("document.querySelector('.code:not([hidden]) textarea').value");
    await page.paste("textbox", "File", `${rows.trimEnd()}\n2026-12-28,食費,9876543\n`);
    await resultShows(page, "食費: 9,885,533円");
    quiet(page);
    await page.close();
  },

  async "a program that writes files starts when somebody says so"() {
    const page = await open();
    await page.inside("Each person");
    await write(page, 'needs files.write "."\nwrite_text("note.txt", "milk")\nprint("written")\n');
    await page.shows(TEXT.waits.en);
    await page.inside("Each person");
    same(await page.get("document.querySelectorAll('.tab').length"), 1, "files so far");
    await page.press("button", "Run");
    await resultShows(page, "written");
    await page.press("button", "note.txt");
    same(await page.get("document.querySelector('.code:not([hidden]) textarea').value"), "milk", "the file");
    quiet(page);
    await page.close();
  },

  async "pictures of one's own"() {
    const page = await open();
    const { result } = await page.tell("Runtime.evaluate", { expression: "document.querySelector('#file')" });
    await page.tell("DOM.setFileInputFiles", {
      objectId: result.objectId, files: [join(root, "examples/windows/photos/lake.jpg")],
    });
    await page.shows("lake.jpg");
    await page.press("button", "split_bill.lang");
    await write(page, 'needs files.read "."\nwindow "Trip" {\n  image("lake.jpg", "The lake")\n}\n');
    const frame = await page.inside("Trip");
    await frame.until("document.querySelector('img')?.naturalWidth > 100", "the picture");
    quiet(page);
    await page.close();
  },

  async "a link holds a program"() {
    const page = await open({ before: "navigator.clipboard.writeText = async (text) => { window.copied = text; };" });
    const text = 'print("shared {1 + 1}")\n';
    await write(page, text);
    await page.press("button", "Share");
    await page.until("window.copied");
    const other = await open({ url: await page.get("window.copied") });
    await resultShows(other, "shared 2");
    same(await program(other), text, "the program");
    quiet(page);
    quiet(other);
    await Promise.all([page.close(), other.close()]);
  },

  async "a program can be taken away, as a file and as a page"() {
    const saved = join(work, "saved");
    mkdirSync(saved);
    const page = await open({ saved });
    await page.inside("Each person");
    const files = ["split_bill.lang", "split_bill.html"].map((name) => join(saved, name));
    for (const [i, name] of ["save.lang", "save.html"].entries()) {
      await page.press("button", "Save");
      await page.press("button", TEXT[name].en);
      for (let left = 200; left > 0 && !existsSync(files[i]); left -= 1) await pause(20);
    }
    same(readFileSync(files[0], "utf8"), await program(page), "the file");
    const other = await Page.open(pathToFileURL(files[1]).href);
    await other.shows("Each person");
    quiet(page);
    quiet(other);
    await Promise.all([page.close(), other.close()]);
  },

  async "an AI can be taught Lang, and its answer becomes the program"() {
    const page = await open({ before: "navigator.clipboard.writeText = async (text) => { window.copied = text; };" });
    await page.choose(TEXT.ex.en, "ai");
    await page.shows(TEXT.ai3.en);
    await page.press("button", TEXT.aicopy.en);
    await page.until("window.copied?.startsWith('# Writing programs in Lang')");
    await page.until("window.copied.includes('table(sorted(totals, amount => amount, \"desc\"))')");
    const lines = ['needs files.read "./data"', 'rows = read_csv("./data/sales.csv")', 'print("sum:", sum(rows.price))'];
    await page.paste("textbox", TEXT.answerofai.en, ["Here it is:", "", "```csv", "item,price", "```", "", "```lang", ...lines,
      "```", "", "Good luck!", ""].join("\n"));
    await page.until("!document.querySelector('#ai').open");
    same(await program(page), `${lines.join("\n")}\n`, "the program");
    // The file that it reads can be any one, under this name.
    const give = async (input, name, text) => {
      writeFileSync(join(work, name), text);
      const { result } = await page.tell("Runtime.evaluate", { expression: `document.querySelector("${input}")` });
      await page.tell("DOM.setFileInputFiles", { objectId: result.objectId, files: [join(work, name)] });
    };
    await page.tell("Page.setInterceptFileChooserDialog", { enabled: true });
    await page.press("button", TEXT.choosefile.en.replace("{0}", "data/sales.csv"));
    await give("#one", "december.csv", "item,price\ntea,3\nrice,9\n");
    await resultShows(page, "sum: 12");
    // One with the right name goes to the right place.
    await give("#file", "sales.csv", "item,price\ntea,4\nrice,9\n");
    await resultShows(page, "sum: 13");
    same(await page.get("[...document.querySelectorAll('.tab')].map((one) => one.textContent)"),
      ["app.lang", "data/sales.csv"], "the files");
    quiet(page);
    await page.close();
  },

  async "a program from another language is mended as a whole"() {
    const page = await open();
    await write(page, 'prices = [30, 80, 25]\nfor i in range(1, 3):\n    print(f"{i}: {prices[i]}")\n');
    await page.press("button", TEXT.fix.en);
    await resultShows(page, "2: 25");
    await write(page, "distance = 3 km\nprnt(distnce)\n");
    await page.press("button", TEXT.fixall.en);
    await resultShows(page, "3 km");
    quiet(page);
    await page.close();
  },

  async "a program without an end can be stopped"() {
    const page = await open();
    await write(page, "n = 0\nwhile true {\n  n += 1\n}\n");
    await page.press("button", "Run");
    await page.press("button", "Stop");
    await resultShows(page, TEXT.stopped.en);
    await write(page, 'window "Loop" { button "Begin" { while true { x = 1 } } }\ntest "loop" { while true { x = 1 } }\n');
    await (await page.inside("Begin")).press("button", "Begin");
    await page.press("button", "Stop");
    await resultShows(page, TEXT.stopped.en);
    await page.press("button", "Test");
    await page.press("button", "Stop");
    await resultShows(page, TEXT.stopped.en);
    await page.press("button", "Result");
    await write(page, 'print("on we go")\n');
    await resultShows(page, "on we go");
    quiet(page);
    await page.close();
  },

  async "what somebody wrote is there again the next time"() {
    const page = await open();
    await write(page, 'print("still here")\n');
    await resultShows(page, "still here");
    await page.close();
    const next = await open({ after: page });
    await resultShows(next, "still here");
    await next.close();
  },

  async "parts put a window together, one after the other"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "new");
    same(await program(page), "", "a new program");
    await page.press("button", "Money");
    await page.inside("My window");
    same(await selected(page), "Price", "what to write first");
    // What is typed goes there, and the next part after the last.
    await page.paste("textbox", "Program", "x");
    await page.key("Control+z");
    await page.press("button", "Counter");
    same(await selected(page), "Count", "the label of the button");
    same(await program(page), `times = 0

window "My window" {
  price = input("Price", $12)
  button "Count" { times += 1 }
  show_big("Times", times)
}
`, "the program");
    const frame = await page.inside("Count");
    await frame.press("button", "Count");
    await frame.until("document.body.innerText.includes('1')", "one press in the window");
    quiet(page);
    await page.close();
  },

  async "a design is for what the cursor is at, and colors change with each press"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "new");
    await page.press("button", "Button");
    await page.until("document.querySelector('#for')?.textContent === 'Button \"Press\"'", "what a design is for");
    await page.press("button", "Corners");
    same(await selected(page), "4", "the corners");
    await choose(page, "look:color");
    same((await program(page)).split("\n")[1], '  button("Press", corners: 4, color: "#d2477c") {', "the button");
    await page.press("button", "Words");
    await choose(page, "color:green");
    await choose(page, "color:sky_blue");
    same((await program(page)).split("\n")[1], '  button("Press", corners: 4, color: "sky blue") {', "the button");
    quiet(page);
    await page.close();
  },

  async "everyday words find what there is"() {
    const page = await open();
    await page.press("button", "Parts");
    for (const [asked, ...wanted] of [
      ["dice", "word:random", "word:random_int"], ["サイコロ", "word:random"], ["ボタン", "part:button"], ["ぼたん", "part:button"],
      ["boton", "part:button"], ["round corners", "look:corners"], ["multiply", "sign:*"], ["kilogramo", "unit:kg"],
      ["red", "color:red"], ["저장", "word:write_text"],
    ]) {
      await page.paste("searchbox", TEXT.search.en, asked);
      const got = (await offered(page)).slice(0, 6);
      same(wanted.filter((id) => !got.includes(id)), [], `what is missing for ${asked} in ${got.join(", ")}`);
    }
    await page.paste("searchbox", TEXT.search.en, "xyzzy");
    await page.shows(TEXT.nofound.en);
    await page.key("Escape");
    same((await offered(page))[0], "part:window", "all of it again");
    await page.key("Escape");
    same(await page.get("[document.querySelector('#library').hidden, document.activeElement.ariaLabel]"),
      [true, "Program"], "closed, and back in the program");
    quiet(page);
    await page.close();
  },

  async "the library by keyboard"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "new");
    await page.get("document.querySelector('#shelf [tabindex=\"0\"]').focus()");
    for (const key of ["ArrowRight", "ArrowDown", "ArrowDown", "ArrowLeft"]) await page.key(key);
    const now = await page.get("document.activeElement.dataset.id");
    same(/^part:/.test(now) && now !== "part:window", true, `another part: ${now}`);
    same(await page.get("document.querySelectorAll('#shelf [tabindex=\"0\"]').length"), 1, "one to come back to");
    await page.key("Enter");
    await page.inside("My window");
    // What to write first can be written at once, and the way back is short.
    same(await page.get("document.activeElement.ariaLabel"), "Program", "where the keyboard is");
    same(await selected(page) !== "", true, "something is selected");
    same(await page.get("document.querySelector('#shelf [tabindex=\"0\"]').dataset.id"), now, "where Tab goes");
    quiet(page);
    await page.close();
  },

  async "a photo from the library"() {
    const page = await open();
    await page.choose(TEXT.ex.en, "new");
    await page.tell("Page.setInterceptFileChooserDialog", { enabled: true });
    await page.press("button", "Photo");
    const { result } = await page.tell("Runtime.evaluate", { expression: "document.querySelector('#one')" });
    await page.tell("DOM.setFileInputFiles", {
      objectId: result.objectId, files: [join(root, "examples/windows/photos/lake.jpg")],
    });
    const frame = await page.inside("My window");
    await frame.until("document.querySelector('img')?.naturalWidth > 100", "the picture");
    same((await program(page)).split("\n")[0], 'needs files.read "."', "the permission");
    same(await selected(page), "lake", "the description");
    quiet(page);
    await page.close();
  },

  async "a phone shows one side at a time"() {
    const page = await open({ width: 390, height: 780 });
    const seen = () => page.get("['#sheet', '#result'].filter((part) => document.querySelector(part).checkVisibility())");
    same(await seen(), ["#sheet"], "what is seen first");
    await page.press("button", "Result");
    same(await seen(), ["#result"], "what is seen then");
    await page.inside("Each person");
    await page.press("button", "Program");
    same(await seen(), ["#sheet"], "what is seen in the end");
    quiet(page);
    await page.close();
  },

  async "without workers, programs run in the page"() {
    for (const before of [
      "delete window.Worker;",
      "window.Worker = class { constructor() { setTimeout(() => this.onerror?.(new Event('error'))); } postMessage() {} terminate() {} };",
    ]) {
      const page = await open({ before });
      await page.inside("Each person");
      await write(page, 'name = input("Who? ")\nprint("Hello, {name}!")\n');
      await page.type("textbox", TEXT.answer.en, "Ada");
      await page.key("Enter");
      await resultShows(page, "Hello, Ada!");
      quiet(page);
      await page.close();
    }
  },

  async "a browser that is too old is told so"() {
    const page = await open({ before: "delete window.DecompressionStream;", ready: "document.querySelector('.note')" });
    await page.shows(TEXT.nowasm.en);
    quiet(page);
    await page.close();
  },
};

// The page in each language: its first program, what it says about Lang, and
// whether everything can be read and has room.
for (const language of LANGUAGES) {
  tests[`the page in ${language}`] = async () => {
    const page = await open();
    await page.choose("Language", language);
    same(await page.get("[document.documentElement.lang, document.title]"), [language, TEXT.title[language]], "the page");
    same(await found(page), language, "the language of the program");
    await page.until("document.querySelector('iframe')");
    await fits(page);
    await readable(page, "light");
    await page.dark(true);
    await readable(page, "dark");
    for (const [i, sample] of ["s1", "s2", "s3", "s5", "s4"].entries()) {
      const [code, result] = TEXT[sample][language].split("\n→ ");
      await page.get(`document.querySelectorAll(".sample button")[${i}].click()`);
      same(await program(page), code, "the program of a sample");
      if (result) await resultShows(page, result);
      else await page.inside(/["「](.*?)["」]/.exec(code)[1]);
      same(await page.get("document.querySelector('#problem').hidden"), true, `no mistake in ${code}`);
    }
    // Every part of the library, one after the other, in one window.
    await page.choose(TEXT.ex[language], "new");
    const parts = (await offered(page)).filter((id) => /^part:/.test(id) && id !== "part:photo");
    for (const id of parts) await choose(page, id);
    const line = (await program(page)).trimEnd().split("\n").length;
    same(line > 40, true, `every part in ${await program(page)}`);
    await page.inside(/["「](.*?)["」]/.exec(await program(page))[1]);
    same(await page.get("document.querySelector('#problem').hidden"), true, `no mistake in ${await program(page)}`);
    same(await found(page), language, "the language of the parts");
    await readable(page, "the library, dark");
    await page.dark(false);
    await readable(page, "the library, light");
    await page.get("document.querySelector('#kinds [value=words]').click()");
    await readable(page, "the words of the library");
    await page.choose(TEXT.ex[language], "ai");
    await page.size(320, 640);
    same(await page.get(`[...document.querySelectorAll("#ai, #ai button")]
      .every((part) => part.scrollWidth <= part.clientWidth)`), true, "room for what to ask an AI");
    await readable(page, "what to ask an AI");
    quiet(page);
    await page.close();
  };
}

// Three of them at a time.
const names = Object.keys(tests).filter((name) => process.argv.length < 3
  || process.argv.slice(2).some((topic) => name.includes(topic)));
await Promise.all([1, 2, 3].map(async () => {
  while (names.length > 0) {
    const name = names.shift();
    await test(name, tests[name]);
  }
}));
await end("playground");
