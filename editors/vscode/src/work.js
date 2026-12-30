// Workers for programs (worker.js), so that the editor never waits for one.

import * as vscode from "vscode";
import { talk } from "../../../host/beside.mjs";
import { readOwn, say } from "./engine.js";

// A part of Node.js, or null where the editor is a web page.
export function node(name) {
  try {
    return require(name);
  } catch {
    return null;
  }
}

export const nameOf = (document) => document.uri.path.split("/").at(-1);

async function newWorker(context) {
  const threads = node("worker_threads");
  if (!threads) {
    const code = new Blob([await readOwn(context, "worker.js")], { type: "text/javascript" });
    return new Worker(URL.createObjectURL(code));
  }
  const file = vscode.Uri.joinPath(context.extensionUri, "worker.js").fsPath;
  // Programs may call functions many levels deep.
  const thread = new threads.Worker(file, { resourceLimits: { stackSizeMb: 256 } });
  const worker = {
    postMessage: (message) => thread.postMessage(message),
    terminate: () => thread.terminate(),
  };
  thread.on("message", (data) => worker.onmessage({ data }));
  thread.on("error", (e) => worker.onerror(e));
  return worker;
}

// A worker that does one thing after the other: see `talk`. `typing` says
// whether it waits for a line that somebody types.
export async function startWorker(context, { print, typed }) {
  const here = talk(await newWorker(context), {
    print,
    async typed() {
      here.typing = true;
      const line = await typed();
      here.typing = false;
      return line;
    },
  });
  return here;
}

// The program that somebody started last. It ends when they start another one,
// unless that lets it go on by itself.
let running = null;

export async function startRun(context, hear) {
  running?.stop();
  running = await startWorker(context, hear);
  return running;
}

export function letGoOn(here) {
  if (running === here) running = null;
}

export function stopRun() {
  running?.stop();
  running = null;
}

// Waits for something that `here` does. When it takes long, a notice with a
// button to stop it comes up.
export function patiently(work, here, name) {
  const look = () => {
    if (here.typing) {
      timer = setTimeout(look, 1000);
      return;
    }
    vscode.window.withProgress({
      location: vscode.ProgressLocation.Notification,
      title: say("running", name),
      cancellable: true,
    }, (_, token) => {
      token.onCancellationRequested(() => here.stop());
      return work;
    });
  };
  let timer = setTimeout(look, 1000);
  return work.finally(() => clearTimeout(timer));
}
