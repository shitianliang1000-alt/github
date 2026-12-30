// The page of the windows in VS Code. What comes before this is
// runtime/page/window.js. The extension gets each question, and says how the
// windows are then; it also says so by itself, when the program has changed.

const vscode = acquireVsCodeApi();
let waiting = null;
const page = start({
  title: document.title,
  // Its themes say it, and not the system.
  isNight: () => document.body.matches(".vscode-dark, .vscode-high-contrast:not(.vscode-high-contrast-light)"),
  answer(events) {
    vscode.postMessage(events);
    return new Promise((done) => {
      waiting = done;
    });
  },
});
addEventListener("message", ({ data }) => {
  if (data !== null && !data.windows) return;
  const done = waiting ?? page.show;
  waiting = null;
  done(data);
});
// Another theme is another class of the page's body.
new MutationObserver(([{ oldValue }]) => {
  const theme = (names) => /vscode-(dark|light|high-contrast-light|high-contrast)/.exec(names)?.[0];
  if (theme(oldValue ?? "") !== theme(document.body.className)) page.dressAnew();
}).observe(document.body, { attributeFilter: ["class"], attributeOldValue: true });
page.open();
