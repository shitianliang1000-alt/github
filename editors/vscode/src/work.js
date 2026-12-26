// Work that is done away from the editor, which never waits for it: in a
// thread of Node.js, or in a web worker where the editor is a web page.

import * as vscode from "vscode";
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

// Starts worker.js. `ask` sends it a message, one after the other: what it
// says goes to `hear` until that returns true, and the last of it is the
// answer. That is {stopped} when somebody stops it.
export async function startWorker(context) {
  const threads = node("worker_threads");
  let worker = null;
  let listen = null;
  let over = false;
  if (threads) {
    const file = vscode.Uri.joinPath(context.extensionUri, "worker.js").fsPath;
    // Programs may call functions many levels deep.
    worker = new threads.Worker(file, { resourceLimits: { stackSizeMb: 256 } });
    worker.on("message", (message) => listen?.(message));
    worker.on("error", (e) => listen?.({ failed: String(e) }));
  } else {
    const code = new Blob([await readOwn(context, "worker.js")], { type: "text/javascript" });
    worker = new Worker(URL.createObjectURL(code));
    worker.onmessage = ({ data }) => listen?.(data);
    worker.onerror = (e) => listen?.({ failed: String(e.message) });
  }
  let last = Promise.resolve();
  return {
    stop() {
      over = true;
      worker.terminate();
      listen?.({ stopped: true });
    },
    ask(message, hear = () => true) {
      last = last.then(() => new Promise((ended) => {
        if (over) {
          ended({ stopped: true });
          return;
        }
        listen = (answer) => {
          if (hear(answer) || answer.stopped) {
            listen = null;
            ended(answer);
          }
        };
        worker.postMessage(message);
      }));
      return last;
    },
  };
}

// The program that somebody started last. It ends when they start another one,
// unless that lets it go on by itself.
let running = null;

export async function startRun(context) {
  running?.stop();
  running = await startWorker(context);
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
  const timer = setTimeout(() => {
    vscode.window.withProgress({
      location: vscode.ProgressLocation.Notification,
      title: say("running", name),
      cancellable: true,
    }, (_, token) => {
      token.onCancellationRequested(() => here.stop());
      return work;
    });
  }, 1000);
  return work.finally(() => clearTimeout(timer));
}
