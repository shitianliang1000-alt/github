// What the editor shows while someone writes: colors, problems with their
// fixes, suggestions, help, definitions and an outline. The answers are those
// of language/; this only brings them into the form that VS Code wants.

import * as vscode from "vscode";
import { ask, rangeOf, say } from "./engine.js";

export const OSUMIUM = { language: "osumium" };

// The kinds of words that only the engine knows; the grammar has colored the
// others already.
const COLORS = {
  b: ["function", "defaultLibrary"],
  f: ["function"],
  t: ["class"],
  m: ["namespace"],
  u: ["unit"],
  l: ["constant"],
  p: ["particle"],
  e: ["wrong"],
};
const legend = new vscode.SemanticTokensLegend(
  [...new Set(Object.values(COLORS).map(([type]) => type))],
  ["defaultLibrary"],
);

const colors = {
  provideDocumentSemanticTokens(document) {
    const tokens = new vscode.SemanticTokensBuilder(legend);
    for (const [from, to, color] of ask("colors", document) ?? []) {
      const range = rangeOf(document, { from, to });
      if (COLORS[color] && range.isSingleLine) {
        const [type, ...modifiers] = COLORS[color];
        tokens.push(range, type, modifiers);
      }
    }
    return tokens.build();
  },
};

// ------------------------------------------------------------- problems

const DELAY = 300;

// Looks for problems when a document opens and shortly after it changes.
function watchProblems(context) {
  const shown = vscode.languages.createDiagnosticCollection("osumium");
  const waiting = new Map();
  const look = (document) => {
    if (document.languageId !== "osumium" || document.uri.scheme === "git") return;
    shown.set(document.uri, (ask("problems", document) ?? []).map((p) => {
      const text = p.hint === null ? p.message : `${p.message}\n${p.hint}`;
      const level = p.level === "warning"
        ? vscode.DiagnosticSeverity.Warning : vscode.DiagnosticSeverity.Error;
      const problem = new vscode.Diagnostic(rangeOf(document, p), text, level);
      problem.source = "Osumium";
      problem.code = p.kind;
      return problem;
    }));
  };
  const forget = (document) => {
    clearTimeout(waiting.get(document));
    waiting.delete(document);
  };
  const lookAtAll = () => vscode.workspace.textDocuments.forEach(look);
  context.subscriptions.push(
    shown,
    vscode.workspace.onDidOpenTextDocument(look),
    vscode.workspace.onDidChangeTextDocument(({ document }) => {
      forget(document);
      waiting.set(document, setTimeout(() => {
        waiting.delete(document);
        look(document);
      }, DELAY));
    }),
    vscode.workspace.onDidCloseTextDocument((document) => {
      forget(document);
      shown.delete(document.uri);
    }),
    vscode.workspace.onDidChangeConfiguration((e) => {
      if (e.affectsConfiguration("osumium.language")) lookAtAll();
    }),
  );
  lookAtAll();
}

const FIX_ALL = vscode.CodeActionKind.SourceFixAll.append("osumium");

// The change that mends everything, or null. Only what differs is replaced,
// so that the cursor stays where it is.
export function mendAll(document) {
  const mended = ask("mend", document);
  if (!mended || mended.changes === 0) return null;
  const old = document.getText();
  const text = mended.text;
  const most = Math.min(old.length, text.length);
  let start = 0;
  while (start < most && old[start] === text[start]) start += 1;
  let end = 0;
  while (end < most - start && old.at(-1 - end) === text.at(-1 - end)) end += 1;
  const edit = new vscode.WorkspaceEdit();
  const range = rangeOf(document, { from: start, to: old.length - end });
  edit.replace(document.uri, range, text.slice(start, text.length - end));
  return edit;
}

const fixes = {
  provideCodeActions(document, range, { diagnostics, only }) {
    if (only?.intersects(FIX_ALL)) {
      const edit = mendAll(document);
      if (!edit) return [];
      const action = new vscode.CodeAction(say("fixAll"), FIX_ALL);
      action.edit = edit;
      return [action];
    }
    if (diagnostics.length === 0) return [];
    const whole = ask("mend", document);
    if (whole?.elsewhere && whole.changes > 0) {
      // A program from another language is right only when all of it is mended.
      const action = new vscode.CodeAction(say("fixAll"), vscode.CodeActionKind.QuickFix);
      action.edit = mendAll(document);
      action.diagnostics = diagnostics;
      action.isPreferred = true;
      return [action];
    }
    return (ask("problems", document) ?? []).flatMap((p) => {
      const place = rangeOf(document, p);
      if (p.fixes.length === 0 || !place.intersection(range)) return [];
      const [{ from, to, text }] = p.fixes;
      const action = new vscode.CodeAction(
        say(from === to ? "add" : "change", text.trim()), vscode.CodeActionKind.QuickFix,
      );
      action.edit = new vscode.WorkspaceEdit();
      for (const fix of p.fixes) {
        action.edit.replace(document.uri, rangeOf(document, fix), fix.text);
      }
      action.diagnostics = diagnostics.filter((d) => d.range.isEqual(place));
      action.isPreferred = true;
      return [action];
    });
  },
};

// ---------------------------------------------------------- suggestions

const { CompletionItemKind } = vscode;
const KINDS = {
  keyword: CompletionItemKind.Keyword,
  outline: CompletionItemKind.Snippet,
  builtin: CompletionItemKind.Function,
  function: CompletionItemKind.Function,
  class: CompletionItemKind.Class,
  name: CompletionItemKind.Variable,
  constant: CompletionItemKind.Constant,
  unit: CompletionItemKind.Unit,
  color: CompletionItemKind.Color,
  property: CompletionItemKind.Property,
  value: CompletionItemKind.EnumMember,
};

