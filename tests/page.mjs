#!/usr/bin/env node
// Tests programs with windows in a real browser: what somebody sees, types
// and presses there, for each way to run such a program.
//
//   node tests/page.mjs build/lang.wasm [build/lang] [--pictures FOLDER] [--only WORDS]
//
// build/lang is the command as an executable, where there is one. The browser
// is Chrome or Chromium: the one in the variable CHROME, or one that is
// installed. With --pictures, the pictures of the documents are made again.

import { spawn } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { onWindows } from "../host/serve.mjs";
import { DEVICES, end, fits, Page, pause, readable, same, test, work } from "./browser.mjs";

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const words = process.argv.slice(2);
const at = words.indexOf("--pictures");
const pictures = at < 0 ? null : resolve(words.splice(at, 2)[1]);
const [module, native] = words.map((w) => resolve(w));
if (!module) {
  console.error("usage: node tests/page.mjs build/lang.wasm [build/lang] [--pictures FOLDER]");
  process.exit(2);
}
// -------------------------------------------------------------- the programs

// Starts a program that serves its own page. BROWSER keeps it from opening
// one itself.
async function serve(command, args, cwd = work, env = {}) {
  const program = spawn(command, args, { cwd, env: { ...process.env, BROWSER: "true", LC_ALL: "en", LANG_CACHE: "off", ...env } });
  let said = "";
  const ended = new Promise((done) => program.on("exit", (code) => done(code)));
  const url = await new Promise((done, fail) => {
    program.stderr.on("data", (some) => {
      said += some;
      const address = said.match(/http:\S+/);
      if (address) done(address[0]);
    });
    program.on("close", () => fail(new Error(`the program ended: ${said}`)));
  });
  return { url, ended, stop: () => program.kill() };
}

const run = (args) => new Promise((done, fail) => {
  const program = spawn(process.execPath, [join(root, "host/run.mjs"), "--allow", module, "--allow", "--runtime", join(root, "runtime"), ...args], { cwd: work });
  let said = "";
  program.stdout.on("data", (some) => { said += some; });
  program.stderr.on("data", (some) => { said += some; });
  program.on("exit", (code) => (code === 0 ? done() : fail(new Error(said))));
});

const command = (...args) => [process.execPath, [join(root, "host/run.mjs"), "--allow", module, "--allow", "--runtime", join(root, "runtime"), ...args]];

const ways = {
  "as one page": async (file) => {
    const page = join(work, `${basename(file, ".lang")}.html`);
    await run(["build", file, page]);
    return { url: pathToFileURL(page).href };
  },
  "with Node.js": (file, cwd, env) => serve(...command(file), cwd, env),
};
if (native) {
  ways["as an executable"] = (file, cwd, env) => serve(native, ["--allow", "--runtime", join(root, "runtime"), file], cwd, env);
}

// ----------------------------------------------------------------- the tests

writeFileSync(join(work, "party.lang"), `
guests = []
ticks = 0
prices = [1200円, 1500円, 1800円]
window "Party" {
  total = input("Total", 12800円)
  people = slider("People", 1..10, 4)
  unit = select("Round up to", [1円, 10円, 100円], 10円)
  show_big("Each", ceil(total / people / unit) * unit)
  guest = input("Guest")
  button "Invite" {
    if guest != "" {
      push(guests, guest)
      reset("Guest")
    }
  }
  print "Guests: {join(guests, " and ")}."
}
window "Menu" {
  number = input("Menu number", 1)
  print "It costs {prices[number]}."
  timer(100 ms) { ticks += 1 }
  if ticks > 2 { print "The clock runs." }
  button "Go home" { exit(3) }
}
`);

