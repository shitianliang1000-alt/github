// Runs programs that have to be compiled: those with windows or matrices.
// The compiler is written in Lang, and works in worker.js like the program.
//
// Windows appear in a panel beside the program. Its page is the one that
// browsers get (runtime/page). It asks {w, id, v} what somebody did, and gets
// the windows as they are then. While the panel is open it follows what is
// written: a moment after a change, the new program takes the place of the old
// one, with what somebody has typed into the fields.

import * as vscode from "vscode";
import { reader, readOwn, say } from "./engine.js";
import { letGoOn, nameOf, node, patiently, startRun, startWorker } from "./work.js";

// A program that prints more characters than this is not meant to.
const MOST_OUTPUT = 5_000_000;
// How long the windows wait for the next letter, and then for the program.
const PAUSE_MS = 300;
const PATIENCE_MS = 5000;
// What a program can declare that it uses, and the words for it.
const USES = { "files.read": "readsFiles", "files.write": "writesFiles", env: "readsVariables" };

let context = null;
let output = null;
let compiler = null;
let runtime = null;

// ------------------------------------------------------ what it may use

// Whether the program can use files here at all: it has to be one of this
// computer, in a folder that somebody trusts.
export function canUseFiles(document) {
  return document.uri.scheme === "file" && vscode.workspace.isTrusted
    && node("worker_threads") !== null;
}

// What somebody has allowed since VS Code was started.
const allowed = new Set();
const requestOf = (document, needs) => `${document.uri} ${JSON.stringify(needs)}`;

// Half a program must not write into files, so one that does starts only when
// somebody says so.
const writes = (needs) => needs.some(([use]) => use === "files.write");

async function mayUse(document, needs) {
  if (allowed.has(requestOf(document, needs))) return true;
  if (!needs.every(([use]) => Object.hasOwn(USES, use))) return false;
  const button = say("allow");
  const chosen = await vscode.window.showWarningMessage(say("wants", nameOf(document)), {
    modal: true, detail: needs.map(([use, folder]) => say(USES[use], folder)).join("\n"),
  }, button);
  if (chosen === button) allowed.add(requestOf(document, needs));
  return chosen === button;
}

// ------------------------------------------------------------- starting

// Takes what a program prints until it says something else, or has printed too
// much.
function hearing(print) {
  let size = 0;
  return ({ text }) => {
    if (text === undefined) return true;
    print(text);
    size += text.length;
    return size > MOST_OUTPUT;
  };
}

// Compiles a program and starts it. The answer is {opened} with its windows,
// {done}, {failed}, {stopped}, {refused}, or {text} when it printed too much.
//   print    gets what it prints, and the compiler's messages
//   may      whether it may use what it declares
//   wait     for work that can take long
async function begin(here, document, { print, may, wait = (work) => work }) {
  compiler ??= await WebAssembly.compile(await readOwn(context, "compiler.wasm"));
  runtime ??= JSON.parse(new TextDecoder().decode(await readOwn(context, "runtime.json")));
  const hear = hearing(print);
  const { fsPath } = document.uri;
  const compiled = await wait(here.ask({
    compile: document.isUntitled ? nameOf(document) : fsPath.replaceAll("\\", "/"),
    program: document.getText(),
    folder: canUseFiles(document) ? vscode.Uri.joinPath(document.uri, "..").fsPath : null,
    compiler,
    runtime,
    reader: reader(),
  }, hear));
  const { needs } = compiled;
  if (!needs) return compiled;
  if (needs.length > 0 && !(await may(needs))) return { refused: true };
  return { ...(await wait(here.ask({ start: true }, hear))), needs };
}

// Shows what programs print, a few lines at a time.
function printer() {
  let waiting = "";
  let timer = null;
  const here = {
    nothing: true,
    print(text) {
      if (here.nothing) output.show(true);
      here.nothing = false;
      waiting += text;
      timer ??= setTimeout(here.flush, 50);
    },
    flush() {
      clearTimeout(timer);
      timer = null;
      output.append(waiting);
      waiting = "";
    },
  };
  return here;
}

export async function compileAndRun(document) {
  output.clear();
  const out = printer();
  const here = await startRun(context);
  const found = await begin(here, document, {
    print: out.print,
    may: (needs) => mayUse(document, needs),
    wait: (work) => patiently(work, here, nameOf(document)),
  });
  out.flush();
  letGoOn(here);
  if (found.opened) {
    await show(document, here, found, out);
    return;
  }
  here.stop();
  if (found.refused) return;
  output.show(true);
  if (!found.done) {
    const { failed, stopped } = found;
    output.appendLine(`\n${failed ? say("failed", failed) : say(stopped ? "stopped" : "tooMuch")}`);
  } else if (out.nothing) {
    output.appendLine(say("nothing"));
  }
}

// -------------------------------------------------------------- windows

let panel = null;
let page = null;
// The program whose windows the panel shows:
//   document, here   the program, and its worker
//   windows          as they were last
//   typed            the newest event of each field that somebody changed
//   follows          whether it starts anew when the program is changed
let shown = null;
// A newer program that is not there yet.
let next = null;
let soon = null;

