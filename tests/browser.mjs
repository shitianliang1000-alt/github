// A real browser for tests: what somebody sees there, types and presses.
//
// It is Chrome or Chromium: the one in the variable CHROME, or one that is
// installed. It starts when this file is imported, and `end` stops it.

import { spawn } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const LONG = 10_000;
// A folder for the files of the tests, which `end` removes.
export const work = mkdtempSync(join(tmpdir(), "osumium-page-"));
export const pause = (ms) => new Promise((done) => { setTimeout(done, ms).unref(); });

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
  // What is in a frame that may do little has a process of its own.
  "--enable-features=IsolateSandboxedIframes",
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
  Tab: { code: "Tab", windowsVirtualKeyCode: 9 },
  Backspace: { code: "Backspace", windowsVirtualKeyCode: 8 },
  Home: { code: "Home", windowsVirtualKeyCode: 36 },
  End: { code: "End", windowsVirtualKeyCode: 35 },
  ArrowLeft: { code: "ArrowLeft", windowsVirtualKeyCode: 37 },
  ArrowUp: { code: "ArrowUp", windowsVirtualKeyCode: 38 },
  ArrowRight: { code: "ArrowRight", windowsVirtualKeyCode: 39 },
  ArrowDown: { code: "ArrowDown", windowsVirtualKeyCode: 40 },
};
// What these do with the Control key, for a page and not for the browser.
const COMMANDS = { a: "selectAll", z: "undo", End: "moveToEndOfDocument" };

// The devices whose designs windows have (runtime/page/devices.css): what a
// browser says about each, the size of its letters, and how high its buttons
// are. The one that these tests run on is the last.
export const DEVICES = {
  ios: {
    platform: "iPhone", touches: 5, letters: 17, button: 50,
    agent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Mobile/15E148 Safari/604.1",
  },
  mac: {
    platform: "MacIntel", touches: 0, letters: 13, button: 28,
    agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Safari/605.1.15",
  },
  windows: {
    platform: "Win32", touches: 10, letters: 14, button: 32,
    agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/145.0.0.0 Safari/537.36 Edg/145.0.0.0",
  },
  android: {
    platform: "Linux armv81", touches: 5, letters: 16, button: 40,
    agent: "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/145.0.0.0 Mobile Safari/537.36",
  },
  linux: {
    platform: "Linux x86_64", touches: 0, letters: 14.6667, button: 34,
    agent: "Mozilla/5.0 (X11; Linux x86_64; rv:145.0) Gecko/20100101 Firefox/145.0",
  },
};

