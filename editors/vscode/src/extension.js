// The start of the extension: its commands, and everything that helps while
// writing.

import * as vscode from "vscode";
import { ask, loadEngine, say } from "./engine.js";
import { mendAll, provideHelp } from "./help.js";
import { library } from "./library.js";
import { provideRuns } from "./run.js";

// The program a command is for: the one whose button was pressed, or the one
// that is being written.
async function documentFor(uri) {
  if (uri instanceof vscode.Uri) return vscode.workspace.openTextDocument(uri);
  return vscode.window.activeTextEditor?.document;
}

async function fixAll(document) {
  const edit = mendAll(document);
  if (edit) {
    await vscode.workspace.applyEdit(edit);
  } else {
    vscode.window.showInformationMessage(say("nothingToFix"));
  }
}

async function newFile() {
  const made = await vscode.workspace.openTextDocument({ language: "lang", content: say("first") });
  await vscode.window.showTextDocument(made);
}

// Copies the text that teaches an AI how programs in Lang are written.
async function teach() {
  await vscode.env.clipboard.writeText(ask("lesson", { getText: () => "" }));
  vscode.window.showInformationMessage(say("taught"));
}

export async function activate(context) {
  await loadEngine(context);
  provideHelp(context);
  const commands = { ...provideRuns(context), fixAll, library };
  for (const [name, start] of Object.entries(commands)) {
    context.subscriptions.push(vscode.commands.registerCommand(`lang.${name}`, async (uri) => {
      const document = await documentFor(uri);
      if (document) await start(document);
    }));
  }
  context.subscriptions.push(
    vscode.commands.registerCommand("lang.newFile", newFile),
    vscode.commands.registerCommand("lang.teach", teach),
  );
}
