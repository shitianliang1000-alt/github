#!/usr/bin/env node
// Tests programs with windows in a real browser: what somebody sees, types
// and presses there, for each way to run such a program.
//
//   node tests/page.mjs build/lang.wasm [build/lang] [--pictures FOLDER]
//
// build/lang is the command as an executable, where there is one. The browser
// is Chrome or Chromium: the one in the variable CHROME, or one that is
// installed. With --pictures, the pictures of the documents are made again.

import { spawn } from "node:child_process";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const words = process.argv.slice(2);
const at = words.indexOf("--pictures");
const pictures = at < 0 ? null : resolve(words.splice(at, 2)[1]);
const [module, native] = words.map((w) => resolve(w));
if (!module) {
  console.error("usage: node tests/page.mjs build/lang.wasm [build/lang] [--pictures FOLDER]");
  process.exit(2);
}
const LONG = 10_000;
const work = mkdtempSync(join(tmpdir(), "lang-page-"));
const pause = (ms) => new Promise((done) => { setTimeout(done, ms).unref(); });

// ---------------------------------------------------------------- the browser

const found = [
  process.env.CHROME, "/usr/bin/google-chrome", "/usr/bin/chromium", "/usr/bin/chromium-browser",
  "/opt/pw-browsers/chromium", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
].find((file) => file && existsSync(file));
if (!found) {
  console.error("no browser: install Chrome or Chromium, or say in CHROME where it is.");
  process.exit(1);
}
const chrome = spawn(found, [
  "--headless=new", "--remote-debugging-pipe", `--user-data-dir=${join(work, "browser")}`,
  "--no-first-run", "--disable-background-networking", "--lang=en",
  // A browser of the administrator, as in containers, has no sandbox.
  ...(process.getuid?.() === 0 ? ["--no-sandbox"] : []),
  "about:blank",
], { stdio: ["ignore", "ignore", "ignore", "pipe", "pipe"] });

// It reads and writes messages in JSON with a zero byte after each.
const waiting = new Map();
const listeners = new Map();
let asked = 0;
let rest = Buffer.alloc(0);
chrome.stdio[4].on("data", (some) => {
  rest = Buffer.concat([rest, some]);
  for (let end = rest.indexOf(0); end >= 0; end = rest.indexOf(0)) {
    const message = JSON.parse(rest.subarray(0, end).toString());
    rest = rest.subarray(end + 1);
    if (message.id) {
      const { done, fail } = waiting.get(message.id);
      waiting.delete(message.id);
      if (message.error) fail(new Error(message.error.message));
      else done(message.result);
    } else {
      listeners.get(message.sessionId)?.(message.method, message.params);
    }
  }
});
const tell = (method, params = {}, sessionId = undefined) => new Promise((done, fail) => {
  asked += 1;
  waiting.set(asked, { done, fail });
  chrome.stdio[3].write(`${JSON.stringify({ id: asked, method, params, sessionId })}\0`);
});

const KEYS = {
  Enter: { code: "Enter", windowsVirtualKeyCode: 13, text: "\r" },
  Escape: { code: "Escape", windowsVirtualKeyCode: 27 },
  ArrowLeft: { code: "ArrowLeft", windowsVirtualKeyCode: 37 },
  ArrowRight: { code: "ArrowRight", windowsVirtualKeyCode: 39 },
};

class Page {
  static async open(url, { width = 800, height = 700, dark = false, scale = 1 } = {}) {
    const page = new Page();
    page.troubles = [];
    page.asked = [];
    page.target = (await tell("Target.createTarget", { url: "about:blank" })).targetId;
    const { sessionId } = await tell("Target.attachToTarget", { targetId: page.target, flatten: true });
    page.tell = (method, params) => tell(method, params, sessionId);
    listeners.set(sessionId, (method, params) => {
      if (method === "Runtime.exceptionThrown") {
        const { text, exception } = params.exceptionDetails;
        page.troubles.push(exception?.description ?? text);
      } else if (method === "Log.entryAdded" && params.entry.level === "error") {
        page.troubles.push(params.entry.text);
      } else if (method === "Network.requestWillBeSent") {
        page.asked.push(params.request.url);
      }
    });
    for (const part of ["Page", "Runtime", "Log", "Network", "DOM", "Accessibility"]) await page.tell(`${part}.enable`);
    await page.size(width, height, scale);
    await page.tell("Emulation.setEmulatedMedia", {
      features: [{ name: "prefers-color-scheme", value: dark ? "dark" : "light" }],
    });
    await page.tell("Page.navigate", { url });
    await page.until("document.querySelector('h1, [role=tab]')", "the window");
    return page;
  }

  async dark(yes) {
    await this.tell("Emulation.setEmulatedMedia", {
      features: [{ name: "prefers-color-scheme", value: yes ? "dark" : "light" },
        { name: "prefers-reduced-motion", value: "reduce" }],
    });
    await pause(50);
  }

