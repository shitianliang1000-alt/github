// Runs programs inside the extension, with the osumium command that is written in
// Osumium. Both the command and the program work in worker.js.
//
// Windows appear in a panel beside the program. Its page is the one that
// browsers get (runtime/page). It asks {w, id, v} what somebody did, and gets
// the windows as they are then. While the panel is open it follows what is
// written: a moment after a change, the new program takes the place of the old
// one, with what somebody has typed into the fields.

import * as vscode from "vscode";
import { both, fieldsTyped } from "../../../host/beside.mjs";
import { reader, readOwn, say } from "./engine.js";
import { letGoOn, nameOf, node, patiently, startRun, startWorker } from "./work.js";

// How long the windows wait for the next letter, and then for the program.
const PAUSE_MS = 300;
const PATIENCE_MS = 5000;
// What a program can declare that it uses, and the words for it.
const USES = { "files.read": null, "files.write": null, env: "readsVariables" };

let context = null;
let output = null;
let command = null;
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

// Files need no question.
const isAllowed = (document, needs) => needs.every(([use]) => USES[use] === null)
  || allowed.has(requestOf(document, needs));

async function mayUse(document, needs) {
  if (isAllowed(document, needs)) return true;
  if (!needs.every(([use]) => Object.hasOwn(USES, use))) return false;
  const button = say("allow");
  const chosen = await vscode.window.showWarningMessage(say("wants", nameOf(document)), {
    modal: true, detail: needs.filter(([use]) => USES[use]).map(([use]) => say(USES[use])).join("\n"),
  }, button);
  if (chosen === button) allowed.add(requestOf(document, needs));
  return chosen === button;
}

// ------------------------------------------------------------- starting

// The file that a program is, or would be.
const pathOf = (document) =>
  (document.isUntitled ? nameOf(document) : document.uri.fsPath.replaceAll("\\", "/"));

// What a worker needs to know to build a program, or to run the osumium command
// for it.
async function about(document) {
  command ??= await WebAssembly.compile(await readOwn(context, "compiler.wasm"));
  runtime ??= JSON.parse(new TextDecoder().decode(await readOwn(context, "runtime.json")));
  const folder = canUseFiles(document) ? vscode.Uri.joinPath(document.uri, "..").fsPath : null;
  return { folder, command, runtime, reader: reader() };
}

// Compiles a program. The answer has what it declares in `needs` when it can
// start: it has no mistake, and may use that.
//   may    whether it may use what it declares
//   wait   for work that can take long
async function build(here, document, { may, wait = (work) => work }) {
  const built = await wait(here.ask({
    build: pathOf(document), program: document.getText(), ...await about(document),
  }));
  const { needs } = built;
  return needs?.length > 0 && !(await may(needs)) ? { refused: true } : built;
}

// Starts a program, too. The answer is {opened} with its windows, {done},
// {failed}, {stopped}, {refused} or {tooMuch}.
async function begin(here, document, how) {
  const { needs, ...rest } = await build(here, document, how);
  const { wait = (work) => work } = how;
  return needs ? { ...await wait(here.ask({ start: true })), needs } : rest;
}

// Shows what programs print, a few lines at a time.
function printer() {
  let waiting = "";
  let timer = null;
  const here = {
    nothing: true,
    // The line that is not finished yet.
    line: "",
    print(text) {
      if (here.nothing) output.show(true);
      here.nothing = false;
      here.line = (here.line + text).split("\n").at(-1);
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

// Runs a program or its tests, and shows what comes of it.
async function inOutput(document, todo) {
  output.clear();
  const out = printer();
  const here = await startRun(context, {
    print: out.print,
    typed() {
      out.flush();
      return vscode.window.showInputBox({
        title: nameOf(document), prompt: out.line.trim() || say("answer"), ignoreFocusOut: true,
      });
    },
  });
  const found = await todo(here, {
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
  if (found.done === undefined) {
    const { failed, stopped } = found;
    output.appendLine(`\n${failed ? say("failed", failed) : say(stopped ? "stopped" : "tooMuch")}`);
  } else if (out.nothing) {
    output.appendLine(say("nothing"));
  }
}

export const runInside = (document) =>
  inOutput(document, (here, how) => begin(here, document, how));

export const testInside = (document) => inOutput(document, async (here, how) => {
  const built = await build(here, document, how);
  if (!built.needs) return built;
  const path = pathOf(document);
  return how.wait(here.ask({
    run: ["test", "--allow", path], files: { [path]: document.getText() }, ...await about(document),
  }));
});

// -------------------------------------------------------------- windows

let panel = null;
let page = null;
// The program whose windows the panel shows:
//   document, here   the program, and its worker
//   windows          as they were last
//   fields           what somebody has typed
//   follows          whether it starts anew when the program is changed
let shown = null;
// The worker of a newer program that is not there yet.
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
    document, here, out, windows: opened.windows, fields: fieldsTyped(), follows: !writes(needs),
  };
  page ??= new TextDecoder().decode(await readOwn(context, "window.html"));
  if (!panel) {
    panel = vscode.window.createWebviewPanel("osumium.window", "", {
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
async function windowsAfter(events, { here, out, document }) {
  const { windows, failed, tooMuch } = await patiently(here.ask({ events }), here, nameOf(document));
  if (windows) return windows;
  if (failed) out.print(`\n${say("failed", failed)}\n`);
  if (tooMuch) out.print(`\n${say("tooMuch")}\n`);
  here.stop();
  return null;
}

// The page tells what somebody did.
async function answer(events) {
  const one = shown;
  if (!one) return;
  one.fields.heard(events);
  const found = await windowsAfter(events, one);
  // A newer program answers in its place: see `follow`.
  if (one !== shown) return;
  if (found) note(one, found);
  panel.webview.postMessage(found);
}

function note(one, { windows, ended }) {
  one.windows = windows;
  one.ended = ended !== null;
  one.fields.seen(windows);
  if (one.ended) one.here.stop();
}

// Starts the program anew after a change. One with a mistake does not take
// the place of the one that works.
async function follow() {
  const old = shown;
  if (!old) return;
  next?.stop();
  let said = "";
  let out = null;
  const here = await startWorker(context, {
    print(text) {
      if (out) out.print(text);
      else said += text;
    },
    typed: () => undefined,
  });
  next = here;
  const late = setTimeout(here.stop, PATIENCE_MS);
  const found = await begin(here, old.document, {
    may: async (needs) => !writes(needs) && isAllowed(old.document, needs),
  });
  clearTimeout(late);
  if (next === here) next = null;
  if (!found.opened || old !== shown) {
    here.stop();
    return;
  }
  shown = { ...old, here, ended: false };
  old.here.stop();
  out = old.out;
  if (said || !out.nothing) output.clear();
  if (said) out.print(said);
  const one = shown;
  let now = found.opened;
  const events = one.fields.again();
  if (events.length > 0) {
    const last = await windowsAfter(events, one);
    now = last && both(now, last);
  }
  if (one !== shown || !now) return;
  const again = old.ended || now.windows.length !== old.windows.length;
  note(one, now);
  panel.title = titleOf(now.windows, one.document);
  // The page asks by itself when it starts over.
  if (again) panel.webview.html = newPage();
  else panel.webview.postMessage(now);
}

export function provideInside(given, channel) {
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