// The text to insert: the selected part is typed over first, and then the
// cursor goes to the empty line of the block.
function snippetOf({ insert, select: [from, to] }) {
  const plain = (text) => text.replace(/[\\$}]/g, "\\$&").replace(/^( {2})+/gm,
    (space) => "\t".repeat(space.length / 2));
  if (from === to) {
    return new vscode.SnippetString(`${plain(insert.slice(0, from))}$0${plain(insert.slice(to))}`);
  }
  const rest = plain(insert.slice(to)).replace(/^(\t+)$/m, "$1$0");
  const chosen = plain(insert.slice(from, to));
  return new vscode.SnippetString(`${plain(insert.slice(0, from))}\${1:${chosen}}${rest}`);
}

// In a text there is something to suggest only where it names a color, or
// another word that windows know.
const QUOTES = ["\"", "「"];

const suggestions = {
  provideCompletionItems(document, position, _, { triggerCharacter } = {}) {
    const answer = ask("complete", document, position);
    if (!answer) return null;
    if (QUOTES.includes(triggerCharacter) && !["color", "value"].includes(answer.items[0]?.kind)) return null;
    const range = rangeOf(document, answer);
    const typed = document.getText(range.with({ end: position }));
    const items = answer.items.map((entry, i) => {
      const { label, kind, detail, doc } = entry;
      const meaning = kind === "keyword" || kind === "outline" ? detail : doc;
      const [cursor, end] = entry.select;
      const item = new vscode.CompletionItem(
        { label, description: meaning.split("\n")[0] }, KINDS[kind],
      );
      item.range = range;
      item.insertText = snippetOf(entry);
      item.detail = detail;
      item.documentation = doc;
      // They fit already, and in this order.
      item.filterText = typed;
      item.sortText = String(i).padStart(3, "0");
      if (cursor === end && QUOTES.includes(entry.insert[cursor - 1])) {
        item.command = { title: "", command: "editor.action.triggerSuggest" };
      } else if (/[(（]/.test(entry.insert)) {
        item.command = { title: "", command: "editor.action.triggerParameterHints" };
      }
      return item;
    });
    // Another letter can bring other words.
    return new vscode.CompletionList(items, true);
  },
};

// ------------------------------------------------------------- swatches

// A small square of the color before its name: color("green"). It opens the
// editor's own color picker.
const swatches = {
  provideDocumentColors(document) {
    return (ask("swatches", document) ?? []).map(([from, to, color]) => new vscode.ColorInformation(
      rangeOf(document, { from, to }),
      new vscode.Color(...[1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16) / 255), 1),
    ));
  },
  provideColorPresentations({ red, green, blue }) {
    const digits = [red, green, blue].map((x) => Math.round(x * 255).toString(16).padStart(2, "0"));
    return [new vscode.ColorPresentation(`#${digits.join("")}`)];
  },
};

// ------------------------------------------- help, definitions, outline

const help = {
  provideHover(document, position) {
    const answer = ask("help", document, position);
    if (!answer) return null;
    const lines = answer.text.split("\n");
    const text = new vscode.MarkdownString();
    // How a function is called, and what it does.
    if (lines.length > 1) text.appendCodeblock(lines.shift(), "osumium");
    const escaped = lines.map((line) => line.trim().replace(/[!-/:-@[-`{-~]/g, "\\$&"));
    text.appendMarkdown(escaped.join("\n\n"));
    return new vscode.Hover(text, rangeOf(document, answer));
  },
};

const parameters = {
  provideSignatureHelp(document, position) {
    const answer = ask("signature", document, position);
    if (!answer) return null;
    const shown = new vscode.SignatureHelp();
    shown.signatures = answer.shapes.map(({ label, params }) => {
      const shape = new vscode.SignatureInformation(label, answer.doc);
      shape.parameters = params.map((place) => new vscode.ParameterInformation(place));
      return shape;
    });
    shown.activeSignature = answer.shape;
    shown.activeParameter = answer.active;
    return shown;
  },
};

const definitions = {
  provideDefinition(document, position) {
    const answer = ask("definition", document, position);
    return answer && new vscode.Location(document.uri, rangeOf(document, answer));
  },
};

const { SymbolKind } = vscode;
const SYMBOLS = {
  function: SymbolKind.Function,
  method: SymbolKind.Method,
  class: SymbolKind.Class,
  field: SymbolKind.Field,
  test: SymbolKind.Event,
  constant: SymbolKind.Constant,
  variable: SymbolKind.Variable,
};

const outline = {
  provideDocumentSymbols(document) {
    const list = (symbols) => symbols.map((s) => {
      const symbol = new vscode.DocumentSymbol(
        s.name || "…", "", SYMBOLS[s.kind], rangeOf(document, s),
        rangeOf(document, { from: s.name_from, to: s.name_to }),
      );
      symbol.children = list(s.inside);
      return symbol;
    });
    return list(ask("symbols", document) ?? []);
  },
};

export function provideHelp(context) {
  const { languages } = vscode;
  context.subscriptions.push(
    languages.registerDocumentSemanticTokensProvider(OSUMIUM, colors, legend),
    languages.registerCodeActionsProvider(OSUMIUM, fixes, {
      providedCodeActionKinds: [vscode.CodeActionKind.QuickFix, FIX_ALL],
    }),
    languages.registerCompletionItemProvider(OSUMIUM, suggestions, ".", ...QUOTES),
    languages.registerColorProvider(OSUMIUM, swatches),
    languages.registerHoverProvider(OSUMIUM, help),
    languages.registerSignatureHelpProvider(OSUMIUM, parameters, "(", ",", "（"),
    languages.registerDefinitionProvider(OSUMIUM, definitions),
    languages.registerDocumentSymbolProvider(OSUMIUM, outline),
  );
  watchProblems(context);
}