  size(width, height, deviceScaleFactor = 1) {
    return this.tell("Emulation.setDeviceMetricsOverride", {
      width, height, deviceScaleFactor, mobile: false,
    });
  }

  close() {
    return tell("Target.closeTarget", { targetId: this.target });
  }

  // The value of an expression in the page.
  async get(expression) {
    const { result, exceptionDetails } = await this.tell("Runtime.evaluate", {
      expression, awaitPromise: true, returnByValue: true,
    });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  }

  async until(expression, what = expression) {
    const end = Date.now() + LONG;
    while (!await this.get(`!!(${expression})`).catch(() => false)) {
      if (Date.now() > end) throw new Error(`waited in vain for ${what}; the page says:\n${await this.text()}`);
      await pause(15);
    }
  }

  text() {
    return this.get("document.body.innerText");
  }

  shows(text) {
    return this.until(`document.body.innerText.replace(/\\s+/g, " ").includes(${JSON.stringify(text)})`, `“${text}”`);
  }

  // Finds a part of the page as a screen reader does: by what it is and what
  // it is called.
  async find(role, name) {
    const end = Date.now() + LONG;
    for (;;) {
      const { result } = await this.tell("Runtime.evaluate", { expression: "document" });
      const { nodes } = await this.tell("Accessibility.queryAXTree", {
        objectId: result.objectId, role, accessibleName: name,
      });
      const node = nodes.find((n) => !n.ignored);
      if (node) return (await this.tell("DOM.resolveNode", { backendNodeId: node.backendDOMNodeId })).object.objectId;
      if (Date.now() > end) throw new Error(`there is no ${role} called “${name}”; the page says:\n${await this.text()}`);
      await pause(15);
    }
  }

  async of(objectId, body) {
    const { result } = await this.tell("Runtime.callFunctionOn", {
      objectId, functionDeclaration: `function () { ${body} }`, returnByValue: true, awaitPromise: true,
    });
    return result.value;
  }

  async press(role, name) {
    const [x, y] = await this.of(await this.find(role, name), `
      this.scrollIntoView({ block: "center" });
      const { left, top, width, height } = this.getBoundingClientRect();
      return [left + width / 2, top + height / 2];`);
    for (const type of ["mousePressed", "mouseReleased"]) {
      await this.tell("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1 });
    }
  }

  async key(key) {
    const how = KEYS[key] ?? { text: key };
    await this.tell("Input.dispatchKeyEvent", { type: "keyDown", key, ...how });
    await this.tell("Input.dispatchKeyEvent", { type: "keyUp", key, ...how, text: undefined });
  }

  // Types into a field, over what is in it, one key after the other.
  async type(role, name, text) {
    await this.of(await this.find(role, name), "this.focus(); this.select?.();");
    for (const c of text) await this.key(c);
  }

  // What has the focus: its value, and the name of its label.
  focus() {
    return this.get("[document.activeElement.ariaLabel, document.activeElement.value]");
  }

  // A picture of the whole page, or of what is above a heading. One with
  // photos is smaller as a JPEG.
  async picture(file, end) {
    const { cssContentSize } = await this.tell("Page.getLayoutMetrics");
    const height = end === undefined ? cssContentSize.height : await this.get(`
      Array.from(document.querySelectorAll("h2, h3"))
        .find((one) => one.textContent === ${JSON.stringify(end)}).getBoundingClientRect().top - 24`);
    const { data } = await this.tell("Page.captureScreenshot", {
      captureBeyondViewport: true,
      ...(file.endsWith(".jpg") && { format: "jpeg", quality: 82 }),
      clip: { x: 0, y: 0, width: await this.get("innerWidth"), height, scale: 1 },
    });
    writeFileSync(file, Buffer.from(data, "base64"));
  }
}

// -------------------------------------------------------------- the programs

// Starts a program that serves its own page. BROWSER keeps it from opening
// one itself.
async function serve(command, args, cwd = work) {
  const program = spawn(command, args, { cwd, env: { ...process.env, BROWSER: "true", LC_ALL: "en" } });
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
  "with Node.js": (file, cwd) => serve(...command(file), cwd),
};
if (native) {
  ways["as an executable"] = (file, cwd) => serve(native, ["--allow", "--runtime", join(root, "runtime"), file], cwd);
}

// ----------------------------------------------------------------- the tests

let passed = 0;
let failed = 0;
async function test(name, body) {
  try {
    const late = pause(3 * LONG).then(() => { throw new Error("it takes too long"); });
    late.catch(() => {});
    await Promise.race([body(), late]);
    passed += 1;
    console.log(`ok   ${name}`);
  } catch (e) {
    failed += 1;
    console.log(`FAIL ${name}\n${e.message.replace(/^/gm, "     ")}`);
  }
}
function same(got, want, what) {
  const [a, b] = [got, want].map((x) => JSON.stringify(x));
  if (a !== b) throw new Error(`${what}: got ${a}, not ${b}`);
}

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

