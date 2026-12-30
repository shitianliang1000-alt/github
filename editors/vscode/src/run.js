// Runs, tests, explains and translates programs. An installed `osumium` command
// runs them in a terminal. Without one the extension runs them itself, and it
// always does so with programs that have windows (see inside.js).

import * as vscode from "vscode";
import { ask, LANGUAGES, reader, say } from "./engine.js";
import { canUseFiles, provideInside, runInside, testInside } from "./inside.js";
import { nameOf, node, stopRun } from "./work.js";

const HOME = "https://github.com/shitianliang1000-alt/osumium/blob/main";
const NAMES = ["English", "日本語", "中文", "한국어", "Español", "Français", "Português"];

// ----------------------------------------------------- the osumium command

// The installed osumium command: the one of the settings, one that the system
// finds, or the one where install.sh and install.ps1 put it. null if none.
async function findCommand() {
  const processes = node("child_process");
  if (!processes) return null;
  const { env } = process;
  const chosen = vscode.workspace.getConfiguration("osumium").get("path");
  const places = chosen ? [chosen] : [
    "osumium",
    env.LOCALAPPDATA ? `${env.LOCALAPPDATA}\\osumium\\bin\\osumium.exe` : `${env.HOME}/.osumium/bin/osumium`,
  ];
  for (const place of places) {
    const said = await new Promise((found) => {
      processes.execFile(place, ["--version"], { timeout: 5000 }, (e, out) => found(e ? "" : out));
    });
    if (/^osumium \d/i.test(said)) return place;
  }
  if (chosen) vscode.window.showWarningMessage(say("badPath", chosen));
  return null;
}

// Runs the command in a terminal that stays open. The program gets the keys
// at once when it is going to ask for something.
async function runInTerminal(command, args, document, asks) {
  const folder = vscode.workspace.getWorkspaceFolder(document.uri);
  // Where it looks for files.
  const cwd = vscode.Uri.joinPath(document.uri, "..").fsPath;
  const task = new vscode.Task(
    { type: "process" }, folder ?? vscode.TaskScope.Workspace, "Osumium", "Osumium",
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

// ------------------------------------------------------------- commands

async function offerInstalling() {
  const page = reader() === "ja" ? "README.md#はじめかた" : "README.en.md#getting-started";
  if (await vscode.window.showInformationMessage(say("needsCommand"), say("howToInstall"))) {
    await vscode.env.openExternal(vscode.Uri.parse(`${HOME}/${page}`));
  }
}

function runOrTest(name) {
  return async (document) => {
    const { windows, input, permissions, imports } = ask("needs", document) ?? {};
    if (name === "test" || !windows) {
      const command = document.uri.scheme === "file" && vscode.workspace.isTrusted
        && await findCommand();
      if (command && (!document.isDirty || await document.save())) {
        const asks = Boolean(input || permissions);
        return runInTerminal(command, name === "test" ? ["test"] : [], document, asks);
      }
    }
    if ((permissions || imports) && !canUseFiles(document)) {
      return node("worker_threads")
        ? vscode.window.showInformationMessage(say("needsFolder")) : offerInstalling();
    }
    return name === "test" ? testInside(document) : runInside(document);
  };
}

let output = null;

// What a program does, in words, as a page beside it.
const EXPLANATION = "osumium-explanation";
const explanations = new Map();
const explained = new vscode.EventEmitter();

async function explain(document) {
  // The files that it imports, and those that they import: null for what
  // cannot be read.
  const files = new Map();
  let answer;
  let missing;
  do {
    const known = [...files].filter(([, text]) => text !== null).flat();
    answer = ask("explain", document, null, ...known) ?? {};
    missing = (answer.missing ?? []).filter((name) => !files.has(name));
    for (const name of missing) files.set(name, await textBeside(document, name));
  } while (missing.length > 0);
  if (answer.problem) showProblem(document, answer.problem);
  if (!answer.text) return;
  const path = `${document.uri.path} (${say("explanation")})`;
  const uri = document.uri.with({ scheme: EXPLANATION, path });
  explanations.set(uri.path, answer.text);
  explained.fire(uri);
  await vscode.window.showTextDocument(uri, {
    viewColumn: vscode.ViewColumn.Beside, preserveFocus: true, preview: true,
  });
}

// The text of a file that a program names, or null.
async function textBeside(document, name) {
  if (document.isUntitled) return null;
  const { uri } = document;
  const file = name.startsWith("/") ? uri.with({ path: name }) : vscode.Uri.joinPath(uri, "..", name);
  try {
    const bytes = await vscode.workspace.fs.readFile(file);
    return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    return null;
  }
}

// What keeps a program from being read.
function showProblem(document, { line, col, message, hint }) {
  output.clear();
  output.show(true);
  const file = document.isUntitled ? nameOf(document) : document.uri.fsPath;
  output.appendLine(`${file}:${line}:${col}: ${message}`);
  if (hint) output.appendLine(`  ${hint}`);
}

// The program in another language, in a new document beside it.
async function translate(document) {
  const chosen = await vscode.window.showQuickPick(NAMES, { placeHolder: say("translateTo") });
  if (!chosen) return;
  const language = LANGUAGES[NAMES.indexOf(chosen)];
  const { text, problem } = ask("translate", document, null, language) ?? {};
  if (problem) {
    showProblem(document, problem);
  } else if (text !== undefined) {
    const made = await vscode.workspace.openTextDocument({ language: "osumium", content: text });
    await vscode.window.showTextDocument(made, vscode.ViewColumn.Beside);
  }
}

export function provideRuns(context) {
  output = vscode.window.createOutputChannel("Osumium");
  context.subscriptions.push(
    output,
    { dispose: stopRun },
    vscode.workspace.registerTextDocumentContentProvider(EXPLANATION, {
      onDidChange: explained.event,
      provideTextDocumentContent: ({ path }) => explanations.get(path) ?? "",
    }),
  );
  provideInside(context, output);
  return { run: runOrTest("run"), test: runOrTest("test"), explain, translate };
}
