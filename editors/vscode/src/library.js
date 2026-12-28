// The library: the parts for windows, what a design can change, and the words
// of Lang, as a list to choose from. What somebody chooses goes into the
// program, where the cursor is. What there is comes from language/parts.lang,
// and where it goes from language/placing.lang.

import * as vscode from "vscode";
import { found } from "../../../web/src/finding.js";
import { ask, rangeOf, reader, say } from "./engine.js";

const PICTURES = ["png", "jpg", "jpeg", "gif", "webp", "avif", "svg"];

// Where the next part goes: after the last one, until somebody moves the
// cursor. `rest` is what comes after that place, and `selected` what is
// selected since then.
let last = null;

// A color shows itself.
const swatch = (color) => vscode.Uri.parse(`data:image/svg+xml,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16">'
  + `<rect x="1" y="1" width="14" height="14" rx="4" fill="${color}"/></svg>`,
)}`);

const row = (item) => ({
  label: item.name ?? item.word, description: item.about ?? item.color, id: item.id,
  ...(item.color && { iconPath: swatch(item.color) }),
  // The search is that of found, which knows more words than the list shows.
  alwaysShow: true,
});

// Everything, with a title above each group. What is in two of them comes once.
function groups(all) {
  const seen = new Set();
  const list = [
    ...all.parts, all.looks, ...all.words,
    ...all.units.items.map(({ word, items }) => ({ title: `${all.units.title}: ${word}`, items })),
    all.colors,
  ];
  return list.flatMap(({ title, items }) => {
    const more = items.filter(({ id }) => !seen.has(id));
    for (const { id } of more) seen.add(id);
    if (more.length === 0) return [];
    return [{ label: title, kind: vscode.QuickPickItemKind.Separator }, ...more.map(row)];
  });
}

// What somebody chooses, or undefined.
async function choice(all) {
  const list = vscode.window.createQuickPick();
  const rows = groups(all);
  Object.assign(list, { title: say("library"), placeholder: say("putHint"), items: rows });
  list.onDidChangeValue((value) => {
    list.items = value.trim() === "" ? rows : found(all, value).map(([, item]) => row(item));
  });
  const chosen = await new Promise((done) => {
    list.onDidAccept(() => {
      done(list.selectedItems[0]);
      list.hide();
    });
    list.onDidHide(() => done(undefined));
    list.show();
  });
  list.dispose();
  return chosen?.id;
}

// The name of a picture that somebody chooses, as the program says it: from its
// own folder. A program that is not saved yet has none. null when they choose
// no picture.
async function askPhoto({ uri }) {
  const [file] = await vscode.window.showOpenDialog({
    defaultUri: uri.scheme === "untitled" ? undefined : vscode.Uri.joinPath(uri, ".."),
    filters: { [say("pictures")]: PICTURES },
  }) ?? [];
  if (!file) return null;
  const to = file.path.split("/");
  if (uri.scheme === "untitled") return to.at(-1);
  const from = uri.path.split("/").slice(0, -1);
  // There is no way from one drive of Windows to another.
  const drive = ([, name]) => /^[a-z]:$/i.test(name) && name.toLowerCase();
  if (drive(to) !== drive(from)) return file.fsPath.replaceAll("\\", "/");
  const same = from.findIndex((name, i) => to[i] !== name);
  const shared = same < 0 ? from.length : same;
  return [...from.slice(shared).map(() => ".."), ...to.slice(shared)].join("/");
}

const selected = ({ selection }) => `${selection.start.line}:${selection.start.character}-`
  + `${selection.end.line}:${selection.end.character}`;

export async function library(document) {
  const editor = vscode.window.visibleTextEditors.find((one) => one.document === document);
  if (!editor) return;
  const all = ask("parts", document, null, ask("language", document) ?? reader());
  const id = all && await choice(all);
  if (!id) return;
  const given = id === "part:photo" ? [await askPhoto(document)] : [];
  if (given[0] === null) return;
  const isNext = last?.document === document && last.selected === selected(editor)
    && !/^(look|color|unit|sign):/.test(id);
  const place = isNext ? document.positionAt(Math.max(document.getText().length - last.rest, 0))
    : editor.selection.active;
  const answer = ask("add", document, place, id, ...given);
  if (!answer) return;
  const edit = new vscode.WorkspaceEdit();
  for (const { from, to, text } of answer.edits) {
    edit.replace(document.uri, rangeOf(document, { from, to }), text);
  }
  await vscode.workspace.applyEdit(edit);
  // What to write first is selected.
  const { start, end } = rangeOf(document, { from: answer.select[0], to: answer.select[1] });
  editor.selection = new vscode.Selection(start, end);
  editor.revealRange(new vscode.Range(start, end));
  last = { document, rest: document.getText().length - answer.after, selected: selected(editor) };
}