    // Black lines need something light behind them.
    await page.dark(true);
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
  for (const dark of [false, true]) {
    await page.dark(dark);
    for (const name of ["None", ...HUES]) {
      await page.press("tab", name);
      await readable(page, `${name}, ${dark ? "dark" : "light"}`);
    }
  }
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

// Whether everything is on the page, on a phone and on a large screen, and
// has a name for screen readers.
async function fits(page) {
  for (const width of [360, 1280]) {
    await page.size(width, 700);
    await pause(60);
    const wide = await page.get("document.documentElement.scrollWidth");
    if (wide > width) throw new Error(`the page is ${wide} wide on a screen of ${width}`);
  }
  if ((await page.text()).includes(".lang:")) throw new Error(`there is a mistake:\n${await page.text()}`);
  const { nodes } = await page.tell("Accessibility.getFullAXTree");
  for (const node of nodes.filter((n) => !n.ignored)) {
    const role = node.role?.value;
    if (["textbox", "slider", "checkbox", "radio", "combobox", "button", "tab", "Date"].includes(role)
      && !node.name?.value) throw new Error(`a ${role} has no name`);
  }
}

// Whether every text stands out from what is behind it: 4.5 to 1, as the rules
// for pages that all can read say (WCAG 2.2, 1.4.3).
async function readable(page, where) {
  const poor = await page.get(`(() => {
    const pen = Object.assign(document.createElement("canvas"), { width: 1, height: 1 })
      .getContext("2d", { willReadFrequently: true });
    const light = (layers) => {
      for (const [color, alpha] of [["#808080", 1], ...layers]) {
        pen.globalAlpha = alpha;
        pen.fillStyle = color;
        pen.fillRect(0, 0, 1, 1);
      }
      const [r, g, b] = Array.from(pen.getImageData(0, 0, 1, 1).data, (x) => (x /= 255) <= 0.04045
        ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4);
      return 0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05;
    };
    const poor = [];
    for (const node of document.querySelectorAll("body *")) {
      const words = node.matches("input[type=text], input[type=date], textarea, select") ? node.value
        : Array.from(node.childNodes, (one) => (one.nodeType === 3 ? one.data.trim() : "")).join("");
      if (words === "" || node.closest(".held") || !node.checkVisibility() || node.offsetWidth === 1) continue;
      const layers = [];
      let alpha = 1;
      for (let part = node; part; part = part.parentElement) {
        const { backgroundColor, opacity } = getComputedStyle(part);
        layers.unshift([backgroundColor, 1]);
        alpha *= opacity;
      }
      const [a, b] = [light(layers), light([...layers, [getComputedStyle(node).color, alpha]])];
      const ratio = Math.max(a, b) / Math.min(a, b);
      if (ratio < 4.5) poor.push(words.slice(0, 20) + " " + ratio.toFixed(2));
    }
    return poor;
  })()`);
  if (poor.length > 0) throw new Error(`hard to read (${where}): ${poor.join(", ")}`);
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

if (pictures) {
  mkdirSync(pictures, { recursive: true });
  for (const [name, file, end] of [["share", "share_ja.lang"], ["split", "split_bill.lang"],
    ["budget-ja", "budget_ja.lang", "記録"], ["budget", "budget.lang", "Records"],
    ["color", "docs/windows.en.md: This month"], ["color-ja", "docs/windows.ja.md: 今月の予算"],
    ["pictures.jpg", "docs/windows.en.md: Holidays"], ["pictures-ja.jpg", "docs/windows.ja.md: 旅行の記録"],
    ["drawing", "docs/windows.en.md: Saving"], ["drawing-ja", "docs/windows.ja.md: 貯金"],
    ["pancakes", "pancakes.lang"], ["pancakes-ja", "pancakes_ja.lang"]]) {
    const program = await start(ofDocument(file) ?? file, examples);
    for (const dark of [false, true]) {
      const page = await Page.open(program.url, { width: 420, height: 300, dark, scale: 2 });
      await pause(400);
      const [first, ending = "png"] = name.split(".");
      await page.picture(join(pictures, `window-${first}${dark ? "-dark" : ""}.${ending}`), end);
      await page.close();
    }
    program.stop();
  }
}

chrome.kill();
await new Promise((done) => chrome.on("exit", done));
// The browser's other processes may write for a moment longer.
for (let left = 50; left > 0; left -= 1) {
  try {
    rmSync(work, { recursive: true, force: true });
    break;
  } catch {
    await new Promise((done) => setTimeout(done, 100));
  }
}
console.log(`page: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