for (const [way, start] of Object.entries(ways)) {
  let program;
  let page;
  await test(`${way}: the window opens`, async () => {
    program = await start("party.lang");
    page = await Page.open(program.url);
    await page.shows("Each 3,200円");
    same(await page.get("document.documentElement.lang"), "en", "the language");
  });
  if (!page) continue;

  await test(`${way}: the result follows what somebody types`, async () => {
    await page.type("textbox", "Total", "15000");
    await page.shows("Each 3,750円");
    same(await page.focus(), ["Total", "15000"], "the field");
  });

  await test(`${way}: sliders and choices`, async () => {
    await page.of(await page.find("slider", "People"), "this.focus();");
    await page.key("ArrowRight");
    await page.shows("Each 3,000円");
    await page.key("ArrowRight");
    await page.shows("Each 2,500円");
    await page.key("ArrowRight");
    await page.shows("Each 2,150円");
    await page.press("radio", "100円");
    await page.shows("Each 2,200円");
  });

  await test(`${way}: something that is no number says so, and is corrected before a button is pressed`, async () => {
    await page.type("textbox", "Guest", "Ada");
    await page.type("textbox", "Total", "many");
    await page.until("document.activeElement.getAttribute('aria-invalid') === 'true'", "the mark on the field");
    await page.press("button", "Invite");
    await page.until("document.activeElement.value === 'many'", "the focus on the wrong field");
    if ((await page.text()).includes("Guests: Ada")) throw new Error("the button did its work");
    await page.type("textbox", "Total", "14000円");
    await page.shows("Each 2,000円");
    same(await page.get("document.querySelectorAll('[aria-invalid=true]').length"), 0, "wrong fields");
  });

  await test(`${way}: Enter in a field presses the button after it`, async () => {
    await page.type("textbox", "Guest", "Grace");
    await page.key("Enter");
    await page.shows("Guests: Grace.");
    await page.until("document.activeElement.value === ''", "an empty field");
    same(await page.focus(), ["Guest", ""], "the field");
  });

  await test(`${way}: a text that is still being put together does not count`, async () => {
    await page.tell("Input.imeSetComposition", { text: "たろう", selectionStart: 3, selectionEnd: 3 });
    await page.key("Enter");
    await pause(100);
    if ((await page.text()).includes("たろう")) throw new Error("it counted");
    await page.tell("Input.insertText", { text: "太郎" });
    await page.key("Enter");
    await page.shows("Guests: Grace and 太郎.");
  });

  await test(`${way}: the other window is behind a tab, and its timer runs`, async () => {
    await page.press("tab", "Menu");
    await page.shows("It costs 1200円.");
    await page.shows("The clock runs.");
    await page.key("ArrowLeft");
    await page.shows("Guests: Grace and 太郎.");
    await page.key("ArrowRight");
    await page.shows("It costs 1200円.");
  });

  await test(`${way}: a mistake is shown in the window until it is gone`, async () => {
    await page.type("textbox", "Menu number", "9");
    await page.shows("party.lang:21");
    await page.type("textbox", "Menu number", "2");
    await page.shows("It costs 1500円.");
    if ((await page.text()).includes("party.lang")) throw new Error("the mistake is still there");
  });

  if (program.ended) {
    await test(`${way}: the page can be loaded again, and only this page gets answers`, async () => {
      await page.tell("Page.reload");
      await pause(50);
      await page.shows("Guests: Grace and 太郎.");
      const { origin, port } = new URL(program.url);
      const strange = [
        [origin, {}],
        [`${program.url}x`, {}],
        [program.url, { method: "POST", body: "[]", headers: { origin: "http://example.com" } }],
        [`http://localhost:${port}${new URL(program.url).pathname}`, {}],
      ];
      for (const [url, how] of strange) same((await fetch(url, how)).status, 404, url);
    });
  }

  await test(`${way}: nothing goes out or comes in from elsewhere`, async () => {
    const place = program.url.startsWith("file:") ? "file:" : program.url;
    same(page.asked.filter((url) => !url.startsWith(place)), [], "requests");
    same(page.troubles, [], "messages of the browser");
    same(await page.get("fetch('http://127.0.0.1:9/').then(() => 'sent', () => 'refused')"), "refused", "a request");
    page.troubles.length = 0;
  });

  await test(`${way}: exit ends the program`, async () => {
    if (program.ended) await page.press("tab", "Menu");
    await page.press("button", "Go home");
    await page.shows("ended");
    if (program.ended) same(await program.ended, 3, "its number");
  });
  await page.close();
  program.stop?.();
}

