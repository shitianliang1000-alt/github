// Asks language/, the part of Osumium that is written for editors, about a
// program. It is written in Osumium and compiled to WebAssembly.

import * as vscode from "vscode";
import { inMemory, run } from "../../../host/osumium.mjs";
import TEXT from "../text.json" with { type: "json" };

// The languages of Osumium, in the order of its tables.
export const LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"];

let engine = null;
let log = null;

// A file of the extension, on a disk or behind a web address.
export function readOwn(context, name) {
  return vscode.workspace.fs.readFile(vscode.Uri.joinPath(context.extensionUri, name));
}

export async function loadEngine(context) {
  log = vscode.window.createOutputChannel("Osumium (extension)", { log: true });
  context.subscriptions.push(log);
  engine = await WebAssembly.compile(await readOwn(context, "language.wasm"));
}

// The language of the person reading: that of the settings, or the editor's.
export function reader() {
  const chosen = vscode.workspace.getConfiguration("osumium").get("language");
  const language = LANGUAGES.includes(chosen) ? chosen : vscode.env.language.slice(0, 2);
  return LANGUAGES.includes(language) ? language : "en";
}

// The answer to a question of language/editor.os about a document, for the
// place of the cursor when the question needs one. null if there is none.
export function ask(question, document, position, ...more) {
  const place = position ? document.offsetAt(position) : 0;
  const decoder = new TextDecoder();
  let said = "";
  try {
    const code = run(engine, {
      args: [question, reader(), String(place), document.getText(), ...more],
      write(_, bytes) {
        said += decoder.decode(bytes, { stream: true });
      },
      files: inMemory(),
    });
    if (code === 0) return JSON.parse(said);
  } catch (e) {
    said += String(e.stack ?? e);
  }
  log.error(`${question} at ${place} of ${document.uri}: ${said}`);
  return null;
}

// The part of a document that an answer names.
export function rangeOf(document, { from, to }) {
  return new vscode.Range(document.positionAt(from), document.positionAt(to));
}

export function say(key, value = "") {
  const text = TEXT[key];
  return (text[reader()] ?? text.en).replace("{0}", () => value);
}
