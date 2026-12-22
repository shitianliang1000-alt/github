// Runs, tests, explains and translates programs. An installed `lang` command
// runs them in a terminal, where they can ask for permission to use files.
// Without one the extension runs them itself, with the module of the
// playground. Programs with matrices are compiled, with the compiler that is
// written in Lang.

import * as vscode from "vscode";
import { ask, LANGUAGES, readOwn, reader, say } from "./engine.js";

const HOME = "https://github.com/shitianliang1000-alt/github/blob/main";
const NAMES = ["English", "日本語", "中文", "한국어", "Español", "Français", "Português"];

// A part of Node.js, or null where the editor is a web page.
function node(name) {
  try {
    return require(name);
  } catch {
    return null;
  }
}

// ----------------------------------------------------- the lang command

// The installed lang command: the one of the settings, one that the system
// finds, or the one where install.sh and install.ps1 put it. null if none.
async function findCommand() {
  const processes = node("child_process");
  if (!processes) return null;
  const { env } = process;
  const chosen = vscode.workspace.getConfiguration("lang").get("path");
  const places = chosen ? [chosen] : [
    "lang",
    env.LOCALAPPDATA ? `${env.LOCALAPPDATA}\\lang\\bin\\lang.exe` : `${env.HOME}/.lang/bin/lang`,
  ];
  for (const place of places) {
    const said = await new Promise((found) => {
      processes.execFile(place, ["--version"], { timeout: 5000 }, (e, out) => found(e ? "" : out));
    });
    if (/^lang \d/.test(said)) return place;
  }
  if (chosen) vscode.window.showWarningMessage(say("badPath", chosen));
  return null;
}

// Runs the command in a terminal that stays open. The program gets the keys
// at once when it is going to ask for something.
async function runInTerminal(command, args, document, asks) {
  const folder = vscode.workspace.getWorkspaceFolder(document.uri);
  const cwd = (folder?.uri ?? vscode.Uri.joinPath(document.uri, "..")).fsPath;
  const task = new vscode.Task(
    { type: "process" }, folder ?? vscode.TaskScope.Workspace, "Lang", "Lang",
    // Messages come in the reader's language where the program does not
    // show that it is written in another one.
    new vscode.ProcessExecution(command, [...args, document.uri.fsPath], {
      cwd, env: { LC_ALL: reader() },
    }), [],
  );
  task.presentationOptions = {
    reveal: vscode.TaskRevealKind.Always,
    panel: vscode.TaskPanelKind.Dedicated,
    focus: asks,
    clear: true,
    echo: false,
    showReuseMessage: false,
  };
  await vscode.tasks.executeTask(task);
}

// -------------------------------------------------- inside the extension

let context = null;
let output = null;
// The run at hand: {stop}.
let running = null;

// Starts worker.js, which answers messages: {ask, stop}. The answers of a
// question go to `hear` until it takes one for the last.
async function startWorker() {
  running?.stop();
  const threads = node("worker_threads");
  let worker = null;
  let listen = null;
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
  const here = {
    stop() {
      worker.terminate();
      listen?.({ stopped: true });
      if (running === here) running = null;
    },
    ask(message, hear) {
      return new Promise((ended) => {
        listen = (answer) => {
          if (hear(answer)) {
            listen = null;
            ended(answer);
          }
        };
        worker.postMessage(message);
      });
    },
  };
  running = here;
  return here;
}