await test("BROWSER names the browser that opens the window", async () => {
  // A browser that only writes down what it is told to open.
  const browser = join(work, "my browser");
  writeFileSync(browser, `#!/bin/sh\necho "$@" > "$0.txt.new"\nmv "$0.txt.new" "$0.txt"\n`, { mode: 0o755 });
  mkdirSync(join(work, "bin"), { recursive: true });
  writeFileSync(join(work, "bin/surf"), `#!/bin/sh\nexec "${browser}" "$@"\n`, { mode: 0o755 });
  const PATH = `${join(work, "bin")}:${process.env.PATH}`;
  for (const way of ["with Node.js", "as an executable"].filter((one) => ways[one])) {
    for (const [BROWSER, first] of [[browser, ""], ["surf", ""], ["surf --private", "--private "]]) {
      rmSync(`${browser}.txt`, { force: true });
      const program = await ways[way]("party.lang", work, { BROWSER, PATH });
      for (let i = 0; i < 100 && !existsSync(`${browser}.txt`); i += 1) await pause(50);
      same(readFileSync(`${browser}.txt`, "utf8"), `${first}${program.url}\n`, `${way}, BROWSER=${BROWSER}`);
      program.stop();
    }
  }
});

await test("the browser on Windows", async () => {
  const at = "http://127.0.0.1:5000/abc/";
  const env = { ProgramFiles: "C:\\Program Files", "ProgramFiles(x86)": "C:\\Program Files (x86)" };
  const edge = "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe";
  const said = (...args) => JSON.stringify(onWindows(at, ...args));
  same(said(env, (file) => file === edge), JSON.stringify([edge, [`--app=${at}`]]), "a window of Edge");
  same(said(env, () => false), JSON.stringify(["cmd", ["/c", "start", "", at]]), "without Edge");
  same(said({ ...env, BROWSER: "firefox" }, () => true), JSON.stringify(["cmd", ["/c", "start", "", "firefox", at]]), "BROWSER");
});

await test("a program ends when its page is closed", async () => {
  const program = await (ways["as an executable"] ?? ways["with Node.js"])("party.lang");
  const page = await Page.open(program.url);
  await page.close();
  same(await program.ended, 0, "its number");
});

// -------------------------------------------------------------- the pictures

cpSync(join(root, "examples/windows/photos"), join(work, "photos"), { recursive: true });
writeFileSync(join(work, "pictures.lang"), `
needs files.read "photos"
window "Pictures" {
  image("photos/lake.jpg", "A lake")
  row { image("photos/cat.jpg"); image("photos/forest.jpg", "Fir trees") }
  row { image("photos/cat.jpg", "The cat again"); print "Momo" }
  card "The sea" { image("photos/sea.jpg", "Waves"); print "Warm" }
  dots = slider("Dots", 1..9, 3)
  circles = map(1..dots, i => "<circle cx='{10 * i}' cy='50' r='{10 / 3}' fill='accentColor'/>")
  image("<svg viewBox='0 0 100 100'>{join(circles, "")}</svg>", "{dots} dots")
  image("<svg viewBox='0 0 100 20'><title>A line</title><path d='M5 10H95' stroke='black' stroke-width='6'/></svg>")
  image("<svg viewBox='0 0 9 9'><circle></svg>", "a broken one")
}
`);
// The pictures of a page: their names, whether they are there, and how wide
// they are.
const shownIn = (page) => page.get(`Array.from(document.images)
  .map((one) => [one.alt, one.naturalWidth, Math.round(one.getBoundingClientRect().width)])`);