export class Page {
  // `ready` is what tells that the page is there, and `before` a script that
  // runs before those of the page. Pages know nothing of each other, but for
  // what the one in `after` remembers. Files that somebody saves go to the
  // folder `saved`. `device` is one of those above, and `locale` such as
  // "de-DE" how numbers are written there.
  static async open(url, {
    width = 800, height = 700, dark = false, scale = 1, before = null, after = null, saved = null, device = null, locale = null,
    ready = "document.querySelector('h1, [role=tab]')",
  } = {}) {
    const browserContextId = after?.visitor ?? (await tell("Target.createBrowserContext")).browserContextId;
    if (saved) await tell("Browser.setDownloadBehavior", { behavior: "allow", downloadPath: saved, browserContextId });
    const target = (await tell("Target.createTarget", { url: "about:blank", browserContextId })).targetId;
    const { sessionId } = await tell("Target.attachToTarget", { targetId: target, flatten: true });
    const page = new Page(sessionId);
    page.target = target;
    page.visitor = browserContextId;
    await page.begin();
    await page.tell("Emulation.setFocusEmulationEnabled", { enabled: true });
    await page.tell("Target.setAutoAttach", {
      autoAttach: true, waitForDebuggerOnStart: false, flatten: true, filter: [{ type: "iframe" }],
    });
    await page.size(width, height, scale);
    if (locale) await page.tell("Emulation.setLocaleOverride", { locale });
    if (device) {
      const { agent, platform, touches } = DEVICES[device];
      await page.tell("Emulation.setUserAgentOverride", { userAgent: agent, platform });
      if (touches > 0) await page.tell("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: touches });
    }
    await page.tell("Emulation.setEmulatedMedia", {
      features: [{ name: "prefers-color-scheme", value: dark ? "dark" : "light" }],
    });
    if (before) await page.tell("Page.addScriptToEvaluateOnNewDocument", { source: before });
    await page.tell("Page.navigate", { url });
    await page.until(ready, "the window");
    return page;
  }

  constructor(sessionId) {
    this.troubles = [];
    this.asked = [];
    // The page in a frame of this one, if it stands apart from it.
    this.frame = null;
    this.tell = (method, params) => tell(method, params, sessionId);
    listeners.set(sessionId, (method, params) => {
      if (method === "Runtime.exceptionThrown") {
        const { text, exception } = params.exceptionDetails;
        this.troubles.push(exception?.description ?? text);
      } else if (method === "Log.entryAdded" && params.entry.level === "error") {
        this.troubles.push(params.entry.text);
      } else if (method === "Network.requestWillBeSent") {
        this.asked.push(params.request.url);
      } else if (method === "Target.attachedToTarget") {
        const frame = new Page(params.sessionId);
        Object.assign(frame, { around: this, troubles: this.troubles, asked: this.asked });
        // One that is gone already has nothing to say.
        frame.begin().then(() => { this.frame = frame; }, () => {});
      }
    });
  }

  async begin() {
    for (const part of ["Page", "Runtime", "Log", "Network", "DOM", "Accessibility"]) await this.tell(`${part}.enable`);
  }

  // The page in the frame, once it shows a text.
  async inside(text) {
    const end = Date.now() + LONG;
    while (!(await this.frame?.text().catch(() => ""))?.replace(/\s+/g, " ").includes(text)) {
      if (Date.now() > end) {
        throw new Error(`waited in vain for “${text}” in the frame; it says:\n${await this.frame?.text().catch(() => "")}\nand the page:\n${await this.start()}`);
      }
      await pause(15);
    }
    return this.frame;
  }

  async dark(yes) {
    await this.tell("Emulation.setEmulatedMedia", {
      features: [{ name: "prefers-color-scheme", value: yes ? "dark" : "light" },
        { name: "prefers-reduced-motion", value: "reduce" }],
    });
    await pause(50);
  }

  // Gives the windows the design of another device.
  device(name) {
    return this.get(`(() => {
      const names = document.documentElement.classList;
      names.remove(...${JSON.stringify(Object.keys(DEVICES))});
      names.add(${JSON.stringify(name)});
    })()`);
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
      if (Date.now() > end) throw new Error(`waited in vain for ${what}; the page says:\n${await this.start()}`);
      await pause(15);
    }
  }

  text() {
    return this.get("document.body.innerText");
  }