// Waits for a run. When it takes long, a notice with a button to stop it
// comes up.
function patiently(work, here, name) {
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

const nameOf = (document) => document.uri.path.split("/").at(-1);

// Places in the program become links.
function withLinks(text, document) {
  if (document.isUntitled) return text;
  return text.replace(/^( *--> )[^\s:]+(?=:\d+:\d+$)/gm, (_, arrow) => arrow + document.uri.fsPath);
}

async function askPlayground(here, document, question) {
  const wasm = await readOwn(context, "lang_web.wasm");
  const page = LANGUAGES.indexOf(reader());
  const work = here.ask({ ...question, page, wasm }, () => true);
  const said = await patiently(work, here, nameOf(document));
  if (said.answer?.crashed) return { failed: said.answer.text };
  return said;
}

// A line that the program asks for before it is there. It shows up in the
// output, so that everything before it is what the program printed first.
const NOT_YET = "\uE000\uE001\uE000";

// Runs the program with the playground's module. When it asks for a line,
// the person gives it, and the program starts over with one more line.
async function play(document, name) {
  const here = await startWorker();
  output.clear();
  output.show(true);
  const program = document.getText();
  const lines = [];
  let shown = 0;
  for (;;) {
    const texts = name === "run" ? [program, [...lines, NOT_YET].join("\n")] : [program];
    const { answer, failed, stopped } = await askPlayground(here, document, { play: name, texts });
    if (!answer) {
      output.appendLine(stopped ? say("stopped") : say("failed", failed));
      break;
    }
    const end = answer.text.indexOf(NOT_YET);
    const text = withLinks(end < 0 ? answer.text : answer.text.slice(0, end), document);
    output.append(text.slice(shown));
    shown = text.length;
    if (end < 0) {
      if (text.trim() === "") output.appendLine(say("nothing"));
      break;
    }
    const line = await vscode.window.showInputBox({
      title: nameOf(document),
      prompt: text.slice(text.lastIndexOf("\n") + 1).trim() || say("answer"),
      ignoreFocusOut: true,
    });
    if (line === undefined) {
      output.appendLine(`\n${say("stopped")}`);
      break;
    }
    lines.push(line);
  }
  here.stop();
}

let compiler = null;
let runtime = null;
// A program that prints more characters than this is not meant to.
const MOST_OUTPUT = 5_000_000;

async function compileAndRun(document) {
  const here = await startWorker();
  output.clear();
  output.show(true);
  compiler ??= await WebAssembly.compile(await readOwn(context, "compiler.wasm"));
  runtime ??= JSON.parse(new TextDecoder().decode(await readOwn(context, "runtime.json")));
  const name = document.isUntitled ? nameOf(document) : document.uri.fsPath.replaceAll("\\", "/");
  // Every line comes on its own; the editor gets a few together.
  let waiting = "";
  let size = 0;
  let timer = null;
  const show = () => {
    output.append(waiting);
    waiting = "";
    timer = null;
  };
  const work = here.ask({ compile: name, program: document.getText(), compiler, runtime },
    ({ text }) => {
      if (text === undefined) return true;
      waiting += text;
      size += text.length;
      timer ??= setTimeout(show, 50);
      return size > MOST_OUTPUT;
    });
  const { done, failed, stopped } = await patiently(work, here, nameOf(document));
  here.stop();
  clearTimeout(timer);
  show();
  if (done) {
    if (size === 0) output.appendLine(say("nothing"));
  } else {
    output.appendLine(`\n${failed ? say("failed", failed) : say(stopped ? "stopped" : "tooMuch")}`);
  }
}

// ------------------------------------------------------------- commands

async function offer(message, button, page) {
  if (await vscode.window.showInformationMessage(say(message), say(button))) {
    await vscode.env.openExternal(vscode.Uri.parse(`${HOME}/${page}`));
  }
}

function runOrTest(name) {
  return async (document) => {
    const needs = ask("needs", document) ?? {};
    const japanese = reader() === "ja";
    if (needs.compiler) {
      if (name === "test") return vscode.window.showInformationMessage(say("noTestsYet"));
      if (needs.permissions) {
        return offer("needsExecutable", "howToCompile",
          `docs/matrices.${japanese ? "ja" : "en"}.md`);
      }
      return compileAndRun(document);
    }
    const command = document.uri.scheme === "file" && vscode.workspace.isTrusted
      && await findCommand();
    if (command && (!document.isDirty || await document.save())) {
      const asks = Boolean(needs.input || needs.permissions);
      return runInTerminal(command, name === "test" ? ["test"] : [], document, asks);
    }
    if (needs.permissions || needs.imports) {
      const page = japanese ? "README.md#はじめかた" : "README.en.md#getting-started";
      return offer("needsCommand", "howToInstall", page);
    }
    return play(document, name);
  };
}

// What a program does, in words, as a page beside it.
const EXPLANATION = "lang-explanation";
const explanations = new Map();
const explained = new vscode.EventEmitter();

async function explain(document) {
  const here = await startWorker();
  const question = { play: "explain", texts: [document.getText()] };
  const { answer, failed, stopped } = await askPlayground(here, document, question);
  here.stop();
  if (stopped) return;
  const path = `${document.uri.path} (${say("explanation")})`;
  const uri = document.uri.with({ scheme: EXPLANATION, path });
  explanations.set(uri.path, answer ? withLinks(answer.text, document) : say("failed", failed));
  explained.fire(uri);
  await vscode.window.showTextDocument(uri, {
    viewColumn: vscode.ViewColumn.Beside, preserveFocus: true, preview: true,
  });
}

// The program in another language, in a new document beside it.
async function translate(document) {
  const chosen = await vscode.window.showQuickPick(NAMES, { placeHolder: say("translateTo") });
  if (!chosen) return;
  const language = LANGUAGES[NAMES.indexOf(chosen)];
  const here = await startWorker();
  const question = { play: "translate", texts: [document.getText(), language] };
  const { answer, failed } = await askPlayground(here, document, question);
  here.stop();
  if (!answer?.ok) {
    output.clear();
    output.show(true);
    output.append(answer ? withLinks(answer.text, document) : say("failed", failed ?? ""));
    return;
  }
  const made = await vscode.workspace.openTextDocument({ language: "lang", content: answer.text });
  await vscode.window.showTextDocument(made, vscode.ViewColumn.Beside);
  if (answer.notes) vscode.window.showInformationMessage(answer.notes);
}

export function provideRuns(given) {
  context = given;
  output = vscode.window.createOutputChannel("Lang");
  context.subscriptions.push(
    output,
    { dispose: () => running?.stop() },
    vscode.workspace.registerTextDocumentContentProvider(EXPLANATION, {
      onDidChange: explained.event,
      provideTextDocumentContent: ({ path }) => explanations.get(path) ?? "",
    }),
  );
  return { run: runOrTest("run"), test: runOrTest("test"), explain, translate };
}