for (const [way, start] of Object.entries(ways)) {
  await test(`${way}: pictures`, async () => {
    const program = await start("pictures.lang");
    const page = await Page.open(program.url);
    await page.shows("This picture cannot be shown.");
    await page.until("Array.from(document.images).filter((one) => one.naturalWidth > 0).length === 7", "the pictures");
    same((await shownIn(page)).slice(0, 7).map(([name, natural]) => [name, natural]), [["A lake", 1200], ["cat", 800],
      ["Fir trees", 800], ["The cat again", 800], ["Waves", 1200], ["3 dots", 100], ["A line", 100]], "the pictures");
    const [cat, trees] = await page.get(`["cat", "Fir trees"].map((name) =>
      Math.round(Array.from(document.images).find((one) => one.alt === name).getBoundingClientRect().height))`);
    if (Math.abs(cat - trees) > 1) throw new Error(`side by side they are ${cat} and ${trees} high`);

    await page.of(await page.find("slider", "Dots"), "this.focus();");
    await page.key("ArrowRight");
    await page.until("Array.from(document.images).some((one) => one.alt === '4 dots')", "another drawing");
    const drawing = decodeURIComponent(await page.get("Array.from(document.images).find((one) => one.alt === '4 dots').src"));
    same([drawing.match(/<circle/g).length, /…|accentColor/.test(drawing)], [4, false], "the drawing");

    // The large view, without a mouse.
    await page.of(await page.find("button", "A lake"), "this.focus();");
    await page.key("Enter");
    await page.find("button", "Close");
    same((await shownIn(page)).at(-1).slice(0, 2), ["A lake", 1200], "the large picture");
    await page.key("Escape");
    await page.until("!document.querySelector('dialog')", "the end of the large view");
    same(await page.get("document.activeElement.firstChild.alt"), "A lake", "the focus");

    // Black lines need something light behind them. The page finds that out
    // when it has the picture.
    await page.dark(true);
    await page.until(`Array.from(document.images).find((one) => one.alt === "A line")
      .closest(".picture").classList.contains("paper")`, "the paper of the line");
    same(await page.get(`["A line", "A lake"].map((name) => getComputedStyle(
      Array.from(document.images).find((one) => one.alt === name)).backgroundColor)`),
    ["rgb(255, 255, 255)", "rgba(0, 0, 0, 0)"], "the paper");
    await readable(page, "dark");
    await fits(page);
    same(page.asked.filter((url) => !/^data:|^file:/.test(url) && !url.startsWith(program.url)), [], "requests");
    same(page.troubles, [], "messages of the browser");
    await page.close();
    program.stop?.();
  });
}

await test("a comma stands before the decimals where people write 3,20", async () => {
  writeFileSync(join(work, "weight.lang"), `window "Fruit" {
  weight = input("Weight", 2.5 kg)
  boxes = input("Boxes", 3)
  show("Together", weight * boxes)
}
`);
  const program = await ways["with Node.js"]("weight.lang");
  const here = await Page.open(program.url);
  await here.shows("Together 7.5 kg");
  await here.type("textbox", "Weight", "3,20");
  await here.shows("this is not a number");
  await here.close();
  const there = await Page.open(program.url, { locale: "de-DE" });
  await there.type("textbox", "Weight", "3,20");
  await there.shows("Together 9.6 kg");
  await there.type("textbox", "Weight", "1.250");
  await there.shows("this can be 1250 or 1.25: write one of them");
  await there.type("textbox", "Weight", "1.250,5");
  await there.shows("Together 3751.5 kg");
  await there.type("textbox", "Boxes", "3,5");
  await there.press("textbox", "Boxes");
  await there.key("ArrowUp");
  await there.shows("Together 5627.25 kg");
  await there.close();
});

await test("the scale of a chart has the same signs as its numbers", async () => {
  writeFileSync(join(work, "gastos.lang"), `ventana "Gastos" {
  gráfico_de_líneas(\{ene: 10100 €, feb: 11600 €, mar: 10850.5 €\})
}
`);
  const program = await ways["with Node.js"]("gastos.lang");
  const page = await Page.open(program.url);
  await page.until("document.querySelectorAll('.plot text').length > 5", "the chart");
  const signs = await page.get("[...document.querySelectorAll('.plot text')].map((one) => one.textContent).join('|')");
  same(signs.includes(","), false, `a comma in ${signs}`);
  same(/10\.5\smil.*10\s850\.50\s€/.test(signs), true, `the scale and the last number: ${signs}`);
  await page.close();
});

await test("a page takes files with it", async () => {
  cpSync(join(root, "examples/windows/album.lang"), join(work, "album.lang"));
  await run(["build", "album.lang", "album.html", "--with", "photos"]);
  const page = await Page.open(pathToFileURL(join(work, "album.html")).href, { width: 360 });
  await page.until("document.images.length === 5 && Array.from(document.images).every((one) => one.naturalWidth > 0)", "the pictures");
  same(await page.get("Array.from(document.querySelectorAll('option'), (one) => one.textContent)"),
    ["cat.jpg", "forest.jpg", "lake.jpg", "sea.jpg"], "the choice");
  await page.close();
});

await test("a page that would save something says that it cannot", async () => {
  writeFileSync(join(work, "notes.lang"), 'needs files.write "."\nwindow { button "Save" { write_text("a.txt", "x") } }\n');
  const page = await Page.open((await ways["as one page"]("notes.lang")).url);
  await page.press("button", "Save");
  await page.shows("file 'a.txt': nothing can be saved here");
  await page.close();
});