const titleOf = (windows, document) => windows[0].title || nameOf(document);

// The page, with a word of its own that lets its script run and no other.
function newPage() {
  const chance = node("crypto")?.webcrypto ?? crypto;
  const bytes = chance.getRandomValues(new Uint8Array(16));
  return page.replaceAll("{{nonce}}", [...bytes].map((b) => b.toString(16)).join("-"));
}

async function show(document, here, { opened, needs }, out) {
  shown?.here.stop();
  shown = {
    document, here, out, windows: opened.windows, typed: new Map(),
    follows: !writes(needs),
  };
  page ??= new TextDecoder().decode(await readOwn(context, "window.html"));
  if (!panel) {
    panel = vscode.window.createWebviewPanel("lang.window", "", {
      viewColumn: vscode.ViewColumn.Beside, preserveFocus: true,
    }, { enableScripts: true, retainContextWhenHidden: true, localResourceRoots: [] });
    panel.iconPath = vscode.Uri.joinPath(context.extensionUri, "file.svg");
    panel.webview.onDidReceiveMessage(answer);
    panel.onDidDispose(close);
  } else {
    panel.reveal(undefined, true);
  }
  panel.title = titleOf(opened.windows, document);
  panel.webview.html = newPage();
}

function close() {
  shown?.here.stop();
  next?.stop();
  clearTimeout(soon);
  [panel, shown, next] = [null, null, null];
}

// The windows after some events; null when the program can no longer be
// asked.
async function windowsAfter(events, one) {
  const { here, out, document } = one;
  const work = here.ask({ events }, hearing(out.print));
  const { windows, failed, text } = await patiently(work, here, nameOf(document));
  if (windows) return windows;
  if (failed) out.print(`\n${say("failed", failed)}\n`);
  if (text !== undefined) out.print(`\n${say("tooMuch")}\n`);
  here.stop();
  return null;
}

// What a field shows, as its event would say it.
const VALUES = { field: "text", check: "on", slider: "at", select: "at" };

function fieldsOf(nodes) {
  return nodes.flatMap((node) => (node.nodes ? fieldsOf(node.nodes) : [node]))
    .filter((node) => VALUES[node.k]);
}

// The page tells what somebody did.
async function answer(events) {
  const one = shown;
  if (!one) return;
  for (const event of events) {
    if ("v" in event) one.typed.set(`${event.w} ${event.id}`, event);
  }
  const found = await windowsAfter(events, one);
  // A newer program answers in its place: see `follow`.
  if (one !== shown) return;
  if (found) note(one, found);
  panel.webview.postMessage(found);
}

function note(one, { windows, ended }) {
  one.windows = windows;
  one.ended = ended !== null;
  // What the program has changed itself is no longer what somebody typed.
  for (const [key, { w, id, v }] of one.typed) {
    const field = fieldsOf(windows[w - 1]?.nodes ?? []).find((node) => node.id === id);
    if (field && field[VALUES[field.k]] !== v) one.typed.delete(key);
  }
  if (one.ended) one.here.stop();
}

// One answer instead of two: the first has words for the page, and either has
// pictures that the other does not repeat.
function both(first, last) {
  return last && {
    ...first, ...last,
    photos: { ...first.photos, ...last.photos },
    drawings: { ...first.drawings, ...last.drawings },
  };
}

// Starts the program anew after a change. One with a mistake does not take
// the place of the one that works.
async function follow() {
  const old = shown;
  if (!old) return;
  next?.stop();
  const here = await startWorker(context);
  next = here;
  const late = setTimeout(here.stop, PATIENCE_MS);
  let said = "";
  const found = await begin(here, old.document, {
    print(text) {
      said += text;
    },
    may: async (needs) => !writes(needs) && allowed.has(requestOf(old.document, needs)),
  });
  clearTimeout(late);
  if (next === here) next = null;
  if (!found.opened || old !== shown) {
    here.stop();
    return;
  }
  shown = { ...old, here, ended: false };
  old.here.stop();
  if (said || !old.out.nothing) output.clear();
  if (said) old.out.print(said);
  const one = shown;
  const now = one.typed.size > 0
    ? both(found.opened, await windowsAfter([...one.typed.values()], one)) : found.opened;
  if (one !== shown || !now) return;
  const again = old.ended || now.windows.length !== old.windows.length;
  note(one, now);
  panel.title = titleOf(now.windows, one.document);
  // The page asks by itself when it starts over.
  if (again) panel.webview.html = newPage();
  else panel.webview.postMessage(now);
}

export function provideCompiled(given, channel) {
  context = given;
  output = channel;
  context.subscriptions.push(
    vscode.workspace.onDidChangeTextDocument(({ document, contentChanges }) => {
      if (contentChanges.length === 0 || document !== shown?.document || !shown.follows) return;
      clearTimeout(soon);
      soon = setTimeout(follow, PAUSE_MS);
    }),
    { dispose: () => panel?.dispose() },
  );
}
