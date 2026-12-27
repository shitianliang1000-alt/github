// Runs, tests, explains and translates programs. An installed `lang` command
// runs them in a terminal, where they can ask for permission to use files.
// Without one the extension runs them itself, with the module of the
// playground. Programs with windows or matrices are compiled (see
// compiled.js).

import * as vscode from "vscode";
import { canUseFiles, compileAndRun, provideCompiled } from "./compiled.js";
import { ask, LANGUAGES, readOwn, reader, say } from "./engine.js";
import { nameOf, node, patiently, startRun, stopRun } from "./work.js";

const HOME = "https://github.com/shitianliang1000-alt/github/blob/main";
const NAMES = ["English", "日本語", "中文", "한국어", "Español", "Français", "Português"];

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
    if (/^lang \d/i.test(said)) return place;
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
  const here = await startRun(context);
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

// ------------------------------------------------------------- commands

async function offerInstalling() {
  const page = reader() === "ja" ? "README.md#はじめかた" : "README.en.md#getting-started";
  if (await vscode.window.showInformationMessage(say("needsCommand"), say("howToInstall"))) {
    await vscode.env.openExternal(vscode.Uri.parse(`${HOME}/${page}`));
  }
}

function runOrTest(name) {
  return async (document) => {
    const needs = ask("needs", document) ?? {};
    if (needs.compiler) {
      if (name === "test") return vscode.window.showInformationMessage(say("notYet"));
      if (needs.permissions && !canUseFiles(document)) {
        return vscode.window.showInformationMessage(say("needsFolder"));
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
      return offerInstalling();
    }
    return play(document, name);
  };
}

// What a program does, in words, as a page beside it.
const EXPLANATION = "lang-explanation";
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
    const made = await vscode.workspace.openTextDocument({ language: "lang", content: text });
    await vscode.window.showTextDocument(made, vscode.ViewColumn.Beside);
  }
}

export function provideRuns(given) {
  context = given;
  output = vscode.window.createOutputChannel("Lang");
  context.subscriptions.push(
    output,
    { dispose: stopRun },
    vscode.workspace.registerTextDocumentContentProvider(EXPLANATION, {
      onDidChange: explained.event,
      provideTextDocumentContent: ({ path }) => explanations.get(path) ?? "",
    }),
  );
  provideCompiled(context, output);
  return { run: runOrTest("run"), test: runOrTest("test"), explain, translate };
}