// ---------------------------------------------------------------- the colors

const HUES = ["red", "orange", "yellow", "lime", "green", "teal", "sky blue", "blue", "navy", "purple",
  "pink", "brown", "gray", "black", "white", "light green", "dark red"];
writeFileSync(join(work, "hues.lang"), `
window "None" { print "The window has its own color."; button "Go" { }; button "Stop" { } }
for name in ${JSON.stringify(HUES)} {
  window name {
    color(name)
    heading "Heading"
    size = select("Size", ["Small", "Large"], "Large")
    number = input("Number", 3)
    level = slider("Level", 0..10, 4)
    on = checkbox("On", true)
    color(name) { heading "Words"; print "These words have the color." }
    show_big("Number", number)
    button "Go" { print "Gone." }
    card "Card" { color(name); print "Text in a card"; button "Again" { } }
    card "Other" { button "Main" { }; button "Second" { } }
    chart({a: 1, b: 2})
  }
}
`);
await test("every color can be read by day and by night", async () => {
  const program = await ways["as one page"]("hues.lang");
  const page = await Page.open(program.url);
  await readableEverywhere(page, ["None", ...HUES]);
  same(page.troubles, [], "messages of the browser");
  await page.close();
});

// Whether the words of these windows can be read with the design of every
// device, by day and by night.
async function readableEverywhere(page, names) {
  const poor = [];
  for (const dark of [false, true]) {
    await page.dark(dark);
    for (const name of names) {
      await page.press("tab", name);
      for (const device of Object.keys(DEVICES)) {
        await page.device(device);
        await readable(page, `${name}, ${device}, ${dark ? "dark" : "light"}`).catch((e) => poor.push(e.message));
      }
    }
  }
  if (poor.length > 0) throw new Error(poor.join("\n"));
}

// ---------------------------------------------------------------- devices

globalThis.matchMedia ??= () => ({ matches: false, addEventListener() {} });
const { deviceOf } = await import("../runtime/page/window.js");
await test("a browser says which device it is on", async () => {
  for (const [name, { agent, platform, touches }] of Object.entries(DEVICES)) {
    same(deviceOf({ userAgent: agent, platform, maxTouchPoints: touches }), name, name);
  }
  // An iPad says that it is a Mac.
  same(deviceOf({ userAgent: DEVICES.mac.agent, platform: "MacIntel", maxTouchPoints: 5 }), "ios", "an iPad");
  same(deviceOf({
    userAgent: "Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/145.0.0.0 Safari/537.36",
    platform: "Linux x86_64",
  }), "android", "a Chromebook");
  for (const [platform, name] of [["macOS", "mac"], ["Windows", "windows"], ["Android", "android"],
    ["Chrome OS", "android"], ["Linux", "linux"], ["iOS", "ios"]]) {
    same(deviceOf({ userAgentData: { platform } }), name, platform);
  }
  same(deviceOf({}), "linux", "one that says nothing");
});

