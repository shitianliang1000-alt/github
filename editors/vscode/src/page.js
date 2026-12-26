// The page of the windows in VS Code. What comes before this is
// runtime/page/window.js. The extension gets each question, and says how the
// windows are then; it also says so by itself, when the program has changed.

const vscode = acquireVsCodeApi();
let waiting = null;
const page = start({
  title: document.title,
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
page.open();
