#!/usr/bin/env node
// Opens the playground in the browser that people have, and looks whether
// programs run there:
//
//   node tests/browsers.mjs safari|firefox|edge|chrome PAGE.html [PICTURE.png]
//   node tests/browsers.mjs opened PAGE.html
//
// tests/playground.mjs tries out all that can be done in the page, but only in
// Chrome. This one looks at what browsers do differently, with the file itself
// as somebody opens it who has installed Osumium: that the page starts from a
// file, programs run in it, windows open and answer, and the program is still
// there afterwards. It speaks WebDriver (https://www.w3.org/TR/webdriver2/),
// which every browser has a small program for: safaridriver, geckodriver,
// msedgedriver, chromedriver. The variable DRIVER can name its place.
//
// Safari opens no files when a driver asks it to. So it gets the page from here,
// over HTTP, and "opened" has the computer open the file, as it does for people:
// a copy of the page, which tells this test what works in it.

import { spawn } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { dirname, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const PORT = 4723;
const hidden = ["--headless=new", "--window-size=1180,800", "--no-sandbox"];
const BROWSERS = {
  safari: { name: "safari", driver: ["safaridriver", "-p", PORT], isServed: true },
  firefox: {
    name: "firefox", driver: [inFolder("GECKOWEBDRIVER", "geckodriver"), "--port", PORT],
    options: { "moz:firefoxOptions": { args: ["-headless", "-width", "1180", "-height", "800"] } },
  },
  edge: {
    name: "MicrosoftEdge", driver: [inFolder("EDGEWEBDRIVER", "msedgedriver"), `--port=${PORT}`],
    options: { "ms:edgeOptions": { args: hidden } },
  },
  chrome: {
    name: "chrome", driver: [inFolder("CHROMEWEBDRIVER", "chromedriver"), `--port=${PORT}`],
    options: { "goog:chromeOptions": { args: hidden, ...(process.env.CHROME ? { binary: process.env.CHROME } : {}) } },
  },
};
// The computers of GitHub name the folders of the drivers in variables.
function inFolder(variable, name) {
  return process.env[variable] ? join(process.env[variable], name) : name;
}

const [which, page, picture] = process.argv.slice(2);
if (which === "opened" && page) {
  await opened();
  process.exit();
}
const browser = BROWSERS[which];
if (!browser || !page) {
  console.error(`usage: node tests/browsers.mjs ${Object.keys(BROWSERS).join("|")} PAGE.html [PICTURE.png]
       node tests/browsers.mjs opened PAGE.html`);
  process.exit(2);
}

// A server on this computer. Gives the address of what it answers with.
async function serve(answer) {
  const server = createServer(answer);
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  server.unref();
  return `http://127.0.0.1:${server.address().port}/`;
}

async function opened() {
  // What the page has told, in the order of the steps in it.
  const steps = ["the page starts from a file", "a program runs in it", "the program is still there when the page is opened again"];
  let heard;
  const done = new Promise((end) => {
    heard = end;
  });
  let told = 0;
  const server = await serve(async (request, response) => {
    let said = "";
    for await (const part of request) said += part;
    response.end();
    if (said === "ok") console.log(`ok      ${steps[told++]}`);
    else heard(said);
    if (told === steps.length) heard("");
  });
  const inPage = async (address) => {
    const tell = (body) => fetch(address, { method: "POST", mode: "no-cors", body });
    addEventListener("error", (e) => tell(`error: ${e.message}`));
    addEventListener("unhandledrejection", (e) => tell(`error: ${e.reason}`));
    const until = async (isSo) => {
      while (!isSo()) await new Promise((go) => setTimeout(go, 100));
    };
    await until(() => document.body.classList.contains("moving"));
    const field = document.querySelector(".code textarea");
    if (performance.getEntriesByType("navigation")[0].type === "reload") {
      await tell(field.value.includes("1500 W") ? "ok" : `the program is now: ${field.value}`);
      return;
    }
    await tell("ok");
    field.focus();
    field.value = 'print("{1500 W * 3 h -> kWh}")\n';
    field.dispatchEvent(new InputEvent("input", { bubbles: true }));
    await until(() => document.querySelector("#result").innerText.includes("4.5 kWh"));
    await tell("ok");
    setTimeout(() => location.reload(), 1000);
  };
  const copy = resolve(page).replace(/(\.html)?$/, " (test).html");
  writeFileSync(copy, readFileSync(page, "utf8")
    .replace("</body>", () => `<script>(${inPage})(${JSON.stringify(server)})</script>\n</body>`));
  const [open, ...words] = { darwin: ["open"], win32: ["cmd", "/c", "start", ""] }[process.platform] ?? ["xdg-open"];
  spawn(open, [...words, copy], { stdio: "ignore" }).on("error", (e) => heard(`${open} does not start: ${e.message}`));
  const wrong = await Promise.race([done, new Promise((end) => {
    setTimeout(end, 90000, "nothing more has come from the page");
  })]);
  rmSync(copy);
  if (wrong) console.log(`FAILED  ${steps[told]}\n${wrong}`);
  console.log(wrong ? "the playground does not work as it was opened" : "the playground works as it was opened");
  process.exitCode = wrong ? 1 : 0;
}

const [program, ...words] = browser.driver.map(String);
const driver = spawn(process.env.DRIVER ?? program, words, { stdio: ["ignore", "ignore", "inherit"] });
driver.on("error", (e) => {
  console.error(`${program} does not start: ${e.message}`);
  process.exit(1);
});
const pause = (ms) => new Promise((done) => setTimeout(done, ms));

async function ask(method, path, body) {
  const answer = await fetch(`http://127.0.0.1:${PORT}${path}`, {
    method, ...(method === "POST" ? { headers: { "Content-Type": "application/json" }, body: JSON.stringify(body ?? {}) } : {}),
  });
  const { value } = await answer.json();
  if (!answer.ok) throw new Error(`${path}: ${value?.error}: ${value?.message}`);
  return value;
}

let session;
const at = (path) => `/session/${session}${path}`;
const run = (script, ...args) => ask("POST", at("/execute/sync"), { script, args });

// Waits until an expression in the page is true.
async function until(expression, what) {
  const end = Date.now() + 60000;
  while (Date.now() < end) {
    if (await run(`return Boolean(${expression});`)) return;
    await pause(100);
  }
  const shown = await run("return document.body.innerText;");
  throw new Error(`${what} did not come. The page shows:\n${shown.slice(0, 1500)}`);
}

const result = (text) => `document.querySelector("#result").innerText.includes(${JSON.stringify(text)})`;
const write = (text) => run(`
  const field = document.querySelector(".code textarea");
  field.focus();
  field.value = arguments[0];
  field.dispatchEvent(new InputEvent("input", { bubbles: true }));`, text);

// Does something inside the window of the program.
async function inWindow(work) {
  const [frame] = await ask("POST", at("/elements"), { using: "css selector", value: "#result iframe" });
  await ask("POST", at("/frame"), { id: frame });
  await work();
  await ask("POST", at("/frame"), { id: null });
}

const address = browser.isServed ? await serve((_, response) => {
  response.setHeader("Content-Type", "text/html; charset=utf-8").end(readFileSync(page));
}) : pathToFileURL(resolve(page)).href;

const checks = {
  async [browser.isServed ? "the page starts" : "the page starts from a file"]() {
    await ask("POST", at("/url"), { url: address });
    await until("document.body.classList.contains('moving')", "the beginning of the page");
  },
  async "a program runs while it is written"() {
    await write('for i in 1..3 {\n  print("{i}: {1500 W * i * 1 h -> kWh}")\n}\n');
    await until(result("3: 4.5 kWh"), "the result");
  },
  async "a program in another language is recognised"() {
    await write("合計 = 1200円 + 800円\n「合計は{合計}」を表示する\n");
    await until(result("合計は2000円"), "the result in Japanese");
    if (await run("return document.querySelector('#found').lang;") !== "ja") throw new Error("the language is not Japanese");
  },
  async "a window opens and answers"() {
    await write('window "Halves" {\n  n = input("Number", 40)\n  show_big("Half", n / 2)\n}\n');
    await until("document.querySelector('#result iframe')", "the window");
    await inWindow(async () => {
      await until("document.body.innerText.includes('20')", "what the window shows");
      await run(`
        const field = document.querySelector("input");
        field.focus();
        Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(field, "90");
        field.dispatchEvent(new InputEvent("input", { bubbles: true }));
        field.dispatchEvent(new Event("change", { bubbles: true }));`);
      await until("document.body.innerText.includes('45')", "the answer of the window");
    });
    if (picture) {
      mkdirSync(dirname(resolve(picture)), { recursive: true });
      writeFileSync(picture, Buffer.from(await ask("GET", at("/screenshot")), "base64"));
    }
  },
  async "the program is still there when the page is opened again"() {
    await ask("POST", at("/refresh"));
    await until("document.body.classList.contains('moving')", "the page");
    const text = await run("return document.querySelector('.code textarea').value;");
    if (!text.includes("Halves")) throw new Error(`the program is now:\n${text}`);
  },
};

let failed = 0;
try {
  for (let i = 0; ; i++) {
    try {
      const { ready } = await ask("GET", "/status");
      if (ready !== false) break;
    } catch (e) {
      if (i > 100) throw e;
    }
    await pause(100);
  }
  // Safari is not always there at once the first time, so it is asked again.
  let capabilities;
  for (let left = which === "safari" ? 4 : 0; !session; left--) {
    try {
      const started = await ask("POST", "/session", {
        capabilities: { alwaysMatch: { browserName: browser.name, ...browser.options } },
      });
      [session, capabilities] = [started.sessionId, started.capabilities];
    } catch (e) {
      if (left === 0) throw e;
      console.log(`${which} is asked again: ${e.message.slice(0, 200)}`);
      await pause(5000);
    }
  }
  console.log(`${capabilities.browserName} ${capabilities.browserVersion} on ${capabilities.platformName}`);
  for (const [name, check] of Object.entries(checks)) {
    try {
      await check();
      console.log(`ok      ${name}`);
    } catch (e) {
      failed += 1;
      console.log(`FAILED  ${name}\n${e.message}`);
      await ask("POST", at("/frame"), { id: null }).catch(() => {});
    }
  }
  await ask("DELETE", at("")).catch(() => {});
} catch (e) {
  failed += 1;
  console.log(`FAILED  ${e.message}`);
} finally {
  driver.kill();
}
console.log(failed === 0 ? `the playground works in ${which}` : `${failed} failed in ${which}`);
process.exit(failed === 0 ? 0 : 1);