// Every part that windows have, each with something to see.
writeFileSync(join(work, "parts.lang"), `
left = ["Milk", "Bread"]
window "Parts" {
  next = input("What to buy")
  button "Add" { push(left, next) }
  for one in left {
    row { checkbox(one); button "Remove" { print one } }
  }
  people = input("People", 4)
  price = input("Price", $12)
  name = input("Name", "Ana")
  note = input("Note", "Two\\nlines")
  day = input("Day", today())
  size = select("Size", ["S", "M", "L"], "M")
  place = select("Place", ["Rome", "Paris", "Tokyo", "Seoul", "Lima", "Cairo", "Oslo", "Berlin"])
  much = slider("Much", 1..10, 4)
  gift = checkbox("A gift", true)
  button "Send" { print "Sent." }
  button "Later" { print "Later." }
}
window "Other" { print "Nothing yet." }
`);
await test("windows look like the programs of the device they are on", async () => {
  const program = await ways["as one page"]("parts.lang");
  const seen = new Set();
  for (const [name, { letters, button }] of Object.entries(DEVICES)) {
    const page = await Page.open(program.url, { width: 420, device: name });
    await page.type("textbox", "People", "x");
    const look = await page.get(`(() => {
      const of = (selector) => getComputedStyle(document.querySelector(selector));
      const button = Array.from(document.querySelectorAll(".press")).find((one) => one.textContent === "Send");
      return {
        letters: Number.parseFloat(getComputedStyle(document.body).fontSize), button: button.offsetHeight,
        all: ["--thumb", "--thumb-high", "--track", "--switch", "--round"].map((n) => of(":root").getPropertyValue(n))
          .concat(of("body").backgroundColor, getComputedStyle(button).backgroundColor, of(".slider input").getPropertyValue("--groove")),
        // Names that no design gives a value.
        lost: Array.from(document.querySelectorAll("body, body *")).filter((one) => one.checkVisibility()
          && ["--accent", "--ink", "--quiet", "--sheet", "--field", "--rest", "--off", "--knob", "--lift", "--wrong"]
            .some((n) => getComputedStyle(one).getPropertyValue(n) === "")).length,
      };
    })()`);
    same([Math.round(look.letters * 100) / 100, look.button, look.lost], [Math.round(letters * 100) / 100, button, 0], name);
    seen.add(JSON.stringify(look.all));
    for (const dark of [false, true]) {
      await page.dark(dark);
      await readable(page, `${name}, ${dark ? "dark" : "light"}`);
      await fits(page);
    }
    // What is moved and pressed works with each.
    await page.type("textbox", "People", "7");
    await page.press("button", "Send");
    await page.shows("Sent.");
    await page.press("tab", "Other");
    await page.shows("Nothing yet.");
    same(page.troubles, [], "messages of the browser");
    await page.close();
  }
  same(seen.size, Object.keys(DEVICES).length, "how many designs there are");
});

// ---------------------------------------------------------------- designs

writeFileSync(join(work, "own.lang"), `
window("Own", background: "#24504b", font: "mono", width: 500, padding: 40) {
  design(button, corners: 0, height: 62)
  heading("Menu", size: 34, text_color: "#ffe8a3", align: "right", letter_spacing: 2)
  card(background: "#c8d8b8", corners: 4, border: [3, "#d7263d"], shadow: false) {
    print("Tea", text_color: "#5b3a1e", bold: 800, underline: true)
  }
  button("Order", background: "#e8b04b") { print "Thank you!" }
  button("Not now", width: 50%) { }
  color("#ff7a59") { show_big("Total", 1240, size: 60) }
}
window("Keys", columns: 4, gap: 10, width: 336) {
  print("0", width: 100%)
  for key in ["7", "8", "9", "+", "4"] { button(key) { } }
  button("=", width: 100%) { }
}
`);
await test("a design is what the program says, by day and by night", async () => {
  const program = await ways["as one page"]("own.lang");
  // Where the letters are as large as in the numbers of a program: 16.
  const page = await Page.open(program.url, { width: 700, device: "android" });
  // The things with these words: one of their styles, or that of a part around them.
  const style = (words, names, part = "*") => page.get(`(() => {
    const found = Array.from(document.querySelectorAll("body *")).filter((one) =>
      one.checkVisibility() && Array.from(one.childNodes).some((n) => n.nodeType === 3 && n.data.trim() === ${JSON.stringify(words)}))[0];
    const style = getComputedStyle(found.closest(${JSON.stringify(part)}));
    return ${JSON.stringify(names)}.map((name) => style[name]);
  })()`);
  for (const dark of [false, true]) {
    await page.press("tab", "Own");
    await page.dark(dark);
    same(await style("Menu", ["fontSize", "color", "textAlign", "letterSpacing"], "h2"),
      ["34px", "rgb(255, 232, 163)", "right", "2px"], "the heading");
    same(await style("Tea", ["color", "fontWeight", "textDecorationLine"]),
      ["rgb(91, 58, 30)", "800", "underline"], "the words");
    same(await style("Tea", ["backgroundColor", "borderTopLeftRadius", "boxShadow"], ".card"),
      ["rgb(200, 216, 184)", "4px", "none"], "the card");
    same(await style("Order", ["backgroundColor", "borderTopLeftRadius", "height"], "button"),
      ["rgb(232, 176, 75)", "0px", "62px"], "the button");
    same(await style("Not now", ["borderTopLeftRadius", "height"], "button"), ["0px", "62px"], "the other button");
    same(await page.get("getComputedStyle(document.querySelector('.window:not([hidden])')).fontFamily").then((f) => /mono/i.test(f)),
      true, "the font");
    same(await page.get("Array.from(document.querySelectorAll('*'), (one) => getComputedStyle(one).backgroundColor).includes('rgb(36, 80, 75)')"),
      true, "the ground");
    same(await page.get("Array.from(document.querySelectorAll('*'), (one) => getComputedStyle(one).backgroundColor).includes('rgb(255, 122, 89)')"),
      true, "the color of the large number");
    await fits(page);
  }
  await page.press("tab", "Keys");
  // Four keys in a line, and the last one below them as wide as all.
  const rows = () => page.get(`(() => {
    const places = Array.from(document.querySelectorAll("button.press")).filter((one) => one.checkVisibility())
      .map((one) => one.getBoundingClientRect());
    const lines = Object.groupBy(places.map((one) => [Math.round(one.top), Math.round(one.width)]), ([top]) => top);
    return Object.values(lines).map((line) => line.map(([, width]) => width));
  })()`);
  const [first, second, last] = await rows();
  same([first.length, second.length, last.length], [4, 1, 1], "the keys in each line");
  if (last[0] < 4 * first[0]) throw new Error(`the last one is not as wide as all: ${last[0]}`);
  same(page.troubles, [], "messages of the browser");
  await page.close();
});

