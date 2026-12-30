// Plays the part of VS Code for test.mjs: as much of its programming
// interface as the extension uses, with an editor that the test controls.

import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

class Position {
  constructor(line, character) {
    Object.assign(this, { line, character });
  }
}

const before = (a, b) => a.line < b.line || (a.line === b.line && a.character <= b.character);

class Range {
  constructor(start, end) {
    Object.assign(this, { start, end });
  }
  get isSingleLine() {
    return this.start.line === this.end.line;
  }
  with({ start = this.start, end = this.end }) {
    return new Range(start, end);
  }
  isEqual(other) {
    return `${this}` === `${other}`;
  }
  intersection(other) {
    const start = before(this.start, other.start) ? other.start : this.start;
    const end = before(this.end, other.end) ? this.end : other.end;
    return before(start, end) ? new Range(start, end) : undefined;
  }
  toString() {
    const place = ({ line, character }) => `${line + 1}:${character + 1}`;
    return `${place(this.start)}-${place(this.end)}`;
  }
}

class Selection extends Range {
  get active() {
    return this.end;
  }
}

class Uri {
  constructor(scheme, path) {
    Object.assign(this, { scheme, path });
  }
  static file(path) {
    return new Uri("file", path);
  }
  static parse(text) {
    return new Uri(text.slice(0, text.indexOf(":")), text.slice(text.indexOf(":") + 1));
  }
  static joinPath(uri, ...parts) {
    const { pathname } = new URL(parts.join("/"), `file://${uri.path}/`);
    return uri.with({ path: decodeURIComponent(pathname).replace(/(.)\/$/, "$1") });
  }
  with({ scheme = this.scheme, path = this.path }) {
    return new Uri(scheme, path);
  }
  get fsPath() {
    return this.path;
  }
  toString() {
    return `${this.scheme}:${this.path}`;
  }
}

class EventEmitter {
  constructor() {
    this.listeners = [];
    this.event = (listener) => {
      this.listeners.push(listener);
      return { dispose() {} };
    };
  }
  fire(value) {
    this.listeners.forEach((listener) => listener(value));
  }
}

class Document {
  constructor(uri, text, languageId = "osumium") {
    Object.assign(this, { uri, text, languageId, isDirty: false });
    this.isUntitled = uri.scheme === "untitled";
  }
  getText(range) {
    if (!range) return this.text;
    return this.text.slice(this.offsetAt(range.start), this.offsetAt(range.end));
  }
  offsetAt({ line, character }) {
    const lines = this.text.split("\n").slice(0, line);
    return lines.reduce((sum, l) => sum + l.length + 1, 0) + character;
  }
  positionAt(offset) {
    const lines = this.text.slice(0, offset).split("\n");
    return new Position(lines.length - 1, lines.at(-1).length);
  }
  lineAt(line) {
    return { text: this.text.split("\n")[line] };
  }
}

class WorkspaceEdit {
  constructor() {
    this.changes = [];
  }
  replace(uri, range, text) {
    this.changes.push({ range, text });
  }
  // The text of a document with the changes made.
  madeIn(document) {
    let text = document.getText();
    const at = ({ range }) => document.offsetAt(range.start);
    for (const change of [...this.changes].sort((a, b) => at(b) - at(a))) {
      text = text.slice(0, at(change)) + change.text
        + text.slice(document.offsetAt(change.range.end));
    }
    return text;
  }
}

// A class whose objects only keep what they are given, under these names.
const record = (...names) => class {
  constructor(...values) {
    names.forEach((name, i) => {
      this[name] = values[i];
    });
  }
};

// Enum.Name is "Name".
const names = new Proxy({}, { get: (_, name) => name });

const kind = (value) => ({
  value,
  append: (part) => kind(`${value}.${part}`),
  intersects: (other) => value.startsWith(other.value) || other.value.startsWith(value),
});