  // As much of it as is good to read in a message.
  async start() {
    const lines = (await this.text()).split("\n").filter((line) => line.trim() !== "");
    return [...lines.slice(0, 40), ...(lines.length > 40 ? ["…"] : [])].join("\n");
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
      if (Date.now() > end) throw new Error(`there is no ${role} called “${name}”; the page says:\n${await this.start()}`);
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
    let [x, y] = await this.of(await this.find(role, name), `
      this.scrollIntoView({ block: "nearest" });
      const { left, top, width, height } = this.getBoundingClientRect();
      return [left + width / 2, top + height / 2];`);
    if (this.around) {
      const [left, top] = await this.around.get(`(() => {
        const { left, top } = document.querySelector("iframe").getBoundingClientRect();
        return [left, top];
      })()`);
      [x, y] = [x + left, y + top];
    }
    for (const type of ["mousePressed", "mouseReleased"]) {
      await (this.around ?? this).tell("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1 });
    }
  }

  // Presses a key; "Control+a" is one together with Control.
  async key(name) {
    if (this.around) return this.around.key(name);
    const key = name.replace("Control+", "");
    const how = name === key ? KEYS[key] ?? { text: key }
      : { ...KEYS[key], modifiers: 2, ...(COMMANDS[key] && { commands: [COMMANDS[key]] }), text: undefined };
    await this.tell("Input.dispatchKeyEvent", { type: how.text ? "keyDown" : "rawKeyDown", key, ...how });
    await this.tell("Input.dispatchKeyEvent", { type: "keyUp", key, ...how, text: undefined, commands: undefined });
    return undefined;
  }

  // Types into a field, over what is in it, one key after the other.
  async type(role, name, text) {
    if (this.around) await this.press(role, name);
    await this.of(await this.find(role, name), "this.focus(); this.select?.();");
    for (const c of text) await this.key(c);
  }

  // Puts a text over what is in a field, at once.
  async paste(role, name, text) {
    await this.of(await this.find(role, name), "this.focus(); this.select();");
    await this.tell("Input.insertText", { text });
  }

  // Chooses from a list.
  async choose(name, value) {
    await this.of(await this.find("combobox", name), `
      this.value = ${JSON.stringify(value)};
      this.dispatchEvent(new Event("input", { bubbles: true }));
      this.dispatchEvent(new Event("change", { bubbles: true }));`);
  }

  // What has the focus: its value, and the name of its label.
  focus() {
    return this.get("[document.activeElement.ariaLabel, document.activeElement.value]");
  }

  // A picture of the whole page, or of what is above a heading. One with
  // photos is smaller as a JPEG.
  async picture(file, height) {
    height ??= (await this.tell("Page.getLayoutMetrics")).cssContentSize.height;
    const { data } = await this.tell("Page.captureScreenshot", {
      captureBeyondViewport: true,
      ...(file.endsWith(".jpg") && { format: "jpeg", quality: 82 }),
      clip: { x: 0, y: 0, width: await this.get("innerWidth"), height, scale: 1 },
    });
    writeFileSync(file, Buffer.from(data, "base64"));
  }
}

// ----------------------------------------------------------------- the tests

let passed = 0;
let failed = 0;
// With `--only WORDS` it runs only those that have these words in their names
// (a regular expression).
const at = process.argv.indexOf("--only");
const wanted = new RegExp(at < 0 ? "" : process.argv.splice(at, 2)[1]);

export async function test(name, body) {
  if (!wanted.test(name)) return;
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
export function same(got, want, what) {
  const [a, b] = [got, want].map((x) => JSON.stringify(x));
  if (a !== b) throw new Error(`${what}: got ${a}, not ${b}`);
}

// Whether everything is on the page, on phones and on a large screen, and has a
// name for screen readers. No screen is narrower than 320, also when somebody
// makes everything larger (WCAG 2.2, 1.4.10).
export async function fits(page) {
  for (const width of [320, 360, 1280]) {
    await page.size(width, 700);
    await pause(60);
    const wide = await page.get("document.documentElement.scrollWidth");
    if (wide > width) throw new Error(`the page is ${wide} wide on a screen of ${width}`);
  }
  if ((await page.text()).includes(".os:")) throw new Error(`there is a mistake:\n${await page.text()}`);
  const { nodes } = await page.tell("Accessibility.getFullAXTree");
  for (const node of nodes.filter((n) => !n.ignored)) {
    const role = node.role?.value;
    if (["textbox", "slider", "checkbox", "radio", "combobox", "button", "tab", "Date"].includes(role)
      && !node.name?.value) throw new Error(`a ${role} has no name`);
  }
}

// Whether every text stands out from what is behind it: 4.5 to 1, as the rules
// for pages that all can read say (WCAG 2.2, 1.4.3).
export async function readable(page, where) {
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
      if (words === "" || node.closest(".held") || !node.checkVisibility({ checkOpacity: true }) || node.offsetWidth === 1
        || getComputedStyle(node).color === "rgba(0, 0, 0, 0)") continue;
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

// Stops the browser, and says how many tests passed.
export async function end(name) {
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
  console.log(`${name}: ${passed} passed, ${failed} failed`);
  process.exit(failed ? 1 : 0);
}