const GROUNDS = ["#000000", "#24504b", "#1f3b73", "#777777", "#8a2be2", "#d7263d", "#ff7a59", "#ffd400",
  "#c8d8b8", "#f6efe3", "#ffffff"];
writeFileSync(join(work, "grounds.lang"), `
for code in ${JSON.stringify(GROUNDS)} {
  window(code, background: code) {
    heading "Heading"
    print "Words on it"
    size = select("Size", ["Small", "Large"], "Large")
    one = select("One of many", ["a", "b", "c", "d", "e", "f"], "b")
    number = input("Number", 3)
    level = slider("Level", 0..10, 4)
    on = checkbox("On", true)
    show_big("Number", number)
    button "Go" { print "Gone." }
    card "Card" { print "Text in a card"; button "Again" { } }
    card(background: "#1c2b1a") { print "Another ground"; heading "On it"; button "Once" { } }
    card(background: "#fff7d6") { print "A bright one"; heading "On that"; number = input("More", 3) }
    table([{name: "Tea", price: 3}, {name: "Coffee", price: 4}])
    chart({a: 1, b: 2})
  }
}
window("Buttons") {
  for code in ${JSON.stringify(GROUNDS)} {
    button("On {code}", background: code) { }
    color(code) { show_big("In {code}", 12) }
  }
}
`);
await test("words can be read on every ground", async () => {
  const program = await ways["as one page"]("grounds.lang");
  const page = await Page.open(program.url);
  await readableEverywhere(page, [...GROUNDS, "Buttons"]);
  same(page.troubles, [], "messages of the browser");
  await page.close();
});

// ------------------------------------------------------------- the examples

// They work in a copy of their folder: two of them write files.
const examples = join(work, "examples");
cpSync(join(root, "examples/windows"), examples, { recursive: true });
const start = ways["as an executable"] ?? ways["with Node.js"];
for (const file of readdirSync(examples).filter((f) => f.endsWith(".lang")).sort()) {
  await test(`examples/windows/${file}`, async () => {
    const program = await start(file, examples);
    const page = await Page.open(program.url, { width: 360 });
    for (const tab of await page.get("Array.from(document.querySelectorAll('[role=tab]'), (t) => t.textContent)")) {
      await page.press("tab", tab);
      await fits(page);
    }
    await fits(page);
    await readable(page, "light");
    await page.dark(true);
    await readable(page, "dark");
    same(page.troubles, [], "messages of the browser");
    await page.close();
    program.stop();
  });
}

// ------------------------------------------------------------- the pictures

// "docs/windows.en.md: Title" is the program of this document whose window has
// the title.
function ofDocument(name) {
  const [file, title] = name.split(": ");
  if (!title) return undefined;
  const text = readFileSync(join(root, file), "utf8");
  const program = Array.from(text.matchAll(/^```lang\n(.*?)^```$/gms), ([, one]) => one)
    .find((one) => one.includes(title));
  writeFileSync(join(examples, "document.lang"), program);
  return "document.lang";
}