// The stand-in, and what the test sees of it: `shown` is all that was shown,
// `providers` and `commands` what the extension registered, and `settings`
// and `answers` what the person chose. `panel` is the page beside the program:
// ask(events) is what the page does (see src/page.js), and `pushed` what it got
// without asking.
export function standIn() {
  const editor = {
    shown: [], output: "", commands: {}, providers: {}, contents: {}, tasks: [], problems: {},
    settings: {}, answers: [], language: "en", documents: [], views: [],
    opened: new EventEmitter(), changed: new EventEmitter(), closed: new EventEmitter(),
  };
  const nothing = { dispose() {} };
  const register = (name) => (selector, provider) => {
    editor.providers[name] = provider;
    return nothing;
  };
  const show = (type) => async (text, ...buttons) => {
    editor.shown.push(`${type}: ${text}`);
    return buttons[0];
  };
  const warn = show("warning");
  const newPanel = (kind, title, place, options) => {
    const received = new EventEmitter();
    const closed = new EventEmitter();
    let waiting = null;
    const panel = {
      title, options, pushed: [], pages: 0,
      webview: {
        set html(html) {
          panel.html = html;
          panel.pages += 1;
        },
        onDidReceiveMessage: received.event,
        async postMessage(message) {
          if (waiting) waiting(message);
          else panel.pushed.push(message);
          waiting = null;
        },
      },
      onDidDispose: closed.event,
      reveal() {},
      dispose() {
        editor.panel = null;
        closed.fire();
      },
      ask: (events) => new Promise((done) => {
        waiting = done;
        received.fire(events);
      }),
    };
    editor.panel = panel;
    return panel;
  };
  const answer = (type) => async (...given) => {
    editor.shown.push(`${type}: ${given.at(-1).prompt ?? given.at(-1).placeHolder}`);
    return editor.answers.shift();
  };
  editor.open = (path, text) => {
    const document = new Document(Uri.parse(path), text);
    editor.documents.push(document);
    editor.opened.fire(document);
    return document;
  };
  editor.vscode = {
    Position, Range, Selection, Uri, EventEmitter, WorkspaceEdit,
    CodeAction: record("title", "kind"),
    CodeActionKind: { QuickFix: kind("quickfix"), SourceFixAll: kind("source.fixAll") },
    Color: record("red", "green", "blue", "alpha"),
    ColorInformation: record("range", "color"),
    ColorPresentation: record("label"),
    CompletionItem: record("label", "kind"),
    CompletionItemKind: names,
    CompletionList: record("items", "isIncomplete"),
    Diagnostic: record("range", "message", "severity"),
    DiagnosticSeverity: names,
    DocumentSymbol: record("name", "detail", "kind", "range", "selectionRange"),
    Hover: record("contents", "range"),
    Location: record("uri", "range"),
    MarkdownString: class {
      value = "";
      appendCodeblock(code) {
        this.value += `\`${code}\`\n`;
      }
      appendMarkdown(text) {
        this.value += text;
      }
    },
    ParameterInformation: record("label"),
    ProcessExecution: record("command", "args", "options"),
    ProgressLocation: names,
    QuickPickItemKind: names,
    SemanticTokensBuilder: class {
      tokens = [];
      push(range, type) {
        this.tokens.push(`${range} ${type}`);
      }
      build() {
        return this.tokens;
      }
    },
    SemanticTokensLegend: record("types", "modifiers"),
    SignatureHelp: record(),
    SignatureInformation: record("label", "documentation"),
    SnippetString: record("value"),
    SymbolKind: names,
    Task: record("definition", "scope", "name", "source", "execution"),
    TaskPanelKind: names,
    TaskRevealKind: names,
    TaskScope: names,
    TextEdit: { insert: (position, text) => ({ position, text }) },
    ViewColumn: names,
    commands: {
      registerCommand(name, start) {
        editor.commands[name] = start;
        return nothing;
      },
    },
    env: {
      clipboard: {
        async writeText(text) {
          editor.copied = text;
        },
      },
      get language() {
        return editor.language;
      },
      async openExternal(uri) {
        editor.shown.push(`page: ${uri}`);
      },
    },
    languages: {
      createDiagnosticCollection: () => ({
        ...nothing,
        set(uri, problems) {
          editor.problems[uri] = problems;
        },
        delete(uri) {
          delete editor.problems[uri];
        },
      }),
      registerCodeActionsProvider: register("fixes"),
      registerColorProvider: register("swatches"),
      registerCompletionItemProvider: register("suggestions"),
      registerDefinitionProvider: register("definitions"),
      registerDocumentSemanticTokensProvider: register("colors"),
      registerDocumentSymbolProvider: register("outline"),
      registerHoverProvider: register("help"),
      registerSignatureHelpProvider: register("parameters"),
    },
    tasks: {
      async executeTask(task) {
        editor.tasks.push(task);
      },
    },
    window: {
      get visibleTextEditors() {
        return editor.views;
      },
      // Somebody types into the list, if they want, and takes what has a name.
      createQuickPick() {
        const [changed, taken, hidden] = [new EventEmitter(), new EventEmitter(), new EventEmitter()];
        return {
          ...nothing,
          onDidChangeValue: changed.event, onDidAccept: taken.event, onDidHide: hidden.event,
          show() {
            editor.list = [...this.items];
            const { type, take } = editor.answers.shift();
            if (type) changed.fire(type);
            editor.found = this.items.map(({ label }) => label);
            this.selectedItems = this.items.filter(({ label }) => label === take);
            if (this.selectedItems.length > 0) taken.fire();
            else this.hide();
          },
          hide: () => hidden.fire(),
        };
      },
      showOpenDialog: async () => editor.answers.shift(),
      createOutputChannel: (name, options) => ({
        ...nothing,
        append(text) {
          editor.output += text;
        },
        appendLine(text) {
          editor.output += `${text}\n`;
        },
        clear() {
          editor.output = "";
        },
        show() {},
        error(text) {
          throw new Error(`${name} ${JSON.stringify(options)}: ${text}`);
        },
      }),
      showInformationMessage: show("notice"),
      showInputBox: answer("question"),
      showQuickPick: answer("choice"),
      async showTextDocument(what) {
        const text = what instanceof Document ? what.text : editor.contents[what.scheme]
          .provideTextDocumentContent(what);
        editor.shown.push(`${basename((what.uri ?? what).path)}: ${text}`);
      },
      showWarningMessage: (text, ...more) => {
        if (!more[0]?.modal) return warn(text);
        return warn(`${text}\n${more[0].detail}`, ...more.slice(1));
      },
      createWebviewPanel: newPanel,
      withProgress: ({ title }, work) => {
        editor.shown.push(`running: ${title}`);
        return work(null, {
          onCancellationRequested(stop) {
            editor.stop = stop;
          },
        });
      },
    },
    workspace: {
      isTrusted: true,
      get textDocuments() {
        return editor.documents;
      },
      fs: { readFile: async ({ path }) => readFileSync(fileURLToPath(pathToFileURL(path))) },
      async applyEdit(edit) {
        const document = editor.documents.at(-1);
        document.text = edit.madeIn(document);
        return true;
      },
      getConfiguration: (section) => ({ get: (key) => editor.settings[`${section}.${key}`] }),
      getWorkspaceFolder: () => undefined,
      onDidChangeConfiguration: () => nothing,
      onDidChangeTextDocument: editor.changed.event,
      onDidCloseTextDocument: editor.closed.event,
      onDidOpenTextDocument: editor.opened.event,
      async openTextDocument(what) {
        if (!(what instanceof Uri)) {
          return new Document(new Uri("untitled", "Untitled-1"), what.content, what.language);
        }
        return editor.documents.find((d) => `${d.uri}` === `${what}`);
      },
      registerTextDocumentContentProvider(scheme, provider) {
        editor.contents[scheme] = provider;
        return nothing;
      },
    },
  };
  return editor;
}