// The letters of these systems are not free, or not here. These are much alike,
// and GNOME's own are made from the first.
const LETTERS = { ios: "Inter", mac: "Inter", windows: "Open Sans", android: "Roboto", linux: "Inter" };

// The picture of a program's window on a device, down to where a heading begins,
// or all of it.
async function pictureOf(url, file, { device, width, ending, dark }) {
  const page = await Page.open(url, { width, height: 300, scale: 2, device, dark });
  await page.get(`document.documentElement.style.setProperty("--sans", '"${LETTERS[device]}", "Noto Sans CJK JP", sans-serif')`);
  let height;
  if (ending) {
    height = Math.round(await page.get(`Array.from(document.querySelectorAll("h2, h3"))
      .find((one) => one.textContent === ${JSON.stringify(ending)}).getBoundingClientRect().bottom`));
    await page.size(width, height, 2);
  }
  await pause(400);
  await page.picture(file, height);
  await page.close();
}

if (pictures) {
  mkdirSync(pictures, { recursive: true });
  for (const [name, file, end] of [["share", "share_ja.lang"], ["split", "split_bill.lang"],
    ["budget-ja", "budget_ja.lang", "記録"], ["budget", "budget.lang", "Records"],
    ["color", "docs/windows.en.md: This month"], ["color-ja", "docs/windows.ja.md: 今月の予算"],
    ["pictures.jpg", "docs/windows.en.md: Holidays"], ["pictures-ja.jpg", "docs/windows.ja.md: 旅行の記録"],
    ["drawing", "docs/windows.en.md: Saving"], ["drawing-ja", "docs/windows.ja.md: 貯金"],
    ["pancakes", "pancakes.lang"], ["pancakes-ja", "pancakes_ja.lang"],
    ["design", "docs/windows.en.md: Soda Bar"], ["design-ja", "docs/windows.ja.md: 喫茶 みどり"],
    ["calculator", "calculator.lang"], ["calculator-ja", "calculator_ja.lang"]]) {
    const program = await start(ofDocument(file) ?? file, examples);
    // These say themselves how they look, by day and by night.
    const same = /^(design|calculator)/.test(name);
    for (const dark of same ? [false] : [false, true]) {
      const width = name.startsWith("calculator") ? 336 : 420;
      const [first, format = "png"] = name.split(".");
      await pictureOf(program.url, join(pictures, `window-${first}${dark ? "-dark" : ""}.${format}`),
        { width, dark, device: "ios", ending: end });
    }
    program.stop();
  }

  // One window on every device, side by side.
  for (const [name, file, dark] of [["devices", "docs/windows.en.md: Print photos", "iPhone, dark"],
    ["devices-ja", "docs/windows.ja.md: 写真を印刷", "iPhone（暗い画面）"]]) {
    const program = await start(ofDocument(file), examples);
    const tiles = [["iPhone", "ios"], ["Android", "android"], [dark, "ios"], ["Mac", "mac"], ["Windows", "windows"],
      ["Linux", "linux"]];
    for (const [i, [title, device]] of tiles.entries()) {
      await pictureOf(program.url, join(work, `tile${i}.png`), { width: 344, dark: title === dark, device });
    }
    program.stop();
    const all = join(work, `${name}.html`);
    writeFileSync(all, `<!DOCTYPE html><meta charset="utf-8"><style>
      body {
        display: grid; grid-template-columns: repeat(3, 344px); gap: 32px; margin: 0; padding: 28px 40px 40px;
        background: #dce3ed; color: #333c4d; font: 600 17px Inter, "Noto Sans CJK JP", sans-serif;
      }
      figure { margin: 0; }
      figcaption { margin-bottom: 12px; text-align: center; line-height: 26px; }
      img { display: block; width: 100%; border-radius: 16px; box-shadow: 0 1px 2px #1a2a4a30, 0 12px 32px #1a2a4a2e; }
    </style>${tiles.map(([title], i) => `<figure><figcaption>${title}</figcaption><img src="tile${i}.png"></figure>`).join("")}`);
    const page = await Page.open(pathToFileURL(all).href, {
      width: 1176, height: 300, scale: 1.5,
      ready: "document.images.length === 6 && Array.from(document.images).every((one) => one.complete)",
    });
    await page.picture(join(pictures, `window-${name}.png`));
    await page.close();
  }
}

await end("page");
